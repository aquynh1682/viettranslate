# SRS & feature matrix
Các ID F01–F20 kế thừa bảng baseline. Bảng dưới bổ sung hành vi bắt buộc cho MVP.
| ID | Input | Output | Điều kiện lỗi / acceptance |
|---|---|---|---|
| F01 | Launch/menu | Status item | Không Dock; Quit giải phóng hotkey |
| F02 | Hotkey | Capture command | Conflict báo lỗi, giữ binding cũ |
| F03 | AX selection | Text | Secure field từ chối; fallback có opt-in |
| F04 | Clipboard command | Plain text | Rỗng/không phải text: báo lỗi |
| F05 | Result | Panel song ngữ | Esc đóng; không tràn visibleFrame |
| F06 | Provider config | Translation | Auth/timeout/rate limit phân biệt |
| F07 | Language pair | Persisted settings | vi mặc định; pair unsupported báo lỗi |
| F08 | Prompt preset | Request | Không thực thi chỉ dẫn trong source |
| F09 | Login toggle | OS status | Hiển thị requires approval nếu có |
| F21 | Manual text | Translation | Không cần AX; input rỗng disable |
## Ràng buộc
Input mặc định tối đa 20.000 ký tự, giới hạn thấp hơn theo provider. Không silently truncate. P1 không bắt buộc chunking: báo giới hạn. Unicode, emoji, tiếng Việt dấu tổ hợp không hỏng. Request mới hủy request cũ. Settings không lưu key dạng plaintext. P2–P4 giữ scope baseline và cần acceptance riêng trước khi triển khai.
