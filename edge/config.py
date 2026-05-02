import os

MQTT_HOST = os.getenv("MQTT_HOST", "localhost")
MQTT_PORT = int(os.getenv("MQTT_PORT", 1883))
MQTT_USER = os.getenv("MQTT_USER", "pbl5")
MQTT_PASS = os.getenv("MQTT_PASS", "pbl5")
MQTT_TOPIC_DATA = "esp32/mpu6050/data"
MQTT_TOPIC_STATUS = "esp32/status"

API_URL = os.getenv("API_URL", "http://localhost:8000")
API_KEY = os.getenv("API_KEY", "pbl5_secret_key_123")

BUFFER_SIZE = 250  # 5s * 50Hz
COOLDOWN_SEC = 10  # Cooldown after fall detect
