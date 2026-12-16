# How 3D Head Tracking Works With Rotation-Only AirPods

Apple AirPods Pro expose a 3-DOF IMU through `CMHeadphoneMotionManager` (orientation quaternion, angular velocity, gravity, and linear acceleration)—**not** 3D room position `(X, Y, Z)`.

To create a glasses-free 3D window illusion in [3D Target Range](../apps/3d-targets/), we synthesize a virtual 3D eye position `(EX, EY, EZ)` from head rotation using a **neck-pivot (pendulum arc) model**, then render the scene through an **off-axis asymmetric projection frustum**.

---

## 1. Why Not Integrate Acceleration for Position?

AirPods do report `userAcceleration`, but double-integrating raw IMU acceleration into position (`p = ∬ a dt²`) amplifies tiny sensor bias quadratically—drifting meters off-target within a couple of seconds. Clamping it with a spring-back filter solves drift, but causes the view to snap back to center the moment you stop sliding sideways to peek behind an object.

Instead, we map **gravity-referenced orientation** directly to a stable virtual eye coordinate.

---

## 2. The Neck-Pivot (Head-Swing) Model

![Neck-pivot kinematic model converting 3-DOF AirPods roll and pitch into synthetic 3D eye coordinates](assets/neck-pivot-model.gif)

When you lean side to side from your shoulders or waist while keeping your eyes on the screen, your head swings along a circular arc above a virtual neck pivot. First, we zero your resting posture (`q_rel = q₀⁻¹ · q`) when you press `Space` / `R`, extract relative `roll`, `pitch`, and `yaw`, and project that arc into world units (where `1.0` = half the physical viewport height):

```js
// From apps/3d-targets/index.html (airpods-tilt mode)
const rollSin  = Math.sin(liveRoll);
const pitchSin = Math.sin(livePitch);
const arcDrop  = (1 - Math.cos(liveRoll)) * 0.26 * ezScale;

tx = signX * (rollSin  * 1.18 * gain * ezScale);            // Horizontal eye shift
ty = signY * (pitchSin * 0.90 * gain * ezScale) - arcDrop;  // Vertical shift + pendulum dip
tz = baseEz + (depthLean ? pitchSin * 0.55 * ezScale : 0);  // Calibrated viewing distance
```

- **`sin(roll)` → `EX`:** Tilting/leaning left or right shifts the virtual camera horizontally with zero yaw drift and zero spring-back.
- **`(1 - cos(roll))` → pendulum dip:** Adds the natural slight downward curve of a head swinging on a radius.
- **`ezScale = baseEz / 2.25`:** Normalizes displacement against your physical display preset (`computeScreenMetrics()` in [`shared/airpods.js`](../shared/airpods.js)) so angular parallax feels consistent across a 14" laptop and a 32" monitor.

### Keeping It Snappy Over Bluetooth
Two lightweight filters keep the synthetic eye responsive without jitter:
1. **14 ms BLE gyro feed-forward:** `liveAngle = relAngle + rotRate * 0.014 * gestureGate` predicts slightly ahead using angular velocity to cancel Bluetooth latency, while `gestureGate` smoothly damps prediction during sharp nod/shake fire spikes.
2. **Velocity-adaptive smoothing (1-Euro style):** Stays rock-steady when your head is still, and ramps responsiveness up during fast leans.

---

## 3. Turning Eye Position Into a 3D Window (Off-Axis Frustum)

![Top-down view of an off-axis asymmetric frustum creating forward and reverse parallax on a flat 2D screen](assets/off-axis-frustum.gif)

A normal 3D camera rotates to look around. An **off-axis camera** ([`applyOffAxisCamera()`](../shared/airpods.js)) never rotates—its image plane stays strictly parallel to your flat monitor at `z = 0`, while its frustum edges skew to stay pinned to the physical screen corners:

```js
// From shared/airpods.js (Robert Kooima / Johnny Chung Lee off-axis projection)
const scale  = near / ez;
const left   = (-aspect - ex) * scale;
const right  = ( aspect - ex) * scale;
const bottom = (-1      - ey) * scale;
const top    = ( 1      - ey) * scale;

camera.position.set(ex, ey, ez);
camera.rotation.set(0, 0, 0);
camera.projectionMatrix.makePerspective(left, right, top, bottom, near, far);
```

Because the frustum stays locked to `z = 0`:
- **Recessed objects (`z < 0`)** shift *with* your eye, feeling deep inside the monitor.
- **Protruding objects (`z > 0`)** shift *opposite* to your eye (reverse parallax), appearing to hover out in front of the glass.

---

## 4. Mode Tradeoffs

| Mode | Sensor Input | How Position Is Computed | Best For |
|---|---|---|---|
| **Tilt (Roll+Pitch)** | AirPods IMU only | Neck-pivot arc (`sin(roll)`, `sin(pitch)`) | Pure-AirPods use while keeping eyes locked on screen |
| **Natural / Turn** | AirPods IMU only | Blends or uses `sin(yaw)` for horizontal sweep | Wide effortless looking around |
| **Camera Mount** | AirPods IMU only | Spherical orbit on radius `R = baseEz` | Taping one AirPod to a phone/camera for POV filming |
| **6-DOF Hybrid** | Webcam + AirPods | True metric `(X, Y, Z)` from MediaPipe iris span + AirPods gyro lead & gestures | Level sideways sliding without tilting your head |

> **Limitations of pure AirPods mode:** Sliding your head perfectly level sideways without tilting or turning produces almost no orientation change, so pure-AirPods tracking relies on leaning/tilting on an arc. Opt-in **6-DOF Hybrid** mode removes that limitation whenever a camera is acceptable.
