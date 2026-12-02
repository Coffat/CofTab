# ☕ CofTab (Coffee Tab)

> **Phần mềm chuyển đổi cửa sổ siêu nhẹ, siêu mượt cho macOS** — Mang trải nghiệm `Alt + Tab` chuẩn Windows lên phím tắt `Command + Tab` của máy Mac.

---

## ✨ Điểm nổi bật

- 🪶 **Siêu nhẹ (Ultra-lightweight)**: Dung lượng toàn bộ ứng dụng chỉ **~584 KB**, không phụ thuộc thư viện bên ngoài (Zero Dependencies).
- ⚡ **Siêu mượt (Ultra-responsive)**: Khởi chạy và phản hồi tức thì (<1ms), sử dụng ít hơn 20MB RAM.
- 🪟 **Quản lý theo Cửa sổ riêng biệt (Window-based)**: Không chỉ chuyển đổi theo App mà duyệt từng cửa sổ độc lập (chuẩn Windows).
- 🔄 **Tự động khôi phục (Auto Restore & Unhide)**: Mở lại ngay tức thì các cửa sổ đang bị thu nhỏ (minimize) hoặc bị ẩn (hidden).
- 🎯 **Chặn & Thay thế Command + Tab**: Tích hợp trực tiếp vào phím `Command + Tab` mặc định của macOS (hoặc tùy chọn `Option + Tab`).
- 🎨 **Giao diện Hybrid hiện đại**:
  - **Chế độ Thẻ (Card Preview)**: Xem trước hình ảnh cửa sổ sắc nét, icon app, tiêu đề và phím tắt nhanh.
  - **Chế độ Thu gọn (Compact List)**: Dành cho trải nghiệm tối giản tuyệt đối và tốc độ cực đại.
- ⌨️ **Phím tắt tiện ích thông minh**:
  - `Tab` / `Shift + Tab` hoặc `Mũi tên`: Di chuyển qua lại giữa các cửa sổ.
  - `W` hoặc `Q`: Đóng ngay cửa sổ đang chọn.
  - `M`: Thu nhỏ cửa sổ đang chọn.
  - `Enter` hoặc nhả `Command`: Chọn và đưa cửa sổ lên trước.
  - `Esc`: Thoát switcher.
  - Hỗ trợ di chuột và bấm trực tiếp nút `x` (đóng), `-` (thu nhỏ).

---

## 🚀 Hướng dẫn cài đặt & Khởi chạy

### 1. Khởi chạy CofTab.app
Ứng dụng đã được biên dịch sẵn tại thư mục dự án:
```bash
open CofTab.app
```
*(Bạn cũng có thể kéo `CofTab.app` vào thư mục `/Applications` để sử dụng hàng ngày)*

### 2. Cấp quyền Trợ năng (Accessibility Permission)
Do macOS bảo vệ rất nghiêm ngặt sự kiện bàn phím toàn cục và việc điều khiển cửa sổ:
1. Khi mở CofTab lần đầu, macOS sẽ hiển thị hộp thoại yêu cầu cấp quyền Trợ năng.
2. Vào **System Settings (Cài đặt hệ thống)** ➔ **Privacy & Security (Quyền riêng tư & Bảo mật)** ➔ **Accessibility (Trợ năng)**.
3. Bật công tắc cho phép **CofTab**.
4. Biểu tượng tách cà phê ☕ trên thanh Menu Bar sẽ hiển thị trạng thái `✓ Quyền Trợ Năng: Đã cấp`.

---

## 🛠️ Biên dịch lại từ mã nguồn (Build from source)

Nếu bạn thực hiện bất kỳ chỉnh sửa nào trong mã nguồn:
```bash
./build_app.sh
```
Lệnh trên sẽ tự động:
1. Biên dịch tối ưu hóa Release bằng `swift build -c release`.
2. Đóng gói cấu trúc `CofTab.app` hoàn chỉnh với `Info.plist` (chạy ẩn ngầm không hiện dock icon).
3. Tự động ký mã ad-hoc (`codesign`) để macOS nhận diện quyền Accessibility.

---

## ⚙️ Cài đặt & Tùy biến

Nhấp vào biểu tượng ☕ trên thanh Menu Bar và chọn **Cài đặt... (⌘,)**:
- **Phím tắt kích hoạt**: Chọn giữa `Command + Tab` (thay thế mặc định) hoặc `Option + Tab` (dùng song song).
- **Chế độ hiển thị**: Bật/tắt chế độ **Compact List** siêu tốc.
- **Không gian làm việc**: Bật/tắt hiển thị cửa sổ trên mọi Màn hình và Spaces.
