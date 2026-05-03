# Hướng dẫn thiết lập Public Tunnel (Sprint 6)

Để ứng dụng di động (Flutter) có thể kết nối với Backend đang chạy trên máy tính của bạn khi ở ngoài mạng Wi-Fi (dùng 4G), chúng ta cần dùng Tunnel.

## Cách 1: Dùng Ngrok (Đơn giản, dễ làm)

1. Tải Ngrok tại: `https://ngrok.com/download`
2. Đăng ký tài khoản và chạy lệnh xác thực (Copy từ Dashboard):
   ```bash
   ngrok config add-authtoken <YOUR_TOKEN>
   ```
3. Mở tunnel cho port 8000 (của FastAPI):
   ```bash
   ngrok http 8000
   ```
4. Copy đường link HTTPS mà Ngrok tạo ra (Ví dụ: `https://abcd-123.ngrok-free.app`).
5. Vào App Flutter, cập nhật biến `server_url` thành đường link này (Lưu ý: Không có dấu `/` ở cuối).
   - Tương tự, WebSocket URL sẽ là: `wss://abcd-123.ngrok-free.app/ws/events`.
   
*(Lưu ý: Bản miễn phí của Ngrok sẽ đổi link mỗi khi bạn tắt bật lại).*

---

## Cách 2: Dùng Cloudflare Tunnel (Miễn phí, Link cố định, Khuyên dùng)

1. Tải cloudflared: `https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/downloads/`
2. Đăng nhập:
   ```bash
   cloudflared tunnel login
   ```
3. Tạo tunnel mới:
   ```bash
   cloudflared tunnel create pbl5-tunnel
   ```
4. Trỏ tunnel vào port 8000 của FastAPI:
   ```bash
   cloudflared tunnel route dns pbl5-tunnel fall-detect.yourdomain.com
   ```
5. Chạy tunnel:
   ```bash
   cloudflared tunnel run --url http://127.0.0.1:8000 pbl5-tunnel
   ```

*(Lưu ý: Yêu cầu bạn phải có một Domain đã thêm vào Cloudflare).*
