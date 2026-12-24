import Foundation
import AgentRuntimeKit

/// A logical position in a transcript, independent of how its turn is currently rendered.
///
/// Resolve an anchor to a block with ``AgentTranscriptProjection/anchorBlockIndex``.
/// An activity folded into grouped history resolves to the block that contains it.
public enum AgentTranscriptAnchor: Hashable, Sendable {
    public var turnID: UUID {
        switch self {
        case .request(let id), .summary(let id), .groupedHistory(let id, _): return id
        case .activity(let id, _, _), .conclusion(let id, _): return id
        }
    }
	/// The user request that starts a turn.
	case request(turnID: UUID)
	/// One activity in a response span, other than the turn's conclusion.
	case activity(turnID: UUID, spanID: UUID, activityID: UUID)
	/// The turn's concluding response.
	case conclusion(turnID: UUID, activityID: UUID)
	/// The compacted middle of a non-full turn.
	case summary(turnID: UUID)
	/// The folded history of one response span.
	case groupedHistory(turnID: UUID, spanID: UUID)
}

/// Selects a turn whose cached projection must not be used.
///
/// In this service, protection affects cache reuse only. It does not expand the
/// protected turn or exempt it from compaction.
public enum AgentTranscriptProjectionProtection: Sendable, Equatable {
	/// Any turn may use a valid cache entry.
	case none
	/// Rebuilds the turn with this ID on every cached build. An entry it already has
	/// is kept, and is checked against the turn's token again once protection ends.
	case protectedTurn(UUID)

	public var protectedTurnID: UUID? {
		guard case .protectedTurn(let turnID) = self else { return nil }
		return turnID
	}
}

public enum AgentTranscriptRenderBlockKind: String, Sendable, Equatable {
	case request
	case activityCluster
	case groupedHistory
	case standaloneAssistant
	case standaloneTool
	case standaloneNote
	case middleSummary
	case conclusion
}

public enum AgentTranscriptBlockPresentation: String, Sendable, Equatable {
	case expanded
	case collapsed
}

public enum AgentTranscriptGroupedSectionKind: String, Sendable, Equatable {
	case assistant
	case tools
	case progress
	case notes
	case mixed
}

public struct AgentTranscriptGroupedSection: Identifiable, Sendable, Equatable {
	public let id: String
	public let kind: AgentTranscriptGroupedSectionKind
	public let title: String?
	public let icon: String?
	public let childBlocks: [AgentTranscriptRenderBlock]
	public let clusterSummary: AgentTranscriptClusterSummary?

	public init(
		id: String,
		kind: AgentTranscriptGroupedSectionKind,
		title: String? = nil,
		icon: String? = nil,
		childBlocks: [AgentTranscriptRenderBlock],
		clusterSummary: AgentTranscriptClusterSummary? = nil
	) {
		self.id = id
		self.kind = kind
		self.title = title
		self.icon = icon
		self.childBlocks = childBlocks
		self.clusterSummary = clusterSummary
	}
}

public struct AgentTranscriptGroupedHistory: Sendable, Equatable {
	public let summary: AgentTranscriptGroupedHistorySummary
	public let sections: [AgentTranscriptGroupedSection]

	public init(
		summary: AgentTranscriptGroupedHistorySummary,
		sections: [AgentTranscriptGroupedSection]
	) {
		self.summary = summary
		self.sections = sections
	}
}

public struct AgentTranscriptRenderBlock: Identifiable, Sendable, Equatable {
	public let id: String
	public let kind: AgentTranscriptRenderBlockKind
	public let turnID: UUID
	public let spanID: UUID?
	public let retentionTier: AgentTranscriptRetentionTier
	public let rows: [AgentChatItem]
	public let isArchived: Bool
	public let primaryAnchor: AgentTranscriptAnchor?
	public let anchorActivityID: UUID?
	public let activityIDs: [UUID]
	public let clusterSummary: AgentTranscriptClusterSummary?
	public let groupedHistory: AgentTranscriptGroupedHistory?
	public let defaultPresentation: AgentTranscriptBlockPresentation

