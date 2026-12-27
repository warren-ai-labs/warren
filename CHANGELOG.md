# Changelog

All notable changes to Warren are documented here.

## [Unreleased]

## [0.48.0] - 2026-12-27

This release fixes the `0.47.0` packaged-app launch crash, refreshes the Warren app icon with the slanted metal W across all colorways, and turns Warren into a full standalone terminal workbench. Any local folder can now open directly as a Workspace without a Git repository, external tools and Finder can open paths via `warren open`, `warren://open`, or macOS Services, and three-layer OSC 133 shell integration tracks command history, duration, exit status, prompt jumping, and one-click handoff to an active Agent Session across Desktop, Web, and iOS.

### Fixed
- **Packaged app launch crash (`0.47.0` regression):** replaced SwiftPM's generated `Bundle.module` lookup in `WarrenDesignSystem` (`WarrenTypography` font registration) with a `Contents/Resources`-aware `WarrenDesignSystemResources` resolver that returns `nil` instead of trapping when the original `.build` directory is absent, made `WarrenDesignSystem_WarrenDesignSystem.bundle` required during app packaging, and added a source guard test forbidding `Bundle.module` in production Swift sources.
- **Sidebar session title weight:** kept sidebar session titles at regular weight across every state so CJK PingFang fallback glyphs no longer read as bold next to branch labels.

### Added
- **Standalone directory workspaces:** made `Workspace.projectID` optional and introduced `"directory"` workspaces across Headless, Desktop, Web, and iOS, with a dedicated sidebar directory group and `Session > Open Folder…` (`⌘O`).
- **External path opening & terminal drag-and-drop:** added `workspace.resolvePath` RPC, `warren open [PATH]` CLI (`--new-tab`, `--split`, `--cmd`, `--headless`), `warren://open` and `file://` URL routing, Finder `.command`/folder document types and Services ("New Warren Tab at Folder"), and POSIX-safe single-quoted drag-and-drop of files onto terminals.
- **Three-layer OSC 133 shell command timeline:** added Ghostty prompt jumping (`⌘↑` / `⌘↓`), Host-side streaming OSC 133 / OSC 7 command capture (ring buffer of 50 commands with 64 KB sanitized output tail), `session.commands.list` and `session.commands.output` RPCs, `⌘⇧C` Copy Last Command Output, `⌘⇧H` Command History across Desktop/Web/iOS, `⌘⇧A` Send to Agent, long-command completion alerts, and smart close confirmation while a command is running.

### Changed
- **Slanted metal W brand icons:** restored and redrew the slanted metal W across the default app icon, all five macOS/iOS icon colorways, Web favicons, and Onboarding assets.

### Release notes
- The JSON control protocol remains at 4.0 and the state schema stays at 4; nothing is migrated and there is nothing to back up before upgrading.
- `0.48.0` supersedes `0.47.0`, whose packaged macOS archive trapped on launch when the original build directory was no longer present.

## [0.47.0] - 2026-12-14

This release sharpens typography, program icons, and cross-client agent stream consistency across macOS and the Web UI. Edge-to-edge Simple Icons program glyphs now share the same optical weight as Kubai line icons and agent marks, while noisy or broken small-size marks such as `curl`, `htop`, and `composer` switch to crisp Kubai line icons. Shortcut badges move to system sans-serif so modifier symbols (`⌘⌥⇧⌃↵⏎`) no longer misalign in monospaced fallback fonts, and Markdown inline code keeps CJK characters at full prose size while keeping Latin code compact. Underneath, conversation reading layout is refined, Desktop and iOS share a single agent stream sync policy aligned with Web, and the test suite runs cleanly offscreen without flashing AppKit windows.

### Fixed
- **Program icons & optical sizing:** normalized optical scales across all Simple Icons program glyphs (`0.86` standard, `0.80` dense solid blocks) so running-CLI icons match Kubai `terminal` and agent marks; replaced `curl`, `htop`, `composer`, `homebrew`, `podman`, `raylib`, `flask`, `mysql`, and `postgres` with clean Kubai line icons and eliminated CoreSVG arc-parsing warnings from the bundled SVG set.
- **Shortcut keycap alignment:** switched shortcut badges across macOS (tooltips, `WarrenTypography.shortcut`, conversation decision controls, lead action panels, and key hints) and Web (`.tooltip-shortcut`, `.search-kbd`, `.search-enter`) to system sans-serif so modifier glyphs render cleanly without monospaced fallback drift.
- **Full-size CJK in inline code:** split inline `code` spans by script on macOS (updating `WarrenInlineCodeLayoutManager` to fit pill bounds across mixed font runs) and added a `size-adjust: 90%` `"Warren Inline Mono"` stack with ordered CJK fallback on Web so Chinese/Japanese/Korean characters stay readable at full prose size.
- **Test window hygiene & warnings:** kept AppKit test windows offscreen so test runs no longer flash UI, and cleared remaining Swift compiler warnings.

### Changed
- **Conversation pane typography & layout:** refined prose typography, code block presentation, prompt bubbles, composer controls, and Inspector file layout for long-form reading.
- **Unified agent stream sync:** moved shared Apple (Desktop/iOS) agent stream sync policy into `WarrenTransport`, split `WarrenRemoteApplicationModel` into focused extensions, and aligned the Web client's stream sync contract while pruning dead CSS.
- **Cleaner tests & docs:** replaced brittle source-text matching tests across Web and Desktop and streamlined repository documentation.

### Release notes
- The JSON control protocol remains at 4.0 and the state schema stays at 4; nothing is migrated and there is nothing to back up before upgrading.

## [0.46.1] - 2026-12-12

Every icon the window shows now comes from the Kubai set, and a normal restart no longer pauses the Agent stream. Notification icons such as info and warning used to fall back silently to the system symbol set because their names were missing from the icon catalog; twenty missing mappings are filled in and a new test scans the source so an unmapped icon fails the build instead of quietly rendering the wrong shape. The paused stream was a restart-only bookkeeping bug: a stream with more than 500 events could have its contiguous window reset to zero, after which the gap recovery asked the Host for a page it already had, received an empty page and quarantined the stream. Alongside those two fixes this release trims CPU on the Host's hot paths — terminal output framing, the agent journal and read-only SQLite — and lets the browser sidebar match the Desktop session feed.

### Fixed
- **Notification icons:** notice tones, Markdown alerts, session kinds, settings sections and the command palette all resolve to Kubai glyphs now, and a source-scanning test fails on any direct SF Symbol use.
- **`Agent stream paused` on restart:** a stream with more than 500 events keeps its contiguous window across a restart. Recovery no longer treats the reverse page as a fresh gap, no longer loops on an already-empty page, and a transient disconnect retries with backoff instead of pausing the stream.
- **Quiet quarantine:** a real stream conflict now reports once per stream as a warning instead of repeating an info notice, and a stale Host head silently resets and resubscribes.
- **Update controls:** the update badge and its buttons draw monochrome Kubai outline icons instead of mixing glyph styles.

### Changed
- **Browser sidebar parity:** the web client's sidebar now reads as the same session feed the Desktop shows, grouped by status, and the legacy tree and the mobile inbox are gone.
- **Less work per frame:** the Host's terminal output path copies less per chunk, the CLI's read-only SQLite access is cached, redundant store and reconcile passes are skipped, and the Desktop drops redundant view invalidations and reuses parsed dates.
- **Slimmer codebase:** the dead legacy sidebar, its bands and the unused terminal link parser are removed.

### Release notes
- The JSON control protocol remains at 4.0 and the state schema stays at 4; nothing is migrated and there is nothing to back up before upgrading.
- The ACP client and holder now come from `github.com/abcdlsj/ryn/acp` v0.2.0; behaviour is unchanged for existing sessions.
- Local packaging uses an available Apple Development identity and is not notarised; the build suits internal distribution rather than public release.

## [0.46.0] - 2026-12-10

A release that rebuilds the Desktop around one quiet session feed and gives the
Host's own controls a single visual language. The left sidebar is now a feed of
Sessions grouped by status, with running work, waiting work and finished work in
their own drawers, and a Session no longer jumps to a drawer the moment you look
at something else. Settings is rebuilt as seven pages — Appearance, Terminal,
Launch Commands, AI Titles, Usage, Workspaces and Access — with the navigation
split into what lives on this Mac and what lives on the selected Host. Every
popover in the window (Host picker, web address, notifications, workspace
opening and the window chrome) now comes from one menu implementation, the pane
group shelf is counted in centimetres rather than guessed, and the whole app
draws with the Kubai line icons and a selectable interface font. The right
sidebar returns to being an Inspector: the in-app editor mode and its rendered
Markdown and HTML preview are gone, and a file you pick there opens in the
external editor you configured. Automatic Session titles now ask the model for a
Chinese or English title depending on the conversation, weight the latest
exchange over earlier context, and run at a lower temperature.

### Added

- Read the sidebar as a session feed. Sessions live in status drawers — running,
  waiting for you, and ended — instead of a tree that re-sorts itself, and a
  Session that is still working holds its place while you move around the
  window.
- Navigate Settings in two scopes. The seven pages are grouped into what this
  Mac stores and what the selected Host stores, so "which machine am I editing"
  is answerable at a glance, and the older section identifiers still resolve for
  links that point at Splits, Terminal Runtime, Editors, Notifications, Relay,
  LAN Pairing, Public Access or Remote Access.
- Bring every way another device reaches the Host onto one Access page: the
  serverless relay, an enrolled Relay, the LAN PIN window and the public Web
  route.
- Launch Commands are dragged by a handle and previewed live in a terminal,
  rather than edited blind.
- Pick the interface font (Geist, the system font, or your own) and read the
  whole app in the Kubai line icon set, with 136 applications in the running-app
  icon catalog.
- Rebuild the Usage page around the numbers that matter, and the Settings theme
  cards around what they actually change.

### Changed

- The right sidebar is an Inspector again. The embedded editor mode, the
  in-app editor and the rendered Markdown and HTML preview are removed; the
  Inspector's Changes, History and Files tabs remain, and opening a file hands
  it to the external editor you configured.
- One menu for every popover. The Host picker, the web address, notifications,
  opening a workspace in another app and the window's own controls now share a
  single menu and anchoring implementation, so they open where they point and
  look the same.
- Count the pane group shelf in real units instead of guessed pixels, and give
  the pane-group pill and the Host footer a resting state that stays quiet until
  you reach for them.
- Ask for a title in the conversation's own language. The automatic title
  prompt now separates Chinese from English instructions, marks the latest
  exchange as the primary subject and treats earlier context as reference only,
  and samples at a low temperature so a title stops wandering.

### Fixed

- Keep a cold terminal surface across a pre-mount reconcile. Recovering a Host
  no longer drops the surface it was about to show, so the first frame after a
  reconnect is the terminal you left rather than an empty rectangle.
- Stop a live Session from bouncing into the Working drawer as you navigate.
- Open the same Settings section twice. A deep link to a section that is already
  open now activates it, and a stale change handler no longer overwrites the
  page a newer link asked for.
- Restore the shell overlay on a CLI exit, and keep a freshly created Agent
  Session idle until its first turn actually completes, instead of showing it as
  busy.
- Resolve a CLI icon from inside an `Xcode.app/Contents/Developer` bundle
  prefix, and normalise the optical size of the Pi, OpenCode and Qoder glyphs so
  no icon sits a size off its neighbours.
- Align the light canvas and terminal to `#FCFCFC`, unify the blue tokens and
  button weights, and snap badges, toasts, tab bars, the host picker and the
  empty stage onto the same grid.

### Release notes

- The JSON control protocol remains at 4.0. No method was added or changed
  shape, and this release migrates no state: the state schema stays at 4, an
  existing state file is read as-is, and there is nothing to back up before
  upgrading.
- The visible changes are Desktop interactions. A Session, its transcript and
  its durable history are stored the way they were, and an older Desktop
  continues to talk to a 0.46.0 Host.
- Losing the in-app editor is deliberate: Markdown and HTML files open in the
  external editor configured in Settings › Workspaces › Editors. Their rendered
  preview inside the window is no longer available in this release.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.45.2] - 2026-12-03

A release that keeps a continued or restarted stopped Session retired instead
of letting it come back, and stops the sidebar from reordering its Host
sections when you pick something in another Host. Resuming an Agent
conversation or restarting a stopped shell now marks the ended record
superseded in the same write that creates its successor, so the old stopped Tab
no longer reappears once that successor is closed or ends again; the Host
backfills the lineage for state written before this release, and the Desktop
hides a stopped Tab whose conversation a running Session already owns.
Restarting a shell Session asks the Host to replace the record atomically
through `session.restart`, and falls back to create-then-delete on a Host that
predates it. Selecting a project in another Host keeps the sidebar's Host
sections in the order you configured. The JSON control protocol remains at 4.0:
`session.restart` is additive, and the Session record gains an optional
`supersededBy` that older clients ignore.

### Fixed

- Keep a superseded stopped Session retired. A resume left the ended record
  untouched, so the old stopped Tab came back as soon as its continuation
  ended or was closed, and a restart created a plain Session that left the
  replaced one beside it. Resume and restart now write `supersededBy` on the
  record they replace in the same store write that adds the successor, an ended
  Session that names a successor is no longer kept in the roster, and a
  successor that fails to start clears the marker it wrote. The Host also
  backfills the lineage for state written before this release, so an ancestor
  chain retired earlier cannot reappear.
- Restart a stopped shell Session atomically. Restart went through the ordinary
  create path in the stopped Session's workspace, so the replaced record stayed
  in the roster until something else removed it. It now asks the Host for
  `session.restart`, which launches the same command in the same workspace and
  retires the old record in one write; a Host that does not know the method
  falls back to create followed by a best-effort delete. Restarting a Session
  that was already restarted or continued is refused with the successor named.
- Keep the sidebar's Host sections in order. Selecting a project in another
  Host reordered the sections, because the newly active Host was always moved
  to the front. A Host that is already in the configured list now keeps its
  position, and only a window Host missing from that list is prepended.

### Changed

- List a stopped Tab in the sidebar's workspace group. The group read only the
  active Sessions, so a stopped Tab that the roster keeps was visible in the tab
  bar but counted as nothing in the sidebar. It now reads the same listed set,
  so a workspace with only a stopped Tab still shows it, and a stopped Tab a
  running Session already continues stays hidden.

### Release notes

- The JSON control protocol remains at 4.0. `session.restart` is the only new
  method, nothing existing changed shape, and an older Host answers it with an
  unknown-method error that the Desktop turns into create-then-delete.
- The persisted Session record gains an optional `supersededBy`. The field is
  additive, older clients ignore it, and the state schema stays at 4 with no
  migration step: an existing state file is read as-is and backfilled in place.
- A stopped record that this release retires stops appearing as a Tab. Its
  transcript and durable history are untouched, and no Session data is deleted.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.45.1] - 2026-12-01

A release that makes the update control do what its click promises, opens
Markdown and HTML in the Embedded Editor as rendered pages, and stops a Host
from mistaking a passive subscriber for someone who can answer the terminal.
Clicking the update disc now downloads the release in the background and turns
into a restart action once it is staged, and only that second click shows the
installing overlay; the disc keeps its arrow, and a turning ring replaces it
while the download runs. `.md`, `.html` and `.htm` files open in preview and
toggle back to source with `⇧⌘V`. Terminal queries are answered by the Host
unless a focused peer is receiving the bytes and can reply itself, so a TUI
that asks about a mode no longer waits for an answer that never comes. The JSON
control protocol remains at 4.0: no method was added or changed, and this
release migrates no state.

### Fixed

- Download on click, then offer a restart. The update indicator appeared only
  when the download was already staged, so the first click fell through to the
  installing overlay and the app looked busy before it had fetched anything. The
  indicator now appears as soon as a release is found; clicking it downloads in
  the background with a quiet, non-clickable state; once the release is staged
  the indicator becomes a restart action, and only that click shows the
  installing overlay.
- Show the arrow inside the update disc. The halo behind the glyph draws a solid
  core in the same tint, so it filled the cut-out arrow and left a plain blue
  dot. The glyph is painted in its own colour, and downloading uses the accent
  arrow inside a turning ring instead of a static mark.
- Answer terminal queries unless a focused peer receives them. The Host skipped
  its own query responder whenever any peer was attached, but a passive or
  unfocused subscriber cannot write input back to the PTY, and a newly
  subscribing peer receives only the post-checkpoint snapshot instead of the
  catch-up bytes. Such a session answered nothing, so a TUI waiting for a
  DECRQM or OSC reply timed out and disabled the feature it asked about. The
  Host now answers unless the peer receiving these bytes already holds the
  focused control lease.
- Open editor files through a payload URL. The file URI was assembled by string
  concatenation, so a path with characters that need percent-encoding, or a
  remote authority carrying a port, produced a URI the editor could not resolve.
  The URI is now built with `URLComponents` and passed in the open payload.
- Preview Markdown and HTML automatically. The Embedded Editor installed no
  association for either format, so a `.md` or `.html` file opened as source.
  The managed profile now associates `.md` with VS Code's built-in Markdown
  preview and `.html`/`.htm` with a small bundled Warren preview extension, and
  `⇧⌘V` or the sidebar control toggles back to source. The extension is written
  into the managed extensions directory during `prepare`, so preview works
  offline, and an association a user already made is kept.
- Drop the mark from the empty worktree stage. The panel showed a terminal icon
  above "No sessions here yet"; the icon is gone and the title reads "No
  sessions here", so the empty state points at the tab bar instead of repeating
  a glyph the window already carries.

### Release notes

- The JSON control protocol remains at 4.0, no method was added or changed, and
  this release migrates no state.
- Nothing persisted changes shape.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.45.0] - 2026-11-26

A release that fixes what a terminal draws while a program is halfway through a
repaint, and what it answers when a TUI asks whether a mode is already on. A
synchronized-output block is now tracked as a state that survives a chunk
boundary, so a `ESC[?2026h` or `ESC[?2026l` split across two payloads is no
longer missed, and a block counts as stalled only after it has been silent, not
because a whole-block repaint takes longer than the old window; ordinary 10–20
KB frames no longer present half-painted grids. The Host answers a DECRQM query
for a private mode as reset unless the mode defaults to set, so a TUI that turns
synchronized output on is not told the terminal already had it on and stops
using it for the rest of the session. The Desktop also recognises the `kip` CLI:
it draws Kip's mark, including when bun launches it as `bun …/kip-cli.js`, and a
shell Session running Kip is titled Kip instead of after the shell. The JSON
control protocol remains at 4.0: no method was added or changed, and this
release migrates no state.

### Added

- Recognise Kip. The Desktop's program marks gain Kip, so `kip` and `kip-cli`
  resolve to its icon, including when a bundled launcher hides it behind bun as
  `bun …/kip-cli.js`. A Session started as a shell and running Kip is titled
  `Kip` rather than after the shell, and a title the conversation earned still
  outranks it.

### Fixed

- Track synchronized output across chunk boundaries. The scan looked for
  `ESC[?2026h` and `ESC[?2026l` only within one payload, so a sequence split
  across two chunks of the same frame was never seen: a missed open drew a frame
  early, and a missed close left the writer waiting for a block that had already
  ended. The last seven bytes of a payload are now carried into the next one and
  the block is a boolean, so a nested open no longer counts up and a close always
  ends it.
- Treat a silent synchronized block as stalled, not a slow one. The old window
  was measured from the block's first byte, so a whole-block repaint of 10–20 KB
  that drains in about 70 ms was declared stalled while it was still arriving,
  and the pane presented a half-painted grid. A block now counts as stalled only
  after 250 ms without a byte (2 s in total), and chunks that belong to an open
  block drain back to back, so the block closes sooner instead of waiting the
  yield quantum between slices.
- Answer DECRQM for a private mode as reset by default. The Host answered that
  every queried mode was already set, which told Bubble Tea v2 and Ultraviolet
  TUIs that synchronized output (mode 2026) was on before they turned it on, so
  they disabled it for the lifetime of the session. A recognised mode now
  reports reset, except modes that do default to set: 7 (auto-wrap) and 25
  (cursor visible). The replies come from ghostline v1.6.2, which is now a
  tagged dependency rather than a local module override.

### Release notes

- The JSON control protocol remains at 4.0, no method was added or changed, and
  this release migrates no state.
- `v0.44.1` was tagged but no build was published, and its terminal change (a
  viewport-size request suppression) was reverted before this release: the
  reflow it was meant to stop came from the stall window above, not from
  repeating the request. 0.45.0 is the first published build with the fixes that
  replaced it, so its notes cover everything since 0.44.0.
- The Host now depends on the tagged `github.com/abcdlsj/ghostline` v1.6.2, so a
  fresh checkout and the Linux build resolve it from the Go module proxy; the
  local module override is gone.
- Nothing persisted changes shape.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.44.0] - 2026-11-22

A release that gives the Embedded Editor its own mode in the right sidebar,
brings the Web client a light appearance and a broad polish pass, and fixes the
interaction details that got in the way on Desktop and iPhone. The right
sidebar keeps the Inspector's Changes, History and Files tabs, and the
Embedded Editor now opens from a trailing control beside the external IDE icon;
in Editor mode its header carries a switch back to the Inspector and a close
button that closes the sidebar and clears the Workspace's editor marker. The
Web client gains an Appearance setting (System, Light or Dark) that applies
before the first paint and carries through the terminal palette, the search
decorations and the diff highlighter, and its phone layout gains jump to
latest, control requests from the composer, roving focus on option groups, and
overlays that lift above the keyboard. The Desktop stops letting a background
shortcut, a blocking dialog or an Inspector field fight the terminal for the
keyboard, and its Conversation reading surface is reset on a calmer type scale.
Terminals on macOS 13 get ⌘C and ⌘V back while an input method is active, and a
remapped modifier no longer leaks a phantom right-side modifier into Ghostty.
The JSON control protocol remains at 4.0: no method was added or changed, and
this release migrates no state.

### Added

- Open the Embedded Editor as its own right-sidebar mode. The Inspector's three
  tabs stay grouped on the leading side of the header, and a trailing control
  beside the external IDE icon switches the sidebar into Editor mode instead of
  adding a fourth tab beside Changes, History and Files. Editor mode has its own
  minimal header with a switch back to the Inspector, the external IDE control
  and a close button; closing the Editor closes the right sidebar and clears the
  Workspace's editor marker, while switching back to the Inspector keeps the
  editor running. The tab bar keeps one right-sidebar toggle, and `DESIGN.md`'s
  Inspector section now describes the two modes.
- Choose an appearance in the Web client. Settings gains Appearance with
  System, Light and Dark, remembered per browser. The choice is applied by an
  inline script before the first paint, so a light reader never sees a dark
  flash, and it follows through to the terminal's light ember-paper palette,
  its search highlights, the diff highlighter, the browser theme colour and the
  light-theme contrast of the conversation surface.
