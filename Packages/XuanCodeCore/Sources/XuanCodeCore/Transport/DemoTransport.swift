import Foundation

/// 内置演示车传输层（内存态模拟，记录真实格式的 HSFZ + UDS 报文日志）。
public actor DemoTransport: DiagnosticTransport {
    public nonisolated let kind: ConnectionTransportKind = .demo
    public nonisolated let isDemoTransport: Bool = true
    public nonisolated let allowsWriteOperations: Bool = true
    public nonisolated let packetLogger: PacketLogRecorder

    private var isConnected = false
    private var ecus: [ECUDescriptor]
    private let testerAddress: UInt8 = 0xF4

    public init(packetLogger: PacketLogRecorder = PacketLogRecorder()) {
        self.packetLogger = packetLogger
        self.ecus = DemoVehicleFixture.makeDemoECUs()
    }

    public func resetDemoVehicle() {
        ecus = DemoVehicleFixture.makeDemoECUs()
    }

    public func connect() async throws -> ProbeProtocolKind {
        isConnected = true
        await packetLogger.record(
            direction: .system,
            protocolKind: .demo,
            hexPayload: "DEMO-INIT",
            summary: "已连接内置 G28 LCI 演示车辆（全部数据为演示占位，非真车）。"
        )
        let aliveFrame = HSFZFrame.aliveCheck().encode()
        await packetLogger.record(
            direction: .tx,
            protocolKind: .demo,
            hexPayload: BitMaskEngine.formatHex(aliveFrame),
            summary: "模拟 HSFZ AliveCheck 请求"
        )
        await packetLogger.record(
            direction: .rx,
            protocolKind: .demo,
            hexPayload: BitMaskEngine.formatHex(HSFZFrame(controlWord: .aliveCheck).encode()),
            summary: "模拟 HSFZ AliveCheck 响应"
        )
        return .demo
    }

    public func disconnect() async {
        isConnected = false
        await packetLogger.record(
            direction: .system,
            protocolKind: .demo,
            hexPayload: "DEMO-CLOSE",
            summary: "已断开演示车辆连接。"
        )
    }

    public func readVehicleIdentity() async throws -> VehicleIdentity {
        guard isConnected else { throw TransportError.notConnected }
        let req = UDSCodec.encode(.readDataByIdentifier(0xF190))
        await packetLogger.record(
            direction: .tx,
            protocolKind: .demo,
            ecuAddress: 0x10,
            hexPayload: BitMaskEngine.formatHex(HSFZFrame.diagnostic(sourceAddress: testerAddress, targetAddress: 0x10, udsPayload: req).encode()),
            summary: UDSCodec.summarize(payload: req) + "（演示 VIN）"
        )
        let vinData = Data(DemoVehicleFixture.demoIdentity.vin.utf8)
        let resp = Data([0x62, 0xF1, 0x90]) + vinData
        await packetLogger.record(
            direction: .rx,
            protocolKind: .demo,
            ecuAddress: 0x10,
            hexPayload: BitMaskEngine.formatHex(HSFZFrame.diagnostic(sourceAddress: 0x10, targetAddress: testerAddress, udsPayload: resp).encode()),
            summary: UDSCodec.summarize(payload: resp)
        )
        return DemoVehicleFixture.demoIdentity
    }

    public func scanECUs() async throws -> [ECUDescriptor] {
        guard isConnected else { throw TransportError.notConnected }
        await packetLogger.record(
            direction: .system,
            protocolKind: .demo,
            hexPayload: "SCAN-DEMO",
            summary: "返回 \(ecus.count) 个演示控制单元（真车以实车扫描结果为准）。"
        )
        return ecus
    }

    public func readCodingData(ecuAddress: UInt16) async throws -> [DataGroupSnapshot] {
        guard isConnected else { throw TransportError.notConnected }
        guard let ecu = ecus.first(where: { $0.logicalAddress == ecuAddress }) else {
            throw TransportError.ecuNotFound(String(format: "0x%02X", ecuAddress))
        }
        let targetByte = UInt8(ecuAddress & 0xFF)
        for group in ecu.dataGroups {
            let req = UDSCodec.encode(.readDataByIdentifier(group.id))
            await packetLogger.record(
                direction: .tx,
                protocolKind: .demo,
                ecuAddress: ecuAddress,
                hexPayload: BitMaskEngine.formatHex(HSFZFrame.diagnostic(sourceAddress: testerAddress, targetAddress: targetByte, udsPayload: req).encode()),
                summary: UDSCodec.summarize(payload: req) + " [\(group.name)]"
            )
            var resp = Data([0x62, UInt8((group.id >> 8) & 0xFF), UInt8(group.id & 0xFF)])
            resp.append(contentsOf: group.bytes)
            await packetLogger.record(
                direction: .rx,
                protocolKind: .demo,
                ecuAddress: ecuAddress,
                hexPayload: BitMaskEngine.formatHex(HSFZFrame.diagnostic(sourceAddress: targetByte, targetAddress: testerAddress, udsPayload: resp).encode()),
                summary: UDSCodec.summarize(payload: resp) + " [DEMO]"
            )
        }
        return ecu.dataGroups
    }

    public func dryRunWriteCodingData(ecuAddress: UInt16, dataGroups: [DataGroupSnapshot]) async throws {
        guard isConnected else { throw TransportError.notConnected }
        guard let index = ecus.firstIndex(where: { $0.logicalAddress == ecuAddress }) else {
            throw TransportError.ecuNotFound(String(format: "0x%02X", ecuAddress))
        }
        let targetByte = UInt8(ecuAddress & 0xFF)
        for group in dataGroups {
            let req = UDSCodec.encode(.writeDataByIdentifier(did: group.id, data: Data(group.bytes)))
            await packetLogger.record(
                direction: .tx,
                protocolKind: .demo,
                ecuAddress: ecuAddress,
                hexPayload: BitMaskEngine.formatHex(HSFZFrame.diagnostic(sourceAddress: testerAddress, targetAddress: targetByte, udsPayload: req).encode()),
                summary: "[DRY-RUN] " + UDSCodec.summarize(payload: req)
            )
            let resp = Data([0x6E, UInt8((group.id >> 8) & 0xFF), UInt8(group.id & 0xFF)])
            await packetLogger.record(
                direction: .rx,
                protocolKind: .demo,
                ecuAddress: ecuAddress,
                hexPayload: BitMaskEngine.formatHex(HSFZFrame.diagnostic(sourceAddress: targetByte, targetAddress: testerAddress, udsPayload: resp).encode()),
                summary: "[DRY-RUN] " + UDSCodec.summarize(payload: resp)
            )
        }
        ecus[index].dataGroups = dataGroups
    }

    public func dryRunResetECU(ecuAddress: UInt16, resetType: UDSECUResetType) async throws {
        guard isConnected else { throw TransportError.notConnected }
        let targetByte = UInt8(ecuAddress & 0xFF)
        let req = UDSCodec.encode(.ecuReset(resetType))
        await packetLogger.record(
            direction: .tx,
            protocolKind: .demo,
            ecuAddress: ecuAddress,
            hexPayload: BitMaskEngine.formatHex(HSFZFrame.diagnostic(sourceAddress: testerAddress, targetAddress: targetByte, udsPayload: req).encode()),
            summary: "[DRY-RUN] " + UDSCodec.summarize(payload: req)
        )
        let resp = Data([0x51, resetType.rawValue])
        await packetLogger.record(
            direction: .rx,
            protocolKind: .demo,
            ecuAddress: ecuAddress,
            hexPayload: BitMaskEngine.formatHex(HSFZFrame.diagnostic(sourceAddress: targetByte, targetAddress: testerAddress, udsPayload: resp).encode()),
            summary: "[DRY-RUN] " + UDSCodec.summarize(payload: resp)
        )
    }

    public func restoreCodingData(ecuAddress: UInt16, dataGroups: [DataGroupSnapshot]) async throws {
        guard isConnected else { throw TransportError.notConnected }
        guard let index = ecus.firstIndex(where: { $0.logicalAddress == ecuAddress }) else {
            throw TransportError.ecuNotFound(String(format: "0x%02X", ecuAddress))
        }
        ecus[index].dataGroups = dataGroups
        await packetLogger.record(
            direction: .system,
            protocolKind: .demo,
            ecuAddress: ecuAddress,
            hexPayload: "DEMO-RESTORE",
            summary: "已在演示车中恢复 \(ecus[index].shortName) 备份字节。"
        )
    }
}
