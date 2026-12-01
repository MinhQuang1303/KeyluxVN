# KEYLUX VN

Keylux VN là phần mềm điều khiển và tùy chỉnh LED RGB bàn phím, do **Do Minh
Quang** phát triển và duy trì. Dự án giữ nguyên giao thức HID và firmware bàn
phím; các giấy phép và thông báo bản quyền của mã nguồn kế thừa được giữ trong
các tệp giấy phép đi kèm.

- **Phiên bản:** 1.0.0
- **Developer & Maintainer:** Do Minh Quang
- **GitHub:** [MinhQuang1303](https://github.com/MinhQuang1303)
- **Repository:** [MinhQuang1303/KeyluxVN](https://github.com/MinhQuang1303/KeyluxVN)
- **Nền tảng:** Windows 10/11 64-bit; mã nguồn còn hỗ trợ Linux và macOS theo
  khả năng hiện có.
- **Ngôn ngữ mặc định:** Tiếng Việt; có thể đổi sang Tiếng Anh trong Cài đặt.
- **Giấy phép:** MIT hoặc Apache-2.0. Font Noto Sans được phân phối theo OFL;
  xem các tệp giấy phép đi kèm.

## Tính năng

- Nhận diện thiết bị, kết nối/ngắt kết nối và chọn bàn phím.
- Điều khiển màu RGB từng phím, độ sáng, tốc độ khung hình và các hiệu ứng.
- Hiệu ứng dựng sẵn, script Rhai, trình tạo animation theo keyframe và
  composition nhiều lớp.
- Nhập ảnh/GIF thành animation; nhập và xuất composition `.klx`.
- Hỗ trợ bàn phím OpenRGB qua SDK server riêng đang chạy trên máy.
- Lưu cấu hình, hiệu chỉnh màu theo thiết bị, chạy cùng Windows, khay hệ thống
  và tiếp tục chạy nền theo tùy chọn.

## Bàn phím tương thích

**AULA F75 `258a:010c`** là thiết bị có đường điều khiển native được xác minh
trên phần cứng. Biến thể AULA F75 Wired `1a2c:9407` được nhận diện nhưng giao
thức điều khiển LED chưa được hỗ trợ.

Keylux VN cũng có backend OpenRGB cho các thiết bị có chế độ Direct và danh
sách LED phù hợp. Danh sách tham chiếu gồm 15 bàn phím cơ của Corsair, Razer,
ASUS, Logitech và HyperX, cùng SteelSeries Apex Pro TKL Gen 3 và Razer Huntsman
V3 Pro. Đây là các thiết bị được liệt kê trong dữ liệu OpenRGB 1.0rc3; **chưa
có kiểm thử phần cứng thực tế bằng Keylux VN**. Tương thích phụ thuộc đúng mẫu,
firmware, phiên bản OpenRGB và kết nối. Không suy rộng hỗ trợ cho biến thể khác.

Xem [hướng dẫn tương thích và thiết lập OpenRGB](docs/KEYBOARDS.md) để biết
VID:PID, giới hạn và quy trình kết nối. Kiểm thử tự động giao thức không thay
thế việc thử LED và khả năng gõ phím trên từng bàn phím thật.

## Tải và cài đặt Windows

Tải bản phát hành tại [GitHub Releases](https://github.com/MinhQuang1303/KeyluxVN/releases).
Chọn `Keylux-VN-Setup-x64.exe` để cài đặt hoặc
`Keylux-VN-Portable-x64.zip` để chạy bản portable. Bộ cài cài theo tài khoản
người dùng, cho chọn thư mục, tạo lối tắt Start Menu và tùy chọn lối tắt Desktop.
Không cần cài Rust, Cargo, Git hay công cụ lập trình để sử dụng.

Keylux VN xuất hiện trong danh sách ứng dụng đã cài đặt của Windows và hỗ trợ
nâng cấp tại chỗ. Khi gỡ cài đặt, chọn giữ hoặc xóa dữ liệu cá nhân. Dữ liệu
được lưu riêng tại `%APPDATA%\keylux-vn`, không dùng chung với Keylux gốc.
Thoát các bản chạy portable trước khi mở một bản cài khác. Không chạy Keylux
gốc và Keylux VN đồng thời trên cùng bàn phím vì hai ứng dụng có thể tranh quyền
điều khiển thiết bị.

## Sử dụng

1. Mở Keylux VN và kết nối bàn phím.
2. Trong **Cài đặt → Bàn phím**, chọn thiết bị hoặc quét lại.
3. Với bàn phím OpenRGB, mở OpenRGB, bật SDK Server (mặc định
   `127.0.0.1:6742`), bật kết nối OpenRGB trong Keylux VN và quét thiết bị.
4. Chọn hiệu ứng ở **Phát**; vào **Tạo** để chỉnh keyframe hoặc composition.
5. Dùng **Cài đặt** để đổi ngôn ngữ, giao diện, khởi động cùng Windows, chạy
   trong khay hệ thống hoặc điều chỉnh hành vi khi đóng cửa sổ.

Ứng dụng chỉ điều khiển một bàn phím tại một thời điểm. Hỗ trợ đầu thu không dây
của thiết bị bên thứ ba tùy thuộc OpenRGB. Thông tin chi tiết về giới hạn giao
thức và cách chẩn đoán nằm trong thư mục [docs](docs/).

## Build từ mã nguồn

Cần Rust stable, Cargo và toolchain native phù hợp. Trên Windows cần MSVC x64;
trên Linux cần GTK 3, HID và các thư viện hệ thống. Trên Debian/Ubuntu:

```bash
sudo apt install libgtk-3-dev libxdo-dev libudev-dev libusb-1.0-0-dev pkg-config
```

Trên Windows cài Visual Studio Build Tools với workload C++; trên macOS cài
Xcode Command Line Tools. Các lệnh kiểm tra cơ bản:

```powershell
cargo fmt --all -- --check
cargo check --workspace --locked
cargo clippy --workspace --all-targets --locked -- -D warnings
cargo test --workspace --locked
cargo build --release --locked
```

Trên Windows, cài Visual Studio Build Tools với workload C++ và [Inno Setup
6 trở lên](https://jrsoftware.org/isdl.php), sau đó chạy:

```powershell
.\packaging\windows\build-installer.ps1
```

Script tạo `dist\Keylux-VN-Setup-x64.exe`,
`dist\Keylux-VN-Portable-x64.zip` và `dist\SHA256SUMS.txt`. Nếu thiếu Inno
Setup, script vẫn có thể tạo bản portable và checksum nhưng không tạo Setup.exe;
cài Inno Setup từ trang chính thức rồi chạy lại. Có thể chạy
`.\packaging\windows\test-installer.ps1 -Installer .\dist\Keylux-VN-Setup-x64.exe`
để kiểm tra cài mới, nâng cấp, shortcut, giao diện tiếng Việt và gỡ cài đặt.
Test chuyển dữ liệu ứng dụng sang một thư mục APPDATA tạm, xác minh SHA-256 dữ
liệu thật không đổi, rồi dọn thư mục thử nghiệm. Cần đóng Keylux VN và bảo đảm
không có shortcut Keylux VN sẵn trên Desktop hoặc Start Menu; test tạm ghi đăng
ký khởi động trong HKCU rồi khôi phục giá trị trước đó.

### NixOS

Flake cung cấp gói, effects và module NixOS:

```bash
nix build
nix run . -- list
nix run . -- devices --native
nix develop
```

Để dùng module từ flake hệ thống, khai báo input
`github:MinhQuang1303/KeyluxVN`, thêm `inputs.keylux.nixosModules.default` vào
danh sách module và bật `programs.keylux.enable = true`. Quy tắc quyền thiết bị
chỉ áp dụng cho đường điều khiển AULA native.

## Báo lỗi

Tạo [GitHub Issue](https://github.com/MinhQuang1303/KeyluxVN/issues) và cung cấp
phiên bản ứng dụng, phiên bản Windows/OpenRGB, mẫu bàn phím và các bước tái hiện.
Không đính kèm token, dữ liệu cá nhân hoặc tệp cấu hình nhạy cảm. Với lỗi nhận
diện AULA, xem [hướng dẫn chẩn đoán F75](docs/F75-WIRED.md).

## Nhà phát triển

**Do Minh Quang** — Developer & Maintainer, Keylux VN

GitHub: [github.com/MinhQuang1303](https://github.com/MinhQuang1303)

Repository: [github.com/MinhQuang1303/KeyluxVN](https://github.com/MinhQuang1303/KeyluxVN)

## Mã nguồn kế thừa và giấy phép

Keylux VN kế thừa và chỉnh sửa mã nguồn mở từ [Keylux](https://github.com/SibteProf/keylux).
Thông tin tác giả và bản quyền của mã nguồn kế thừa được giữ theo giấy phép áp
dụng; phần phát triển và duy trì Keylux VN do Do Minh Quang thực hiện. Xem
[LICENSE-MIT](LICENSE-MIT), [LICENSE-APACHE](LICENSE-APACHE) và giấy phép tài
nguyên bên thứ ba trong `crates/aula-app/assets`.
