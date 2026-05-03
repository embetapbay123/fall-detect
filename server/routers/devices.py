from fastapi import APIRouter, Depends
from auth import verify_api_key, verify_jwt
from database import get_db_pool
from models.event import DeviceStatusUpdate

router = APIRouter()

@router.post("/status")
async def update_device_status(
    data: DeviceStatusUpdate,
    pool=Depends(get_db_pool),
    api_key: str = Depends(verify_api_key)
):
    async with pool.acquire() as conn:
        await conn.execute(
            """
            INSERT INTO devices (device_id, status, last_seen)
            VALUES ($1, $2, NOW())
            ON CONFLICT (device_id) DO UPDATE 
            SET status = EXCLUDED.status, last_seen = EXCLUDED.last_seen
            """,
            data.device_id, data.status
        )
    return {"message": "Status updated"}

@router.get("/status")
async def get_device_status(
    pool=Depends(get_db_pool),
    username: str = Depends(verify_jwt)
):
    async with pool.acquire() as conn:
        rows = await conn.fetch("SELECT device_id, status, last_seen FROM devices")
        return [dict(r) for r in rows]
