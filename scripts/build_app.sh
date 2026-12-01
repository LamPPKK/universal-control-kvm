#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PRODUCT_NAME="UniversalControlKVM"
APP_NAME="Universal Control KVM"
BUNDLE_DIR="${ROOT_DIR}/dist/${APP_NAME}.app"
CONTENTS_DIR="${BUNDLE_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"
SIGN_IDENTITY="${SIGN_IDENTITY:-}"

if [[ -z "${SIGN_IDENTITY}" ]]; then
    AUTO_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk '/^[[:space:]]*[0-9]+\)/ { print $2; exit }' || true)"
    if [[ -n "${AUTO_IDENTITY}" ]]; then
        SIGN_IDENTITY="${AUTO_IDENTITY}"
    else
        SIGN_IDENTITY="-"
    fi
fi

cd "${ROOT_DIR}"

echo "Building ${APP_NAME} (release)..."
swift build -c release --product "${PRODUCT_NAME}"

BIN_PATH="$(swift build -c release --show-bin-path)/${PRODUCT_NAME}"
if [[ ! -f "${BIN_PATH}" ]]; then
    echo "Error: Binary not found at ${BIN_PATH}" >&2
    exit 1
fi

rm -rf "${BUNDLE_DIR}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

if [[ ! -f "${ROOT_DIR}/Resources/AppIcon.icns" ]]; then
    echo "Generating AppIcon.icns..."
    swift "${ROOT_DIR}/scripts/generate_icon.swift"
fi

cp "${BIN_PATH}" "${MACOS_DIR}/${PRODUCT_NAME}"
chmod +x "${MACOS_DIR}/${PRODUCT_NAME}"
cp "${ROOT_DIR}/Resources/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"
if [[ -d "${ROOT_DIR}/WindowsHelper" ]]; then
    cp -R "${ROOT_DIR}/WindowsHelper" "${RESOURCES_DIR}/WindowsHelper"
fi

cat > "${CONTENTS_DIR}/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>Universal Control KVM</string>
    <key>CFBundleExecutable</key>
    <string>UniversalControlKVM</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.lamppkk.UniversalControlKVM</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Universal Control KVM</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.9.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

echo "Signing ${BUNDLE_DIR} (identity: ${SIGN_IDENTITY})..."
if ! codesign --force --deep --sign "${SIGN_IDENTITY}" "${BUNDLE_DIR}"; then
    echo "Warning: Signing with '${SIGN_IDENTITY}' failed; falling back to ad-hoc signing (-)." >&2
    codesign --force --deep --sign - "${BUNDLE_DIR}"
fi
codesign --verify --verbose "${BUNDLE_DIR}"
codesign -dr - "${BUNDLE_DIR}" 2>&1 || true

echo "Built app bundle at: ${BUNDLE_DIR}"
