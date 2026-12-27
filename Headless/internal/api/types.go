package api

import (
	"strings"
	"time"

	"github.com/abcdlsj/warren/Headless/internal/protocol"
)

// Version is the logical protocol version. Sourced from
// protocol/warren.schema.json via internal/protocol; do not edit here.
const Version = protocol.LogicalVersion

type Host struct {
	ID      string `json:"id"`
	Name    string `json:"name"`
	User    string `json:"user,omitempty"`
	OS      string `json:"os,omitempty"`
	Version string `json:"version"`
}

type Task struct {
	ID                  string    `json:"id"`
	Name                string    `json:"name"`
	Source              string    `json:"source,omitempty"`
	ExternalID          string    `json:"externalID,omitempty"`
	URL                 string    `json:"url,omitempty"`
	CreationRequestID   string    `json:"creationRequestId,omitempty"`
	CreationRequestHash string    `json:"creationRequestHash,omitempty"`
	Pinned              bool      `json:"pinned,omitempty"`
	Order               int       `json:"order,omitempty"`
	CreatedAt           time.Time `json:"createdAt"`
}

type Project struct {
	ID   string `json:"id"`
	Name string `json:"name"`
	Path string `json:"path"`
	// SetupScript is an optional executable path, relative to Path unless
	// absolute. It runs in newly created managed worktrees only.
	SetupScript string `json:"setupScript,omitempty"`
	// AutoImportGitWorktrees controls whether this project imports every
	// existing Git worktree when the project is added or the setting is enabled.
	// It is deliberately project-scoped; one repository's worktree policy must
	// not silently change another repository's import behavior.
	AutoImportGitWorktrees bool      `json:"autoImportGitWorktrees"`
	Pinned                 bool      `json:"pinned,omitempty"`
	Order                  int       `json:"order,omitempty"`
	CreatedAt              time.Time `json:"createdAt"`
	// ActiveSince is when the Project last went from no running Session to
	// one. It is cleared when its last running Session ends or closes, so a
	// sidebar can order active Projects by when they became active without
	// rows moving on a status change.
	ActiveSince *time.Time `json:"activeSince,omitempty"`
}

// WorktreeCandidate describes an existing Git worktree that can be imported
// into a Project. Imported candidates remain in the list so clients can show
// them as disabled instead of hiding the one-time import state.
type WorktreeCandidate struct {
	Path        string `json:"path"`
	Name        string `json:"name"`
	Branch      string `json:"branch,omitempty"`
	Locked      bool   `json:"locked,omitempty"`
	Imported    bool   `json:"imported"`
	WorkspaceID string `json:"workspace,omitempty"`
}

type Workspace struct {
	ID                  string `json:"id"`
	// ProjectID is the owning Git Project, or empty for standalone directory
	// workspaces (Kind == "directory").
	ProjectID           string `json:"project,omitempty"`
	TaskID              string `json:"task,omitempty"`
	Name                string `json:"name"`
	Path                string `json:"path"`
	Branch              string `json:"branch,omitempty"`
	// Kind is "root", "worktree", or "directory".
	Kind                string `json:"kind"`
	CreationRequestID   string `json:"creationRequestId,omitempty"`
	CreationRequestHash string `json:"creationRequestHash,omitempty"`
	// ManagedWorktree is true only for Git worktrees created by Warren. An
	// imported checkout remains on disk when its Warren record is removed.
	ManagedWorktree bool `json:"managedWorktree,omitempty"`
	// WorktreeLocked mirrors Git's lock marker. Locked worktrees are never
	// removed automatically, even when a caller asks to remove the directory.
	WorktreeLocked bool      `json:"worktreeLocked,omitempty"`
	Pinned         bool      `json:"pinned,omitempty"`
	Order          int       `json:"order,omitempty"`
	CreatedAt      time.Time `json:"createdAt"`
	// BaseCommit is the commit the branch was created from when Warren created
	// the branch itself. It tells a branch with no commits of its own apart
	// from one whose work was already merged. Imported worktrees and branches
	// that already existed leave it empty.
	BaseCommit string `json:"baseCommit,omitempty"`
	// MergeState is the live merge projection of the workspace branch against
	// the project's default branch. It is overlaid on roster snapshots only
	// and is never persisted with the workspace record.
	MergeState MergeState `json:"mergeState,omitempty"`
	// LastActivityAt is when a Session in this Workspace last started, ended,
	// closed, or moved in or out. It is absent until that first happens, in
	// which case CreatedAt is the Workspace's last activity.
	LastActivityAt *time.Time `json:"lastActivityAt,omitempty"`
}

// MergeState describes whether a worktree branch still carries changes that
// are not present on the project's default branch. The zero value means "not
// applicable or not yet known"; clients only render the merged state.
type MergeState string

const (
	MergeStateMerged   MergeState = "merged"
	MergeStateUnmerged MergeState = "unmerged"
)

