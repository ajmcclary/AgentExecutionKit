# AgentExecutionKit

Shared agent execution infrastructure. The initial `AgentProcessSupport` product
owns launch-context classification, environment sanitization, and child-process
registry ownership extracted from RepoPrompt's ProcessCore. Host environment
markers are explicit inputs. There are no app/UI imports or implicit settings.

Swift 6, strict concurrency, macOS 27. Build and test with `swift build` and
`swift test`. Process primitives remain in ProcessKit. Provider protocol framing,
sessions, persistence, and MCP hosting are subsequent adoption slices.

`AgentCodexClient` owns the native Codex app-server client's single-flight startup,
experimental admission, request retry/cancellation/timeouts, notification and
server-request subscriptions, model pagination, decoder recovery, and teardown.
`CodexAgentClientProviding` exposes sendable JSON requests and provider runtime
values. Raw dictionary entry points support existing authentication/controller
adapters during adoption. External SDK types do not cross the interface.

Hosts explicitly supply client identity, launch resolution (including environment,
arguments, credentials, executable and working directory), termination policy,
PID registration, read preflight/error classification, and diagnostics. Separate
client instances own separate transports and request/subscriber state. A config
change while launch preparation is suspended triggers fresh resolution; stopped
startup and old-generation stdout cannot affect a replacement transport.

The Codex product depends on CodexRuntimeKit, CodexAppServerKit, AgentRuntimeKit,
and ProcessKit. The existing process-support product does not link the Codex target.
Portable client/transport characterizations were moved from RepoPrompt alongside
additional injected-host, cancellation, pagination and startup race tests.

Build the products independently with `swift build --target AgentProcessSupport`,
`swift build --target AgentExecutionKit`, and `swift build --target AgentCodexClient`.
Claude/ACP clients and native session controllers remain subsequent extractions.

Source lineage: RepoPrompt (`github.com/ajmcclary/RepoPrompt`), Apache-2.0.

`AgentClaudeProtocol` owns Claude native control-message decoding/encoding,
stateful two-lane event translation, provider-neutral result projection, and
lifecycle wire-fact extraction. Public control payloads use immutable JSON data
rather than sharing Foundation object graphs; unknown fields and large integers
survive. Batches retain raw evidence, compatibility results, normalized events,
and redacted diagnostics together. Tool-status ownership and logging callbacks
are host inputs. The runtime kit still owns vocabulary, lifecycle normalization,
redaction, partial input assembly, and accounting. This product links only the
core AI contracts, Claude/agent runtime values, and stream-framing primitives;
it introduces no HTTP, storage, UI, or process-spawn dependency to those kits.
Reasoning extraction follows host policy on the compatibility lane; RepoPrompt
retains its existing disabled flag and projection-authority policy.

Build this product independently with `swift build --target AgentClaudeProtocol`.
Native Claude process/session ownership and ACP clients remain later slices.

`AgentCLIExecution` owns buffered/streaming child execution, cancellable FIFO
admission, stdin feeding, output/tail capture, cancellation, and cleanup. Hosts
provide environment construction, command resolution/cache, directory expansion,
termination policy, diagnostics, read preflight, and optional process-registration
callbacks. Output-mode values, argument redaction, and launch-error messages keep
RepoPrompt's characterized semantics. Configuration has explicit command,
working-directory and search-path inputs; there is no ambient app lookup.

Every child has one waiter and cleanup owner. Consumer cancellation, buffered-task
cancellation and cancelAll cancel that waiter instead of racing separate reapers.
ProcessKit readers deliver queued bytes before EOF; descendant-held pipes have a
bounded drain. Permits are returned after cleanup, and queued cancellation never
launches a child. The former independent reader/watchdog/reaper paths are removed.
Buffered execution retains full output; streaming diagnostic tails retain their
configured limits and input sampling remains opt-in. This product links only
ProcessKit and ProcessStreamFraming; framing stays outside the process primitives.

`AgentHeadlessContracts` exposes the SDK-neutral headless message and provider
interface. `AgentCodexExec` owns the complete Codex exec stream lifecycle,
line framing, current/legacy event parsing, invocation correlation, stderr
filtering, bounded error capture, failure classification, one broken-server retry,
and completion/failure delivery. It consumes the injectable CLI execution surface.
Hosts provide policy validation, per-attempt launch contexts/executors, MCP event
observation and cleanup, broken-server state, model-unavailable guidance, and
logging. Executable/auth/MCP inventories and application settings remain explicit
host policy; this product reads no bundle, defaults suite, or process environment.

