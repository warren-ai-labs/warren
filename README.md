<p align="center">
  <img src="Assets/Brand/warren-app-icon.png" width="128" alt="Warren logo">
</p>

<h1 align="center">Warren</h1>

Warren is a **headless-first workbench that stays running on your machine**. Terminals, Agent conversations, an Inspector, a workspace-scoped editor, and an embedded browser live on one Host (`warren-headless`, running on your Mac or VPS). Run Codex, Claude Code, OpenCode, Pi, Qoder, Antigravity, or a plain shell, then reconnect from macOS Desktop, Web/PWA, or CLI after quitting the app, switching networks, or closing your laptop.

<img src="docs/warren-desktop.png" width="800" alt="Warren desktop: active agent sessions in a Host workspace">

## Highlights

- **Host-owned durable sessions**: `warren-headless` owns Tasks, Projects, Workspaces, Sessions, and Runtimes. Detaching or quitting the client never kills running work; closing a Tab is the explicit command to end a Session.
- **Ghostline v1 terminal runtime**: Detached persistent PTYs with server-side `libghostty-vt` snapshots, `epoch + sequence` recovery anchors, DENB binary framing, and Ghostty (macOS) / xterm.js (Web) fidelity.
- **Agent-native, PTY-first + ACP**: Structured conversation views project Codex, Claude Code, OpenCode, Pi, Qoder, and Antigravity activity alongside raw PTY control, plus native ACP sessions powered by `github.com/abcdlsj/ryn/acp`.
- **Unified Session Feed**: Both macOS Desktop and Web/PWA present a flat, searchable Session Feed with inline status (`Working`, `Waiting`, `Done`, `Failed`), project monograms, and a collapsible `Settled` drawer for stopped sessions and idle worktrees.
- **Inspector, Embedded Editor & Browser**: Native Git Changes/History/Files Inspector (`⌥⌘B`), optional workspace-scoped `code-server` editor (`brew install code-server`), and Host-owned Chromium browser sessions.
- **Local, SSH, and E2E Remote Access**: Connects to the local daemon by default, remote VPS hosts over an embedded Go SSH tunnel (`~/.ssh/config`), or anywhere over E2E-encrypted [Bolthole remote access](docs/remote.md).

## Architecture at a Glance

```text
macOS Desktop / Web (PWA) / CLI
              │
  versioned WebSocket API (v4.0) + DENB frames
              │
       warren-headless Host
       ├── Tasks / Projects / Workspaces (Git worktrees)
       ├── Ghostline v1 detached PTY server
       ├── Agent event journal & ACP holders (ryn/acp)
       └── Warren Browser (embedded Chromium)
```

## Repository Layout

| Path | What it is |
| --- | --- |
| `Sources/Warren/` | macOS desktop app (SwiftUI + AppKit + Ghostty) |
| `Packages/` | Domain, Protocol, ClientCore, Transport, DesignSystem, Desktop, GhosttyAdapter, TerminalRenderer, Observation |
| `Headless/` | Go headless daemon (`warren-headless`) and CLI (`warren`) |
| `Web/` | React + Vite Web/PWA client (embedded in `Web/dist/`) |
| `RelayService/` | Legacy Go Relay control plane |
| `Onboarding/` | Cloudflare Worker site, update service, and download analytics |
| `TitleService/` | Optional session title worker |
| `protocol/` | Shared wire schemas |
| `docs/` | Architecture, decisions, engineering lessons, remote access, operations, and troubleshooting |

## Getting Started

Prerequisites: macOS 13+ (Apple Silicon arm64 for macOS app builds), Xcode / Swift 6, Go 1.25+, Node.js 22+, and [mise](https://mise.jdx.dev).

```sh
mise install
mise run dev            # build and launch macOS app
mise run build:headless # build warren-headless + warren CLI
mise run web:dev        # Vite dev server for Web client
mise run verify         # full verification gate (Go, Swift packages, Web, probes, app build)
```

On first launch, `Warren.app` installs the `warren` CLI to `~/.local/bin` (also available via `Tools > Install CLI`). Back up `~/.warren` before upgrading across protocol/schema versions; Warren fails closed rather than guessing on incompatible state.

### Deep Links

- `warren://terminal?project=Warren&workspace=main` — focuses a Project, Workspace, or Session.
- `warren://settings?section=public-access` — opens a Settings section directly.

## Common Tasks

| Command | Description |
| --- | --- |
| `mise run dev` | Build and run the macOS app |
| `mise run build` | Build the macOS app |
| `mise run test` | Run macOS app unit tests |
| `mise run test:headless` | Run Headless daemon and CLI tests |
| `mise run verify` | Full check suite (Web, Relay, Headless `-race`, Swift packages, probes, app build) |
| `mise run verify:web` | Launch app and verify HTTP + WebSocket auth/roster |
| `mise run web:build` | Build Vite Web client into `Web/dist` |
| `mise run package` | Package release `.app`, `.zip`, `.dmg`, and `.sha256` |

## Scope & License

Warren's primary surface is macOS Desktop (arm64, macOS 13+), with Web/PWA and CLI for remote and headless access. Source code is available under [FSL-1.1-ALv2](LICENSE) (converts to Apache-2.0 two years after each release). Read [SECURITY.md](SECURITY.md) before exposing any Host to a network.

## Documentation

**Core**
- [DESIGN.md](DESIGN.md) — product goals, authority model, invariants, agent views, and UI design
- [GLOSSARY.md](GLOSSARY.md) — shared domain terminology
- [docs/architecture.md](docs/architecture.md) — Headless daemon, Ghostline v1 runtime, env boundaries, recovery, and Agent/ACP replication
- [docs/decisions.md](docs/decisions.md) — durable engineering decisions and measured trade-offs
- [docs/lessons.md](docs/lessons.md) — numbered engineering lessons from production incidents (#001–#022)

**Operations & Troubleshooting**
- [docs/remote.md](docs/remote.md) — E2E-encrypted remote access with Bolthole
- [docs/operations.md](docs/operations.md) — Update Service, download analytics, and cold-start performance governance
- [docs/troubleshooting.md](docs/troubleshooting.md) — terminal rendering and desktop freeze diagnostics runbooks

**Components & Contributing**
- [Headless/README.md](Headless/README.md) · [Web/README.md](Web/README.md) · [RelayService/README.md](RelayService/README.md) · [Onboarding/README.md](Onboarding/README.md) · [protocol/README.md](protocol/README.md) · [Assets/Brand/README.md](Assets/Brand/README.md)
- [CONTRIBUTING.md](CONTRIBUTING.md) · [REVIEW.md](REVIEW.md) · [RELEASE.md](RELEASE.md) · [SECURITY.md](SECURITY.md) · [CHANGELOG.md](CHANGELOG.md)

## Contributors

<a href="https://github.com/abcdlsj" title="abcdlsj">
  <img src="https://github.com/abcdlsj.png?size=96" width="64" alt="abcdlsj avatar">
</a>
<a href="https://github.com/izy1sky" title="izy1sky">
  <img src="https://github.com/izy1sky.png?size=96" width="64" alt="izy1sky avatar">
</a>