// WorkspaceCreateResult reports a created workspace together with side effects
// the caller needs to know: whether the Warren record was created and whether
// a Git worktree was actually created on disk.
type WorkspaceCreateResult struct {
	Workspace
	Created     bool `json:"created"`
	GitWorktree bool `json:"gitWorktree"`
}

// WorkspaceResolvePathResult reports the Workspace matched or created when
// opening a local filesystem path externally (CLI, deep link, Finder, Services).
type WorkspaceResolvePathResult struct {
	Workspace      Workspace `json:"workspace"`
	Project        *Project  `json:"project,omitempty"`
	Created        bool      `json:"created"`
	ProjectCreated bool      `json:"projectCreated,omitempty"`
	TargetDir      string    `json:"targetDir"`
	FilePath       string    `json:"filePath,omitempty"`
	IsScript       bool      `json:"isScript,omitempty"`
}

type Session struct {
	ID          string `json:"id"`
	WorkspaceID string `json:"workspace,omitempty"`
	// Title is the generated default label (kind or command name) fixed at
	// session creation; it never changes after a user renames the session.
	Title string `json:"title"`
	// CustomTitle is the user-set display name. When non-empty it takes
	// precedence over Title in every client that renders a session name.
	CustomTitle string `json:"customTitle,omitempty"`
	// ResultSentence is the Host's one-line account of what the last completed
	// turn accomplished ("Fixed the resize race, added 3 tests"). A client
	// draws it as a resting Agent row's second line and falls back to the
	// turn's counts when it is empty, because the sentence needs a model call.
	ResultSentence string `json:"resultSentence,omitempty"`
	Kind           string `json:"kind"`
	// AgentHandler selects the transport implementation inside an agent
	// family (for example tui or acp). It is optional so legacy Sessions keep
	// the provider's default handler.
	AgentHandler string `json:"agentHandler,omitempty"`
	// AgentProvider is the stable provider family bound to this Session. It is
	// separate from AgentHandler so clients can render the provider before a
	// live handler has been rehydrated after a Host restart.
	AgentProvider string `json:"agentProvider,omitempty"`
	Command       string `json:"command,omitempty"`
	// Process, CommandLine, and Directory are live runtime metadata overlaid
	// on roster snapshots only; they are never persisted with the session
	// record. Directory is the shell's OSC 7 pwd when reported, otherwise the
	// directory the Session was launched in. Process and CommandLine come from
	// the runtime's foreground probe.
	Process     string `json:"process,omitempty"`
	CommandLine string `json:"commandLine,omitempty"`
	Directory   string `json:"directory,omitempty"`
	// Shell is the OSC 133 semantic prompt state of a shell Session, overlaid
	// on roster snapshots only. It is nil when the runtime observed no marker,
	// and then every subfield is unknown rather than false or empty.
	Shell       *SessionShell `json:"shell,omitempty"`
	Runtime     string        `json:"runtime"`
	RuntimeKind string        `json:"runtimeKind,omitempty"`
	Lifecycle   string        `json:"lifecycle"`
	// EndReason records why the runtime generation ended. It is empty on a
	// running Session, on a Session that ended before Hosts recorded a reason,
	// and on a Session whose end the Host could not classify. Clients read an
	// empty value as EndReasonUnknown.
	EndReason string `json:"endReason,omitempty"`
	Epoch     uint64 `json:"epoch,omitempty"`
	Sequence  uint64 `json:"sequence,omitempty"`
	// OutputCursor is the opaque Ghostline v1 position immediately after the
	// output durably reflected by Epoch and Sequence. It is never exposed to
	// terminal clients and must not be synthesized from a byte offset.
	OutputCursor string `json:"outputCursor,omitempty"`
	Pinned       bool   `json:"pinned,omitempty"`
	// AgentSessionID is the provider's own conversation ID (Codex thread ID,
	// Claude session ID, or OpenCode SQLite session ID) bound to this Warren
	// session.
	AgentSessionID string `json:"agentSessionId,omitempty"`
	// AgentExecutionID is the Host-owned execution identity. It is stable for
	// one provider conversation and changes when the conversation is replaced.
	// Clients use it as the semantic event stream ID; provider IDs remain opaque
	// metadata and are never used as the primary event key.
	AgentExecutionID string `json:"agentExecutionId,omitempty"`
	// ResumedFromSessionID names the ended Warren Session whose provider
	// conversation this Session continued. Empty for a Session that is not a
	// continuation. Clients use it to keep the resumed conversation in one Tab
	// instead of leaving the old stopped Tab beside its own continuation.
	ResumedFromSessionID string `json:"resumedFrom,omitempty"`
	// SupersededBySessionID names the Session that continued or restarted this
	// ended Session. Once set, this record stays in durable history but is no
	// longer kept in the roster as a stopped Tab, even after its successor is
	// closed or ends again.
	SupersededBySessionID string `json:"supersededBy,omitempty"`
	// TranscriptPath is the JSONL transcript projected by the agent watcher.
	TranscriptPath string `json:"transcriptPath,omitempty"`
	// AgentStatus is the live activity and human-attention projection of an
	// agent session. It is overlaid on roster snapshots only and is never
	// persisted with the session record.
	AgentStatus *AgentStatus `json:"agentStatus,omitempty"`
	// ProgramStatus is the terminal program's OSC 7501 self-report, if the
	// program sent one. Like AgentStatus, it is overlaid on roster snapshots
	// only and is never persisted with the session record.
	ProgramStatus *ProgramStatus `json:"programStatus,omitempty"`
	// AgentTurn is the latest explicit lifecycle boundary for an agent. Like
	// AgentStatus, it is overlaid on roster snapshots only so clients can
	// distinguish a completed turn from an initially-ready agent.
	AgentTurn *AgentTurn `json:"agentTurn,omitempty"`
	// AgentCapabilities is the effective capability set for this Session,
	// after provider and transport negotiation. It is live projection data and
	// is never persisted in the durable Session record. An explicit empty array
	// means this agent is known but currently exposes no optional controls.
	AgentCapabilities []string   `json:"agentCapabilities"`
	CreatedAt         time.Time  `json:"createdAt"`
	EndedAt           *time.Time `json:"endedAt,omitempty"`
	// OperationID is returned by mutating session APIs for audit and safe
	// undo. It is intentionally not persisted in the session record.
	OperationID string `json:"operationId,omitempty"`
	// ScreenPosition is this Session's 1-based place on the client screen that
	// displays it, out of ScreenPaneCount panes. Both are zero when no connected
	// client reports the Session as visible. The sibling Session IDs are
	// deliberately absent from the Session record: knowing you are pane 2 of 3
	// is presentation context for your own output, while learning what else the
	// user has on screen is a separate question with its own method,
	// `screen.panes`.
	ScreenPosition  int `json:"screenPosition,omitempty"`
	ScreenPaneCount int `json:"screenPaneCount,omitempty"`
	// TitleRegeneratable reports whether the Host can name this Session from
	// its conversation on request right now: the Agent has recorded a user and
	// an assistant text, and a title endpoint is configured. It is live
	// projection data, overlaid on roster snapshots only and never persisted;
	// it lets a client disable the action instead of letting it fail.
	TitleRegeneratable bool `json:"titleRegeneratable,omitempty"`
}