Every attempt has its own parser and execution context. Replacement and disposal
retire prior tasks before starting a replacement; stale observation callbacks
cannot enter a later stream. Cleanup runs after success, failure, and cancellation.
A logical run emits one message_stop, including clean exits without a provider
completion frame. Model-unavailability never substitutes a model or retries.
Build the products with `swift build --target AgentHeadlessContracts` and
`swift build --target AgentCodexExec`; all public values are Sendable and contain
no application or external SDK type.

`AgentClaudeHeadless` owns the Claude headless CLI dialect, current/legacy event
projection, final-content authority, usage/session identities, bounded diagnostic
capture, failure mapping, and stream execution/cancellation/cleanup. It consumes
`AgentCLIExecution` and `AgentHeadlessContracts`; it adds no dependency on native
session controllers, HTTP, storage, or UI. Public parser values are core AI stream
results. The host supplies resolved stdin/arguments/environment removals, one
executor per run, MCP observation/cleanup, credit-balance guidance, and diagnostics.
Reasoning extraction is an explicit input. Provider completion closes the process
promptly; duplicate/trailing completions do not escape, and a successful process
exit without a result produces one completion. Replacement/disposal await retired
producers; cancelled preparation still cleans any returned context before launch.

`AgentClaudeProtocol.ClaudePromptDelivery` also owns the existing XML instruction
wrapper and whitespace rules used by both headless and native hosts. Prompt mode,
credentials, permission flags, native-tool restrictions, CLI model arguments, and
MCP inventory remain host choices. Build the headless product independently with
`swift build --target AgentClaudeHeadless`. Native Claude session ownership and
Gemini/ACP execution remain subsequent extraction slices.

`AgentGeminiHeadless` owns Gemini headless CLI stream execution, per-run session
capture, typed event parsing/projection, diagnostic/error precedence, failure
mapping, cancellation, and cleanup. Hosts explicitly supply launch inputs,
run-scoped executors, MCP observation/cleanup, and diagnostics. Public event
values retain serialized tool arguments without sharing Foundation dictionaries;
the legacy tool-summary presentation remains unchanged. Malformed JSON and
provider error results fail the stream, stderr remains visible, and exit code 148
keeps Gemini's API-error classification. Replacement and disposal await retired
runs; parser/session state cannot leak into a replacement. A successful run emits
one completion, including clean exits without result frames.

`GeminiPromptDelivery` preserves explicit file references while escaping stray
at-signs in the user channel. Hosts retain MCP inventories, persistent system
settings, CLI model/resume flags, credentials, and executable/environment policy.
Build independently with `swift build --target AgentGeminiHeadless`; the product
links only headless contracts, CLI execution, AI values, and stream framing.
Gemini ACP execution and native session controllers remain subsequent slices.

`AgentACPHeadless` owns the live one-shot ACP headless bridge: stream retirement,
bootstrap/configure/prompt sequencing, approval fallback, event forwarding,
terminal errors, cancellation, and single shutdown ownership. Hosts prepare a
controller through explicit operations and supply support/admission, error
normalization, session configuration, MCP correlation, provider identity, and
approval policy. Its event vocabulary uses existing AgentRuntimeKit approval and
session values. The product imports no app module, UI, transport, or persistence.

Old-consumer cancellation is scoped to its stream token and cannot dispose a
replacement. Replacement/disposal await retired producers and controller cleanup;
concurrent disposal shares shutdown. The legacy app lock/asserted-Sendable
lifecycle owner is no longer needed. Native ACP transport/session controllers and
prompt-only provider orchestration remain subsequent extraction boundaries.

`AgentNativeProcessTransport` owns child spawn, stdin writes, stdout/stderr reader
lifetimes, the process waiter, generation metadata, and physical teardown. It is
an actor-confined synchronous component: tasks capture only explicit callbacks
and values, never its mutable state. Launch inputs, preflight, waiting, direct
reaping, and diagnostic labels are supplied by the host. Protocol framing,
requests, admission/digest checks, executable/environment resolution, session
policy, MCP registration, and provider identity remain outside the transport.

