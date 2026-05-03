import firebase_admin
from firebase_admin import credentials, messaging
import os
import logging
from config import FCM_CREDENTIALS_PATH

# Chỉ khởi tạo Firebase nếu có file config (tránh lỗi khi đang dev chưa có file)
if os.path.exists(FCM_CREDENTIALS_PATH):
    cred = credentials.Certificate(FCM_CREDENTIALS_PATH)
    firebase_admin.initialize_app(cred)
    FIREBASE_ENABLED = True
else:
    logging.warning("Firebase credentials not found. FCM Push is disabled.")
    FIREBASE_ENABLED = False

async def send_push_notification(tokens: list[str], title: str, body: str, data: dict = None):
    if not FIREBASE_ENABLED or not tokens:
        return
    
    # Ép kiểu các giá trị trong data thành chuỗi (Yêu cầu của FCM)
    stringified_data = {str(k): str(v) for k, v in data.items()} if data else {}

    message = messaging.MulticastMessage(
        notification=messaging.Notification(
            title=title,
            body=body
        ),
        data=stringified_data,
        tokens=tokens
    )
    
    try:
        response = messaging.send_each_for_multicast(message)
        logging.info(f"FCM Sent: {response.success_count} successes, {response.failure_count} failures")
    except Exception as e:
        logging.error(f"Error sending FCM: {e}")
