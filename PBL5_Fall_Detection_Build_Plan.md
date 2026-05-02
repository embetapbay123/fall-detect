# PBL5 — DA KTMT
# Fall Detection System
## Build Plan — v2.1 (Local Hub + Tunnel)

**Phiên bản:** 2.1  
**Trạng thái:** Approved cho quá trình code

---

## 1. Tổng quan hệ thống
Hệ thống được thiết kế theo mô hình **Local Hub**, sử dụng chính Laptop/PC để xử lý AI và đóng vai trò làm Server, sau đó dùng Tunnel để public ra Internet cho điện thoại kết nối.

Hệ thống gồm 3 tầng:

| Tầng | Thành phần | Nhiệm vụ chính |
| :--- | :--- | :--- |
| **IoT** | ESP32 + MPU6050 | Đọc cảm biến **50Hz**, lọc EKF, publish data qua MQTT nội bộ (LAN). |
| **Central Hub** | Laptop / PC | Chạy MQTT Broker + AI Detect + Database + FastAPI Server. Tất cả trên 1 máy. |
| **Client** | Flutter App | Kết nối Hub qua Internet (nhờ Tunnel) hoặc LAN, hiển thị cảnh báo realtime. |

### Luồng dữ liệu chính
```
ESP32 (50Hz)
  → MQTT (LAN)
    → Laptop: Edge AI nhận data, gắn timestamp, detect ngã
      → (nếu ngã) HTTP POST localhost:8000 → FastAPI lưu DB
        → WebSocket broadcast → Flutter App hiện popup
        → FCM push → Điện thoại nhận notification
```

### Điểm thiết kế quan trọng
* **Miễn phí hoàn toàn:** Không cần thuê VPS, không cần thẻ VISA.
* **AI chạy tại chỗ:** Detect được ngã dù mất internet. Chỉ cần LAN giữa ESP32 và Laptop.
* **Tách biệt AI module:** Chỉ cần sửa `edge/detector.py` để swap model, không ảnh hưởng phần còn lại.
* **Demo từ xa:** Nhờ Cloudflare Tunnel, App Flutter dùng 4G vẫn nhận được cảnh báo.

---

## 2. Hạ tầng & phần mềm (Central Hub — Laptop)

### 2.1 Các service chạy trên Laptop

| Service | Vai trò | Port |
| :--- | :--- | :--- |
| **Mosquitto** | MQTT Broker nhận data từ ESP32 | 1883 |
| **PostgreSQL** | Lưu trữ lịch sử event và snapshot | 5432 |
| **FastAPI (Uvicorn)** | Web API + WebSocket server | 8000 |
| **Cloudflare Tunnel** | Tạo HTTPS URL public trỏ về port 8000 | — |

### 2.2 Stack lập trình

| Module | Thư viện | Ghi chú |
| :--- | :--- | :--- |
| Edge AI (`/edge`) | paho-mqtt, numpy, scipy | Subscribe MQTT, detect ngã, POST lên localhost |
| Backend (`/server`) | FastAPI, uvicorn, asyncpg, firebase-admin | API, WebSocket, FCM push |
| App (`/flutter_app`) | flutter_riverpod, dio, web_socket_channel, fl_chart, firebase_messaging, go_router | iOS & Android |

---

## 3. Edge AI Processor (`/edge`)

### 3.1 Luồng xử lý
1. `mqtt_subscriber.py` kết nối `mqtt://localhost:1883`, subscribe topic `esp32/mpu6050/data`.
2. Nhận JSON payload từ ESP32, **Edge tự gắn timestamp** tại thời điểm nhận (không cần NTP trên ESP32).
3. `buffer.py` lưu sample vào deque `maxlen=250` (5 giây × 50Hz).
4. `detector.py` phân tích sample mới + buffer → trả `True` nếu phát hiện ngã.
5. Nếu `True` → `publisher.py` gửi `POST http://localhost:8000/events` kèm toàn bộ snapshot 250 samples.
6. Cooldown 10 giây sau mỗi lần detect.
7. Subscribe thêm `esp32/status` (LWT) → khi nhận "offline"/"online", gọi `POST http://localhost:8000/devices/status`.

### 3.2 ESP32 Payload format (MQTT JSON)
```json
{
  "accX": 0.12, "accY": -0.03, "accZ": 0.98,
  "amag": 0.99,
  "angleX": 2.1, "angleY": -1.3,
  "temp": 26.5
}
```
> Timestamp KHÔNG nằm trong payload của ESP32. Edge sẽ tự gắn khi nhận được.

