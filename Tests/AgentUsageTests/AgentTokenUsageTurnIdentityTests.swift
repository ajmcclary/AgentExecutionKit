import XCTest
import AgentUsage

/// Phase 3 (replay-safe usage accounting): a saved row carries the identity of the
/// logical turn it accounts for, and a write for an already-saved turn replaces its row.
final class AgentTokenUsageTurnIdentityTests: XCTestCase {
	private let stamp = Date(timeIntervalSince1970: 1_800_000_000)

	private func row(_ prompt: Int, _ turnID: String?) -> AgentTokenUsagePersist {
		AgentTokenUsagePersist(promptTokens: prompt, completionTokens: 1, timestamp: stamp, turnID: turnID)
	}

	private func decode(_ json: String) throws -> AgentTokenUsagePersist {
		try JSONDecoder().decode(AgentTokenUsagePersist.self, from: Data(json.utf8))
	}

	private func rowJSON(turnIDValue: String?) -> String {
		let key = turnIDValue.map { ",\"turnID\":\($0)" } ?? ""
		return "{\"promptTokens\":5,\"completionTokens\":1,\"estimatedUserInputTokens\":0,\"estimatedToolInputTokens\":0,\"estimatedToolOutputTokens\":0,\"timestamp\":0\(key)}"
	}

	func testTurnIDRoundTrips() throws {
		let original = row(10, "codex:t-1")
		let decoded = try JSONDecoder().decode(AgentTokenUsagePersist.self, from: JSONEncoder().encode(original))
		XCTAssertEqual(decoded, original)
		XCTAssertEqual(decoded.turnID, "codex:t-1")
	}

	func testRowWithoutTurnIDEncodesNoKey() throws {
		let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(row(10, nil))) as? [String: Any]
		XCTAssertNotNil(object)
		XCTAssertNil(object?["turnID"])
	}

	func testLegacyRowsLoadWithoutIdentity() throws {
		let decoded = try decode(rowJSON(turnIDValue: nil))
		XCTAssertNil(decoded.turnID)
		XCTAssertEqual(decoded.promptTokens, 5)
	}

	func testOversizedTurnIDDecodesAsNil() throws {
		let atBound = String(repeating: "a", count: AgentTokenUsagePersist.maxTurnIDBytes)
		XCTAssertEqual(AgentTokenUsagePersist.maxTurnIDBytes, 256)
		XCTAssertEqual(try decode(rowJSON(turnIDValue: "\"\(atBound)\"")).turnID, atBound)
		XCTAssertNil(try decode(rowJSON(turnIDValue: "\"\(atBound)b\"")).turnID)
		XCTAssertNil(try decode(rowJSON(turnIDValue: "\"\"")).turnID)
		XCTAssertNil(try decode(rowJSON(turnIDValue: "42")).turnID)
		// The bound is on UTF-8 bytes, not characters: 129 two-byte characters exceed it.
		XCTAssertNil(try decode(rowJSON(turnIDValue: "\"\(String(repeating: "é", count: 129))\"")).turnID)
		// The initializer applies the same bound.
		XCTAssertNil(row(1, atBound + "b").turnID)
		XCTAssertNil(row(1, "").turnID)
	}

	func testUpsertReplacesSameTurnInPlace() {
		let rows = [row(1, "t1"), row(2, "t2")]
		let result = AgentTokenUsagePersist.upserting(row(9, "t1"), into: rows)
		XCTAssertEqual(result.map(\.promptTokens), [9, 2])
		XCTAssertEqual(result.map(\.turnID), ["t1", "t2"])
	}

	func testUpsertAppendsNewOrMissingIdentity() {
		let rows = [row(1, "t1"), row(2, nil)]
		let withNil = AgentTokenUsagePersist.upserting(row(3, nil), into: rows)
		XCTAssertEqual(withNil.map(\.promptTokens), [1, 2, 3])
		let withNew = AgentTokenUsagePersist.upserting(row(4, "t9"), into: rows)
		XCTAssertEqual(withNew.map(\.promptTokens), [1, 2, 4])
	}

	func testUpsertKeepsRetentionBound() {
		var rows: [AgentTokenUsagePersist] = []
		for index in 0..<600 {
			rows = AgentTokenUsagePersist.upserting(row(1, "t\(index)"), into: rows)
		}
		XCTAssertEqual(rows.count, AgentTokenUsagePersist.maxRetainedTurns)
		XCTAssertTrue(rows[0].isCumulativeSummary)
		XCTAssertNil(rows[0].turnID)
		XCTAssertEqual(rows.last?.turnID, "t599")
		// A turn folded into the summary is gone as an identity: re-saving it appends.
		let replayed = AgentTokenUsagePersist.upserting(row(1, "t0"), into: rows)
		XCTAssertEqual(replayed.last?.turnID, "t0")
	}

	func testStrippingSummaryMetadataKeepsTurnID() {
		XCTAssertEqual(row(1, "t1").strippingSummaryMetadata().turnID, "t1")
	}

	func testHasProviderUsageIgnoresEstimates() {
		let estimates = AgentTokenUsagePersist(promptTokens: 0, completionTokens: 0, estimatedUserInputTokens: 40)
		XCTAssertFalse(estimates.hasProviderUsage)
		XCTAssertTrue(AgentTokenUsagePersist(promptTokens: 1, completionTokens: 0).hasProviderUsage)
		XCTAssertTrue(AgentTokenUsagePersist(promptTokens: 0, completionTokens: 1).hasProviderUsage)
		XCTAssertTrue(AgentTokenUsagePersist(promptTokens: 0, completionTokens: 0, contextUsedTokens: 1).hasProviderUsage)
	}
}
