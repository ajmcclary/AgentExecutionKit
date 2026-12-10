import XCTest
import Foundation
import AgentCodexExec
import AIClientKit

/// Phase 7b: a one-shot Codex run's `message_stop` carries the cached input Codex
/// reported (Codex's input includes it; Ready Room splits it), nil when absent.
final class CodexExecUsageFieldsTests: XCTestCase {
	private func stop(_ line: String) -> AIStreamResult? {
		var parser = CodexExecEventParser(policy: .init(isExternallyTrackedToolName: { _ in false }, isExternallyTrackedServer: { _ in false }))
		return parser.parseJSONLEvent(Data(line.utf8))
	}

	func testCodexExecCarriesCachedInput() {
		let value = stop(#"{"type":"turn.completed","usage":{"input_tokens":100,"cached_input_tokens":40,"output_tokens":5}}"#)
		XCTAssertEqual(value?.type, "message_stop")
		XCTAssertEqual(value?.promptTokens, 100)
		XCTAssertEqual(value?.cachedInputTokens, 40)
	}

	func testCodexExecWithoutCachedLeavesNil() {
		let value = stop(#"{"type":"turn.completed","usage":{"input_tokens":100,"output_tokens":5}}"#)
		XCTAssertNil(value?.cachedInputTokens)
	}
}
