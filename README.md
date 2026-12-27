# Sóng Phim 🌊 — bản cá nhân hoá của Tiến, lõi Rust, iPhone + iPad

Cơ chế/tính năng theo Nuvio (GPL-3.0): thư viện, ảnh bìa, điểm đánh giá,
tìm kiếm, chi tiết/tập phim, nguồn phát, phụ đề, xem tiếp đúng chỗ, yêu thích.
Giao diện giữ bố cục quen thuộc, cá nhân hoá nhẹ: sóng gradient tím-xanh,
tiếng Việt, lời chào Tiến, icon sóng. Không thương hiệu upstream trong app.

**Rust làm**: dựng URL + parse manifest/catalog/meta/stream/subtitles, xếp hạng
nguồn phát, chọn/parse phụ đề SRT-VTT, thư viện/yêu thích/xem tiếp/cài đặt,
tìm kiếm không dấu, tập tiếp theo, dịch phụ đề qua API Claude/Gemini
(dựng request, parse response, cache).
**Swift làm**: giao diện SwiftUI, HTTP, AVPlayer, Keychain.

Không kèm nguồn/addon/key nào. Cậu tự thêm URL manifest HTTPS của mình và
(nếu muốn dịch phụ đề) dán API key Claude/Gemini của cậu trong Cài đặt —
key chỉ lưu Keychain trên máy. GPL-3.0, xem LICENSE + NOTICE.

## Cài đặt (IPA chưa ký)
1. GitHub Actions workflow "Build IPA (unsigned)" tự chạy khi push,
   tải artifact `SongPhim-unsigned-ipa`.
2. Cài IPA bằng BariStore/SideInstaller/SideStore trên iPhone/iPad.
3. Mở app → Cài đặt → thêm manifest → Trang chủ hiện thư viện.

## Phát triển
- Lõi Rust: `cargo test -p songphim-core` (9 tests trên host).
- Spec: `specs/001-songphim-rust-ios/`.
