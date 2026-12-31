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
ICON_SRC="$ROOT_DIR/docs/assets/app-icon.png"
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"
rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"

if [[ ! -f "$ICON_SRC" ]]; then
  echo "ERROR: App icon source not found at $ICON_SRC" >&2
  exit 1
fi

for entry in \
  "16:icon_16x16.png" \
  "32:icon_16x16@2x.png" \
  "32:icon_32x32.png" \
  "64:icon_32x32@2x.png" \
  "128:icon_128x128.png" \
  "256:icon_128x128@2x.png" \
  "256:icon_256x256.png" \
  "512:icon_256x256@2x.png" \
  "512:icon_512x512.png" \
  "1024:icon_512x512@2x.png"
do
  px="${entry%%:*}"
  filename="${entry#*:}"
  sips -z "$px" "$px" "$ICON_SRC" --out "$ICONSET_DIR/$filename" >/dev/null
done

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
    <string>1.2.0</string>
    <key>CFBundleVersion</key>
    <string>2</string>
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

# ---------------------------------------------------------------------------
# Code signing
# Ad-hoc signatures (`--sign -`) change on every rebuild, so macOS Keychain
# treats each build as a new app and re-prompts for the login password.
# We sign with a stable, self-signed local identity instead so the designated
# requirement stays constant and "Always Allow" sticks across rebuilds.
# Override with: SIGN_IDENTITY="Developer ID Application: ..." ./scripts/build-app.sh
# ---------------------------------------------------------------------------
LOCAL_IDENTITY="ProjectHub Local Signing"
SIGN_IDENTITY="${SIGN_IDENTITY:-}"
LOGIN_KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

ensure_local_identity() {
  if security find-certificate -c "$LOCAL_IDENTITY" "$LOGIN_KEYCHAIN" >/dev/null 2>&1; then
    return 0
  fi
  echo "    Creating self-signed code signing identity \"$LOCAL_IDENTITY\" (one-time)..."
  local tmp; tmp="$(mktemp -d)"
  cat > "$tmp/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $LOCAL_IDENTITY
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF
  local p12pass="projecthub"
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "$tmp/key.pem" -out "$tmp/cert.pem" -config "$tmp/cert.cnf" >/dev/null 2>&1
  /usr/bin/openssl pkcs12 -export -inkey "$tmp/key.pem" -in "$tmp/cert.pem" \
    -name "$LOCAL_IDENTITY" -out "$tmp/id.p12" -passout "pass:$p12pass" >/dev/null 2>&1
  security import "$tmp/id.p12" -k "$LOGIN_KEYCHAIN" -P "$p12pass" \
    -T /usr/bin/codesign >/dev/null
  rm -rf "$tmp"
}

if [[ -z "$SIGN_IDENTITY" ]]; then
  if ensure_local_identity; then
    SIGN_IDENTITY="$LOCAL_IDENTITY"
  else
    SIGN_IDENTITY="-"
  fi
fi

echo "==> [4/4] Codesigning ${APP_BUNDLE} with identity: ${SIGN_IDENTITY}"
if ! codesign --force --deep --identifier com.projecthub.macos --sign "$SIGN_IDENTITY" "$APP_BUNDLE"; then
  echo "WARN: signing with \"$SIGN_IDENTITY\" failed, falling back to ad-hoc (Keychain will re-prompt after each rebuild)." >&2
  codesign --force --deep --sign - "$APP_BUNDLE" 2>/dev/null || true
fi
codesign -dr - "$APP_BUNDLE" 2>&1 | grep designated || true

echo ""
echo "✅ Build thành công: $APP_BUNDLE"
echo "👉 Mở app ngay: open \"$APP_BUNDLE\""
echo "👉 Cài vào Applications: cp -R \"$APP_BUNDLE\" /Applications/"
