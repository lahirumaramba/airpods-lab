/**
 * Shared AirPods Lab SDK (zero-build ES module)
 * - Rock-solid WebSocket client for AirPodsLabBridge (ws://127.0.0.1:8765)
 * - Quaternion relative calibration (recenter) + Nod / Head Shake / Cheek Tap gestures
 * - Exact Robert Kooima / Johnny Chung Lee Three.js off-axis asymmetric frustum projection
 * - Physical display geometry presets (true viewing-distance-to-screen ratio ez & cm/unit scale)
 * - Opt-in zero-build 3D Eye Tracker (MediaPipe FaceLandmarker) for 6-DOF Hybrid AirPods + Eye fusion
 * - Fullscreen toggle button + ARIA / icon sync helper
 */

export function quatInverse(q) {
  return { x: -q.x, y: -q.y, z: -q.z, w: q.w };
}

export function quatMultiply(a, b) {
  return {
    w: a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z,
    x: a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
    y: a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
    z: a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
  };
}

export function quatToEuler(q) {
  const sinp = 2 * (q.w * q.x + q.y * q.z);
  const cosp = 1 - 2 * (q.x * q.x + q.y * q.y);
  const pitch = Math.atan2(sinp, cosp);

  const sinr = 2 * (q.w * q.y - q.z * q.x);
  const roll = Math.abs(sinr) >= 1 ? Math.sign(sinr) * (Math.PI / 2) : Math.asin(sinr);

  const siny = 2 * (q.w * q.z + q.x * q.y);
  const cosy = 1 - 2 * (q.y * q.y + q.z * q.z);
  const yaw = Math.atan2(siny, cosy);

  return { pitch, roll, yaw };
}

/**
 * Physical display geometry presets so off-axis perspective matches real room optics:
 *   ez = viewingDistCm / (physicalCanvasHeightCm / 2)
 */
export const DISPLAY_PRESETS = {
  'laptop-14': { label: '13"–14" Laptop (~19.5 cm tall)', screenHeightCm: 19.5, viewingDistCm: 30 },
  'laptop-16': { label: '15"–16" Laptop (~22.3 cm tall)', screenHeightCm: 22.3, viewingDistCm: 33 },
  'monitor-27': { label: '24"–27" Monitor (~33.5 cm tall)', screenHeightCm: 33.5, viewingDistCm: 44 },
  'monitor-32': { label: '32"+ Display (~40 cm tall)', screenHeightCm: 40.0, viewingDistCm: 50 },
};

export function detectDisplayPresetKey() {
  const sh = window.screen?.height || window.innerHeight || 900;
  const sw = window.screen?.width || window.innerWidth || 1440;
  const maxDim = Math.max(sw, sh);
  if (maxDim <= 1560) return 'laptop-14';
  if (maxDim <= 1850) return 'laptop-16';
  if (maxDim <= 2650) return 'monitor-27';
  return 'monitor-32';
}

export function isFullscreenActive() {
  return !!(document.fullscreenElement || document.webkitFullscreenElement);
}

/**
 * Computes physically calibrated off-axis viewing metrics for the active viewport.
 * In Fullscreen, fillRatio = 1.0 so world unit 1.0 equals half the physical display height.
 * In Windowed mode, fillRatio scales by viewport height vs screen height so perspective
 * subtends the true angle of the window on your display.
 */
export function computeScreenMetrics(presetKey = 'auto', distanceScale = 1.0) {
  const resolvedKey = presetKey === 'auto' ? detectDisplayPresetKey() : (DISPLAY_PRESETS[presetKey] ? presetKey : 'laptop-16');
  const preset = DISPLAY_PRESETS[resolvedKey];
  const fs = isFullscreenActive();
  const rawScreenH = Math.max(window.screen?.height || window.innerHeight || 1, 1);
  const rawRatio = Math.min(1.0, Math.max(0.55, window.innerHeight / rawScreenH));
  // Fullscreen uses exact 1.0 physical screen height; windowed keeps ez tight so parallax stays punchy
  const fillRatio = fs ? 1.0 : Math.pow(rawRatio, 0.35);
  const canvasHalfHeightCm = Math.max(5.5, preset.screenHeightCm * 0.5 * fillRatio);
  const viewingDistCm = preset.viewingDistCm * distanceScale;
  const ez = Math.min(6.8, Math.max(1.45, viewingDistCm / canvasHalfHeightCm));

  return {
    presetKey: resolvedKey,
    preset,
    isFullscreen: fs,
    fillRatio,
    canvasHalfHeightCm,
    viewingDistCm,
    cmPerUnit: canvasHalfHeightCm,
    ez,
  };
}

