# Warren Architecture Decisions and Contracts

This file preserves the durable architectural decisions, measured trade-offs, and cross-component contracts that govern Warren.

---

## 1. Persistent Warm Terminal Surfaces (Rendering Direction)

**Rule**: Keep the terminal surface as the source of truth across ordinary navigation; make tab switching a local reparent/present operation, and reserve replay/snapshot exclusively for cold attach or exceptional transport recovery.

- **Normal path**: Retain active and warm surfaces within budget, continue applying background output while occluded, and promote locally without calling `session.subscribe` or clearing the visible pane.
- **Recovery path**: Never clear an already-visible surface for a stale anchor. Prefer keeping the screen and re-anchoring, letting the program repaint via `SIGWINCH`, or staging a snapshot offscreen before revealing it.
- **Resize path**: Coalesce geometry callbacks, suppress identical sizes, and let `SIGWINCH` redraw in place—resize must never trigger a full snapshot capture.

## 2. Warm Surface Memory Budget (Measured Trade-off)

Implemented in `Packages/GhosttyAdapter/Sources/GhosttyAdapter/TerminalSurfaceManager.swift`:

- **Policy**: `defaultWarmLimit = 32`, `defaultWarmByteLimit = 3 GiB`, LRU eviction of warm surfaces (active surface is never evicted).
- **Measured reality** (14" MacBook Pro M3, 3024×1964 Retina): each warm Ghostty surface holds ~75–98 MB `phys_footprint` (~68 MB Metal `IOSurface` swapchain buffers). `ghostty_surface_set_occlusion(false)` halts drawing but does not release `IOSurface` memory because upstream `libghostty` has no public renderer-realization API.
- **Why 32 / 3 GiB**: Raising from the original 8 / 1 GiB stopped frequent LRU evictions when cycling across ~10+ active sessions (eviction forces a cold attach and full TUI repaint). Trade-off is explicit: 2–3 GB worst-case warm RAM vs instant tab switching. When upstream `libghostty` exposes renderer de-realization, add a renderer-unrealized tier between warm and cold.

## 3. Codex Dark-Theme Minimum Contrast (`minimum-contrast = 1.2`)

- **Problem**: On Warren's Ember dark canvas (`#151110`), Codex TUI emits pure-black truecolor (`38;2;0;0;0`, contrast `1.12`) for its "Working" label and a dark-to-light shimmer gradient whose darkest stop is `#2a2625` (contrast `1.27`).
- **Ghostty shader constraint**: Ghostty's `contrasted_color` is binary (snaps anything below `min_contrast` to pure white or pure black—not grey). Setting `1.8`, `2.5`, or `4.5` blows out Codex's shimmer into flat white; rewriting SGR globally distorts Composer backgrounds.
- **Decision**: Keep `minimum-contrast = 1.2`. It lifts pure black (`1.12 < 1.2`) into visibility while preserving the entire Codex shimmer gradient (`1.27 > 1.2`). Do not raise this threshold without re-verifying Codex shimmer output.

## 4. Embedded Go SSH Forwarding Helper (`warren-ssh-tunnel`)

- **Decision**: Desktop launches a small bundled, signed Go helper using `golang.org/x/crypto/ssh`, `ssh/agent`, and `knownhosts` over a JSON-lines stdio control protocol (`ready` / `error` / `closed` / `stop`).
- **Constraints**:
  - Bind forwarded listeners to loopback only on a random local port (`ws://127.0.0.1:<port>/v1/ws`), avoiding global macOS ATS exceptions.
  - Prefer `SSH_AUTH_SOCK`, then `IdentityFile` from `~/.ssh/config`; never disable host-key verification by default and never persist private keys, passphrases, or raw SSH output into Warren state/logs.
  - Tear down tunnels on endpoint switch, auth failure, or app exit.

## 5. Relay Administration Boundary

- **Decision**: Shared Relay administration (admin tokens, Host provisioning, policy, revocation) stays strictly outside Warren clients.
- **Client boundary**: Clients only consume a Relay URL + short-lived enrollment key (or Bolthole connect code / pairing link) and never store Relay administrator credentials or expose Host Secrets outside `warren-headless`.
- **Current direction**: Serverless E2E-encrypted [Bolthole remote access](remote.md) replaces the enrollment-based Warren Relay for new deployments.

## 6. Agent / PTY Interaction Contract

When driving an Agent through a PTY (rather than ACP), preserve these behavioral invariants:

- **Separate text from raw keys**: Prompt text uses bracketed paste (`ESC[200~ ... ESC[201~`) when supported, followed by a separate Enter write after a short delay (~300 ms) so the TUI finishes updating its editor. Never send raw keys (`Ctrl-C`, arrows, Esc, Tab) through the text path, and never schedule Enter if the text write failed.
- **Cancel explicitly**: Cancellation sends `0x03` (`Ctrl-C`) via raw keys with no trailing text or Enter.
- **Verify state change, not write return**: Writing bytes to a PTY is not proof the TUI accepted an answer. Confirm via observed PTY screen/revision change or canonical provider event; timeouts surface as visible retryable failures.
- **Never infer structure from prose**: Do not synthesize Question, Goal, Plan, or Approval cards from question marks in assistant output, terminal silence, failed tool diagnostics, or heuristic prompt matching. Structured cards require a validated Host event with stable ID, kind, and schema, gated behind explicit Host capabilities (`agent-interactions-v1`, `agent-goals-v1`).

## 7. ACP Infrastructure Extraction (`github.com/abcdlsj/ryn/acp`)

- **Boundary**: Warren's PTY/Ghostline interactive TUI track stays native to Warren and is never downgraded to a non-PTY subprocess.
- **Shared layer**: Generic, business-agnostic ACP v1 JSON-RPC transport, login-shell sentinel process launching, and detached Unix-socket process holding live in the pure-stdlib module `github.com/abcdlsj/ryn/acp` rather than duplicated inside `Headless/`.