- Pick the Workspace in the Web session sheet. The sheet that starts a Session
  now names its target and can change it, and choosing a preset from a
  Workspace's own menu starts the Session in that Workspace rather than the one
  that happened to be active.

### Changed

- Focus belongs to one surface at a time on the Desktop. A blocking dialog, an
  update overlay, the command palette, a menu and the Inspector's own fields now
  each take the keyboard and make the terminal relinquish it, and the global
  shortcuts that a modal owns are ignored while it is up. The commit box and the
  pull-request composer report focus to the Inspector, so the terminal stops
  wearing focused chrome underneath a field that is being typed into, and the
  commit box says whether it stages and commits every file or only the staged
  ones. Plain Return inserts a newline in the commit message and ⌘Return
  commits, the branch refresh moved onto the branch card, and a collapsed
  sidebar no longer keeps its width in the window's minimum.
- Read the Conversation on its own scale. The answer is set at 14/21 with
  headings, lists, tables and code aligned to that grid, each turn carries its
  own footer row, and the pending panels stack as separate cards over the
  composer instead of sharing one box. Disclosure chevrons keep a fixed leading
  slot so the work trail and thought share one vertical axis, and every column
  of a short table stays flexible so it lines up with full-width code and cards.
- Polish the Web client's phone and desktop surfaces. The Agent view gains a
  Jump to latest button when the reader is away from the bottom, a view-only
  composer says so and takes control on tap, single-choice option groups use a
  radio role with roving arrow keys, and tooltips name their shortcuts. The file
  diff keeps its header while the code scrolls, follows the appearance for its
  syntax theme, and uses arrow keys between its Diff and File tabs; the Inbox,
  search and PWA badge also count a program's own status mark, not only an
  Agent's. The soft keyboard's inset is published on `:root` so dialogs, sheets,
  the search panel and the Git panel lift above it, and a negative viewport
  offset from iOS rubber-band overscroll no longer invents a phantom inset.
- Keep the iPhone readable and reachable. Status colours now come from one table,
  the composer keeps `+` leading and Send trailing at every text size with the
  middle chips scrolling instead of pushing them off-screen, a single-line draft
  is never clipped by its own fade, and the diff header stays pinned above
  horizontally scrolled code. The Inbox names its filters with a status dot and
  count, the pairing scanner centres its reticle between the labels, and the
  terminal opens only explicit `http` or `https` links.
- Keep the embedded editor's own controls mounted. The code-server sidebar
  controls are re-injected when the action bar re-renders, from startup
  hydration, a sash narrowing or a resize, instead of disappearing until the
  editor is reopened; the whole workbench is watched only until the sidebar and
  its header attach. Markdown preview detection falls back to the editor's
  `data-uri` when the status bar has not mounted `status.editor.mode`, so an
  extensionless or untitled Markdown document still offers the preview.

### Fixed

- Restore ⌘C and ⌘V in terminals on macOS 13. When an input method was active,
  `NSEvent.characters(byApplyingModifiers: [])` could return nothing, and the
  command chord reached Ghostty without the unshifted codepoint its keybind
  matching needs, so copying and pasting in a terminal did nothing. The
  unshifted codepoint is now read from the active keyboard layout before the
  lookup falls back, and an unbound command chord no longer emits literal text
  into the PTY.
- Stop leaking right-side modifier bits. A right-side or remapped modifier
  (Caps Lock mapped to Right Control, for example) kept its device-dependent
  bit after `.control` or `.command` was stripped for `consumed_mods`, so
  Ghostty saw a modifier the person was not holding. Each right-side bit is now
  gated on its aggregate logical flag.
- Stop flashing the Welcome screen while a relay token rotates. An
  `unauthorized` socket now shows a reconnecting state and waits for the
  refresh to fail before it reports the error and drops the client back to the
  welcome chrome.

### Release notes

- The JSON control protocol remains at 4.0, no method was added or changed, and
  this release migrates no state.
- Nothing persisted on the Host changes shape. The Web client stores its
  appearance under a new `warren.theme` key in the browser's local storage; a
  browser that never opened Settings keeps following the system appearance, as
  before.
- The right-sidebar change is a Desktop interaction change only: the Inspector's
  tabs, their methods and the Workspace editor marker are the same, and a
  session that had the editor open still has it running when the Inspector is
  shown.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.43.0] - 2026-11-21

A release that adds a free hosted model for session titles, lets Antigravity
sessions take the name `agy` gave them, and removes the work that made long
sessions and large Workspaces slower than they need to be. Settings → AI titles
now offers a Provider choice: Cloudflare Free, the hosted Warren title service,
or the custom OpenAI-compatible API that used to be the only option. The free
provider needs no key and no configuration beyond switching titles on; it sends
the first exchange to `title.warrenai.xyz` and keeps a per-device daily quota,
and a Session keeps the title it already has when the quota or the network says
no. The Host also reads the name `agy` stores for its own conversation and
prefers it over its own title request, and a shell that already runs `agy` in a
relocated home now becomes an Agent instead of staying a plain terminal. The
desktop app, the Host and the web client stop retaining, blocking and
invalidating on their hot paths: the terminal no longer records every byte for
a snapshot production never reads, split drags commit once instead of per
pixel, the git panel and file diffs run their queries in parallel, and the web
client keeps its memo boundaries and its diff worker pool. The JSON control
protocol remains at 4.0: no method was added or changed, and this release
migrates no state.

### Added

- Choose the free hosted title provider. Settings → AI titles gains a Provider
  choice between Cloudflare Free, the hosted Warren title service, and Custom
  API, the OpenAI-compatible endpoint that was the only option before. The free
  provider needs no key: the Host writes one random device ID into its settings
  and sends it only so the service can count that device's daily quota. It
  sends the first exchange when a Session starts, and recent text when a title
  is regenerated; conversations and generated titles are never logged or
  stored, and the service keeps salted hashes with daily counters. Titles stay
  best effort: a device's 50 a day, an address's 300 a day or the shared pool's
  2,500 a day can refuse a request, and the Session then keeps the title it
  already had rather than waiting on one. Test Connection checks the service is
  reachable without saving anything.
- Title Antigravity sessions from `agy`'s own name. `agy` names its
  conversations and stores the name in `conversation_summaries.title`, and the
  Host now reads that row for the bound conversation and prefers it over its
  own title request, the way a Codex thread name or a Claude `ai-title` event is
  already preferred. The summaries database has a live writer, so it is opened
  read-only with a one second busy timeout, and a conversation `agy` has not
  named yet keeps Warren's own title request as its fallback.

### Changed

- Stop the desktop app retaining and re-deriving on its hot paths. The terminal
  ANSI text and style recorder is now opt-in for `TerminalProbe` and tests, so a
  production surface no longer keeps a growing copy of a Session's lifetime
  output beside Ghostty, or parses the same bytes twice; the
  synchronized-output scan reads the payload in place instead of copying it to
  a heap array per frame. Dragging the editor split or a pane divider now holds
  the ratio locally and commits it once on release, so the layout tracks at
  frame rate instead of spamming an `@AppStorage` write or a pane-group RPC and
  its conflict reload per pixel. External IDE options and their normalized
  icons are resolved once per install rather than on every Workspace switch,
  the desktop event store asks SQLite for count, minimum, maximum and
  contiguity instead of loading every event to find them, and conversation Lead
  derivation and inline markdown styling are cached per feed revision, with
  streaming text taking a bounded path.
- Bound and parallelize the Host's hot paths. The git panel runs its independent
  reads in parallel and releases the mutation lock as soon as `fetch` finishes
  instead of holding it through status, log, branch and pull-request lookups;
  `git status` and file diffs run their git reads concurrently and skip numstat
  for a side that has no changes; the output ring is a fixed circular buffer
  with append and byte accounting that no longer rescans or shifts frames; the
  in-memory canonical event cache keeps the newest 2,000 events plus every
  `interaction.*` event; usage queries take a read lock and skip the attribution
  resolver for an event that carries no usage; and on macOS one `lsof` call
  resolves every process's working directory instead of walking the worktree
  and then one subprocess per pid. The program-status scanner reuses its buffer
  while still refusing to grow on a malformed sequence.
- Keep the web client's memo boundaries and its worker pool. Sidebar, TopBar and
  the new-session callback are stable, so terminal output and Agent batches stop
  re-rendering navigation and the Agent toggle; the diff worker pool stays
  mounted while a diff loads or fails instead of being torn down and rebuilt;
  momentum scrolling is frame-rate independent and measures the row height once
  per gesture; and the keyboard inset now adjusts when the keyboard shrinks as
  well as when it grows.

### Fixed

- Turn a shell running `agy` in a relocated home into an Agent. A Session
  created as `shell` can still hold an Agent when the CLI is started inside it,
  but the Host only learned engine homes it had already seen, so a `--gemini_dir`
  it had not met kept the Session a plain terminal. The Host now reads the
  engine home from the running process, installs its bind hook there, and
  resolves the transcript from the binding's own home rather than only from
  `~/.gemini`.
- Split a streaming answer that contains code. Streaming markdown stopped
  splitting at the first `<` or link definition anywhere in the text, so an
  answer with an HTML, JSX, XML or C++ snippet inside a fenced block fell back
  to one block and re-rendered the whole answer on every token. The check now
  applies only outside a fence.
- Leave browser find alone in Agent and diff views. A `⌘F` or `Ctrl+F` while the
  Agent conversation or a file diff was showing now opens the browser's own
  find, instead of swallowing the shortcut for terminal search.
- Precache the Agent markdown module. The service worker's shell list was
  missing `assets/agent-markdown.js`, so an offline launch could miss the module
  the conversation needs.
- Recompute a message's overflow flag when its fold changes. The flag was only
  recomputed by a resize observer, so a long prompt that was expanded or
  collapsed could keep its old fade and scroll state.

### Release notes

- The JSON control protocol remains at 4.0, no method was added or changed, and
  this release migrates no state. The provider rides on the existing settings
  read and update and on `settings.testOpenAI`, as a new `titleProvider`
  parameter; a Host that predates this release ignores that parameter, keeps
  using the custom endpoint, and reports no provider, so a client keeps the
  previous AI-titles page.
- Two optional keys are new in the Host's settings: `titleProvider` and
  `titleDeviceID`. An existing Host writes neither until the provider is chosen
  or the free provider is first used, and an empty provider keeps the custom
  OpenAI endpoint for a Host that already had one. Nothing persisted changes
  shape.
- A title request never blocks a Session, and the free provider cannot hold one
  up: a rate limit, an exhausted quota or an unreachable service leaves the
  existing title in place, exactly as an unreachable custom endpoint did.
- The hosted title service is deployed on its own from `TitleService/` (a
  Cloudflare Worker with a D1 quota database) and is not packaged into
  `Warren.app`; the app knows only the endpoint.
- The Linux build no longer uploads a workflow artifact on every push. A
  published release attaches `warren-headless-linux-amd64.tar.gz` to the GitHub
  Release, the job can be re-run for a tag without republishing, and its
  checksum file names the tarball instead of the runner's absolute path.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.42.1] - 2026-11-19

A Desktop patch that lets a handoff brief be copied instead of delivered, and
keeps a shell-bound Agent named after a rebind. The Handoff page now offers Copy
as Markdown beside the two ways of writing the brief, so the text can go into a
Session the person starts themselves: it uses the mode the page has selected and
creates no Session. The Host releases the first message's one-shot naming claim
wherever it clears a Session's name, so a rebind no longer leaves a Host with no
title model reading `Shell` for the rest of the conversation, and a shell-bound
Agent no longer takes the launch's own `Shell` default as its name. The JSON
control protocol remains at 4.0, no method was added or changed, and this
release migrates no state.

### Added

- Copy a handoff brief as Markdown. The Handoff page now offers Copy as
  Markdown beside the two ways of writing the brief, so a person can paste
  the text into a Session they start themselves instead of having Warren
  create and fill one. It uses the mode the page has selected and requests no
  new Session. Agent mode asks the source Agent for its turn as the delivered
  brief does, so the row is offered only where that Agent can still take one.

### Fixed

- Keep the first-message fallback naming a Session after its Agent rebinds. A
  provider rebind clears the Session's name, but the fallback's one-shot claim
  was not released with it, so a Host with no title model left a shell-bound
  Agent reading as `Shell` for the rest of its life. The claim is now released
  wherever the projection and the name are reset.
- Stop a shell-bound Agent from taking the launch's `Shell` default as its own
  name. The Host fixed that title when it launched the shell, so it names the
  launch, not the Agent: the row reads the Agent's name instead, and the name
  the conversation earned still outranks both.

### Release notes

- The JSON control protocol remains at 4.0, no method was added or changed, and
  this release migrates no state. `session.handoff.brief` is the one method the
  copy uses, so a Host that predates 0.42.0 reports the error instead of
  returning text; nothing else is affected.
- Nothing persisted changes shape. Copying a brief reads the same method a
  handoff does and writes nothing; the naming fix only changes when the Host
  releases a claim it already kept in memory.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.42.0] - 2026-11-18

A release that lets a long Agent Session start a fresh one from a brief. The
`+` menu gains a Handoff row for an Agent Session, with a countdown of the
prompt cache that Session still has. Its page chooses who writes the brief (the
source Agent, cheap while its cache is warm and a full read once it is cold, or
Warren extracting it from the recorded conversation with no model call) and the
Agent to continue in. The new Session opens at once, and the brief lands in its
input for the person to send. The Host answers three methods for it:
`session.handoff.status`, `session.handoff.brief` and `session.draft`. A quit
now ends the embedded editor's server instead of leaving it to launchd, and the
next launch sweeps what an earlier run left behind. The JSON control protocol
remains at 4.0, since the three methods are additions and no existing method
changed, and this release migrates no state.

### Added

- Hand off an Agent Session from the `+` menu. A long Session carries decisions
  and context that a new one cannot see, and retyping them is what people skip.
  The menu now offers Handoff for an Agent Session with how much of its prompt
  cache is left beside it, redrawn each second while the menu is open. The page
  picks the brief and the Agent to continue in; a target that supports both
  interfaces offers Terminal and Chat on hover, as the preset rows do. The new
  Session is created at once rather than after the brief, so the Tab appears
  immediately, and the brief arrives in its input without being sent, which
  leaves the person the last look before it goes.
- Report what a handoff would start from.
  `session.handoff.status` answers the source Session's provider and model, when
  it last took a model response, the cache lifetime to count that against, the
  input tokens of that last call, and whether the Agent can take a turn now.
  The Host does not see the provider's cache, so the lifetime is the documented
  one (Claude five minutes, OpenAI the lower end of its range) and is flagged as
  an estimate where no value is documented, such as Gemini's implicit cache. An
  Agent that is working, blocked, exited or waiting on an approval is reported
  as unable to answer.
- Write the brief from either side. `session.handoff.brief` takes a mode. In
  extract mode the Host assembles it from the recorded conversation with no
  model call: the person's messages verbatim within a character budget that
  keeps the newest, the files edit and write tools changed named relative to
  the Workspace, and the Agent's last reply. In agent mode the source Agent
  answers a fixed section prompt in a turn of its own, bounded at five minutes,
  and its reply becomes the brief. Both are appended with what Git can report
  about the Workspace (path, branch, ahead and behind, uncommitted changes) and
  a pointer to the earlier conversation, so the new Agent does not take those
  facts from recollection or read the whole transcript to find them.
- Type the brief into a new terminal Agent. `session.draft` writes text into a
  terminal Agent's input without submitting it. A Session that has just started
  has not drawn its prompt yet, so the Host waits for output that has stopped
  changing, no earlier than two seconds and no later than forty-five, and types
  only then; a Session with no terminal, such as a Chat, is refused rather than
  silently skipped.

### Changed

- Create and select a Session through one path. Creating a Session ran inside
  one long block, so nothing else could start one alongside it. It is now split
  into a guard the caller holds and a create-and-select step, which lets a
  handoff start the new Session and ask for the brief at the same time, and
  keeps the existing rule that one Workspace never runs two creations at once.

### Fixed

- Name the files pi edits in a brief. pi reports an edited file only in its
  tool input, so a brief extracted from a pi Session named no changed files at
  all. The path is now read from the tool input when a provider reports no file
  list, and files inside the Workspace are named relative to it the way Git
  status names them.
- Fit the cache label on the `+` menu row. The row carries a short label, so a
  warm cache reads without being clipped by the row's trailing chevron.
- End the editor server instead of leaving it to launchd. Closing the last
  window terminates the app before SwiftUI reaches the editor model's `stop()`,
  so the code-server the model launched was reparented to launchd and outlived
  Warren; nothing collected those, and they had accumulated one per quit, each
  holding a loopback port and a process group. A quit now ends the servers this
  process launched from `applicationWillTerminate`, matched on parent pid, and
  forwards SIGTERM and SIGINT to `NSApp.terminate` with a two second backstop,
  which is the path the install and run scripts fall back to. A launch still
  sweeps what earlier runs left: the sweep starts in the model's init and
  settles before any server is launched, only servers reparented to launchd are
  signalled, and session sockets are recognised by their file type rather than
  their name, since a path past the kernel's 104 byte limit loses its `.sock`
  suffix, then removed when no surviving command names them.

### Release notes

- The JSON control protocol remains at 4.0: three methods were added and none
  changed, and this release migrates no state. A Host that predates them
  answers them as unknown, so the Handoff row shows no cache and a handoff
  reports the error instead of a brief; the Session itself is unaffected.
- Nothing persisted changes shape. A handoff reads the journal and types into a
  live terminal; no Session record, binding or projection gains a field.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.41.0] - 2026-11-17

A release that finds the Agent a Session is actually running. A launcher may
give every provider a directory of its own and state it in the session's
environment as `WARREN_AGENT_HOME`, and the Host could not see it: a session in
its own claude `config_dir`, `codex_home` or agy `gemini_dir` bound nothing, so
its Agent view stayed empty. The hook now carries that directory into the
binding, the Host installs its hook there, and the directory lookups try the
homes the Host has learned in the order it learned them. A title request that
fails now falls back to the person's first message, a stopped Session without a
Tab leaves the sidebar with it, and a folded sidebar row keeps only the dots it
was already drawing. The JSON control protocol remains at 4.0, no method was
added or changed, and this release migrates no state.

### Added

- Learn an engine home a launcher states, and bind there. The Host covers the
  engine's shared home when it installs its hooks at startup, but a launcher
  that gives every provider a directory of its own states that in the session's
  environment, and the Host could not see it, so such a session bound nothing
  and its Agent view stayed empty. The hook now records the directory in the
  binding and the Host installs its hook there, which makes the next session in
  that directory bind exactly. Before the first hook fires the running engine is
  asked instead: agy names its directory on the command line, which both
  platforms expose. macOS does not hand another process's environment to a
  reader, so a launcher's variable is learnable there only through the hook the
  engine runs. Nothing in this path knows which launcher created the session:
  one variable, one hook, and the engine's own layout.
- Try the directories the Host knows, in the order it learned them. A session
  with no binding yet was matched only against the engine's default home, or the
  running engine was inspected, so a directory another session had already
  reported stayed invisible until something re-read it and a new session in a
  known directory stayed unbound for a poll. The Host now keeps the homes it
  knows per provider, its own first and then each one a session reported, and
  tries them in that order before looking at processes. Learning appends to the
  order, so it happens once per directory. It also fixes what a reported
  directory holds for agy: it is the `gemini_dir`, and the conversations live in
  the product directory under it, whose name differs between the CLI and the
  desktop build.

### Changed

- Find the engine by name instead of walking the workspace. Learning a home ran
  the workspace-wide process scan, which on macOS walks the whole tree with
  `lsof` every time; once the binding was missing, that was every few seconds in
  a large checkout. One pass of the process table now names the engines, and
  only those processes have their cwd resolved.
- Keep only the dots on a folded sidebar row. A folded Project, Task or
  Workspace row drew one dot per Session with a state and then the number of
  Sessions; the number was a second thing to read on a row whose job is only to
  say something is hidden here, and it sat between the dots and the fold
  chevron. The dots stay, drawn inside the row's trailing rail beside the
  chevron, with the "+" slot arriving on their left on hover, which is where a
  folded Workspace row already put them.

### Fixed

- Name a Session from its first message when the title request fails. A
  configured title endpoint that could not answer (an unreachable host, a
  handshake that timed out, a response the validator rejected) left the Session
  reading as the name the Host gave its kind for the life of the conversation,
  because the first-message fallback only ran when no endpoint was configured at
  all. The failure path now writes the same label the unconfigured Host writes,
  through the same guards: a manual rename is never replaced, a provider name
  that lands afterwards still wins, and a conversation that was rebound or
  cleared is not labelled from the old one.
- Never let a guess take a conversation another Session holds. Looking a
  directory up by workspace and time is a guess, and the Host already refused
  such a guess when another running session held the file, but that rule only
  guarded the fallback finder, so the new directory lookups could bind two
  sessions to one conversation and then persist it. Every workspace-time result
  now answers to the same rule through one helper, and a session without a hook
  waits for its own hook instead of sharing another's conversation. The lookups
  also tighten what they may touch: the CLI reads its own product directory even
  when it shares a `gemini_dir` with the desktop build, a hook is installed only
  in a directory the engine already made, a path that cannot go into the
  binding's JSON is left out rather than escaped into a different path, the
  learned list is bounded, and the directory search runs on its own cadence
  instead of every reconcile tick.
- Drop a stopped Session's sidebar row with its Tab. The sidebar listed every
  ended Session while the Tab list and the click path kept only the ones the
  Host still has a Tab for. After a Resume the old record lost its Tab but kept
  its row: quiet, and inert, because the row's open was refused. The same dead
  row appeared for any Session closed in a Workspace that still had a live one.
  The tree now lists exactly what can be opened: every active Session, and the
  stopped ones whose Tab the projection was built with.

### Release notes

- The JSON control protocol remains at 4.0, no method was added or changed, and
  this release migrates no state. The engine home is an added field in the Host's
  own binding file, which the Host rewrites; no persisted Session shape changed.
- A session in a directory the Host has learned binds from its next hook. A
  session that never bound needs no migration, and no Agent conversation is
  rewritten.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.40.0] - 2026-11-16

A release that lets the program inside a terminal say what it is doing, and
lets an Agent name itself. Any program can report its state over OSC 7501, and
the Host now parses that protocol on every Session's output path and answers
its feature query, so the Desktop, iOS and the Web all draw a program's state
through the one activity mark beside a Session's name. A program that reports
a title names the Session it runs in, and a Host with no title model
configured names a Session from the person's first message instead of leaving
it at its directory. The sidebar's Host foot becomes one line at rest, and the
onboarding page drops the film that no longer matches the app. The JSON
control protocol remains at 4.0, no method was added or changed, and this
release migrates no state.

### Added