Termination releases transport state before awaiting cleanup. Its sealed Sendable
lease shares one cleanup task across repeated/concurrent callers. An installed
waiter exclusively owns reaping; a setup failure before waiter installation uses
the injected direct reap. Natural-exit acknowledgement releases already-reaped
state, and stale generations cannot clear/write/invalidate a replacement. Dropped
owners and unused leases also initiate cleanup through the same ownership path.
The product depends only on ProcessKit; it adds no protocol/UI/storage dependencies
to the process primitives. Build it independently with
`swift build --target AgentNativeProcessTransport`.

Native transports also support ordered stdout EOF callbacks, carrying the
captured generation and suppressing EOF when the reader is cancelled. This lets
providers such as Claude retain EOF-owned teardown instead of adopting ACP's
waiter-owned exit policy. Hosts select descriptor or FileHandle stdin writes;
FileHandle mode retains the provider's existing Foundation write/error behavior.
Protocol framing, trailing-line flush, turn reconciliation, and error presentation
remain outside physical transport.

`AgentACPRPC` owns typed ACP request identifiers, canonical numeric response
matching, exact provider error codes/details, pending continuations, monotonic
request allocation, deadlines, explicit cancellation, and fail-all teardown.
Replies carry immutable JSON bytes across isolation boundaries. The store removes
requests under a lock before resuming continuations or invoking host timeout
factories. Deadlines dispatch onto the host executor before claiming a request,
preserving actor-ordered response/expiry delivery; stale tickets cannot complete
a replacement request or invoke diagnostic factories. Permission
ownership continues to use typed identities without response aliases. Hosts choose
strict or canonical numeric matching, deadline policy/diagnostics, and cancellation
semantics; session/prompt and permission policy remain host-owned. The pure RPC
product links only OpenCodeRuntimeKit's existing numeric contracts, without process,
HTTP, storage, or UI dependencies. Build with `swift build --target AgentACPRPC`.

`AgentACPProtocol` owns immutable JSON objects, ACP JSON-RPC wire classification,
request encoding, and fail-closed stdout framing. Unknown fields and original
message bytes survive; compatibility keeps object-result precedence, default empty
params, exact numeric IDs/error codes, whitespace handling, and partial-line rules.
Completed and buffered lines share the same limit. After overflow, retained tails
and subsequent lines cannot be interpreted as frames. This product links only
AgentACPRPC and the separate stream-framing product, without process primitives.

`AgentACPConnection` composes that protocol, the shared request store, and native
physical transport into an actor-confined connection engine. It owns generation
fences, request registration/write/response dispatch, deadline delivery, pending
teardown, stderr framing, diagnostic counters/previews, and immutable observation
callbacks. Owners feed reader bytes on their serialized executor; no task captures
connection state. Inbound/outbound observations are fenced against reentrant
retirement/replacement. Wire failures resolve pending requests even without a host
session controller. Error factories, timeout selection/diagnostics, launch inputs,
termination policy and read preflight are explicit inputs. Host session policy,
concrete tools, permission/approval rules, admission, recovery, MCP registration,
projection, logging and raw capture stay outside the engine. Build independently
with `swift build --target AgentACPProtocol` / `--target AgentACPConnection`.

AgentACPSession owns ACP initialization/authentication sequencing, strict capability
evidence and admission intersection, new/resume/load/fallback orchestration, in-flight
identity/replay windows, session list/close, mode/model commands, and discovery
metadata. Accepted session identities retain their UTF-8 bytes. It inherits the
owner actor explicitly for async commands; host observers read the same synchronous
state. No process, storage, settings, UI, or bundle dependency is introduced.

Hosts inject client identity/capabilities, immutable RPC, authentication selection,
admission, fallback/error policy, session configuration/MCP objects, and observations.
Cursor aliases, model preferences/cache persistence, Gemini durable-ID discovery,
and concrete permission/tool policy remain host-owned. Suspended commands cannot
commit after retirement; out-of-order mode/model replies cannot overwrite newer
choices. Admission must finish before session commands and cannot widen advertised
capabilities. Recovery identity/capabilities survive shutdown while presentation
metadata is cleared. Build independently with swift build --target AgentACPSession.

AgentACPPermissions owns permission validation, typed option projections, matching
mechanisms, FIFO presentation, decision tickets, wire outcomes and settlement.
Hosts supply authorization/preferences, bound session identity, approval formatting,
writes and observations. Automatic approval has no implicit setting or requester-label
shortcut. The product reuses AgentRuntimeKit values and has no process/UI/storage
dependency. Scope retirement cancels interactions before terminal, invalidates old
tickets, refuses late requests, and guards reentrant reply ownership. Raw-input
projection preserves UTF-8, escaping and pretty-print size bounds. Build independently
with swift build --target AgentACPPermissions.

