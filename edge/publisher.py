import requests
import json
import logging

class APIPublisher:
    def __init__(self, api_url: str, api_key: str):
        self.api_url = api_url.rstrip('/')
        self.headers = {"X-API-Key": api_key, "Content-Type": "application/json"}

    def publish_fall_event(self, device_id: str, detected_at: str, confidence: float, snapshot: list):
        payload = {
            "device_id": device_id,
            "detected_at": detected_at,
            "confidence": confidence,
            "snapshot": snapshot
        }
        try:
            url = f"{self.api_url}/events"
            res = requests.post(url, json=payload, headers=self.headers, timeout=5)
            if res.status_code in (200, 201):
                logging.info(f"Published event successfully: {res.json()}")
            else:
                logging.error(f"Failed to publish event. Code {res.status_code}, Body: {res.text}")
        except Exception as e:
            logging.error(f"Network error when publishing event: {e}")

    def publish_device_status(self, device_id: str, status: str):
        payload = {
            "device_id": device_id,
            "status": status
        }
        try:
            url = f"{self.api_url}/devices/status"
            res = requests.post(url, json=payload, headers=self.headers, timeout=5)
            if res.status_code in (200, 201):
                logging.info(f"Published device status ({status}) successfully.")
            else:
                logging.error(f"Failed to publish device status. Code {res.status_code}")
        except Exception as e:
            logging.error(f"Network error when publishing device status: {e}")