- Read program status from terminal output on the Host. Any program can say
  what it is doing (idle, working, done, blocked, error) over OSC 7501, and the
  Host now implements the spec's pair grammar, base64 free text, id tree and
  hard limits, keeps one record set per terminal, and answers the feature
  query a program waits for before it reports. It runs on the output path for
  every Session, attached or not, so a program's state is already known when a
  client attaches later, and no client parses the escape sequence. A
  malformed report is discarded whole: an unknown state never degrades into
  idle, and decoded free text is refused when it carries a control character,
  so a record can never act as markup or as a terminal command.
- Draw a program's state through the one activity mark. A program status rides
  the roster snapshot and the dedicated metadata delta beside the OSC 133
  state, so a program that reports on every progress tick does not re-send the
  Session entity, and an omitted status means the records were cleared. The
  Desktop, iOS and the Web resolve it against the same mark table an Agent's
  status uses instead of a second mark type, so there is one ladder, one
  palette and one trailing dot per row: working animates, blocked takes the
  attention hue split by kind (permission reads as approval, question as
  input, anything else as unnamed), error reads as failed, and idle draws
  nothing. An Agent status still outranks a program status, because it is the
  richer fact about the same process, and a program that never binds an Agent
  still gets a mark. done draws the finished mark and keeps drawing until a
  new report replaces it, since a report carries no record of having been
  read; the program's own message leads the row's second line.
- Name an Agent by its own program title. The protocol makes the root record's
  label the window title, so a program that names itself now ranks above the
  name Warren generated for the Session and below the user's own rename: the
  custom title first, then the program's title, then the Host's title. Only an
  Agent takes it (a shell is named by where it is, so a program reporting plan
  does not rename the Session it runs in), and only the root record counts,
  because a child record's label names one thing the program is doing rather
  than the program. The Host carries the title beside the summary, which stays
  the most urgent record, and Transport, the Desktop, iOS and the Web all read
  it from there.
- Name a Session from the person's first message when no title model is
  configured. A Host with no title model left every Agent Session named by its
  directory for the whole conversation; it now keeps the first thing the
  person wrote, stripped of the scaffolding around it (provider context
  blocks, front matter, a pasted code block or JSON body, a leading slash
  command, a list marker, inline markup), and writes no name when nothing
  readable is left. The fallback runs on the lifecycle tick, after the
  provider's own name has had its chance and only while no title model is
  configured, so nothing above it in the chain is displaced. It writes one
  name per conversation and records it as the Host's own, so a provider name
  that lands later still replaces it while a manual rename never does. A
  provider that names its own conversations but stays silent now falls back to
  the same label instead of issuing a request it has no endpoint for.

### Changed

- Make the sidebar's Host foot one line at rest. The foot kept a 34pt tile row
  open beside its count, so a rest-state foot was a label after a row of empty
  squares. At rest it is the count alone, on the rows' own inset; under the
  pointer the tiles fan in ahead of it, each with its letter and its
  reachability, and the label follows them so the pointer never sits on the
  name it is reading out. At rest the tiles overlap to 7pt, so they stay plain
  swatches until the pointer fans them, and the label reads "2 more hosts"
  instead of "Other hosts" beside the same count. The label names what the foot
  can switch to, so the window's own Host is visibly uncounted: a window on one
  of two saved Hosts reads "1 more host", where naming the whole set read "2
  hosts" beside a single tile.
- Drop the initial tile from the sidebar's header. The lettered tile sat in
  front of the Host name while the row under it already spelled out the
  connection, so the header read twice; the name and its subtitle now take the
  full width, and the tile stays on the collapsed rail and the foot's stack.
- Retire the onboarding film and refresh the screenshots. The film was
  recorded against the two-Host sidebar and no longer matched the Desktop, so
  the page and the README keep the terminal demo as the only demo in that
  section; the screenshots now show a real single-Host session, and their alt
  text describes what each one shows.
- Remove the em dashes from the English prose across the documentation.

### Fixed

- Answer the program status query before the batch's other replies. A program
  that asks for its device attributes in the same write stops listening for
  the feature answer once they arrive, and `pi` does exactly that, so an
  answer that followed the device report was dropped and `pi` never enabled
  OSC 7501. Answering first makes an unattached Session, where the Host's own
  responder answers the device report, behave like an attached one, where the
  client's emulator does. The scanner also stops copying every output batch:
  an ordinary 32 KiB batch went from 10.9µs and a 41 KiB allocation to 1.1µs
  and none.
- Advance the roster revision when a program's status changes, so a client
  reads the change as a new snapshot instead of a repeat of the last one.
- Keep the shell's own inference beside the program's report in a Desktop row.
  The row takes the louder of the program report and the shell's OSC 133
  inference, and the Tab keeps following the row.
- Centre the Host tiles that carry no letter. A Text with nothing in it still
  took the line box, so the rest-state swatch in the foot's stack sat off
  centre inside its square.

### Release notes

- The JSON control protocol remains at 4.0, no method was added or changed,
  and this release migrates no state. A program status is a roster-only
  projection and is never persisted with the Session record, so a Host restart
  begins with an empty record set, which matches the protocol's rule that a
  full reset clears every record.
- The Web bundle is rebuilt for the new mark. A client older than this release
  shows no program status and no program title, and continues to work.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing,
  not general public distribution.

## [0.39.0] - 2026-11-13

A Desktop release that closes the multi-Host sidebar's last two gaps. The
sidebar's foot no longer stands the window's own Host in as "Multiple hosts":
every row in its panel names its own machine and carries its own add/remove
control, so a Host that was put into the tree can be taken out again. Inside
the tree, a Host's heading loses the tile that led it and takes Avenir Next's
condensed cut, and the empty states under it move off the system face onto
Avenir Next. The JSON control protocol remains at 4.0, nothing outside the
Desktop app changed, and this release migrates no state.

### Fixed

- Name the Host in the sidebar's foot panel, not the tree. Once the sidebar
  listed a second Host, the panel's selected first row took the sidebar
  header's "Multiple hosts" summary as its name, so the one row a person
  switches from named no machine. It now reads like every other row there:
  the endpoint's label, then where the Host is and how it is reached.
- Let the window's own Host leave the sidebar. That row hard-coded itself as
  displayed and carried no membership control, so the Host the window was on
  could be added to the tree but never removed. Each row in the panel now
  owns its own switch. A catalog with no display section keeps no switch on
  the current Host, because the sidebar lists it by definition and there is
  nothing to toggle.

### Changed

- Set a Host's heading inside the sidebar's tree in Avenir Next Condensed. The
  heading shares its row with the rule, the Session marks and the disclosure,
  so the wide cut pushed those aside on a long machine name; the condensed
  face keeps the name with the project names below it and leaves the row its
  room. A Chinese name keeps the system face at a half point less.
- Drop the tile in front of a Host's heading. It repeated the first letter and
  a connection dot the name and the trailing state already say, and without it
  the name starts on the same edge as the section labels, as a Host header
  should. The heading is now one labelled rule.
- Set the sidebar's empty states in Avenir Next: the line that says why a
  section is empty, the one that says how many Workspaces a filter hid, and
  the way out of each. The copy is read once, like the headings beside it,
  rather than scanned like the rows.

### Release notes

- The JSON control protocol remains at 4.0, no method was added or changed,
  and this release migrates no state. No Host, CLI, Web, iOS or Relay
  behaviour changed; the work is confined to the Desktop app's sidebar.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing,
  not general public distribution.

## [0.38.1] - 2026-11-13

A Desktop patch that draws the last two surfaces Warren still handed to the
system, and makes the release gate see the Desktop app's own tests. The question
a mounted disk image asks, and a Conversation answer's More menu, now come from
Warren in Warren's own type instead of from a system alert and a system menu;
the embedded editor's file tree narrowing script installs last, where it can
act; and `scripts/verify.sh` now runs `swift test` at the repository root and
the onboarding tests, so the app test that went stale in 0.38.0 is fixed. The
JSON control protocol remains at 4.0, nothing outside the Desktop app changed,
and this release migrates no state.

### Changed

- Ask the disk image install question in Warren's own dialog. A mounted
  `Warren-<version>.dmg` used to raise a system alert in the system's type; it
  now draws the one dialog every other confirmation uses, with the same footer,
  so the release that installs Warren asks its one question in Warren's own
  voice. Installing an older build still reads as destructive - the confirm
  button says Install Older Version - and the question waits in the app until
  the window can show it, so a prompt raised while the window is still mounting
  is not lost. A newer mount replaces an unanswered question and declines the
  older one, which keeps the image usable after it was dismissed.
- Open a Conversation answer's More menu as Warren's own menu. The ellipsis
  beside an answer was the one list in the window drawn as a system menu; it now
  uses the same context menu as every other menu, with the same Copy Markdown
  and Retry Turn actions, and keeps its More tip and its button role for
  assistive technology.

### Fixed

- Install the embedded editor's file tree narrowing script last, at document
  end. It only acts once the workbench has laid out, so it now runs after the
  scripts that paint the ground and rearrange the workbench rather than between
  them, and its test covers the order, the injection time and the source it
  injects instead of only counting the scripts.

### Release notes

- `scripts/verify.sh` now also runs the app target's own tests - `swift test` at
  the repository root - and the onboarding Worker's tests, beside the package
  tests, the Relay and Headless race tests and the non-visual UI probes. 0.38.0
  shipped with one stale app test because verify never ran them; that test is
  fixed here.
- The JSON control protocol remains at 4.0, no method was added or changed, and
  this release migrates no state. No Host, CLI, Web or iOS behaviour changed;
  the work is confined to the Desktop app and the release script.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.38.0] - 2026-11-13

A release that carries one type system across the three apps and gives every
floating surface one bubble. Text a person reads once - a title, a name, a
dialog, a popover row, a settings page, an empty state, a tooltip - is set in
Avenir Next on Desktop, iOS and the Web; a branch ref takes its condensed cut;
the dense rows beside them keep the system face. Tooltips and hover cards are
drawn by Warren itself now rather than by the system, one component per
platform. Every confirmation goes through one dialog, the update card is a HUD
drawn from the popover tokens, the Settings rail names its pages with icons,
and the right sidebar's tabs share one external-editor button. A Shell
Session's Tab now says whether it is running and what it is running, and its
second line says where. The JSON control protocol remains at 4.0 and this
release migrates no state.

### Changed

- Set the text a person reads once in Avenir Next across all three apps: page
  and screen titles, project names, dialog titles, popover rows, settings page
  and group headings, the settings navigation, empty states, and tooltips. Each
  size sits a half point over the SF size it replaces, because Avenir's
  lowercase sits lower. Only Latin runs change: Avenir Next has no CJK glyphs,
  so a Chinese name keeps the system face and its fallback rather than losing
  its shape, and every iOS size is set `relativeTo:` its text style so Dynamic
  Type still scales it.
- Set a branch ref in Avenir Next Condensed Medium wherever a ref is named: the
  sidebar, the Inspector's branch strip and branch card, the iOS Changes page,
  and the Web's Git panel. The face moved into `WarrenTypography` so app-target
  views set branches the way the sidebar always did.
- Name the remaining roles instead of restating a size at each call site. A
  dense row keeps the system face, but its cells now take named tokens:
  `monoSmall`, `codeSmall`, `mono`, `caption`, `navigationItem`,
  `navigationMeta`, `paneHeader`, `badge`, and a new `count` for a number drawn
  on its own - the Inspector's section counts and the sidebar's tab count were
  three sizes of one role, and `count` sets it in tabular digits so a changing
  number does not shift the text beside it. A `+12 -3` sum stays monospaced,
  because those digits form a column down the rows.
- Draw tooltips with one shared bubble. On Desktop the remaining AppKit `.help`
  tips moved onto `warrenTooltip`, so every tooltip takes the same Avenir Next
  bubble, the same dwell and the same wrapping - a long or multi-line tip wraps
  at 320 points instead of running off the window. On the Web the native title
  tips were replaced by one delegated bubble per page: the first waits 450ms,
  the next shows at once while one is up or within 300ms of it hiding, a 60ms
  grace lets it glide between neighbours, and click, key or scroll dismisses it.
  It flips above a control with no room below, stays 8 points inside the
  viewport, shows no tooltips on touch input, and drops the glide under reduced
  motion. Because the drawn bubble is hidden from assistive technology, a
  control whose tip also describes it now carries that text as its description.
- Give every Session hover one shared detail card. Shell rows, Agent rows and
  the pane title all rest on `warrenDetailHover` - one card, one dwell, one
  placement - instead of a tooltip here and a card there, with each value in its
  own face. A list row's tip also stopped trailing the pointer: it waits a full
  second every time and never glides between rows.
- Ask every confirmation through one dialog. Task, Workspace, project and Host
  deletion and the usage reset now use `WarrenDesktopConfirmationDialog`, and
  every dialog footer goes through `WarrenDesktopDialogFooter`. A field's label
  is Avenir Next Medium at 12, and input fields default to the proportional face
  the names in them want, with code-like fields opting into monospaced.
- Draw the update card from the popover tokens and say one thing per line: the
  footnote says Sessions keep running, and a slow restart says it is still
  restarting rather than repeating the progress above it. The update chip takes
  Avenir Next, with letter spacing kept for the BUILD capitals only.
- Give the Settings rail an icon per page, so the navigation names what it
  leads to instead of asking the label to carry it alone.
- Set the right sidebar's Changes, History, Files and Editor tabs in Avenir
  Next, medium at rest and demibold when selected, each reserving its selected
  width so switching one does not nudge its neighbour. The external editor's
  split button became a single button drawn with the editor's own app icon;
  choosing another editor moved to its right-click menu, which also links to
  Manage Editors.
- Report a Shell Session on its Tab: a dot says whether it is running or failed
  and the label carries the running command, so the state is readable without
  opening the pane. The sidebar's second line says the full command when there
  is room and the tail of the path when the row is working in a directory.
- Quiet the empty stage: its title and line take Avenir Next, and its tile drops
  to 40 points with a light glyph and a softer border. A worktree with no
  Session now says so instead of showing the stage bare, and an iPhone Workspace
  with no Sessions says what the empty state is and what starts one, in the
  words Desktop uses.

### Fixed

- Narrow the sidebar's trailing overflow fade from 14 points to 10. At 14 it
  still ate most of the last word; 10 is about one glyph, enough to say the line
  goes on.
- Size a Session row's age column to the age it draws, and let the activity line
  run to the row's edge. The line reserved the title's 30-point age column on
  every row, so when the title had no age the line stopped 30 points short and
  that empty band read as a fade three times its width.
- End the solo pane pill at its title until the pointer reveals its controls, so
  a single pane no longer draws an empty strip beside its own name.
- Name the Host in the sidebar header without its address. The second line no
  longer falls back to the endpoint's `ip:port`: it reads This Mac or Remote,
  then an endpoint label when that says more than the name, or the connection
  state in its tone, and the address moves to the hover card.
- Open the embedded editor's file tree at its minimum width, so the tree starts
  where a file name still fits and the editor keeps the rest of the pane.
- Keep a Session's card closed once its row is clicked: a click, key or scroll
  while the pointer rests on a Session now ends the card and holds it shut until
  the pointer leaves.
- Keep the Web settings search text clear of its icon. The generic settings rule
  outranked the search field's own, so the text took a monospaced face and
  padding meant for another control, and the placeholder ran under the icon.

### Release notes

- The JSON control protocol remains at 4.0, no method was added or changed, and
  this release migrates no state. The Host, CLI and Relay are unchanged; the work
  is in the design system's text tokens and the Desktop, iOS and Web views that
  read them, plus the two iOS-only build fixes needed to compile that target.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.37.0] - 2026-11-13

A Desktop-only release that gives the window a type system instead of one face.
What a person reads once - a project name, a settings page, an empty state, a
menu caption, a tooltip - takes Avenir Next; a branch ref takes its condensed cut; the
Projects / Tasks tabs take Seravek; and everything scanned in a dense row keeps
the system face. The tree's four levels, its row kinds and its 300-point width
are unchanged; the JSON control protocol remains at 4.0, nothing outside the
Desktop app changed, and this release migrates no state.

### Changed

- Give the tree a second family where it earns one. The tree was one face top to
  bottom, so only size and weight told its tiers apart; Projects and Tasks are
  the rows a person reads first, so their names are Avenir Next Medium at 14.
  Only Latin runs change: Avenir Next has no CJK glyphs, so a Chinese name keeps
  the system face and its fallback rather than losing its shape.
- Set a branch name in Avenir Next Condensed Medium at 12.5. A ref belongs to the
  project name's family, so the two read as one block instead of a label and a
  note, and the narrower cut leaves a long ref more of its letters than the
  proportional system face did at 11.5 - half a point larger and still narrower.
- Set a Session title in regular weight. It was 13.5 medium, and a column of
  medium titles read heavier than the project names above them: the names are
  the tier a person reads first, and the titles under them now defer to it
  rather than competing with it. The 13.5 / 11 step still separates a title from
  its second line.
- Set the Projects / Tasks tabs in Seravek at 14, selected medium. Avenir's
  geometric capitals stood apart from the lowercase in a mixed-case word like
  "Projects" and Seravek's do not. Regular and medium, not medium and bold: the
  tabs sit above every row, and a bold heading there took the eye before the
  list did, while ink and the underline already mark the selection. The count
  keeps the family with tabular digits, and each tab reserves its selected width
  so switching one does not nudge the tab after it.
- Set a folded-count row in Avenir Next italic. "N idle worktrees" and "N
  inactive projects" are notes about the rows they fold, not one more name, and
  the slant says so without another shade of grey; the count itself stays
  upright, medium and tabular so a changing number does not shift the words
  beside it.
- Move the headings that are read once onto Avenir Next, half a point over the
  SF sizes they replace because its lowercase sits lower: an empty state's title
  and body, a settings page title, a settings group heading, and the uppercase
  tracked labels in the settings navigation. Menu group captions and submenu
  titles follow, at 12 medium and 13.5 demi-bold, while the rows under them stay
  in the system face - a native menu sets its controls in the system face and
  its labels apart from them.
- Set a tooltip's text and a hover card's labels in Avenir Next medium, at 12.5
  and 11.5. They are read once and pass, at a size where the floating surface
  makes the regular cut look thin, so they take the family's medium weight
  rather than a heavier system face.

### Fixed

- Draw a single idle worktree as a row instead of folding it. "1 idle worktree"
  saved a line by hiding a name, so one idle worktree is drawn with the live ones
  - and a project whose only worktree has no Session lists that worktree instead
  of leaving its name out of the tree altogether. The folded row now only ever
  folds two or more, which is when it is a list rather than a name.
- Narrow the trailing overflow fade from 24 points to 14. At the sidebar's edge,
  24 ate most of a word; 14 is about two glyphs, enough to say the line goes on.

### Release notes

- The JSON control protocol remains at 4.0, no method was added or changed, and
  this release migrates no state. No Host, CLI, Web or iOS behaviour changed; the
  work is confined to the design system's type tokens and the Desktop views that
  read them.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.36.2] - 2026-11-12

A Desktop-only patch that finishes the sidebar: its names are set the way the
reference interface sets its own, a branch name keeps the part that identifies it,
and the gaps between rows are derived from measured ink rather than chosen by eye.
The tree's four levels, its row kinds and its 300-point width are unchanged; the
JSON control protocol remains at 4.0, nothing outside the Desktop app changed, and
this release migrates no state.

### Changed

- Keep the tree's names in the window's own face. A rounded SF, Optima and a slab
  were each tried and each read as an import in a column of system text, worst of
  all beside a Chinese name that falls back to PingFang anyway. The project name
  is SF Pro medium at 14 and the Session title medium at 13.5, which is how the
  reference interface separates its levels: by weight at a shared size, not by
  family.
- Set a branch name in proportional text. A ref is not code anyone reads glyph by
  glyph, and a cell of fixed-width glyphs among proportional labels both read as
  an import and cost about a seventh of the row's width. It is 11.5 medium, and
  it moves up one ink step: a name heads a block rather than annotating one.
- Give up a branch name's width a segment at a time. A ref that does not fit
  first writes its leading path segments as initials -
  `release/web/interaction-report-fields-long` becomes
  `r/web/interaction-report-fields-long`, then `r/w/…` - and only a ref too wide
  even at that falls back to eliding its head, which keeps the leaf. The leaf,
  the part that tells two worktrees apart, is never touched, and nothing is
  invented: an earlier attempt drew `…/` in place of the prefix, which read as a
  branch Warren had processed.
- Derive the gaps from ink. What the eye measures is the white between one row's
  last pixel and the next row's first, not the points between their frames, so
  every gap is now stated against a target: 14 from a worktree's label to the
  first Session's title, 17.5 to 19.5 between two Sessions, 27 to 29.5 from a
  block up to the next label, about 36 from a project to the next one and 30 from
  a summary row. Session rows are 46, projects 32, worktrees and folded rows 22.
- Sink a group's name four points in its row, with its hover pill following it,
  and a worktree's label three, with no gap to its first Session. The air a row
  leaves above itself is what attaches it to what follows: a label that sits low
  reads as the head of the rows under it instead of as a peer of the block above.
- Space the inactive-projects row as the boundary it is. It sat 24 below the last
  project's Sessions - closer than one project sits to the next - and read as
  that project's child. Its avatar stack starts higher in its row than a project
  tile does, so it takes the group gap plus nine.

### Release notes

- The JSON control protocol remains at 4.0, no method was added or changed, and
  this release migrates no state. No Host, CLI, Web or iOS behaviour changed; the
  work is confined to the Desktop app's sidebar and the render fixtures that
  judge it.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.36.1] - 2026-11-11

A Desktop-only patch that retunes the sidebar's type, its ink and its rhythm, and
stops a packaged app from trapping when it looks for its own resource bundle. The
tree's four levels, its row kinds and its 300-point width are unchanged; the JSON
control protocol remains at 4.0, nothing outside the Desktop app changed, and this
release migrates no state.

### Changed

- Set the sidebar's type on four sizes instead of six. A Session title is 13.5,
  its second line 12, the meta tier 11.5 and numerals 11; before, six sizes
  spanned three points, so 12 and 11.5 - or 11 and 10.5 - were indistinguishable
  in one row and the tree leaned on ink alone to say which line was the name.
- Give the ink ladder four steps instead of five. Times, counts, glyphs and the
  second line sat at 32% of the ink, 2.4:1 on the card: under the floor for text
  that small, and four points from the step above, so it neither cleared the floor
  nor read as its own tier. Those lines moved up one step, the three remaining
  steps spread to 82 / 64 / 52, and the fractions now resolve per appearance
  because the mid-grey that clears 4.5:1 on a near-black card lands under it on
  paper. A test walks both ladders and fails if a step drops below the floor or
  stops descending.