// End reasons for a Session whose runtime is gone. The value answers why the
// runtime generation ended, not what the Session can still offer; recovery is
// a separate question the clients answer from the artifacts that remain.
const (
	// EndReasonUserClosed means the user asked for this Session to end. The
	// Host records it before it kills the runtime of an explicit close, so a
	// concurrent reconciliation cannot attribute the death to something else.
	EndReasonUserClosed = "userClosed"
	// EndReasonProcessExited means the runtime reported that the program it
	// ran is gone, or the Host observed that exit itself (an Agent terminal's
	// waited process, a Chromium that closed its own page).
	EndReasonProcessExited = "processExited"
	// EndReasonRuntimeMissing means the runtime can no longer find the
	// Session: the Ghostline server died, restarted empty, or dropped it.
	EndReasonRuntimeMissing = "runtimeMissing"
	// EndReasonUnknown is the reading of an ended Session with no recorded
	// reason, which is what every Host that predates the field left behind.
	EndReasonUnknown = "unknown"
)

// SessionEndReason normalizes a persisted end reason for comparison.
func SessionEndReason(reason string) string {
	reason = strings.TrimSpace(reason)
	if reason == "" {
		return EndReasonUnknown
	}
	return reason
}

// SessionKeptAfterEnd reports whether an ended Session should stay visible as a
// stopped Tab: the runtime ended without the user closing it, so the record,
// the transcript, and the runtime's output are the last of it that exists.
// Browser and ACP Sessions are excluded because neither has a terminal spool a
// stopped Tab could show.
func SessionKeptAfterEnd(session Session) bool {
	if session.Lifecycle != "ended" {
		return false
	}
	if strings.TrimSpace(session.SupersededBySessionID) != "" {
		return false
	}
	if session.Kind == "browser" || session.RuntimeKind == "acp" {
		return false
	}
	switch SessionEndReason(session.EndReason) {
	case EndReasonProcessExited, EndReasonRuntimeMissing:
		return true
	default:
		return false
	}
}

// SessionShell is the OSC 133 semantic prompt state the Host projects for one
// running shell Session. It is live runtime data: it is overlaid on roster
// snapshots and never persisted with the Session record.
type SessionShell struct {
	// AtPrompt is true while the shell is at its prompt or in its input area.
	AtPrompt bool `json:"atPrompt"`
	// RunningCommand is the command line the shell is executing now.
	RunningCommand string `json:"runningCommand,omitempty"`
	// StartedAt is when the currently running command began executing (133;C).
	StartedAt *time.Time `json:"startedAt,omitempty"`
	// LastCommand is the command line of the most recently completed command.
	LastCommand string `json:"lastCommand,omitempty"`
	// LastExitCode is the status the shell reported for the last command. It
	// is nil when no status has been reported.
	LastExitCode *int `json:"lastExitCode,omitempty"`
	// LastExitAt is when the last command finished.
	LastExitAt *time.Time `json:"lastExitAt,omitempty"`
	// LastDurationMs is the elapsed runtime in milliseconds of the most
	// recently completed command (133;C to 133;D).
	LastDurationMs *int64 `json:"lastDurationMs,omitempty"`
}

