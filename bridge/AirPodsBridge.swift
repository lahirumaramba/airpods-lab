import AppKit
import CoreMotion
import CryptoKit
import Darwin
import Foundation

// MARK: - Telemetry Payloads

struct QuaternionPayload: Encodable {
    let x: Double
    let y: Double
    let z: Double
    let w: Double
}

struct Vector3Payload: Encodable {
    let x: Double
    let y: Double
    let z: Double
}

struct AttitudePayload: Encodable {
    let pitch: Double
    let roll: Double
    let yaw: Double
}

struct MotionPacket: Encodable {
    let type: String
    let timestamp: Double
    let connected: Bool
    let sensorLocation: String
    let hz: Double
    let attitude: AttitudePayload
    let quaternion: QuaternionPayload
    let rotationRate: Vector3Payload
    let userAcceleration: Vector3Payload
    let gravity: Vector3Payload
}

struct StatusPacket: Encodable {
    let type: String
    let bridgeVersion: String
    let airpodsConnected: Bool
    let motionAvailable: Bool
    let authStatus: String
    let clients: Int
}

struct ClientCommand: Decodable {
    let type: String
}

// MARK: - Pure RFC 6455 Loopback WebSocket Server (127.0.0.1, Zero Dependencies)

final class LocalWebSocketServer {
    private let port: UInt16
    private let acceptQueue = DispatchQueue(label: "com.airpodslab.ws.accept", qos: .utility)
    private let writeQueue = DispatchQueue(label: "com.airpodslab.ws.write", qos: .userInteractive)
    private var serverFD: Int32 = -1
    private var clientFDs: Set<Int32> = []
    private var isStopped = false

    var onClientCountChanged: ((Int) -> Void)?
    var onCommandReceived: ((String) -> Void)?
    var onServerStatusChanged: ((String) -> Void)?

    init(port: UInt16 = 8765) {
        self.port = port
    }

