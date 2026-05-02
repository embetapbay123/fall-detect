#include <Arduino.h>
#include <WiFi.h>
#include <PubSubClient.h>
#include <Wire.h>
#include <Adafruit_MPU6050.h>
#include <Adafruit_Sensor.h>

// TODO: Thay đổi cấu hình WiFi và IP của máy tính (Local Hub)
const char* ssid = "YOUR_WIFI_SSID";
const char* password = "YOUR_WIFI_PASSWORD";
const char* mqtt_server = "192.168.1.15"; // IP LAN của máy tính
const int mqtt_port = 1883;
const char* mqtt_user = "pbl5";
const char* mqtt_pass = "pbl5";

WiFiClient espClient;
PubSubClient client(espClient);
Adafruit_MPU6050 mpu;

unsigned long lastSendTime = 0;
const int sendInterval = 20; // 50Hz = 20ms

void setup_wifi() {
  delay(10);
  Serial.println();
  Serial.print("Connecting to ");
  Serial.println(ssid);

  WiFi.begin(ssid, password);

  while (WiFi.status() != WL_CONNECTED) {
    delay(500);
    Serial.print(".");
  }

  Serial.println("");
  Serial.println("WiFi connected");
  Serial.println("IP address: ");
  Serial.println(WiFi.localIP());
}

void reconnect() {
  while (!client.connected()) {
    Serial.print("Attempting MQTT connection...");
    // Create a random client ID
    String clientId = "ESP32Client-";
    clientId += String(random(0xffff), HEX);
    
    // LWT Config: topic="esp32/status", payload="offline", qos=1, retain=false
    if (client.connect(clientId.c_str(), mqtt_user, mqtt_pass, "esp32/status", 1, false, "offline")) {
      Serial.println("connected");
      // Publish online status
      client.publish("esp32/status", "online");
    } else {
      Serial.print("failed, rc=");
      Serial.print(client.state());
      Serial.println(" try again in 5 seconds");
      delay(5000);
    }
  }
}

void setup() {
  Serial.begin(115200);
  
  // Setup MPU6050
  if (!mpu.begin()) {
    Serial.println("Failed to find MPU6050 chip");
    while (1) {
      delay(10);
    }
  }
  Serial.println("MPU6050 Found!");

  // Cấu hình dải đo
  mpu.setAccelerometerRange(MPU6050_RANGE_8_G);
  mpu.setGyroRange(MPU6050_RANGE_500_DEG);
  mpu.setFilterBandwidth(MPU6050_BAND_21_HZ);

  setup_wifi();
  client.setServer(mqtt_server, mqtt_port);
}

void loop() {
  if (!client.connected()) {
    reconnect();
  }
  client.loop();

  unsigned long currentMillis = millis();
  if (currentMillis - lastSendTime >= sendInterval) {
    lastSendTime = currentMillis;

    sensors_event_t a, g, temp;
    mpu.getEvent(&a, &g, &temp);

    // Tính amag
    float amag = sqrt(a.acceleration.x * a.acceleration.x +
                      a.acceleration.y * a.acceleration.y +
                      a.acceleration.z * a.acceleration.z) / 9.81; // chia 9.81 để lấy đơn vị g

    // Tính angleX, angleY cơ bản từ gia tốc
    float angleX = atan2(a.acceleration.y, a.acceleration.z) * 180.0 / PI;
    float angleY = atan2(-a.acceleration.x, sqrt(a.acceleration.y * a.acceleration.y + a.acceleration.z * a.acceleration.z)) * 180.0 / PI;

    // Format JSON
    String payload = "{";
    payload += "\"accX\":" + String(a.acceleration.x / 9.81) + ",";
    payload += "\"accY\":" + String(a.acceleration.y / 9.81) + ",";
    payload += "\"accZ\":" + String(a.acceleration.z / 9.81) + ",";
    payload += "\"amag\":" + String(amag) + ",";
    payload += "\"angleX\":" + String(angleX) + ",";
    payload += "\"angleY\":" + String(angleY) + ",";
    payload += "\"temp\":" + String(temp.temperature);
    payload += "}";

    client.publish("esp32/mpu6050/data", payload.c_str());
  }
}
