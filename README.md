# AirPods Lab 🎧✨

Turn your **Apple AirPods Pro** into a 100 Hz 3D motion controller for the web—powered by Apple's read-only `CMHeadphoneMotionManager` IMU sensors. Works in pitch darkness with zero webcam required by default, falls back to Mouse/Trackpad or Auto Sweep in any browser, and auto-connects to your AirPods on macOS.

👉 **[Try the Live Web Hub](https://lahirumaramba.github.io/airpods-lab/)**

---

## Experiments

| App | What It Does | Live Demo |
|---|---|---|
| **🎯 3D Target Range** | Glasses-free off-axis 3D portal (tribute to Johnny Chung Lee) with an inset 3D passe-partout portal frame so protruding targets break out past the frame, real-time cast shadows on metric wall grids, display-size calibration, nod-to-shatter shards, 3D HRTF audio, Spherical Camera POV mode, and opt-in **6-DOF Webcam Eye + AirPods Hybrid** tracking. | [Launch →](https://lahirumaramba.github.io/airpods-lab/apps/3d-targets/) |
| **🔦 NB3 Headlamp Shadows** | Pure flat-2D WebGL2 fragment-shader showcase powered by **Nano Banana 3 (`gemini-nano-banana-3`)** metric depth & camera-space 3D surface normals. Turn your head to sweep a real-time headlamp across completely flat 2D images while sculpted wings, astrolabe rings, and lanterns cast soft raymarched shadows—complete with a draggable **Flat 2D vs NB3** split curtain and **Depth / Normals X-Ray** view. | [Launch →](https://lahirumaramba.github.io/airpods-lab/apps/nb3-headlamp/) |
| **💎 Glass Head (Three.js)** | Physically-based refractive crystal glass head with studio PMREM reflections, glowing inner core, pulsing active-earbud indicators, 1:1 quaternion head mirroring, and reactive 3D gesture bursts. | [Launch →](https://lahirumaramba.github.io/airpods-lab/apps/glass-head-three/) |
| **🧊 Glass Head Visualizer (WebGL2)** | Lightweight zero-dependency WebGL2 translucent glass sculpture mirroring live 3D head orientation with light waves & 3D shockwave halos on nods, shakes, and cheek taps. | [Launch →](https://lahirumaramba.github.io/airpods-lab/apps/glass-head/) |

---

## Quick Start on Mac (Live AirPods Mode)

**Requirements:**
- **macOS 14.0+** with Xcode Command Line Tools (`xcode-select --install`)
- **Motion-capable headphones:** AirPods Pro (1st / 2nd / 3rd gen), AirPods (3rd / 4th gen), AirPods Max, or Beats Fit Pro / Studio Pro

> **Zero risk to your AirPods:** Uses Apple's official read-only `CMHeadphoneMotionManager` API. No firmware changes, no external dependencies, single-file Swift bridge.

```bash
git clone https://github.com/lahirumaramba/airpods-lab.git
cd airpods-lab
./run.sh

# Or launch a specific experiment directly:
./run.sh 3d-targets
./run.sh nb3-headlamp
./run.sh glass-head-three
./run.sh glass-head
```

1. Accept the macOS **Motion & Fitness** prompt (`🎧 Lab` appears in your menu bar).
2. Put in your AirPods Pro connected to your Mac.
3. Look straight at your screen and press **`R`** (or **`Space`** in `3d-targets`) to zero your resting head angle.

---

## Controls

### `3d-targets` (3D Target Range)

| Action | AirPods | Mouse / Keyboard |
|---|---|---|
| Shift 3D perspective | Lean / tilt head (or 6-DOF Hybrid) | Move cursor / scroll wheel |
| Fire & shatter target | **Quick Nod** | Left click |
| Shockwave / fresh wave | **Quick Head Shake** | Right click or `X` |
| Bullet-time slow motion | **Light cheek / stem tap** | Hold `Shift` |
| Recenter origin | Menu bar or `Space` | `Space` or `R` |
| Fullscreen / Clean film mode | — | `F` / `H` |

### `nb3-headlamp` (NB3 Headlamp Shadows)

| Action | AirPods | Mouse / Keyboard |
|---|---|---|
| Aim headlamp & cast shadows | Turn head (3-DOF yaw + pitch) | Move cursor (or `Space` for Auto Sweep) |
| Cycle proof / X-Ray split modes | **Quick Nod** | `E` or `1`–`4` |
| Switch flat 2D artwork | **Quick Head Shake** | `←` / `→`, `X`, or right click |
| Toggle low-angle grazing beam | **Light cheek / stem tap** | `Shift` |
| Recenter / Fullscreen / Film mode | Menu bar or `R` | `R` / `F` / `H` |

---

## Filming the Off-Axis 3D Pop-Out on Phone (`3d-targets`) 🎥

Off-axis 3D aligns strictly to the **tracked viewpoint**. To make floating targets visibly stick out of your flat display on camera:

1. In macOS **Bluetooth → AirPods Pro**, temporarily disable **Automatic Ear Detection** so a single earbud keeps streaming motion data outside your ear.
2. Tape one AirPod upright to the back of your phone with painter's tape.
3. In **3D Target Range**, select **`AirPods: Taped to Camera (POV)`** and match your display preset (`14" Laptop` / `16" Laptop` / `27" Monitor`).
4. Hold your phone straight at screen center, press **`Space`** to zero, then press **`F`** + **`H`** for Full-Screen Clean Film Mode.
5. Dim the room lights and smoothly arc your phone left, right, up, and down while keeping the display centered.

---

## Repository Structure

```text
airpods-lab/
├── index.html                           # AirPods Lab web hub (GitHub Pages root)
├── run.sh                               # One-command macOS Swift bridge build + no-cache local server
├── LICENSE                              # MIT License
├── shared/
│   └── airpods.js                       # Shared WebSocket client, gesture detection, off-axis optics & opt-in 6-DOF tracker
├── bridge/
│   ├── AirPodsBridge.swift              # Native macOS menu-bar CoreMotion -> ws://127.0.0.1:8765 (pure RFC 6455)
│   ├── Info.plist                       # NSMotionUsageDescription
│   ├── build.sh                         # Zero-dependency swiftc build + ad-hoc codesign
│   └── test-bridge.py                   # Standalone CLI telemetry debugger
├── scripts/
│   └── generate-nb3-headlamp-assets.mjs # Reproducible Nano Banana 3 (gemini-nano-banana-3) depth & normal generator
└── apps/
    ├── 3d-targets/index.html            # Three.js Off-Axis 3D Target Portal
    ├── nb3-headlamp/                    # Pure WebGL2 Flat-2D Raymarched Shadows + 3D Normal Relighting
    │   ├── index.html
    │   └── assets/                      # Pre-baked flat 2D artworks + pixel-aligned NB3 depth & OpenGL normal maps
    ├── glass-head-three/index.html      # Three.js Refractive Crystal Glass Head
    └── glass-head/index.html            # Custom WebGL2 Glowing Glass Head
```

### Regenerating NB3 Perception Maps (Optional)
All web demos are **100% static** (no API key needed in the browser). To regenerate the metric depth & 3D normal maps with a Paid-tier Gemini API key:

```bash
npm install --no-save @google/genai
GEMINI_API_KEY="your-key" node scripts/generate-nb3-headlamp-assets.mjs
```

---

## License

[MIT](LICENSE) © 2026 Lahiru Maramba