    func start() throws {
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else {
            throw NSError(domain: "AirPodsLabBridge", code: Int(errno), userInfo: [NSLocalizedDescriptionKey: "socket() failed: \(errno)"])
        }

        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(fd, SOL_SOCKET, SO_REUSEPORT, &yes, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.bind(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0 else {
            let err = errno
            Darwin.close(fd)
            throw NSError(domain: "AirPodsLabBridge", code: Int(err), userInfo: [NSLocalizedDescriptionKey: "bind(127.0.0.1:\(port)) failed: errno \(err)"])
        }

        guard Darwin.listen(fd, 16) == 0 else {
            let err = errno
            Darwin.close(fd)
            throw NSError(domain: "AirPodsLabBridge", code: Int(err), userInfo: [NSLocalizedDescriptionKey: "listen() failed: errno \(err)"])
        }

        self.serverFD = fd
        self.isStopped = false
        print("[WS] Listening on ws://127.0.0.1:\(port)")
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.onServerStatusChanged?("ws://127.0.0.1:\(self.port)")
        }

        acceptQueue.async { [weak self] in
            self?.acceptLoop()
        }
    }

    func stop() {
        isStopped = true
        if serverFD >= 0 {
            Darwin.shutdown(serverFD, SHUT_RDWR)
            Darwin.close(serverFD)
            serverFD = -1
        }
        writeQueue.async { [weak self] in
            guard let self else { return }
            for fd in self.clientFDs {
                Darwin.shutdown(fd, SHUT_RDWR)
                Darwin.close(fd)
            }
            self.clientFDs.removeAll()
        }
    }

    func broadcast(_ payload: Data) {
        let frame = Self.makeFrame(opcode: 0x1, payload: payload)
        writeQueue.async { [weak self] in
            guard let self, !self.clientFDs.isEmpty else { return }
            var dead: [Int32] = []
            for fd in self.clientFDs {
                if !Self.writeAll(fd: fd, data: frame) {
                    dead.append(fd)
                }
            }
            if !dead.isEmpty {
                for fd in dead {
                    self.clientFDs.remove(fd)
                    Darwin.close(fd)
                }
                self.notifyClientCountLocked()
            }
        }
    }

    // MARK: Accept & Handshake

    private func acceptLoop() {
        while !isStopped && serverFD >= 0 {
            var clientAddr = sockaddr_in()
            var clientLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            let clientFD = withUnsafeMutablePointer(to: &clientAddr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                    Darwin.accept(serverFD, sockPtr, &clientLen)
                }
            }
            if clientFD < 0 {
                if isStopped { break }
                continue
            }

            var yes: Int32 = 1
            setsockopt(clientFD, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))
            setsockopt(clientFD, IPPROTO_TCP, TCP_NODELAY, &yes, socklen_t(MemoryLayout<Int32>.size))

            DispatchQueue.global(qos: .userInteractive).async { [weak self] in
                self?.handleClient(fd: clientFD)
            }
        }
    }

    private func handleClient(fd: Int32) {
        guard performHandshake(fd: fd) else {
            Darwin.close(fd)
            return
        }

        writeQueue.async { [weak self] in
            guard let self else { return }
            self.clientFDs.insert(fd)
            print("[WS] Browser connected (\(self.clientFDs.count) active)")
            self.notifyClientCountLocked()
        }

        readClientFrames(fd: fd)

        writeQueue.async { [weak self] in
            guard let self else { return }
            if self.clientFDs.remove(fd) != nil {
                Darwin.close(fd)
                print("[WS] Browser disconnected (\(self.clientFDs.count) active)")
                self.notifyClientCountLocked()
            }
        }
    }

    private func performHandshake(fd: Int32) -> Bool {
        var reqData = Data()
        var buf = [UInt8](repeating: 0, count: 4096)
        let marker = Data("\r\n\r\n".utf8)

        while reqData.count < 16384 {
            let n = Darwin.read(fd, &buf, buf.count)
            if n <= 0 { return false }
            reqData.append(contentsOf: buf[0..<n])
            if reqData.range(of: marker) != nil { break }
        }

        guard let headerText = String(data: reqData, encoding: .utf8) else { return false }

        var wsKey: String?
        for line in headerText.components(separatedBy: "\r\n") {
            let parts = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            if parts.count == 2 && parts[0].trimmingCharacters(in: .whitespaces).lowercased() == "sec-websocket-key" {
                wsKey = parts[1].trimmingCharacters(in: .whitespaces)
                break
            }
        }

        guard let key = wsKey, !key.isEmpty else {
            let resp = "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 27\r\nConnection: close\r\n\r\nAirPods Lab WebSocket Ready"
            _ = Self.writeAll(fd: fd, data: Data(resp.utf8))
            return false
        }

        let acceptInput = key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
        let sha1 = Insecure.SHA1.hash(data: Data(acceptInput.utf8))
        let acceptValue = Data(sha1).base64EncodedString()

        let response =
            "HTTP/1.1 101 Switching Protocols\r\n" +
            "Upgrade: websocket\r\n" +
            "Connection: Upgrade\r\n" +
            "Sec-WebSocket-Accept: \(acceptValue)\r\n\r\n"

        return Self.writeAll(fd: fd, data: Data(response.utf8))
    }

    private func readClientFrames(fd: Int32) {
        while !isStopped {
            guard let header = Self.readExact(fd: fd, count: 2) else { break }
            let opcode = header[0] & 0x0F
            let masked = (header[1] & 0x80) != 0
            var payloadLen = Int(header[1] & 0x7F)

            if payloadLen == 126 {
                guard let ext = Self.readExact(fd: fd, count: 2) else { break }
                payloadLen = (Int(ext[0]) << 8) | Int(ext[1])
            } else if payloadLen == 127 {
                guard let ext = Self.readExact(fd: fd, count: 8) else { break }
                var v: UInt64 = 0
                for b in ext { v = (v << 8) | UInt64(b) }
                if v > 1_048_576 { break }
                payloadLen = Int(v)
            }

            var maskKey: [UInt8] = []
            if masked {
                guard let m = Self.readExact(fd: fd, count: 4) else { break }
                maskKey = m
            }

            var payload: [UInt8] = []
            if payloadLen > 0 {
                guard let p = Self.readExact(fd: fd, count: payloadLen) else { break }
                payload = p
                if masked {
                    for i in 0..<payload.count {
                        payload[i] ^= maskKey[i % 4]
                    }
                }
            }

            if opcode == 0x8 {
                // Close frame
                break
            } else if opcode == 0x9 {
                // Ping -> reply with Pong
                let pong = Self.makeFrame(opcode: 0xA, payload: Data(payload))
                writeQueue.async {
                    _ = Self.writeAll(fd: fd, data: pong)
                }
            } else if opcode == 0x1 {
                let data = Data(payload)
                if let cmd = try? JSONDecoder().decode(ClientCommand.self, from: data) {
                    DispatchQueue.main.async { [weak self] in
                        self?.onCommandReceived?(cmd.type)
                    }
                }
            }
        }
    }

    private func notifyClientCountLocked() {
        let count = clientFDs.count
        DispatchQueue.main.async { [weak self] in
            self?.onClientCountChanged?(count)
        }
    }

    private static func readExact(fd: Int32, count: Int) -> [UInt8]? {
        var result = [UInt8](repeating: 0, count: count)
        var offset = 0
        while offset < count {
            let n = result.withUnsafeMutableBytes { raw -> Int in
                guard let base = raw.baseAddress else { return -1 }
                return Darwin.read(fd, base.advanced(by: offset), count - offset)
            }
            if n <= 0 { return nil }
            offset += n
        }
        return result
    }

    private static func writeAll(fd: Int32, data: Data) -> Bool {
        var offset = 0
        let total = data.count
        return data.withUnsafeBytes { raw -> Bool in
            guard let base = raw.baseAddress else { return false }
            while offset < total {
                let n = Darwin.write(fd, base.advanced(by: offset), total - offset)
                if n <= 0 { return false }
                offset += n
            }
            return true
        }
    }

    private static func makeFrame(opcode: UInt8, payload: Data) -> Data {
        let len = payload.count
        var frame = Data()
        frame.reserveCapacity(10 + len)
        frame.append(0x80 | (opcode & 0x0F))
        if len < 126 {
            frame.append(UInt8(len))
        } else if len <= 65535 {
            frame.append(126)
            frame.append(UInt8((len >> 8) & 0xFF))
            frame.append(UInt8(len & 0xFF))
        } else {
            frame.append(127)
            let u64 = UInt64(len)
            for shift in stride(from: 56, through: 0, by: -8) {
                frame.append(UInt8((u64 >> shift) & 0xFF))
            }
        }
        frame.append(payload)
        return frame
    }
}

