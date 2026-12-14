# Warren Troubleshooting Runbook

Use this runbook to diagnose two classes of Desktop incidents without destroying evidence or killing running Sessions:

1. **Terminal black screen / blank pane / missing text** (app still interactive)
2. **Desktop freeze / spinner / sustained 100% CPU** (app unresponsive)

**Golden rule**: Do **not** kill `warren-ghostline` or delete `~/.warren/` during investigation—Sessions live on the Host and remain accessible via CLI (`warren session read <id>`) and Web (`http://127.0.0.1:8789`) even if the GUI is stuck.

---

## Key Log Locations

| Path | Contents | Notes |
| --- | --- | --- |
| `~/Library/Logs/Warren/terminal-diagnostics.log` (+ `.1`) | Desktop terminal lifecycle, attach, resize, and presentation milestones (JSONL) | Direct file writes (not `os_log`); rotates at 2 MiB. Frozen mtime while alive = GUI freeze. |
| `~/.warren/headless.log` (+ `.1`) | Daemon lifecycle, recovery anchors, tunnels, errors | Rotates at 5 MiB. |
| `~/.warren/ghostline.log` (+ `.1`) | Ghostline adoption, cursor, rolling upgrade diagnostics | Lives on the Host (remote logs live on the remote Host). |
| macOS Unified Log | SwiftUI, AppKit, Ghostty `os_log` | Always invoke `/usr/bin/log` (in `zsh`, bare `log` is the math builtin). |

---

## 1. Terminal Black Screen or Missing Text

### Step 1: Capture evidence before restarting

```sh
stamp=$(date +%Y%m%d-%H%M%S)
bundle="/tmp/warren-terminal-$stamp"
mkdir -p "$bundle"
for p in \
  ~/Library/Logs/Warren/terminal-diagnostics.log{,.1} \
  ~/.warren/headless.log{,.1} \
  ~/.warren/ghostline.log{,.1}; do
  [ -f "$p" ] && cp -p "$p" "$bundle/"
done
```

### Step 2: Check whether PTY bytes still exist (CLI independent check)

```sh
warren session list --all --json
warren session read SESSION_ID --timeout 8s
```

- **CLI shows expected text while Desktop is black** → Host & PTY are healthy; inspect Desktop presentation/lifecycle (`terminal-diagnostics.log`).
- **CLI cannot read new text and cursor does not advance** → Inspect PTY process, `headless.log`, and `ghostline.log`.
- **CLI reads live text but cold attach fails** → Inspect recovery boundary (`atomic_recovery_*`, `recovery_anchor`, `present_*`).

### Step 3: Inspect the event sequence

```sh
# Host/Ghostline recovery boundary
rg 'recovery|cursor|atomic.state|checkpoint|reanchor' \
  ~/.warren/headless.log ~/.warren/ghostline.log | tail -120

# Desktop presentation pipeline
rg '"event":"(workspace_switch|terminal_tab_switch|terminal_view_appear|select_session|attach_start|attach_size|attach_complete|atomic_recovery_installed|atomic_recovery_failed|recovery_anchor|present_now|present_wait_state|present_stall_suspected|present_complete|present_wait_timeout|activation_resync|resize_request|viewport_sync)"' \
  ~/Library/Logs/Warren/terminal-diagnostics.log | tail -150
```

Common signatures:
- `attach_complete` present, zero `present_complete`, or `surfaceReady=false` → surface lifecycle/ownership race (see [lesson #003](lessons.md#003---black-terminal-pane-after-empty-workspace---populated-workspace), [#006](lessons.md#006---promotion-can-end-in-a-permanently-black-pane-and-the-default-grid-resizes-the-pty), [#008](lessons.md#008---a-promotion-can-stall-with-no-diagnostic-at-all)).
- `syncPending=true` / `syncStalled` in `present_wait_state` → open DEC 2026 synchronized output block stalling draw.
- Single `resize_request` with no `terminal_view_appear`/`atomic_recovery_installed` → TUI itself repainted on `SIGWINCH` (see [lesson #013](lessons.md#013---a-repaint-that-only-one-agent-shows-after-a-resize-is-the-agents-own-replay), [#014](lessons.md#014---a-replay-that-follows-output-with-no-client-event-is-the-application-repainting)).
- New `epoch` with lower `sequence` → normal reanchor boundary; verify snapshot and `synced` carry the same anchor.

### Step 4: Controlled verbose capture (when needed)

Quit the Warren GUI first (single-instance lock; daemon & PTYs stay running):

```sh
WARREN_TERMINAL_DIAGNOSTICS=1 \
WARREN_TERMINAL_DIAGNOSTICS_DIR="/tmp/warren-verbose-$(date +%Y%m%d-%H%M%S)" \
/Applications/Warren.app/Contents/MacOS/Warren --terminal-diagnostics
```

Reproduce once, then stop verbose mode (it is intentionally high volume).

---

## 2. Desktop Freeze ("Spinner" / 100% CPU / Deadlock)

### Step 1: Collect process, log, and sample evidence before quitting

```sh
pid=$(pgrep -f '/Applications/Warren.app/Contents/MacOS/Warren$' | head -1)
ps -o pid,etime,%cpu,command -p "$pid"
stat -f '%Sm %z' -t '%H:%M:%S' ~/Library/Logs/Warren/terminal-diagnostics.log
sample "$pid" 2 1 -file /tmp/warren_sample.txt
```

Check known freeze classes:

```sh
# 1. SwiftUI publish-during-view-update loop
/usr/bin/log show --last 5m \
  --predicate 'process == "Warren" AND eventMessage CONTAINS[c] "Publishing changes"' \
  --style compact | wc -l

# 2. AppKit view-lock / Ghostty mutex deadlock
rg 'viewDidMoveToWindow|rebuildIfReady|setSurface|dispatchResize|__ulock_wait|pthread_mutex' /tmp/warren_sample.txt

# 3. os_log / firehose flooding
rg 'zig_os_log_with_type|FIREHOSE_CLIENT_THROTTLED' /tmp/warren_sample.txt
```

- Main thread in `ViewGraphRootValueUpdater.updateGraph` / `AttributeGraph` → synchronous `@Published`/`@State` write or layout preference loop inside a SwiftUI update transaction. Defer one main-actor hop and guard equality.
- Main thread blocked in `__ulock_wait` / `pthread_mutex` inside AppKit view lifecycle (`addSubview` / `_setWindow:` / `deinit`) → lock-order inversion with Ghostty surface or output writer lock. Keep Ghostty calls outside AppKit view locks and wait for output drain shutdown before disposing surfaces.
- Hot thread in `zig_os_log_with_type` → runaway `os_log` producer (see [lesson #002](lessons.md#002---ghostty-open-url-fallback-flooded-os_log-and-pegged-a-core)).

### Step 2: Safe recovery

Quit and relaunch **only** the Warren GUI (`/Applications/Warren.app`). Never stop `warren-ghostline`; restart `warren-headless` only if CLI and `headless.log` confirm a Host-side fault.
