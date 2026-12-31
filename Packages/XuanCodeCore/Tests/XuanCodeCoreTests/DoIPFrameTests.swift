import XCTest
@testable import XuanCodeCore

final class DoIPFrameTests: XCTestCase {
    func testRoutingActivationRoundTrip() throws {
        let req = DoIPFrame.routingActivationRequest(sourceAddress: 0x0EF4, activationType: 0x00)
        let wire = req.encode()

        let (decoded, consumed) = try DoIPFrame.decode(from: wire)
        XCTAssertEqual(consumed, wire.count)
        XCTAssertEqual(decoded.protocolVersion, DoIPProtocolVersion.iso2012.rawValue)
        XCTAssertEqual(decoded.payloadType, .routingActivationRequest)
        XCTAssertEqual(decoded.payload.count, 7)
    }

    func testDiagnosticMessageRoundTrip() throws {
        let uds = Data([0x22, 0xF1, 0x01])
        let frame = DoIPFrame.diagnosticMessage(sourceAddress: 0x0EF4, targetAddress: 0x0040, udsPayload: uds)
        let wire = frame.encode()

        let (decoded, _) = try DoIPFrame.decode(from: wire)
        let diag = try decoded.parseDiagnosticMessage()
        XCTAssertEqual(diag.sourceAddress, 0x0EF4)
        XCTAssertEqual(diag.targetAddress, 0x0040)
        XCTAssertEqual(diag.udsPayload, uds)
    }

    func testInvalidInverseVersionRejected() {
        let bad = Data([0x02, 0x00, 0x80, 0x01, 0x00, 0x00, 0x00, 0x00])
        XCTAssertThrowsError(try DoIPFrame.decode(from: bad)) { error in
            XCTAssertEqual(error as? DoIPError, .invalidInverseVersion(version: 0x02, inverse: 0x00))
        }
    }

    func testFragmentedAndCoalescedStream() throws {
        let f1 = DoIPFrame.vehicleIdentificationRequest()
        let f2 = DoIPFrame.diagnosticMessage(sourceAddress: 0x0040, targetAddress: 0x0EF4, udsPayload: Data([0x62, 0xF1, 0x90]))
        let stream = f1.encode() + f2.encode()

        var decoder = DoIPStreamDecoder()
        let firstPart = try decoder.append(stream.prefix(5))
        XCTAssertTrue(firstPart.isEmpty)

        let secondPart = try decoder.append(stream.dropFirst(5))
        XCTAssertEqual(secondPart, [f1, f2])
        XCTAssertEqual(decoder.bufferedByteCount, 0)
    }

    func testVehicleAnnouncementParsing() throws {
        let vin = Data("DEMO0G28LCI330LI0".utf8)
        let addr = Data([0x00, 0x10])
        let eid = Data([0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF])
        let gid = Data([0x11, 0x22, 0x33, 0x44, 0x55, 0x66])
        let frame = DoIPFrame(payloadType: .vehicleAnnouncement, payload: vin + addr + eid + gid)

        let announcement = try frame.parseVehicleAnnouncement()
        XCTAssertEqual(announcement.vin, "DEMO0G28LCI330LI0")
        XCTAssertEqual(announcement.logicalAddress, 0x0010)
        XCTAssertEqual(announcement.eid, eid)
        XCTAssertEqual(announcement.gid, gid)
    }
}
