import os
from dotenv import load_dotenv

load_dotenv()

DATABASE_URL = os.getenv("DATABASE_URL", "fall_detection.db")
API_KEY = os.getenv("API_KEY", "pbl5_secret_key_123")

JWT_SECRET_KEY = os.getenv("JWT_SECRET_KEY", "super_secret_jwt_key_for_pbl5")
ALGORITHM = "HS256"
ACCESS_TOKEN_EXPIRE_HOURS = 24

FCM_CREDENTIALS_PATH = os.getenv("FCM_CREDENTIALS_PATH", "firebase-adminsdk.json")

# Twilio — SMS & Voice Call
TWILIO_ACCOUNT_SID = os.getenv("TWILIO_ACCOUNT_SID", "")
TWILIO_AUTH_TOKEN  = os.getenv("TWILIO_AUTH_TOKEN", "")
TWILIO_FROM_NUMBER = os.getenv("TWILIO_FROM_NUMBER", "")  # E.164: +1234567890
TWILIO_ENABLED     = bool(TWILIO_ACCOUNT_SID and TWILIO_AUTH_TOKEN and TWILIO_FROM_NUMBER)
