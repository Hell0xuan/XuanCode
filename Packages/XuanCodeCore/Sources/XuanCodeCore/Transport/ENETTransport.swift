import Foundation
#if canImport(Network)
import Network
#endif

/// ENET Wi-Fi / 有线以太网连接参数配置。
public struct ENETConfiguration: Equatable, Codable, Sendable {
    public var host: String
    public var hsfzPort: UInt16
    public var doipPort: UInt16
    public var testerAddress: UInt16
    public var gatewayLogicalAddress: UInt16
    public var timeoutSeconds: TimeInterval
    public var preferredOrder: [ProbeProtocolKind]

    public init(
        host: String = "169.254.199.99",
        hsfzPort: UInt16 = 6801,
        doipPort: UInt16 = 13400,
        testerAddress: UInt16 = 0x0EF4,
        gatewayLogicalAddress: UInt16 = 0x0010,
        timeoutSeconds: TimeInterval = 3.0,
        preferredOrder: [ProbeProtocolKind] = [.hsfz, .doip]
    ) {
        self.host = host
        self.hsfzPort = hsfzPort
        self.doipPort = doipPort
        self.testerAddress = testerAddress
        self.gatewayLogicalAddress = gatewayLogicalAddress
        self.timeoutSeconds = timeoutSeconds
        self.preferredOrder = preferredOrder
    }
}

