from fastapi import APIRouter, Depends, HTTPException
from typing import List
import json
import uuid
from datetime import datetime

from auth import verify_api_key, verify_jwt
from database import get_db_pool
from models.event import FallEventCreate, FallEventResponse, FallEventDetail
from services.ws_manager import manager
from services.notifier import send_push_notification

router = APIRouter()

@router.post("/", status_code=201)
async def create_event(
    event: FallEventCreate, 
    db=Depends(get_db_pool),
    api_key: str = Depends(verify_api_key)
):
    snapshot_json = json.dumps(event.snapshot)
    new_id = str(uuid.uuid4())
    now_str = datetime.utcnow().isoformat()
    
    # Lưu vào SQLite
    await db.execute(
        """
        INSERT INTO fall_events (id, device_id, detected_at, confidence, snapshot, created_at)
        VALUES (?, ?, ?, ?, ?, ?)
        """,
        (new_id, event.device_id, event.detected_at.isoformat(), event.confidence, snapshot_json, now_str)
    )
    await db.commit()
    
    # Lấy thông tin vừa lưu
    async with db.execute("SELECT id, device_id, detected_at, confidence, confirmed, created_at FROM fall_events WHERE id = ?", (new_id,)) as cursor:
        row = await cursor.fetchone()
        
    event_dict = dict(row)

    # Push Notification FCM
    async with db.execute("SELECT token FROM fcm_tokens") as cursor:
        tokens = await cursor.fetchall()
        
    token_list = [t["token"] for t in tokens]
    
    await send_push_notification(
        tokens=token_list,
        title="⚠️ CẢNH BÁO TÉ NGÃ",
        body=f"Phát hiện té ngã từ thiết bị {event.device_id}!",
        data={"event_id": event_dict["id"]}
    )

    # Broadcast WebSocket
    await manager.broadcast_event({
        "type": "NEW_FALL_EVENT",
        "data": event_dict
    })

    return {"message": "Event created", "id": event_dict["id"]}

@router.get("/", response_model=List[FallEventResponse])
async def get_events(
    limit: int = 50, 
    offset: int = 0,
    db=Depends(get_db_pool),
    username: str = Depends(verify_jwt)
):
    async with db.execute(
        """
        SELECT id, device_id, detected_at, confidence, confirmed, created_at 
        FROM fall_events 
        ORDER BY detected_at DESC 
        LIMIT ? OFFSET ?
        """,
        (limit, offset)
    ) as cursor:
        rows = await cursor.fetchall()
        
    results = [dict(r) for r in rows]
    return results

@router.get("/{event_id}", response_model=FallEventDetail)
async def get_event_detail(
    event_id: str,
    db=Depends(get_db_pool),
    username: str = Depends(verify_jwt)
):
    async with db.execute("SELECT * FROM fall_events WHERE id = ?", (event_id,)) as cursor:
        row = await cursor.fetchone()
        
    if not row:
        raise HTTPException(status_code=404, detail="Event not found")
    
    d = dict(row)
    if isinstance(d["snapshot"], str):
        d["snapshot"] = json.loads(d["snapshot"])
    return d

@router.patch("/{event_id}")
async def confirm_event(
    event_id: str,
    confirmed: bool,
    db=Depends(get_db_pool),
    username: str = Depends(verify_jwt)
):
    await db.execute(
        "UPDATE fall_events SET confirmed = ? WHERE id = ?",
        (confirmed, event_id)
    )
    await db.commit()
    
    # Kiểm tra xem có update được dòng nào không
    async with db.execute("SELECT changes()") as cursor:
        changes = await cursor.fetchone()
        
    if changes[0] == 0:
        raise HTTPException(status_code=404, detail="Event not found")
        
    return {"message": "Event updated successfully"}