/**
 * Exact Robert Kooima / Johnny Chung Lee off-axis asymmetric frustum projection
 * for a Three.js PerspectiveCamera.
 *
 * Virtual screen sits on the plane z = 0 spanning [-aspect, +aspect] x [-1, +1].
 * Eye position (ex, ey, ez) with ez > 0 looks parallel to -Z through the screen window.
 */
export function applyOffAxisCamera(camera, ex, ey, ez, aspect, near = 0.1, far = 40.0) {
  const safeZ = Math.max(0.25, ez);
  const scale = near / safeZ;
  const left = (-aspect - ex) * scale;
  const right = (aspect - ex) * scale;
  const bottom = (-1 - ey) * scale;
  const top = (1 - ey) * scale;

  camera.position.set(ex, ey, safeZ);
  camera.rotation.set(0, 0, 0);
  camera.updateMatrixWorld();
  camera.projectionMatrix.makePerspective(left, right, top, bottom, near, far);
  camera.projectionMatrixInverse.copy(camera.projectionMatrix).invert();
}

export class AirPodsClient {
  constructor(options = {}) {
    this.url = options.url || 'ws://127.0.0.1:8765';
    this.graceMs = options.graceMs ?? 6000;
    this.thresholds = {
      nod: options.nodThreshold ?? 2.0,
      shake: options.shakeThreshold ?? 2.5,
      tap: options.tapThreshold ?? 0.75,
      enableTap: options.enableTap ?? true,
    };

    this.onStatusChange = options.onStatusChange || (() => {});
    this.onMotion = options.onMotion || (() => {});
    this.onRecenter = options.onRecenter || (() => {});
    this.onNod = options.onNod || (() => {});
    this.onShake = options.onShake || (() => {});
    this.onTap = options.onTap || (() => {});

    this.ws = null;
    this.reconnectTimer = null;

    this.wsConnected = false;
    this.airpodsLive = false;
    this.sensorLocation = 'default';
    this.hz = 0;
    this.lastPacketMs = 0;

    this.refQuat = null;
    this.latestQuat = null;
    this.relPitch = 0;
    this.relRoll = 0;
    this.relYaw = 0;
    this.rotRate = { x: 0, y: 0, z: 0 };
    this.accel = { x: 0, y: 0, z: 0 };
    this.gravity = { x: 0, y: 0, z: -1 };
    this.lastGestureLevel = 0;

    this._lastNodMs = 0;
    this._lastShakeMs = 0;
    this._lastTapMs = 0;
    this._shakeSign = 0;
    this._shakePeakMs = 0;
  }

  isStreaming(now = performance.now()) {
    return this.lastPacketMs > 0 && (now - this.lastPacketMs) < this.graceMs;
  }

  recenter() {
    if (this.latestQuat) {
      this.refQuat = { ...this.latestQuat };
    }
    this.onRecenter();
  }

  connect() {
    if (this.reconnectTimer) {
      clearTimeout(this.reconnectTimer);
      this.reconnectTimer = null;
    }
    if (this.ws && (this.ws.readyState === WebSocket.OPEN || this.ws.readyState === WebSocket.CONNECTING)) {
      return;
    }

    try {
      const sock = new WebSocket(this.url);
      this.ws = sock;

      sock.onopen = () => {
        if (sock !== this.ws) return;
        this.wsConnected = true;
        this.onStatusChange(this);
        try { sock.send(JSON.stringify({ type: 'ping' })); } catch (_) {}
      };

      sock.onmessage = (ev) => {
        if (sock !== this.ws) return;
        try {
          this._handlePacket(JSON.parse(ev.data));
        } catch (_) {}
      };

      sock.onclose = () => {
        if (sock !== this.ws) return;
        this.ws = null;
        this.wsConnected = false;
        this.airpodsLive = false;
        this.onStatusChange(this);
        this._scheduleReconnect(1000);
      };

      sock.onerror = () => {
        if (sock !== this.ws) return;
        try { sock.close(); } catch (_) {}
      };
    } catch (_) {
      this._scheduleReconnect(1500);
    }
  }