- Rework the rhythm. A Session row is 46 (7pt of padding above and below two
  lines), a project 32, a worktree 22, and the folded and idle rows carry the
  height of the rows they fold. Gaps run 0 between a worktree's Sessions, 2 from
  a worktree's name to its first Session, 8 between worktrees, 16 between
  projects and 28 between sections, with 10 between projects when the one above
  ends in a one-line row: 16 after a 46-point block is a break, and the same 16
  after a 22-point line is a hole.
- End both Session lines on one column. The age is right-aligned in a fixed
  30-point column that the second line also reserves, so a title and its activity
  line stop at the same x instead of the second line falling four to eight points
  short. The icon column shrank from 18 to 16 - the width of the widest mark it
  holds - and that point plus the four from the age column went to the title.
- Set a worktree's branch name in medium weight. It heads the Sessions under it,
  but the line directly above is the previous block's activity line at the same
  ink, so the name had no rank of its own; weight gives it one without raising it
  level with the titles it labels.

### Fixed

- Stop a packaged app from trapping when it reads its own resources.
  `Bundle.module`'s generated accessor only looks beside `Bundle.main.bundleURL`
  and at the build directory of the machine that produced the binary, while the
  app ships its resources in `Contents/Resources`; any other Mac therefore hit
  `fatalError` as soon as Settings showed the app-icon picker. The resolver now
  searches the app, `swift run` and test layouts and returns nil instead of
  trapping.
- Draw a folded row at the height of the rows it folds. "N idle worktrees" and a
  folded worktree drew at 20 while the worktree rows they fold drew at 22, and the
  idle row is the last thing a project draws: a list that ends in a strip shorter
  than every row above it does not end, it trails off.

### Release notes

- The JSON control protocol remains at 4.0, no method was added or changed, and
  this release migrates no state. No Host, CLI, Web or iOS behaviour changed; the
  work is confined to the Desktop app's sidebar and its resource loading.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.36.0] - 2026-11-10

A Desktop-only release that finishes the surface pass: the update card is drawn
around the wait it explains, the three update markers share one vocabulary, and
the Inspector, the Conversation pane and the Lead panels are pulled onto the type
scale and the grid the window already used. The JSON control protocol remains at
4.0, nothing outside the Desktop app's appearance changed, and this release
migrates no state.

### Changed

- Draw the update card around what the wait means: the app's own icon, the
  version under the title, a 3pt segment sweeping a track instead of a percentage
  the updater never reports (the segment still settles under Reduce Motion), and
  a footnote saying Sessions keep running. The card takes the popover rung of the
  elevation ladder at a 340-point width instead of carrying a shadow radius of
  its own.
- Give the update markers one vocabulary. A failed update reads as an exclamation
  in the header chip and in the sidebar footer, where the footer used to draw a
  circular retry arrow that said "refresh" and the chip dropped to 12pt light
  with no glyph at all; the chip now keeps one 11pt medium label and one glyph
  slot in every state, and the label says "Update failed".
- Set a menu's group header as a 12pt sentence-case caption instead of 11pt
  tracked capitals, which was the loudest text in a surface whose job is to stay
  out of the way. The preset bar, the approval tray, the notices popover, the
  Hosts panel and the SSH host list all say it the same way.
- Take the shared type tokens where the window still carried literals of its own:
  the notice toast's 12.5/11.5 title and message, and the approval tray's
  13/11.5/12 title, header meta and action. `WarrenTypography` gains `footnote`
  for a card's closing line and `statusChip` for a state that is still a control.
- Audit the three surfaces the shot gallery cannot reach. In the Inspector, eight
  text fades became solid tiers, the status letter grew to 11pt in a 13-point
  column, and "Read-only" took the footnote token. Across the Inspector, the
  Conversation pane and the Lead panels, off-grid paddings (5, 7, 9, 11, 22, 34)
  and two 5 and 6-point radii went to the scale, and the Lead panels' key hint
  took `monoSmall`.

### Fixed

- Read a blocked primary in the Lead panels as an outlined control instead of a
  grey fill under grey text, which sat beside a bright secondary and looked like
  a button already pressed. It keeps its outline, drops its fill and lifts its
  label a tier, as a dialog's disabled confirm does.
- Give the gallery the surfaces it could not photograph. The Lead panels mount in
  the Conversation dock they actually sit in, the approval tray panel mounts on
  the menu surface that caps its height, and the Inspector harness paints the
  pane's ground before caching, because a transparent capture read as a white
  page and made the dark palette look broken when it was only unpainted. The UI
  shot now waits a full second, so the update card's delayed reveal is in frame.

### Release notes

- The JSON control protocol remains at 4.0, no method was added or changed, and
  this release migrates no state. No Host, CLI, Web or iOS behaviour changed; the
  work is confined to the Desktop app's appearance and the render harnesses that
  judge it.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.35.0] - 2026-11-09

A minor release: a Host can be reached from anywhere through a stateless,
end-to-end encrypted relay that needs no account, port or certificate, a share
link opens that same Host in a browser or on a phone, Settings answers "how does
a device reach this Mac?" on one Access page, and the Desktop app draws one
chrome everywhere: one palette derived from three authored colours, one spacing
grid, one row anatomy, one overlay language, and a Settings window on Warren's
own surface. The JSON control protocol remains at 4.0 with no new or changed
method, and this release migrates no state.

### Added

- Reach a Host from anywhere without an account, a port or a certificate.
  `warren remote status|enable|disable|share|rotate` dials a stateless relay
  (the official `bolthole.warrenai.xyz` by default, or your own through
  `--remote-relay-url`) that sees only ciphertext; device authorization stays
  on the Host through the paired-client tokens it already keeps. A share link
  carries a ten-minute invite, the connect code is written `0600`, rotating the
  code revokes every remotely paired device and cuts its live Sessions, and
  `remote.status`, the `remote.*` methods and `status.remote` in `/healthz`
  report the relay, its source and the paired-device count.
- Open the same Host in a browser. A remote share also returns a Web link: the
  hosted Web client with the relay named in the fragment. The page opens an
  end-to-end encrypted session through the relay, exchanges the invite for that
  browser's own paired-client token, and remembers the Host so it reconnects
  without the link. The connect code and the token never reach a server.
- Pair a phone by scanning or pasting a share link. iOS saves a "remote"
  endpoint with its connect code in the Keychain, and such a Host reads as
  "Remote" with one encrypted path and a relay picker instead of LAN or Relay
  routes.
- See and control remote access from Settings: whether it is on, whether the
  relay is the official one or your own, the paired-device count, the switch, a
  ten-minute Create Link QR, and Rotate Code.
- Reach one answer from one Access page. Relay, LAN Pairing, Public Access and
  Remote Access each repeated the same skeleton (a way in, a short-lived
  credential, and what gets in), so they are four blocks of one page ordered
  from anywhere to this network, and the old section links still land there with
  their setup values.

### Changed

- Draw one chrome. A theme now authors three colours (ground, ink and recess)
  plus its status and identity hues, and `WarrenPalette` derives every surface
  and ink by mixing them; text tiers are solid steps instead of fractions of one
  ink, because a fraction names no ground to land on.
- Hold chrome to one grid: padding lands on even points except a 1pt hairline,
  radii sit one step apart, and a test scans the Desktop sources so an off-grid
  value fails instead of slipping through review.
- Name a row's parts once (padding, icon column, label inset and a trailing rail
  of fixed-width slots), so a hover-only "+" keeps its slot and cannot
  re-measure and re-truncate a name under the pointer, and a worktree's chevron
  shares its column with its group's.
- Draw every floating surface as one family. Menus, popovers, toasts, hover
  cards and the folded rail take one tone and one elevation from the tokens;
  right-click menus are drawn in-window like menu buttons; a key is drawn as a
  key; and every dialog ends on one footer (a dim key hint on the left, Cancel,
  and the confirm action at the height of the field above them), so no confirm
  label wraps and a confirmation without a body no longer pays a body inset.
- Tune Settings to a working density. It opens on Appearance and shows the app
  version; rows sit on a 56-point floor with a 16/14 label over a hint, forms
  grow to 1040 and Usage to 1240 so a wide window gets one gutter rather than
  two, and a paragraph stops at a 560-point reading measure. The Settings window
  paints one surface from its top edge (transparent titlebar, hidden title,
  full-size content) and is clipped at the main window's corner, so it no
  longer wears the system's grey above Warren's backdrop.
- Give the app's own dialogs and menus the overlay language: shortcuts are one
  run of dim text instead of a box per key, dividers stop at the row margin, the
  palette collapses from seven greys to three, and the command palette ends
  where its results end instead of at the scroll cap.
- Read a disabled primary or destructive action as a quiet outlined control
  instead of the same filled plate at 42% opacity, so a dead action no longer
  looks like the one to press.
- Rest the split group's stacked icons 10 points apart instead of 5, so a
  three-member group keeps every mark readable while still reading as a stack.
- Serve the Web client as one entry: a Welcome screen with Progressive Web App
  groundwork, the Desktop Workbench chrome for its sidebar and header, a phone
  inbox that pushes a single Session, the Host's result sentence as a Session
  row's second line, folded inactive Projects, and a clearer chat face that
  names the Session it targets.
- Say "Official relay" for the build's relay in Settings and in the CLI tables,
  and print an address only for a self-hosted one; the share panel hands the
  link on through its QR code and copy buttons instead of printing a string that
  carried both the relay address and the connect code.
- Refuse a share while remote access is off instead of handing out a link that
  cannot connect, and accept a relay registration key so a relay that gates
  enrollment still enrolls this Host.

### Fixed

- Keep a Session switch made while the browser socket is down. The socket can
  close for reasons that have nothing to do with the click, and Relay closes
  every client route whenever a Host tunnel is replaced, so a click could land
  in a sub-second gap and answer "Session switch unavailable" for a switch that
  was entirely valid. The Web client now holds the intent, asks for a reconnect,
  and replays it on the roster that follows the next welcome, reporting a
  failure only when the switch has not landed within the recovery budget.
- Keep a terminal recoverable after it is narrowed while a full-screen app
  runs with line wrapping off. The resize could leave a wide character without
  its second half in scrollback, and every later attach then failed to capture
  the screen and showed a blank pane. Warren now builds on Ghostty v1.4.0
  through ghostline v1.6.1 and GhosttyKit v1.1.0, which clear that character.
  A terminal already in this state stays blank until its scrollback is cleared.
- Give an anonymous public visitor its own access scope. It used to be handed
  the owner's scope and mixed its client-side state with the owner's; a visitor
  now carries `scope-public`, and every request passes one authorization point
  before dispatch. Visitors keep today's rights: they may operate the Host like
  a paired device and cannot touch Host settings.
- Show the Host's remote access state after the switch is clicked. Settings is
  rebuilt only when its inputs change, and it now takes every value from that
  key, so a value cannot reach the page without also rebuilding it.
- Walk past a script to the agent that started a Session. The bind environment
  reaches every descendant of a Session's shell, and an interpreter running a
  file looked like the Session's own boundary, so a probe script an agent ran
  could rebind the Session's provider, transcript and icon. Only a process that
  is neither a shell, an interpreter launcher nor an agent now ends the walk.
- Keep one language in an AI title and bound it by the prompt: at most 30 latin
  characters or 16 CJK characters, a verb in the request's own language, and no
  title that mixes two.
- Configure a self-hosted GitLab host with `WARREN_GITLAB_HOSTS`; the binary no
  longer carries a work host name.

### Release notes

- The JSON control protocol remains at 4.0. No method was added or changed, no
  state schema moves, and this release migrates no state.
- Remote access is end-to-end encrypted: the relay sees only ciphertext, and the
  connect code and paired-client tokens stay on the Host and in the client's
  Keychain. Bolthole 0.2.0 raises the per-stream window to 4 MiB with a 64 MiB
  per-session window, so flow control only differs against an older peer and
  both ends should run this release; the deployed relay was redeployed from it.
  `docs/remote.md` says how to run your own relay, when it is worth it, and how
  to go back to the official one.
- The Public Web link only works with the enrolled Server relay, not with
  serverless remote access.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.34.1] - 2026-10-27

A patch release that finishes the new sidebar: a plain shell row leads with the
command it runs, every row ends at one right edge, worktrees with Sessions come
first, and branch names keep a readable ink on the dark Ember sidebar. The JSON
control protocol remains at 4.0 and this release migrates no state.

### Changed

- Lead a plain shell's sidebar row with the command it runs or last ran, in the
  same face as an Agent's title, and its directory before anything runs. The
  second line says where it runs relative to the worktree and how it went:
  running, done, stopped, or a failure's exit code. The Tab and pane header keep
  naming where the shell is, and a name the user gave the Session still wins.
- End every Session's second line at the age column so rows share one right
  edge, draw project names a half step larger, and keep the bright title ink for
  Sessions that are working, waiting, or failed.
- Space the tree in four steps: 0 inside a block, 2 between one-line summaries,
  10 between blocks, and 20 between projects and Tasks. Order worktrees with
  Sessions first so a folded worktree does not sit between two open ones.
- Seat branch rows closer to their Sessions in a quieter 11pt face, fade a long
  branch name instead of cutting its prefix, and give every chevron one column.
- Drop a lone default branch from its project row, show the pin and Task link on
  hover only, and keep an inactive row's avatars as plain swatches.
- Say when a project's worktrees all belong to Tasks and lead to the Tasks tab;
  a Task worktree names a branch only where it differs from the Task's, and a
  Task leads with a drawn flag.

### Fixed

- Give the dark sidebar's branch names their own ink, so a branch and its prefix
  stay legible on Ember instead of sitting below 3:1 contrast.
- Lift the pi tile off its card.

### Release notes

- The JSON control protocol remains at 4.0 and this release migrates no state.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.34.0] - 2026-10-26

A minor release: a Host can run scheduled Agent prompts and commands on its
own, a stopped Session keeps its last output and can be resumed from its Tab or
all at once, a Lead Agent's references, decisions, checks and Crew appear on the
Conversation, and the Desktop sidebar is split into Projects and Tasks with a
new rhythm and ink ladder. The JSON control protocol remains at 4.0 and this
release migrates no state.

### Added

- Run Agent prompts and commands on a Host schedule. `warren schedule
  create|list|view|remove|pause|resume|run|runs` fires on a cron expression or
  at one instant in the Host's local time zone, persists in `schedules.json`
  beside the state file, and keeps firing across daemon restarts. An agent
  action starts one turn through `agent.turn.start` and holds the prompt while
  the Agent is mid-turn; a command action runs as a new shell Session in a
  Workspace and records its exit status.
- Create a fresh Agent per scheduled run with `--provider`. The prompt becomes
  the Agent's launch-time first turn, the run stays open until that turn ends
  and records how it ended, `--when-busy` applies to the previous run's Agent so
  runs do not stack, and `--keep N` removes older runs' Agents while leaving
  pinned and working ones.
- Keep a stopped Session and bring it back. The Host records one durable end
  reason -- user closed, process exited, runtime missing, or unknown for older
  records -- keeps the records the user did not close in the roster, and serves
  their last output through `session.history`. `session.resume` continues an
  Agent conversation in a new Session that keeps its workspace, title, pin and
  provider binding, and refuses a second running writer.
- Show a stopped Session as a quiet Tab that keeps the output the Host retained,
  with one action: Resume for an Agent with a recorded conversation, Restart in
  the same directory for a shell or custom Session. A stopped banner offers
  Resume All, which resumes the Session on screen first and then the others one
  at a time in place; closing a stopped Tab removes it for good.
- Present a Lead Agent's message markers as structure. `#agent` references
  become inline Session capsules, consecutive `#accept` markers become a
  checklist panel, `#ask` markers a decision panel, and a Lead's Crew sits in a
  strip on the Conversation; answering either sends an ordinary user message.
- Mark a Lead Session with a quiet LEAD word on its sidebar row and Tab, and
  raise the attention dot only for an unanswered `#ask` or `#accept`. Crew
  progress and ordinary Lead messages do not notify.
- Split the Desktop sidebar into Projects and Tasks tabs that carry their
  counts, a waiting dot for the hidden list, the add action and the fold-all
  action.
- Ask before installing a mounted disk image. Every image with a Warren.app at
  its root brings the window forward, names the image's version beside the
  installed one, says whether it is newer, the same or older, and spells out a
  downgrade; one mount of one image asks once.

### Changed

- Give the sidebar four steps of rhythm and one ink ladder: 0 between Sessions
  and empty worktrees, 12 between worktrees with Sessions, 12 plus a hairline
  plus 12 between groups, and 28 between sections. Agent Session rows are 44pt,
  a plain shell is one 28pt line, branches use 11.5pt proportional medium,
  names fade their last 28pt, Tasks take an 18pt tile and their worktrees a
  12pt project tile, and section headings are sentence case with a quiet count.
- Draw a group name at one optical size per script, with wide scripts half a
  step down, and keep each tooltip's anchor read when the pointer arrives
  instead of tracking it on every scroll frame.
- Shape the provider permission dock like the Lead's panels: the attention hue
  is only the eyebrow's dot, choices are rows, and one filled default action.
- Drop the sample-session chip from the web hero.

### Fixed

- Resolve `warren project add PATH` at the client, so `.`, `..`, and `~/repo`
  name the repository the user meant instead of the Host's working directory.
- Open a stopped Session from its sidebar row, draw its title in the quiet ink,
  and put a resumed Session in the stopped Tab's place instead of appending it.
- Keep Task links and Task worktrees marked by a quiet badge, and keep a Task's
  long external ID in its row's tooltip so the name owns the row width.
- Show Agent message actions over the message without shifting its layout, and
  show provider diagnostics as quiet warnings.
- Keep Lead replies and Tab titles distinct.
- Align the composer caret with its placeholder.
- Refuse a second resume writer inside the state transaction that appends the
  new Session, so two clients resuming one conversation cannot both create a
  running Session bound to the same transcript.
- Stop re-measuring the window on every scroll frame, pause sidebar hover while
  the sidebar scrolls, and stop rebuilding sidebar rows on every edge crossing.

### Release notes

- The JSON control protocol remains at 4.0; the Host adds `session.history`,
  `session.resume`, and `schedule.*` methods, and the Host state schema is
  unchanged. This release migrates no state.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.33.0] - 2026-10-21

A minor release: Agents can be stopped from the CLI and from the Desktop with
the key their provider expects, a Host hands its roster over as soon as it
restarts, and the product film, screenshots and onboarding page show the
current Desktop.

### Added