AgentACPEvents owns the existing sendable runtime event vocabulary used by native
and headless adapters. AgentACPTurnExecution owns prompt submission, active-turn
identity, stream replacement/finish, terminal claims, and steering settlement/
timeout/cancellation. Neither product links process, storage or UI code. Provider
prompt construction, raw capture, identity reconciliation, error presentation,
usage/tool finalization and permission settlement are explicit owner-actor hooks.

Terminal ownership is claimed before call-outs; disposition events precede the
terminal exactly once. Stream epochs fence old completion callbacks and suppress
post-terminal runtime events. Settlement slots reserve before cancellation handler
installation, so cancellation/completion cannot lose registration or resume twice.
Timeouts cancel only their waiter; the provider's prompt remains independently owned.
Build separately with swift build --target AgentACPEvents and AgentACPTurnExecution.


AgentClaudeControl owns native control-request IDs, encoding, registration before
writes, reply matching, bounded deadlines, notification submission, write-failure
settlement, teardown settlement, and error-response permission recovery. Immutable
JSON values cross continuations. Hosts inject identity prefixes, availability,
writes, observation, error vocabulary and deadline delivery on their executor.
Caller task cancellation intentionally keeps a request pending until a native
interrupt, reply, deadline or teardown establishes its outcome. The channel has no
process, UI, storage or configuration dependency; the host keeps permission policy,
initialize admission, model/effort decisions, and raw-event logging.

Build independently with swift build --target AgentClaudeControl.


AgentClaudeLifecycle owns the native turn ledger, ingress generation stamping,
ClaudeRuntimeKit reconciler, bounded observation/completion histories, and strict
completion dispatch. Hosts capture a batch before projecting stream content and
apply it afterward. Batches are single-use capabilities tied to their owner and
transport epoch. Ledger removal precedes callbacks, including reentrant application.
Shutdown preserves observed outcomes and abandons unobserved turns; EOF and protocol
failure keep their distinct existing dispositions. Hosts keep fallback timers,
telemetry, content projection and presentation. This product depends only on
ClaudeRuntimeKit and has no process, UI, persistence or implicit settings dependency.

Build independently with swift build --target AgentClaudeLifecycle.


AgentClaudePermissions owns native can_use_tool pending identities, scoped decision
and cancellation tickets, automatic-reply reservations, allow/deny response
construction, unsupported-control responses, and write settlement. Hosts supply
explicit authorization/presentation policy, observation, and writes. RepoPrompt's
MCP matching rules and card content remain host policy. Allow-once, session accepts,
permission suggestions, toolUseID, updatedInput, decline/cancel wording and interrupt
semantics retain the native wire contract. Scope retirement is silent; hosts own
teardown presentation. Duplicate outstanding requests and reentrant replies cannot
replace or answer a pending request twice. Tickets expire on ID reuse and scope
replacement. No process, UI, storage or implicit settings dependency is introduced.

Build independently with swift build --target AgentClaudePermissions.


AgentClaudeSession owns native initialization readiness, versioned initial settings,
latest live-setting resolution intent, initial convergence after concurrent updates,
and epoch retirement. Initialization observes the response, applies settings, completes
the host permission-mode round trip, and passes host admission before committing
readiness. Live outcomes distinguish no process, superseded, pending initialization,
no request, and an acknowledged apply; only acknowledged apply establishes acceptance.
The native readiness window after initial settings is preserved, as are nil initial
settings, unbounded initial-setting RPCs, five-second live-setting deadlines, and
same-epoch real ACK semantics. Hosts retain model/effort resolution, capability policy,
admission, metadata projection, telemetry and process ownership. RPCs and hooks are
explicit inputs; no UI, process, persistence or implicit settings dependency is added.

Build independently with swift build --target AgentClaudeSession.


