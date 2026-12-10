import Foundation
import AIClientKit
import ClaudeRuntimeKit

/// The usage facts a Claude turn's `message_stop` carries beyond prompt and completion
/// counts (Phase 7b): cache reads, cache writes, the model the CLI reported and the
/// per-model breakdown in `result.modelUsage`.
///
/// Parsed once from the `result` frame. The results lane stamps them directly; the
/// normalized lane carries them on the `.result` event's `extra` and the projection
/// reads them back, so the two lanes cannot drift.
struct ClaudeTurnUsageFields: Equatable, Sendable {
	var cachedInputTokens: Int?
	var cacheWriteTokens: Int?
	var reportedModel: String?
	var modelUsage: [AIStreamModelUsage]?

	private enum Key {
		static let cached = "usage.cachedInputTokens"
		static let cacheWrite = "usage.cacheWriteTokens"
		static let model = "usage.reportedModel"
		static let perModel = "usage.modelUsage"
	}

	init(cachedInputTokens: Int? = nil, cacheWriteTokens: Int? = nil, reportedModel: String? = nil, modelUsage: [AIStreamModelUsage]? = nil) {
		self.cachedInputTokens = cachedInputTokens
		self.cacheWriteTokens = cacheWriteTokens
		self.reportedModel = reportedModel
		self.modelUsage = modelUsage
	}

	/// From a `result` frame. `initModel` is the model the session's `init` reported;
	/// `count` is the caller's bounded token parser, and `cacheCounts` its cache-aware
	/// parser (the translator's, the app's one reader of Claude's cache keys, boundary rule
	/// R11a). A key that is absent stays nil.
	static func parse(
		result json: [String: Any],
		initModel: String?,
		count: (Any?) -> Int?,
		cacheCounts: ([String: Any]) -> (read: Int?, write: Int?)
	) -> ClaudeTurnUsageFields {
		let usage = json["usage"] as? [String: Any]
		let perModel = (json["modelUsage"] as? [String: Any]).map { entries -> [AIStreamModelUsage] in
			entries.keys.sorted().compactMap { model -> AIStreamModelUsage? in
				guard !model.isEmpty, let entry = entries[model] as? [String: Any] else { return nil }
				let cache = cacheCounts(entry)
				return AIStreamModelUsage(
					model: model,
					inputTokens: count(entry["inputTokens"] ?? entry["input_tokens"]) ?? 0,
					outputTokens: count(entry["outputTokens"] ?? entry["output_tokens"]) ?? 0,
					cachedInputTokens: cache.read,
					cacheWriteTokens: cache.write
				)
			}
		}
		let reported = initModel.flatMap { $0.isEmpty ? nil : $0 }
			?? (perModel?.count == 1 ? perModel?.first?.model : nil)
		let cache = usage.map(cacheCounts)
		return ClaudeTurnUsageFields(
			cachedInputTokens: cache?.read,
			cacheWriteTokens: cache?.write,
			reportedModel: reported,
			modelUsage: (perModel?.isEmpty ?? true) ? nil : perModel
		)
	}

	/// Replaces the per-model running totals with this turn's share of them. With no model
	/// from `init`, the reported model is the turn's one model, if it used only one.
	mutating func applyTurnUsage(from baseline: inout ClaudeModelUsageBaseline, initModel: String?) {
		guard let totals = modelUsage else { return }
		let turn = baseline.turnUsage(fromRunningTotals: totals)
		reportedModel = initModel.flatMap { $0.isEmpty ? nil : $0 } ?? (turn.count == 1 ? turn.first?.model : nil)
		modelUsage = turn.isEmpty ? nil : turn
	}

	/// The fields as a normalized event's `extra`; nothing is written for a nil field.
	var extra: [String: ClaudeJSONValue] {
		var out: [String: ClaudeJSONValue] = [:]
		if let cachedInputTokens { out[Key.cached] = .number(Double(cachedInputTokens)) }
		if let cacheWriteTokens { out[Key.cacheWrite] = .number(Double(cacheWriteTokens)) }
		if let reportedModel { out[Key.model] = .string(reportedModel) }
		if let modelUsage {
			out[Key.perModel] = .array(modelUsage.map { entry in
				var object: [String: ClaudeJSONValue] = [
					"model": .string(entry.model),
					"inputTokens": .number(Double(entry.inputTokens)),
					"outputTokens": .number(Double(entry.outputTokens)),
				]
				if let cached = entry.cachedInputTokens { object["cachedInputTokens"] = .number(Double(cached)) }
				if let write = entry.cacheWriteTokens { object["cacheWriteTokens"] = .number(Double(write)) }
				return .object(object)
			})
		}
		return out
	}

	/// Read back from a normalized event's `extra`.
	init(extra: [String: ClaudeJSONValue]) {
		func int(_ value: ClaudeJSONValue?) -> Int? {
			guard case .number(let number)? = value else { return nil }
			return Int(exactly: number)
		}
		cachedInputTokens = int(extra[Key.cached])
		cacheWriteTokens = int(extra[Key.cacheWrite])
		if case .string(let model)? = extra[Key.model] { reportedModel = model } else { reportedModel = nil }
		if case .array(let entries)? = extra[Key.perModel] {
			let decoded = entries.compactMap { value -> AIStreamModelUsage? in
				guard case .object(let object) = value, case .string(let model)? = object["model"] else { return nil }
				return AIStreamModelUsage(
					model: model,
					inputTokens: int(object["inputTokens"]) ?? 0,
					outputTokens: int(object["outputTokens"]) ?? 0,
					cachedInputTokens: int(object["cachedInputTokens"]),
					cacheWriteTokens: int(object["cacheWriteTokens"])
				)
			}
			modelUsage = decoded.isEmpty ? nil : decoded
		} else {
			modelUsage = nil
		}
	}
}