- Stop an Agent's running turn from the CLI with `warren agent cancel
  AGENT_ID [--current] [--wait]`. The Host drives the provider's own interrupt,
  so a terminal Agent and a protocol-driven Agent are both stopped the way they
  expect, and `--wait` reports the turn once it actually ends.

### Fixed

- Serve the first roster right after a Host restart instead of waiting for the
  Agent journal. The first Agent commit opened the journal while holding the
  Agent projection lock every roster snapshot reads, so a cold start -- worst of
  all one that handed Ghostline over while the previous daemon still held the
  journal -- blocked every client until the open finished (about 5s, the SQLite
  busy timeout, in a reported log).
- Report a workspace branch as merged only when it has commits of its own and
  the default branch contains them. A freshly created branch still pointed at
  main, or at an older commit of it, no longer shows as MERGED in the sidebar,
  `workspace list`, or the Git panel; Warren records the commit each new branch
  starts from and falls back to the branch's reflog for imported worktrees.
- Stop a pi or Codex Agent with the key it reads as "stop the turn". Ctrl+C only
  clears pi's composer and twice within half a second quits it, and Codex opens a
  Cancel/Background/Exit menu on Ctrl+C; both now receive Escape.
- End an Agent turn that pi reports as stopped. Pressing Esc, or a provider
  error such as a rejected request or a timeout, used to leave the Agent
  "working" with no turn boundary in its transcript, so the next prompt was
  refused; the turn now ends and the Agent returns to idle or failed. An
  OpenCode turn stopped by the user returns to idle instead of failed.
- Read a pi turn stopped while a tool was running as stopped rather than failed.
  pi reports that case as an error carrying the abort signal's own wording, so
  stopping an Agent mid-command left it marked failed until the next prompt.
- Keep an Agent working when it merely quotes an interruption marker. Codex's
  `<turn_aborted>` and Claude's `[Request interrupted by user]` are provider
  notices; the same text in an Agent's answer or in command output used to end
  its turn, so an Agent explaining that code path appeared stopped.
- Keep `warren agent wait` on the turn that is running. A wait that began while
  the Agent was idle could return the turn that had already finished, so a
  caller watching an Agent it had just created stopped as if the work were done.

### Changed

- The onboarding film is re-cut from the current Desktop: camera moves over
  real pointer work (hovering the tree, switching Tabs, splitting the stage
  from the top bar, folding the sidebar away, switching Host), the Inspector's
  changes, a browser an Agent drives, and the same Session in the browser and
  on the phone. The README and the page show screenshots from the same build.

## [0.32.0] - 2026-10-20

> Minor release: Warren ships a drag-to-install disk image, and opening a newer
> one installs it and restarts the app; the Command+K search panel is redrawn
> to the Workbench spec; iPhone Host reachability, pairing, and Relay fallback
> are fixed, and the Desktop recovers SSH and Relay connections after sleep, a
> network change, or a token refresh. The JSON control protocol remains at 4.0
> and this release migrates no state.

### Added

- Download Warren as a disk image. Its window shows where to drag the app and
  how to approve the first launch in Privacy & Security. The zip stays in each
  release for the in-app updater.
- Install a downloaded disk image without dragging or a second approval. When
  Warren is running, opening a newer Warren disk image brings Warren forward,
  checks that the app is signed by the same developer, installs it, ejects the
  disk image, and restarts Warren.

### Changed

- Draw the Command+K search panel like the rest of the Workbench: the dialog
  surface at 600 points, a larger search field, menu-style rows with the app
  icon each Session wears on its Tab, and a key-hint bar that also lists the
  scope filters.

### Fixed

- Show each Launch Commands preset in Settings with the app icon the + menu,
  Tabs and sidebar use, instead of the older bare logo.
- Say why a Host cannot be reached on iPhone. Once a loss outlasts the grace
  period, the Inbox and the Session title show the reason, such as "Mac is
  offline · last seen 3 minutes ago", and a first load that cannot connect says
  so instead of showing placeholder rows.
- Ask for a new pairing code when a Host no longer accepts a device. A removed
  device or a reset pairing used to retry forever while the app said it was
  waiting for the Mac; the iPhone and the Desktop now stop and say to pair
  again.
- Keep a device paired when a Relay token refresh loses its reply on a weak
  network. Relay accepts the same refresh again for 60 seconds instead of
  revoking the device.
- Fall back to Relay on iPhone when the phone leaves the Host's network, even
  with automatic LAN switching off, and return to the same LAN address when it
  answers again. Editing a Host no longer switches it to its LAN address.
- Name Hosts paired over Relay after the Host instead of "Warren Host", keep a
  second Host's pairing code from joining the first Host, and keep every saved
  credential when a Host is renamed.
- Show pairing progress and failures in the iPhone Hosts list, and whether each
  saved Host answers on this network or when it last connected. Switching Hosts
  shows the new Host at once.
- Recover SSH Hosts on the Desktop after sleep or a network change. The SSH
  connection sends keepalives, a dead tunnel is rebuilt, and sidebar Hosts that
  could not connect retry on their own.
- Keep a Desktop Relay connection when its token refreshes instead of
  reconnecting it.
- Reconnect a Host to Relay as soon as its Mac wakes instead of waiting out the
  rest of its backoff.
- Keep a split group's title on the pill's centre line. A Tab title, a split
  group's name and every other fading line now sit in the middle of the band
  they are given instead of at its top edge.
- Keep terminal output aligned while a split pane resizes. The Desktop changes a
  terminal's grid only at the output position where the Host reports the PTY
  actually resized, so text written for the old width is never drawn on the new
  grid and the pane no longer shows garbled rows.

### Release notes

- The JSON control protocol remains at 4.0 and this release migrates no state.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.31.0] - 2026-10-19

> Minor release: removes fixed waits from the Agent path. The transcript
> watcher reads at 50ms after input and while a turn works, PTY submission
> continues as soon as the TUI echoes and goes quiet, and the opt-in
> `output-ack-v1` capability bounds terminal output in flight to about one
> round trip. It also counts waiting Agents on the Dock icon with a macOS
> notification while Warren is in the background. The JSON control protocol
> remains at 4.0 and this release migrates no state.

### Added

- Bound terminal output in flight with `output-ack-v1`. A client that negotiates
  the capability acknowledges received output with `session.ack`; the Host keeps
  about one round trip plus 200ms in flight and pauses the reader beyond that, so
  a keystroke echo or Agent event is no longer stuck behind seconds of queued PTY
  output on a slow link. A reader held back for over a second skips its backlog
  and receives a fresh terminal state in place, instead of the connection closing
  for a re-anchor.
- Tell a person away from the window that an Agent is waiting. The Desktop counts
  the current Host's waiting Sessions on the Dock icon, posts one macOS
  notification per new request while Warren is in the background, lets an
  approval be allowed or rejected from the notification through the approval
  tray's request, and withdraws the notification once nobody is asking. Settings
  > Notifications has a switch for each, and a muted notice center silences the
  notifications.

### Changed

- Answer Agent messages without fixed waits. The transcript watcher reads at
  50ms right after input and while a turn is working, then back at 500ms when
  idle, and PTY submission continues once the TUI has echoed the input and gone
  quiet, still capped at 300ms. Codex's queue poll stays on the idle cadence.
- Open an iOS Agent Session without terminal output. The Agent view subscribes to
  the Agent stream directly and no longer carries TUI redraws it never shows;
  the terminal stream attaches when the user switches to the terminal. Hosts
  without `agent-streams-v1` keep the old path.
- Name a Session the same way on every client. The kind promotion moves into
  `SessionTitle`, iOS resolves with the owning Workspace's path, and the roster
  carries `resultSentence` so the iOS Inbox row says what a finished Agent did,
  as the Desktop sidebar does. A new iOS Agent Session is named New Session, so
  Task keeps meaning the Host Task.
- Cut Relay round trips on resume, reconnect, and session switch. An expiring
  access capability is refreshed before dialing, the Session holding the control
  lease is restored first, the resume probe ceiling grows with measured round
  trips, and iOS sends the old unsubscribe alongside the new subscribe.
- Say Host instead of server or endpoint in Desktop copy.

### Fixed

- Keep a slow Relay stream from stalling the Host socket. Each stream drains its
  own bounded inbound queue, and a delivery failure closes only that stream
  instead of reconnecting every client; the connector also probes the Relay
  right after the machine wakes from sleep.
- Close races in output flow control and Relay streams: record output as sent
  before enqueueing it, allow a held-back reader 1s plus two round trips before
  skipping its backlog, let a backlog skip yield to a subscribe already in
  flight, check and clear the terminal attachment atomically, and queue a Relay
  CLOSE behind undelivered body frames.
- Keep the iOS terminal reachable after opening a Session in the Agent view.
- Keep a panel that rises above its anchor inside the window.

### Release notes

- The JSON control protocol remains at 4.0 and this release migrates no state.
  It adds the opt-in `output-ack-v1` capability; a client that does not negotiate
  it behaves as before.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.30.0] - 2026-10-19

> Major release: rebuilds the Desktop workbench (its sidebar, top bar, menus,
> conversation pane, and a separate Settings window) around what a Session is
> really doing, and removes Terminal Groups so every Session belongs to a
> Workspace. The JSON control protocol remains at 4.0 and this release migrates
> no state.

### Added

- Let a Host record per-provider ACP server commands in `~/.warren/settings.json`
  (`acpCommands`). A Chat Session created without an explicit command now uses
  that entry, so every client (Desktop's Chat preset, Web, iOS, and
  `warren agent create --agent-handler acp`) can route chat through an ACP
  server that carries the provider's credentials (for example a wrapper that
  injects them) instead of the built-in adapter resolved from `PATH`. An
  explicit request `command` still wins, and an empty entry keeps the built-in.
- Give every Session row the same two lines. A row was one line or two depending
  on whether its Agent had anything to report, so a worktree's rows changed
  height as turns started and ended. Every row now draws two: what the Session
  is doing, what it last did and how long ago, or that it has not done anything
  yet, with the resting line one colour tier below a working one, a slow
  highlight on a working Agent's line that Reduce Motion removes, a fade at the
  tail instead of a truncation glyph, and a chip in the title row that counts the
  subagents a Session is running and opens their rows in place.
- Read a shell's prompt state from the shell itself. With OSC 133 marks in the
  shell integration (zsh and fish), a shell row's title says where it is (the
  shell's name at the worktree root, a relative path inside it, a `~` path
  outside) instead of repeating its command, and its second line says what it
  is running, what it last ran, and, when that command exited non-zero without
  being interrupted, its exit code. The state comes from ghostline v1.5.0's
  `SessionMetadata.Shell`; a shell that reports no marks keeps the
  foreground-process line it had. A command that starts an agent CLI turns the
  Session back into an Agent, with the Agent's title and second line.
- Rebuild the conversation pane. Answers occupy the reading column with no
  bubble; user messages sit in a right-aligned bubble that folds past eight
  lines; one line carries the turn's work and expands into its steps; thinking
  collapses to its own line; changed files open in the inspector's Changes tab;
  and the composer holds attachments, the permission mode, the context figure,
  and the model beside a send key that becomes a stop key while the agent works.
  Decisions, plans, and queued prompts stack on the composer, and a decision is
  the only thing in the pane drawn with the accent colour.
- Show what a subagent is doing. Claude and Codex write a spawned child's tool
  calls and messages to its own transcript; Warren now tails those transcripts
  and attaches every event to the child's stable identity (`subagentId`), with
  `parentCallId` linking the spawn call. A Session shows one row per subagent and
  the commands it is running, and a subagent's activity never changes the parent
  Session's status, attention, or turn. A child's pending question or approval
  is folded too, and would turn the parent row's dot orange, but no provider
  reports one today: Claude keeps no question or permission inside a subagent
  transcript, and Codex runs its subagent threads with approval disabled.
  Providers that keep no child transcript are unchanged.
- Use the name an agent CLI generates for its own conversation as the Session
  title. Codex, Claude Code, OpenCode, and Qoder all name the conversation they
  are running; Warren now reads those names (`threads.name` in Codex's thread
  store, the `ai-title` transcript record for Claude Code and Qoder, and
  `session.title` for OpenCode) instead of spending a second model call on the
  same exchange. A name the user set still wins, and a name the Host generated
  is replaced by the agent's own. Subagent conversations are never used: a
  delegated child is named after its task, not after the conversation on screen.

### Changed

- Polish the Web client's chrome. The sidebar and tab strips fade their scroll
  edges with a seven-stop non-linear alpha ramp instead of a two-stop cut, and
  where scroll-driven animations exist the fade follows the scroll offset itself
  rather than a fixed size pinned on at the first scrollable pixel. Structural
  chrome separators are true hairlines on Retina, compact controls press with a
  sampled spring, and keyboard focus draws the ring plus a soft accent halo. The
  sidebar list and both tab strips are single Tab stops now: the arrows,
  Home/End, and PageUp/PageDown walk them, and only the selected tab stays in
  the Tab order. The dark-only client's medium and semibold weights are nudged
  down to counter bloom.
- Shorten what a row reports to the width it has. A Session's activity line, a
  command's paths, and the Host's own generated titles are all cut for the
  sidebar now: a path keeps its last segment, a `--flag value` pair either
  becomes the object it names or goes away, a compound command keeps its first
  command, and a generated title is bounded by display width (about 30 latin or
  16 CJK characters) with the verb first. A title the user set, and a name an
  agent generated for its own conversation, are never rewritten.
- Unify the sidebar's time format and count vocabulary. Ages read
  `now / 5m / 2h / 3d / 2w` and then a date; durations read `18s / 3m / 1h`; a
  turn's counts rank edits, Git writes, commands, fetches, searches, and reads,
  with unknown tools folded into one `Used n tools`, and a read-only Git command
  counts as a read.
- Keep the Host's own title request as a fallback for every agent. When an agent
  names its own conversation it is given a 30-second grace period first, and a
  name that arrives later still replaces the Host's title for another minute;
  when an agent never names the conversation (or does not name its own at all)
  the configured LLM request runs exactly as before. The Settings switch now
  reads as the fallback it is: agents that name their own conversations always
  show that name, and the switch only adds a title for the agents that do not.
- Give every Session one name. The top bar, the sidebar row, a split pane's
  header, a tab, and the window title now resolve the same `SessionTitle`
  instead of each assembling its own: the user's name wins, then an Agent's own
  or generated name, then a `Claude Code` / `Codex` kind name, then a custom
  command's summary, then a shell's location. A shell's running command travels
  beside the title rather than inside it, so a tab no longer reads
  `npm run dev · warren`, and `CommandSummary` holds the shortening rule in one
  place for the surfaces that need a command. The top bar's title pill draws
  that command as a dim segment after the title, keeps the command whole by
  dropping it before it shortens the title, caps the title at 345 points so a
  long name still hugs its own width, and fades a title that overflows instead
  of adding an ellipsis. Clicking the title opens Rename Session…, Copy
  Command, Copy Path, and Open in Editor, and resting on it shows a detail card
  with the full command, directory, branch, and kind.
- Drop the verb from a shell row's second line. It says only the command now, in
  the monospaced face, so the running shimmer and the status dot carry the
  state; the command is shortened to the words a person would name it by
  (`npm run dev`, not `sudo npm run dev --package-path …`) by the same
  `CommandSummary` the top bar uses.
- Let a resting shell's row collapse to one line. Ten minutes after its last
  command ends, or right away if it never ran, a shell row drops to a 30pt
  line with its location and the time since it last did anything, and running a
  command brings the second line straight back. A failed command stays two
  lines until the Session has been looked at once, the collapse waits while the
  pointer is over the rail, and hovering the row shows the last command, exit
  code, full directory, and branch on the shared detail card.
- Make a section's add control a permanent part of its heading. Projects and
  Tasks always show the small grey `+` left of the fold arrow instead of
  revealing it on hover; a background Host keeps the bottom bar's Add host…
  rather than a second entry.
- Slide the selected plate between top-bar tabs. A Tab's selection is now the
  sidebar's `#1C1C1C` fill with a hairline border, and the plate travels to the
  newly selected Tab on the shared `WarrenMotion.selection` spring (a 120ms
  crossfade under Reduce Motion) instead of fading in place. The settings
  navigation and segmented controls reuse the same motion as they land. The
  tab track no longer sits in an outer capsule: the selected plate is the
  anchor, and its overflow is only the two edge fades, with no arrow buttons;
  a Tab's own title fades at its tail instead of ending in an ellipsis.
- Put the blocking dialogs on one container. `WarrenDialog` now owns the ground,
  the 20pt padding, the top-anchored position, the title block and the S/M/L
  widths (400 / 480 / 720); the rename prompt, the message dialog and the task,
  workspace and project delete confirmations draw inside it and carry their
  Return / esc / ⌘Return keycaps, so no dialog sets its own width.
- Draw settings in its own window. ⌘, opens one 860×620 window (min 720×480,
  position remembered) that can sit beside the terminal it changes, and the main
  window stays live. The navigation is 220pt wide with monochrome SF Symbols;
  the coloured page-header tile and the Back to app row are gone. A settings row
  is 44pt tall, a search result names its scope, and Terminal and Terminal
  Runtime link to each other. Settings' palette derives every value from the
  shared tokens now, so it can no longer drift from the rest of the app.
- Give a resting Agent row the Host's result sentence. At the end of a turn the
  Host asks its title endpoint for one past-tense line describing what the turn
  did (`Fixed the resize race, added 3 tests`) and stores it on the Session, so
  a resting row says what happened instead of `Edited 2 files`; when the
  endpoint is not configured or the request fails, the row keeps its counts.
- Give Settings the shared code chip and a real setup-script editor. `$1`,
  `$2`, and `WARREN_*` draw as one monospaced `WarrenDesktopCodeChip` with its
  caption beside it, and a project's setup script shows its first line (with
  `+N lines`) and an Edit… button that opens the L dialog holding the whole
  script.
- Merge the Launch Commands list. One row per preset carries its order, its
  visibility, and its command on a second monospaced line; clicking the row
  opens the command editor under it, and a browser preset says the Host
  launches it rather than showing an empty field.
- Put the editor choice in the Settings editor list. Each row carries the same
  white checkmark column a single-choice menu uses and clicking a row is what
  sets Open in Editor; a chosen colour card draws the same white ring a focused
  field uses instead of a heavier outline.
- Let a Launch Commands row be dragged onto another to reorder it, lifting the
  row being carried; a row that holds the keyboard also answers ⌥↑ / ⌥↓.
- Give the Relay connection row its on/off switch. Enrolling a Host keeps it
  enrolled; the switch only starts or stops the tunnel, so pausing a Relay no
  longer means resetting the enrollment. `relay.enabled` is the Host command it
  drives.
- Draw New workspace, New Task, the worktree importer, the Superset importer and
  the setup-script editor in the shared `WarrenDialog`, so every blocking flow
  shares one ground, one padding scale, and keycap buttons.
  The setup-script editor is now one component used from both the sidebar and
  Settings, so a project's script is edited in the same place either way.
- Give the AI Titles page the shared validated form. Its fields stay a
  page-local draft, a primary Save & Test saves and checks the endpoint with a
  spinner, a Test button (disabled until there is a draft) checks without
  saving, and the result sits beside the buttons.
- Keep the Relay invite and the LAN pairing PIN inline with a countdown bar.
  The invite's QR no longer opens a popover over the page, and both rows show
  how much of their window is left as a thin bar under the text.
- Rework the Terminal page's previews. The font preview keeps a fixed 132pt
  height so changing the font never reflows the page, the pane-title template
  fills its row and renders its result right under it behind a ↳, and the
  placeholder chips show only the placeholder (its description is a tooltip) so
  all nine fit in two rows.
- Use the app's own segmented control for the Usage range instead of the system
  one, so the chart does not borrow the platform accent.
- Size Tabs by the room the track has. A Tab is now 200pt wide when there are
  few and narrows evenly as more arrive, down to a 96pt floor; past the floor
  the track scrolls under its two edge fades and a `⌄ N` control lists every
  Tab so a scrolled-away one is still one click away.
- Put Public Access's state in a header row. A dot, the address it serves (or
  Not published), and a switch at the tail replace the separate status sentence
  and the Turn Off button that said the same thing.

### Fixed

- Stop the sidebar jumping under a shell row's hover card. The card sat on the
  menu layer's click-catching scrim, which took the pointer from the rail as
  soon as it moved: the card closed, every resting shell row collapsed, and the
  rows came back on the next move. Hover cards (the shell row's and the top bar
  title's) now draw without the scrim and never take the pointer, and a shell
  row's collapse and expansion animate the rows below it instead of only itself.
- Give the chrome's state changes their motion. Menus and hover cards fade in
  and out (their transition sat on a view inside the inserted layer, where it
  never ran); the sidebar's rows move when a Session opens or closes or a
  Workspace folds into the idle row; the controls that hovering reveals fade
  in, in the solo pill, project rows, section headings and the Host row; the
  solo pill grows into a shell's running command; the Editor tab grows into its
  close key; and the Hosts heading cross-fades to its count.
- Keep a Session's pane arrangement when its activity line changes. The
  projection copy that updates that line rebuilt every relationship by hand and
  left the pane groups behind, so an Agent step could erase the Host's split
  arrangements until the next roster snapshot.
- Stop truncating a public response when a route's delivery queue fills. Relay
  bounded that queue by frame count while the Host's flow control is counted in
  bytes, so a sender well inside its window could still overrun it: a gzip
  writer emits a few hundred bytes at a time, an 82 KB asset therefore arrives
  as hundreds of frames, and the 64-frame queue filled long before the window
  did. Filling it discarded a body frame and tore the route down, so a browser
  loaded a truncated bundle while the response still looked successful. A
  route's buffer is now bounded in bytes by the sender's whole window (the
  amount it is already allowed to have unacknowledged), and a per-route
  delivery goroutine hands frames to the consumer in order, so a full handoff
  buffer never stalls the tunnel or loses a frame.
- Install the managed agent hooks even when the agent CLI has never run, so its
  configuration directory does not exist yet. The installer only created
  Warren's own hook script directory and then wrote `hooks.json` into the
  agent's config directory, which failed with `no such file or directory`; the
  daemon logged a warning and ran without the hook. Codex, Claude Code, and
  Qoder were all affected, and the failure was invisible because every
  developer machine already had those directories.
- Stop binding an OpenCode Session to a session OpenCode created to delegate
  work. Every subagent task runs in its own child session, and Warren treated
  the newest `session.created` as the conversation the terminal was in, so a
  subagent re-pointed the binding at the agent's internal work: the projected
  conversation, the activity overlay, and the Session title all followed the
  child. The bind plugin now ignores a child session (`parentID`), discovery
  only offers root conversations, and a binding that already names a child is
  repaired to the conversation that owns it rather than discarded.

### Removed

- Remove Terminal Groups, the Host-owned containers (default `Inbox`) for
  standalone shell Sessions. Every Session now belongs to a Workspace. The
  `terminal-group.*` methods are gone, the roster and `roster.delta` no longer
  carry `terminalGroups`, and Session and Pane Group records drop
  `terminalGroup` and `scope`. `session.create` requires `workspace` with no
  default-group fallback, and `session.move`, `pane-group.create`, and
  `browser.session.create`/`list` take only `workspace`. The CLI drops the
  `warren terminal-group` resource and every `--group` flag, and
  `warren session create` requires a Workspace. The Web client, search (`g:`
  and `group:` prefixes), and docs drop the group surface, and the Raycast
  extension, whose only command opened a shell in a Terminal Group, is removed.
  [RFC 0003](docs/rfc/0003-terminal-groups.md) is marked withdrawn.

### Release notes

- The JSON control protocol remains at 4.0 and this release migrates no state.
- Terminal Groups are removed, which is a breaking change for clients and
  scripts: `session.create` requires a `workspace`, the `terminal-group.*`
  methods and every `--group` flag are gone, and the roster no longer carries
  `terminalGroups`. Update clients and scripts to this release.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.25.0] - 2026-10-12

> Minor release: adds an opt-in Translucent Window material to the Desktop, so
> the window itself can carry one Ember coat over the desktop, and stacks a
> Conversation's pending work on the composer while it is on. The JSON control
> protocol remains at 4.0 and this release migrates no state.

### Added

- Add an opt-in Translucent Window switch under Settings > Appearance, off by
  default. With it on the main window is the material: a behind-window blur with
  one translucent coat of the Ember background drawn at the root. Regions
  (sidebar, top bar, tabs, preset bar, panes, inspector, conversation timeline,
  settings) stop painting their own ground, raised surfaces (composer, cards,
  inputs) take the same Ember tone made denser, and floating surfaces add an
  in-window blur. Terminals paint no default background, so the coat (the
  terminal's own background color) shows through and OSC 11 still reports what
  is on screen.
- Stack a Conversation's pending work on the composer while the preference is
  on: a dismissible problem banner, the decision dock, and one raised panel
  carrying the plan and the queued follow-ups, which can be edited back into the
  composer or dropped. The transcript scrolls beneath the stack, a sent message
  can be brought back into the composer to edit and resend, a long message folds
  after eight lines, and an empty Conversation names the workspace it will work
  in.

### Changed

- Name the setting Translucent Window, and let the arrangement it turns on follow
  the preference rather than the window material, so Reduce Transparency keeps
  the layout while forcing the window back to opaque. With it off nothing
  changes.

### Fixed

- Bind a fresh Agent to its hook-reported transcript before the file exists.
  Claude creates its JSONL only with the first prompt, so a new Session had no
  timeline until then and clients kept showing it as starting while the TUI was
  already usable. When the SessionStart binding names the conversation the
  Session was started with and nothing else is bound, the Host now trusts the
  reported path; the watcher already retries a missing file. A switch to another
  conversation still waits for its file.
- Pair Claude queue rows instead of reopening delivered prompts. Claude writes a
  `queued_command` attachment when a queued prompt is delivered, after its
  dequeue/remove row. It was projected as an enqueue that nothing ever cleared,
  so idle conversations showed queued messages. Queue rows carry no item
  identity, so the parser now numbers each enqueue and resolves dequeue (front)
  and remove (by content) to that queueId.
- Lift a worktree row's title to the project foreground only while the row is
  active.

### Release notes

- The JSON control protocol remains at 4.0 and this release migrates no state.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.24.0] - 2026-10-08

> Minor release: redraws the Desktop Inspector's diffs in one text view, so a
> large diff lays out in one pass instead of drawing every row at once, and
> tightens the branch card. The JSON control protocol remains at 4.0 and this
> release migrates no state.

### Changed

- Tighten the Inspector's branch card. Upstream and the branch's standing on the
  main line fold into one quiet line under the branch name, the pull-request row
  shrinks to a single line, and a drawn branch mark replaces the SF fork arrow in
  the card and the header.

### Fixed

- Draw the Inspector's diffs with one text view at fixed row heights. SwiftUI
  rows inside the horizontal scroller could not be lazy, so opening a large diff
  laid out every row at once (about 820ms for 1,500 lines) and left blank gaps
  where estimated row heights met real ones. A vertical swipe now goes to the
  Inspector's list, and Copy takes only the code.
- Keep code from showing through the line-number gutter, index line starts once
  per edit instead of recounting the file on every scroll frame, and build the
  Files tree's change map once per render rather than once per row.

### Release notes

- The JSON control protocol remains at 4.0 and this release migrates no state.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.23.0] - 2026-09-29