// ShellCommandRecord describes one shell command captured by the Host's OSC 133
// timeline ring for a running Session.
type ShellCommandRecord struct {
	ID              string     `json:"id"`
	Command         string     `json:"command,omitempty"`
	Directory       string     `json:"directory,omitempty"`
	ExitCode        *int       `json:"exitCode,omitempty"`
	StartedAt       time.Time  `json:"startedAt"`
	FinishedAt      *time.Time `json:"finishedAt,omitempty"`
	DurationMs      *int64     `json:"durationMs,omitempty"`
	Running         bool       `json:"running,omitempty"`
	OutputBytes     int        `json:"outputBytes"`
	OutputTruncated bool       `json:"outputTruncated,omitempty"`
}

// ShellCommandsListResult is returned by `session.commands.list`. Commands are
// ordered from most recent to oldest.
type ShellCommandsListResult struct {
	Session  string               `json:"session"`
	Commands []ShellCommandRecord `json:"commands"`
}

// ShellCommandOutputResult is returned by `session.commands.output` with the
// sanitized plain-text output captured between OSC 133;C and 133;D.
type ShellCommandOutputResult struct {
	Session string             `json:"session"`
	Record  ShellCommandRecord `json:"record"`
	Output  string             `json:"output"`
}

// PaneGroup is one whole-screen arrangement of running Sessions. It is durable
// Host state: the Host owns the pane tree, so any client can read how a scope is
// arranged without a reporting peer, and several arrangements can coexist in one
// Workspace.
//
// The tree is the single source of pane membership, pane order, and geometry.
// Pane order is preorder leaf order; a pane's 1-based index is derived on read
// and never stored. A client stores only which group it is looking at and which
// pane has focus.
type PaneGroup struct {
	ID string `json:"id"`
	// WorkspaceID is the owner, exactly as it is for a Session.
	WorkspaceID string `json:"workspace,omitempty"`
	// Name is an optional user label. An empty name renders as the group's
	// ordinal within its owner.
	Name string `json:"name,omitempty"`
	// Order positions the group among its owner's groups.
	Order int `json:"order,omitempty"`
	// Tree holds at least one leaf and at most `pane.MaxPanes` leaves.
	Tree PaneNode `json:"tree"`
	// Revision increments on every accepted mutation. It is the compare-and-swap
	// token for `pane-group.update`: a structural edit that cannot name the
	// revision it observed is rejected instead of overwriting another client.
	Revision  uint64    `json:"revision"`
	CreatedAt time.Time `json:"createdAt"`
	UpdatedAt time.Time `json:"updatedAt"`
}

// OwnerID returns the Workspace that owns the group.
func (group PaneGroup) OwnerID() string {
	return group.WorkspaceID
}

// PaneNode is one node of a Pane Group's tree. A leaf sets PaneID and
// SessionID; a split sets Axis, Ratio, First, and Second. Exactly one shape is
// valid, and a leaf's PaneID is assigned by the Host.
type PaneNode struct {
	PaneID    string    `json:"paneId,omitempty"`
	SessionID string    `json:"sessionId,omitempty"`
	Axis      string    `json:"axis,omitempty"`
	Ratio     float64   `json:"ratio,omitempty"`
	First     *PaneNode `json:"first,omitempty"`
	Second    *PaneNode `json:"second,omitempty"`
}

// ScreenPane is one Session displayed on a client screen, in the order that
// client reported its panes.
type ScreenPane struct {
	Index     int    `json:"index"`
	SessionID string `json:"sessionId"`
	Title     string `json:"title,omitempty"`
	// Current marks the Session the query asked about.
	Current bool `json:"current,omitempty"`
}

// ScreenLayout is one client screen that displays the queried Session.
// Position is that Session's 1-based place among PaneCount panes.
type ScreenLayout struct {
	Position  int          `json:"position"`
	PaneCount int          `json:"paneCount"`
	Panes     []ScreenPane `json:"panes"`
}

// ScreenPanesResult answers "which Sessions share a screen with this one".
// Screen state belongs to each connected client, and several clients may
// display one Session at the same time, so the answer is a list of screens
// ordered most recently reported first. It is empty when no connected client
// reports the Session as visible.
type ScreenPanesResult struct {
	SessionID string         `json:"sessionId"`
	Screens   []ScreenLayout `json:"screens,omitempty"`
}

// ProgramStatusState is one program's self-reported state, as defined by the
// Program Status Protocol (OSC 7501). It describes the program, not the Warren
// Session lifecycle, and it is never persisted.
type ProgramStatusState string

const (
	ProgramStatusIdle    ProgramStatusState = "idle"
	ProgramStatusWorking ProgramStatusState = "working"
	ProgramStatusDone    ProgramStatusState = "done"
	ProgramStatusBlocked ProgramStatusState = "blocked"
	ProgramStatusError   ProgramStatusState = "error"
)

