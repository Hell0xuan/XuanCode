import XCTest
@testable import XuanCodeCore

final class HSFZFrameTests: XCTestCase {
    func testDiagnosticRoundTrip() throws {
        let uds = Data([0x22, 0xF1, 0x90])
        let frame = HSFZFrame.diagnostic(sourceAddress: 0xF4, targetAddress: 0x40, udsPayload: uds)
        let encoded = frame.encode()

        XCTAssertEqual(encoded.count, HSFZFrame.headerSize + 5)
        let (decoded, consumed) = try HSFZFrame.decode(from: encoded)
        XCTAssertEqual(consumed, encoded.count)
        XCTAssertEqual(decoded.controlWord, .diagnosticData)

        let diag = try decoded.parseDiagnosticPayload()
        XCTAssertEqual(diag.sourceAddress, 0xF4)
        XCTAssertEqual(diag.targetAddress, 0x40)
        XCTAssertEqual(diag.udsPayload, uds)
    }

    func testFragmentedStreamReassembly() throws {
        let frame = HSFZFrame.diagnostic(sourceAddress: 0xF4, targetAddress: 0x63, udsPayload: Data([0x22, 0x30, 0x01]))
        let wire = frame.encode()
        var decoder = HSFZStreamDecoder()
        var collected: [HSFZFrame] = []

        for byte in wire {
            let emitted = try decoder.append(Data([byte]))
            collected.append(contentsOf: emitted)
        }

        XCTAssertEqual(collected, [frame])
        XCTAssertEqual(decoder.bufferedByteCount, 0)
    }

    func testCoalescedMultiFrameStream() throws {
        let f1 = HSFZFrame.aliveCheck()
        let f2 = HSFZFrame.diagnostic(sourceAddress: 0x40, targetAddress: 0xF4, udsPayload: Data([0x62, 0x30, 0x00, 0x01]))
        let combined = f1.encode() + f2.encode()

        var decoder = HSFZStreamDecoder()
        let frames = try decoder.append(combined)
        XCTAssertEqual(frames, [f1, f2])
        XCTAssertEqual(decoder.bufferedByteCount, 0)
    }

    func testPayloadTooLargeThrows() {
        let hugeHeader = Data([0x01, 0x00, 0x00, 0x00, 0x00, 0x01])
        XCTAssertThrowsError(try HSFZFrame.decode(from: hugeHeader)) { error in
            XCTAssertEqual(error as? HSFZError, .payloadTooLarge(0x01000000))
        }
    }

    func testInvalidDiagnosticPayloadThrows() {
        let frame = HSFZFrame(controlWord: .diagnosticData, payload: Data([0xF4]))
        XCTAssertThrowsError(try frame.parseDiagnosticPayload()) { error in
            XCTAssertEqual(error as? HSFZError, .invalidDiagnosticPayload)
        }
    }
}