/// 真车 ENET Wi-Fi / 有线传输层：
/// - 支持 HSFZ (TCP 6801) 与 DoIP (TCP 13400) 双探测；
/// - 第一期在代码层硬性禁用一切写入与 ECU 复位指令（仅放行只读白名单服务）。
public actor ENETTransport: DiagnosticTransport {
    public nonisolated let kind: ConnectionTransportKind = .enet
    public nonisolated let isDemoTransport: Bool = false
    /// 第一期真车写入硬性禁用。
    public nonisolated let allowsWriteOperations: Bool = false
    public nonisolated let packetLogger: PacketLogRecorder

    public let configuration: ENETConfiguration
    private var activeProtocol: ProbeProtocolKind?

    #if canImport(Network)
    private var connection: NWConnection?
    private let networkQueue = DispatchQueue(label: "com.xuancode.enet.transport")
    #endif

    private var hsfzDecoder = HSFZStreamDecoder()
    private var doipDecoder = DoIPStreamDecoder()

    public init(
        configuration: ENETConfiguration = ENETConfiguration(),
        packetLogger: PacketLogRecorder = PacketLogRecorder()
    ) {
        self.configuration = configuration
        self.packetLogger = packetLogger
    }

    public func connect() async throws -> ProbeProtocolKind {
        var errors: [String] = []
        let candidates = configuration.preferredOrder.filter { $0 == .hsfz || $0 == .doip }
        let order = candidates.isEmpty ? [ProbeProtocolKind.hsfz, .doip] : candidates

        for proto in order {
            do {
                switch proto {
                case .hsfz:
                    try await probeHSFZ()
                case .doip:
                    try await probeDoIP()
                case .demo:
                    continue
                }
                activeProtocol = proto
                await packetLogger.record(
                    direction: .system,
                    protocolKind: proto,
                    hexPayload: "PROBE-OK",
                    summary: "ENET 双探测命中 \(proto.displayName) @ \(configuration.host)（第一期只读模式）。"
                )
                return proto
            } catch {
                errors.append("\(proto.rawValue.uppercased()): \(error.localizedDescription)")
                await closeSocket()
            }
        }
        throw TransportError.probeFailed(errors.joined(separator: " | "))
    }

    public func disconnect() async {
        let proto = activeProtocol ?? .hsfz
        await closeSocket()
        activeProtocol = nil
        await packetLogger.record(
            direction: .system,
            protocolKind: proto,
            hexPayload: "DISCONNECT",
            summary: "已断开 ENET 只读连接。"
        )
    }

    public func readVehicleIdentity() async throws -> VehicleIdentity {
        guard let activeProtocol else { throw TransportError.notConnected }
        let vinData = try await sendReadOnlyDID(target: configuration.gatewayLogicalAddress, did: 0xF190)
        let vin = String(data: vinData, encoding: .ascii)?
            .trimmingCharacters(in: .controlCharacters.union(.whitespaces)) ?? "UNKNOWN_VIN"

        let iLevelText: String
        if let rawILevel = try? await sendReadOnlyDID(target: configuration.gatewayLogicalAddress, did: 0xF101),
           let decoded = String(data: rawILevel, encoding: .ascii)?
            .trimmingCharacters(in: .controlCharacters.union(.whitespaces)),
           !decoded.isEmpty {
            iLevelText = decoded
        } else {
            iLevelText = "待真车核对（DID 0xF101 未返回）"
        }

        return VehicleIdentity(
            vin: vin,
            chassisCode: "G28 LCI（真车只读）",
            modelDescription: "已连接车辆（只读采集）",
            engineCode: "待扫描确认",
            iLevel: ILevel(shipment: "待读取", current: iLevelText, isDemoData: false),
            activeProtocol: activeProtocol,
            gatewayAddress: "\(configuration.host):\(activeProtocol == .hsfz ? configuration.hsfzPort : configuration.doipPort)",
            isDemoData: false
        )
    }

    public func scanECUs() async throws -> [ECUDescriptor] {
        guard activeProtocol != nil else { throw TransportError.notConnected }
        // 常见 G 系逻辑地址候选表（第一期仅发只读 TesterPresent 0x3E 探测响应，绝不写入）
        let probeTargets: [(UInt16, String, String, ECUSafetyClass)] = [
            (0x10, "ZGW", "中央网关（探测）", .standard),
            (0x40, "BDC_BODY3", "车身域控制器（探测）", .standard),
            (0x60, "KOMBI", "仪表组合（探测）", .standard),
            (0x63, "HU_MGU", "信息娱乐主机（探测）", .comfort),
            (0x78, "IHKA4", "自动空调（探测）", .comfort),
            (0x12, "DME", "发动机控制（探测·锁定保护）", .drivetrain),
            (0x01, "ACSM", "安全约束模块（探测·禁写）", .safetyCritical)
        ]

        var discovered: [ECUDescriptor] = []
        for (addr, shortName, displayName, safety) in probeTargets {
            if let _ = try? await sendReadOnlyUDS(targetAddress: addr, request: .testerPresent(suppressResponse: false)) {
                discovered.append(
                    ECUDescriptor(
                        id: String(format: "live-ecu-0x%02X", addr),
                        shortName: shortName,
                        displayName: displayName,
                        logicalAddress: addr,
                        cafd: CAFDSignature(id: "LIVE_PENDING_SVT", version: "0.0.0"),
                        safetyClass: safety,
                        isSignedOrLocked: true,
                        lockReason: "第一期真车模式全局只读，待核对实车 CAFD/SVT 与签名状态",
                        dataGroups: [],
                        isDemoData: false
                    )
                )
            }
        }
        return discovered
    }

    public func readCodingData(ecuAddress: UInt16) async throws -> [DataGroupSnapshot] {
        guard activeProtocol != nil else { throw TransportError.notConnected }
        // 第一期仅做标准只读 DID 读取示例（实际 G28 LCI 全量 CAFD DID 列表待真车核对后补充）
        let candidateDIDs: [(UInt16, String)] = [
            (0xF190, "VIN"),
            (0xF18C, "ECU_SERIAL"),
            (0xF101, "SVK_ILEVEL")
        ]
        var snapshots: [DataGroupSnapshot] = []
        for (did, label) in candidateDIDs {
            if let data = try? await sendReadOnlyDID(target: ecuAddress, did: did) {
                snapshots.append(
                    DataGroupSnapshot(id: did, name: label, bytes: Array(data), isDemoPlaceholder: false)
                )
            }
        }
        return snapshots
    }

    /// 第一期只读 UDS 请求通道；若传入 `0x2E` 或 `0x11` 直接硬性拦截抛错。
    public func sendReadOnlyUDS(targetAddress: UInt16, request: UDSRequest) async throws -> UDSResponse {
        guard request.isReadOnlySafe else {
            throw TransportError.liveWriteDisabledInPhase1
        }
        guard let activeProtocol else { throw TransportError.notConnected }

        let udsBytes = UDSCodec.encode(request)
        switch activeProtocol {
        case .hsfz:
            let frame = HSFZFrame.diagnostic(
                sourceAddress: UInt8(configuration.testerAddress & 0xFF),
                targetAddress: UInt8(targetAddress & 0xFF),
                udsPayload: udsBytes
            )
            let wire = frame.encode()
            await packetLogger.record(
                direction: .tx,
                protocolKind: .hsfz,
                ecuAddress: targetAddress,
                hexPayload: BitMaskEngine.formatHex(wire),
                summary: UDSCodec.summarize(payload: udsBytes)
            )
            let reply = try await sendAndReceiveHSFZ(wire)
            let parsed = try reply.parseDiagnosticPayload()
            await packetLogger.record(
                direction: .rx,
                protocolKind: .hsfz,
                ecuAddress: UInt16(parsed.sourceAddress),
                hexPayload: BitMaskEngine.formatHex(reply.encode()),
                summary: UDSCodec.summarize(payload: parsed.udsPayload)
            )
            return try UDSCodec.decodeResponse(parsed.udsPayload)

        case .doip:
            let frame = DoIPFrame.diagnosticMessage(
                sourceAddress: configuration.testerAddress,
                targetAddress: targetAddress,
                udsPayload: udsBytes
            )
            let wire = frame.encode()
            await packetLogger.record(
                direction: .tx,
                protocolKind: .doip,
                ecuAddress: targetAddress,
                hexPayload: BitMaskEngine.formatHex(wire),
                summary: UDSCodec.summarize(payload: udsBytes)
            )
            let reply = try await sendAndReceiveDoIPDiagnostic(wire)
            let parsed = try reply.parseDiagnosticMessage()
            await packetLogger.record(
                direction: .rx,
                protocolKind: .doip,
                ecuAddress: parsed.sourceAddress,
                hexPayload: BitMaskEngine.formatHex(reply.encode()),
                summary: UDSCodec.summarize(payload: parsed.udsPayload)
            )
            return try UDSCodec.decodeResponse(parsed.udsPayload)

        case .demo:
            throw TransportError.protocolError("ENETTransport 不支持 Demo 协议")
        }
    }

    // MARK: - 第一期硬性禁用所有写入/复位操作

    public func dryRunWriteCodingData(ecuAddress: UInt16, dataGroups: [DataGroupSnapshot]) async throws {
        throw TransportError.liveWriteDisabledInPhase1
    }

    public func dryRunResetECU(ecuAddress: UInt16, resetType: UDSECUResetType) async throws {
        throw TransportError.liveWriteDisabledInPhase1
    }

    public func restoreCodingData(ecuAddress: UInt16, dataGroups: [DataGroupSnapshot]) async throws {
        throw TransportError.liveWriteDisabledInPhase1
    }

    // MARK: - Private helpers

    private func sendReadOnlyDID(target: UInt16, did: UInt16) async throws -> Data {
        let resp = try await sendReadOnlyUDS(targetAddress: target, request: .readDataByIdentifier(did))
        switch resp {
        case .readDataByIdentifierPositive(_, let data):
            return data
        case .negativeResponse(_, let nrc):
            throw TransportError.protocolError(nrc.description)
        default:
            throw TransportError.protocolError("未收到预期的 ReadDID 响应")
        }
    }

    private func probeHSFZ() async throws {
        await packetLogger.record(
            direction: .system,
            protocolKind: .hsfz,
            hexPayload: "PROBE",
            summary: "探测 HSFZ \(configuration.host):\(configuration.hsfzPort)"
        )
        try await openSocket(host: configuration.host, port: configuration.hsfzPort)
        hsfzDecoder.reset()
        let alive = HSFZFrame.aliveCheck().encode()
        await packetLogger.record(
            direction: .tx,
            protocolKind: .hsfz,
            hexPayload: BitMaskEngine.formatHex(alive),
            summary: "HSFZ AliveCheck 探测"
        )
        _ = try await sendAndReceiveHSFZ(alive)
    }

    private func probeDoIP() async throws {
        await packetLogger.record(
            direction: .system,
            protocolKind: .doip,
            hexPayload: "PROBE",
            summary: "探测 DoIP \(configuration.host):\(configuration.doipPort)"
        )
        try await openSocket(host: configuration.host, port: configuration.doipPort)
        doipDecoder.reset()
        let req = DoIPFrame.routingActivationRequest(sourceAddress: configuration.testerAddress).encode()
        await packetLogger.record(
            direction: .tx,
            protocolKind: .doip,
            hexPayload: BitMaskEngine.formatHex(req),
            summary: "DoIP RoutingActivation 请求"
        )
        try await sendRaw(req)
        let response = try await receiveNextDoIPFrame()
        let routing = try response.parseRoutingActivationResponse()
        guard routing.isAccepted else {
            throw TransportError.probeFailed(String(format: "DoIP 路由激活被拒绝（0x%02X）", routing.responseCode))
        }
    }

    private func sendAndReceiveHSFZ(_ data: Data) async throws -> HSFZFrame {
        try await sendRaw(data)
        let deadline = Date().addingTimeInterval(configuration.timeoutSeconds)
        while Date() < deadline {
            let chunk = try await receiveRawChunk()
            let frames = try hsfzDecoder.append(chunk)
            if let match = frames.first(where: { $0.controlWord != .ack }) {
                return match
            }
            if let first = frames.first {
                return first
            }
        }
        throw TransportError.timeout
    }

    private func sendAndReceiveDoIPDiagnostic(_ data: Data) async throws -> DoIPFrame {
        try await sendRaw(data)
        let deadline = Date().addingTimeInterval(configuration.timeoutSeconds)
        while Date() < deadline {
            let frame = try await receiveNextDoIPFrame()
            if frame.payloadType == .diagnosticMessage {
                return frame
            }
            if frame.payloadType == .diagnosticMessageNegativeACK {
                throw TransportError.protocolError("DoIP DiagnosticMessage NACK")
            }
        }
        throw TransportError.timeout
    }

    private func receiveNextDoIPFrame() async throws -> DoIPFrame {
        let deadline = Date().addingTimeInterval(configuration.timeoutSeconds)
        while Date() < deadline {
            let chunk = try await receiveRawChunk()
            let frames = try doipDecoder.append(chunk)
            if let first = frames.first {
                return first
            }
        }
        throw TransportError.timeout
    }

    #if canImport(Network)
    private func openSocket(host: String, port: UInt16) async throws {
        await closeSocket()
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw TransportError.connectionFailed("无效端口：\(port)")
        }
        let nwHost = NWEndpoint.Host(host)
        let conn = NWConnection(host: nwHost, port: nwPort, using: .tcp)
        connection = conn

        let timeout = configuration.timeoutSeconds
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            final class OnceGate: @unchecked Sendable {
                private let lock = NSLock()
                private var resumed = false
                func claim() -> Bool {
                    lock.lock()
                    defer { lock.unlock() }
                    if resumed { return false }
                    resumed = true
                    return true
                }
            }
            let gate = OnceGate()

            conn.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if gate.claim() { continuation.resume() }
                case .failed(let error):
                    if gate.claim() { continuation.resume(throwing: TransportError.connectionFailed(error.localizedDescription)) }
                case .cancelled:
                    if gate.claim() { continuation.resume(throwing: TransportError.connectionFailed("连接已取消")) }
                default:
                    break
                }
            }
            conn.start(queue: networkQueue)
            networkQueue.asyncAfter(deadline: .now() + timeout) {
                if gate.claim() {
                    conn.cancel()
                    continuation.resume(throwing: TransportError.timeout)
                }
            }
        }
    }

    private func closeSocket() async {
        connection?.cancel()
        connection = nil
    }

    private func sendRaw(_ data: Data) async throws {
        guard let conn = connection else { throw TransportError.notConnected }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            conn.send(content: data, completion: .contentProcessed { error in
                if let error {
                    continuation.resume(throwing: TransportError.connectionFailed(error.localizedDescription))
                } else {
                    continuation.resume()
                }
            })
        }
    }

    private func receiveRawChunk() async throws -> Data {
        guard let conn = connection else { throw TransportError.notConnected }
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
            conn.receive(minimumIncompleteLength: 1, maximumLength: 8192) { content, _, isComplete, error in
                if let error {
                    continuation.resume(throwing: TransportError.connectionFailed(error.localizedDescription))
                    return
                }
                if let content, !content.isEmpty {
                    continuation.resume(returning: content)
                } else if isComplete {
                    continuation.resume(throwing: TransportError.connectionFailed("对端已关闭连接"))
                } else {
                    continuation.resume(returning: Data())
                }
            }
        }
    }
    #else
    private func openSocket(host: String, port: UInt16) async throws {
        throw TransportError.connectionFailed("当前平台不包含 Network.framework")
    }
    private func closeSocket() async {}
    private func sendRaw(_ data: Data) async throws {
        throw TransportError.notConnected
    }
    private func receiveRawChunk() async throws -> Data {
        throw TransportError.notConnected
    }
    #endif
}