### 3.3 Detector interface (AI hook)
```python
# edge/detector.py — AI team chỉ cần sửa file này
class FallDetector:
    def __init__(self, config: dict):
        # Load model weights tại đây (TensorFlow / PyTorch)
        pass

    def analyze(self, sample: dict, buffer: list[dict]) -> bool:
        """
        sample: dict mới nhất {accX, accY, accZ, amag, angleX, angleY}
        buffer: list 250 samples gần nhất (5 giây)
        return: True nếu phát hiện té ngã
        """
        return self._rule_based(sample)

    def _rule_based(self, s: dict) -> bool:
        return s["amag"] > 2.5 and abs(s["angleX"]) > 60
```

### 3.4 Event payload gửi lên Backend
```json
{
  "device_id": "esp32_01",
  "detected_at": "2025-05-10T14:32:01.123Z",
  "confidence": 0.92,
  "snapshot": [
    {"t": 0, "accX": 0.12, "accY": -0.03, "accZ": 0.98, "amag": 0.99, "angleX": 2.1, "angleY": -1.3},
    "... (250 samples)"
  ]
}
```

---

## 4. Backend — FastAPI (`/server`)

### 4.1 Database Schema (PostgreSQL)
```sql
CREATE TABLE fall_events (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  device_id    TEXT NOT NULL,
  detected_at  TIMESTAMPTZ NOT NULL,
  confidence   FLOAT,
  confirmed    BOOLEAN DEFAULT NULL,   -- NULL=chờ, TRUE=xác nhận, FALSE=bỏ qua
  snapshot     JSONB,                  -- 250 samples từ Edge
  created_at   TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE devices (
  device_id    TEXT PRIMARY KEY,
  status       TEXT DEFAULT 'offline', -- 'online' hoặc 'offline'
  last_seen    TIMESTAMPTZ
);

CREATE TABLE fcm_tokens (
  id           SERIAL PRIMARY KEY,
  user_id      TEXT NOT NULL,
  token        TEXT NOT NULL UNIQUE,
  created_at   TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX ON fall_events (detected_at DESC);
CREATE INDEX ON fall_events (device_id, detected_at DESC);
```

### 4.2 API Endpoints

| Method | Endpoint | Auth | Mô tả |
| :--- | :--- | :--- | :--- |
| `POST` | `/events` | API Key | Edge gửi event té ngã (kèm snapshot 250 samples) |
| `GET` | `/events` | JWT | Flutter lấy danh sách lịch sử (phân trang) |
| `GET` | `/events/{id}` | JWT | Chi tiết 1 event + snapshot |
| `PATCH` | `/events/{id}` | JWT | Xác nhận event (confirmed = true/false) |
| `POST` | `/devices/status` | API Key | **Edge** báo trạng thái ESP32 (online/offline từ LWT) |
| `GET` | `/devices/status` | JWT | Flutter lấy trạng thái thiết bị |
| `POST` | `/auth/login` | None | Đăng nhập, trả JWT token |
| `POST` | `/users/fcm-token` | JWT | Flutter gửi FCM device token để nhận push |
| `GET` | `/health` | None | Health check |
| `WS` | `/ws/events` | JWT (query) | Realtime push khi có event mới |

### 4.3 Xác thực (Auth)

| Client | Cơ chế | Ghi chú |
| :--- | :--- | :--- |
| Edge AI | API Key (header `X-API-Key`) | Key cố định, lưu trong `edge/config.py` |
| Flutter App | JWT (header `Authorization: Bearer <token>`) | Login bằng username/password, expire 24h |

---

## 5. Flutter App (`/flutter_app`)

### 5.1 Màn hình

| Màn hình | Route | Chức năng |
| :--- | :--- | :--- |
| Login | `/login` | Đăng nhập → lưu JWT → gọi `POST /users/fcm-token` |
| Dashboard | `/` | Trạng thái device, event mới nhất |
| Event List | `/events` | Danh sách sự kiện, lọc theo ngày |
| Event Detail | `/events/:id` | Chart snapshot 5 giây (fl_chart), nút xác nhận |
| Alert Popup | overlay | Hiện khi WebSocket nhận event mới |
| Settings | `/settings` | **Cấu hình Server URL** (Tunnel URL), đăng xuất |

> **Quan trọng:** Server URL được nhập ở màn hình Settings (không fix cứng trong code) → khi Tunnel URL thay đổi, chỉ cần sửa trong App.

