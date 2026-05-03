from pydantic import BaseModel
from typing import List, Optional, Dict
from datetime import datetime

class FallEventCreate(BaseModel):
    device_id: str
    detected_at: datetime
    confidence: float
    snapshot: List[Dict]

class FallEventResponse(BaseModel):
    id: str
    device_id: str
    detected_at: datetime
    confidence: float
    confirmed: Optional[bool]
    created_at: datetime

class FallEventDetail(FallEventResponse):
    snapshot: List[Dict]

class DeviceStatusUpdate(BaseModel):
    device_id: str
    status: str

class FCMTokenRequest(BaseModel):
    token: str
