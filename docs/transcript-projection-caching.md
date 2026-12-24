# Reusing completed turns in AgentTranscriptProjection

The service keeps nothing between builds. Choose an entry point by what you kept:

| Entry point | You supply | Reused | Rebuilt |
| --- | --- | --- | --- |
| `build` | Nothing | Nothing | Every turn |
| `buildWithCaches` | The last `updatedTurnCaches` | Completed, unprotected turns whose token matches, archived ones included | Every other turn, including the open one |
| `buildReusingFrozenPrefix` | The previous transcript and its complete projection | The leading compacted turns recorded by the compaction frontier | Every later turn; returns `nil` if the prefix cannot be reused |

This example appends to a running turn and builds again from the caches. The inert
services suit a transcript without tools; real hosts supply their own.

```swift
import AgentRuntimeKit
import AgentTranscriptProjection
import Foundation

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

print(second.projection.workingRows.map(\.text))
// ["Hi", "Hello", "Next", "Working", "Almost there"]
print(second.projection.workingRows == service.build(from: transcript).workingRows)
// true
print(second.updatedTurnCaches.count)
// 1: the completed turn; the running turn is rebuilt every time
```

Refresh before every cached build and keep the transcript it returns. Tools added
to the latest turn can reduce the detail shown for older turns, and the refresh is
what invalidates their entries. It skips a completed turn that still has an open
response span, so remove that turn's entry yourself.

Validation tokens cover structure, not content. After editing a completed turn in
place, remove its entry (`caches[turn.id] = nil`) before building. Discard all
entries when the injected services change, and never share them between transcripts.
Turn order always comes from the transcript you pass.
