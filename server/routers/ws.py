from fastapi import APIRouter, WebSocket, WebSocketDisconnect, Depends
from services.ws_manager import manager
from auth import verify_jwt

router = APIRouter()

@router.websocket("/events")
async def websocket_endpoint(websocket: WebSocket, token: str):
    # Xác thực token từ query parameter
    try:
        username = verify_jwt(token)
    except Exception:
        await websocket.close(code=1008)
        return

    await manager.connect(websocket)
    try:
        while True:
            # Server chỉ push data, nhưng vẫn phải gọi receive_text để giữ connection
            # và phát hiện khi client ngắt kết nối
            data = await websocket.receive_text()
            if data == "ping":
                await websocket.send_text("pong")
    except WebSocketDisconnect:
        manager.disconnect(websocket)
