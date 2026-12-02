# CofTab - Project Specification & Architecture

## 1. Mục tiêu (Objective)
Xây dựng một ứng dụng macOS **siêu nhẹ, siêu mượt** mang tên **CofTab** (Coffee Tab) nhằm thay thế và nâng cấp trải nghiệm `Command + Tab` mặc định của macOS thành cơ chế **Alt + Tab chuẩn phong cách Windows**:
- Quản lý và chuyển đổi trực tiếp theo **từng cửa sổ riêng lẻ** (Window-based) thay vì chỉ theo ứng dụng (App-based).
- Tự động mở lại (restore/unhide) các cửa sổ đang thu nhỏ (minimized) hoặc đang bị ẩn (hidden).
- Tối ưu hóa hiệu năng tối đa: phản hồi tức thì (<1ms), sử dụng ít RAM (<25MB), không lag giật.

---

## 2. Các quyết định thiết kế đã thống nhất (/grill-me Alignment)

| Thành phần | Quyết định kỹ thuật |
| :--- | :--- |
| **Mô hình chuyển đổi** | **Window-based MRU**: Duyệt danh sách cửa sổ theo thứ tự sử dụng gần nhất. Hỗ trợ đầy đủ cửa sổ thường, minimized, hidden. |
| **Phím tắt kích hoạt** | **Command + Tab** trực tiếp (chặn switcher mặc định của macOS qua `CGEventTap`). Cung cấp tùy chọn đổi sang `Option + Tab` linh hoạt. |
| **Giao diện (UI Style)** | **Hybrid**: Mặc định hiển thị thẻ Card trực quan gồm Live Thumbnail Preview + App Icon + Tên cửa sổ. Có tùy chọn chuyển sang **Compact List** (chỉ Icon + Tên) cho máy cấu hình tiết kiệm. |
| **Không gian làm việc (Spaces & Displays)** | Hỗ trợ xem toàn bộ cửa sổ trên mọi Màn hình và Spaces, tự chuyển đổi mượt mà. Có nút lọc theo Screen/Space hiện tại. |
| **Thao tác nhanh (Productivity)** | - Điều hướng: `Tab` / `Shift+Tab`, phím mũi tên `←` `→` `↑` `↓`, chuột hover & click.<br>- Phím tắt nhanh: `W` hoặc `Q` đóng cửa sổ, `M` thu nhỏ cửa sổ, `Enter` hoặc nhả `Command` để chọn.<br>- Nút bấm `x` (đóng) và `-` (thu nhỏ) khi hover chuột vào từng thẻ. |
| **Công nghệ & Nền tảng** | **Pure Swift** (AppKit + SwiftUI), macOS 13.0+ (Ventura, Sonoma, Sequoia). Tối giản dependencies, quản lý bằng Swift Package Manager / Xcode. |

---

## 3. Kiến trúc hệ thống (System Architecture)

```mermaid
graph TD
    A[CoreGraphics CGEventTap] -->|Bắt phím Cmd+Tab / Option+Tab| B[KeyboardHookManager]
    B -->|Kích hoạt Switcher UI| C[WindowManager & State]
    C -->|Lấy danh sách cửa sổ & MRU| D[AXUIElement Accessibility API]
    C -->|Capture Thumbnail không đồng bộ| E[ThumbnailGenerator ScreenCaptureKit]
    C -->|Cập nhật State| F[SwitcherPanel NSPanel / SwiftUI]
    F -->|Thao tác người dùng| G[WindowActionHandler: Focus / Close / Minimize]
    G -->|Tương tác OS Window| D
    H[StatusBarController NSStatusItem] -->|Mở Preferences & Check Quyền| I[PreferencesView & PermissionHelper]
```

---

## 4. Các module cốt lõi cần triển khai

1. **`KeyboardHookManager`**:
   - Sử dụng `CGEvent.tapCreate` để lắng nghe `keyDown`, `keyUp`, `flagsChanged`.
   - Chặn sự kiện `Cmd + Tab` không cho hệ điều hành kích hoạt App Switcher mặc định.
   - Theo dõi trạng thái nhả phím `Command` để kích hoạt cửa sổ đã chọn ngay tức khắc.

2. **`WindowManager`**:
   - Quét danh sách các cửa sổ đang mở qua `CGWindowListCopyWindowInfo` kết hợp `NSWorkspace` và `AXUIElement`.
   - Quản lý danh sách MRU (Most Recently Used) chính xác.
   - Lọc bỏ các cửa sổ hệ thống ngầm (Menu Bar, Dock, Notification Center, Tooltip...).

3. **`ThumbnailGenerator`**:
   - Chụp thumbnail cửa sổ nhanh chóng bằng `CGWindowListCreateImage` hoặc `ScreenCaptureKit`.
   - Caching bộ nhớ đệm thông minh để tránh giật lag khi chuyển đổi liên tục.

4. **`SwitcherPanel (UI)`**:
   - `NSPanel` floating ở level cao (`.floating` hoặc `.screenSaver` level) để nổi trên các ứng dụng fullscreen.
   - Giao diện SwiftUI với hiệu ứng làm mờ nền kính (liquid glass / vibrancy), bóng đổ mượt mà, viền sáng card đang chọn.
   - Nút tương tác nhanh `x`, `-`.

5. **`PermissionHelper` & `StatusBarController`**:
   - Kiểm tra và hướng dẫn cấp quyền Accessibility (`AXIsProcessTrustedWithOptions`).
   - Icon trên thanh Menu Bar cho phép mở Cài đặt (Preferences), xem trạng thái cấp quyền, tùy chỉnh phím tắt, và Bật/Tắt khởi động cùng máy (`SMAppService`).
