from fastapi import APIRouter, Depends, HTTPException
from typing import List
import json

from auth import verify_api_key, verify_jwt
from database import get_db_pool
from models.event import FallEventCreate, FallEventResponse, FallEventDetail
from services.ws_manager import manager
from services.notifier import send_push_notification

router = APIRouter()

@router.post("/", status_code=201)
async def create_event(
    event: FallEventCreate, 
    pool=Depends(get_db_pool),
    api_key: str = Depends(verify_api_key)
):
    snapshot_json = json.dumps(event.snapshot)
    
    async with pool.acquire() as conn:
        # Lưu vào Database
        row = await conn.fetchrow(
            """
            INSERT INTO fall_events (device_id, detected_at, confidence, snapshot)
            VALUES ($1, $2, $3, $4)
            RETURNING id, device_id, detected_at, confidence, confirmed, created_at
            """,
            event.device_id, event.detected_at, event.confidence, snapshot_json
        )
        
        event_dict = dict(row)
        event_dict["id"] = str(event_dict["id"])
        event_dict["detected_at"] = event_dict["detected_at"].isoformat()
        event_dict["created_at"] = event_dict["created_at"].isoformat()

        # Push Notification FCM
        tokens = await conn.fetch("SELECT token FROM fcm_tokens")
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
    pool=Depends(get_db_pool),
    username: str = Depends(verify_jwt)
):
    async with pool.acquire() as conn:
        rows = await conn.fetch(
            """
            SELECT id, device_id, detected_at, confidence, confirmed, created_at 
            FROM fall_events 
            ORDER BY detected_at DESC 
            LIMIT $1 OFFSET $2
            """,
            limit, offset
        )
        # convert uuid to str
        results = []
        for r in rows:
            d = dict(r)
            d["id"] = str(d["id"])
            results.append(d)
        return results

@router.get("/{event_id}", response_model=FallEventDetail)
async def get_event_detail(
    event_id: str,
    pool=Depends(get_db_pool),
    username: str = Depends(verify_jwt)
):
    async with pool.acquire() as conn:
        row = await conn.fetchrow(
            "SELECT * FROM fall_events WHERE id = $1::uuid", event_id
        )
        if not row:
            raise HTTPException(status_code=404, detail="Event not found")
        
        d = dict(row)
        d["id"] = str(d["id"])
        # parse jsonb snapshot to list
        if isinstance(d["snapshot"], str):
            d["snapshot"] = json.loads(d["snapshot"])
        return d

@router.patch("/{event_id}")
async def confirm_event(
    event_id: str,
    confirmed: bool,
    pool=Depends(get_db_pool),
    username: str = Depends(verify_jwt)
):
    async with pool.acquire() as conn:
        result = await conn.execute(
            "UPDATE fall_events SET confirmed = $1 WHERE id = $2::uuid",
            confirmed, event_id
        )
        if result == "UPDATE 0":
            raise HTTPException(status_code=404, detail="Event not found")
        return {"message": "Event updated successfully"}
