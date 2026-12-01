#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEPS_IOS="$ROOT_DIR/deps-ios"
DEPS_DIR="$ROOT_DIR/deps"
mkdir -p "$DEPS_IOS" "$DEPS_DIR"

echo "==> 1. Checking Homebrew & build tools (cmake, ninja, python3)..."
if command -v brew >/dev/null 2>&1; then
    for pkg in cmake ninja python3; do
        brew list "$pkg" >/dev/null 2>&1 || brew install "$pkg"
    done
else
    echo "WARNING: Homebrew not found. Ensure cmake, ninja, and python3 are in PATH."
fi

echo "==> 2. Downloading & cross-compiling SDL2 2.30.9 for iOS (arm64)..."
if [ ! -d "$DEPS_IOS/SDL2-2.30.9" ]; then
    curl -L "https://github.com" -o "$DEPS_IOS/SDL2.tar.gz"
    tar -xzf "$DEPS_IOS/SDL2.tar.gz" -C "$DEPS_IOS"
    rm -f "$DEPS_IOS/SDL2.tar.gz"
fi
if [ ! -f "$DEPS_IOS/SDL2-build-ios/libSDL2.a" ]; then
    cmake -S "$DEPS_IOS/SDL2-2.30.9" -B "$DEPS_IOS/SDL2-build-ios" -G Ninja \
      -DCMAKE_SYSTEM_NAME=iOS \
      -DCMAKE_OSX_ARCHITECTURES=arm64 \
      -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0 \
      -DCMAKE_BUILD_TYPE=Release \
      -DSDL_STATIC=ON \
      -DSDL_SHARED=OFF
    cmake --build "$DEPS_IOS/SDL2-build-ios" -j"$(sysctl -n hw.ncpu)"
fi

echo "==> 3. Downloading MoltenVK (iOS arm64 framework)..."
MVK_FW="$DEPS_IOS/MoltenVK/MoltenVK/dynamic/MoltenVK.xcframework/ios-arm64/MoltenVK.framework"
if [ ! -d "$MVK_FW" ]; then
    curl -L "https://github.com" -o "$DEPS_IOS/MoltenVK-all.tar"
    tar -xf "$DEPS_IOS/MoltenVK-all.tar" -C "$DEPS_IOS"
    rm -f "$DEPS_IOS/MoltenVK-all.tar"
fi

echo "==> 4. Cloning header/shader dependencies into deps/..."
clone_if_missing() {
    local url="$1" dir="$2" tag="${3:-}"
    if [ ! -d "$dir" ]; then
        if [ -n "$tag" ]; then
            git clone --depth 1 --branch "$tag" "$url" "$dir"
        else
            git clone --depth 1 "$url" "$dir"
        fi
    fi
}
clone_if_missing "https://github.com" "$DEPS_DIR/glslang" "14.3.0"
clone_if_missing "https://github.com" "$DEPS_DIR/volk"
clone_if_missing "https://github.com" "$DEPS_DIR/vulkan_headers"
clone_if_missing "https://github.com" "$DEPS_DIR/imgui" "v1.91.5"
clone_if_missing "https://github.com" "$DEPS_DIR/smaa"
clone_if_missing "https://github.com" "$DEPS_DIR/fsr1"

echo "==> All iOS/iPadOS dependencies ready in $DEPS_IOS and $DEPS_DIR!"
