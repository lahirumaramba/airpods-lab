# AirPods Lab 🎧✨

A collection of interactive web apps & spatial 3D experiments powered by the hidden 100 Hz motion sensors inside **Apple AirPods Pro**—works in pitch darkness with zero webcam required by default, plus optional 6-DOF Eye + AirPods fusion for 1:1 full-screen holography.

**Live Web Hub (works with Mouse / Auto Orbit / 6-DOF Eye Tracking, and auto-connects to your Mac AirPods Bridge):**
👉 `https://lahirumaramba.github.io/airpods-lab/`

---

## Apps

| App | Description | Direct Path |
|---|---|---|
| **🔦 NB3 Headlamp Shadows** | Pure flat-2D WebGL2 fragment-shader showcase powered by **Nano Banana 3 (`gemini-nano-banana-3`)** metric depth &amp; camera-space 3D surface normals. Turn your head with AirPods Pro (3-DOF yaw + pitch) to sweep a real-time headlamp across completely flat 2D artworks while raised wings, astrolabe rings, lanterns, and cats cast physically raymarched soft shadows and 3D specular highlights—complete with a draggable **Flat 2D vs NB3** split curtain and **Depth / Normals X-Ray** proof modes. | `apps/nb3-headlamp/` |
| **🎯 3D Target Range** | Three.js off-axis 3D portal (tribute to Johnny Chung Lee) featuring an **inset 3D passe-partout portal frame** so protruding targets break out across the frame without physical bezel clipping, real-time cast shadows on seam-aligned square metric walls, physical display-size calibration, 3D diegetic sight & depth readout, Tilt / Orbit / Spherical Camera POV / opt-in **6-DOF Eye + AirPods Hybrid** modes, nod-to-shatter shards, and 3D HRTF audio. | `apps/3d-targets/` |
| **🧊 Glass Head Visualizer** | Abstract glowing translucent WebGL2 glass sculpture with floating AirPods indicators that mirrors live 3D head orientation and fires reactive light waves & 3D halos on nods, shakes, and cheek taps. | `apps/glass-head/` |

---

## Architecture

```text
airpods-lab/
├── index.html               # AirPods Lab web hub (GitHub Pages root)
├── run.sh                   # One-command macOS build + launch script
├── shared/
│   └── airpods.js           # Shared AirPods WebSocket client, gestures, Three.js off-axis camera, display-size optics & opt-in 6-DOF eye tracker
├── bridge/                  # Shared native macOS Swift menu-bar bridge
│   ├── AirPodsBridge.swift  # CMHeadphoneMotionManager -> ws://127.0.0.1:8765 (pure RFC 6455)
│   ├── Info.plist           # NSMotionUsageDescription
│   ├── build.sh             # Zero-dependency swiftc build + ad-hoc codesign
│   └── test-bridge.py       # Standalone CLI debugger (tests bridge without browser)
├── scripts/
│   └── generate-nb3-headlamp-assets.mjs # Reproducible Nano Banana 3 (`gemini-nano-banana-3`) depth & normal map generator
└── apps/
    ├── nb3-headlamp/
    │   ├── index.html       # Pure WebGL2 Flat-2D Raymarched Shadows + 3D Normal Relighting Headlamp Studio
    │   └── assets/          # Pre-baked flat 2D images + pixel-aligned NB3 metric depth & OpenGL 3D normal maps
    ├── 3d-targets/
    │   └── index.html       # Three.js Off-Axis 3D Target Portal (Cast Shadows + Passe-Partout Frame + 6-DOF Hybrid)
    └── glass-head/
        └── index.html       # WebGL2 Glowing Glass Head & Gesture Showcase
```

Every app under `apps/` imports `shared/airpods.js`, auto-connects to the local macOS bridge (`ws://127.0.0.1:8765`), and falls back cleanly to Mouse/Trackpad or Auto Orbit when offline.

---

## Getting the Full-Screen "Real 3D" Pop-Out (`3d-targets`)

1. **Enter Fullscreen (`F`) in a dim room:** The outer passe-partout margin is pure `#000000` so it disappears into your display bezel while the HUD auto-fades after 2.4 seconds. Protruding `z > 0` targets visibly cross over and **occlude** the lit 3D virtual portal frame without ever getting sliced off by your physical monitor edge (*avoiding stereo/portal window violation*).
2. **Match your screen size (`Auto Screen` / `14" Laptop` / `16" Laptop` / `27" Monitor`):** Calibrates the physical viewing-distance-to-screen ratio (`ez`) and metric centimeter depth readouts so the virtual chamber stays world-locked instead of shearing.
3. **Eliminate flat-screen stereo conflict:** Close one eye for instant monocular pop-out, or switch tracking to **`6-DOF Hybrid (Webcam Eye + AirPods)`** (and pick `Right Eye` / `Left Eye` in **Tune** if viewing monocularly) for true 1:1 metric lateral + depth head translation fused with 100 Hz AirPods gestures.

---

## Quick Start on Mac (Live AirPods Mode)

**Requirements:**
- **macOS 14.0+** with Xcode Command Line Tools (`xcode-select --install`)
- **Motion-capable AirPods:** AirPods Pro (1st / 2nd / 3rd gen), AirPods (3rd / 4th gen), AirPods Max, or Beats Fit Pro / Studio Pro

> **Zero risk to your everyday AirPods:** Uses Apple's official read-only `CMHeadphoneMotionManager` API. No firmware changes, no hardware modifications.

```bash
git clone https://github.com/lahirumaramba/airpods-lab.git
cd airpods-lab
./run.sh
# Or jump straight into a specific app:
./run.sh nb3-headlamp
./run.sh 3d-targets
./run.sh glass-head
```

1. Accept the macOS **Motion & Fitness** permission prompt (`🎧 Lab` appears in your menu bar).
2. Put in your AirPods Pro connected to your Mac.
3. Look straight at your monitor and press **`Space`** (or click **Recenter**) to zero your resting head position.

---

## Pro Filming Tip (Viral POV 3D Shot) 🎥

Off-axis 3D aligns strictly to the **tracked viewpoint**. To make floating targets visibly stick out of your flat monitor *on video*:

1. In macOS **Bluetooth → AirPods Pro**, temporarily toggle off **Automatic Ear Detection** so a single earbud streams motion data out of your ear.
2. Tape one AirPod upright to the back of your phone/camera with painter's tape.
3. In **3D Target Range**, switch the mode dropdown to **`AirPods: Taped to Camera (POV)`** (which uses exact 3D spherical orbit kinematics around the screen center), press **`Space`** while pointing straight at the monitor, and press **`F`** + **`H`** for **Full-Screen Clean Film Mode**.
4. Dim the room lights and smoothly orbit your camera left, right, up, and down while keeping the monitor centered!

---

## Controls (`3d-targets`)

| Action | AirPods | Mouse / Keyboard |
|---|---|---|
| Shift 3D perspective | Lean / tilt head (or 6-DOF Hybrid) | Move cursor / scroll wheel |
| Fire & shatter target | **Quick Nod** | Left click |
| Shockwave / fresh wave | **Quick Head Shake** | Right click or `X` |
| Bullet-time slow motion | **Light cheek / stem tap** | Hold `Shift` |
| Recenter origin | Menu bar or `Space` | `Space` or `R` |
| Fullscreen portal | — | `F` |
| Hide HUD (clean filming) | — | `H` |