> Minor release: adds ACP (Agent Client Protocol) Sessions and one Conversation
> surface for every Agent across Desktop, Web, and iOS, an Inspector beside the
> Desktop terminal for changes, history, and files, and a rebuilt iOS
> navigation. The JSON control protocol remains at 4.0 and the Host state schema
> stays at 4; the Host advertises two additive capabilities,
> `agent-config-v1` and `agent-streams-v1`, and this release migrates no state.

### Added

- Drive Agents over the Agent Client Protocol (RFC 0023). An ACP Session has no
  PTY: the Host launches the provider's ACP server through the login shell and
  translates `session/update`, permission requests, and prompt results into the
  canonical Agent events, and the conversation survives an agent crash or a Host
  restart through `session/resume` or `session/load`. An agent runs in a
  detached holder (`warren-headless --acp-hold`) that owns its stdio, so a Host
  shutdown detaches instead of killing it and the next Host attaches again
  without `initialize` or `session/resume`, adopting a prompt still running. The
  CLI creates one with `--agent-handler acp`.
- Open an ACP Session in one Conversation surface on all three clients: the
  prompt as a trailing bubble, one collapsed work trail per turn, reasoning on
  demand, the answer as the only full-contrast text, an edited-files card, and a
  decision dock above the composer as the one place that asks for attention.
  Chat and terminal Agents share the view, and the new-session sheet offers Chat
  or Terminal for Claude, Codex, and OpenCode; Desktop Settings > Launch As sets
  Terminal, Chat, or Ask each time.
- Publish the agent's config selectors (model, mode, effort) as one complete
  snapshot under `agent-config-v1`, and accept `agent.config.set`. A client that
  negotiates it gets a model and mode menu, and ACP `terminal/create` is backed
  by a visible terminal Session whose PTY process is the command itself, linked
  from the tool step and removed on release or when the agent goes away.
- Hand an ACP conversation off to a resuming terminal Session: `session.handoff`
  closes the chat's agent process, waits for it to exit, and replaces the Session
  with a TUI Session that resumes the same provider conversation
  (`claude --resume`, `codex resume`, `opencode --session`), taking the chat's
  tab position, panes, and pin. No agent process can start for the chat meanwhile.
- Keep every running Agent Session current in the background. iOS and Desktop
  negotiate `agent-streams-v1`, so one connection keeps a stream per Session it
  subscribes to and can release one with `agent.events.unsubscribe`, instead of
  each subscribe replacing the last.
- Draw plan proposals as their own card. Codex `<proposed_plan>` blocks and
  Claude `ExitPlanMode` project to one proposed Plan whose result settles it as
  approved or rejected, keeping the user's feedback on the card after a
  rejection. Codex's "Implement this plan?" picker is mirrored from the rollout
  as a confirmation with its three rows and answered from a client, and Claude's
  `AskUserQuestion` picker is driven through the PTY.
- Add an Inspector beside the Desktop terminal (⌥⌘B) with Changes, History, and
  Files: the branch against its upstream and main with inline numbered diffs, a
  commit box, the commits not yet on main, a pull-request creation flow, and the
  checkout as `git ls-files` sees it with a light native editor. Swift clients
  get the matching `git.panel`, `git.diff`, `git.commit`, `git.push`, `git.pull`,
  and `git.pr.create` calls.
- Notify on iOS when a running Agent Session needs approval or input, fails, or
  finishes a turn, only while the app is not active. Tapping a notice opens its
  Session, and the notice carries the request itself or the turn's outcome, the
  Host-measured duration, and the last reply.
- Carry the latest config, plan, context, and commands events with every history
  page through a `stateEvents` field, so a client that opens a long conversation
  still shows its model, mode, and plan.

### Changed

- Encode Agent activity as one mark all three clients share, and draw it as a
  dot everywhere. Motion means work is progressing, so only `working` pulses and
  a halted Session stops; color says what a state asks of a person, so the
  actionable tier (`approval`, `input`, `unnamed`, `failed`) takes the attention
  hue; an attention payload outranks the lifecycle it arrives with, and `failed`
  outranks attention. Four near-copies of the priority ladder (the Desktop
  projection, the Desktop command palette, the iOS search index, and the Web)
  collapse into one table, and `DESIGN.md` §8.2 states the rules.
- Treat a finished turn as a completion notice rather than a steady state:
  `ready` means "this just finished" and stops being drawn once you have looked
  at it, device-locally and persistently, and retires itself the moment the
  Agent works again. Only `ready` is acknowledgeable. `exited` is no longer
  drawn at all, and the status is unchanged for search and `is:` filters. The
  word is "Done" rather than "Idle", and the working pulse is quieter at 2.4s
  with a 0.26 peak.
- Rebuild iOS navigation on native chrome: the platform navigation bar and
  inset-grouped lists replace floating circle buttons and shadowed cards on
  Home, Projects, Workspaces, Hosts, Settings, and the sheets. Home groups
  Sessions into Needs You / Working / Recent, and the connection dot alone
  carries a lost connection instead of an Offline card.
- Quiet the Conversation: 13 pt type at about 1.6 leading, semibold only where
  Markdown asks, inline code on a visible wash, tighter headings, wrapping
  tables, and copy plus time as one small footer. The controls move into the
  composer, and a message written while the Agent works is queued, and can be
  taken back, instead of refused.
- Send a queued Agent message once the Agent is ready even after leaving its
  Session, read from the roster for Sessions that are not open, instead of
  holding it until the Session is opened again.
- Set each Desktop Host on a tinted plate with a hairline where plates meet, and,
  when a Host is collapsed, report its project count and the most actionable
  Agent mark so folding never hides a request.
- Say when an open iOS Session is behind, failed to update, or offline, with a
  visible catch-up, a retrying subscribe, and a Reconnect action, and pick the
  route on resume instead of after a failed reconnect.

### Fixed

- Present the local part of the Git panel within seconds: status, log, and
  branches are re-read in the background after two seconds, so files an Agent or
  editor changes appear in the Inspector and the Web panel, while the network
  fetch and pull-request lookup keep the five-minute clock. A fresh branch is
  reported as having no commits beyond main rather than as merged.
- Keep the Desktop terminal mounted when the Inspector or the embedded editor
  opens or closes by holding one split whose trailing region is optional, so the
  toggle only changes widths and no longer releases focus or blanks the pane.
- Reach the local daemon at the address it is launched with instead of always
  `127.0.0.1:8789`.
- Fail a half-open socket on a probe deadline, let `probeConnection` and
  `reconnectNow` end a backoff wait, and probe every Host connection (Desktop
  included) on wake and after a network path change. A resume probe sends a
  fresh app ping and waits for its own pong, so buffered frames cannot call a
  dead socket healthy.
- Fall back from a dead direct route to Relay once it stays down past the settle
  grace, and dial a new route alongside a live one, taking over only after it
  authenticates.
- Keep a turn working when one of its tools fails; only an error event or an
  error stop reason fails a turn now.
- Project Claude `TaskCreate`/`TaskUpdate` and Codex `tools.update_plan` inside
  exec scripts to the Todo and Plan events, drop Claude thinking blocks that
  carry no text, and give Host-recorded `interaction.resolved` and
  `interaction.expired` rows a complete envelope so Web does not drop the
  history page that holds one.
- Give the Agent history its own per-session lock so a slow journal read cannot
  delay live terminal frames, cap the Agent journal WAL file at 64MB after each
  checkpoint, and drop a duplicate agent event journal index.
- Fix the iOS notice tap that aborted the app (a completion handler called off
  the main thread), stop Relay from rejecting the iOS invite exchange, and fix
  the Web blank page on first render from a state read before it existed.
- Keep the workspace name readable in the Web mobile header, open a conversation
  at its latest turn, and hide the composer placeholder while an IME composes.

### Release notes

- The JSON control protocol remains at 4.0 and the Host state schema stays at 4;
  this release migrates no state. The Host advertises two additive capabilities,
  `agent-config-v1` and `agent-streams-v1`, and a client that does not negotiate
  them behaves as before.
- ACP requires the provider's ACP server reachable through the login shell, and
  an ACP Session has no PTY, so terminal attach and read are refused on it.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.22.0] - 2026-09-23

> Minor release: adds Warren Browser, a Host-owned Chromium Session an Agent can
> drive, and gives both clients one shared way to report a connection. The JSON
> control protocol remains at 4.0.

### Added

- Add Warren Browser (RFC 0022). A browser Session owns a Chromium process instead
  of a PTY, and an Agent drives it through 21 actions over the new `browser-v1`
  capability, a `browser.*` RPC surface, an HTTP viewer page and frame stream, and
  a `warren browser` CLI. Frames carry their own `browserFrame` binary kind so an
  encoded still never reaches a VT parser, and each Session keeps its own profile
  directory. `session.create` refuses `kind = "browser"`; a browser Session is
  created through `browser.session.create`.
- Make the browser a Desktop pane. It is an ordinary Tab that takes part in the
  existing split, drop, maximize, and pane-group paths, with a Browser preset in
  the command bar and a WKWebView viewer that reports its own viewport. A browser
  Session has no PTY, so the visible-screen set keeps dropping browser leaves.
- Drag a Session row out of the sidebar tree into a pane, so rich mode can put a
  Workspace's other Sessions beside the one on screen.
- Keep a sent message on screen until the timeline owns it. Both clients hold an
  `accepted` state between the Host's receipt and the provider's echo, matched
  through the new `agent-causation-v1` capability, which stamps the sending
  `commandId` into `causedBy`; without it the clients fall back to oldest-first
  text matching.
- Persist the unsent message queue per endpoint and session on both clients, so a
  tab close or an app relaunch no longer discards messages the user typed or the
  Host had already accepted.
- Grow the iOS composer for wrapped and pasted multi-line drafts, and report why
  LAN discovery is unavailable instead of showing an idle LAN.
- Tell an established client why its Host went away. A Relay route teardown now
  hands each client the same `host_offline` payload a fresh refusal carries, with
  the Host's name and last-seen time.
- Keep the LAN advertisement aligned with the Host's current addresses, and
  publish the system local host name with a `.local` candidate first.

### Changed

- Report connection state through one presentation layer both clients share:
  `live`, `settling`, and `interrupted` with a 1.2s grace. Sub-second flaps no
  longer paint a red banner, while an absent Host is still reported at once.
- Prove liveness to the Host. iOS advertises and sends `app-heartbeat-v1` pings,
  and all three Relay hops count any inbound frame as liveness rather than only
  pongs, so a tunnel streaming output is no longer reaped mid-session.
- Run Agent turns through a per-session ordered dispatcher on the Headless
  reader, so a slow turn no longer delays the application heartbeat while two
  turns for one session keep the CLI's arrival order.
- Attenuate Swift's reconnect backoff with the same ±20% jitter as Web and the
  Host connector, and share one 30s stability window instead of 10s against 60s.

### Fixed

- Acknowledge every screencast frame so the stream does not stall, recover a page
  target that dies under a running Chromium, and render the live view at the
  density the viewer reports. Scroll deltas follow CDP's sign convention in the
  CSS pixels the Host was asked for, and the viewer reconnects with a keepalive
  ping instead of sitting on its startup notice.
- Upgrade the browser frame stream without `permessage-deflate`, which WebKit
  offers and then rejects with an abnormal close.
- Resolve `CausedBy` as a late-bound annotation instead of part of event
  identity, so a transcript re-parse after a provider rebind no longer drops a
  batch, and tighten the echo matcher so a longer message cannot claim a shorter
  pending one.
- Decode a denied `AskUserQuestion` whose `toolUseResult` is a plain string, so
  the interaction reaches its terminal state instead of staying pending.
- Derive sided modifier flags for remapped keyboards, and drop only pure control
  commits when re-encoding AppKit control keys.
- Stop the iOS Agent view from rescanning the transcript for every row. A body
  pass that cost 4.9s at 1200 events is now stored reads plus one derivation per
  refresh.
- Let a long pane title truncate instead of pushing the sidebar's leading edge
  off screen, and stop reserving the editor's width while the editor is closed.

### Release notes

- The JSON control protocol remains at 4.0 and the Host state schema is unchanged;
  this release migrates no state.
- Warren Browser requires a Chromium the Host can launch, and only a local
  endpoint can render the viewer, so the Desktop preset is offered locally and a
  remote Host drops it.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.21.0] - 2026-09-20

> Maintenance release: repairs stale Agent hook entries and keeps the embedded
> editor's live web views in sync with appearance changes. The JSON control
> protocol remains at 4.0.

### Fixed

- Normalize every Warren-owned Agent hook entry for an event and keep exactly
  one, removing stale comment-form duplicates while preserving user entries and
  the first owned entry's matcher. Manual Claude overlays no longer lose their
  provider argument or get mislabeled as Codex after a restart.
- Reload live embedded editor web views after an appearance change so code-server
  picks up the selected theme without losing open tabs or edits; settings,
  injected scripts, and page chrome now move together.

### Release notes

- The JSON control protocol remains at 4.0 and the Host state schema stays at 4;
  this release migrates no state.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.20.0] - 2026-09-20

> Minor release: adds a complete light appearance to the Desktop, Terminal,
> TUIs, and embedded editor, and tightens terminal focus and pointer delivery.
> The JSON control protocol remains at 4.0.

### Added

- Add a client-local appearance setting with System, Light, and Dark choices.
  The new Ember Paper palette covers the Desktop chrome, terminal ANSI colors,
  TUIs, and the embedded editor, and switches live with the selected appearance.

### Changed

- Make the terminal and its TUIs follow Warren's selected appearance, including
  Ghostty's bold and contrast behavior, OSC color answers, and the editor's
  embedded workbench theme.
- Describe the current CLI surface in its own help. The top-level list omitted
  `session panes` and spelled the removal action `delete` while every other
  resource and the `session` help spelled it `remove`; the `agent` help offered
  five providers where `agent create` accepts six, and named neither
  `--agent-handler` nor `--chars`; and the `session` help credited Agent support
  to four providers. Both removal spellings still work.
- Define a Pane as Host state in the glossary. RFC 0020 moved the split
  arrangement onto the Host, but the glossary still called a Pane a device-local
  region that is "never Host state", so it contradicted `warren pane` and the
  roster it reads. Pane Group and Active Pane Group now carry the ownership
  split, and Tab points at the client-model side of it.

### Fixed

- Deliver terminal pointer, resize, and text callbacks through the live surface
  path, so focus answers where the keyboard actually is and returns to a
  Terminal that kept its pane.
- Recover an embedded editor region after its model stops, keep its workspace
  and cursor registrations current, and prevent its row badges from overlapping.

### Release notes

- The JSON control protocol remains at 4.0 and the Host state schema stays at 4;
  this release migrates no state.
- Appearance is client-local and existing installations remain Dark by default;
  System and Light are opt-in from Desktop settings.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.19.0] - 2026-09-18

> Minor release: mounts the embedded editor as a region beside the Terminal
> instead of a page that replaces it, and gives iOS taps a visible
> acknowledgement with bubbles sized to the screen. The JSON control protocol
> remains at 4.0.

### Added

- Mount the embedded editor as a region beside the Terminal (RFC 0021). The
  editor used to be a whole-page content mode: opening it parked every terminal
  surface, reported an empty screen set, and took the preset bar down with the
  layout. It is now one code-server surface in a region beside the Terminal,
  split by a single Warren divider, and the Terminal stays mounted and
  subscribed.
- Open the editor per Workspace, durably on this Mac: a marker keyed by Endpoint
  and Workspace records that the editor is open and which document was left, and
  is folded into each Host's active set so an editor-only Workspace survives the
  `Active only` filter without inventing a Session or a Tab. Closing clears the
  marker, so one close is enough, and the superseded content mode's persisted set
  migrates into markers. The IDE control is both the entry and, while lit, the
  exit; a marked Workspace also grows a rail entry, offered only by the current
  Host's tree because the marker is per Endpoint.
- Acknowledge taps on iOS. Every tappable surface used `.buttonStyle(.plain)`,
  which draws no pressed state, so a tap changed nothing on screen while the
  client waited on a Host round trip; `IOSPressableStyle` now dims under the
  finger in two registers: rows and transcript blocks dim only, while floating
  chrome circles and capsules also settle toward the finger. The scale is
  dropped under reduce motion and the dim stays.

### Changed

- Size iOS transcript bubbles to the screen. The measure was a fixed 345pt,
  which wasted about 60pt per line on a Pro Max, narrowed iPad text to a band
  inside a 720pt container, and on a 375pt phone filled the column exactly,
  erasing the trailing gap that tells sender from receiver. It is now a fraction
  of the column, calibrated at 0.89, and the viewport is measured once at the
  transcript's own `GeometryReader` and handed down through the environment, so
  bubbles no longer re-measure every scroll frame.
- Open the Terminal and the editor on even halves. code-server's editor part
  reports a hard 220pt floor, and Warren reserves 180pt beside it for the
  Explorer rather than the ~300pt code-server opens at; code-server keeps its
  sidebar width in its own workbench state, so the user's own drag is what
  persists.
- The 22 RFCs now have an index with a status vocabulary, an active table, an
  archived table, and the metadata block a new RFC starts from. Three RFCs that
  describe no current behaviour moved to `docs/archive/rfc/`, which frees 0011
  for the active per-session process inventory, and the six links pointing at
  them are repaired in both directions. The README no longer lists
  `docs/relay-http.md` twice, no longer recommends the abandoned RFC, no longer
  explains the 0.12.0 protocol migration, and keeps its build path contiguous by
  moving the Raycast and Relay walkthroughs to the documents that own them.

### Fixed

- Register a semantic node's action as a stable trampoline. The recorder
  registered the action on appear, so a control whose behaviour depends on state
  kept performing the direction it was born with; re-registering from `onChange`
  is not enough, because it delivers the closure from the update that observed
  the change.

### Release notes

- The JSON control protocol remains at 4.0 and the Host state schema stays at 4;
  this release migrates no state. An editor that was open in the retired content
  mode is migrated into a marker and opens as a region.
- The editor region is deliberately not a Host pane leaf. RFC 0020 requires every
  Host pane leaf to name a running Warren Session, and the region has no PTY,
  lifecycle, input lease, or Host ownership, so the Desktop composes the terminal
  tree and this region at the content boundary. Expect the region to follow the
  Desktop's layout rather than a Host-owned arrangement.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.18.0] - 2026-09-18

> Minor release: makes Usage count each billable model call once and derive
> cost on read, replaces host-scoped pairing links with opaque invites, prunes
> the Host's canonical journal, and removes the stalls, mislabelled waits, and
> guessed states that sat between a client, a Host, and a Relay. The JSON
> control protocol remains at 4.0.

### Added

- Prune retired Agent streams from the Host's canonical journal. The journal grew
  without bound (`agent-journal.db` reached hundreds of megabytes of history no
  client could read), so a background sweep removes streams no Session refers to,
  retaining one exactly while its Session is in the roster plus a 24-hour grace,
  deleting at most 2000 rows per step, and releasing freed pages with bounded
  incremental auto-vacuum. Pending and unknown command admissions are never
  pruned, and a Host that rebuilds Usage from the journal itself refuses to sweep
  rather than drop spend it cannot re-derive.
- Bind live Codex Sessions from every profile home. A Session running under a
  profile-specific `CODEX_HOME` writes its rollout outside the primary sessions
  root, so it never had a live transcript at all; the profile roots are searched
  only after the primary root misses.

### Changed

- Pairing links are opaque invites only. The retired host-scoped
  `/h/<host>/#t=<code>` form only duplicated the Host identity in the path, so
  the Relay's exchange route, the body ticket fields, and the Host's acceptance
  of a host-scoped link are gone; a link or bare invite id pasted into the invite
  page is resolved client-side. An already-issued host-scoped link no longer
  works.
- A Relay route and a Host identity are two different ids. iOS kept both in one
  field, so LAN pairing and discovery overwrote the Relay record id and every
  Relay connect failed as unauthorized; an endpoint now stores `relay_host_id`
  with a legacy fallback, Relay URLs are built from it alone, and an opaque
  invite repairs an endpoint written before the split by matching the single
  legacy Relay route on that Relay URL.
- A Host paired over Relay alone adopts the identity a verified LAN probe
  reports, so it can use the direct route and show its Host ID. A probe may
  supply a missing identity but never replace a known one.
- The Host rotates `headless.log` while it runs. The documented 5 MB bound was
  checked only when the log was first opened, so it applied to the previous
  run's file and a long-running daemon grew the log without limit. Rotation now
  keeps a single `.1` generation and never closes the live handle before its
  replacement exists.
- Installing Warren stops a running app from any bundle path. Detection matched
  only the repository root and `/Applications`, so an app running from a
  worktree was left untouched while `/Applications/Warren.app` was replaced.
- `scripts/verify.sh` runs the WarrenIOS package tests as well, and
  `install-ios.sh` reports devicectl's own launch result instead of always
  printing `Launch requested`.

- The Usage panel shows where the money went, not only where the tokens went.
  The two shapes disagree by an order of magnitude: over local history cache
  reads are 94.4% of tokens but 44.2% of spend, while fresh input is 5.1% of
  tokens and 41.6% of spend; so each class now carries its share of cost beside
  its share of tokens, and the range overview gained the composition it never had.
- The intraday curve can be filtered to one Agent or model. The Host sends its
  5-minute buckets split by Agent and model, so the existing filters narrow the
  curve instead of only tinting a chip and changing nothing; the busiest local day
  carries 462 such rows.
- The Usage panel explains an incomplete amount where the amount is, naming the
  models it could not price and the Agents that report no tokens, instead of a
  bare "≥" prefix with a footnote at the bottom of the page. The per-call average
  divides by the calls that were actually priced, reasoning tokens are shown as
  the share of output they are, and rebuilding Usage reports what it replaced,
  including how many repeated measurements it collapsed.
- The Usage panel says how long ago its figures were rebuilt, and which Agents
  that rebuild covered. Rebuilding is the only thing that corrects historical
  counting, so numbers a parser from an earlier release produced look exactly
  like current ones; a projection that has never been rebuilt now says that too.
- The intraday curve draws only the hours that carried work. A day's activity
  rarely spans midnight to midnight, so a fixed 24-hour axis spent most of its
  width on a flat zero line, over half of it on a typical local day.
- The Usage panel reads tokens and cost as the two things it measures, and says
  less about both. Token totals now sit at the same rank as spend rather than
  below it, each token class shows its amount beside its count, and the captions
  that explained how cost is derived, that a calendar shows daily activity, or
  that a click opens a day are gone: none of them told anyone anything the
  numbers beside them did not. The breakdown cards also stop absorbing spare
  height, which had grown ~600pt of empty background under three short lists.
- The day range control is gone from the single-day Usage view, where every
  option was inert: that surface's strip, curve, and breakdowns all describe one
  day, so switching 7d/30d/90d/Year changed nothing visible and read as a broken
  control. It stays on the overview, which is the range.
