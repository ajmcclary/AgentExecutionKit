import XCTest
import Foundation
import AIClientKit
import ClaudeRuntimeKit
import AgentClaudeProtocol
import AgentClaudeContent
import AgentClaudeEvents

/// Phase 7d: every `rate_limit_event` reaches the host as
/// `ClaudeNativeEvent.rateLimit`, reset time and per-window utilization included.
/// The transcript projection is unchanged.
final class ClaudeRateLimitEventTests: XCTestCase {
	private func frame(_ line: String) -> ClaudeContentFrame {
		var translator = ClaudeNativeEventTranslator(policy: ClaudeTranslatorPolicy(
			isExternallyTrackedTool: { _ in false }, reasoningEnabled: false,
			diagnostics: { _ in }, reasoningDiagnostics: { _ in }
		))
		let batch = translator.translate(Data(line.utf8))
		return ClaudeContentFrame.project(batch: batch, authority: .legacy)
	}

	private func rateLimits(_ frame: ClaudeContentFrame) -> [ClaudeRateLimitInfo] {
		frame.steps.compactMap { step in
			if case .emit(.rateLimit(let info)) = step { return info }
			return nil
		}
	}

	private func streamTypes(_ frame: ClaudeContentFrame) -> [String] {
		frame.steps.compactMap { step in
			if case .emit(.stream(let result)) = step { return result.type }
			return nil
		}
	}

	func testAllowedEventIsEmittedWithResetTime() {
		let result = frame(#"{"type":"rate_limit_event","rate_limit_info":{"status":"allowed","resetsAt":1771606800,"rateLimitType":"five_hour","overageStatus":"rejected"}}"#)
		XCTAssertEqual(rateLimits(result), [ClaudeRateLimitInfo(
			status: "allowed", rateLimitType: "five_hour",
			resetsAt: Date(timeIntervalSince1970: 1_771_606_800), utilization: nil,
			overageStatus: "rejected", windows: []
		)])
		XCTAssertEqual(streamTypes(result), [])
	}

	func testUnifiedWindowsAreParsed() {
		// Recorded 2026-12-10 (Claude Code 2.1.340), redacted.
		let result = frame(#"{"type":"rate_limit_event","rate_limit_info":{"status":"allowed","resetsAt":1797368400,"rateLimitType":"seven_day","overageStatus":"rejected","isUsingOverage":false,"unifiedWindows":{"seven_day":{"utilization":0.3,"resetsAt":1797368400,"status":"allowed"}}}}"#)
		let info = rateLimits(result).first
		XCTAssertEqual(info?.windows, [ClaudeRateLimitWindow(
			type: "seven_day", utilization: 0.3,
			resetsAt: Date(timeIntervalSince1970: 1_797_368_400), status: "allowed"
		)])
		XCTAssertEqual(info?.utilization, 0.3, "the top-level window's utilization comes from its unified entry")
	}

	func testRejectedEventKeepsItsRow() {
		let result = frame(#"{"type":"rate_limit_event","rate_limit_info":{"status":"rejected","resetsAt":1771606800,"rateLimitType":"five_hour"}}"#)
		XCTAssertEqual(rateLimits(result).first?.status, "rejected")
		XCTAssertEqual(streamTypes(result), ["system"])
	}

	func testMissingResetTimeIsNil() {
		let result = frame(#"{"type":"rate_limit_event","rate_limit_info":{"status":"throttled","rateLimitType":"five_hour","overageStatus":"rejected"}}"#)
		XCTAssertNil(rateLimits(result).first?.resetsAt)
		XCTAssertEqual(rateLimits(result).first?.windows, [])
	}
}