AgentClaudeEvents owns public native event/status/session-reference values and
actor-confined event-stream lifetime. Tokens optionally fence producers from a
replaced stream; reset finishes the old stream and creates a fresh iterator boundary.
AgentClaudeMetadata owns initialize/system-init parsing, normalized session identity,
merged runtime status, publication deduplication and launch observation reset. Raw
MCP names/statuses and canonical model/fast-mode JSON retain native semantics.
Metadata reset preserves session identity. Initialize identity publication precedes
snapshot storage, with the complete snapshot published at readiness. Hosts supply
MCP identity/failure policy, telemetry, content projection and UI behavior; neither
product imports an app or implicitly reads bundle/settings/storage.

Build independently with swift build --target AgentClaudeEvents and
swift build --target AgentClaudeMetadata.

`AgentClaudeContent` owns the native content pipeline: translator state, redacted
diagnostic accumulation, explicit normalized/legacy projection, transport-noise
filtering, ordered session/usage/content work, and the wire-derived turn verdict.
Hosts inject translator policy and capture projection authority; preference lookup,
metadata/lifecycle application, telemetry, transcript and viewport policy stay with
the host. Returned frames contain no raw envelopes or runtime events.

`AgentClaudeConnection` owns native Claude byte I/O: generation-fenced process
transport, line framing/EOF flush, ordered typed message dispatch, bounded stderr
tail, and concatenated/tail/control-character/plaintext recovery. Lifecycle, error
factories, command/environment and diagnostics policy are explicit host inputs.
Recovery observations carry immutable values; hosts retain logging/presentation,
admission, permissions, session and turn policy. Retired callbacks cannot route
old frames or writes into a replacement process.

`AgentClaudeExecution` owns native execution composition: initialization/readiness,
settings convergence, metadata publication, content projection, exact-generation
lifecycle dispatch and native event-stream lifetime. It accepts explicit RPC,
permission-round-trip and admission callbacks. Rejection or retirement cannot
publish readiness. Hosts keep transport, launch/compatibility policy, timers,
telemetry, storage and UI; mutable child services remain private to the owner.

`AgentClaudeLaunch` owns immutable launch artifacts, ordered plan construction,
prelaunch admission gating, effective knobs, provenance comparison and command
cycle guards. Host callbacks supply typed backend/authentication evidence,
executable resolution, environment/argv policy, and requested profiles. Observe-only
uses one requested plan; enforced rejection occurs before effective flag/plan work.
No implicit credentials, settings, bundle, process or lifecycle dependency is added.

`AgentClaudeCapabilities` owns the typed initialize-response predicate, permission
mode echo validation, session capability projection and model/effort admission.
Model and effort catalogs and effort parsing are injected. Certified and runtime
catalogs only narrow host offerings; stage-zero/one refusal observations remain
inert. Immutable projections are Sendable and remain session-scoped.

`AgentClaudeCompatibilityStorage` owns bounded exact-identity observation history,
five-axis invalidation and outcome agreement. Hosts inject Data preferences,
namespace and build/manifest/schema identity. It preserves the legacy JSON envelope,
record fields, outcome tokens and eight-record recency policy. One instance serializes
whole transactions; hosts should share an instance for each namespace. History never
supplies admission authority or persists dynamic capability grants.

`AgentClaudeIdentity` owns ordered runtime identity resolution, canonical-path
resolution, streaming SHA-256/size reads and Security.framework classification.
Hosts inject executable launchability, home classification and team-identifier
validation policy; no shell/environment, preferences or app singleton is read.
Resolution remains caller-owned and synchronous. The byte hash precedes execution
and is a compatibility identity, not an atomic execution guarantee.

`AgentClaudeLaunch` also supplies requested-profile construction and command,
model-route, effort suppression, permission and workspace/temp classification.
Default model identity and temporary directory are explicit inputs. Hosts retain
config/selection precedence and conversions of their backend/auth/effort vocabulary.
The canonical profile retains its existing certified digest.

`AgentClaudeConfiguration` owns authentication-mode selection and derived
reachability, standard/compatible credential-read ordering, fail-closed standard
auth policy, immutable typed launch environments, compatible environment emission,
sanitation, redacted snapshots and durable secret-free credential metadata.
Hosts provide backend identity/configuration, model validation, credentials,
policy flags, preset URLs/timeouts and error factories. Validation and model
selection precede credential reads; compatible failures never fall back to a
standard credential. No implicit preferences, storage, process, bundle or UI
access is introduced. Persisted authentication identifiers and metadata fields
retain their legacy spelling.

