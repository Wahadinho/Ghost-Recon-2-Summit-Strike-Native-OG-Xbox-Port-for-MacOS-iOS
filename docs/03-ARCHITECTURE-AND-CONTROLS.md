# Part 3: Port Architecture & Liquid Glass Controls Reference

## Runtime & Threading Architecture

1. **Main Thread (UIKit + SDL2 + MoltenVK)**:
   - Hosts the `UIWindow` / `CAMetalLayer` surface and pumps `SDL_PollEvent`.
   - Renders each frame via Vulkan (`vk_backend.c`) translated to Metal by `MoltenVK.framework`, followed by the Dear ImGui `OPT` overlay (`port_menu.cpp`) when toggled open.
   - Hosts the native `LiquidGlassGamepad` `UIView` overlay directly above the Metal view.
2. **Guest Thread (`apple_guest_thread`)**:
   - Allocates the 128 MB Xbox virtual address space (`0x7000000000` host base) with contiguous (`0x80000000`), tiled (`0xF0000000`), NV2A (`0xFD000000`), APU (`0xFE800000`), and AC97 (`0xFEC00000`) apertures.
   - Executes the statically recompiled `arm64` C code generated from *Summit Strike*'s `default.xbe` (`Entry point: 0x0001E1E1`) and dispatches Xbox kernel calls through `kernel_bridge.c`.
3. **Storage & Save Isolation (`ss_paths.c`)**:
   - Game assets are read from `Documents/game/`.
   - Emulated Xbox partitions (`Partition0.img`, `Partition1.img`, `Partition5.img`) and save directories (`TDATA/5553004d`, `UDATA/5553004d`) are stored in `Library/Application Support/GhostRecon2SummitStrike/SaveData/`.

---

## Controls & `LiquidGlassGamepad`

- **Tactical Monochrome Layout**: Clean crystal-white Liquid Glass controls with custom vector icons (fire bullet, scope crosshair, reload magazine), left-side 4-way D-Pad (lean left/right & stance up/down), adaptive iPhone/iPad scaling, and no accidental auto-sprint trigger.
- **Twin-Stick Mode**: Left floating virtual thumbstick controls movement (`LX`/`LY`), right virtual thumbstick controls camera/aim (`RX`/`RY`).
- **1:1 Raw Touch-Drag Mode**: Dragging on the right side of the screen feeds frame-rate-independent angular deltas directly into `mkb_add_touch_look`, paired with an on-screen `0.25x`–`15.0x` sensitivity slider.
- **Full Button Set**: `A`, `B`, `X`, `Y`, `LB`, `RB`, `LT`, `RT`, `LS`, `RS`, `D-Pad`, `START`, `BACK`, plus `EDIT` (drag & resize any control with persistent `NSUserDefaults` layout storage) and `OPT` (touch-controlled Dear ImGui Port Options overlay).
- **Hardware Controllers**: Full support for Bluetooth Xbox, PlayStation DualSense/DualShock 4, and MFi controllers via SDL2 GameController.
