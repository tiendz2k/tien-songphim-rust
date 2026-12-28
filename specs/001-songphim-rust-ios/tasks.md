# Tasks
- [x] Nghiên cứu cơ chế Nuvio (addon protocol Stremio, library/artwork/ratings/subtitles/resume)
- [x] Spec + constitution
- [x] Lõi Rust mở rộng + 9 tests (manifest/catalog/meta/stream/subtitles,
      xếp hạng nguồn, cues SRT/VTT, thư viện, tìm không dấu, dịch Claude/Gemini + cache)
- [x] Vỏ SwiftUI: Trang chủ/Xem tiếp, Tìm kiếm, Thư viện, Chi tiết/tập/nguồn,
      AVPlayer + phụ đề overlay + resume, Cài đặt addon/chất lượng/dịch API
- [x] Nối static lib Rust vào app (FFI songphim_call), workflow test + build IPA
- [ ] Test trên iPhone/iPad thật của Tiến (phát phim, phụ đề, dịch API với key thật)
- [x] Parity tiếp: bảng Video MPV (Native EDR/SDR/tương thích/tùy chỉnh, HDR auto,
      tone mapping Auto/BT.2390/Mobius/Reinhard/Hable/Gamma/Clip), tốc độ phát,
      chọn track phụ đề/âm thanh, độ trễ + cỡ chữ phụ đề (lõi Rust player_options/tracks)
- [x] Catalog phân trang (skip) + lọc thể loại, đánh dấu đã xem + mục Đã xem,
      nút Trailer, lưới thư viện thích ứng iPad
- Không làm: phát torrent/P2P/debrid từ addon phim lậu (nguồn torrent vẫn ghi rõ chưa phát được)
