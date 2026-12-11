import AppKit
import CoreMotion
import Foundation
import Network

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

// MARK: - WebSocket Broadcast Server (Pure Network.framework)

final class LocalWebSocketServer {
    private let port: UInt16
    private let queue = DispatchQueue(label: "com.airpods3d.ws", qos: .userInteractive)
    private var listener: NWListener?
    private var readyConnections: [ObjectIdentifier: NWConnection] = [:]
    private var allConnections: [ObjectIdentifier: NWConnection] = [:]

    var onClientCountChanged: ((Int) -> Void)?
    var onCommandReceived: ((String) -> Void)?

    init(port: UInt16 = 8765) {
        self.port = port
    }

    func start() throws {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true

        let wsOptions = NWProtocolWebSocket.Options()
        wsOptions.autoReplyPing = true
        parameters.defaultProtocolStack.applicationProtocols.insert(wsOptions, at: 0)

        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw NSError(domain: "AirPods3DBridge", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid port \(port)"])
        }

        let listener = try NWListener(using: parameters, on: nwPort)
        self.listener = listener

        listener.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                print("[WS] Listening on ws://127.0.0.1:\(self.port)")
            case .failed(let error):
                print("[WS] Listener failed: \(error)")
            default:
                break
            }
        }

        listener.newConnectionHandler = { [weak self] connection in
            self?.handleNewConnection(connection)
        }

        listener.start(queue: queue)
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            for conn in self.allConnections.values {
                conn.cancel()
            }
            self.allConnections.removeAll()
            self.readyConnections.removeAll()
            self.listener?.cancel()
            self.listener = nil
        }
    }

    func broadcast(_ data: Data) {
        queue.async { [weak self] in
            guard let self, !self.readyConnections.isEmpty else { return }
            let metadata = NWProtocolWebSocket.Metadata(opcode: .text)
            let context = NWConnection.ContentContext(identifier: "airpods-frame", metadata: [metadata])
            for (id, conn) in self.readyConnections {
                conn.send(content: data, contentContext: context, isComplete: true, completion: .contentProcessed { [weak self] error in
                    if error != nil {
                        self?.removeConnection(id: id)
                    }
                })
            }
        }
    }

    func clientCount(completion: @escaping (Int) -> Void) {
        queue.async { [weak self] in
            completion(self?.readyConnections.count ?? 0)
        }
    }

    private func handleNewConnection(_ connection: NWConnection) {
        let id = ObjectIdentifier(connection)
        allConnections[id] = connection

        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                self.readyConnections[id] = connection
                print("[WS] Client connected (\(self.readyConnections.count) active)")
                self.notifyClientCount()
                self.receiveLoop(on: connection, id: id)
            case .failed, .cancelled:
                self.removeConnection(id: id)
            default:
                break
            }
        }

        connection.start(queue: queue)
    }

    private func receiveLoop(on connection: NWConnection, id: ObjectIdentifier) {
        connection.receiveMessage { [weak self] content, _, _, error in
            guard let self else { return }
            if let data = content, !data.isEmpty {
                if let cmd = try? JSONDecoder().decode(ClientCommand.self, from: data) {
                    DispatchQueue.main.async {
                        self.onCommandReceived?(cmd.type)
                    }
                }
            }
            if error != nil {
                self.removeConnection(id: id)
            } else {
                self.receiveLoop(on: connection, id: id)
            }
        }
    }

    private func removeConnection(id: ObjectIdentifier) {
        let existed = readyConnections.removeValue(forKey: id) != nil
        allConnections.removeValue(forKey: id)?.cancel()
        if existed {
            print("[WS] Client disconnected (\(readyConnections.count) active)")
            notifyClientCount()
        }
    }

    private func notifyClientCount() {
        let count = readyConnections.count
        DispatchQueue.main.async { [weak self] in
            self?.onClientCountChanged?(count)
        }
    }
}

// MARK: - AirPods Motion Controller & Menu Bar App

final class BridgeAppDelegate: NSObject, NSApplicationDelegate, CMHeadphoneMotionManagerDelegate {
    private let motionManager = CMHeadphoneMotionManager()
    private let motionQueue: OperationQueue = {
        let q = OperationQueue()
        q.name = "com.airpods3d.motion"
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

        clientsMenuItem = NSMenuItem(title: "Browser clients: 0 (ws://127.0.0.1:8765)", action: nil, keyEquivalent: "")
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
            self.clientsMenuItem.title = "Browser clients: \(self.activeClientCount) (ws://127.0.0.1:8765)"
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

        wsServer.onCommandReceived = { [weak self] cmd in
            if cmd == "ping" {
                self?.sendStatusPacket()
            }
        }

        do {
            try wsServer.start()
        } catch {
            print("[Bridge] Failed to start WebSocket server: \(error)")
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
            bridgeVersion: "1.0.0",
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
