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

	/// The `message_stop`s each lane produces for several results read by one translator.
	private func stopSeries(_ results: [String]) -> (legacy: [AIStreamResult], normalized: [AIStreamResult]) {
		var translator = ClaudeSDKNDJSONTranslator()
		_ = translator.translate(Data(initLine.utf8))
		var legacy: [AIStreamResult] = []
		var normalized: [AIStreamResult] = []
		for line in results {
			let batch = translator.translate(Data(line.utf8))
			legacy += batch.results.filter { $0.type == "message_stop" }
			normalized += ClaudeNativeResultProjection.project(batch.normalizedEvents).filter { $0.type == "message_stop" }
		}
		return (legacy, normalized)
	}

	private func result(_ uuid: String, sonnet: (Int, Int, Int), haiku: (Int, Int)?) -> String {
		var models = #""claude-sonnet-4-5":{"inputTokens":\#(sonnet.0),"outputTokens":\#(sonnet.1),"cacheReadInputTokens":\#(sonnet.2)}"#
		if let haiku { models += #","claude-haiku-4-5":{"inputTokens":\#(haiku.0),"outputTokens":\#(haiku.1)}"# }
		return #"{"type":"result","uuid":"\#(uuid)","usage":{"input_tokens":1,"output_tokens":1},"modelUsage":{\#(models)}}"#
	}

	/// The CLI's `modelUsage` is a running total for the process ("read the latest result
	/// rather than summing across results"), so each stop carries the turn's difference.
	func testPerModelUsageIsTheDifferenceFromThePreviousResult() {
		let (legacy, normalized) = stopSeries([
			result("t1", sonnet: (10, 4, 100), haiku: nil),
			result("t2", sonnet: (25, 9, 300), haiku: (7, 2)),
		])
		let expected = [
			AIStreamModelUsage(model: "claude-haiku-4-5", inputTokens: 7, outputTokens: 2, cachedInputTokens: nil, cacheWriteTokens: nil),
			AIStreamModelUsage(model: "claude-sonnet-4-5", inputTokens: 15, outputTokens: 5, cachedInputTokens: 200, cacheWriteTokens: nil),
		]
		for stops in [legacy, normalized] {
			XCTAssertEqual(stops.count, 2)
			XCTAssertEqual(stops.first?.modelUsage?.map(\.inputTokens), [10])
			XCTAssertEqual(stops.last?.modelUsage, expected)
		}
	}

	/// A model that did nothing this turn is left out, so a one-model turn reads as one model.
	func testModelWithNoNewUsageIsLeftOut() {
		let (legacy, normalized) = stopSeries([
			result("t1", sonnet: (10, 4, 100), haiku: (7, 2)),
			result("t2", sonnet: (30, 8, 100), haiku: (7, 2)),
		])
		for stops in [legacy, normalized] {
			XCTAssertEqual(stops.last?.modelUsage?.map(\.model), ["claude-sonnet-4-5"])
			XCTAssertEqual(stops.last?.modelUsage?.first?.inputTokens, 20)
		}
	}

	/// A running total that goes down (a resumed process, or /clear) starts a fresh baseline.
	func testRunningTotalThatDropsStartsAFreshBaseline() {
		let (legacy, normalized) = stopSeries([
			result("t1", sonnet: (50, 20, 500), haiku: nil),
			result("t2", sonnet: (6, 2, 40), haiku: nil),
		])
		for stops in [legacy, normalized] {
			XCTAssertEqual(stops.last?.modelUsage?.first?.inputTokens, 6)
			XCTAssertEqual(stops.last?.modelUsage?.first?.cachedInputTokens, 40)
		}
	}
}
