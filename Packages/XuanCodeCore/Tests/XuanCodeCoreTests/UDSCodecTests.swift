import XCTest
@testable import XuanCodeCore

final class UDSCodecTests: XCTestCase {
    func testEncodeRequestsAndReadOnlySafety() {
        XCTAssertEqual(UDSCodec.encode(.readDataByIdentifier(0xF190)), Data([0x22, 0xF1, 0x90]))
        XCTAssertTrue(UDSRequest.readDataByIdentifier(0xF190).isReadOnlySafe)
        XCTAssertTrue(UDSRequest.testerPresent(suppressResponse: false).isReadOnlySafe)
        XCTAssertTrue(UDSRequest.diagnosticSessionControl(.extendedDiagnosticSession).isReadOnlySafe)

        XCTAssertEqual(UDSCodec.encode(.writeDataByIdentifier(did: 0x3000, data: Data([0x01, 0x02]))), Data([0x2E, 0x30, 0x00, 0x01, 0x02]))
        XCTAssertFalse(UDSRequest.writeDataByIdentifier(did: 0x3000, data: Data([0x01])).isReadOnlySafe)
        XCTAssertFalse(UDSRequest.ecuReset(.softReset).isReadOnlySafe)
        XCTAssertFalse(UDSRequest.diagnosticSessionControl(.programmingSession).isReadOnlySafe)
    }

    func testDecodePositiveResponses() throws {
        let sessionResp = try UDSCodec.decodeResponse(Data([0x50, 0x03, 0x00, 0x32]))
        XCTAssertEqual(sessionResp, .diagnosticSessionControlPositive(session: 0x03, timingData: Data([0x00, 0x32])))

        let readResp = try UDSCodec.decodeResponse(Data([0x62, 0x30, 0x00, 0xAA, 0xBB]))
        XCTAssertEqual(readResp, .readDataByIdentifierPositive(did: 0x3000, data: Data([0xAA, 0xBB])))

        let writeResp = try UDSCodec.decodeResponse(Data([0x6E, 0x30, 0x00]))
        XCTAssertEqual(writeResp, .writeDataByIdentifierPositive(did: 0x3000))

        let resetResp = try UDSCodec.decodeResponse(Data([0x51, 0x03]))
        XCTAssertEqual(resetResp, .ecuResetPositive(resetType: 0x03))

        let tpResp = try UDSCodec.decodeResponse(Data([0x7E, 0x00]))
        XCTAssertEqual(tpResp, .testerPresentPositive(subFunction: 0x00))
    }

    func testDecodeNegativeResponse() throws {
        let resp = try UDSCodec.decodeResponse(Data([0x7F, 0x2E, 0x33]))
        XCTAssertEqual(resp, .negativeResponse(serviceId: 0x2E, nrc: .securityAccessDenied))

        let pending = try UDSCodec.decodeResponse(Data([0x7F, 0x22, 0x78]))
        XCTAssertEqual(pending, .negativeResponse(serviceId: 0x22, nrc: .responsePending))
    }

    func testMalformedResponsesThrow() {
        XCTAssertThrowsError(try UDSCodec.decodeResponse(Data())) { error in
            XCTAssertEqual(error as? UDSCodecError, .emptyPayload)
        }
        XCTAssertThrowsError(try UDSCodec.decodeResponse(Data([0x62, 0xF1]))) { error in
            XCTAssertEqual(error as? UDSCodecError, .truncatedResponse(serviceId: 0x62, expectedMinBytes: 3, actualBytes: 2))
        }
    }
}
