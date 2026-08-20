#!/bin/zsh
set -euo pipefail

PROJECT_ROOT=${0:A:h:h}
BUILD_ROOT="$PROJECT_ROOT/.build"
APP_BUNDLE="$BUILD_ROOT/RepoUpdater.app"
CONTENTS="$APP_BUNDLE/Contents"

env \
  CLANG_MODULE_CACHE_PATH="$BUILD_ROOT/clang-cache" \
  SWIFTPM_MODULECACHE_OVERRIDE="$BUILD_ROOT/swiftpm-cache" \
  XDG_CACHE_HOME="$BUILD_ROOT/xdg-cache" \
  swift build -c release --package-path "$PROJECT_ROOT"

BIN_PATH=$(swift build -c release --package-path "$PROJECT_ROOT" --show-bin-path)
/bin/rm -rf "$APP_BUNDLE"
/bin/mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
/usr/bin/ditto "$BIN_PATH/RepoUpdater" "$CONTENTS/MacOS/RepoUpdater"
/usr/bin/ditto "$PROJECT_ROOT/Assets/RepoUpdaterIcon.icns" "$CONTENTS/Resources/RepoUpdaterIcon.icns"

/usr/libexec/PlistBuddy -c "Add :CFBundleExecutable string RepoUpdater" "$CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string com.victor.RepoUpdater" "$CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleName string RepoUpdater" "$CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string RepoUpdater" "$CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundlePackageType string APPL" "$CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string 0.1.0" "$CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleVersion string 1" "$CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string RepoUpdaterIcon.icns" "$CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Add :LSMinimumSystemVersion string 15.0" "$CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Add :NSHighResolutionCapable bool true" "$CONTENTS/Info.plist"

/usr/bin/codesign --force --sign - "$APP_BUNDLE"
echo "$APP_BUNDLE"
