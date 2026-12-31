#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="ProjectHub"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "==> [1/4] Building ${APP_NAME} (release)..."
cd "$ROOT_DIR"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/${APP_NAME}"
if [[ ! -f "$BIN_PATH" ]]; then
  echo "ERROR: Compiled binary not found at $BIN_PATH" >&2
  exit 1
fi

echo "==> [2/4] Assembling ${APP_NAME}.app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

echo "==> [3/4] Generating native macOS .icns app icon..."
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"
rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"

swift - "$ICONSET_DIR" <<'SWIFT'
import AppKit
import Foundation

let iconsetPath = CommandLine.arguments[1]
let sizes: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png")
]

for (px, filename) in sizes {
    let size = NSSize(width: px, height: px)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let rect = NSRect(origin: .zero, size: size)
    let inset = CGFloat(px) * 0.08
    let cardRect = rect.insetBy(dx: inset, dy: inset)
    let corner = CGFloat(px) * 0.22

    let bgPath = NSBezierPath(roundedRect: cardRect, xRadius: corner, yRadius: corner)
    let gradient = NSGradient(
        starting: NSColor(calibratedRed: 0.11, green: 0.31, blue: 0.85, alpha: 1.0),
        ending: NSColor(calibratedRed: 0.24, green: 0.56, blue: 0.98, alpha: 1.0)
    )!
    gradient.draw(in: bgPath, angle: 60)

    // Subtle inner highlight border
    NSColor.white.withAlphaComponent(0.22).setStroke()
    bgPath.lineWidth = max(1, CGFloat(px) * 0.015)
    bgPath.stroke()

    // Draw clean geometric Command Center grid (4 tiles symbolizing unified hub)
    let pad = CGFloat(px) * 0.24
    let gap = CGFloat(px) * 0.055
    let inner = CGFloat(px) - pad * 2
    let tileW = (inner - gap) / 2
    let tileR = max(2, tileW * 0.22)

    let tiles: [(CGRect, NSColor)] = [
        (CGRect(x: pad, y: pad + tileW + gap, width: tileW, height: tileW), .white),
        (CGRect(x: pad + tileW + gap, y: pad + tileW + gap, width: tileW, height: tileW), NSColor.white.withAlphaComponent(0.75)),
        (CGRect(x: pad, y: pad, width: tileW, height: tileW), NSColor.white.withAlphaComponent(0.75)),
        (CGRect(x: pad + tileW + gap, y: pad, width: tileW, height: tileW), NSColor(calibratedRed: 0.98, green: 0.78, blue: 0.28, alpha: 1.0))
    ]
    for (tileRect, color) in tiles {
        color.setFill()
        NSBezierPath(roundedRect: tileRect, xRadius: tileR, yRadius: tileR).fill()
    }

    NSGraphicsContext.restoreGraphicsState()
    let data = rep.representation(using: .png, properties: [:])!
    try data.write(to: URL(fileURLWithPath: iconsetPath).appendingPathComponent(filename))
}
SWIFT

if command -v iconutil >/dev/null 2>&1; then
  iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"
fi
rm -rf "$ICONSET_DIR"

cat > "$CONTENTS_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>vi</string>
    <key>CFBundleExecutable</key>
    <string>ProjectHub</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.projecthub.macos</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>ProjectHub</string>
    <key>CFBundleDisplayName</key>
    <string>ProjectHub</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>ProjectHub cần quyền truy cập Apple Calendar để đồng bộ sự kiện và deadline dự án.</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>ProjectHub sử dụng Apple Events để mở Terminal và khởi chạy lệnh tự động theo dự án.</string>
</dict>
</plist>
PLIST

echo "==> [4/4] Ad-hoc codesigning ${APP_BUNDLE}..."
codesign --force --deep --sign - "$APP_BUNDLE" 2>/dev/null || true

echo ""
echo "✅ Build thành công: $APP_BUNDLE"
echo "👉 Mở app ngay: open \"$APP_BUNDLE\""
echo "👉 Cài vào Applications: cp -R \"$APP_BUNDLE\" /Applications/"
