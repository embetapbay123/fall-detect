#include <WiFi.h>
#include <PubSubClient.h>
#include <Wire.h>
#include <MPU6050_light.h>
#include <ArduinoJson.h>

#include "secrets.h"

const char* ssid        = WIFI_SSID;
const char* password    = WIFI_PASSWORD;
const char* mqtt_server = MQTT_SERVER;
const char* mqtt_user   = MQTT_USER;
const char* mqtt_pass   = MQTT_PASS;

WiFiClient   espClient;
PubSubClient client(espClient);
MPU6050      mpu(Wire);

unsigned long lastReconnect = 0;
unsigned long timerFilter   = 0;
unsigned long timerSend     = 0;

const long FILTER_INTERVAL = 10;  // 10ms = 100Hz
const long SEND_INTERVAL   = 20;  // 20ms = 50Hz

// ═══════════════════════════════════════════════════════════════
// EKF - Extended Kalman Filter
// ═══════════════════════════════════════════════════════════════
struct EKF {
  float Q  = 0.001f;
  float R  = 0.1f;
  float P  = 1.0f;
  float x  = 0.0f;
  float bias = 0.0f;
  float Pb = 0.01f;

  float jacobianH(float x_val) {
    return 1.0f / (1.0f + 0.05f * x_val * x_val);
  }

  float update(float measurement) {
    float x_pred = x;
    float P_pred = P + Q;
    float H = jacobianH(x_pred);
    float S = H * P_pred * H + R;
    float K = P_pred * H / S;
    float z_pred = x_pred + bias;
    float innov  = measurement - z_pred;
    
    x = x_pred + K * innov;

    float Kb = Pb * H / S;
    bias = bias + Kb * innov * 0.01f;
    Pb   = (1.0f - Kb * H) * Pb + 0.0001f;
    P = (1.0f - K * H) * P_pred;

    return x;
  }
};

// ═══════════════════════════════════════════════════════════════
// BỘ LỌC THÔNG THẤP - Low Pass
// ═══════════════════════════════════════════════════════════════
struct LowPassFilter {
  float alpha  = 0.3f;
  float output = 0.0f;
  bool  init   = false;

  float update(float input) {
    if (!init) { output = input; init = true; }
    output = alpha * input + (1.0f - alpha) * output;
    return output;
  }
};

LowPassFilter lpAccX,  lpAccY,  lpAccZ,  lpAngleX,  lpAngleY;
EKF           ekfAccX, ekfAccY, ekfAccZ, ekfAngleX, ekfAngleY;

float fAccX = 0, fAccY = 0, fAccZ = 0;
float fAngleX = 0, fAngleY = 0, fTemp = 0;

// ── WiFi ──────────────────────────────────────────────────────
void setup_wifi() {
  Serial.println("\nĐang kết nối Wi-Fi...");
  WiFi.mode(WIFI_STA);
  WiFi.begin(ssid, password);
  unsigned long t = millis();
  while (WiFi.status() != WL_CONNECTED) {
    if (millis() - t > 15000) { ESP.restart(); }
    delay(500); Serial.print(".");
  }
  Serial.printf("\nWiFi OK | IP: %s\n", WiFi.localIP().toString().c_str());
}

// ── MQTT ──────────────────────────────────────────────────────
void mqtt_reconnect() {
  if (client.connected()) return;
  if (millis() - lastReconnect < 5000) return; 
  lastReconnect = millis();
  
  Serial.print("MQTT reconnect... ");
  String clientId = "ESP32_PBL5_" + String(random(0, 9999));
  
  // FIX: Đổi willRetain = true để lưu trạng thái offline cuối cùng
  if (client.connect(clientId.c_str(), mqtt_user, mqtt_pass, "esp32/status", 1, true, "offline")) {
    Serial.println("OK!");
    // FIX: Đổi retain = true để Python luôn đọc được "online" dù connect sau
    client.publish("esp32/status", "online", true);
  } else {
    Serial.printf("Thất bại (rc=%d)\n", client.state());
  }
}

// ── Setup ─────────────────────────────────────────────────────
void setup() {
  Serial.begin(115200);
  Wire.begin(21, 22);

  byte status = mpu.begin();
  if (status != 0) {
    Serial.println("Không tìm thấy MPU!");
    while (1) {}
  }

  Serial.println("Đang calib MPU6050, vui lòng giữ yên cảm biến...");
  delay(1000);
  mpu.calcOffsets(true, true); // <--- BẮT BUỘC CÓ DÒNG NÀY ĐỂ ANGLE KHÔNG BỊ TRÔI
  Serial.println("Calib xong!");

  setup_wifi();
  client.setServer(mqtt_server, 1883);
  client.setBufferSize(512);
}

// ── Loop ──────────────────────────────────────────────────────
void loop() {
  if (WiFi.status() != WL_CONNECTED) {
    WiFi.reconnect();
    unsigned long t = millis();
    while (WiFi.status() != WL_CONNECTED) {
      if (millis() - t > 15000) { ESP.restart(); }
      delay(500);
    }
  }

  mqtt_reconnect();
  client.loop();
  mpu.update(); 

  if (millis() - timerFilter >= FILTER_INTERVAL) {
    if (millis() - timerFilter > 500) timerFilter = millis();
    else timerFilter += FILTER_INTERVAL;

    fAccX   = ekfAccX  .update(lpAccX  .update(mpu.getAccX()));
    fAccY   = ekfAccY  .update(lpAccY  .update(mpu.getAccY()));
    fAccZ   = ekfAccZ  .update(lpAccZ  .update(mpu.getAccZ()));
    fAngleX = ekfAngleX.update(lpAngleX.update(mpu.getAngleX()));
    fAngleY = ekfAngleY.update(lpAngleY.update(mpu.getAngleY()));
    fTemp   = mpu.getTemp();
  }

  if (millis() - timerSend >= SEND_INTERVAL) {
    if (millis() - timerSend > 200) timerSend = millis();
    else timerSend += SEND_INTERVAL;

    if (client.connected()) {
      float amag = sqrt(fAccX*fAccX + fAccY*fAccY + fAccZ*fAccZ);

      StaticJsonDocument<256> doc;
      
      // FIX: Tránh dùng serialized(String(..., 2)) vì gây memory leak/heap fragmentation!
      // Thay bằng truyền trực tiếp số float. ArduinoJson mặc định làm tròn 2 chữ số thập phân.
      doc["accX"]   = round(fAccX * 100.0) / 100.0;
      doc["accY"]   = round(fAccY * 100.0) / 100.0;
      doc["accZ"]   = round(fAccZ * 100.0) / 100.0;
      doc["amag"]   = round(amag * 100.0) / 100.0;
      doc["angleX"] = round(fAngleX * 100.0) / 100.0;
      doc["angleY"] = round(fAngleY * 100.0) / 100.0;
      doc["temp"]   = round(fTemp * 100.0) / 100.0;

      char jsonStr[256];
      serializeJson(doc, jsonStr);
      client.publish("esp32/mpu6050/data", jsonStr);
    }
  }
}
