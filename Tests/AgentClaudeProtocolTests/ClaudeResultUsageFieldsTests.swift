import XCTest
@testable import AgentClaudeProtocol
import ClaudeRuntimeKit
import AIClientKit

/// Phase 7b: a turn's `message_stop` carries cache reads, cache writes, the model the
/// CLI reported and per-model usage — identically in the legacy results lane and the
/// normalized projection.
final class ClaudeResultUsageFieldsTests: XCTestCase {
	private let initLine = #"{"type":"system","subtype":"init","session_id":"s1","model":"claude-sonnet-4-5","tools":[]}"#

	/// The `message_stop` each lane produces for `result`, after `init` when `withInit`.
	private func stops(_ result: String, withInit: Bool = true) -> (legacy: AIStreamResult?, normalized: AIStreamResult?) {
		var translator = ClaudeSDKNDJSONTranslator()
		if withInit { _ = translator.translate(Data(initLine.utf8)) }
		let batch = translator.translate(Data(result.utf8))
		let legacy = batch.results.last(where: { $0.type == "message_stop" })
		let normalized = ClaudeNativeResultProjection.project(batch.normalizedEvents).last(where: { $0.type == "message_stop" })
		return (legacy, normalized)
	}

	func testResultCarriesCacheReadAndWrite() {
		let line = #"{"type":"result","uuid":"u1","usage":{"input_tokens":10,"output_tokens":4,"cache_read_input_tokens":1200,"cache_creation_input_tokens":300}}"#
		let (legacy, normalized) = stops(line)
		for stop in [legacy, normalized] {
			XCTAssertEqual(stop?.promptTokens, 10)
			XCTAssertEqual(stop?.cachedInputTokens, 1200)
			XCTAssertEqual(stop?.cacheWriteTokens, 300)
		}
	}

	func testResultWithoutCacheKeysLeavesNil() {
		let line = #"{"type":"result","uuid":"u2","usage":{"input_tokens":10,"output_tokens":4}}"#
		let (legacy, normalized) = stops(line)
		for stop in [legacy, normalized] {
			XCTAssertNotNil(stop)
			XCTAssertNil(stop?.cachedInputTokens)
			XCTAssertNil(stop?.cacheWriteTokens)
		}
	}

	func testResultCarriesReportedModelFromInit() {
		let line = #"{"type":"result","uuid":"u3","usage":{"input_tokens":1,"output_tokens":1}}"#
		let (legacy, normalized) = stops(line)
		XCTAssertEqual(legacy?.reportedModel, "claude-sonnet-4-5")
		XCTAssertEqual(normalized?.reportedModel, "claude-sonnet-4-5")
		let (bare, _) = stops(line, withInit: false)
		XCTAssertNil(bare?.reportedModel)
	}

	func testResultCarriesPerModelUsage() {
		let line = #"{"type":"result","uuid":"u4","usage":{"input_tokens":12,"output_tokens":5},"modelUsage":{"claude-sonnet-4-5":{"inputTokens":10,"outputTokens":4,"cacheReadInputTokens":1200,"cacheCreationInputTokens":300,"contextWindow":200000},"claude-haiku-4-5":{"inputTokens":2,"outputTokens":1}}}"#
		let expected = [
			AIStreamModelUsage(model: "claude-haiku-4-5", inputTokens: 2, outputTokens: 1, cachedInputTokens: nil, cacheWriteTokens: nil),
			AIStreamModelUsage(model: "claude-sonnet-4-5", inputTokens: 10, outputTokens: 4, cachedInputTokens: 1200, cacheWriteTokens: 300),
		]
		let (legacy, normalized) = stops(line)
		XCTAssertEqual(legacy?.modelUsage, expected)
		XCTAssertEqual(normalized?.modelUsage, expected)
		XCTAssertEqual(legacy?.modelContextWindow, 200000)
	}
}