`AgentClaudeClient` composes native startup/shutdown resource ownership, shared
transport-teardown waiting, expected-PID registration fencing, targeted interrupt
acknowledgements, and one-shot resume recovery. It preserves native error values
and localized descriptions. Client lifecycle operations inherit an explicit caller
actor; config preparation, process leases, registration, admission/lifecycle
application, logging and session replacement remain explicit ports. Mutable resource
state has one owner; no app, UI, implicit singleton, credential or preference access
is added. Policy/capability refusals never silently retry a resume as a fresh session.

The client also orders admitted transport startup (epoch reset, immutable launch,
settings adoption, spawn, permission/execution epoch, readers, PID registration),
awaits cleanup after partial reader setup, and coordinates EOF flushing and
closure with generation checks after asynchronous failure and teardown. Write
failures capture the original connection generation and preserve the thrown
error; stale failures cannot shut down a replacement connection. Concrete
admission classification, I/O, logging, timers and transcript effects stay injected.

`ClaudeNativeAdmissionState` owns the carried launch envelope, final admission,
epoch capability projection and compatibility-history observations. Hosts inject
manifest provenance, static catalogs, effort parsing and their namespaced history
store. Settlement uses the carried coordinator/stage and the existing initialize
response; history records decisions before rejection and cannot grant admission.
Live settings are gated before host configuration/control effects. Epoch reset
retires admission snapshots without persisting dynamic models, effort or fast-mode
state. Foundation initialize dictionaries retain their existing value semantics.

`ClaudeNativeProtocolSession` owns native control RPC/deadlines, inbound routing,
permission scope/recovery/decisions/cancellation and user-message write/turn order.
Hosts inject transport availability/writes, timeout delivery, stream consumption,
approval policy/presentation, per-policy diagnostic context and failure effects.
Only matched error responses recover permissions; recovered asks use the same
request path without fabricating inbound frames. Context stays local to one ask.
Caller cancellation preserves the provider's existing pending-RPC semantics;
transport failure and native deadlines remain authoritative. No app policy or
implicit settings, identity or storage lookup is introduced.

`ClaudeNativeExecution` owns idle fallback task/cancellation and single-use,
transport/event-scoped deadline tokens. The host supplies the idle window and
actor delivery; an injectable sleeper makes timing deterministic. Completion,
turn clearing and execution retirement cancel deadlines. Queued cancelled or
retired callbacks cannot complete newer turns. Protocol failure observes host
telemetry, emits the error, fails all open/deferred turns and clears them in that
order, fencing every observation against producer retirement.
`ClaudeNativeClientLifecycle.failProtocol` rejects failures after shutdown starts
and awaits host shutdown. Diagnostic wording, telemetry and resource policies
remain explicit host inputs.

`ClaudeNativeSessionContract` shares exact native argument ordering, environment
layering/final scrubbing, initialization, flag settings and permission-mode
requests. Hosts supply the effective mode, MCP config, tool policy, base/config/
resolver environments and persisted default-model identity. Tool-search opt-in
preserves existing values; resume IDs/tool order remain raw. No environment or
settings lookup is implicit. `ClaudeNativePermissionMode` preserves the separate
RPC, echo classification, observation ordering and failure propagation.
`ClaudePermissionPresentation` projects generic approval cards with existing
stable request/detail IDs, field normalization and detail order. Host thread/turn/
workspace context is explicit; authorization and concrete tool catalogs stay in
hosts. Neither product imports an app or UI module.

`ClaudeNativeSession` is the caller-actor-owned session facade. Its execution,
control/permission and client-resource owners are private. It composes startup,
exact admitted settings/transport epochs, initialization/permission observation,
admission-before-live-settings, write-before-turn submission, captured-target
interrupts, requests/routing, shutdown and EOF drains. Hosts supply independent
connection I/O, admission/catalog/configuration policy, diagnostics and actor
callback delivery. Read-only snapshots and typed events preserve existing values.
Shutdown retires pending requests/asks, reconciles before clearing, awaits transport
cleanup, retires initialization/admission, cleans configuration and finishes events.
EOF error rows precede completion drains and respect replacement-generation fences.
The facade is not Sendable; keep one instance under one host or execution-service
actor. It reads no implicit app settings, identity, credentials or storage.

