import Foundation
import XCTest
import AgentRuntimeKit
import AgentTranscriptProjection

final class ProjectionCacheReuseTests: XCTestCase {
    func testAppendingToLatestTurnMatchesFullBuildWhenOlderDetailTightens() throws {
        var metrics: [AgentTranscriptProjectionBuildMetrics] = []
        var ports = projectionPorts()
        ports.diagnosticsEnabled = { true }
        ports.observeBuild = { metrics.append($0) }
        let service = AgentTranscriptProjectionService(services: ports)

        var latest = projectionTurn(2, tools: 2, completed: false)
        latest.conclusionActivityID = nil
        let before = service.refreshCompletedFullTurnGroupedHistoryCaches(in: .init(turns: [
            projectionTurn(0, tier: .archived), projectionTurn(1, tools: 6), latest
        ]))
        let first = service.buildWithCaches(from: before, turnCaches: [:])

        // Three more executions in the latest turn leave less of the shared
        // detailed-tool allowance for the completed turn before it.
        var appended = before
        for index in 0..<3 { appended.turns[2].responseSpans[0].activities += toolPair(at: 2100 + index * 2) }
        let after = service.refreshCompletedFullTurnGroupedHistoryCaches(in: appended)
        XCTAssertNotEqual(service.validationToken(for: before.turns[1]), service.validationToken(for: after.turns[1]))

        let cached = service.buildWithCaches(from: after, turnCaches: first.updatedTurnCaches)
        XCTAssertEqual(try XCTUnwrap(metrics.last).cacheHitCount, 1, "only the archived turn is reusable")
        let full = service.build(from: after)
        XCTAssertEqual(cached.projection.workingRows, full.workingRows)
        XCTAssertEqual(cached.projection.archivedRows, full.archivedRows)
        XCTAssertEqual(cached.projection, full)
        XCTAssertNotEqual(full.workingRows, first.projection.workingRows)
    }

    func testDroppingAnEntryRebuildsACompletedTurnEditedInPlace() {
        let service = projectionService()
        var transcript = AgentTranscript(turns: [projectionTurn(), projectionTurn(1, completed: false)])
        var caches = service.buildWithCaches(from: transcript, turnCaches: [:]).updatedTurnCaches

        // The validation token does not cover text, so the caller drops the entry.
        transcript.turns[0].responseSpans[0].activities[0].text = "corrected answer"
        caches[transcript.turns[0].id] = nil

        let cached = service.buildWithCaches(from: transcript, turnCaches: caches).projection
        XCTAssertTrue(cached.workingRows.contains { $0.text == "corrected answer" })
        XCTAssertEqual(cached, service.build(from: transcript))
    }

    /// Mirrors docs/transcript-projection-caching.md; keep the calls in step.
    func testGuideCacheReuseExample() {
        let services = AgentTranscriptProjectionServices(
            makeToolProcessor: { { _ in nil } },
            normalizedToolName: { $0?.lowercased() },
            suppressActivity: { _ in false },
            buildToolGroups: { _, _ in [] },
            sanitizeGroupedSummary: { $0 },
            groupedDisplay: { _ in nil },
            clusterDisplay: { _, _ in nil },
            sectionTitleAndIcon: { _, _ in (nil, nil) },
            clock: { 0 },
            diagnosticsEnabled: { false },
            log: { _ in },
            observeBuild: { _ in }
        )
        let service = AgentTranscriptProjectionService(services: services)

        func row(_ index: Int, _ kind: AgentChatItemKind, _ text: String) -> AgentChatItem {
            .init(timestamp: Date(timeIntervalSince1970: Double(index)), kind: kind, text: text, sequenceIndex: index)
        }
        func turn(_ request: AgentChatItem, _ reply: AgentChatItem, state: AgentSessionRunState?) -> AgentTranscriptTurn {
            .init(
                request: .init(from: request),
                responseSpans: [.init(
                    lifecycle: state == nil ? .completed : .open,
                    startedAt: request.timestamp,
                    activities: [.init(from: reply)]
                )],
                terminalState: state,
                startedAt: request.timestamp
            )
        }

        var transcript = AgentTranscript(turns: [
            turn(row(0, .user, "Hi"), row(1, .assistant, "Hello"), state: nil),
            turn(row(2, .user, "Next"), row(3, .assistant, "Working"), state: .running)
        ])
        transcript = service.refreshCompletedFullTurnGroupedHistoryCaches(in: transcript)
        let first = service.buildWithCaches(from: transcript, turnCaches: [:])

        transcript.turns[1].responseSpans[0].activities.append(.init(from: row(4, .assistant, "Almost there")))
        transcript = service.refreshCompletedFullTurnGroupedHistoryCaches(in: transcript)
        let second = service.buildWithCaches(from: transcript, turnCaches: first.updatedTurnCaches)

        XCTAssertEqual(second.projection.workingRows.map(\.text), ["Hi", "Hello", "Next", "Working", "Almost there"])
        XCTAssertEqual(second.projection.workingRows, service.build(from: transcript).workingRows)
        XCTAssertEqual(second.updatedTurnCaches.count, 1)
    }

    private func toolPair(at index: Int) -> [AgentTranscriptActivity] {
        let invocation = UUID(uuidString: String(format: "00000000-0000-0000-0001-%012d", index))!
        return [AgentChatItemKind.toolCall, .toolResult].enumerated().map { offset, kind in
            let item = projectionRow(index + offset, kind: kind, name: "read", invocation: invocation)
            return .init(from: item, toolExecution: .init(
                stableExecutionID: invocation.uuidString, toolName: "read", invocationID: invocation,
                argsJSON: nil, resultJSON: nil, toolIsError: nil,
                status: kind == .toolCall ? .pending : .success
            ))
        }
    }
}
