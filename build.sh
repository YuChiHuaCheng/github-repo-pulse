#!/bin/zsh
set -euo pipefail
TASK_DIR="${0:A:h}"
APP="$TASK_DIR/GitHub仓库浮窗.app"
APPEX="$APP/Contents/PlugIns/GitHubRepoPulseWidget.appex"
WIDGET_ENTITLEMENTS=$(mktemp -t githubrepopulse-widget-entitlements)
trap 'rm -f "$WIDGET_ENTITLEMENTS"' EXIT

# Generate AppIcon.icns if missing
if [ ! -f "$TASK_DIR/assets/AppIcon.icns" ]; then
  mkdir -p "$TASK_DIR/assets"
  swift "$TASK_DIR/scripts/generate_icon.swift" "$TASK_DIR/assets"
  iconutil -c icns "$TASK_DIR/assets/AppIcon.iconset" -o "$TASK_DIR/assets/AppIcon.icns"
  rm -rf "$TASK_DIR/assets/AppIcon.iconset"
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APPEX/Contents/MacOS" "$APPEX/Contents/Resources"
cp "$TASK_DIR/assets/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp "$TASK_DIR/assets/AppIcon.icns" "$APPEX/Contents/Resources/AppIcon.icns"

# 1. Build main floating app (GitHubRepoPulse / GitHub仓库浮窗)
xcrun swiftc -O -parse-as-library -target arm64-apple-macosx14.0 \
  "$TASK_DIR/Sources/GitHubModels.swift" \
  "$TASK_DIR/Sources/GitHubService.swift" \
  "$TASK_DIR/Sources/GitHubTheme.swift" \
  "$TASK_DIR/Sources/WidgetShared.swift" \
  "$TASK_DIR/Sources/WindowInteraction.swift" \
  "$TASK_DIR/Sources/IssueNotifier.swift" \
  "$TASK_DIR/Sources/SettingsView.swift" \
  "$TASK_DIR/Sources/App.swift" \
  -o "$APP/Contents/MacOS/GitHubRepoPulse" \
  -framework AppKit -framework SwiftUI -framework UserNotifications -framework WidgetKit

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>GitHubRepoPulse</string>
<key>CFBundleIdentifier</key><string>com.yuchihuacheng.githubrepopulse</string>
<key>CFBundleName</key><string>GitHub仓库浮窗</string>
<key>CFBundleDisplayName</key><string>GitHub仓库浮窗</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
<key>NSHumanReadableCopyright</key><string>Copyright © 2026 YuChiHuaCheng · MIT License</string>
<key>CFBundleURLTypes</key>
<array>
  <dict>
    <key>CFBundleURLName</key><string>com.yuchihuacheng.githubrepopulse.url</string>
    <key>CFBundleURLSchemes</key>
    <array>
      <string>githubrepopulse</string>
    </array>
  </dict>
</array>
</dict></plist>
PLIST

# 2. Build macOS WidgetKit Desktop Widget Extension (.appex)
xcrun swiftc -O -parse-as-library -target arm64-apple-macosx14.0 \
  -Xlinker -e -Xlinker _NSExtensionMain \
  "$TASK_DIR/Sources/GitHubModels.swift" \
  "$TASK_DIR/Sources/GitHubService.swift" \
  "$TASK_DIR/Sources/GitHubTheme.swift" \
  "$TASK_DIR/Sources/WidgetShared.swift" \
  "$TASK_DIR/Sources/WidgetExtension/GitHubWidgetExtension.swift" \
  -o "$APPEX/Contents/MacOS/GitHubRepoPulseWidget" \
  -framework WidgetKit -framework SwiftUI -framework AppKit -framework Foundation

cat > "$APPEX/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
<key>CFBundleDisplayName</key><string>GitHub仓库浮窗小组件</string>
<key>CFBundleExecutable</key><string>GitHubRepoPulseWidget</string>
<key>CFBundleIdentifier</key><string>com.yuchihuacheng.githubrepopulse.widget</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
<key>CFBundleName</key><string>GitHubRepoPulseWidget</string>
<key>CFBundlePackageType</key><string>XPC!</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSExtension</key>
<dict>
  <key>NSExtensionPointIdentifier</key><string>com.apple.widgetkit-extension</string>
</dict>
</dict></plist>
PLIST

cat > "$WIDGET_ENTITLEMENTS" <<'ENT'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>com.apple.security.app-sandbox</key><true/>
<key>com.apple.security.network.client</key><true/>
<key>com.apple.security.temporary-exception.files.home-relative-path.read-only</key>
<array>
  <string>/Library/Application Support/GitHubRepoPulse/</string>
</array>
</dict></plist>
ENT

# 3. Sign extension first, then host app
codesign --force --sign - --entitlements "$WIDGET_ENTITLEMENTS" "$APPEX"
codesign --force --sign - "$APP"

# 4. Register app and WidgetKit extension with LaunchServices & PlugInKit
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" || true
pluginkit -a "$APPEX" || true
pluginkit -e use -i "com.yuchihuacheng.githubrepopulse.widget" || true

printf '已构建并注册 GitHub 仓库桌面小组件：%s\n' "$APP"
