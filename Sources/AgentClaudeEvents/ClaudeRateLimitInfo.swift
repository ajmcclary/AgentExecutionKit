import Foundation
import ClaudeRuntimeKit

/// One entry of `rate_limit_info.unifiedWindows` (Phase 7d).
public struct ClaudeRateLimitWindow: Sendable, Equatable {
	/// The window's key, such as `five_hour` or `seven_day`.
	public let type: String
	/// A fraction from 0 to 1.
	public let utilization: Double?
	public let resetsAt: Date?
	public let status: String?

	public init(type: String, utilization: Double?, resetsAt: Date?, status: String?) {
		self.type = type
		self.utilization = utilization
		self.resetsAt = resetsAt
		self.status = status
	}
}

/// A Claude `rate_limit_event`, as the host sees it (Phase 7d). The top-level
/// fields describe the window that counts; `windows` lists every window the event
/// names, sorted by type.
public struct ClaudeRateLimitInfo: Sendable, Equatable {
	public let status: String?
	public let rateLimitType: String?
	public let resetsAt: Date?
	/// A fraction from 0 to 1: the top-level `utilization`, else the
	/// `unifiedWindows` entry for `rateLimitType`.
	public let utilization: Double?
	public let overageStatus: String?
	public let windows: [ClaudeRateLimitWindow]

	public init(status: String?, rateLimitType: String?, resetsAt: Date?, utilization: Double?, overageStatus: String?, windows: [ClaudeRateLimitWindow]) {
		self.status = status
		self.rateLimitType = rateLimitType
		self.resetsAt = resetsAt
		self.utilization = utilization
		self.overageStatus = overageStatus
		self.windows = windows
	}

	/// Builds the info from the decoded telemetry event; `extra` carries
	/// `resetsAt`, `utilization` and `unifiedWindows` as the translator kept them.
	public init(status: String?, rateLimitType: String?, overageStatus: String?, extra: [String: ClaudeJSONValue]) {
		let windows: [ClaudeRateLimitWindow]
		if case .object(let unified)? = extra["unifiedWindows"] {
			windows = unified.keys.sorted().compactMap { key in
				guard case .object(let entry)? = unified[key] else { return nil }
				return ClaudeRateLimitWindow(
					type: key,
					utilization: Self.number(entry["utilization"]),
					resetsAt: Self.number(entry["resetsAt"]).map { Date(timeIntervalSince1970: $0) },
					status: Self.string(entry["status"])
				)
			}
		} else {
			windows = []
		}
		let topUtilization = Self.number(extra["utilization"])
			?? windows.first(where: { $0.type == rateLimitType })?.utilization
		self.init(
			status: status,
			rateLimitType: rateLimitType,
			resetsAt: Self.number(extra["resetsAt"]).map { Date(timeIntervalSince1970: $0) },
			utilization: topUtilization,
			overageStatus: overageStatus,
			windows: windows
		)
	}

	private static func number(_ value: ClaudeJSONValue?) -> Double? {
		if case .number(let number)? = value { return number }
		return nil
	}

	private static func string(_ value: ClaudeJSONValue?) -> String? {
		if case .string(let string)? = value, !string.isEmpty { return string }
		return nil
	}
}