  _scheduleReconnect(delayMs) {
    if (this.reconnectTimer) clearTimeout(this.reconnectTimer);
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = null;
      this.connect();
    }, delayMs);
  }

  _handlePacket(pkt) {
    if (pkt.type === 'recenter') {
      this.recenter();
      return;
    }
    if (pkt.type === 'status') {
      this.airpodsLive = !!pkt.airpodsConnected;
      this.onStatusChange(this);
      return;
    }
    if (pkt.type !== 'motion') return;

    const now = performance.now();
    this.airpodsLive = true;
    this.lastPacketMs = now;
    this.sensorLocation = pkt.sensorLocation || 'default';
    this.hz = pkt.hz || 0;
    this.latestQuat = pkt.quaternion;

    if (!this.refQuat) {
      this.refQuat = { ...pkt.quaternion };
    }

    const relQ = quatMultiply(quatInverse(this.refQuat), pkt.quaternion);
    const e = quatToEuler(relQ);
    this.relPitch = e.pitch;
    this.relRoll = e.roll;
    this.relYaw = e.yaw;

    const rr = pkt.rotationRate || { x: 0, y: 0, z: 0 };
    const ua = pkt.userAcceleration || { x: 0, y: 0, z: 0 };
    this.rotRate = rr;
    this.accel = ua;
    if (pkt.gravity) this.gravity = pkt.gravity;

    const absP = Math.abs(rr.x);
    const absR = Math.abs(rr.y);
    const yawRate = rr.z;
    const absY = Math.abs(yawRate);
    const rotMag = Math.hypot(rr.x, rr.y, rr.z);
    const accMag = Math.hypot(ua.x, ua.y, ua.z);

    let gLevel = 0;

    // 1. Head Shake (opposing yaw velocity spikes within 420ms)
    if (absY > this.thresholds.shake && absY > absP * 1.15) {
      gLevel = Math.min(1, absY / 5);
      const sign = Math.sign(yawRate);
      if (this._shakeSign !== 0 && sign !== this._shakeSign && (now - this._shakePeakMs) < 420) {
        if (now - this._lastShakeMs > 950) {
          this._lastShakeMs = now;
          this._shakeSign = 0;
          this.onShake();
        }
      } else {
        this._shakeSign = sign;
        this._shakePeakMs = now;
      }
    }

    // 2. Quick Nod (sharp pitch velocity pulse while yaw stays calm)
    if (absP > this.thresholds.nod && absY < this.thresholds.shake * 0.85 && absR < 2.2) {
      gLevel = Math.max(gLevel, Math.min(1, absP / 4));
      if (now - this._lastNodMs > 420 && now - this._lastShakeMs > 550) {
        this._lastNodMs = now;
        this.onNod();
      }
    }

    // 3. Cheek / AirPod Stem Tap (sharp linear impulse with low angular velocity)
    if (this.thresholds.enableTap && accMag > this.thresholds.tap && rotMag < 1.9) {
      gLevel = Math.max(gLevel, Math.min(1, accMag / 1.5));
      if (now - this._lastTapMs > 1100) {
        this._lastTapMs = now;
        this.onTap();
      }
    }

    this.lastGestureLevel = gLevel;
    this.onMotion(this, gLevel);
  }
}

/**
 * Opt-in 3D Eye Position Tracker (zero-build MediaPipe FaceLandmarker over CDN).
 * Never touches the webcam unless start() is explicitly invoked by selecting 6-DOF Hybrid mode.
 * Computes yaw-invariant metric 3D eye coordinates (xCm, yCm, zCm) relative to screen center
 * from human inter-pupillary distance (~6.3 cm), and releases the camera cleanly on stop().
 */
const MEDIAPIPE_BUNDLE_URL = 'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.14/vision_bundle.mjs';
const MEDIAPIPE_WASM_URL = 'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.14/wasm';
const FACE_MODEL_URL =
  'https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/1/face_landmarker.task';

