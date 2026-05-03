"""
Router WebSocket — 2 endpoint:
  GET /ws/events  → push fall events + device status (Flutter Dashboard)
  GET /ws/sensor  → push realtime sensor data 50Hz (Flutter Live Monitor + Edge AI)
"""
from fastapi import APIRouter, WebSocket, WebSocketDisconnect, Query
from services.ws_manager import events_manager, sensor_manager
from auth import decode_jwt_token
from config import API_KEY
import json
import logging

router = APIRouter()

async def authenticate_ws(websocket: WebSocket, token: str | None, api_key: str | None):
    """Hỗ trợ cả JWT (App) và API Key (Edge AI)"""
    if api_key == API_KEY:
        return "edge_node"
    if token:
        try:
            return decode_jwt_token(token)
        except Exception:
            pass
    await websocket.close(code=1008)
    return None

@router.websocket("/events")
async def ws_events(
    websocket: WebSocket, 
    token: str | None = Query(None), 
    api_key: str | None = Query(None)
):
    """Kênh sự kiện: fall alerts + device status → Flutter Dashboard."""
    user = await authenticate_ws(websocket, token, api_key)
    if not user: return

    await events_manager.connect(websocket)
    try:
        while True:
            data = await websocket.receive_text()
            if data == "ping":
                await websocket.send_text("pong")
    except WebSocketDisconnect:
        events_manager.disconnect(websocket)


@router.websocket("/sensor")
async def ws_sensor(
    websocket: WebSocket, 
    token: str | None = Query(None), 
    api_key: str | None = Query(None)
):
    """Kênh sensor realtime 50Hz."""
    user = await authenticate_ws(websocket, token, api_key)
    if not user: return

    await sensor_manager.connect(websocket)
    try:
        while True:
            raw = await websocket.receive_text()
            try:
                payload = json.loads(raw)
                if isinstance(payload, dict) and payload.get("role") == "producer":
                    payload.pop("role", None)
                    await sensor_manager.broadcast(payload)
                elif raw == "ping":
                    await websocket.send_text("pong")
            except json.JSONDecodeError:
                pass
    except WebSocketDisconnect:
        sensor_manager.disconnect(websocket)
