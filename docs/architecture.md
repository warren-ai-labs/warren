# Warren Runtime and Headless Architecture

Status: current architecture (`warren-headless` protocol 4.0, Ghostline v1)

## Layers and State Ownership

Warren is split into three layers: **Host**, **Transport**, and **Client**.

```text
macOS Desktop / Web (PWA) / CLI / iOS
               │
    versioned WebSocket API (v4.0) + DENB binary frames
    Local loopback │ SSH tunnel │ Bolthole E2E / Relay
               │
        warren-headless Host
        ├── Tasks, Projects, Workspaces, Sessions (atomic JSON store)
        ├── Git worktree & panel adapter
        ├── Ghostline v1 PTY runtime (detached server)
        ├── Agent projection & SQLite event journal (Codex, Claude, OpenCode, Pi, Qoder, Antigravity)
        ├── ACP runner (github.com/abcdlsj/ryn/acp detached holder)
        └── Warren Browser (embedded Chromium + CDP screencast)
```

| State | Single Authority | Survives Disconnect |
| --- | --- | --- |
| Tasks, Projects, Workspaces, Sessions, Pane Groups | Headless daemon (`~/.warren/state.json`) | Yes |
| Agent canonical event journal & checkpoints | Headless SQLite (`~/.warren/agent-journal.db`) | Yes |
| Ghostline PTYs & durable output history | Detached `warren-ghostline` (`~/.warren/output/`) | Yes |
| ACP agent worker processes | Detached `ryn/acp` holders | Yes |
| Client endpoint catalog & multi-host display list | `~/.warren/config.json` | Yes |
| Desktop selection, tabs, warm surfaces, SQLite replica | Client-local | Rebuildable |
| SSH forwarding tunnel | CLI process or Desktop `warren-ssh-tunnel` helper | Closed with owner |

Local and remote endpoints are independent Host resource trees. Switching endpoints replaces the client projection and renderer; it never migrates or terminates Sessions on the other Host.

## Terminal Runtime (Ghostline v1)

Ghostline v1 is the sole terminal runtime (`tmux` has been removed; configurations selecting it fail closed at startup). Each terminal Session maps 1:1 to a persistent PTY owned by the detached Ghostline server.

### Environment Boundaries

1. **Host baseline**: Desktop and `warren-headless` start from a clean host-level environment (identity, locale, stable `PATH`, login shell, valid `SSH_AUTH_SOCK`, display/XDG), stripping inherited terminal integration, `mise`/`direnv` state, inherited agent IDs, proxies, and credentials.
2. **Ghostline baseline**: The detached Ghostline server inherits only the terminal baseline—never Warren/provider control-plane env vars.
3. **Per-session `RuntimeEnv`**: Session creation applies Warren binding variables and persisted `RuntimeEnv` overrides to the new PTY only (an empty value explicitly unsets a key). Existing PTYs keep the environment they launched with.
4. **Login shell**: PTYs launch `$SHELL -il` so user startup files restore `mise`, `direnv`, and virtualenvs natively.

### Live Session Metadata

The Host projects three live, non-persisted fields via dedicated `sessionMetadata` roster deltas:

- **Working directory**: parsed from shell OSC 7 escapes on the output stream (minimal hooks injected for `zsh` via `ZDOTDIR` and `fish` via `XDG_DATA_DIRS`), falling back to launch cwd.
- **Foreground process & command line**: best-effort process-group probe (`WARREN_GHOSTLINE_PROBE_FOREGROUND=true`).

## Output Streaming, Control Leases, and Recovery

- **Binary framing (DENB)**: Raw PTY bytes, atomic terminal state, and browser screencast frames share the DENB envelope (`DENB | version | direction | kind | headerLen | payloadLen | JSON header | payload`) with distinct `kind` tags so snapshot or browser bytes never enter a VT parser.
- **Output ring & anchors**: The Host runs one cursor reader per Session, appends reads to a bounded ring, persists the cursor only after recording bytes, and broadcasts frames. Clients present an `epoch + sequence` recovery anchor on reconnect:
  - In-ring anchor: streams only the missing tail.
  - Cold / evicted anchor: Desktop (`ghostty-vt-snapshot-v1`) receives an opaque Ghostty VT snapshot; Web, mobile, and CLI (`ghostline-vt-replay-v1`) receive a VT replay checkpoint installed behind a presentation gate.
  - Non-comparable cursors (zero, generation mismatch, reversed): skipped immediately and treated as a fresh checkpoint boundary (never byte-walked).
- **Post-ack failures**: `session.subscribe` is acknowledged before snapshot generation so clients can claim focus immediately; if recovery later fails, the Host emits a session-scoped `recoveryFailed` event.
- **Input vs viewport ownership**: `session.focus` arbitrates the exclusive input lease (last claimer wins; `focusTaken` / `focusGranted` notify transitions). Viewport resize is arbitrated separately: the focused peer owns PTY dimensions, and any visible subscriber may adopt sizing while unowned so split panes stay sized without stealing keyboard focus.
- **Per-client isolation**: Each WebSocket peer has an independent bounded outbound queue; a slow consumer disconnects only itself and reconnects from its anchor.

## Agent Projection & ACP Execution

Warren runs two first-class Agent tracks:

1. **PTY-first + transcript projection (default for CLI agents)**: The PTY stays the source of truth. Provider adapters observe transcripts/hooks (Codex JSONL + SQLite queue/title cache, Claude JSONL + hooks, OpenCode read-only SQLite mirror, Pi, Qoder, Antigravity) and append normalized canonical events into `~/.warren/agent-journal.db`. Missing or unreadable transcripts never affect the underlying terminal Session.
2. **ACP Sessions (`agentHandler: "acp"`)**: No PTY is created. The Host drives an agent subprocess over ACP v1 JSON-RPC (`github.com/abcdlsj/ryn/acp`) inside a detached Unix-socket holder that survives Host restarts and resumes conversations via `session/resume` or `session/load`.

### Client Agent Replica Contract

Clients replicate canonical Agent streams from `agent.events.subscribe` and `agent.events.history` into local storage (`WarrenAgentEventStore` on Apple platforms, IndexedDB on Web):

- **Windowed bootstrap**: `subscribe(afterSequence: 0, limit: 500)` returns the newest bounded window (`hasMore` means older rows exist before the window, not newer rows after head). Clients seed `contiguousThrough` from the returned window and never regress an already-verified cursor when the Host reports an older `retainedFromSequence`.
- **Authoritative Host head**: Clients pass `page.headSequence` into persistence. If Host head moves behind the local cursor (e.g. journal reset), clients silently clear the local stream replica and re-subscribe; empty history pages at `page.headSequence <= after` reconcile stale metadata without alarming the user.
- **Transient vs integrity failures**: Network disconnects, cancellations, and timeouts retry with bounded backoff; only unrecoverable integrity conflicts quarantine a stream (deduplicated per stream, `.warning` tone).

## Multi-Host Desktop Sidebar & Security

- **Multi-host aggregation**: macOS Desktop can display an ordered set of endpoint aliases from `~/.warren/config.json` (`display` section). The foreground endpoint holds full terminal/agent/write control; up to seven additional visible endpoints keep lightweight roster-only connections (isolated reconnects, no surfaces, no resize/input leases).
- **Transport security**: `warren-headless` binds loopback by default with a 256-bit token (`0600`), constant-time WebSocket auth, Bearer-authenticated HTTP endpoints, and strict protocol v4.0 enforcement (fail closed on mismatch). Remote access uses SSH loopback tunnels (`warren-ssh-tunnel`) or E2E-encrypted Bolthole tunnels ([remote.md](remote.md)).