`AgentSessionStorage` is a separate Foundation-only product for metadata-index
cache/read/write/upsert/removal, scans/backfill/quarantine, delayed reconciliation,
and coalesced durable byte writes. Session/index DTOs and codecs, filenames,
storage roots, decoding/repair and diagnostics remain explicit host contracts.
The index is a repairable cache; session files remain authoritative. Record sorting
uses activity/saved dates then raw UUID strings. Reconciliation tokens are owner
scoped, delayed work can be promoted, and old task completion cannot remove a new
schedule. Caller-actor confinement keeps cache/codec state private; the disk writer
is an actor and completes waiters only after the latest queued snapshot finishes.
Build independently with `swift build --target AgentSessionStorage`.

`AgentAttachments` owns image import/classification/fingerprinting, batch path/byte
deduplication, managed-root cleanup, and one session's turn reservation/consumption/
deferred cleanup lifecycle. Hosts explicitly supply storage roots, file-system
operations, clock/identity generation, cleanup policy and provider-consumption
timing. Typed effects let hosts restore composer images and schedule persistence
without introducing UI dependencies. Stale reservation IDs cannot alter replacement
turns; nil IDs preserve legacy current-turn semantics. Session attachment DTOs stay
in AgentRuntimeKit with unchanged coding. The existing lexical cleanup boundary and
incoming-batch multiplicity are retained for compatibility. Different hosts must
supply different storage roots. Build independently with
`swift build --target AgentAttachments`.


`AgentUsage` owns persisted token rows and their unchanged Codable schema, bounded
streaming decode, fail-closed summary validation, provider-correct retention,
Claude/Gemini/OpenCode context restoration, and observable context snapshot values.
It depends only on AgentRuntimeKit and system frameworks; roots, storage I/O,
model preferences, live turn estimation/finalization and UI remain host inputs or
later execution-service boundaries. The optional decode probe uses a Mutex and
read-only snapshots; independent decoders may safely share instrumentation without
sharing Decoder state. Its userInfo key is neutral and never appears in stored
JSON. Snapshot source/confidence raw values and persisted usage keys remain stable.
Build independently with `swift build --target AgentUsage`.

`AgentTranscriptPersistence` owns retention tier decisions/mutation, durable-prefix
preservation, protected tool-tail scanning, structural summary/cache trimming,
retained-byte measurement, historical field eligibility/recency/export slicing,
and cold-restore run/span/tool cancellation and summary repair. Models/serialization
remain in AgentRuntimeKit. Hosts explicitly supply visual working-unit sizing,
tool visibility, summary presentation, text truncation, clock and diagnostics.
Services are caller-actor-owned and introduce no app, UI, process or storage-root
lookup. Protected/newest/active continuation turns may keep pressure above target;
working-unit limits are thresholds, not unconditional size guarantees. Diagnostic
value/callback semantics retain Debug/Release behavior. Historical exemption counts
are bounded to zero for negative inputs; supported/default behavior is preserved.
Cold restore retains completed tool-family evidence and may leave its earlier call
row's original pending status; it does not manufacture cancellation for completed
work. Build independently with `swift build --target AgentTranscriptPersistence`.


`AgentSessionContracts` owns the saved-session envelope, Gemini resume metadata,
lightweight header, unchanged Codable keys/versions/defaults and bounded usage
integration. It depends only on AgentRuntimeKit, the internal AgentUsage product
and Foundation. Headers deliberately skip heavy payloads; full sessions decode
transcripts/items and stream bounded usage rows. Provider/model/session/handoff
identifiers stay raw. Future/negative versions and unbounded legacy Codex/count
fields remain uninterpreted data for host admission/reconciliation; codecs do not
infer policy. Encoder/decoder date strategies remain caller-owned. No app settings,
storage roots, file reads, UI projection or process access is implicit. RepoPrompt
retains its storage/repair/presentation extensions. Build independently with
`swift build --target AgentSessionContracts`.


`AgentTranscriptAssembly` owns ordered legacy-row import, turn/span construction,
per-import processing lifetime, missing-invocation name queues, lifecycle/conclusion
selection, row import filtering, full-detail working readback, user recency, resume
history serialization and stable SHA-256 span/summary/conclusion identities. Hosts
supply concrete tool normalization/boundary meaning, visual frozen-tail allocation,
summary rendering and visible/history row policy. Services are caller-actor-owned;
processing state is created afresh for each nonempty import. Existing transcript
version/sequence rules, raw markup, ordering and recency key-presence semantics are
preserved. This product does not perform file I/O, viewport control or inference
of app settings/tool inventories. Build independently with
`swift build --target AgentTranscriptAssembly`.


