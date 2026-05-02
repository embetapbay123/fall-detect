import time
import json
import logging
import threading
from datetime import datetime, timezone
import paho.mqtt.client as mqtt

from config import *
from buffer import DataBuffer
from detector import FallDetector
from publisher import APIPublisher

logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')

# Khởi tạo các thành phần
data_buffer = DataBuffer(maxlen=BUFFER_SIZE)
detector = FallDetector()
api_publisher = APIPublisher(api_url=API_URL, api_key=API_KEY)

# Trạng thái Cooldown
last_detect_time = 0

def on_connect(client, userdata, flags, rc):
    if rc == 0:
        logging.info("Connected to Mosquitto MQTT Broker!")
        client.subscribe(MQTT_TOPIC_DATA)
        client.subscribe(MQTT_TOPIC_STATUS)
    else:
        logging.error(f"Failed to connect, return code {rc}")

def on_message(client, userdata, msg):
    global last_detect_time
    topic = msg.topic
    payload_str = msg.payload.decode('utf-8')
    
    # 1. Nhận LWT trạng thái thiết bị
    if topic == MQTT_TOPIC_STATUS:
        status = payload_str.strip()
        logging.info(f"ESP32 Status Changed: {status}")
        # Chạy thread riêng để không block MQTT loop
        threading.Thread(target=api_publisher.publish_device_status, args=("esp32_01", status)).start()
        return

    # 2. Nhận data từ cảm biến
    if topic == MQTT_TOPIC_DATA:
        try:
            data = json.loads(payload_str)
            # Tự động gắn timestamp (Edge Time)
            current_time = datetime.now(timezone.utc)
            data["t"] = current_time.timestamp()
            
            # Thêm vào buffer
            data_buffer.add(data)
            
            # Kiểm tra Cooldown
            now_ts = time.time()
            if now_ts - last_detect_time < COOLDOWN_SEC:
                return

            # Phân tích
            snapshot = data_buffer.get_snapshot()
            is_fall = detector.analyze(data, snapshot)
            
            if is_fall:
                logging.warning("🚨 FALL DETECTED! Sending to Server...")
                last_detect_time = now_ts
                
                # ISO Format timestamp cho backend
                detected_at_iso = current_time.isoformat()
                
                # Gửi lên API trong thread khác
                threading.Thread(
                    target=api_publisher.publish_fall_event,
                    args=("esp32_01", detected_at_iso, 1.0, snapshot)
                ).start()

        except json.JSONDecodeError:
            logging.error("Failed to parse JSON payload")
        except Exception as e:
            logging.error(f"Error processing message: {e}")

if __name__ == "__main__":
    client = mqtt.Client()
    if MQTT_USER and MQTT_PASS:
        client.username_pw_set(MQTT_USER, MQTT_PASS)
        
    client.on_connect = on_connect
    client.on_message = on_message

    logging.info(f"Connecting to MQTT Broker {MQTT_HOST}:{MQTT_PORT}...")
    try:
        client.connect(MQTT_HOST, MQTT_PORT, 60)
        client.loop_forever()
    except KeyboardInterrupt:
        logging.info("Edge Processor stopped.")
    except Exception as e:
        logging.error(f"MQTT Error: {e}")
