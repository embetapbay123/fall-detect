import os
import time
import logging
import httpx
from jose import jwt
from dotenv import load_dotenv

load_dotenv()

# Stringee Config
SID = os.getenv("STRINGEE_API_KEY_SID")
SECRET = os.getenv("STRINGEE_API_KEY_SECRET")
FROM_NUMBER = os.getenv("STRINGEE_FROM_NUMBER")
SMS_SENDER = os.getenv("STRINGEE_SMS_SENDER", "FallDetect")

STRINGEE_ENABLED = all([SID, SECRET, FROM_NUMBER])

def _generate_jwt():
    """Tạo JWT Token để xác thực với Stringee REST API."""
    now = int(time.time())
    payload = {
        "jti": f"{SID}-{now}",
        "iss": SID,
        "exp": now + 3600,
        "rest_api": True
    }
    return jwt.encode(payload, SECRET, algorithm="HS256")

async def send_sms_alert(to_number: str, device_id: str, detected_at: str, confidence: float):
    """Gửi SMS cảnh báo qua Stringee."""
    if not STRINGEE_ENABLED:
        logging.warning(f"[STRINGEE SMS SKIP] Not configured. SMS → {to_number}")
        return False

    url = "https://api.stringee.com/v1/sms"
    token = _generate_jwt()
    
    text = (
        f"🚨 CANH BAO TE NGA!\n"
        f"Thiet bi: {device_id}\n"
        f"Thoi gian: {detected_at}\n"
        f"Do tin cay: {confidence*100:.1f}%"
    )

    payload = {
        "sms": [
            {
                "from": SMS_SENDER,
                "to": to_number,
                "text": text
            }
        ]
    }

    async with httpx.AsyncClient() as client:
        try:
            resp = await client.post(url, json=payload, headers={"X-STRINGEE-AUTH": token})
            if resp.status_code == 200:
                result = resp.json()
                logging.info(f"✅ Stringee SMS sent to {to_number}")
                return True
            else:
                logging.error(f"❌ Stringee SMS failed ({resp.status_code}): {resp.text}")
        except Exception as e:
            logging.error(f"❌ Stringee SMS error: {e}")
    return False

async def make_emergency_call(to_number: str, device_id: str):
    """Thực hiện cuộc gọi tự động qua Stringee (Text-to-Speech)."""
    if not STRINGEE_ENABLED:
        logging.warning(f"[STRINGEE CALL SKIP] Not configured. Call → {to_number}")
        return False

    url = "https://api.stringee.com/v1/call" # Sửa từ call2 thành call
    token = _generate_jwt()

    # Nội dung lời thoại (Tiếng Việt)
    message = (
        f"Cảnh báo khẩn cấp từ hệ thống phát hiện té ngã. "
        f"Phát hiện người thân sử dụng thiết bị {device_id} vừa bị té ngã. "
        f"Vui lòng kiểm tra ứng dụng ngay lập tức để biết thêm chi tiết."
    )

    payload = {
        "from": {"type": "external", "number": FROM_NUMBER, "alias": "FallDetection"},
        "to": [{"type": "external", "number": to_number, "alias": "User"}],
        "actions": [
            {
                "action": "talk",
                "text": message,
                "voice": "lannhi", # Giọng nữ miền Nam
                "speed": 0
            }
        ]
    }

    async with httpx.AsyncClient() as client:
        try:
            resp = await client.post(url, json=payload, headers={"X-STRINGEE-AUTH": token})
            if resp.status_code == 200:
                logging.info(f"✅ Stringee Call initiated to {to_number}")
                return True
            else:
                logging.error(f"❌ Stringee Call failed ({resp.status_code}): {resp.text}")
        except Exception as e:
            logging.error(f"❌ Stringee Call error: {e}")
    return False

async def dispatch_emergency_alerts(contacts: list, device_id: str, detected_at: str, confidence: float):
    """Gửi toàn bộ cảnh báo (SMS + Call) tới danh sách liên hệ qua Stringee."""
    for contact in contacts:
        phone = contact['phone']
        
        # 1. Gửi SMS
        if contact.get('sms_enabled'):
            await send_sms_alert(phone, device_id, detected_at, confidence)
        
        # 2. Gọi điện
        if contact.get('call_enabled'):
            await make_emergency_call(phone, device_id)