export class WebcamEyeTracker {
  constructor(options = {}) {
    this.ipdCm = options.ipdCm ?? 6.3;
    this.cameraHFovDeg = options.cameraHFovDeg ?? 58;
    this.eyeAnchor = options.eyeAnchor || 'cyclopean'; // 'cyclopean' | 'right' | 'left'
    this.onStatusChange = options.onStatusChange || (() => {});

    this.state = 'idle'; // 'idle' | 'loading' | 'live' | 'error'
    this.errorMsg = '';
    this.faceDetected = false;
    this.lastDetectMs = 0;

    // Metric position in cm relative to screen center (x right, y up, z out toward viewer)
    this.rawCm = { x: 0, y: 0, z: 54 };
    this.offsetCm = { x: 0, y: 0 };
    this.hasCalibration = false;

    this._landmarker = null;
    this._stream = null;
    this._video = null;
    this._rafId = 0;
    this._lastVideoTime = -1;
    this._activeToken = 0;
  }

  isActive(now = performance.now()) {
    return this.state === 'live' && this.faceDetected && (now - this.lastDetectMs) < 900;
  }

  recenter() {
    if (this.faceDetected) {
      this.offsetCm.x = this.rawCm.x;
      this.offsetCm.y = this.rawCm.y;
      this.hasCalibration = true;
    }
  }

  getCalibratedCm() {
    return {
      x: this.rawCm.x - this.offsetCm.x,
      y: this.rawCm.y - this.offsetCm.y,
      z: this.rawCm.z,
    };
  }

  async start() {
    if (this.state === 'live' || this.state === 'loading') return;
    const token = ++this._activeToken;
    this.state = 'loading';
    this.errorMsg = '';
    this.onStatusChange(this);

    try {
      if (!navigator.mediaDevices?.getUserMedia) {
        throw new Error('Camera API unavailable in this browser context');
      }

      const streamPromise = navigator.mediaDevices.getUserMedia({
        video: {
          facingMode: 'user',
          width: { ideal: 640 },
          height: { ideal: 480 },
          frameRate: { ideal: 30 },
        },
        audio: false,
      });

      if (!this._landmarker) {
        const mp = await import(MEDIAPIPE_BUNDLE_URL);
        const vision = await mp.FilesetResolver.forVisionTasks(MEDIAPIPE_WASM_URL);
        this._landmarker = await mp.FaceLandmarker.createFromOptions(vision, {
          baseOptions: {
            modelAssetPath: FACE_MODEL_URL,
            delegate: 'GPU',
          },
          runningMode: 'VIDEO',
          numFaces: 1,
          outputFaceBlendshapes: false,
          outputFacialTransformationMatrixes: false,
        });
      }

      const stream = await streamPromise;
      if (token !== this._activeToken) {
        stream.getTracks().forEach((t) => t.stop());
        return;
      }

      this._stream = stream;
      const video = document.createElement('video');
      video.playsInline = true;
      video.muted = true;
      video.autoplay = true;
      video.srcObject = stream;
      await video.play();

      if (token !== this._activeToken) {
        stream.getTracks().forEach((t) => t.stop());
        return;
      }

      this._video = video;
      this._lastVideoTime = -1;
      this.state = 'live';
      this.onStatusChange(this);
      this._loop(token);
    } catch (err) {
      if (token !== this._activeToken) return;
      this.stop(false);
      this.state = 'error';
      this.errorMsg = err?.message || 'Camera permission or model load failed';
      this.onStatusChange(this);
    }
  }

  stop(notify = true) {
    this._activeToken++;
    if (this._rafId) {
      cancelAnimationFrame(this._rafId);
      this._rafId = 0;
    }
    if (this._stream) {
      this._stream.getTracks().forEach((t) => t.stop());
      this._stream = null;
    }
    if (this._video) {
      this._video.pause();
      this._video.srcObject = null;
      this._video = null;
    }
    this.faceDetected = false;
    this.state = 'idle';
    if (notify) this.onStatusChange(this);
  }