// ProgramStatusRecord is one OSC 7501 record. Records form a tree by id; the
// root record has an empty ID.
type ProgramStatusRecord struct {
	ID       string             `json:"id,omitempty"`
	State    ProgramStatusState `json:"state"`
	Kind     string             `json:"kind,omitempty"`
	App      string             `json:"app,omitempty"`
	Title    string             `json:"title,omitempty"`
	Message  string             `json:"message,omitempty"`
	Progress *int               `json:"progress,omitempty"`
}

// ProgramStatus is the live OSC 7501 projection of a Session's terminal. The
// top-level fields summarize the record a client should surface first; Records
// carries every record for a client that renders the full set.
type ProgramStatus struct {
	State ProgramStatusState `json:"state"`
	Kind  string             `json:"kind,omitempty"`
	App   string             `json:"app,omitempty"`
	// Title is the root record's own label, which the protocol says is normally
	// the window title. It is separate from the summary above, which is the most
	// urgent record and may be a child.
	Title    string                `json:"title,omitempty"`
	Message  string                `json:"message,omitempty"`
	Progress *int                  `json:"progress,omitempty"`
	Records  []ProgramStatusRecord `json:"records,omitempty"`
}

// AgentActivity is the lifecycle state of an agent conversation. Human
// attention is represented separately by AgentStatus.Attention.
type AgentActivity string

const (
	AgentActivityReady   AgentActivity = "ready"
	AgentActivityWorking AgentActivity = "working"
	AgentActivityBlocked AgentActivity = "blocked"
	AgentActivityFailed  AgentActivity = "failed"
	AgentActivityExited  AgentActivity = "exited"
)

// AgentAttentionKind identifies why a person should inspect an agent
// session: the provider explicitly asked for an answer or for permission.
type AgentAttentionKind string

const (
	AgentAttentionInput    AgentAttentionKind = "input"
	AgentAttentionApproval AgentAttentionKind = "approval"
)

// AgentAttention is bounded, provider-neutral metadata. It must never carry
// transcript content, prompt text, command arguments, or secrets.
type AgentAttention struct {
	Kind      AgentAttentionKind `json:"kind"`
	Reason    string             `json:"reason"`
	RequestID string             `json:"requestId,omitempty"`
	Since     time.Time          `json:"since"`
}

// AgentStatus is the complete live projection sent to clients. Attention is
// nil when the session has no outstanding human-facing condition.
type AgentStatus struct {
	Activity  AgentActivity   `json:"activity"`
	Attention *AgentAttention `json:"attention"`
}

// Equal compares the complete status value, including attention metadata.
// Attention is a pointer so callers can mutate their own copy without
// changing the tracker; pointer identity must therefore never participate in
// status-change detection.
func (s AgentStatus) Equal(other AgentStatus) bool {
	if s.Activity != other.Activity {
		return false
	}
	if s.Attention == nil || other.Attention == nil {
		return s.Attention == nil && other.Attention == nil
	}
	return s.Attention.Kind == other.Attention.Kind &&
		s.Attention.Reason == other.Attention.Reason &&
		s.Attention.RequestID == other.Attention.RequestID &&
		s.Attention.Since.Equal(other.Attention.Since)
}

// AgentEvent is one normalized message or tool transition from a Codex,
// Claude, or OpenCode transcript. It is a projection of the provider's own log;
// the terminal byte stream remains the source of truth for rendering.
type AgentEvent struct {
	Sequence uint64 `json:"seq"`
	Turn     uint64 `json:"turn,omitempty"`
	ID       string `json:"id,omitempty"`
	Provider string `json:"provider"`
	Type     string `json:"type"`
	// CanonicalType is local presentation metadata retained while projecting a
	// canonical history row back to the legacy AgentEvent shape. It is not part
	// of the AgentEvent wire representation.
	CanonicalType string `json:"-"`
	Role          string `json:"role,omitempty"`
	Content       string `json:"content,omitempty"`
	// ContentDelta marks content as an append-only delta to the previous event
	// with the same provider, type, and ID. It is used by providers such as
	// OpenCode whose mutable parts are projected into the append-only event
	// stream.
	ContentDelta bool   `json:"contentDelta,omitempty"`
	Model        string `json:"model,omitempty"`
	StopReason   string `json:"stopReason,omitempty"`
	ToolName     string `json:"toolName,omitempty"`
	// ToolKind is the provider-neutral action category used by clients for
	// compact rendering (for example "ran", "glob", or "read").
	ToolKind string `json:"toolKind,omitempty"`
	// ToolDetail is the bounded human-readable detail for a tool invocation,
	// such as a command, path, query, or URL. It is never a second raw tool log.
	ToolDetail string      `json:"toolDetail,omitempty"`
	ToolInput  any         `json:"toolInput,omitempty"`
	ToolStatus string      `json:"toolStatus,omitempty"`
	CallID     string      `json:"callId,omitempty"`
	Output     string      `json:"output,omitempty"`
	Files      []string    `json:"files,omitempty"`
	Error      string      `json:"error,omitempty"`
	Usage      *AgentUsage `json:"usage,omitempty"`
	DurationMs int64       `json:"durationMs,omitempty"`
	Sidechain  bool        `json:"sidechain,omitempty"`
	Timestamp  time.Time   `json:"timestamp,omitempty"`
	// Payload carries the optional structured object used by RFC 0010
	// interaction, plan, activity, plugin, subagent and attachment events.
	// A map keeps old clients source-compatible while unknown fields remain
	// safely ignored by decoders that do not render the event type.
	Payload map[string]any `json:"payload,omitempty"`
}

