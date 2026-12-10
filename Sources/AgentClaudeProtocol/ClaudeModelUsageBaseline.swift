import AIClientKit

/// Turns Claude's per-model running totals into one turn's usage (Phase 7b).
///
/// A `result` frame's `modelUsage` is a running total for the CLI process: read the latest
/// result rather than summing across results. Each result's per-turn usage is its
/// difference from the previous result read by the same translator. When any total goes
/// down, the process started fresh (a resume, or `/clear`), and that result's totals are
/// the turn's usage. A model that did nothing this turn is left out.
struct ClaudeModelUsageBaseline: Sendable {
	private var last: [String: AIStreamModelUsage] = [:]

	mutating func turnUsage(fromRunningTotals totals: [AIStreamModelUsage]) -> [AIStreamModelUsage] {
		let previous = isContinuation(of: last, totals) ? last : [:]
		last = Dictionary(totals.map { ($0.model, $0) }, uniquingKeysWith: { _, latest in latest })
		return totals.compactMap { total in
			guard let before = previous[total.model] else { return total }
			let usage = AIStreamModelUsage(
				model: total.model,
				inputTokens: total.inputTokens - before.inputTokens,
				outputTokens: total.outputTokens - before.outputTokens,
				cachedInputTokens: Self.difference(total.cachedInputTokens, before.cachedInputTokens),
				cacheWriteTokens: Self.difference(total.cacheWriteTokens, before.cacheWriteTokens)
			)
			let moved = usage.inputTokens > 0 || usage.outputTokens > 0
				|| (usage.cachedInputTokens ?? 0) > 0 || (usage.cacheWriteTokens ?? 0) > 0
			return moved ? usage : nil
		}
	}

	/// True when every model seen before is still there and no count went down.
	private func isContinuation(of previous: [String: AIStreamModelUsage], _ totals: [AIStreamModelUsage]) -> Bool {
		let current = Dictionary(totals.map { ($0.model, $0) }, uniquingKeysWith: { _, latest in latest })
		for (model, before) in previous {
			guard let now = current[model] else { return false }
			if now.inputTokens < before.inputTokens || now.outputTokens < before.outputTokens
				|| (now.cachedInputTokens ?? 0) < (before.cachedInputTokens ?? 0)
				|| (now.cacheWriteTokens ?? 0) < (before.cacheWriteTokens ?? 0) {
				return false
			}
		}
		return true
	}

	private static func difference(_ now: Int?, _ before: Int?) -> Int? {
		guard let now else { return nil }
		return now - (before ?? 0)
	}
}
