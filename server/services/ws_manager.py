"""
WebSocket Connection Manager.
Tách làm 2 kênh độc lập:
  - events_manager  → /ws/events  (fall alert, device status)
  - sensor_manager  → /ws/sensor  (realtime sensor data 50Hz từ Edge AI)
"""
from fastapi import WebSocket
from typing import List
import json
import asyncio
import logging


class ConnectionManager:
    def __init__(self, name: str):
        self.name = name
        self.active_connections: List[WebSocket] = []

    async def connect(self, websocket: WebSocket):
        await websocket.accept()
        self.active_connections.append(websocket)
        logging.debug(f"[WS:{self.name}] Client connected. Total: {len(self.active_connections)}")

    def disconnect(self, websocket: WebSocket):
        if websocket in self.active_connections:
            self.active_connections.remove(websocket)
        logging.debug(f"[WS:{self.name}] Client disconnected. Total: {len(self.active_connections)}")

    async def broadcast(self, message: dict):
        """Broadcast tới tất cả clients đang kết nối. Tự động dọn clients chết."""
        dead = []
        for ws in self.active_connections:
            try:
                await ws.send_json(message)
            except Exception:
                dead.append(ws)
        for ws in dead:
            self.disconnect(ws)

    def has_clients(self) -> bool:
        return len(self.active_connections) > 0


# ── Singleton instances ────────────────────────────────────────
# Kênh sự kiện té ngã và trạng thái thiết bị
events_manager = ConnectionManager("events")

# Kênh realtime sensor data (50Hz) — chỉ relay khi có Flutter client
sensor_manager = ConnectionManager("sensor")
