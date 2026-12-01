# Part 2: Complete Step-by-Step Build & Packaging Guide

This guide explains how anyone starting from a clean macOS machine can reproduce both the **Standard iOS (`arm64`)** and **iPad A12+ Low-Memory (`arm64`)** builds of *Tom Clancy's Ghost Recon 2: Summit Strike* from source.

---

## 1. Prerequisites (macOS Host)

1. **Xcode** (with iOS SDK 15.0+ / 26+) and Command Line Tools:
   ```bash
   xcode-select --install
   ```
2. **Legal Game Dump**:
   - Extract your Original Xbox *Tom Clancy's Ghost Recon 2: Summit Strike* disc/XISO into a `game/` folder containing `default.xbe`, `sound/`, `video/`, `shell/`, `map/`, `RendererData/`, `textures/`, etc.

---

## 2. Automatic Dependency Setup (`setup_ios_deps.sh`)

You **do not** need to download or compile SDL2, MoltenVK, or shader libraries manually. Run the included bootstrap script to automatically install Homebrew tools (`cmake`, `ninja`, `python3`), cross-compile **SDL 2.30.9** for iOS `arm64`, download **MoltenVK**, and clone `glslang`, `volk`, `vulkan_headers`, `imgui`, `smaa`, and `fsr1` into `~/XboxRecompProject/`:

```bash
mkdir -p ~/XboxRecompProject/scripts
cp /path/to/SummitStrike-iOS-GitHub-Release/scripts/setup_ios_deps.sh ~/XboxRecompProject/scripts/
chmod +x ~/XboxRecompProject/scripts/setup_ios_deps.sh
~/XboxRecompProject/scripts/setup_ios_deps.sh
```

---

## 3. Setting Up `xboxrecomp` & Disassembling `default.xbe`

Clone the upstream `xboxrecomp` repository, apply the shared iOS kernel/platform patch (`xboxrecomp-ios.patch`), and disassemble + recompile your `default.xbe`:

```bash
cd ~/XboxRecompProject
git clone https://github.com
cd ~/XboxRecompProject/xboxrecomp
git apply /path/to/SummitStrike-iOS-GitHub-Release/patches/xboxrecomp-ios.patch

# Create Summit Strike project skeleton from template
python3 tools/new_project.py summitstrike --title-id 5553004D -o ~/XboxRecompProject/summitstrike

# Disassemble & statically recompile default.xbe
python3 -m tools.disasm /path/to/SummitStrike/game/default.xbe -o tools/disasm/output_ss
python3 -m tools.recomp tools/disasm/output_ss   --xbe /path/to/SummitStrike/game/default.xbe   -o ~/XboxRecompProject/summitstrike/src/recomp/gen
```

---

## 4. Copying Port Sources & Applying Summit Strike Bypasses

Copy the iOS/iPadOS port files, `LiquidGlassGamepad/`, `CMakeLists.txt`, and packaging scripts from this release into `~/XboxRecompProject/`, then apply the two `sub_0002148A` hardware-check bypasses (`XMountUtilityDrive` and DVD region check) in `recomp_0001.c`:

```bash
cp /path/to/SummitStrike-iOS-GitHub-Release/CMakeLists.txt ~/XboxRecompProject/summitstrike/
cp -R /path/to/SummitStrike-iOS-GitHub-Release/src/* ~/XboxRecompProject/summitstrike/src/
cp -R /path/to/SummitStrike-iOS-GitHub-Release/LiquidGlassGamepad ~/XboxRecompProject/summitstrike/
cp /path/to/SummitStrike-iOS-GitHub-Release/scripts/build_ss_universal_ipa.sh ~/XboxRecompProject/scripts/
chmod +x ~/XboxRecompProject/scripts/build_ss_universal_ipa.sh

python3 -c '
from pathlib import Path
p = Path.home() / "XboxRecompProject/summitstrike/src/recomp/gen/recomp_0001.c"
s = p.read_text()
c1 = "PUSH32(esp, 0x00021581u); RECOMP_ABI_CALL(0x00022DA5u, sub_00022DA5); /* call 0x00022DA5 */"
c2 = "PUSH32(esp, 0x0002159Eu); RECOMP_ABI_CALL(0x00022A41u, sub_00022A41); /* call 0x00022A41 */"
assert c1 in s and c2 in s
s = s.replace(c1, "eax = 1; esp += 4;", 1).replace(c2, "eax = 0;", 1)
p.write_text(s)
print("Applied Summit Strike startup hardware bypasses.")
'
```

