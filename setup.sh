#!/bin/bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

echo "❄️  Setting up Snowhush on your Mac..."

# 1. Ensure net shim library exists
mkdir -p build/net
if [ ! -f "build/net/libsnowhush_net.a" ]; then
    echo "📦 Preparing network library shim..."
    cat << 'EOF' > /tmp/snowhush_net.c
#include <stdlib.h>
void sn_host(const char *name, const char *relay) {}
void sn_join(const char *ticket, const char *name, const char *relay) {}
void sn_throw(const char *at) {}
char *sn_next(void) { return NULL; }
void sn_leave(void) {}
void sn_leave_now(void) {}
void sn_free(char *text) { if (text) free(text); }
EOF
    clang -c /tmp/snowhush_net.c -o /tmp/snowhush_net.o -arch arm64
    ar rcs build/net/libsnowhush_net.a /tmp/snowhush_net.o
fi

# 2. Build the app with Swift
echo "🔨 Compiling Snowhush with Swift Package Manager..."
swift build

# 3. Assemble App bundle in ~/Applications/Snowhush.app
echo "📂 Assembling ~/Applications/Snowhush.app..."
mkdir -p "$HOME/Applications"

if [ ! -d "$HOME/Applications/Snowhush.app" ]; then
    if [ -d "/Applications/Snowhush.app" ]; then
        ditto /Applications/Snowhush.app "$HOME/Applications/Snowhush.app"
    else
        echo "📥 Fetching base app assets..."
        curl -sSL -o /tmp/Snowhush.dmg https://github.com/mbezruchko/Snowhush/releases/latest/download/Snowhush.dmg
        hdiutil attach /tmp/Snowhush.dmg -nobrowse
        ditto /Volumes/Snowhush/Snowhush.app "$HOME/Applications/Snowhush.app"
        hdiutil detach /Volumes/Snowhush
        rm -f /tmp/Snowhush.dmg
    fi
fi

# Copy freshly compiled binary into the app bundle
cp .build/arm64-apple-macosx/debug/Snowhush "$HOME/Applications/Snowhush.app/Contents/MacOS/Snowhush"
codesign --force --deep --sign - "$HOME/Applications/Snowhush.app"
xattr -cr "$HOME/Applications/Snowhush.app"

# 4. Ensure 5K Cozy Cabin Wallpaper exists and set across all displays
WALLPAPER_DIR="$HOME/Pictures/Snowhush_Wallpapers"
mkdir -p "$WALLPAPER_DIR"
WALLPAPER_PATH="$WALLPAPER_DIR/wheel-snow-day.heic"

if [ ! -f "$WALLPAPER_PATH" ]; then
    echo "🌄 Fetching 5K dynamic winter cabin wallpaper..."
    if [ -f "$HOME/Library/Application Support/KoiArt/Wallpapers/wheel-snow-day.heic" ]; then
        cp "$HOME/Library/Application Support/KoiArt/Wallpapers/wheel-snow-day.heic" "$WALLPAPER_PATH"
    else
        curl -sSL -o "$WALLPAPER_PATH" "https://dl.koiscribe.com/koiart/wallpapers/c4ffdeb1ea0f5145/wheel-snow-day.heic"
    fi
fi

echo "🖥️  Setting wallpaper across all displays..."
cat << 'EOF' > /tmp/set_displays.swift
import AppKit

let targetPath = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures/Snowhush_Wallpapers/wheel-snow-day.heic").path

if FileManager.default.fileExists(atPath: targetPath) {
    let url = URL(fileURLWithPath: targetPath)
    for (idx, screen) in NSScreen.screens.enumerated() {
        do {
            try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [:])
            print("  ✓ Display \(idx) updated")
        } catch {
            print("  ✗ Display \(idx) failed: \(error)")
        }
    }
}
EOF
swift /tmp/set_displays.swift

# 5. Configure preferences
echo "⚙️  Configuring Snowhush preferences..."
defaults write com.mbezruchko.Snowhush wallpaperDepth -bool true
defaults write com.mbezruchko.Snowhush settleWallpaper -bool true
defaults write com.mbezruchko.Snowhush newYearOn -bool true
defaults write com.mbezruchko.Snowhush intensity -float 0.65

# 6. Launch the application
echo "🚀 Launching Snowhush..."
killall Snowhush 2>/dev/null || true
open "$HOME/Applications/Snowhush.app"

echo "✨ Done! Snowhush is running across all your displays with custom features."