// AgentTurnStatus describes one explicit turn boundary in an agent transcript.
// Idle is only used by snapshots before the first observed turn. Interrupted
// is a provider-observed stop (for example a TUI Ctrl-C); cancelled is the
// observed completion of a Host cancellation/steer request. Aborted is
// retained for replaying older canonical events that did not preserve that
// distinction.
type AgentTurnStatus string

const (
	AgentTurnIdle        AgentTurnStatus = "idle"
	AgentTurnStarted     AgentTurnStatus = "started"
	AgentTurnCompleted   AgentTurnStatus = "completed"
	AgentTurnFailed      AgentTurnStatus = "failed"
	AgentTurnInterrupted AgentTurnStatus = "interrupted"
	AgentTurnCancelled   AgentTurnStatus = "cancelled"
	AgentTurnAborted     AgentTurnStatus = "aborted"
)

// AgentTurn is a monotonically numbered lifecycle transition within one
// agent epoch. The number resets when the transcript projection is replaced.
type AgentTurn struct {
	ID     uint64          `json:"id"`
	Status AgentTurnStatus `json:"status"`
}

// AgentUsage mirrors the token accounting both CLIs attach to their own
// transcript lines.
type AgentUsage struct {
	InputTokens              int64 `json:"inputTokens,omitempty"`
	CacheCreationInputTokens int64 `json:"cacheCreationInputTokens,omitempty"`
	CacheReadInputTokens     int64 `json:"cacheReadInputTokens,omitempty"`
	OutputTokens             int64 `json:"outputTokens,omitempty"`
	ReasoningOutputTokens    int64 `json:"reasoningOutputTokens,omitempty"`
	TotalTokens              int64 `json:"totalTokens,omitempty"`
	// CallKey identifies the billable model call this measurement describes,
	// within the provider's own namespace. It exists because the same call is
	// routinely observed more than once: a resumed conversation copies its whole
	// history into a new transcript file, and one transcript may be read by both
	// the live watcher and a Usage rebuild. Token accounting counts a call at
	// most once per distinct key, so the key must be stable across those repeats
	// and distinct between genuine calls that happen to consume identical token
	// counts. Empty when the provider offers no usable identity, in which case
	// the observation is counted as its own call: under-reporting real spend is
	// worse than the risk of counting an unidentifiable repeat twice.
	CallKey string `json:"callKey,omitempty"`
}

// AgentDiff carries normalized metrics and content for a code patch or edit.
// Clients render a single-line summary card with a git badge and +/- stats
// (e.g. +11 -0 in green/red or blue/red), expandable to full unified diff.
type AgentDiff struct {
	File      string   `json:"file,omitempty"`
	Files     []string `json:"files,omitempty"`
	Additions int      `json:"additions,omitempty"`
	Deletions int      `json:"deletions,omitempty"`
	Diff      string   `json:"diff,omitempty"`
	CallID    string   `json:"callId,omitempty"`
}

// AgentDiagnostic carries normalized compiler or LSP diagnostics attached to
// file operations.
type AgentDiagnostic struct {
	File      string `json:"file"`
	Line      int    `json:"line"`
	Column    int    `json:"column,omitempty"`
	EndLine   int    `json:"endLine,omitempty"`
	EndColumn int    `json:"endColumn,omitempty"`
	Severity  string `json:"severity"` // "error", "warning", "info", "hint"
	Message   string `json:"message"`
	Source    string `json:"source,omitempty"`
	Code      string `json:"code,omitempty"`
}

// AgentQueueItem carries normalized data for a queued prompt or command
// buffered by an agent CLI waiting to be admitted into an execution turn.
type AgentQueueItem struct {
	ID          string               `json:"id"`
	Action      string               `json:"action,omitempty"` // "enqueue", "dequeue", "remove"
	Content     string               `json:"content,omitempty"`
	Prompt      string               `json:"prompt,omitempty"`
	SessionID   string               `json:"sessionId,omitempty"`
	Order       int                  `json:"order,omitempty"`
	State       string               `json:"state,omitempty"` // "queued", "dequeued", "cancelled"
	Attachments []AgentAttachmentRef `json:"attachments,omitempty"`
	CreatedAt   time.Time            `json:"createdAt,omitempty"`
}

