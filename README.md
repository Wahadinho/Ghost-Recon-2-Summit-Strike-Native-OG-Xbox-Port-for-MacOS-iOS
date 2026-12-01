# Tom Clancy's Ghost Recon 2: Summit Strike (Original Xbox) — iOS & iPadOS Port

A native `arm64` static recompilation port of **Tom Clancy's Ghost Recon 2: Summit Strike (Original Xbox, 2005)** running natively on **iPhone (iOS 15.0+ / iOS 26)** and **iPad (iPadOS 15.0+ / iPadOS 26)** across **Apple A12 Bionic and newer** processors.

Verified on:
- **iPhone 17 Pro Max** (Apple A19 Pro, iOS 26, LiveContainer & Sideload)
- **iPad (A12+ / A16)** (Apple A12 Bionic – A16 Bionic, iPadOS 15–26, Standalone Sideload & LiveContainer)

> **Legal Notice:** This repository contains **only open-source port code, build scripts, patches, and documentation**. No copyrighted game binaries (`default.xbe`), textures (`.xpr`), videos (`.xmv`), audio banks (`.xwb`/`.xsb`), or level files are included. You must supply your own legally obtained copy of *Tom Clancy's Ghost Recon 2: Summit Strike* for the Original Xbox.

---

## Architecture & Translation Pipeline

```mermaid
flowchart TD
    XBE["Original Xbox Summit Strike<br/>(default.xbe + Documents/game/)"] --> RECOMP["Static Recompiler (tools.recomp)<br/>x86 Instructions → Native ARM64 C"]
    RECOMP --> GUEST["Guest Thread (apple_guest_thread)<br/>128 MB Virtual Xbox Address Space"]

    GUEST --> KERN["Xbox Kernel & APFS Bridge<br/>Title ID 5553004d (SaveData)"]
    GUEST --> NV2A["NV2A GPU Pushbuffer & Combiners<br/>Direct BC1/BC2/BC3 Textures (A12+)"]
    GUEST --> APU["MCPX APU & DirectSound Engine"]
    GUEST --> UI["UIKit + SDL2 Main Thread"]

    NV2A --> VK["Vulkan Backend (SPIR-V Shaders)"]
    VK --> MVK["MoltenVK.framework (Vulkan → Metal)"]
    MVK --> METAL["Apple Metal GPU (CAMetalLayer)<br/>+ iOS / iPadOS Game Mode"]

    APU --> AUDIO["CoreAudio (48 kHz Stereo PCM)"]
    UI --> LGG["LiquidGlassGamepad Overlay<br/>Twin-Stick / 1:1 Touch-Drag + OPT Menu"]
```

---

## Documentation Index

1. **[Part 1: Summit Strike Specifics, Shared GR2 iOS Fixes & Engineering Solutions](docs/01-SUMMIT-STRIKE-SPECIFICS-AND-SOLUTIONS.md)**
2. **[Part 2: Step-by-Step Build & Packaging Guide](docs/02-BUILD-AND-PACKAGING-GUIDE.md)**
3. **[Part 3: Port Architecture & Liquid Glass Controls Reference](docs/03-ARCHITECTURE-AND-CONTROLS.md)**

---

## Complete Feature Set

### Platform, Memory & Performance
- **Single Universal `.ipa` (`arm64`)**: Runs identically on iPhone and iPad (`UIDeviceFamily = [1, 2]`, `CFBundleIdentifier = www.vrkutak.com.gr2ss`), compiled with `-DGR2_IPAD_A12_OPT=1` (24 MB vertex / 4 MB uniform ring buffers, 384 texture slots, and direct hardware BC1/BC2/BC3 compressed texture uploads) for a low **~250–380 MB** RAM footprint across all devices from **Apple A12 Bionic (3 GB RAM)** to **Apple A19 Pro**.
- **iOS Game Mode Ready**: Declares `LSApplicationCategoryType = public.app-category.action-games` and `UIApplicationSupportsIndirectInputEvents = true` in `Info.plist` so iOS 18+ / iPadOS 18+ automatically activates **Game Mode** when sideloaded.
- **Co-Installable Alongside Ghost Recon 2**: Uses separate bundle identifiers (`www.vrkutak.com.gr2ss`) and isolated save directories (`GhostRecon2SummitStrike/SaveData/`).

### Graphics & Audio Engine
- **Native Metal GPU Execution via MoltenVK**: Translates Xbox NV2A pushbuffers, vertex programs, and pixel shader register combiners into Vulkan SPIR-V executed directly on Apple Silicon GPUs.
- **100% Original Game Assets Rendered**: 3D missions, sky domes, weather, XMV movies, 2D HUD, sniper zoom reticles, menus, and 48 kHz DirectSound/XAudio streaming music & voiceovers via CoreAudio/SDL2.

### Controls & User Interface (`LiquidGlassGamepad`)
- **Monochrome Liquid Glass UIKit Overlay**: Crystal-white translucent controls with double glass rims, custom vector icons (bullet, crosshair, magazine, stance, lean), left-side D-Pad cluster, adaptive iPhone/iPad scaling, default 1:1 Raw Touch-Drag aiming (`0.25x` – `15.0x` sensitivity slider) + optional Twin-Stick mode, interactive on-screen `EDIT` mode, aspect-aware `OPT` Dear ImGui menu, and Bluetooth controller support.

---

## Quick Installation on iPhone & iPad

1. Sideload **`SummitStrike-Universal-iOS-iPadOS-Lite.ipa`** using **SideStore**, **AltStore**, **FlareStore**, **Sideloadly**, or **LiveContainer**.
2. Open the Apple **Files** app -> **On My iPhone / On My iPad** -> **SummitStrike**.
3. Copy your Original Xbox *Summit Strike* `game/` folder (containing `default.xbe`, `sound/`, `video/`, `shell/`, `map/`, `RendererData/`, `textures/`, etc.) into **`Documents/game/`**.
4. Launch **GR2: Summit Strike** in Landscape orientation.

---

## Credits & Acknowledgments

- **[summitstrike-recomp](https://github.com/ElKev118/summitstrike-recomp)**, **[ghostrecon2-recomp](https://github.com/ElKev118/ghostrecon2-recomp)** & **[xboxrecomp](https://github.com)** by **[ElKev118](https://github.com/ElKev118)** — Original Xbox static recompilation toolchain (`tools.disasm` / `tools.recomp`), NV2A pushbuffer/combiner-to-Vulkan backend, and APU/DirectSound emulation that made both *Ghost Recon 2* and *Summit Strike* possible.
- **Ghost Recon 2 iOS Port (`GhostRecon2-iOS`)** — Shared iOS/iPadOS platform layer, APFS case-insensitive path resolver, DirectSound CoreAudio buffer tuning, `UIWindowScene` lifecycle fixes, `LiquidGlassGamepad` UIKit overlay, and iPad A12+ BCn texture optimization.
- **[MoltenVK](https://github.com)** (Khronos Group), **[SDL2](https://libsdl.org)**, **[Dear ImGui](https://github.com)** (*Omar Cornut*), **[glslang](https://github.com)**, and **[volk](https://github.com)**.

---

## License

The iOS/iPadOS port layer, `LiquidGlassGamepad`, build scripts, patches, and documentation are licensed under the **MIT License** (see [`LICENSE`](LICENSE)). Upstream open-source dependencies (`xboxrecomp`, `ghostrecon2`, `MoltenVK`, `SDL2`, `Dear ImGui`, `glslang`, `volk`) remain under their respective licenses.
