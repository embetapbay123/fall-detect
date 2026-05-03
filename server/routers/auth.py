from fastapi import APIRouter, Depends, HTTPException
from fastapi.security import OAuth2PasswordRequestForm
from auth import create_access_token, verify_jwt
from database import get_db_pool
from models.event import FCMTokenRequest

router = APIRouter()

@router.post("/login")
async def login(form_data: OAuth2PasswordRequestForm = Depends()):
    # Giả lập xác thực đơn giản cho PBL5
    if form_data.username == "admin" and form_data.password == "admin":
        access_token = create_access_token(data={"sub": form_data.username})
        return {"access_token": access_token, "token_type": "bearer"}
    raise HTTPException(status_code=400, detail="Incorrect username or password")

@router.post("/fcm-token")
async def register_fcm_token(
    data: FCMTokenRequest,
    pool=Depends(get_db_pool),
    username: str = Depends(verify_jwt)
):
    async with pool.acquire() as conn:
        await conn.execute(
            """
            INSERT INTO fcm_tokens (user_id, token) 
            VALUES ($1, $2)
            ON CONFLICT (token) DO NOTHING
            """,
            username, data.token
        )
    return {"message": "FCM Token registered successfully"}