// MARK: - AirPods Motion Controller & Menu Bar App

final class BridgeAppDelegate: NSObject, NSApplicationDelegate, CMHeadphoneMotionManagerDelegate {
    private let motionManager = CMHeadphoneMotionManager()
    private let motionQueue: OperationQueue = {
        let q = OperationQueue()
        q.name = "com.airpodslab.motion"
        q.maxConcurrentOperationCount = 1
        q.qualityOfService = .userInteractive
        return q
    }()

    private let wsServer = LocalWebSocketServer(port: 8765)
    private let encoder = JSONEncoder()

    private var statusItem: NSStatusItem!
    private var statusMenuItem: NSMenuItem!
    private var clientsMenuItem: NSMenuItem!
    private var rateMenuItem: NSMenuItem!

    private var isAirPodsConnected = false
    private var activeClientCount = 0
    private var serverStatusText = "ws://127.0.0.1:8765"
    private var sampleCount = 0
    private var lastRateCheck = Date()
    private var currentHz: Double = 0
    private var heartbeatTimer: Timer?

    private let webURLString = ProcessInfo.processInfo.environment["AIRPODS_LAB_URL"] ?? "http://127.0.0.1:8766"

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenuBar()
        startServer()
        startMotionTracking()
        startHeartbeat()
    }

    func applicationWillTerminate(_ notification: Notification) {
        heartbeatTimer?.invalidate()
        motionManager.stopDeviceMotionUpdates()
        wsServer.stop()
    }

    // MARK: Menu Bar UI

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.title = "🎧 Lab"
        }

        let menu = NSMenu()

        statusMenuItem = NSMenuItem(title: "AirPods: Waiting for earbuds…", action: nil, keyEquivalent: "")
        statusMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)

        clientsMenuItem = NSMenuItem(title: "Browser clients: 0 (\(serverStatusText))", action: nil, keyEquivalent: "")
        clientsMenuItem.isEnabled = false
        menu.addItem(clientsMenuItem)

        rateMenuItem = NSMenuItem(title: "Stream rate: 0 Hz", action: nil, keyEquivalent: "")
        rateMenuItem.isEnabled = false
        menu.addItem(rateMenuItem)

        menu.addItem(NSMenuItem.separator())

        let openItem = NSMenuItem(title: "Open AirPods Lab in Browser", action: #selector(openDemoInBrowser), keyEquivalent: "o")
        openItem.target = self
        menu.addItem(openItem)

        let recenterItem = NSMenuItem(title: "Broadcast Recenter", action: #selector(broadcastRecenter), keyEquivalent: "r")
        recenterItem.target = self
        menu.addItem(recenterItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(title: "Quit AirPods Lab Bridge", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    @objc private func openDemoInBrowser() {
        if let url = URL(string: webURLString) {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func broadcastRecenter() {
        let payload = #"{"type":"recenter"}"#
        if let data = payload.data(using: .utf8) {
            wsServer.broadcast(data)
        }
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }

    private func refreshMenuUI() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let connectedLabel = self.isAirPodsConnected ? "AirPods: Connected & Streaming" : "AirPods: Put in AirPods Pro (or disable Ear Detection)"
            self.statusMenuItem.title = connectedLabel
            self.clientsMenuItem.title = "Browser clients: \(self.activeClientCount) (\(self.serverStatusText))"
            self.rateMenuItem.title = String(format: "Stream rate: %.0f Hz", self.currentHz)
            self.statusItem.button?.title = self.isAirPodsConnected ? "🎧 Lab ●" : "🎧 Lab"
        }
    }

    // MARK: WebSocket Server

    private func startServer() {
        wsServer.onClientCountChanged = { [weak self] count in
            guard let self else { return }
            self.activeClientCount = count
            self.refreshMenuUI()
            self.sendStatusPacket()
        }

        wsServer.onServerStatusChanged = { [weak self] status in
            guard let self else { return }
            self.serverStatusText = status
            self.refreshMenuUI()
        }

        wsServer.onCommandReceived = { [weak self] cmd in
            if cmd == "ping" {
                self?.sendStatusPacket()
            }
        }

        do {
            try wsServer.start()
        } catch {
            serverStatusText = "ERROR: \(error.localizedDescription)"
            print("[Bridge] Failed to start WebSocket server: \(error)")
            refreshMenuUI()
        }
    }

    // MARK: CoreMotion Headphone Tracking

    private func authStatusString() -> String {
        switch CMHeadphoneMotionManager.authorizationStatus() {
        case .authorized: return "authorized"
        case .denied: return "denied"
        case .restricted: return "restricted"
        case .notDetermined: return "not_determined"
        @unknown default: return "unknown"
        }
    }

    private func sensorLocationString(_ loc: CMDeviceMotion.SensorLocation) -> String {
        switch loc {
        case .headphoneLeft: return "left"
        case .headphoneRight: return "right"
        case .default: return "default"
        @unknown default: return "unknown"
        }
    }

    private func startMotionTracking() {
        motionManager.delegate = self

        if CMHeadphoneMotionManager.authorizationStatus() == .notDetermined {
            NSApp.activate(ignoringOtherApps: true)
        }

        guard motionManager.isDeviceMotionAvailable else {
            print("[Motion] CMHeadphoneMotionManager reports unavailable on this system.")
            return
        }

        print("[Motion] Starting AirPods motion updates (auth: \(authStatusString()))...")
        motionManager.startDeviceMotionUpdates(to: motionQueue) { [weak self] motion, error in
            guard let self else { return }
            if let error {
                print("[Motion] Error: \(error.localizedDescription)")
                return
            }
            guard let motion else { return }

            if !self.isAirPodsConnected {
                self.isAirPodsConnected = true
                self.refreshMenuUI()
            }

            self.sampleCount += 1
            let now = Date()
            let dt = now.timeIntervalSince(self.lastRateCheck)
            if dt >= 1.0 {
                self.currentHz = Double(self.sampleCount) / dt
                self.sampleCount = 0
                self.lastRateCheck = now
                self.refreshMenuUI()
            }

            let q = motion.attitude.quaternion
            let packet = MotionPacket(
                type: "motion",
                timestamp: motion.timestamp,
                connected: true,
                sensorLocation: self.sensorLocationString(motion.sensorLocation),
                hz: self.currentHz,
                attitude: AttitudePayload(
                    pitch: motion.attitude.pitch,
                    roll: motion.attitude.roll,
                    yaw: motion.attitude.yaw
                ),
                quaternion: QuaternionPayload(x: q.x, y: q.y, z: q.z, w: q.w),
                rotationRate: Vector3Payload(
                    x: motion.rotationRate.x,
                    y: motion.rotationRate.y,
                    z: motion.rotationRate.z
                ),
                userAcceleration: Vector3Payload(
                    x: motion.userAcceleration.x,
                    y: motion.userAcceleration.y,
                    z: motion.userAcceleration.z
                ),
                gravity: Vector3Payload(
                    x: motion.gravity.x,
                    y: motion.gravity.y,
                    z: motion.gravity.z
                )
            )

            if let data = try? self.encoder.encode(packet) {
                self.wsServer.broadcast(data)
            }
        }
    }

    private func startHeartbeat() {
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.sendStatusPacket()
        }
    }

    private func sendStatusPacket() {
        let status = StatusPacket(
            type: "status",
            bridgeVersion: "1.1.0",
            airpodsConnected: isAirPodsConnected,
            motionAvailable: motionManager.isDeviceMotionAvailable,
            authStatus: authStatusString(),
            clients: activeClientCount
        )
        if let data = try? encoder.encode(status) {
            wsServer.broadcast(data)
        }
    }

    // MARK: CMHeadphoneMotionManagerDelegate

    func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) {
        print("[Motion] AirPods connected!")
        isAirPodsConnected = true
        refreshMenuUI()
        sendStatusPacket()
    }

    func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) {
        print("[Motion] AirPods disconnected.")
        isAirPodsConnected = false
        currentHz = 0
        refreshMenuUI()
        sendStatusPacket()
    }
}

// MARK: - Entry Point

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = BridgeAppDelegate()
app.delegate = delegate
app.run()
