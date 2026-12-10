import XCTest
import AIClientKit
import AgentClaudeHeadless

/// Phase 7b: a one-shot Claude run's `message_stop` carries cache reads and writes and
/// the model the CLI reported, so title and context runs are recorded like turns.
final class ClaudeHeadlessUsageFieldsTests: XCTestCase {
	private func stop(_ lines: [String]) throws -> AIStreamResult? {
		let parser = ClaudeHeadlessEventParser(reasoningEnabled: false)
		var all: [AIStreamResult] = []
		for line in lines { all += try parser.parseStreamEvents(Data(line.utf8)) }
		return all.last(where: { $0.type == "message_stop" })
	}

	func testHeadlessResultCarriesCacheFields() throws {
		let value = try stop([#"{"type":"result","result":"ok","usage":{"input_tokens":3,"output_tokens":4,"cache_read_input_tokens":90,"cache_creation_input_tokens":12}}"#])
		XCTAssertEqual(value?.cachedInputTokens, 90)
		XCTAssertEqual(value?.cacheWriteTokens, 12)
	}

	func testHeadlessResultWithoutCacheKeysLeavesNil() throws {
		let value = try stop([#"{"type":"result","result":"ok","usage":{"input_tokens":3,"output_tokens":4}}"#])
		XCTAssertNil(value?.cachedInputTokens)
		XCTAssertNil(value?.cacheWriteTokens)
	}

	func testHeadlessResultCarriesModelFromModelUsage() throws {
		let value = try stop([#"{"type":"result","result":"ok","usage":{"input_tokens":3,"output_tokens":4},"modelUsage":{"claude-haiku-4-5":{"inputTokens":3,"outputTokens":4}}}"#])
		XCTAssertEqual(value?.reportedModel, "claude-haiku-4-5")
	}
}