`AgentTranscriptExport` owns fork/monitor item budgeting, contiguous-turn narration
filtering, migration renumbering and turn-cutoff lookup. Hosts materialize
`AgentTranscriptExportEntry` values from their projection and inject tool visibility
and diagnostics. Completed tool-result rows can migrate even when XML has only a
preview or no preview. XML-like text, oldest-first drop priorities, merged system
rows, and whole-turn prompt/conclusion removal preserve legacy behavior. Ungrouped
essential rows can exceed the requested budget. The service is caller-owned and
reads no app settings, storage, process environment or UI. It depends only on
AgentRuntimeKit and AgentTranscriptAssembly; build with
`swift build --target AgentTranscriptExport`.


`AgentToolPersistence` owns transcript sanitation traversal, frozen-prefix reuse,
identity normalization orchestration, runtime/storage result application, cache
invalidation, argument/path removal and persisted payload/metadata caps. Hosts
inject concrete tool meaning, runtime/persisted summaries, storage presentation,
status wire formatting and processing-cache callbacks. Result/metrics values are
Sendable; the service and its ports remain caller-owned. Storage ignores runtime
row exemptions and reuse. Byte limits (2048/512) and summary character rules
(240, shortened to 237 plus ellipsis) preserve existing behavior. Fallback JSON
must be bounded by the host's renderer. Build independently with
`swift build --target AgentToolPersistence`; no UI, process or storage dependencies.


`AgentTranscriptMaterialization` owns runtime/storage/handoff routing, normalization
and truncation order, cache-refresh/project ordering, visibility stabilization and
final metrics. Hosts inject projection values and policy ports; the service never
references a rendering or app module. Runtime retries sanitize the original input,
with three allowed visibility changes (four sanitizations, five projections at
most). At that cap, reported visibility retains the last sanitation input even if
the latest projection would change it again, preserving legacy behavior. Storage
projects once and uses its separate sanitizer. Handoff slices before historical
policy and clears the durable frontier. Results are conditionally Sendable when
the host projection is Sendable. Build with
`swift build --target AgentTranscriptMaterialization`.


`AgentTranscriptProjection` owns neutral block/anchor/group/protection/cache values,
full and compact-tier block construction, newest-first detailed tail allocation,
completed-turn cache refresh, frozen-prefix reuse, anchor indexing, summary aggregation,
archive/working projection and execution metadata merging. Tool processing factories,
normalization/suppression, taxonomy, presentation and diagnostics are explicit host
ports; viewport/scrolling state never enters execution. Per-operation summary caches
retain legacy keying/lifetimes. Structural validation tokens retain their existing
coarse semantics; protected/open turns and changed tokens do not reuse completed-turn
caches. Unused legacy boost-threshold helpers are removed. No UI, storage, process
or implicit environment/settings dependency is added. Build independently with
`swift build --target AgentTranscriptProjection`.
See [Reusing completed turns](docs/transcript-projection-caching.md) for choosing a
build entry point, cache validity, and a runnable example.


`AgentSessionHydration` owns persisted-session preparation: load/run normalization,
canonical rebuild versus legacy construction, frozen-limit normalization, working
rows, protected presentation, recency recovery, index count and migration-save flags.
Loader storage scope, model selection, import/presentation policy and index formatting
are explicit Sendable host ports. The async service inherits its caller actor using
`isolated (any Actor)? = #isolation`, preserving scheduling without unchecked transfers.
It retains the three existing cancellation checkpoints, including the legacy nil
outcome if a cancelled loader returns no session. Results carry Sendable host
selection/presentation/index values and the unchanged persisted session. No namespace,
UI, filesystem or process is inferred. Build with `swift build --target AgentSessionHydration`.


`AgentSessionSidebar` owns restoration selection, explicit-binding precedence,
preferred ordering, prioritized fast-index/single-file/full loading, stream batching,
aggregate merging and termination cancellation. Hosts supply Sendable metadata
loaders, sorting/access/entry projection, diagnostics and workspace scope. Metadata
DTOs and disk schemas stay host-owned. Producer tasks explicitly retain the caller's
isolated actor; no unchecked transfer or executor change is introduced. Existing
nullable-recency preferences, duplicate precedence, invalid/stale binding handling,
nonpreferred final batches and best-effort targeted fallback semantics are retained.
Build independently with `swift build --target AgentSessionSidebar`.