// AgentWaitResult is printed after a canonical turn completion event.
type AgentWaitResult struct {
	Session     string                `json:"session"`
	ExecutionID string                `json:"executionId"`
	Turn        uint64                `json:"turn"`
	Status      AgentTurnStatus       `json:"status"`
	Events      []CanonicalAgentEvent `json:"events"`
}

type State struct {
	Schema int `json:"schema"`
	// Revision is a transient, non-zero roster token used by streaming clients
	// to validate deltas. It is populated only in observer snapshots and is
	// never written into the durable state file.
	Revision   uint64      `json:"revision,omitempty"`
	Host       Host        `json:"host"`
	Tasks      []Task      `json:"tasks"`
	Projects   []Project   `json:"projects"`
	Workspaces []Workspace `json:"workspaces"`
	Sessions   []Session   `json:"sessions"`
	// PaneGroups carries the durable split arrangements of every Workspace. It is additive state: a Host that has never served a split
	// simply has none.
	PaneGroups []PaneGroup `json:"paneGroups"`
	// GhostlineMigration records the durable handoff journal used while a new
	// Ghostline server adopts sessions from the previous server.
	GhostlineMigration *GhostlineMigration `json:"ghostlineMigration,omitempty"`
	// Operations is the bounded mutation audit trail. Entries are only added
	// for operations that have a safe, compare-and-swap undo representation.
	Operations []OperationAudit `json:"operations,omitempty"`
	// WorktreeOwnershipMigrated records that legacy workspace ownership has
	// been reconciled against the configured Warren worktree root.
	WorktreeOwnershipMigrated bool   `json:"worktreeOwnershipMigrated,omitempty"`
	WarrenVersion             string `json:"warrenVersion,omitempty"`
}

const (
	GhostlineMigrationPreparing = "preparing"
	GhostlineMigrationPrepared  = "prepared"
	GhostlineMigrationCommitted = "committed"
	GhostlineMigrationRouted    = "routed"
	GhostlineMigrationRetired   = "retired"
)

// GhostlineMigration records one rolling handoff. SessionID identifies this
// migration transaction, not a terminal session. Socket paths are local-only
// control-plane data; clients attach through Warren's current route.
type GhostlineMigration struct {
	SessionID       string            `json:"sessionId"`
	SourceSocket    string            `json:"sourceSocket"`
	TargetSocket    string            `json:"targetSocket"`
	SourceProtocol  string            `json:"sourceProtocol"`
	HandoffVersion  string            `json:"handoffVersion,omitempty"`
	Phase           string            `json:"phase"`
	SkippedSessions []string          `json:"skippedSessions,omitempty"`
	SkipReasons     map[string]string `json:"skipReasons,omitempty"`
	CreatedAt       time.Time         `json:"createdAt"`
	UpdatedAt       time.Time         `json:"updatedAt"`
}

// OperationAudit records a reversible session move (or its reversal). The
// before/after ownership fields are compared during undo so an unrelated
// change can never be silently overwritten.
type OperationAudit struct {
	ID                 string     `json:"id"`
	Kind               string     `json:"kind"`
	Resource           string     `json:"resource"`
	ResourceID         string     `json:"resourceId"`
	BeforeWorkspaceID  string     `json:"beforeWorkspace,omitempty"`
	AfterWorkspaceID   string     `json:"afterWorkspace,omitempty"`
	AgentSessionID     string     `json:"agentSessionId,omitempty"`
	RevertsOperationID string     `json:"revertsOperationId,omitempty"`
	CreatedAt          time.Time  `json:"createdAt"`
	RevertedAt         *time.Time `json:"revertedAt,omitempty"`
}

// SessionMovePreflight describes the exact source and destination checked by
// the Host before a move. It contains IDs and context only, never transcript
// contents.
type SessionMovePreflight struct {
	Allowed                bool    `json:"allowed"`
	Session                Session `json:"session"`
	SourceWorkspaceID      string  `json:"sourceWorkspace,omitempty"`
	DestinationWorkspaceID string  `json:"destinationWorkspace,omitempty"`
	ExpectedWorkspaceID    string  `json:"expectedWorkspace,omitempty"`
	ExpectedAgentSessionID string  `json:"expectedAgentSessionId,omitempty"`
}

type Envelope struct {
	Type         string   `json:"t"`
	ID           string   `json:"id,omitempty"`
	Token        string   `json:"token,omitempty"`
	Version      string   `json:"version,omitempty"`
	Capabilities []string `json:"capabilities,omitempty"`
	// TerminalStateFormats lists opaque terminal-state encodings the client
	// can install atomically. Protocol 4 requires at least one format shared
	// with the Host; protocol 1 clients are rejected during authentication.
	TerminalStateFormats []string       `json:"terminalStateFormats,omitempty"`
	Method               string         `json:"method,omitempty"`
	Params               map[string]any `json:"params,omitempty"`
	Session              string         `json:"session,omitempty"`
	Workspace            string         `json:"workspace,omitempty"`
	Project              string         `json:"project,omitempty"`
	Command              string         `json:"command,omitempty"`
	Kind                 string         `json:"kind,omitempty"`
	Title                string         `json:"title,omitempty"`
	Data                 string         `json:"data,omitempty"`
	Cols                 int            `json:"cols,omitempty"`
	Rows                 int            `json:"rows,omitempty"`
	Epoch                uint64         `json:"epoch,omitempty"`
	Sequence             uint64         `json:"sequence,omitempty"`
}