### 5.2 Kết nối
* App gọi API qua URL do Cloudflare Tunnel cấp (VD: `https://pbl5-fall.trycloudflare.com`).
* Nếu demo LAN: nhập thẳng `http://192.168.x.x:8000` vào Settings.

---

## 6. ESP32 Firmware

* **Tần số:** 50Hz (20ms/lần).
* **MQTT Broker:** IP LAN của Laptop (VD: `192.168.1.15:1883`).
* **Topic data:** `esp32/mpu6050/data`
* **LWT (Last Will Testament):**
  ```cpp
  // Trước khi connect:
  client.setWill("esp32/status", "offline", false, 1);
  // Sau khi connect thành công:
  client.publish("esp32/status", "online");
  ```

---

## 7. Cấu trúc Repo

```
fall-detection/
├── edge/                       # Python — Edge AI Processor
│   ├── main.py                 # Entry point
│   ├── config.py               # MQTT host, API URL, thresholds
│   ├── mqtt_subscriber.py      # Kết nối Mosquitto, nhận data
│   ├── buffer.py               # Rolling buffer 250 samples
│   ├── detector.py             # ← AI MODEL THAY VÀO ĐÂY
│   ├── publisher.py            # HTTP POST event lên FastAPI
│   └── requirements.txt
├── server/                     # Python — FastAPI Backend
│   ├── main.py                 # FastAPI app
│   ├── config.py               # DB URL, JWT secret, API key
│   ├── database.py             # PostgreSQL connection pool
│   ├── auth.py                 # API Key + JWT logic
│   ├── routers/
│   │   ├── events.py
│   │   ├── devices.py
│   │   └── ws.py
│   ├── services/
│   │   ├── notifier.py         # FCM push
│   │   └── ws_manager.py       # WebSocket pool
│   └── requirements.txt
├── flutter_app/                # Dart — Flutter mobile app
│   ├── lib/
│   │   ├── main.dart
│   │   ├── core/               # api_client, ws_client, auth
│   │   ├── features/           # dashboard, events, settings
│   │   └── widgets/            # alert_overlay, snapshot_chart
│   └── pubspec.yaml
├── esp32/                      # C++ — Arduino/PlatformIO firmware
│   └── src/main.cpp
├── infra/                      # Cấu hình hạ tầng
│   ├── mosquitto.conf
│   └── migrations/init.sql
└── README.md
```

---

## 8. Sprint Plan

| Sprint | Thời gian | Mục tiêu | Tiêu chí hoàn thành |
| :--- | :--- | :--- | :--- |
| **Sprint 1** | 3-4 ngày | Setup Laptop + ESP32 | Mosquitto chạy, ESP32 gửi data 50Hz, `mosquitto_sub` thấy data chạy liên tục |
| **Sprint 2** | 3-4 ngày | Edge AI Processor | Nhận MQTT, buffer 250, rule-based detect in ra terminal khi lắc mạnh ESP32 |
| **Sprint 3** | 4-5 ngày | FastAPI Backend | DB tạo xong, API hoạt động, Cloudflare Tunnel chạy, `curl` từ điện thoại thấy response |
| **Sprint 4** | 4-5 ngày | Flutter App | Login, Event List, WebSocket popup, FCM push notification hoạt động |
| **Sprint 5** | 3-4 ngày | Tích hợp AI Model | Thay `detector.py` sang ML model, đánh giá accuracy |
| **Sprint 6** | 2-3 ngày | Testing + Demo | End-to-end test, fix bug, chuẩn bị kịch bản báo cáo |

---

## 9. Rủi ro & Giải pháp

| Rủi ro | Mức độ | Giải pháp |
| :--- | :--- | :--- |
| Ngrok đổi URL mỗi lần restart | Trung bình | Dùng **Cloudflare Tunnel** (URL cố định miễn phí), hoặc để URL ở Settings App |
| Laptop bị sleep khi báo cáo | Trung bình | Cài Never Sleep. Nếu mạng trường chặn tunnel → fallback dùng IP LAN |
| Đổi môi trường WiFi, ESP32 mất kết nối | Cao | Mang theo **Router WiFi bỏ túi** hoặc phát WiFi từ điện thoại, cố định IP |
| False positive (detect nhầm) | Cao | Nút "Bỏ qua" trong App, thu thập data cải thiện model |
| False negative (bỏ sót ngã) | Cao | Tune threshold, cải thiện AI ở Sprint 5 |
| Mất internet khi Edge detect ngã | Thấp | Edge ghi log lỗi, chấp nhận mất event (giữ hệ thống đơn giản) |