---

## 5. Compiling the Binaries (`build-ios` & `build-ipad`)

### A. Standard iOS Build (`build-ios` — iPhones & Modern iPads)

```bash
cd ~/XboxRecompProject/summitstrike
rm -rf build-ios

cmake -S . -B build-ios -G Ninja   -DCMAKE_SYSTEM_NAME=iOS   -DCMAKE_OSX_SYSROOT=iphoneos   -DCMAKE_OSX_ARCHITECTURES=arm64   -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0   -DCMAKE_BUILD_TYPE=Release   -DFETCHCONTENT_FULLY_DISCONNECTED=ON   -DFETCHCONTENT_SOURCE_DIR_GLSLANG="\$HOME/XboxRecompProject/deps/glslang"   -DFETCHCONTENT_SOURCE_DIR_SMAA="\$HOME/XboxRecompProject/deps/smaa"   -DFETCHCONTENT_SOURCE_DIR_FSR1="\$HOME/XboxRecompProject/deps/fsr1"   -DFETCHCONTENT_SOURCE_DIR_IMGUI="\$HOME/XboxRecompProject/deps/imgui"   -DFETCHCONTENT_SOURCE_DIR_VOLK="\$HOME/XboxRecompProject/deps/volk"   -DFETCHCONTENT_SOURCE_DIR_VULKAN_HEADERS="\$HOME/XboxRecompProject/deps/vulkan_headers"   -DSDL2_DIR="\$HOME/XboxRecompProject/deps-ios/SDL2-build-ios"

cmake --build build-ios --config Release -j"\$(sysctl -n hw.ncpu)"
```

### B. iPad A12+ Low-Memory Build (`build-ipad` — 3 GB / 4 GB RAM iPads)

```bash
cd ~/XboxRecompProject/summitstrike
rm -rf build-ipad

cmake -S . -B build-ipad -G Ninja   -DCMAKE_SYSTEM_NAME=iOS   -DCMAKE_OSX_SYSROOT=iphoneos   -DCMAKE_OSX_ARCHITECTURES=arm64   -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0   -DCMAKE_BUILD_TYPE=Release   -DCMAKE_C_FLAGS="-O3 -DNDEBUG -DGR2_IPAD_A12_OPT=1"   -DCMAKE_CXX_FLAGS="-O3 -DNDEBUG -DGR2_IPAD_A12_OPT=1"   -DCMAKE_OBJCXX_FLAGS="-O3 -DNDEBUG -DGR2_IPAD_A12_OPT=1"   -DFETCHCONTENT_FULLY_DISCONNECTED=ON   -DFETCHCONTENT_SOURCE_DIR_GLSLANG="\$HOME/XboxRecompProject/deps/glslang"   -DFETCHCONTENT_SOURCE_DIR_SMAA="\$HOME/XboxRecompProject/deps/smaa"   -DFETCHCONTENT_SOURCE_DIR_FSR1="\$HOME/XboxRecompProject/deps/fsr1"   -DFETCHCONTENT_SOURCE_DIR_IMGUI="\$HOME/XboxRecompProject/deps/imgui"   -DFETCHCONTENT_SOURCE_DIR_VOLK="\$HOME/XboxRecompProject/deps/volk"   -DFETCHCONTENT_SOURCE_DIR_VULKAN_HEADERS="\$HOME/XboxRecompProject/deps/vulkan_headers"   -DSDL2_DIR="\$HOME/XboxRecompProject/deps-ios/SDL2-build-ios"

cmake --build build-ipad --config Release -j"\$(sysctl -n hw.ncpu)"
```

---

## 6. Packaging the `.ipa` Files (`Lite` or `Full`)

```bash
cd ~/XboxRecompProject

# Standard iOS Lite IPA (~18 MB, loads game/ from Documents/game/)
./scripts/build_ss_universal_ipa.sh lite

# iPad A12+ Lite IPA (~18 MB, low-memory BC1/BC2/BC3 texture build)
./scripts/build_ss_universal_ipa.sh lite
```

*(To embed the `game/` directory directly inside the `.ipa` bundle, place `game/` inside `~/XboxRecompProject/summitstrike/game/` and pass `full` instead of `lite`.)*
