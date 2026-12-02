#!/bin/bash
set -e

echo "☕ Đang biên dịch CofTab ở chế độ Release..."
swift build -c release

APP_NAME="CofTab"
BUNDLE_DIR="${APP_NAME}.app"
CONTENTS_DIR="${BUNDLE_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

echo "📦 Đang đóng gói ${BUNDLE_DIR}..."
rm -rf "${BUNDLE_DIR}"
mkdir -p "${MACOS_DIR}"
mkdir -p "${RESOURCES_DIR}"

# Sao chép binary và tài nguyên icon
cp .build/release/CofTab "${MACOS_DIR}/${APP_NAME}"
chmod +x "${MACOS_DIR}/${APP_NAME}"
if [ -f "Resources/AppIcon.icns" ]; then
    cp Resources/AppIcon.icns "${RESOURCES_DIR}/AppIcon.icns"
fi
if [ -f "Resources/app_icon.png" ]; then
    cp Resources/app_icon.png "${RESOURCES_DIR}/app_icon.png"
fi

# Tạo Info.plist
cat <<EOF > "${CONTENTS_DIR}/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.vuthang.coftab</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>NSAccessibilityUsageDescription</key>
    <string>CofTab cần quyền Trợ Năng để chuyển đổi giữa các cửa sổ ứng dụng theo phong cách Alt+Tab.</string>
    <key>NSScreenCaptureUsageDescription</key>
    <string>CofTab cần quyền Ghi Màn Hình để hiển thị ảnh chụp thời gian thực (Live Thumbnail) của các cửa sổ.</string>
</dict>
</plist>
EOF

# Ký mã ad-hoc với Designated Requirement cố định để macOS không bị mất quyền khi rebuild
echo "🔐 Đang ký mã ad-hoc (codesign) với Designated Requirement cố định..."
codesign --force --deep -s - -r="designated => identifier \"com.vuthang.coftab\"" "${BUNDLE_DIR}"

echo "✅ Hoàn tất! Ứng dụng đã sẵn sàng tại: $(pwd)/${BUNDLE_DIR}"
