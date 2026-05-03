from fastapi import APIRouter, Depends
from auth import verify_api_key, verify_jwt
from database import get_db_pool
from models.event import DeviceStatusUpdate
from datetime import datetime

router = APIRouter()

@router.post("/status")
async def update_device_status(
    data: DeviceStatusUpdate,
    db=Depends(get_db_pool),
    api_key: str = Depends(verify_api_key)
):
    now_str = datetime.utcnow().isoformat()
    await db.execute(
        """
        INSERT INTO devices (device_id, status, last_seen)
        VALUES (?, ?, ?)
        ON CONFLICT (device_id) DO UPDATE 
        SET status = excluded.status, last_seen = excluded.last_seen
        """,
        (data.device_id, data.status, now_str)
    )
    await db.commit()
    return {"message": "Status updated"}

@router.get("/status")
async def get_device_status(
    db=Depends(get_db_pool),
    username: str = Depends(verify_jwt)
):
    async with db.execute("SELECT device_id, status, last_seen FROM devices") as cursor:
        rows = await cursor.fetchall()
    return [dict(r) for r in rows]
