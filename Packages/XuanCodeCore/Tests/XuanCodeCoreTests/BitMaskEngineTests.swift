import XCTest
@testable import XuanCodeCore

final class BitMaskEngineTests: XCTestCase {
    func testSingleBitPreservesNeighbors() throws {
        let original: UInt8 = 0b1010_0110
        let setLSB = try BitMaskEngine.applyValue(1, to: original, mask: 0x01)
        XCTAssertEqual(setLSB, 0b1010_0111)
        XCTAssertEqual(try BitMaskEngine.readValue(from: setLSB, mask: 0x01), 1)

        let clearMSB = try BitMaskEngine.applyValue(0, to: original, mask: 0x80)
        XCTAssertEqual(clearMSB, 0b0010_0110)
    }

    func testMultiBitContiguousMask() throws {
        // mask = 0x0C (bits 2..3), preserve bits 0..1 and 4..7
        let original: UInt8 = 0b1101_0111
        let updated = try BitMaskEngine.applyValue(0b10, to: original, mask: 0x0C)
        XCTAssertEqual(updated, 0b1101_1011)
        XCTAssertEqual(try BitMaskEngine.readValue(from: updated, mask: 0x0C), 0b10)
    }

    func testNonContiguousMask() throws {
        // mask = 0b0100_0010 (bits 1 and 6)
        let original: UInt8 = 0b1010_1001
        let updated = try BitMaskEngine.applyValue(0b11, to: original, mask: 0b0100_0010)
        XCTAssertEqual(updated, 0b1110_1011)
        XCTAssertEqual(try BitMaskEngine.readValue(from: updated, mask: 0b0100_0010), 0b11)
    }

    func testErrorCases() {
        XCTAssertThrowsError(try BitMaskEngine.applyValue(1, to: 0, mask: 0x00)) { error in
            XCTAssertEqual(error as? BitMaskError, .zeroMask)
        }
        XCTAssertThrowsError(try BitMaskEngine.applyValue(4, to: 0, mask: 0x0C)) { error in
            XCTAssertEqual(
                error as? BitMaskError,
                .valueExceedsMaskCapacity(value: 4, maxAllowed: 3, mask: 0x0C)
            )
        }
        XCTAssertThrowsError(try BitMaskEngine.updateBytes([0x00, 0x01], offset: 2, mask: 0x01, value: 1)) { error in
            XCTAssertEqual(error as? BitMaskError, .byteOffsetOutOfRange(offset: 2, count: 2))
        }
    }

    func testDiffDataGroupsAnnotatesParameters() {
        let orig = [DataGroupSnapshot(id: 0x3000, name: "DG_A", bytes: [0x01, 0x04], isDemoPlaceholder: true)]
        let mod = [DataGroupSnapshot(id: 0x3000, name: "DG_A", bytes: [0x01, 0x08], isDemoPlaceholder: true)]
        let param = CodingParameter(
            id: "p1",
            name: "迎宾灯档位",
            description: "",
            datagroup: 0x3000,
            byteOffset: 1,
            mask: 0x0C,
            options: [],
            isDemoPlaceholder: true
        )

        let diffs = BitMaskEngine.diffDataGroups(original: orig, modified: mod, parameters: [param])
        XCTAssertEqual(diffs.count, 1)
        XCTAssertEqual(diffs[0].byteOffset, 1)
        XCTAssertEqual(diffs[0].oldValue, 0x04)
        XCTAssertEqual(diffs[0].newValue, 0x08)
        XCTAssertEqual(diffs[0].bitChanges.count, 2)
        XCTAssertEqual(diffs[0].relatedParameterNames, ["迎宾灯档位"])
    }
}
