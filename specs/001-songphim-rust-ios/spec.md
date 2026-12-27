# Spec: Sóng Phim — Nuvio viết lại bằng Rust cho iPhone + iPad
## Vấn đề
Tiến muốn app xem phim kiểu Nuvio (thư viện, ảnh bìa, điểm đánh giá, phụ đề, xem tiếp đúng chỗ) nhưng viết lại bằng Rust, cá nhân hoá, nhẹ/mượt, chạy iPhone + iPad.
## Giải pháp
Lõi Rust (thư viện, tiến trình xem, chọn phụ đề, giao thức addon manifest/catalog/meta/stream/subtitles tương thích Stremio như Nuvio dùng) + vỏ SwiftUI mỏng universal, phát bằng AVPlayer.
## User stories
1. Là Tiến, tôi mở app thấy lời chào và hàng Xem tiếp để coi tiếp đúng chỗ dở.
2. Là Tiến, tôi thêm addon bằng URL manifest của riêng tôi để có catalog/meta/stream/subtitles.
3. Là Tiến, tôi duyệt thư viện có ảnh bìa + điểm đánh giá, tìm kiếm, lọc phim/series.
4. Là Tiến, tôi mở chi tiết, chọn nguồn phát và phụ đề ưu tiên tiếng Việt rồi tiếng Anh.
5. Là Tiến, tôi lưu danh sách yêu thích và tiến trình xem trên máy.
## Quyết định triển khai
- Lõi Rust thuần, test được trên host; FFI C-ABI JSON cho Swift.
- Không kèm addon/nguồn nào; manifest do người dùng tự nhập, chỉ HTTPS.
- UI: sóng gradient tím-xanh, nền tối sạch, futuristic/space nhẹ, không icon chữ T.
## Kiểm thử
cargo test lõi: parse manifest, dựng URL addon, chọn phụ đề, resume/continue-watching, thư viện.
## Ngoài phạm vi
Đồng bộ đám mây, tài khoản, nguồn nội dung, DRM, tải offline ở bản đầu.

## Cập nhật 28/12/2026 (Tiến chốt)
- Phần nào làm được bằng Rust thì làm bằng Rust; còn lại theo cơ chế/tính năng
  của mã nguồn Nuvio. Cá nhân hoá chỉ ở giao diện và không cần thay đổi nhiều:
  giữ bố cục thư viện quen thuộc, sóng gradient, tiếng Việt, lời chào, icon,
  tên Sóng Phim. Ưu tiên tính năng/phát phim hơn thiết kế lại.
- Rust: dựng URL + parse manifest/catalog/meta/stream/subtitles, xếp hạng
  nguồn phát, chọn/parse phụ đề SRT-VTT, thư viện/yêu thích/xem tiếp/cài đặt,
  tìm kiếm không dấu, tập tiếp theo, dịch phụ đề (dựng request Claude/Gemini,
  parse response, cache). Swift: UI, HTTP URLSession, AVPlayer, Keychain.
- Dịch phụ đề: bật/tắt, chọn Claude/Gemini, key của Tiến dán trong Cài đặt,
  lưu Keychain trên máy, không vào IPA/repo/state.