- The Host compresses its Relay uplink, and every WebSocket write on the Relay
  path is compressed by size rather than globally. The Host dialer never offered
  permessage-deflate, so output crossed the Mac's upstream link verbatim even
  though a repeated log line deflates by more than 100x. Browsers did negotiate
  compression, which meant the opposite problem: a keystroke echo of one byte was
  deflated into eight. Frames below 1 KiB are now sent as-is.
- An authenticated client that is waiting for its Host says so. Relay holds the
  socket while it waits for an absent Host, and the copy claimed
  "Authenticating…" for that whole window; after three seconds it now reads
  "Waiting for Mac…", naming the Host when it is known.
- Relay forwards each client stream in both directions independently. Host
  output and client input shared one loop, so every keystroke waited behind the
  current downstream WebSocket write and its window update; on a slow phone
  connection that turned into visible typing lag while the terminal was
  printing.
- A Relay control stream now queues up to 1024 frames bounded by 8 MiB instead
  of 64 frames. Control frames are not charged against the per-stream credit
  window, so a burst of build or log output could overflow a 64-frame queue and
  disconnect a client that was merely draining slowly. Public HTTP routes keep
  the shallow queue their credit window already bounds.
- A client that connects while its Host is away now waits up to 15 seconds for
  the Host to return instead of being told immediately that the Host is offline.
  A wake from sleep, a daemon restart, or a Relay restart is usually invisible;
  when the Host really is away, the error carries a `host_offline` code, the
  Host name, and its last-seen time, and the Web client renders that as
  "Mac is offline · last seen 3 minutes ago". The window is bounded and
  configurable with `WARREN_RELAY_HOST_PRESENCE_WAIT`.
- The Web client bounds the wait for its welcome message at 25 seconds. Relay
  can hand a client a Host tunnel it has not yet noticed is dead, in which case
  the auth frame lands in a socket buffer and no welcome ever arrives; that
  showed as a spinner until Relay's own 75-second read deadline expired.
- The Host connector resets its reconnect backoff after a connection that stayed
  authenticated for at least a minute. A normal disconnect returns an error, so
  a daemon that had been connected for hours kept escalating toward the 30-second
  ceiling and a waking phone found its Host still offline.
- Web and Desktop clients reconnect on the events that invalidate a pending
  backoff wait instead of sitting it out: network changes, returning to the
  foreground, and wake from sleep. A socket that still reports itself as
  connected is probed immediately rather than after a full heartbeat interval,
  because an OS-frozen socket looks alive until the first write fails.

### Fixed

- The rich sidebar's session rail lights only for a pointer that moved onto the
  group, or for the workspace the center is showing. The rail used to answer the
  tracking area's enter, which AppKit also sends when a scroll slides a group
  under a resting pointer or rebuilds the area, so rails lit for scrolls and
  layout passes nobody had pointed at. The move is now the only thing that
  lights the rail; a missed exit can no longer leave one stuck lit, because the
  exit stays live and takes the group dark as it scrolls away.
- Usage counts each billable model call once. The same call is routinely observed
  more than once: pi attached one message's token counts to every content block
  it produced (inflating pi totals 1.91x against local sessions), a resumed
  conversation copies its whole history into a new transcript (1.07x for Claude,
  1.14x for Codex), and a rebuild re-reads files the live watcher already
  consumed. Adapters now stamp each measurement with the provider's own call
  identity, and the Host records those identities durably, so a repeat is
  recognized across transcript files, streams, processes, and rebuilds.
- The Usage panel's day totals and its intraday curve can no longer disagree.
  They were two stored projections of the same fact and only one of them had a
  recovery path, so the same day answered differently depending on which surface
  read it, by 12x on one local day. Days are now summed from the 5-minute
  buckets.
- Costs are derived from tokens and the current price table on every read
  instead of being cached in the database. The cached column was refreshed only
  when an in-memory flag said it was stale, so a Host restart left whole days
  reading as $0.00 while their tokens were intact.
- Rebuilding Usage no longer clears providers it cannot re-read. It deleted every
  provider's aggregates but only enumerated Claude and Codex transcripts, so one
  rebuild silently zeroed all pi spend. pi transcripts are now enumerated, and
  the delete is scoped to what is actually being replaced.
- Usage counts Codex history from every profile home, not just the primary one.
  Tools that run several Codex accounts side by side give each profile its own
  `CODEX_HOME` under `<home>/profiles/<name>`, so a profile keeping its own
  sessions directory held spend nothing enumerated. Profiles that link their
  sessions back to the source home are still read once rather than twice.

- The Usage panel's Agent and model filters act on the surface they are shown on.
  The scope was read from whether the Host had named a detail day, which it does
  by default, so filtering the range overview silently replaced the range total
  with the latest day's while the list the filter came from still described the
  range. A filter naming something with no activity in scope now says so instead
  of falling back to the unfiltered figure.

- Resume the websocket ping continuation only once. URLSession can invoke a
  `sendPing` completion twice when the task is cancelled while the ping is in
  flight, and the second `resume` trapped the process with SIGTRAP; every
  `WarrenIOSApp` crash log from Aug 31 through Sep 17 faulted there during Relay
  reconnects.
- Claim Agent control without waiting for capability negotiation. A freshly
  created Agent Session advertises an empty capability set until its provider
  handle is ready, and the client read that transient denial as a hard failure,
  reporting "Agent control is unavailable while the Host is offline" for the
  first seconds of every new Session.
- Fix the iOS terminal shortcut bar theme and keyboard dismissal, index roster
  lookups so list pages stop re-deriving from the whole roster, and skip equal
  `@Published` writes so a repeated wire frame no longer republishes to every
  observer.
- Guard the journal prune and space reclaim against a closed store instead of
  dereferencing a nil handle.

### Release notes

- The JSON control protocol remains at 4.0 and the Host state schema stays at 4;
  this release migrates no state. A host-scoped pairing link
  (`/h/<host>/#t=<code>`) is no longer accepted, so reissue an opaque invite for
  a client that still holds one.
- The Host prunes retired Agent streams, but a deleted Session's conversation is
  not reconstructible, because deleting it removes the binding that locates the
  provider transcript. Back up `~/.warren` before upgrading a Host you rely on.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.17.0] - 2026-09-16

> Minor release: removes the Agent `stalled` activity and the `warning` attention
> kind, so Agent state means only what a provider explicitly reports. The JSON
> control protocol remains at 4.0.

### Removed

- Remove the Agent `stalled` activity. A transcript that only grows at message
  and tool boundaries cannot separate a long-running tool from a hung turn, so
  the 30-second grace-period warning fired on ordinary work and withheld client
  input. Agent activity is now `ready | working | blocked | failed | exited`,
  and `attention` is created only by an explicit provider input or approval
  observation. The Desktop, iOS, Web, and CLI clients drop the state as well;
  an activity value they do not know renders no indicator and no message.
- Remove the Agent `warning` attention kind, which only ever carried the
  `stalled` warning. `attention.kind` is now `input | approval`; a client that
  receives an unknown kind renders no banner.

### Release notes

- The wire vocabulary loses two values but stays compatible across a rolling
  upgrade, and the protocol remains at 4.0 with no state migration: a Host that
  still sends `stalled` or an unknown attention kind renders no indicator and no
  banner on an upgraded client instead of an error, and an upgraded Host never
  sends them.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.16.1] - 2026-09-16

> Fix release: rich mode's pane bar draws only the panes on screen, so a visit
> to a Session outside the layout no longer pins a split group to the top chrome.
> The JSON control protocol remains at 4.0.

### Fixed

- Stop the pane bar from pinning a split group on the top chrome in rich mode.
  The sidebar already lists Sessions there, so the bar now draws only the panes
  on screen: visiting a Session outside the layout no longer keeps a group for
  panes the user cannot see. Compact mode keeps the group on the strip, where it
  is the only way back into the split.

### Release notes

- The JSON control protocol remains at 4.0 and this release migrates no state.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.16.0] - 2026-09-16

> Fix release: restores the Desktop's pane-group writes, which 0.15.0 dropped
> because the Swift client never advertised the `pane-groups-v1` capability, and
> repairs the split-adoption path that made a scope's second split revert or land
> on the wrong pair. The JSON control protocol remains at 4.0.

### Added

- Keep the sidebar rail lit for the workspace the center is showing, so the tree
  marks the live workspace even with no pointer on it.

### Changed

- Keep the pane bar's group on the strip while another Session is visited, so the
  strip stays the way back into the split instead of hiding the group.
- Keep the sidebar's content column on the rail when the rail narrows; the
  build-provenance marker reserved a fixed slot and refused to compress, and
  centring that over-wide column pushed every row's leading text off the window.

### Fixed

- Advertise `pane-groups-v1` from the Swift transport client, so the Host's
  negotiated capability set includes it and the Desktop can create, split,
  rename, move, and remove arrangements again. Capability negotiation is an
  intersection and 0.15.0 shipped only the Host-side advertisement, so every
  pane-group write from the Desktop was gated off and silently dropped while
  CLI-driven layouts kept working.
- Keep pane groups through a projection copy: `reorderingTabs` and
  `withConnectionState` rebuilt the projection field by field and omitted
  `paneGroups`, so the Tab move that ends a split emptied them and the following
  tree commit could not find the scope's existing group. A second split in the
  same scope could therefore never land.
- Stop a stale roster from collapsing a split in flight, and split the Session
  the user aimed at instead of a stale pane: drop a scope's local tree when the
  Host owns no group for it and nothing is in flight, and match a pending split
  by the Tab rather than the pane ID the Host's echo replaces.
- Show a spinner in the iOS send button while a message is sending or
  attachments are uploading, and stop the bottom status text from flickering as
  the send state changes.

### Release notes

- The JSON control protocol remains at 4.0 and this release migrates no state, so
  a Host that already owns pane groups keeps them. If 0.15.0 is installed,
  upgrade the Desktop to 0.16.0 before relying on split panes there; the CLI was
  never affected.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.15.0] - 2026-09-16

> Minor release: makes a split arrangement durable Host state that any client
> can render, unifies search across Desktop, iOS, and Web, and turns selecting a
> pane into a reparent instead of a cold attach. The JSON control protocol
> remains at 4.0; Host state moves to schema 4.

### Added

- Make a split arrangement durable Host state: a Workspace or Terminal Group
  can hold several arrangements, the Host stores the pane tree, and
  `warren pane` lists, creates, splits, closes, renames, moves, and removes
  them. `warren session panes` now reports the Host's arrangement and the
  client displaying it, instead of depending on a connected Desktop.
- Inject a minimal OSC 7 working-directory hook for zsh and fish sessions, so
  the pane title, tab, and sidebar track `cd` without depending on the user's
  own shell setup.
- Share Session label rules across Desktop, iOS, and Web so every client shows
  the shell-reported directory and the running command, and add `RUN` and `CWD`
  columns to `warren session list`.
- Split high-frequency foreground metadata into its own roster delta, so a
  directory change no longer retransmits the full Session and its Agent
  projection over a Relay link.
- Share one search engine across Desktop, iOS, and Web: the same role weights,
  match tiers, phrase bonus, abbreviation rule, and
  `w:`/`p:`/`s:`/`t:`/`g:`/`@blocked` query grammar, with Tasks searchable by
  name and by the branches they span. A result is one compact line carrying its
  ancestry and the field that explains the match, led by the provider's own mark
  instead of a terminal glyph, and iOS reaches the same index behind a compact
  sheet.
- Support GFM markdown callout alerts in iOS Agent transcripts.
- Break the terminal attach's latency down by phase and trace the
  output-subscription lifecycle, so a slow attach names the phase that spent the
  time.

### Changed

- Stop a rich-mode workspace row from navigating on a single click. Hovering
  the row or one of its Sessions now lights the rail that ties the group
  together, and double-click starts a new Session in the workspace.
- Keep that rail lit for the workspace the center is showing, so the tree marks
  the live workspace even with no pointer on it.
- List a Task-linked Workspace's Sessions under its Task row, which is the row
  that owns navigation, and leave the context-only Projects copy without leaves;
  collapsing Tasks now hides those Sessions the same way collapsing Projects
  hides the ones that copy owns.
- Read a Desktop sidebar Session leaf as its running command and directory
  instead of the generic "Shell", matching the tab label; a user-set or
  generated name still wins.
- Fall back to the directory a Session was launched in when the shell has not
  reported OSC 7, and carry the reported directory across a Ghostline rolling
  upgrade (Ghostline v1.3.2).
- Let a window render exactly one of a scope's arrangements, with Cycle Pane
  Group (⌘`) and Previous Pane Group (⇧⌘`) stepping through them. The choice is
  per viewer and never sent to the Host, and a write is gated on the negotiated
  `pane-groups-v1` capability so an older Host sees no unknown method.
- Gather a split's Sessions into one unbroken run in the pane bar, drawn as a
  labelled group at the first member's place, and stop a member from being
  dragged on its own so the rule and the chip cannot describe a layout the strip
  no longer shows.
- Promote every retained surface, local or remote, so selecting a pane that is
  already on screen is a reparent plus a control-lease swap instead of a
  snapshot re-seed; only a cold Session, or one whose transport dropped, still
  subscribes.
- Raise the warm surface budget to 32 surfaces and the warm byte limit to 3 GiB
  so the count limit is what binds, at the cost of roughly 2-3 GB of warm memory
  in the worst case.
- Pace iOS chat streaming through a dedicated pacer, cache markdown layout, and
  hand a send off without re-rendering the transcript.

### Fixed

- Keep a split group on screen while another Session is visited, hold the pane a
  split in flight was aimed at, and land a pending split as soon as its Session
  exists instead of waiting for a change notification.
- Make every close command act on the layout its chip belongs to, name every
  close by its Tab, and let a split move the Tab order.
- Stop deleting a local arrangement the Host has not seen yet, so a first split
  whose write is still in flight keeps its optimistic tree.
- Apply PTY resizes and the viewport carried by `session.focus` off the
  connection reader, with latest-wins semantics per Session, so a slow resize no
  longer delays every later command on the same connection.
- Recover a retained surface whose native renderer is gone, and report and
  recover a promotion that never draws, instead of leaving a black pane behind
  its recovery gate.
- Draw a lone pane through the split view so it survives a split, keep its title
  row in compact mode, and keep the pane view when a Session is created.
- Treat restored Agent turns as a baseline instead of completions, so a Desktop
  that connects during a transcript replay no longer rings for every restored
  terminal turn.
- Render a lone tool call as a single non-expandable row, and render dotted
  canonical control-plane events as markers in the Web client.
- Present the iOS photo picker from the composer menu, stop the composer from
  dropping IME input or lagging on each keystroke, let a compact chat bubble
  wrap past its max width, and smooth the send-time scroll and bottom tray
  transitions.

### Release notes

- The JSON control protocol remains at 4.0; the release adds the `pane-group.*`
  methods behind the `pane-groups-v1` capability, and Host state moves to schema
  4 additively. Pre-4.0 clients are still rejected at authentication. Validate
  host-owned pane groups across a rolling Host upgrade: a Host without the
  capability projects no groups, so a scope renders its Tab alone rather than
  failing.
- The warm surface budget rises to 32 surfaces and a 3 GiB byte limit, so a
  fully warm pool can retain on the order of 2-3 GB. Watch resident memory on a
  long-running Desktop with many open Sessions.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing, not
  general public distribution.

## [0.14.0] - 2026-09-14

> Minor release: adds native split terminal workflows, historical Usage
> analytics, richer sidebar and workspace organization, and runtime-aware
> Session titles across Desktop, Web, and Headless. The JSON control protocol
> remains at 4.0.

### Added

- Add native AppKit split terminal panes with drag-and-drop placement, pane
  controls, independent PTY sizing, and screen reporting.
- Rebuild Usage from historical transcripts with per-day Agent, model, and
  project breakdowns, a selectable heatmap, an intraday curve, and cached
  fetches.
- Add a thread-oriented sidebar mode with Sessions as leaves, Task pinning,
  Projects and Workspaces cards, and quick setup scripts.
- Pin a Task from the Desktop sidebar context menu so important cross-repository
  Tasks sort above the rest, matching Projects, Workspaces, and Sessions.
- Add per-day Usage breakdowns by Agent, model, and project, and a Tokens/Cost
  toggle on the intraday curve.
- Show a Session's foreground command line (for example `npm run dev`) and the
  working directory the shell reports through OSC 7 in the pane title, tab, and
  sidebar, instead of falling back to the launch command.

### Changed

- Make pane close actions Session commands: closing a pane, other panes, or all
  panes now ends the Sessions shown there, while surviving split panes retain
  their layout and selection.
- Keep startup work, Relay device listing, state-store reads, and loopback
  handoff work off the terminal attach path to improve reconnect reliability.
- Rework Desktop Settings and Usage into categorized two-column layouts with
  grouped cards, refined typography, and a clearer sidebar tree rail.
- Read a Session's working directory from the shell's OSC 7 report and the
  foreground process name and command line from the runtime probe, and enable
  that probe by default now that the macOS path uses native sysctl calls.
- Remove the Tasks section from the Web client, so Tasks are no longer part of
  the Web surface; a Task-linked Workspace renders as an ordinary Workspace
  there, and Task management stays on Desktop and the CLI.
- Send only the selected day's five-minute Usage buckets instead of the whole
  range, cap the intraday payload at the most recent day when no day is picked,
  and skip the Usage reprice scan when neither usage nor prices changed; a
  year-long range no longer moves or reprices every bucket on each open.
- Reuse a freshly fetched Usage payload when moving between the Overview and
  Usage settings pages, and make Refresh bypass that reuse.
- Let the Usage heatmap select a day in both pages: Overview opens that day's
  detail, and Detail replaces the day menu with the same grid.

### Fixed

- Keep a Session on its retired Agent conversation until the replacement
transcript is on disk, so `/clear` and `/new` no longer regenerate the AI title
from the previous conversation; a late title response from a replaced
conversation can no longer name the current one.
- Fail loopback Host connections immediately instead of waiting for
  connectivity, and give them a short welcome deadline, so a Desktop that
  starts during a Ghostline handoff reconnects as soon as the daemon returns
  instead of showing "Migrating runtime sessions…" for the full remote
  handshake window.
- Apply a Usage range change that is made while a fetch is in flight instead of
  dropping it, so the figures always describe the selected window.
- Scope the "provider reports no token counts" caveat to the requested range, so
  a historical window is not blamed for an Agent that only exists today.

### Release notes

- The release adds no control-protocol version change or state-schema
  migration. Validate native split-pane focus and close behavior, Usage
  history reconstruction, and OSC 7 title reporting on a clean host before
  publishing.
- Local packaging uses the available Apple Development signing identity and is
  not notarized; the archive is suitable for internal or temporary testing,
  not general public distribution.

## [0.13.0] - 2026-09-11

> Minor release: makes Warren Hosts discoverable on the local network, adds
> explicit Host-armed pairing, and brings multi-Host navigation and iOS Host
> management into the client surface. This release covers macOS, iOS, Web, and
> Headless clients; the JSON control protocol remains at 4.0.

### Added

- Add mDNS/DNS-SD discovery for Warren Hosts, stable Host identity, candidate
  probing, direct-LAN routing, and endpoint aggregation across changing network
  addresses.
- Add an explicit Host-armed LAN pairing flow with a short-lived PIN and scoped
  client credentials; discovery alone never grants access.
- Add multi-Host Desktop navigation with Host-scoped Projects and Workspaces,
  endpoint display names, active-session filtering, clearer empty states, and
  Task-aware navigation.
- Add iOS Host management with local discovery, direct-LAN and Relay route
  selection, QR/PIN pairing, Agent history reload, and richer Agent cards.
- Record anonymous onboarding download starts in Workers Analytics Engine with
  release, visitor, platform, location, language, and referrer dimensions.

### Changed

- Keep Desktop, Web, CLI, and iOS Agent surfaces on the canonical projection
  while normalizing plan events, compaction summaries, provider markup, diffs,
  and legacy read responses.
- Make endpoint identity explicit in transport and sidebar state so focus,
  resize, routing, and resource selection remain scoped to the correct Host.
- Keep the terminal sidebar and embedded editor state stable while improving
  attach/reconnect behavior and preserving workspace context.

### Fixed

- Preserve terminal connections across output resets and guard focus claims and
  resizes against stale layout generations.
- Route task-linked Workspaces to their actionable Task row and distinguish
  unavailable Hosts, active-only filtering, and Hosts without Projects.
- Preserve embedded-editor workspace state across presentation and navigation
  changes.

### Release notes

- LAN discovery is a reachability mechanism, not a trust grant. Pairing must be
  explicitly armed on the Host, and existing Relay/direct endpoints remain
  available when LAN discovery is unavailable.
- The release adds no control-protocol version change or state-schema migration;
  validate direct-LAN pairing, multi-Host routing, and iOS local-network
  permissions on real devices before publishing.

## [0.12.2] - 2026-09-09

> Patch release: improves remote Host diagnostics and compatibility handling,
> strengthens Agent interaction fidelity, and stabilizes terminal attachment.
> This release covers macOS, Web, and Headless clients; iOS changes remain
> outside the release scope.

### Added

- Add advisory Host health probes for direct endpoints and show reachability,
  Headless build, protocol status, and connection errors in the Desktop
  Execution Server menu, with a manual **Check hosts** action.

### Changed

- Extend Relay and remote WebSocket handshake windows for slower DNS, TLS,
  proxy, and mobile-network negotiation.
- Preserve Codex question schemas while exposing optional notes and completed
  answer labels through the provider-neutral interaction response.
- Keep terminal attach and focus reconciliation generation-safe, coalesce
  duplicate attaches, and avoid redundant layout work during presentation.
- Keep external IDE discovery cached across repeated Desktop menu opens.

### Fixed

- Stop reconnect loops when the Host reports an incompatible protocol or
  terminal-state format, while retaining retry behavior for transient failures.
- Match resolved Agent interactions by request or interaction identity so
  replayed responses retain their original questions and options.

## [0.12.1] - 2026-09-08

> Patch release: improves Agent interaction reliability, cross-client control
> flow, task and workspace navigation, external IDE discovery, and the
> embedded editor surface. This release covers macOS, Web, and Headless
> clients; iOS changes remain outside the release scope.

### Changed

- Keep canonical Agent View operations independent from the single-tenant
  terminal PTY control lease so Web and Headless Agent actions do not contend
  with terminal focus.
- Simplify the Web Agent surface by keeping model and reasoning choices in
  launch-time/provider configuration instead of issuing in-session switch
  commands.
- Cache external IDE options for repeated workspace menu opens and align the
  embedded editor typography with the native Warren editor.
- Keep task-linked workspaces anchored to their Task navigation, avoid
  unnecessary sidebar recentering, and make workspace selection state clearer
  across Desktop and Web; keep disabled workspace rows visually quiet.