	public init(
		id: String,
		kind: AgentTranscriptRenderBlockKind,
		turnID: UUID,
		spanID: UUID? = nil,
		retentionTier: AgentTranscriptRetentionTier,
		rows: [AgentChatItem],
		isArchived: Bool,
		primaryAnchor: AgentTranscriptAnchor? = nil,
		anchorActivityID: UUID? = nil,
		activityIDs: [UUID] = [],
		clusterSummary: AgentTranscriptClusterSummary? = nil,
		groupedHistory: AgentTranscriptGroupedHistory? = nil,
		defaultPresentation: AgentTranscriptBlockPresentation = .expanded
	) {
		self.id = id
		self.kind = kind
		self.turnID = turnID
		self.spanID = spanID
		self.retentionTier = retentionTier
		self.rows = rows
		self.isArchived = isArchived
		self.primaryAnchor = primaryAnchor
		self.anchorActivityID = anchorActivityID
		self.activityIDs = activityIDs
		self.clusterSummary = clusterSummary
		self.groupedHistory = groupedHistory
		self.defaultPresentation = defaultPresentation
	}
}

/// The display-ready form of a transcript, split into working and archived turns.
///
/// A turn is archived when its retention tier is `.archived`; every other turn is working.
public struct AgentTranscriptProjection: Sendable, Equatable {
	/// Blocks for non-archived turns, in transcript turn order.
	public var workingBlocks: [AgentTranscriptRenderBlock]
	/// Blocks for archived turns, in transcript turn order.
	public var archivedBlocks: [AgentTranscriptRenderBlock]
	/// Visible rows of non-archived turns, ordered by sequence index. Rows folded into a
	/// grouped-history block are omitted.
	public var workingRows: [AgentChatItem]
	/// Visible rows of archived turns, ordered by sequence index.
	public var archivedRows: [AgentChatItem]
	/// Anchors by row or activity ID. In a complete projection this includes activities
	/// folded into grouped history; suppressed activities are left out.
	public var rowAnchorIndex: [UUID: AgentTranscriptAnchor]
	/// The ID of the block that displays each anchor.
	public var anchorBlockIndex: [AgentTranscriptAnchor: String]
	/// The number of working blocks, used as a measure of transcript size.
	public var workingUnitCount: Int

	public init(
		workingBlocks: [AgentTranscriptRenderBlock] = [],
		archivedBlocks: [AgentTranscriptRenderBlock] = [],
		workingRows: [AgentChatItem] = [],
		archivedRows: [AgentChatItem] = [],
		rowAnchorIndex: [UUID: AgentTranscriptAnchor] = [:],
		anchorBlockIndex: [AgentTranscriptAnchor: String] = [:],
		workingUnitCount: Int = 0
	) {
		self.workingBlocks = workingBlocks
		self.archivedBlocks = archivedBlocks
		self.workingRows = workingRows
		self.archivedRows = archivedRows
		self.rowAnchorIndex = rowAnchorIndex
		self.anchorBlockIndex = anchorBlockIndex
		self.workingUnitCount = workingUnitCount
	}

	public static let empty = AgentTranscriptProjection()
}

/// Reusable projection output for one completed turn.
///
/// The caller stores these values and decides when to discard them. Treat an entry as
/// opaque and tied to one transcript and one configuration of injected services.
public struct AgentTranscriptTurnProjectionCache: Sendable, Equatable {
	/// The structural facts compared before a cached turn is reused.
	///
	/// A change to any field forces a rebuild. The token does not cover text or tool
	/// payloads or injected services. The detail allowance left over by newer turns is
	/// not part of the token either; cached builds check it separately.
	public struct ValidationToken: Sendable, Equatable {
		public let turnID: UUID
		public let retentionTier: AgentTranscriptRetentionTier
		public let isCompleted: Bool
		/// The number of spans. Replacing a span without changing the count goes undetected.
		public let responseSpanCount: Int
		/// The number of activities across all spans. Editing one without changing the
		/// count goes undetected.
		public let activityCount: Int
		public let conclusionActivityID: UUID?
		/// The turn's recorded cap on individually shown tool executions, or `nil` when
		/// none is recorded. Refreshing the transcript lowers it as newer turns use
		/// more of the shared allowance.
		public let frozenDetailedToolTailLimit: Int?
	
    public init(turnID: UUID, retentionTier: AgentTranscriptRetentionTier, isCompleted: Bool, responseSpanCount: Int, activityCount: Int, conclusionActivityID: UUID?, frozenDetailedToolTailLimit: Int?) {
        self.turnID = turnID
        self.retentionTier = retentionTier
        self.isCompleted = isCompleted
        self.responseSpanCount = responseSpanCount
        self.activityCount = activityCount
        self.conclusionActivityID = conclusionActivityID
        self.frozenDetailedToolTailLimit = frozenDetailedToolTailLimit
    }
}

