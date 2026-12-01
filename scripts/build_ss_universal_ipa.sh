#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-lite}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE}")/.." && pwd)"
GR2_DIR="$ROOT_DIR/summitstrike"
BIN_PATH="$GR2_DIR/build-ios/summitstrike.app/summitstrike"
ICO_PATH="$GR2_DIR/res/summitstrike.ico"

WORK_DIR=$(mktemp -d)
trap 'rm -rf "$WORK_DIR"' EXIT

PAYLOAD_DIR="$WORK_DIR/Payload"
APP_BUNDLE="$PAYLOAD_DIR/SummitStrike.app"
mkdir -p "$APP_BUNDLE"

cp "$BIN_PATH" "$APP_BUNDLE/SummitStrike"
chmod +x "$APP_BUNDLE/SummitStrike"
mkdir -p "$APP_BUNDLE/Frameworks"
cp -RL "$ROOT_DIR/deps-ios/MoltenVK/MoltenVK/dynamic/MoltenVK.xcframework/ios-arm64/MoltenVK.framework" "$APP_BUNDLE/Frameworks/"

python3 - "$ICO_PATH" "$WORK_DIR/base.png" << 'PY'
import struct, subprocess, sys
ico_path, out_png = sys.argv[1], sys.argv[2]
with open(ico_path, "rb") as f: data = f.read()
_, _, count = struct.unpack_from("<HHH", data, 0)
best_idx, best_area, best_off, best_sz = 0, -1, 0, 0
for i in range(count):
    w, h, _, _, _, _, sz, off = struct.unpack_from("<BBBBHHII", data, 6 + i * 16)
    w = 256 if w == 0 else w
    h = 256 if h == 0 else h
    if w * h > best_area:
        best_area, best_idx, best_off, best_sz = w * h, i, off, sz
chunk = data[best_off:best_off + best_sz]
if chunk[:8] == b"\x89PNG\r\n\x1a\n":
    with open(out_png, "wb") as f: f.write(chunk)
else:
    raw_ico = out_png + ".single.ico"
    with open(raw_ico, "wb") as f:
        f.write(struct.pack("<HHH", 0, 1, 1))
        entry = bytearray(data[6 + best_idx * 16:6 + (best_idx + 1) * 16])
        struct.pack_into("<I", entry, 12, 22)
        f.write(entry)
        f.write(chunk)
    subprocess.run(["sips", "-s", "format", "png", raw_ico, "--out", out_png], check=True, stdout=subprocess.DEVNULL)
PY

sips -z 120 120 "$WORK_DIR/base.png" --out "$APP_BUNDLE/AppIcon60x60@2x.png" >/dev/null
sips -z 180 180 "$WORK_DIR/base.png" --out "$APP_BUNDLE/AppIcon60x60@3x.png" >/dev/null
sips -z 152 152 "$WORK_DIR/base.png" --out "$APP_BUNDLE/AppIcon76x76@2x~ipad.png" >/dev/null
sips -z 167 167 "$WORK_DIR/base.png" --out "$APP_BUNDLE/AppIcon83.5x83.5@2x~ipad.png" >/dev/null

cat << 'PLIST' > "$APP_BUNDLE/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://apple.com">
<plist version="1.0">
<dict>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>SummitStrike</string>
    <key>CFBundleDisplayName</key><string>GR2: Summit Strike</string>
    <key>CFBundleIdentifier</key><string>www.vrkutak.com.gr2ss</string>
    <key>CFBundleVersion</key><string>1.5.0</string>
    <key>CFBundleShortVersionString</key><string>1.5</string>
    <key>CFBundleExecutable</key><string>SummitStrike</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.action-games</string>
    <key>UIApplicationSupportsIndirectInputEvents</key>
    <true/>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>MinimumOSVersion</key><string>15.0</string>
    <key>LSRequiresIPhoneOS</key><true/>
    <key>UIRequiredDeviceCapabilities</key>
    <array><string>arm64</string><string>metal</string></array>
    <key>UISupportedInterfaceOrientations</key>
    <array>
        <string>UIInterfaceOrientationLandscapeLeft</string>
        <string>UIInterfaceOrientationLandscapeRight</string>
    </array>
    <key>UISupportedInterfaceOrientations~ipad</key>
    <array>
        <string>UIInterfaceOrientationLandscapeLeft</string>
        <string>UIInterfaceOrientationLandscapeRight</string>
    </array>
    <key>UIDeviceFamily</key>
    <array>
        <integer>1</integer>
        <integer>2</integer>
    </array>
    <key>UILaunchScreen</key>
    <dict/>
    <key>UIRequiresFullScreen</key><true/>
    <key>UIApplicationSceneManifest</key>
    <dict>
        <key>UIApplicationSupportsMultipleScenes</key><false/>
        <key>UISceneConfigurations</key>
        <dict>
            <key>UIWindowSceneSessionRoleApplication</key>
            <array>
                <dict>
                    <key>UISceneConfigurationName</key><string>Default Configuration</string>
                    <key>UISceneDelegateClassName</key><string>GR2SceneDelegate</string>
                </dict>
            </array>
        </dict>
    </dict>
    <key>UIStatusBarHidden</key><true/>
    <key>UIViewControllerBasedStatusBarAppearance</key><false/>
    <key>NSBluetoothAlwaysUsageDescription</key><string>Bluetooth is used for wireless game controllers.</string>
    <key>NSBluetoothPeripheralUsageDescription</key><string>Bluetooth is used for wireless game controllers.</string>
    <key>UIFileSharingEnabled</key><true/>
    <key>LSSupportsOpeningDocumentsInPlace</key><true/>
    <key>CFBundleIcons</key>
    <dict>
        <key>CFBundlePrimaryIcon</key>
        <dict>
            <key>CFBundleIconFiles</key>
            <array><string>AppIcon60x60</string></array>
        </dict>
    </dict>
    <key>CFBundleIcons~ipad</key>
    <dict>
        <key>CFBundlePrimaryIcon</key>
        <dict>
            <key>CFBundleIconFiles</key>
            <array><string>AppIcon60x60</string><string>AppIcon76x76</string><string>AppIcon83.5x83.5</string></array>
        </dict>
    </dict>
</dict>
</plist>
PLIST

if [ "$MODE" = "full" ]; then
    GAME_SRC=""
    for cand in "$GR2_DIR/build-mac/game" "$GR2_DIR/game" "$ROOT_DIR/game"; do
        if [ -d "$cand" ] && [ -f "$cand/default.xbe" ]; then
            GAME_SRC="$cand"
            break
        fi
    done
    cp -RL "$GAME_SRC" "$APP_BUNDLE/game"
    OUT_IPA="$ROOT_DIR/SummitStrike-Universal-iOS-iPadOS-Full.ipa"
else
    OUT_IPA="$ROOT_DIR/SummitStrike-Universal-iOS-iPadOS-Lite.ipa"
fi

rm -f "$OUT_IPA"
(cd "$WORK_DIR" && zip -qry "$OUT_IPA" Payload)
echo "==> Created iPad A12+ IPA: $OUT_IPA ($(du -sh "$OUT_IPA" | cut -f1))"