  _loop(token) {
    if (token !== this._activeToken || this.state !== 'live' || !this._video || !this._landmarker) return;
    this._rafId = requestAnimationFrame(() => this._loop(token));

    const v = this._video;
    if (v.readyState < 2 || v.currentTime === this._lastVideoTime) return;
    this._lastVideoTime = v.currentTime;

    const now = performance.now();
    let res;
    try {
      res = this._landmarker.detectForVideo(v, now);
    } catch (_) {
      return;
    }

    const lms = res?.faceLandmarks?.[0];
    if (!lms || lms.length < 400) {
      this.faceDetected = false;
      return;
    }

    const vw = v.videoWidth || 640;
    const vh = v.videoHeight || 480;
    const focalPx = (vw * 0.5) / Math.tan((this.cameraHFovDeg * 0.5 * Math.PI) / 180);

    // Iris centers 468 & 473 (~6.3 cm IPD); fallback to outer eye corners 33 & 263 (~9.0 cm)
    const hasIrides = lms.length >= 474;
    const pA = hasIrides ? lms[468] : lms[33];
    const pB = hasIrides ? lms[473] : lms[263];
    const refSpanCm = hasIrides ? this.ipdCm : 9.0;

    // 3D Euclidean pixel span prevents head yaw from foreshortening 2D IPD into false Z drift
    const span3dPx = Math.hypot(
      (pA.x - pB.x) * vw,
      (pA.y - pB.y) * vh,
      (pA.z - pB.z) * vw
    );
    if (span3dPx < 6) return;

    const zCm = Math.min(130, Math.max(22, (refSpanCm * focalPx) / span3dPx));

    // In raw front-camera frames, smaller x is viewer's right; compare pA.x vs pB.x to pick viewer's right/left eye
    const rightEye = pA.x < pB.x ? pA : pB;
    const leftEye = pA.x < pB.x ? pB : pA;
    let u = (pA.x + pB.x) * 0.5;
    let vv = (pA.y + pB.y) * 0.5;
    if (this.eyeAnchor === 'right') {
      u = rightEye.x;
      vv = rightEye.y;
    } else if (this.eyeAnchor === 'left') {
      u = leftEye.x;
      vv = leftEye.y;
    }

    const xCm = (((0.5 - u) * vw) / focalPx) * zCm;
    const yCm = (((0.5 - vv) * vh) / focalPx) * zCm;

    this.rawCm.x = xCm;
    this.rawCm.y = yCm;
    this.rawCm.z = zCm;

    if (!this.hasCalibration) {
      // Auto-zero initial resting eye offset on first lock so user starts centered on the portal
      this.offsetCm.x = xCm;
      this.offsetCm.y = yCm;
      this.hasCalibration = true;
    }

    this.faceDetected = true;
    this.lastDetectMs = now;
  }
}

const FS_EXPAND_SVG =
  '<polyline points="15 3 21 3 21 9"/><polyline points="9 21 3 21 3 15"/><line x1="21" y1="3" x2="14" y2="10"/><line x1="3" y1="21" x2="10" y2="14"/>';
const FS_EXIT_SVG =
  '<polyline points="4 14 10 14 10 20"/><polyline points="20 10 14 10 14 4"/><line x1="14" y1="10" x2="21" y2="3"/><line x1="3" y1="21" x2="10" y2="14"/>';

export function bindFullscreenButton(btnEl, iconEl, onResize) {
  function toggle() {
    const fsEl = document.fullscreenElement || document.webkitFullscreenElement;
    if (!fsEl) {
      const el = document.documentElement;
      if (el.requestFullscreen) el.requestFullscreen().catch(() => {});
      else if (el.webkitRequestFullscreen) el.webkitRequestFullscreen();
    } else {
      if (document.exitFullscreen) document.exitFullscreen().catch(() => {});
      else if (document.webkitExitFullscreen) document.webkitExitFullscreen();
    }
  }

  function sync() {
    const active = isFullscreenActive();
    if (iconEl) iconEl.innerHTML = active ? FS_EXIT_SVG : FS_EXPAND_SVG;
    if (btnEl) {
      btnEl.classList.toggle('active', active);
      btnEl.setAttribute('aria-pressed', String(active));
    }
    if (onResize) onResize(active);
  }

  if (btnEl) {
    btnEl.setAttribute('aria-pressed', String(isFullscreenActive()));
    btnEl.addEventListener('click', toggle);
  }
  document.addEventListener('fullscreenchange', sync);
  document.addEventListener('webkitfullscreenchange', sync);
  return toggle;
}
