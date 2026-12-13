# AirPods Lab 🎧✨

A collection of interactive web apps & spatial 3D experiments powered purely by the hidden 100 Hz motion sensors inside **Apple AirPods Pro**—no webcam, no external trackers, works in pitch darkness.

**Live Web Hub (works with Mouse / Phone Gyro / Auto Orbit, and auto-connects to your Mac AirPods Bridge):**
👉 `https://lahirumaramba.github.io/airpods-lab/`

---

## Apps

| App | Description | Direct Path |
|---|---|---|
| **🎯 3D Target Range** | Three.js off-axis 3D protruding targets (tribute to Johnny Chung Lee) with real-time cast shadows, PBR bullseyes on chrome stalks, Tilt & Turn AirPods modes, nod-to-shatter 3D shards, shake-to-reset, cheek-tap slow-mo, and 3D HRTF audio. | `apps/3d-targets/` |
| **🧊 Glass Head Visualizer** | Abstract glowing translucent WebGL2 glass sculpture with floating AirPods indicators that mirrors live 3D head orientation and fires reactive light waves & 3D halos on nods, shakes, and cheek taps. | `apps/glass-head/` |

---

## Architecture

```text
airpods-lab/
├── index.html               # AirPods Lab web hub (GitHub Pages root)
├── run.sh                   # One-command macOS build + launch script
├── shared/
│   └── airpods.js           # Shared AirPods WebSocket client, gestures, Three.js off-axis camera & fullscreen helper
├── bridge/                  # Shared native macOS Swift menu-bar bridge
│   ├── AirPodsBridge.swift  # CMHeadphoneMotionManager -> ws://127.0.0.1:8765 (pure RFC 6455)
│   ├── Info.plist           # NSMotionUsageDescription
│   ├── build.sh             # Zero-dependency swiftc build + ad-hoc codesign
│   └── test-bridge.py       # Standalone CLI debugger (tests bridge without browser)
└── apps/
    ├── 3d-targets/
    │   └── index.html       # Three.js Off-Axis 3D Target Range (PBR + Shadows)
    └── glass-head/
        └── index.html       # WebGL2 Glowing Glass Head & Gesture Showcase
```

Every app under `apps/` imports `shared/airpods.js`, auto-connects to the local macOS bridge (`ws://127.0.0.1:8765`), and falls back to Mouse/Trackpad or Auto Orbit when offline.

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
2. Tape one AirPod to the back of your phone/camera with painter's tape.
3. In **3D Target Range**, switch the mode dropdown to **`AirPods: Taped to Camera`**, press **`Space`** while pointing straight at the monitor, and press **`H`** for **Clean Film Mode**.
4. Dim the room lights and smoothly pan your camera left, right, up, and down in front of your display!

---

## Controls (`3d-targets`)

| Action | AirPods | Mouse / Keyboard |
|---|---|---|
| Shift 3D perspective | Lean / tilt head | Move cursor / scroll wheel |
| Fire & shatter target | **Quick Nod** | Left click |
| Shockwave / fresh wave | **Quick Head Shake** | Right click or `X` |
| Bullet-time slow motion | **Light cheek / stem tap** | Hold `Shift` |
| Recenter origin | Menu bar or `Space` | `Space` or `R` |
| Hide HUD (clean filming) | — | `H` |
