# Sóng Phim 🌊 — Nuvio viết lại bằng Rust cho iPhone + iPad

Bản cá nhân hoá cho Tiến: giao diện tiếng Việt, lời chào, sóng gradient tím-xanh,
lõi Rust (thư viện, xem tiếp đúng chỗ, chọn phụ đề Việt/Anh, giao thức addon
manifest/catalog/meta/stream/subtitles), vỏ SwiftUI universal iPhone + iPad.
Không kèm nguồn/addon nào — cậu tự thêm URL manifest của mình trong Cài đặt.
GPL-3.0, xem LICENSE + NOTICE.

## Cài đặt (IPA chưa ký)
1. Đẩy mã nguồn lên GitHub, vào tab Actions chạy workflow "Build IPA (unsigned)",
   tải artifact `SongPhim-unsigned-ipa`.
   (Máy VM của Friday không có Xcode nên không build IPA tại chỗ được.)
2. Cài IPA bằng SideStore/BariStore/SideInstaller trên iPhone/iPad như app thường.
3. Mở app, vào Cài đặt, dán URL manifest addon của cậu, bấm "Lưu và tải thư viện".

## Phát triển
- Lõi Rust: `cargo test` (test trên host).
- Spec: `specs/001-songphim-rust-ios/` (Spec Kit + hiến chương ở `.specify/memory/`).

## Trạng thái trung thực
Lõi Rust đã test trên host. IPA chưa build và app chưa test trên iPhone/iPad thật.