type Response struct {
	Type    string `json:"t"`
	ID      string `json:"id,omitempty"`
	OK      bool   `json:"ok"`
	Result  any    `json:"result,omitempty"`
	Error   string `json:"error,omitempty"`
	Code    string `json:"code,omitempty"`
	Details any    `json:"details,omitempty"`
	// Session and AttachmentID name the terminal a refused DENB input frame
	// was aimed at. Input frames carry no request id, so without them the
	// client cannot attribute the refusal.
	Session      string `json:"session,omitempty"`
	AttachmentID string `json:"attachmentId,omitempty"`
}

// GitPanel is the aggregated Git projection for one workspace.
type GitPanel struct {
	WorkspaceID      string          `json:"workspace"`
	Branch           string          `json:"branch"`
	Upstream         string          `json:"upstream,omitempty"`
	Ahead            int             `json:"ahead,omitempty"`
	Behind           int             `json:"behind,omitempty"`
	AheadOfMain      int             `json:"aheadOfMain,omitempty"`
	Remote           string          `json:"remote,omitempty"`
	MainBranch       string          `json:"mainBranch,omitempty"`
	Merged           bool            `json:"merged,omitempty"`
	Operation        string          `json:"operation,omitempty"`
	Changes          []GitChange     `json:"changes"`
	Commits          []GitCommit     `json:"commits"`
	UnmergedCommits  []GitCommit     `json:"unmergedCommits,omitempty"`
	Branches         []GitBranch     `json:"branches"`
	PullRequest      *GitPullRequest `json:"pullRequest,omitempty"`
	PullRequestError string          `json:"pullRequestError,omitempty"`
	Refreshing       bool            `json:"refreshing,omitempty"`
}

type GitChange struct {
	Path       string `json:"path"`
	Status     string `json:"status"`
	Staged     bool   `json:"staged,omitempty"`
	RenameFrom string `json:"renameFrom,omitempty"`
	Added      int    `json:"added,omitempty"`
	Deleted    int    `json:"deleted,omitempty"`
}

type GitCommit struct {
	Hash    string      `json:"hash"`
	Short   string      `json:"short"`
	Subject string      `json:"subject"`
	Author  string      `json:"author"`
	Email   string      `json:"email,omitempty"`
	Time    time.Time   `json:"time"`
	Files   []GitChange `json:"files"`
}

type GitBranch struct {
	Name   string `json:"name"`
	Remote bool   `json:"remote"`
}

// GitPullRequest is a hosted pull request (GitHub PR or GitLab MR) for the
// workspace's current branch.
type GitPullRequest struct {
	Number int    `json:"number,omitempty"`
	Title  string `json:"title"`
	Body   string `json:"body,omitempty"`
	State  string `json:"state,omitempty"`
	Draft  bool   `json:"draft,omitempty"`
	URL    string `json:"url,omitempty"`
	Author string `json:"author,omitempty"`
	Base   string `json:"base,omitempty"`
	Head   string `json:"head,omitempty"`
}

type GitCommandResult struct {
	Message string `json:"message"`
}

type GitDiff struct {
	Diff             string `json:"diff"`
	Content          string `json:"content"`
	DiffTruncated    bool   `json:"diffTruncated,omitempty"`
	ContentTruncated bool   `json:"contentTruncated,omitempty"`
}

// PublicAccessStatus is the credential-free projection of the Relay-owned
// public route. The Host Secret and any Relay access capability are never
// included in this type.
type PublicAccessStatus struct {
	RelayURL       string `json:"relayUrl,omitempty"`
	HostID         string `json:"hostId,omitempty"`
	RouteID        string `json:"routeId,omitempty"`
	PublicHostname string `json:"publicHostname,omitempty"`
	PathPrefix     string `json:"pathPrefix,omitempty"`
	AuthMode       string `json:"authMode,omitempty"`
	Enabled        bool   `json:"enabled"`
	Authenticated  bool   `json:"authenticated"`
	Running        bool   `json:"running"`
	PublicEndpoint string `json:"publicEndpoint,omitempty"`
	Error          string `json:"error,omitempty"`
}

// PublicAccessEnableRequest configures the Relay-owned public route. Relay
// allocates a safe hostname and path when both values are omitted.
type PublicAccessEnableRequest struct {
	PublicHostname *string `json:"publicHostname,omitempty"`
	PathPrefix     *string `json:"pathPrefix,omitempty"`
}

// PublicAccessTestRequest validates Relay connectivity and route metadata
// without enabling the public route.
type PublicAccessTestRequest struct {
	PublicHostname *string `json:"publicHostname,omitempty"`
	PathPrefix     *string `json:"pathPrefix,omitempty"`
}
