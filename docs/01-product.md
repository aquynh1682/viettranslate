# Product vision & PRD
## Đối tượng
Developer đọc tài liệu tiếng Anh, nhân viên đọc email, người học ngoại ngữ. Job: hiểu nội dung mà không rời app hiện tại.
## Giá trị
Dịch theo lệnh, popup nhanh, mặc định vi, BYOK, không tài khoản. Chỉ truyền đoạn được chọn tới engine đã cấu hình.
## Phạm vi
P1: F01–F09, manual input. P2: F10–F17. P3: F18–F19. P4: F20. Không dịch DOM toàn trang bằng AX; companion riêng. Không thu thập telemetry mặc định.
## Chỉ số nghiệm thu đề xuất
90% tình huống selection trên ma trận app thử nghiệm thành công hoặc có fallback rõ; popup loading p95 <=150ms; không mất clipboard trong bộ test hỗ trợ; không có request khi idle. Đo local, không gửi analytics.
## Personas và stories
DEV: chọn đoạn docs, dịch giữ code; OFFICE: dịch email không tự gửi; LEARNER: xem song ngữ và copy; PRIVACY: chọn engine offline và không fallback cloud. Mỗi story phải có đường lỗi và quyền bị từ chối.
## Không làm MVP
Account, sync, video, dịch toàn website, tự theo dõi selection, OCR, history mặc định.
