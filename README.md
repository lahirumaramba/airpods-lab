# AirPods Lab

Local macOS web experiments that turn Apple AirPods into a 100 Hz 3D motion controller using Apple's read-only `CMHeadphoneMotionManager` API. A single-file Swift menu-bar bridge streams live head orientation and gestures to the browser over `ws://127.0.0.1:8765`. Every app also works with mouse or trackpad controls if you run it without AirPods.

[![AirPods Lab Demo](docs/assets/demo-thumbnail.jpg)](https://x.com/lahiru/status/2132915486069506412)

▶ **[Watch the demo video on X](https://x.com/lahiru/status/2132915486069506412)**

## Experiments

| App | Description |
|---|---|
| [3D Target Range](apps/3d-targets/) | Off-axis 3D portal (inspired by Johnny Chung Lee) with cast shadows, screen-size calibration, nod-to-fire shattering targets, and 3D HRTF audio. See [docs/neck-pivot-3d-tracking.md](docs/neck-pivot-3d-tracking.md) for how 3-DOF rotation synthesizes 3D position. |
| [NB3 Headlamp Shadows](apps/nb3-headlamp/) | Flat 2D WebGL2 relighting shader using pre-baked Nano Banana 3 metric depth and 3D surface normals to cast real-time raymarched shadows from your head angle, with draggable 2D vs. NB3 and X-Ray split views. See [apps/nb3-headlamp/README.md](apps/nb3-headlamp/README.md) for asset details. |
| [Glass Head (Three.js)](apps/glass-head-three/) | Refractive crystal glass head visualizer with studio reflections, glowing active-earbud indicators, 1:1 head orientation mirroring, and 3D gesture rings. |
| [Glass Head (WebGL2)](apps/glass-head/) | Zero-dependency custom WebGL2 translucent glass head visualizer with live orientation mirroring and gesture shockwaves. |

## Quick Start (macOS)

**Requirements:**
- macOS 14.0+ with Xcode Command Line Tools (`xcode-select --install`)
- Motion-capable headphones: AirPods Pro (1st, 2nd, or 3rd gen), AirPods (3rd or 4th gen), AirPods Max, or Beats Fit Pro / Studio Pro

```bash
git clone https://github.com/lahirumaramba/airpods-lab.git
cd airpods-lab
./run.sh
```

To jump straight into a single experiment, pass its folder name:

```bash
./run.sh 3d-targets
./run.sh nb3-headlamp
./run.sh glass-head-three
./run.sh glass-head
```

1. Accept the macOS **Motion & Fitness** permission prompt (`🎧 Lab` appears in your menu bar).
2. Put in your AirPods connected to your Mac.
3. Look straight at your screen and press `R` (or `Space` in 3D Target Range and Glass Head) to zero your resting head angle.

To inspect raw sensor packets in the terminal while the bridge is running, use `python3 bridge/test-bridge.py` (or `--raw` for raw JSON).

## Controls

All apps support `F` for fullscreen, `H` for clean film mode (hides HUD), and `R` to recenter.

| App | AirPods | Mouse / Keyboard |
|---|---|---|
| **3D Target Range** | Tilt head to shift perspective, nod to fire, shake for a fresh wave, cheek/stem tap for slow-mo | Move mouse / scroll wheel, left click to fire, right click or `X` for fresh wave, hold `Shift` for slow-mo, `Space` to recenter |
| **NB3 Headlamp Shadows** | Turn head to aim beam, nod to cycle proof/X-Ray modes, shake to switch artwork, cheek/stem tap for low-angle beam | Move cursor, `Space` for auto sweep, `E` or `1`-`4` for proof modes, `←`/`→` or `X` to switch artwork, `Shift` for low-angle beam |
| **Glass Head (Three.js & WebGL2)** | Mirrors pitch, yaw, and roll; nod, shake, and cheek/stem tap trigger gesture bursts | Drag to rotate, `1`/`2`/`3` (or click gesture cards) to preview bursts, `Space` to recenter |

## License

[MIT](LICENSE)
