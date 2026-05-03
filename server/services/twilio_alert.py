"""
Service gửi SMS và gọi điện khẩn cấp qua Twilio khi phát hiện té ngã.

Cấu hình qua biến môi trường (.env):
  TWILIO_ACCOUNT_SID=ACxxxxxxxx
  TWILIO_AUTH_TOKEN=xxxxxxxx
  TWILIO_FROM_NUMBER=+84xxxxxxxxx
"""
import logging
from config import (
    TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN,
    TWILIO_FROM_NUMBER, TWILIO_ENABLED
)

# Lazy import để tránh crash khi không cài twilio
if TWILIO_ENABLED:
    try:
        from twilio.rest import Client as TwilioClient
        _twilio_client = TwilioClient(TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN)
        logging.info("✅ Twilio client initialized.")
    except ImportError:
        logging.error("twilio package not installed. Run: pip install twilio")
        _twilio_client = None
else:
    _twilio_client = None
    logging.warning("⚠️  Twilio NOT configured. SMS/Call alerts are disabled.")


async def send_sms_alert(to_number: str, device_id: str, detected_at: str, confidence: float):
    """Gửi SMS cảnh báo té ngã tới số điện thoại khẩn cấp."""
    if not TWILIO_ENABLED or _twilio_client is None:
        logging.warning(f"[SMS SKIP] Twilio disabled. Would SMS → {to_number}")
        return False

    body = (
        f"🚨 CẢNH BÁO TÉ NGÃ!\n"
        f"Thiết bị: {device_id}\n"
        f"Thời gian: {detected_at}\n"
        f"Độ tin cậy: {confidence*100:.0f}%\n"
        f"Vui lòng kiểm tra ngay!"
    )
    try:
        message = _twilio_client.messages.create(
            body=body,
            from_=TWILIO_FROM_NUMBER,
            to=to_number
        )
        logging.info(f"✅ SMS sent to {to_number} | SID: {message.sid}")
        return True
    except Exception as e:
        logging.error(f"❌ SMS failed to {to_number}: {e}")
        return False


async def make_emergency_call(to_number: str, device_id: str):
    """
    Thực hiện cuộc gọi tự động tới số khẩn cấp.
    Twilio dùng TwiML (XML) để đọc tin nhắn bằng giọng nói tổng hợp.
    """
    if not TWILIO_ENABLED or _twilio_client is None:
        logging.warning(f"[CALL SKIP] Twilio disabled. Would call → {to_number}")
        return False

    # TwiML: đọc tin nhắn 3 lần rồi cúp
    twiml = (
        "<Response>"
        "<Say language='vi-VN' loop='3'>"
        f"Cảnh báo khẩn cấp! Hệ thống phát hiện té ngã từ thiết bị {device_id}. "
        "Vui lòng kiểm tra ngay lập tức!"
        "</Say>"
        "</Response>"
    )

    try:
        call = _twilio_client.calls.create(
            twiml=twiml,
            from_=TWILIO_FROM_NUMBER,
            to=to_number
        )
        logging.info(f"✅ Call initiated to {to_number} | SID: {call.sid}")
        return True
    except Exception as e:
        logging.error(f"❌ Call failed to {to_number}: {e}")
        return False


async def dispatch_emergency_alerts(contacts: list[dict], device_id: str, detected_at: str, confidence: float):
    """
    Gửi toàn bộ cảnh báo (SMS + Call) tới tất cả liên hệ khẩn cấp.
    contacts = list of {"name", "phone", "sms_enabled", "call_enabled"}
    """
    for contact in contacts:
        phone = contact["phone"]
        name  = contact["name"]
        logging.info(f"📞 Dispatching alert to: {name} ({phone})")

        if contact.get("sms_enabled"):
            await send_sms_alert(phone, device_id, detected_at, confidence)

        if contact.get("call_enabled"):
            await make_emergency_call(phone, device_id)
