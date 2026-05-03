"""
Edge AI Processor — Main Entry Point
Pipeline: MQTT → Buffer → EKF Filter → Fall Detector → API + WebSocket forward

Tính năng:
  - Nhận data ESP32 qua MQTT 50Hz
  - Forward sensor data qua WebSocket lên Server (realtime Live Monitor)
  - Phát hiện té ngã → gọi API (Twilio SMS/Call được server xử lý)
"""
import time
import json
import logging
import threading
import asyncio
import websockets
from datetime import datetime, timezone
import paho.mqtt.client as mqtt

from config import *
from buffer import DataBuffer
from detector import FallDetector
from publisher import APIPublisher

logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')

# ── Khởi tạo ─────────────────────────────────────────────────
data_buffer    = DataBuffer(maxlen=BUFFER_SIZE)
detector       = FallDetector()
api_publisher  = APIPublisher(api_url=API_URL, api_key=API_KEY)

last_detect_time = 0

# ── WebSocket Sensor Forwarder ───────────────────────────────
class SensorForwarder:
    """
    Kết nối WebSocket tới server /ws/sensor và forward sensor data realtime.
    Chạy trong asyncio event loop riêng (thread riêng).
    Tự động reconnect khi mất kết nối.
    """
    def __init__(self):
        self._ws         = None
        self._loop       = None
        self._queue      = None
        self._connected  = False

    def start(self):
        """Chạy asyncio loop trong thread riêng."""
        def run():
            self._loop  = asyncio.new_event_loop()
            self._queue = asyncio.Queue(maxsize=50)
            asyncio.set_event_loop(self._loop)
            self._loop.run_until_complete(self._connect_forever())
        t = threading.Thread(target=run, daemon=True, name="SensorForwarder")
        t.start()

    async def _connect_forever(self):
        ws_url = WS_SENSOR_URL  # ws://localhost:8000/ws/sensor?token=xxx
        while True:
            try:
                logging.info(f"[Forwarder] Connecting to {ws_url}...")
                async with websockets.connect(ws_url) as ws:
                    self._ws        = ws
                    self._connected = True
                    logging.info("[Forwarder] ✅ Connected to sensor WebSocket.")
                    await self._send_loop(ws)
            except Exception as e:
                self._connected = False
                logging.warning(f"[Forwarder] ⚠️  Disconnected ({e}). Retry in 5s...")
                await asyncio.sleep(5)

    async def _send_loop(self, ws):
        while True:
            try:
                data = await asyncio.wait_for(self._queue.get(), timeout=1.0)
                await ws.send(json.dumps(data))
            except asyncio.TimeoutError:
                # Gửi ping để giữ connection
                try:
                    await ws.send("ping")
                except Exception:
                    break
            except Exception:
                break

    def forward(self, data: dict):
        """Gọi từ MQTT thread để đưa data vào queue."""
        if self._loop and self._queue and self._connected:
            try:
                # Put non-blocking, drop if queue full (tránh OOM ở 50Hz)
                self._loop.call_soon_threadsafe(
                    lambda: self._queue.put_nowait({**data, "role": "producer"})
                    if not self._queue.full() else None
                )
            except Exception:
                pass


forwarder = SensorForwarder()


# ── MQTT Callbacks ───────────────────────────────────────────
def on_connect(client, userdata, flags, rc):
    if rc == 0:
        logging.info("Connected to Mosquitto MQTT Broker!")
        client.subscribe(MQTT_TOPIC_DATA)
        client.subscribe(MQTT_TOPIC_STATUS)
    else:
        logging.error(f"Failed to connect, return code {rc}")


def on_message(client, userdata, msg):
    global last_detect_time
    topic       = msg.topic
    payload_str = msg.payload.decode('utf-8')

    # 1. Trạng thái thiết bị (LWT)
    if topic == MQTT_TOPIC_STATUS:
        status = payload_str.strip()
        logging.info(f"ESP32 Status Changed: {status}")
        threading.Thread(
            target=api_publisher.publish_device_status,
            args=("esp32_01", status),
            daemon=True
        ).start()
        return

    # 2. Sensor data
    if topic == MQTT_TOPIC_DATA:
        try:
            data = json.loads(payload_str)

            # Log mỗi 5 giây
            now_ts = time.time()
            if not hasattr(on_message, "last_print"):
                on_message.last_print = 0
            if now_ts - on_message.last_print >= 5.0:
                logging.info(f"Receiving data... (amag={data.get('amag')}, angleX={data.get('angleX')})")
                on_message.last_print = now_ts

            current_time   = datetime.now(timezone.utc)
            data["t"]      = current_time.timestamp()

            # ── Forward tới Flutter Live Monitor ──────────────
            forwarder.forward(data)

            # ── Buffer ────────────────────────────────────────
            data_buffer.add(data)

            # ── Fall Detection (với Cooldown) ─────────────────
            now_ts = time.time()
            if now_ts - last_detect_time < COOLDOWN_SEC:
                return

            snapshot = data_buffer.get_snapshot()
            is_fall  = detector.analyze(data, snapshot)

            if is_fall:
                logging.warning("🚨 FALL DETECTED! Sending to Server...")
                last_detect_time = now_ts
                detected_at_iso  = current_time.isoformat()

                threading.Thread(
                    target=api_publisher.publish_fall_event,
                    args=("esp32_01", detected_at_iso, 1.0, snapshot),
                    daemon=True
                ).start()

        except json.JSONDecodeError:
            logging.error("Failed to parse JSON payload")
        except Exception as e:
            logging.error(f"Error processing message: {e}")


# ── Main ─────────────────────────────────────────────────────
if __name__ == "__main__":
    # Khởi động WebSocket forwarder (nếu config có WS_SENSOR_URL)
    if WS_SENSOR_URL:
        forwarder.start()
    else:
        logging.warning("WS_SENSOR_URL not set. Live sensor monitor disabled.")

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
