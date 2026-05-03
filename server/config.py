import os
from dotenv import load_dotenv

load_dotenv()

DATABASE_URL = os.getenv("DATABASE_URL", "postgresql://pbl5_user:pbl5_password@localhost:5432/fall_detection")
API_KEY = os.getenv("API_KEY", "pbl5_secret_key_123")

JWT_SECRET_KEY = os.getenv("JWT_SECRET_KEY", "super_secret_jwt_key_for_pbl5")
ALGORITHM = "HS256"
ACCESS_TOKEN_EXPIRE_HOURS = 24

FCM_CREDENTIALS_PATH = os.getenv("FCM_CREDENTIALS_PATH", "firebase-adminsdk.json")
