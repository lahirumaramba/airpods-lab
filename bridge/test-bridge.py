#!/usr/bin/env python3
"""
Standalone AirPods Lab Bridge debugger (zero external dependencies).
Tests ws://127.0.0.1:8765 independently of the browser and 3D visuals.

Usage:
  python3 bridge/test-bridge.py
  python3 bridge/test-bridge.py --raw   # print raw JSON lines
"""

import base64
import hashlib
import json
import math
import os
import socket
import struct
import sys
import time

HOST = "127.0.0.1"
PORT = 8765
RAW_MODE = "--raw" in sys.argv


def recv_exact(sock: socket.socket, n: int) -> bytes:
    buf = bytearray()
    while len(buf) < n:
        chunk = sock.recv(n - len(buf))
        if not chunk:
            raise ConnectionError("Socket closed by bridge")
        buf.extend(chunk)
    return bytes(buf)


def ws_connect() -> socket.socket:
    sock = socket.create_connection((HOST, PORT), timeout=3.0)
    sock.settimeout(5.0)
    key = base64.b64encode(os.urandom(16)).decode("ascii")
    req = (
        f"GET / HTTP/1.1\r\n"
        f"Host: {HOST}:{PORT}\r\n"
        f"Upgrade: websocket\r\n"
        f"Connection: Upgrade\r\n"
        f"Sec-WebSocket-Key: {key}\r\n"
        f"Sec-WebSocket-Version: 13\r\n\r\n"
    )
    sock.sendall(req.encode("ascii"))

    resp = bytearray()
    while b"\r\n\r\n" not in resp:
        chunk = sock.recv(4096)
        if not chunk:
            raise ConnectionError("Handshake closed before response")
        resp.extend(chunk)

    header = resp.split(b"\r\n\r\n", 1)[0].decode("latin1")
    first_line = header.splitlines()[0] if header else ""
    if "101" not in first_line:
        raise RuntimeError(f"WebSocket handshake failed: {first_line!r}\n{header}")

    expected_accept = base64.b64encode(
        hashlib.sha1((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode("ascii")).digest()
    ).decode("ascii")
    if expected_accept not in header:
        raise RuntimeError(f"Invalid Sec-WebSocket-Accept header:\n{header}")

    return sock


def ws_recv_text(sock: socket.socket) -> str:
    while True:
        hdr = recv_exact(sock, 2)
        opcode = hdr[0] & 0x0F
        masked = (hdr[1] & 0x80) != 0
        length = hdr[1] & 0x7F
        if length == 126:
            length = struct.unpack("!H", recv_exact(sock, 2))[0]
        elif length == 127:
            length = struct.unpack("!Q", recv_exact(sock, 8))[0]
        mask = recv_exact(sock, 4) if masked else b""
        payload = bytearray(recv_exact(sock, length))
        if masked:
            for i in range(length):
                payload[i] ^= mask[i % 4]
        if opcode == 0x8:
            raise ConnectionError("Bridge sent Close frame")
        if opcode == 0x1:
            return payload.decode("utf-8", errors="replace")


def main() -> None:
    print(f"🔌 Connecting to ws://{HOST}:{PORT} ...")
    try:
        sock = ws_connect()
    except Exception as e:
        print(f"❌ Could not connect to bridge: {e}")
        print("   Make sure AirPodsLabBridge.app is running (bash bridge/build.sh && open bridge/AirPodsLabBridge.app)")
        sys.exit(1)

    print("✅ WebSocket handshake OK! Waiting for packets (Ctrl+C to stop)...\n")
    count = 0
    t0 = time.monotonic()
    rx_hz = 0.0

    try:
        while True:
            text = ws_recv_text(sock)
            if RAW_MODE:
                print(text, flush=True)
                continue

            msg = json.loads(text)
            mtype = msg.get("type")
            if mtype == "status":
                print(
                    f"\n[STATUS] airpods={msg.get('airpodsConnected')} "
                    f"avail={msg.get('motionAvailable')} auth={msg.get('authStatus')} "
                    f"clients={msg.get('clients')} v={msg.get('bridgeVersion')}",
                    flush=True,
                )
            elif mtype == "motion":
                count += 1
                now = time.monotonic()
                if now - t0 >= 1.0:
                    rx_hz = count / (now - t0)
                    count = 0
                    t0 = now
                att = msg["attitude"]
                rr = msg["rotationRate"]
                ua = msg["userAcceleration"]
                p = math.degrees(att["pitch"])
                r = math.degrees(att["roll"])
                y = math.degrees(att["yaw"])
                bud = msg.get("sensorLocation", "?")
                gesture = ""
                if abs(rr["x"]) > 2.1:
                    gesture = "  💥 NOD"
                elif abs(rr["z"]) > 2.6:
                    gesture = "  🌊 SHAKE"
                elif math.sqrt(ua["x"] ** 2 + ua["y"] ** 2 + ua["z"] ** 2) > 0.75:
                    gesture = "  ⚡ TAP"

                line = (
                    f"\r🎧 [{bud:5s}] {rx_hz:4.0f} Hz | "
                    f"pitch:{p:+6.1f}° roll:{r:+6.1f}° yaw:{y:+6.1f}° | "
                    f"rot:({rr['x']:+5.2f},{rr['y']:+5.2f},{rr['z']:+5.2f}) | "
                    f"acc:({ua['x']:+5.2f},{ua['y']:+5.2f},{ua['z']:+5.2f}){gesture:12s}"
                )
                sys.stdout.write(line)
                sys.stdout.flush()
    except KeyboardInterrupt:
        print("\n👋 Stopped.")
    finally:
        sock.close()


if __name__ == "__main__":
    main()
