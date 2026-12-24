import XCTest
import AgentRuntimeKit
import AgentTranscriptProjection

final class ProjectionCacheInvalidationTests: XCTestCase {
    private func transcript(completedTools: Int, runningTools: Int) -> AgentTranscript {
        .init(turns: [
            projectionTurn(tools: completedTools),
            projectionTurn(1, tools: runningTools, completed: false)
        ])
    }

    /// Caches `before`, then builds `after` from those caches and in full.
    private func rebuild(
        _ before: AgentTranscript, _ after: AgentTranscript
    ) -> (cached: AgentTranscriptProjection, full: AgentTranscriptProjection, hits: Int?) {
        var metrics: [AgentTranscriptProjectionBuildMetrics] = []
        var ports = projectionPorts()
        ports.diagnosticsEnabled = { true }
        ports.observeBuild = { metrics.append($0) }
        let service = AgentTranscriptProjectionService(services: ports)
        let caches = service.buildWithCaches(from: before, turnCaches: [:]).updatedTurnCaches
        let cached = service.buildWithCaches(from: after, turnCaches: caches).projection
        let hits = metrics.last?.cacheHitCount
        return (cached, service.build(from: after), hits)
    }

    func testCachedTurnIsRebuiltWhenNewerToolsReduceItsDetail() {
        // Newer turns leave 6, then 3, of the 8 detailed tools. Neither transcript is refreshed.
        let result = rebuild(transcript(completedTools: 6, runningTools: 2), transcript(completedTools: 6, runningTools: 5))
        XCTAssertEqual(result.cached, result.full)
        XCTAssertEqual(result.hits, 0)
    }

    func testCollapsedCachedTurnIsRebuiltWhenItsDetailChanges() {
        for (before, after) in [(4, 7), (7, 4), (2, 8), (8, 2)] {
            let result = rebuild(
                transcript(completedTools: 6, runningTools: before), transcript(completedTools: 6, runningTools: after)
            )
            XCTAssertEqual(result.cached, result.full, "running tools \(before) to \(after)")
        }
    }

    func testCachedTurnIsReusedWhenItsDetailIsUnaffected() {
        // Fits before and after; no tools at all; collapsed with no allowance either time.
        for (completed, before, after) in [(2, 1, 5), (0, 1, 9), (6, 8, 12)] {
            let result = rebuild(
                transcript(completedTools: completed, runningTools: before),
                transcript(completedTools: completed, runningTools: after)
            )
            XCTAssertEqual(result.hits, 1, "\(completed) completed tools, running \(before) to \(after)")
            XCTAssertEqual(result.cached, result.full)
        }
    }
}