	public let token: ValidationToken
	public let workingBlocks: [AgentTranscriptRenderBlock]
	public let archivedBlocks: [AgentTranscriptRenderBlock]
	public let workingRows: [AgentChatItem]
	public let archivedRows: [AgentChatItem]
	public let rowAnchorIndex: [UUID: AgentTranscriptAnchor]
	public let anchorBlockIndex: [AgentTranscriptAnchor: String]

    public init(token: ValidationToken, workingBlocks: [AgentTranscriptRenderBlock], archivedBlocks: [AgentTranscriptRenderBlock], workingRows: [AgentChatItem], archivedRows: [AgentChatItem], rowAnchorIndex: [UUID: AgentTranscriptAnchor], anchorBlockIndex: [AgentTranscriptAnchor: String]) {
        self.token = token
        self.workingBlocks = workingBlocks
        self.archivedBlocks = archivedBlocks
        self.workingRows = workingRows
        self.archivedRows = archivedRows
        self.rowAnchorIndex = rowAnchorIndex
        self.anchorBlockIndex = anchorBlockIndex
    }
}

/// A projection paired with the caches to keep for the next build.
public struct AgentTranscriptProjectionBuildResult: Sendable, Equatable {
	public let projection: AgentTranscriptProjection
	/// The replacement for the caches passed in, keyed by turn ID. Entries for open turns
	/// and for turns no longer in the transcript are removed.
	public let updatedTurnCaches: [UUID: AgentTranscriptTurnProjectionCache]

    public init(projection: AgentTranscriptProjection, updatedTurnCaches: [UUID: AgentTranscriptTurnProjectionCache]) {
        self.projection = projection
        self.updatedTurnCaches = updatedTurnCaches
    }
}

/// Measurements for one build, delivered through
/// ``AgentTranscriptProjectionServices/observeBuild``.
public struct AgentTranscriptProjectionBuildMetrics: Sendable, Equatable {
	public let turnCount: Int
	/// Turns copied from a previous projection's frozen prefix.
	public let reusedPrefixTurnCount: Int
	/// Turns served from per-turn caches. Frozen-prefix turns are not counted.
	public let cacheHitCount: Int
	public let workingBlockCount: Int
	public let archivedBlockCount: Int
	public let workingRowCount: Int
	public let archivedRowCount: Int
	public let workingUnitCount: Int
	/// Elapsed time in milliseconds by the injected clock, never negative.
	public let durationMS: Double

    public init(turnCount: Int, reusedPrefixTurnCount: Int, cacheHitCount: Int, workingBlockCount: Int, archivedBlockCount: Int, workingRowCount: Int, archivedRowCount: Int, workingUnitCount: Int, durationMS: Double) {
        self.turnCount = turnCount
        self.reusedPrefixTurnCount = reusedPrefixTurnCount
        self.cacheHitCount = cacheHitCount
        self.workingBlockCount = workingBlockCount
        self.archivedBlockCount = archivedBlockCount
        self.workingRowCount = workingRowCount
        self.archivedRowCount = archivedRowCount
        self.workingUnitCount = workingUnitCount
        self.durationMS = durationMS
    }
}

public struct AgentArchivedTranscriptProjection: Sendable, Equatable {
    public let blocks: [AgentTranscriptRenderBlock]
    public let rows: [AgentChatItem]
    public let rowAnchorIndex: [UUID: AgentTranscriptAnchor]
    public let anchorBlockIndex: [AgentTranscriptAnchor: String]
    public let presentedRowCount: Int
    public let blockCount: Int
    public init(blocks: [AgentTranscriptRenderBlock], rows: [AgentChatItem],
                rowAnchorIndex: [UUID: AgentTranscriptAnchor], anchorBlockIndex: [AgentTranscriptAnchor: String],
                presentedRowCount: Int, blockCount: Int) {
        self.blocks = blocks; self.rows = rows; self.rowAnchorIndex = rowAnchorIndex
        self.anchorBlockIndex = anchorBlockIndex; self.presentedRowCount = max(0, presentedRowCount)
        self.blockCount = max(0, blockCount)
    }
}