### Fixed

- Resolve structured question responses by option index, including multi-choice
  keyboard navigation, custom answers, and multi-step interactions.
- Prevent Agent interaction submissions from getting stuck behind terminal
  control ownership or a stale loading state.

## [0.12.0] - 2026-09-08

> Minor release: introduces Warren protocol 4.0, canonical Agent execution, an independently deployed Relay control plane, and a coordinated terminal/runtime boundary. Pre-4.0 clients are rejected. Host state schemas 1 and 2 migrate in place to schema 3; compatible Ghostline v1 sessions use rolling handoff, while v0 sockets and legacy Agent projections require recreation. Targets arm64 Apple Silicon on macOS 13+; Public Access uses Relay routes.

### Added

- Add the canonical Agent event protocol with a durable Host journal, idempotent command admission, history pagination, gap recovery, reconnect-safe client replicas, and structured status, tool, diff, diagnostics, queue, goal, attachment, approval, and question events.
- Add normalized Agent providers for Codex, Claude, OpenCode, Pi, Qoder, and Antigravity, with model and reasoning controls, queued turns, explicit interruption and cancellation, provider binding hooks, and Agent-first CLI commands. Trae remains an interactive shell preset rather than an Agent provider.
- Add the independently deployed Relay control plane with expiring enrollment keys, server-owned Host identities, opaque share links, signed scoped capabilities, refresh tokens, device association and revocation, IP/path routes, and LAN-to-Relay endpoint fallback.
- Add embedded SSH endpoints and a bundled forwarding helper, plus terminal-link opening in the workspace-scoped embedded editor.
- Add safer Task, Workspace, and Session workflows: Task rename and ordering, active-only workspace filtering, setup scripts, worktree import controls, MRU navigation, compare-and-swap session moves, preflight checks, and guarded undo operations.

### Changed

- Move terminal recovery to atomic DENB state snapshots while retaining wire version 1, durable Ghostline cursors, bounded output rings, and rolling handoff across compatible Ghostline v1 runtimes.
- Bound CLI list and transcript output by default. Use `--all`, `--ended`, `--full`, `--tool-output`, filtering, quiet mode, or explicit truncation controls when automation needs more data.
- Keep Web, Desktop, and CLI Agent surfaces on the canonical event projection; unknown Agent event types are retained for forward-compatible replicas.

### Breaking

- Advance the JSON control protocol to 4.0. Legacy Agent aliases, JSON terminal-input fallback, the old session lifecycle, compatibility attach/roster paths, the Ghostline v0 bridge, and the legacy PTY alias are removed.
- Require the coordinated 0.12.0 Host and client surface. A pre-4.0 client is rejected during authentication, and old Ghostline v0 sockets cannot be recovered by this release.

### RFCs

- [RFC 0012: Antigravity CLI Agent support](docs/rfc/0012-antigravity-cli-agent-support.md): proposed, with provider implementation included.
- [RFC 0013: Agent interaction architecture and PTY guarding](docs/rfc/0013-agent-interaction-architecture-and-pty-guarding.md): proposed.
- [RFC 0014: Autonomous engineering pipeline](docs/rfc/0014-autonomous-engineering-pipeline.md): proposed.
- [RFC 0015: Cloud Agent daemon and scheduled bots](docs/rfc/0015-cloud-agent-daemon-and-scheduled-bots.md): baseline draft.
- [RFC 0016: Canonical Agent execution protocol](docs/rfc/0016-canonical-agent-execution-protocol.md): accepted and implemented.
- [RFC 0017: Agent task handoff](docs/rfc/0017-agent-task-handoff.md): accepted and implemented.
- [RFC 0018: Multi-Host sidebar and projects](docs/rfc/0018-multi-host-sidebar-projects.md): draft.
- [RFC 0019: LAN Host discovery and pairing](docs/rfc/0019-lan-host-discovery-and-pairing.md): draft.

## [0.11.3] - 2026-08-30

> Patch release: makes Codex Working state visibly blink in the agent view and preserves configured terminal colors after snapshot restore. Targets arm64 Apple Silicon on macOS 13+; Public Access uses Relay routes. A local Apple Development build may fail Gatekeeper until replaced by a notarized Developer ID build.

### Changed

- Show a visible blinking Working indicator while Codex is actively producing output.
- Reapply Warren's terminal color configuration after native snapshot restoration so Working output remains visible.

### Fixed

- Mark interrupted agent messages consistently in the Web view.

## [0.11.2] - 2026-08-29

> Patch release: adds Host-owned Tasks that aggregate Workspaces across Projects and migrates Host state to schema 2 so Task data is durable. Targets arm64 Apple Silicon on macOS 13+; Public Access uses Relay routes. A local Apple Development build may fail Gatekeeper until replaced by a notarized Developer ID build.

### Added

- Add Host-owned Tasks that aggregate Workspaces across Projects, with provider-neutral external work-item metadata, Web and CLI lifecycle controls, and Web/Desktop Workspace attach and detach actions.

### Changed

- Migrate Host state from schema 1 to schema 2 so Task data is durable and unknown future schemas fail closed.

## [0.11.1] - 2026-08-29

> Patch release: hardens endpoint switching, preserves Public Access state, fixes web-link auth and mobile scrolling, and improves Linux terminfo handling. Targets arm64 Apple Silicon on macOS 13+; Public Access uses Relay routes. A local Apple Development build may fail Gatekeeper until replaced by a notarized Developer ID build.

### Added

- Add endpoint hang diagnostics with a main-thread watchdog, detailed endpoint and surface lifecycle logging, and a freeze-capture helper for weblink and host switching stalls.

### Changed

- Preserve Codex shimmer while lifting black text for clearer Working visibility.
- Build and verify Linux headless artifacts in CI.

### Fixed

- Persist Public Access route state across daemon restarts by checking persisted Relay route metadata so a configured route keeps Start instead of Configure.
- Preserve the auth fragment when copying web links so pasted links can authenticate the protected WebSocket.
- Keep warm promotion for remote endpoints and rebuild the connection when endpoint locality changes so local and remote terminal presentation remain correct.
- Allow initial input for dedicated codex, claude, and opencode sessions before the agent transcript is bound so the first prompt is delivered without requiring a Terminal setup retry.
- Install `xterm-ghostty` terminfo on Linux by supporting both `x` and `78` tic output directories.
- Restore vertical swipe scrolling for the agent view on mobile by fixing flex sizing and touch-action hints.

## [0.11.0] - 2026-08-28

> Minor release: refreshes terminal rendering and session handoff, hardens workspace creation, and bundles truecolor terminfo for Ghostline. Targets arm64 Apple Silicon on macOS 13+; Public Access uses Relay routes. A local Apple Development build may fail Gatekeeper until replaced by a notarized Developer ID build.

### Added

- Add Refresh Runtime to the daemon menubar for manual runtime refresh with failure feedback and automatic version polling.
- Bundle `xterm-ghostty` terminfo with Tc (truecolor) so Ghostline sessions inherit correct truecolor without requiring Ghostty to be installed; the bundled entry is auto-installed to `~/.terminfo` when missing and falls back to `tic` generation when no checked-in entry is available.

### Changed

- Make warm promotion jump to the latest frame in one tick without visible replay or Zeno target chase; background subscriptions keep the grid current while hidden and scrollback remains intact.
- Debounce resize handling (50 ms coalesce plus 250 ms hidden defer) so actively outputting shells settle at the new width before reveal and avoid 1-2 s of missing color blocks.
- Tune terminal palette for codex Working visibility: restore bold-bright palette to match xterm, set Ghostty minimum-contrast to 1.8, and ensure foreground draws happen at synchronized-output boundaries rather than queue-empty heuristics.

### Fixed

- Make workspace creation visible and reliable: auto-expand the owning project when a workspace is added while collapsed or unselected, keep the creation dialog open on failure with inline error and Creating state, and surface Not connected and daemon errors both inline and in the notice center.
- Harden Ghostline handoff: restrict version handoff to canonical semver tags, expose WarrenVersion in headless State for upgrade gating, make forced ghostline handoff reliable even without a cached revision, and guard synchronized-output tracking across Data boundaries with spillover buffering and a 50 ms stall force to avoid permanently black warm promotions.
- Isolate OpenCode SQLite tailer memory failures: avoid GROUP BY on large message payloads by using an indexed correlated aggregate for part timestamps, retain only title and body from message summaries, and contain SQLITE_NOMEM panics at the tailer boundary so one oversized conversation cannot crash headless during restore.
- Unify shell and direct codex Working blink color: keep Ghostty ticking while hidden without Metal draws for the blink clock and ensure direct codex sessions inherit truecolor via sanitized environment so shell and direct share the same amber Working color.

## [0.10.1] - 2026-08-28

> Patch release: fixes codex Working blink color/visibility and the OpenCode bind plugin payload format.

### Fixed

- Prevent the codex Working blink from appearing black in shell overlays by skipping Ghostty draws when the terminal view is not presentable.
- Align direct codex Working color with shell sessions by defaulting COLORTERM to truecolor for ghostline children.
- Correct the OpenCode bind plugin to use PluginModule and real newlines for bind/state payloads.

## [0.10.0] - 2026-08-28

> Major release: Warren upgrades to a new incompatible Ghostline runtime semantics. Existing sessions are migrated automatically via the verified handoff path. This is a super-major compatibility break from 0.9.x; downgrading without recreating sessions is not supported. This release targets arm64 Apple Silicon Macs running macOS 13 or later; a local Apple Development build may fail Gatekeeper until replaced by a notarized Developer ID build. Public Access uses Relay routes.

### Added

- Add upgraded Ghostline semantic handling for the new runtime contract.

### Changed

- Upgrade Ghostline to the new incompatible semantics with automatic session handoff; legacy v1 sessions are transferred without loss when the handoff is verified.
- Refresh terminal and session coordination to align with the new Ghostline contract.

### Fixed

- Harden Ghostline rolling upgrades and recovery around the new semantic boundary.

## [0.9.1] - 2026-08-25

> Patch release: Warren refreshes the Ghostline v1.0.0 dependency to commit
> `773f4fffbc9879a8b724b1873e230dcaa39dd58e` (`Exercise binary migration
> crash windows`) so the bundled runtime includes the corrected migration
> handoff behavior. This release targets arm64 Apple Silicon Macs running
> macOS 13 or later; a local Apple Development build may fail Gatekeeper until
> it is replaced by a notarized Developer ID build.

### Changed

- Refresh the Ghostline v1.0.0 module content and checksum to the current
  release commit.

### Fixed

- Ship Ghostline's updated binary migration and crash-window handling for
  rolling upgrades from the v0 compatibility bridge.

## [0.9.0] - 2026-08-25

> Major release: Warren moves to Ghostline v1, adds an embedded workspace
> editor, and makes terminal and session workflows faster and easier to
> diagnose. Existing Ghostline v0 sessions are migrated through the bundled
> v0.8 compatibility bridge. This release targets arm64 Apple Silicon Macs
> running macOS 13 or later; a local Apple Development build may fail
> Gatekeeper until it is replaced by a notarized Developer ID build.

### Added

- Add a workspace-scoped embedded editor for local workspaces, with an
  isolated code-server profile, managed layout, and background language
  extension setup.
- Add build identity diagnostics covering the release version, source revision,
  and dirty working-tree state.

### Changed

- Migrate the default Ghostline runtime to v1 and bundle a v0.8 compatibility
  bridge and arm64 library for one-time migration of retained sessions.
- Replace command-palette graph scans with a normalized, ranked resource index,
  native keyboard navigation, IME-safe input handling, contextual match status,
  and a bounded visible result set.
- Improve terminal and session responsiveness by reusing output and roster
  state, bounding transcript assembly, and making output replay more efficient.
- Defer native terminal split panes while the embedded editor and existing
  terminal surfaces remain the supported workflow.

## [0.8.2] - 2026-08-23

> Patch release: Warren aligns Public Access with Relay routes and keeps the onboarding
> experience at the top of the page until the terminal demo is explicitly
> requested.

### Changed

- Align the Public Access route lifecycle with the Relay protocol.

### Fixed

- Prevent ghostty-web's initial focus from scrolling onboarding to the WASM terminal; the `#demo` link remains an explicit opt-in.

## [0.8.1] - 2026-08-22

> Patch release: Warren now runs on macOS 13 and later on arm64 Apple Silicon,
> with a refreshed Ghostline runtime and a bundled Raycast terminal launcher.
> Intel macOS support is intentionally out of scope for this release.

### Added

- Add macOS 13 deployment support across the desktop app and Swift packages, including compatibility fallbacks for APIs introduced in macOS 14.
- Add a bundled Raycast terminal command and Warren icon for launching terminal groups from Raycast.

### Changed

- Update the Ghostline runtime dependency to v0.6.4 and keep rolling upgrades keyed to the expected release tag.
- Build and package the release app for arm64 macOS 13+ with the Ghostline-provided `libghostty-vt.dylib`, stable release markers, and explicit signing checks.
- Refresh terminal environment defaults before starting Ghostline or tmux child processes.

### Fixed

- Clean up stale Ghostline sockets, pid files, and logs before reconnecting or adopting a runtime so old artifacts cannot block session startup.
- Preserve desktop state observation and file-dialog behavior on macOS 13 while keeping newer macOS affordances available when supported.

## [0.8.0] - 2026-08-22

> Major release: Warren can share a Host through a self-hosted Relay,
> while agent workflows, resource links, and clearer desktop notices make
> macOS, Web, and CLI easier to control. Public Access enrollment keys stay in
> memory and go directly to Relay; review the setup-link and capability flow before
> sharing one.

### Added

- Add Public Access through a self-hosted Relay, with Settings-based Save & Test, pairing, route lifecycle controls, restart recovery, and credential-free endpoint reporting.
- Add agent-first CLI commands for creating, listing, reading, sending, waiting for, attaching to, and targeting Codex and Claude Agents; keep normalized transcripts separate from raw PTY sessions and support bounded turn waits.
- Add provider-neutral Agent activity and human-attention status across the Host, Web, Desktop, and CLI, including explicit input, approval, warning, stalled, failed, ready, and exited states with Workspace and Terminal Group aggregation.
- Add scoped resource links for Project, Workspace, and Session targets through `warren://terminal` and Web hash state, plus `warren://settings` links that can prefill Public Access setup.
- Add a bounded desktop notice center for system messages, diagnostics, and update failures, with unread and mute controls, and add a compact Workspace More menu for secondary actions.
- Add shared Unix text-editing shortcuts to Web and native AppKit text fields without intercepting terminal input.

### Changed

- Use Relay route metadata and scoped capabilities without packaging a local reachability worker.
- Make Agent and roster projections explicit and bounded, promote Agent commands to the primary CLI interface, and keep terminal, Agent, and transcript operations semantically separate.
- Replace the diagnostic sidebar with stable top-chrome notices and responsive overflow actions while preserving terminal dimensions; clarify pane directory and terminal-tab labels across Desktop and Web.
- Roll Ghostline runtime upgrades by release tag and require a stable code-signing identity for distributable macOS builds.

### Fixed

- Harden Public Access Relay enrollment and route lifecycle compatibility, avoid persisting bootstrap secrets, and append the Web authentication fragment only for an explicit browser open.
- Recover Public Access setup defaults, Web-panel navigation, and endpoint links without blank clients or stale setup state.
- Preserve Warren terminal colors across appearance changes and restore the Codex composer background.
- Harden compact chrome spacing, Web input fallback, session labels, and notice controls across reconnect, mobile, and narrow desktop states.

## [0.7.0] - 2026-08-20

> Important release: the Web workspace now includes a complete Git panel,
> while deterministic agent turn waits and configurable multi-agent presets
> make automation and launch workflows easier to control. The Push flow stages
> and commits every workspace change before pushing; review the change list and
> commit message before confirming it.

### Added

- Add a Git panel with status, line counts, branch checkout, upstream sync, branch history, pull request details, and pull request creation.
- Add virtualized, syntax-highlighted Diff and File views with unified and split layouts, per-workspace UI restoration, and shareable URL state.
- Add blocking agent turn waits with `agent wait` and `session send --wait`, bounded timeouts, and structured turn results.
- Add configurable multi-agent presets with Trae Agent support, visibility controls, ordering, and per-agent launch commands across macOS and Web.

### Changed

- Cache and revalidate Git panel projections in the background while keeping manual refresh available.
- Bound Git command output, file content, diffs, and unique-branch history; oversized file views return a visible 16 MiB prefix with an explicit truncation notice.

### Fixed

- Reject flag-like commit references, keep symlink reads inside the workspace boundary, serialize Git mutations per workspace, and restore the index when a commit hook fails.
- Recover Git loading and action states after connection loss, restore the first saved Git view, and keep the panel usable at compact desktop widths.
- Keep pull request actions from wrapping and reduce desktop external-IDE icon and label sizing.

## [0.6.3] - 2026-08-20

> Patch release: make manual update checks bypass stale local release responses.

### Fixed

- Force manual update checks to bypass the local URLSession cache so newly published releases appear immediately.

## [0.6.2] - 2026-08-20

> Maintenance release: make search and workspace activity clearer while
> keeping terminal resizing and reconnects smooth.

### Added

- Search projects, workspaces, terminal groups, sessions, and tabs from the command palette.
- Show concurrent workspace activity in the desktop sidebar.

### Changed

- Coalesce terminal resize requests and defer AppKit/Ghostty metric synchronization so window and pane resizing settles cleanly.
- Keep transient daemon restart gaps out of the Inspector while reconnecting, and cancel stale remote requests safely.

### Fixed

- Keep healthy WebSocket clients connected during brief resize contention, reanchoring only after the bounded wait expires.
- Focus terminal search and command palette fields reliably after presentation so the terminal does not steal input.

## [0.6.1] - 2026-08-20

> Maintenance release: make terminal launchers easier to use and keep
> workspace deletion isolated from active session operations.

### Added

- Add the `warren://terminal` deep link for opening a terminal group from
  external launchers.
- Bundle a Raycast Script Command and Warren icon with the release app.

### Fixed

- Keep workspace deletion cleanup isolated from roster publication and active
  session lifecycle so deletion cannot block unrelated session operations.
- Focus the command palette input when it opens so keyboard-first use remains
  reliable.

## [0.6.0] - 2026-08-20

> Important release: this version hardens session operations and prevents stale
> or ambiguous context from changing the wrong terminal. Review the new
> confirmation, dry-run, and undo behavior before using session moves in
> automation.

### Added

- Add `session current`, safe `session move --current`, explicit move confirmation, dry-run preflight output, and compare-and-swap context guards.
- Mark the current Warren Session and distinguish its ID from agent/thread and transcript IDs in CLI output; record reversible move operation IDs with a fail-closed `session undo` path.

### Changed

- Publish project and workspace removals before slow runtime and filesystem cleanup so active session operations remain responsive.
- Bound destructive mutations independently from the initiating WebSocket, allowing cleanup to finish safely after a client disconnects.

### Fixed

- Prevent workspace deletion from blocking session creation, closing, or other session operations.
- Suppress stale terminal focus reports during tab transitions.

## [0.5.2] - 2026-08-20

### Added

- Load the onboarding changelog from the repository at runtime and keep the last successful response available for offline use.
- Add parser coverage for wrapped Markdown release notes and links.
- Proxy release metadata through a Cloudflare Worker with cached GitHub API/page fallbacks and a documented updater endpoint.

### Changed

- Serve cached changelog entries while refreshing stale data so the public release history remains available during transient repository failures.
- Route the desktop updater through the release service and show update status in optimized builds without the development BUILD marker.

## [0.5.1] - 2026-08-20

### Added

- Document the cold-start milestones, ownership boundaries, deferral rules, and measurement checklist for future startup changes.

### Changed

- Defer optional CLI installation, tunnel status refresh, and agent hook installation so the first usable workspace is not blocked by setup work.
- Let the authenticated WebSocket own local daemon readiness instead of issuing a duplicate state probe during launch.

## [0.5.0] - 2026-08-20

### Added

- Check GitHub Releases for updates every three hours in the background and offer one-click download and installation from the in-app update banner or Warren menu.
- Show project and workspace deletion progress directly in the desktop sidebar, disabling affected controls until the daemon confirms removal.

### Changed

- Preserve legacy Warren-managed worktree ownership during startup migration while leaving external checkouts user-owned.
- Keep desktop workspace actions in an explicit, stable order.

### Fixed

- Reconcile pending project and workspace deletions across roster refreshes and reconnects without leaving stale loading indicators.
- Flush the AppKit layout before creating a terminal surface so the initial shell cursor and viewport use the final pane geometry.

## [0.4.0] - 2026-08-19

### Added

- Add project-scoped controls for importing existing Git worktrees, including one-time selection and automatic import from Desktop, Web, and CLI.
- Show merged worktrees in the macOS sidebar and keep their terminal groups accessible.
- Configure empty-workspace defaults for opening a shell and starting an AI session.

### Changed

- Keep imported worktrees protected from destructive workspace operations.
- Present the terminal-group editor from the desktop window for predictable modal behavior.

### Fixed

- Make workspace removal resilient when Git worktree cleanup fails.
- Correct tmux session listing when separators appear in session names.
- Preserve workspace initializer argument order during worktree-backed workspace creation.

## [0.3.1] - 2026-08-19

### Fixed

- Fix first launch reporting "The local daemon is not running" (code 7) on a clean
  machine: the client now re-reads `~/.warren/token` on every connect attempt, so it
  picks up the token the daemon writes during first-run startup.

## [0.3.0] - 2026-08-19

### Added

- Import project git worktrees into workspaces, gated behind a new worktree setting.
- Start a default AI session for new workspaces on macOS and the web.
- Configure the order of session presets.
- Open worktrees in external IDEs from the workspace menu, with installed IDE detection and custom IDE entries.
- Drag projects to reorder the sidebar directly on the web.
- Add an onboarding changelog page.

### Fixed

- Make the worktree import setting toggleable in settings.
- Avoid restoring sessions during web restoration.
- Reject invalid git worktree records.

## [0.2.0] - 2026-08-19

### Added

- Move sessions between terminal groups and workspaces with tab-scoped targets.
- Read agent transcripts in the headless service and surface agent chat updates on the web.
- Remember scoped navigation positions and merge them into workspace state.
- Track worktree branches merged into the default branch.
- Add merge projection state and session locking in the headless service.

### Changed

- Improve session title precedence and merged-workspace reconciliation.
- Remove activity drag-to-dismiss in favor of the context-menu flow.
- Bound session attach preparation and harden terminal surface/output lifecycle handling.

### Fixed

- Prevent fullscreen teardown deadlocks and merge projection refresh saturation.
- Preserve terminal search keyboard handling.
- Harden agent transcript parsing and stream handling.
- Scope relay web assets under the host route when Vite emits relative URLs.
