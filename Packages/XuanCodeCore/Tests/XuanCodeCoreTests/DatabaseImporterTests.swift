import XCTest
@testable import XuanCodeCore

final class DatabaseImporterTests: XCTestCase {
    func testImportSampleYAML() throws {
        let data = Data(DemoCodingDatabase.sampleYAMLString.utf8)
        let db = try DatabaseImporter.importDatabase(from: data, format: .auto, fileName: "demo.yaml")

        XCTAssertEqual(db.id, "demo-yaml-import-v1")
        XCTAssertEqual(db.origin, .demoPlaceholder)
        XCTAssertEqual(db.ecuRuleSets.count, 1)
        let bdc = db.ecuRuleSets[0]
        XCTAssertEqual(bdc.ecu, "BDC_BODY3")
        XCTAssertEqual(bdc.cafdId, "CAFD_DEMO_BDC3_01")
        XCTAssertEqual(bdc.cafdVersion, "001.004.002")
        XCTAssertEqual(bdc.parameters.count, 1)
        XCTAssertEqual(bdc.parameters[0].datagroup, 0x3000)
        XCTAssertEqual(bdc.parameters[0].mask, 0x01)
        XCTAssertEqual(bdc.parameters[0].options.count, 2)
        XCTAssertEqual(bdc.parameters[0].preconditions.count, 2)
    }

    func testImportSampleJSON() throws {
        let data = Data(DemoCodingDatabase.sampleJSONString.utf8)
        let db = try DatabaseImporter.importDatabase(from: data, format: .auto, fileName: "demo.json")

        XCTAssertEqual(db.id, "demo-json-import-v1")
        XCTAssertEqual(db.ecuRuleSets[0].ecu, "KOMBI")
        XCTAssertEqual(db.ecuRuleSets[0].parameters[0].mask, 0x30)
        XCTAssertEqual(db.ecuRuleSets[0].parameters[0].riskLevel, .medium)
    }

    func testRejectsOptionExceedingMaskCapacity() {
        let badJSON = """
        {
          "name": "InvalidMaskDB",
          "ecus": [
            {
              "ecu": "BDC_BODY3",
              "cafdId": "CAFD_DEMO_01",
              "cafdVersion": "001.000.000",
              "parameters": [
                {
                  "name": "BadParam",
                  "datagroup": "0x3000",
                  "byte": 0,
                  "mask": "0x01",
                  "options": [
                    { "label": "Overflow", "value": "0x05" }
                  ]
                }
              ]
            }
          ]
        }
        """
        XCTAssertThrowsError(try DatabaseImporter.importDatabase(from: Data(badJSON.utf8), format: .json)) { error in
            if case DatabaseImportError.validationFailed(let issues) = error {
                XCTAssertFalse(issues.isEmpty)
            } else {
                XCTFail("Expected validationFailed, got \(error)")
            }
        }
    }

    func testRejectsEmptyInput() {
        XCTAssertThrowsError(try DatabaseImporter.importDatabase(from: Data(), format: .auto)) { error in
            XCTAssertEqual(error as? DatabaseImportError, .emptyInput)
        }
    }
}
