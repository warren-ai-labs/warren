import { createContext, useContext, useEffect, useMemo, useState } from "react";

const messages = {
  en: {
    "nav.label": "Sections",
    "nav.howItWorks": "How it works",
    "nav.demo": "Demo",
    "nav.changelog": "Changelog",
    "nav.download": "Download",
    "download.loading": "Getting latest…",
    "download.ready": "Downloading…",
    "download.fallback": "Opening releases…",
    "hero.titleA": "Quit the app.",
    "hero.titleB": "Your agents keep working.",
    "hero.lede":
      "The Host runs on your own Mac or server and holds the terminals and agents. The desktop app, a browser and your phone connect to it.",
    "hero.download": "Download for Mac",
    "hero.source": "View source",
    "hero.requirements": "macOS 13+ · Apple silicon · Host also runs on Linux",
    "hero.shotAlt":
      "Warren on macOS: active Claude and Pi agent sessions in the left sidebar with a live Pi terminal session on the right",
    "anywhere.title": "Same session on every screen.",
    "anywhere.lede":
      "The Host owns the session. Open it from the desktop, a browser or your phone and you see the same conversation at the same position.",
    "anywhere.browser": "Browser",
    "anywhere.soon": "Coming soon",
    "anywhere.browserAlt":
      "The same Agent session in a web browser, showing the agent's three-bullet summary of the registry API",
    "anywhere.phoneAlt": "The same Agent session in the Warren iPhone app",
    "anywhere.note":
      "Both screenshots show one Agent session on one Mac: the same three bullets and the same edited test file.",
    "lifecycle.title": "Only closing the tab ends a session.",
    "lifecycle.lede":
      "With no client attached, output still goes to the Host. A client that reconnects gets what it missed.",
    "lifecycle.label": "What happens to a running session",
    "lifecycle.running": "keeps running",
    "lifecycle.ends": "ends",
    "lifecycle.rows": [
      {
        action: "Quit Warren",
        why: "Open the app again and the terminal is where you left it, scrollback included.",
      },
      {
        action: "Lose Wi-Fi or close the lid",
        why: "The client reconnects when the network returns, and output produced meanwhile is replayed.",
      },
      {
        action: "Switch workspace",
        why: "Each workspace keeps its own tabs. Switching back shows them as they are now.",
      },
      {
        action: "Restart the Host",
        why: "The Agent keeps running in its own process, and the restarted Host attaches to it again.",
      },
      {
        action: "Close the tab",
        why: "The one deliberate way to stop a session and its process.",
        ends: true,
      },
    ],
    "demo.title": "See it, then try it.",
    "demo.lede":
      "The desktop's terminal engine, running right here in your browser.",
    "terminal.title": "Terminal",
    "terminal.loading": "Loading Ghostty…",
    "terminal.error": "The terminal engine could not load in this browser.",
    "terminal.captionA": "Click in and type ",
    "terminal.captionB": ". The Host behind it is simulated. The terminal itself is Ghostty compiled to WebAssembly.",
    "details.title": "What's in it.",
    "details.items": [
      {
        title: "Terminal, agent and editor in one workspace",
        body: "A real terminal, a structured view for Claude, Codex and OpenCode, and a VS Code compatible editor beside them.",
      },
      {
        title: "Worktrees and cross-repo tasks",
        body: "Main checkouts and Git worktrees both work as workspaces. A task can group workspaces from several repositories.",
      },
      {
        title: "Your Mac or your server",
        body: "Run the Host locally or on a VPS, and switch between Hosts from one sidebar.",
      },
      {
        title: "Terminal output as the program wrote it",
        body: "Ghostty on the desktop, xterm.js on the web. Colors, Unicode and full-screen TUIs draw correctly.",
      },
      {
        title: "The same data on every client",
        body: "Projects, workspaces and sessions are the same records on desktop, web and CLI.",
      },
      {
        title: "Reachable when you turn it on",
        body: "The Host listens on your own network. To use the web client from outside, turn on Public Access through your own Relay.",
      },
    ],
    "how.title": "How it connects.",
    "how.lede": "Every client connects to one daemon over the same WebSocket protocol, and the daemon owns the sessions.",
    "how.clients": ["macOS app", "Browser", "CLI"],
    "how.host": "your Mac or server",
    "how.session": "session",
    "how.store": "durable store",
    "how.note": "SSH and the Relay only make the Host reachable. They never store terminal output or input.",
    "close.title": "Start a long task. Then close the laptop.",
    "close.changelog": "Read the changelog",
    "close.license": "Source available under FSL-1.1-ALv2",
    "footer.label": "Footer",
    "footer.license": "License",
    "changelog.title": "Changelog",
    "changelog.lede": "What changed in each release of Warren.",
    "changelog.viewRelease": "View release",
    "changelog.releaseTitle": "Warren release",
    "changelog.stale": "Showing the last cached changelog; the repository could not be reached.",
    "changelog.error": "The changelog is temporarily unavailable. View the repository instead.",
    // Offline fallback; live entries come from the repository changelog API.
    "changelog.entries": [
      {
        version: "0.48.0",
        dateISO: "2026-12-27",
        date: "December 27, 2026",
        title: "Packaged launch fix, standalone directory workspaces, external open, and OSC 133 shell timeline.",
        summary:
          "This release fixes the 0.47.0 packaged-app launch crash, refreshes the Warren app icon with the slanted metal W across all colorways, and turns Warren into a full standalone terminal workbench. Any local folder can now open directly as a Workspace without a Git repository, external tools and Finder can open paths via warren open, warren://open, or macOS Services, and three-layer OSC 133 shell integration tracks command history, duration, exit status, prompt jumping, and one-click handoff to an active Agent Session across Desktop, Web, and iOS.",
        sections: [
          {
            title: "Fixed",
            items: [
              "Fixed the 0.47.0 packaged-app launch crash by replacing SwiftPM's Bundle.module font lookup in WarrenDesignSystem with a Contents/Resources-aware resolver that never traps, requiring the DesignSystem bundle in app packaging, and adding a guard test forbidding Bundle.module in production Swift sources.",
              "Kept sidebar session titles at regular weight in every state so CJK fallback glyphs no longer appear bold next to branch labels.",
            ],
          },
          {
            title: "Added",
            items: [
              "Added standalone directory workspaces without requiring a Git repository across Headless, Desktop, Web, and iOS, plus Session > Open Folder… (⌘O).",
              "Added unified external path opening via workspace.resolvePath, warren open CLI, warren://open and file:// URLs, Finder document types and Services, and POSIX-quoted file drag-and-drop onto terminals.",
              "Added three-layer OSC 133 shell integration: prompt jumping (⌘↑ / ⌘↓), Host-side command history and output ring buffer, session.commands.list / session.commands.output RPCs, Command History across Desktop/Web/iOS (⇧⌘H), Copy Last Command Output (⇧⌘C), Send to Agent (⇧⌘A), long-command completion alerts, and smart close confirmation.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Restored and redrew the slanted metal W across the default app icon, all five macOS/iOS colorways, Web icons, and Onboarding assets.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0 and the state schema stays at 4; nothing is migrated and there is nothing to back up before upgrading.",
              "0.48.0 supersedes 0.47.0, whose packaged macOS archive trapped on launch when the original build directory was no longer present.",
            ],
          },
        ],
      },
      {
        version: "0.47.0",
        dateISO: "2026-12-14",
        date: "December 14, 2026",
        title: "Sharper typography, optically balanced program icons, and unified agent stream sync.",
        summary:
          "This release sharpens typography, program icons, and cross-client agent stream consistency across macOS and the Web UI. Edge-to-edge Simple Icons program glyphs now share the same optical weight as Kubai line icons and agent marks, while noisy or broken small-size marks such as curl, htop, and composer switch to crisp Kubai line icons. Shortcut badges move to system sans-serif so modifier symbols (⌘⌥⇧⌃↵⏎) no longer misalign in monospaced fallback fonts, and Markdown inline code keeps CJK characters at full prose size while keeping Latin code compact. Underneath, conversation reading layout is refined, Desktop and iOS share a single agent stream sync policy aligned with Web, and the test suite runs cleanly offscreen without flashing AppKit windows.",
        sections: [
          {
            title: "Fixed",
            items: [
              "Normalized optical scales across all Simple Icons program glyphs so running-CLI icons match Kubai terminal and agent marks; replaced curl, htop, composer, homebrew, podman, raylib, flask, mysql, and postgres with crisp Kubai line icons and cleared CoreSVG arc-parsing warnings.",
              "Switched shortcut badges across macOS and the Web UI to system sans-serif so modifier symbols render cleanly without monospaced fallback drift.",
              "Split inline code spans by script on macOS and tuned the Web inline mono stack with ordered CJK fallback so Chinese, Japanese, and Korean characters stay at full prose size while Latin code stays compact.",
              "Kept AppKit test windows offscreen so test runs no longer flash UI, and cleared remaining Swift compiler warnings.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Refined conversation pane prose typography, code blocks, prompt bubbles, composer controls, and Inspector file layout for long-form reading.",
              "Unified Apple (Desktop and iOS) agent stream sync policy in WarrenTransport, aligned the Web client's stream sync contract, and removed dead CSS.",
              "Replaced brittle source-text matching tests across Web and Desktop and streamlined repository documentation.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0 and the state schema stays at 4; nothing is migrated and there is nothing to back up before upgrading.",
            ],
          },
        ],
      },
      {
        version: "0.46.1",
        dateISO: "2026-12-12",
        date: "December 12, 2026",
        title: "Every icon comes from the Kubai set, and a restart no longer pauses the Agent stream.",
        summary:
          "Notification icons such as info and warning used to fall back silently to the system symbol set because their names were missing from the icon catalog; the missing mappings are filled in and a test scans the source so an unmapped icon fails the build instead of quietly drawing the wrong shape. The paused stream was a restart-only bookkeeping bug: a stream with more than 500 events could have its contiguous window reset to zero, after which gap recovery asked the Host for a page it had already seen, received an empty page and quarantined the stream. Restarting now keeps the window where it was.",
        sections: [
          {
            title: "Fixed",
            items: [
              "Notification icons, Markdown alerts, session kinds, settings sections and the command palette all draw Kubai glyphs; a source-scanning test fails on any direct system-symbol use, so this cannot drift back.",
              "A stream with more than 500 events keeps its contiguous window across a restart. Recovery no longer reads the reverse page as a fresh gap and no longer loops on an already-empty page.",
              "A transient disconnect retries with backoff instead of pausing the stream, and a real conflict reports once per stream as a warning rather than repeating an info notice.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0 and the state schema stays at 4; nothing is migrated and there is nothing to back up before upgrading.",
              "Both changes are Desktop-side and match the Host's API, so a 0.46.0 Host keeps working with this Desktop.",
              "Local packaging uses an available Apple Development identity and is not notarised; the build suits internal testing rather than public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.46.0",
        dateISO: "2026-12-10",
        date: "December 10, 2026",
        title: "Warren rebuilds the Desktop around one session feed, seven Settings pages and a quieter Inspector.",
        summary:
          "A release that rebuilds the Desktop around one quiet session feed and gives the Host's own controls a single visual language. The left sidebar is now a feed of Sessions grouped by status, with running work, waiting work and finished work in their own drawers, and a Session no longer jumps to a drawer the moment you look at something else. Settings is rebuilt as seven pages — Appearance, Terminal, Launch Commands, AI Titles, Usage, Workspaces and Access — with the navigation split into what lives on this Mac and what lives on the selected Host. Every popover in the window (Host picker, web address, notifications, workspace opening and the window chrome) now comes from one menu implementation, the pane group shelf is counted in centimetres rather than guessed, and the whole app draws with the Kubai line icons and a selectable interface font. The right sidebar returns to being an Inspector: the in-app editor mode and its rendered Markdown and HTML preview are gone, and a file you pick there opens in the external editor you configured. Automatic Session titles now ask the model for a Chinese or English title depending on the conversation, weight the latest exchange over earlier context, and run at a lower temperature.",
        sections: [
          {
            title: "Added",
            items: [
              "Read the sidebar as a session feed. Sessions live in status drawers — running, waiting for you, and ended — instead of a tree that re-sorts itself, and a Session that is still working holds its place while you move around the window.",
              "Navigate Settings in two scopes. The seven pages are grouped into what this Mac stores and what the selected Host stores, so which machine you are editing is answerable at a glance, and the older section identifiers still resolve for links that point at Splits, Terminal Runtime, Editors, Notifications, Relay, LAN Pairing, Public Access or Remote Access.",
              "Bring every way another device reaches the Host onto one Access page: the serverless relay, an enrolled Relay, the LAN PIN window and the public Web route.",
              "Launch Commands are dragged by a handle and previewed live in a terminal, rather than edited blind.",
              "Pick the interface font (Geist, the system font, or your own) and read the whole app in the Kubai line icon set, with 136 applications in the running-app icon catalog.",
              "Rebuild the Usage page around the numbers that matter, and the Settings theme cards around what they actually change.",
            ],
          },
          {
            title: "Changed",
            items: [
              "The right sidebar is an Inspector again. The embedded editor mode, the in-app editor and the rendered Markdown and HTML preview are removed; the Inspector's Changes, History and Files tabs remain, and opening a file hands it to the external editor you configured.",
              "One menu for every popover. The Host picker, the web address, notifications, opening a workspace in another app and the window's own controls now share a single menu and anchoring implementation, so they open where they point and look the same.",
              "Count the pane group shelf in real units instead of guessed pixels, and give the pane-group pill and the Host footer a resting state that stays quiet until you reach for them.",
              "Ask for a title in the conversation's own language. The automatic title prompt now separates Chinese from English instructions, marks the latest exchange as the primary subject and treats earlier context as reference only, and samples at a low temperature so a title stops wandering.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Keep a cold terminal surface across a pre-mount reconcile. Recovering a Host no longer drops the surface it was about to show, so the first frame after a reconnect is the terminal you left rather than an empty rectangle.",
              "Stop a live Session from bouncing into the Working drawer as you navigate.",
              "Open the same Settings section twice. A deep link to a section that is already open now activates it, and a stale change handler no longer overwrites the page a newer link asked for.",
              "Restore the shell overlay on a CLI exit, and keep a freshly created Agent Session idle until its first turn actually completes, instead of showing it as busy.",
              "Resolve a CLI icon from inside an Xcode.app/Contents/Developer bundle prefix, and normalise the optical size of the Pi, OpenCode and Qoder glyphs so no icon sits a size off its neighbours.",
              "Align the light canvas and terminal to #FCFCFC, unify the blue tokens and button weights, and snap badges, toasts, tab bars, the host picker and the empty stage onto the same grid.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0. No method was added or changed shape, and this release migrates no state: the state schema stays at 4, an existing state file is read as-is, and there is nothing to back up before upgrading.",
              "The visible changes are Desktop interactions. A Session, its transcript and its durable history are stored the way they were, and an older Desktop continues to talk to a 0.46.0 Host.",
              "Losing the in-app editor is deliberate: Markdown and HTML files open in the external editor configured in Settings › Workspaces › Editors. Their rendered preview inside the window is no longer available in this release.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.45.2",
        dateISO: "2026-12-03",
        date: "December 3, 2026",
        title: "Warren retires a continued or restarted stopped Session, and keeps the sidebar Host order steady.",
        summary:
          "A release that keeps a continued or restarted stopped Session retired instead of letting it come back, and stops the sidebar from reordering its Host sections when you pick something in another Host. Resuming an Agent conversation or restarting a stopped shell now marks the ended record superseded in the same write that creates its successor, so the old stopped Tab no longer reappears once that successor is closed or ends again; the Host backfills the lineage for state written before this release, and the Desktop hides a stopped Tab whose conversation a running Session already owns. Restarting a shell Session asks the Host to replace the record atomically through session.restart, and falls back to create-then-delete on a Host that predates it. Selecting a project in another Host keeps the sidebar's Host sections in the order you configured. The JSON control protocol remains at 4.0: session.restart is additive, and the Session record gains an optional supersededBy that older clients ignore.",
        sections: [
          {
            title: "Fixed",
            items: [
              "Keep a superseded stopped Session retired. A resume left the ended record untouched, so the old stopped Tab came back as soon as its continuation ended or was closed, and a restart created a plain Session that left the replaced one beside it. Resume and restart now write supersededBy on the record they replace in the same store write that adds the successor, an ended Session that names a successor is no longer kept in the roster, and a successor that fails to start clears the marker it wrote. The Host also backfills the lineage for state written before this release, so an ancestor chain retired earlier cannot reappear.",
              "Restart a stopped shell Session atomically. Restart went through the ordinary create path in the stopped Session's workspace, so the replaced record stayed in the roster until something else removed it. It now asks the Host for session.restart, which launches the same command in the same workspace and retires the old record in one write; a Host that does not know the method falls back to create followed by a best-effort delete. Restarting a Session that was already restarted or continued is refused with the successor named.",
              "Keep the sidebar's Host sections in order. Selecting a project in another Host reordered the sections, because the newly active Host was always moved to the front. A Host that is already in the configured list now keeps its position, and only a window Host missing from that list is prepended.",
            ],
          },
          {
            title: "Changed",
            items: [
              "List a stopped Tab in the sidebar's workspace group. The group read only the active Sessions, so a stopped Tab that the roster keeps was visible in the tab bar but counted as nothing in the sidebar. It now reads the same listed set, so a workspace with only a stopped Tab still shows it, and a stopped Tab a running Session already continues stays hidden.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0. session.restart is the only new method, nothing existing changed shape, and an older Host answers it with an unknown-method error that the Desktop turns into create-then-delete.",
              "The persisted Session record gains an optional supersededBy. The field is additive, older clients ignore it, and the state schema stays at 4 with no migration step: an existing state file is read as-is and backfilled in place.",
              "A stopped record that this release retires stops appearing as a Tab. Its transcript and durable history are untouched, and no Session data is deleted.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.45.1",
        dateISO: "2026-12-01",
        date: "December 1, 2026",
        title: "Warren makes the update control keep its promise and renders Markdown and HTML in the editor.",
        summary:
          "A release that makes the update control do what its click promises, opens Markdown and HTML in the Embedded Editor as rendered pages, and stops a Host from mistaking a passive subscriber for someone who can answer the terminal. Clicking the update disc now downloads the release in the background and turns into a restart action once it is staged, and only that second click shows the installing overlay; the disc keeps its arrow, and a turning ring replaces it while the download runs. .md, .html and .htm files open in preview and toggle back to source with ⇧⌘V. Terminal queries are answered by the Host unless a focused peer is receiving the bytes and can reply itself, so a TUI that asks about a mode no longer waits for an answer that never comes. The JSON control protocol remains at 4.0: no method was added or changed, and this release migrates no state.",
        sections: [
          {
            title: "Fixed",
            items: [
              "Download on click, then offer a restart. The update indicator appeared only when the download was already staged, so the first click fell through to the installing overlay and the app looked busy before it had fetched anything. The indicator now appears as soon as a release is found; clicking it downloads in the background with a quiet, non-clickable state; once the release is staged the indicator becomes a restart action, and only that click shows the installing overlay.",
              "Show the arrow inside the update disc. The halo behind the glyph draws a solid core in the same tint, so it filled the cut-out arrow and left a plain blue dot. The glyph is painted in its own colour, and downloading uses the accent arrow inside a turning ring instead of a static mark.",
              "Answer terminal queries unless a focused peer receives them. The Host skipped its own query responder whenever any peer was attached, but a passive or unfocused subscriber cannot write input back to the PTY, and a newly subscribing peer receives only the post-checkpoint snapshot instead of the catch-up bytes. Such a session answered nothing, so a TUI waiting for a DECRQM or OSC reply timed out and disabled the feature it asked about. The Host now answers unless the peer receiving these bytes already holds the focused control lease.",
              "Open editor files through a payload URL. The file URI was assembled by string concatenation, so a path with characters that need percent-encoding, or a remote authority carrying a port, produced a URI the editor could not resolve. The URI is now built with URLComponents and passed in the open payload.",
              "Preview Markdown and HTML automatically. The Embedded Editor installed no association for either format, so a .md or .html file opened as source. The managed profile now associates .md with VS Code's built-in Markdown preview and .html/.htm with a small bundled Warren preview extension, and ⇧⌘V or the sidebar control toggles back to source. The extension is written into the managed extensions directory during prepare, so preview works offline, and an association a user already made is kept.",
              "Drop the mark from the empty worktree stage. The panel showed a terminal icon above \"No sessions here yet\"; the icon is gone and the title reads \"No sessions here\", so the empty state points at the tab bar instead of repeating a glyph the window already carries.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0, no method was added or changed, and this release migrates no state.",
              "Nothing persisted changes shape.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.45.0",
        dateISO: "2026-11-26",
        date: "November 26, 2026",
        title: "Warren fixes what a terminal draws mid-repaint and what it answers about a mode.",
        summary:
          "A release that fixes what a terminal draws while a program is halfway through a repaint, and what it answers when a TUI asks whether a mode is already on. A synchronized-output block is now tracked as a state that survives a chunk boundary, so a ESC[?2026h or ESC[?2026l split across two payloads is no longer missed, and a block counts as stalled only after it has been silent, not because a whole-block repaint takes longer than the old window; ordinary 10–20 KB frames no longer present half-painted grids. The Host answers a DECRQM query for a private mode as reset unless the mode defaults to set, so a TUI that turns synchronized output on is not told the terminal already had it on and stops using it for the rest of the session. The Desktop also recognises the kip CLI: it draws Kip's mark, including when bun launches it as bun …/kip-cli.js, and a shell Session running Kip is titled Kip instead of after the shell. The JSON control protocol remains at 4.0: no method was added or changed, and this release migrates no state.",
        sections: [
          {
            title: "Added",
            items: [
              "Recognise Kip. The Desktop's program marks gain Kip, so kip and kip-cli resolve to its icon, including when a bundled launcher hides it behind bun as bun …/kip-cli.js. A Session started as a shell and running Kip is titled Kip rather than after the shell, and a title the conversation earned still outranks it.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Track synchronized output across chunk boundaries. The scan looked for ESC[?2026h and ESC[?2026l only within one payload, so a sequence split across two chunks of the same frame was never seen: a missed open drew a frame early, and a missed close left the writer waiting for a block that had already ended. The last seven bytes of a payload are now carried into the next one and the block is a boolean, so a nested open no longer counts up and a close always ends it.",
              "Treat a silent synchronized block as stalled, not a slow one. The old window was measured from the block's first byte, so a whole-block repaint of 10–20 KB that drains in about 70 ms was declared stalled while it was still arriving, and the pane presented a half-painted grid. A block now counts as stalled only after 250 ms without a byte (2 s in total), and chunks that belong to an open block drain back to back, so the block closes sooner instead of waiting the yield quantum between slices.",
              "Answer DECRQM for a private mode as reset by default. The Host answered that every queried mode was already set, which told Bubble Tea v2 and Ultraviolet TUIs that synchronized output (mode 2026) was on before they turned it on, so they disabled it for the lifetime of the session. A recognised mode now reports reset, except modes that do default to set: 7 (auto-wrap) and 25 (cursor visible). The replies come from ghostline v1.6.2, which is now a tagged dependency rather than a local module override.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0, no method was added or changed, and this release migrates no state.",
              "v0.44.1 was tagged but no build was published, and its terminal change (a viewport-size request suppression) was reverted before this release: the reflow it was meant to stop came from the stall window above, not from repeating the request. 0.45.0 is the first published build with the fixes that replaced it, so its notes cover everything since 0.44.0.",
              "The Host now depends on the tagged github.com/abcdlsj/ghostline v1.6.2, so a fresh checkout and the Linux build resolve it from the Go module proxy; the local module override is gone.",
              "Nothing persisted changes shape.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.44.0",
        dateISO: "2026-11-22",
        date: "November 22, 2026",
        title: "Warren gives the editor its own sidebar mode and the Web client an appearance.",
        summary:
          "A release that gives the Embedded Editor its own mode in the right sidebar, brings the Web client a light appearance and a broad polish pass, and fixes the interaction details that got in the way on Desktop and iPhone. The right sidebar keeps the Inspector's Changes, History and Files tabs, and the Embedded Editor now opens from a trailing control beside the external IDE icon; in Editor mode its header carries a switch back to the Inspector and a close button that closes the sidebar and clears the Workspace's editor marker. The Web client gains an Appearance setting (System, Light or Dark) that applies before the first paint and carries through the terminal palette, the search decorations and the diff highlighter, and its phone layout gains jump to latest, control requests from the composer, roving focus on option groups, and overlays that lift above the keyboard. The Desktop stops letting a background shortcut, a blocking dialog or an Inspector field fight the terminal for the keyboard, and its Conversation reading surface is reset on a calmer type scale. Terminals on macOS 13 get Cmd+C and Cmd+V back while an input method is active, and a remapped modifier no longer leaks a phantom right-side modifier into Ghostty. The JSON control protocol remains at 4.0: no method was added or changed, and this release migrates no state.",
        sections: [
          {
            title: "Added",
            items: [
              "Open the Embedded Editor as its own right-sidebar mode. The Inspector's three tabs stay grouped on the leading side of the header, and a trailing control beside the external IDE icon switches the sidebar into Editor mode instead of adding a fourth tab beside Changes, History and Files. Editor mode has its own minimal header with a switch back to the Inspector, the external IDE control and a close button; closing the Editor closes the right sidebar and clears the Workspace's editor marker, while switching back to the Inspector keeps the editor running. The tab bar keeps one right-sidebar toggle, and DESIGN.md's Inspector section now describes the two modes.",
              "Choose an appearance in the Web client. Settings gains Appearance with System, Light and Dark, remembered per browser. The choice is applied by an inline script before the first paint, so a light reader never sees a dark flash, and it follows through to the terminal's light ember-paper palette, its search highlights, the diff highlighter, the browser theme colour and the light-theme contrast of the conversation surface.",
              "Pick the Workspace in the Web session sheet. The sheet that starts a Session now names its target and can change it, and choosing a preset from a Workspace's own menu starts the Session in that Workspace rather than the one that happened to be active.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Focus belongs to one surface at a time on the Desktop. A blocking dialog, an update overlay, the command palette, a menu and the Inspector's own fields now each take the keyboard and make the terminal relinquish it, and the global shortcuts that a modal owns are ignored while it is up. The commit box and the pull-request composer report focus to the Inspector, so the terminal stops wearing focused chrome underneath a field that is being typed into, and the commit box says whether it stages and commits every file or only the staged ones. Plain Return inserts a newline in the commit message and Cmd+Return commits, the branch refresh moved onto the branch card, and a collapsed sidebar no longer keeps its width in the window's minimum.",
              "Read the Conversation on its own scale. The answer is set at 14/21 with headings, lists, tables and code aligned to that grid, each turn carries its own footer row, and the pending panels stack as separate cards over the composer instead of sharing one box. Disclosure chevrons keep a fixed leading slot so the work trail and thought share one vertical axis, and every column of a short table stays flexible so it lines up with full-width code and cards.",
              "Polish the Web client's phone and desktop surfaces. The Agent view gains a Jump to latest button when the reader is away from the bottom, a view-only composer says so and takes control on tap, single-choice option groups use a radio role with roving arrow keys, and tooltips name their shortcuts. The file diff keeps its header while the code scrolls, follows the appearance for its syntax theme, and uses arrow keys between its Diff and File tabs; the Inbox, search and PWA badge also count a program's own status mark, not only an Agent's. The soft keyboard's inset is published on :root so dialogs, sheets, the search panel and the Git panel lift above it, and a negative viewport offset from iOS rubber-band overscroll no longer invents a phantom inset.",
              "Keep the iPhone readable and reachable. Status colours now come from one table, the composer keeps + leading and Send trailing at every text size with the middle chips scrolling instead of pushing them off-screen, a single-line draft is never clipped by its own fade, and the diff header stays pinned above horizontally scrolled code. The Inbox names its filters with a status dot and count, the pairing scanner centres its reticle between the labels, and the terminal opens only explicit http or https links. The embedded editor's own controls are re-injected when the code-server action bar re-renders, from startup hydration, a sash narrowing or a resize, and Markdown preview detection falls back to the editor's data-uri when the status bar has not mounted status.editor.mode.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Restore Cmd+C and Cmd+V in terminals on macOS 13. When an input method was active, NSEvent.characters(byApplyingModifiers: []) could return nothing, and the command chord reached Ghostty without the unshifted codepoint its keybind matching needs, so copying and pasting in a terminal did nothing. The unshifted codepoint is now read from the active keyboard layout before the lookup falls back, and an unbound command chord no longer emits literal text into the PTY.",
              "Stop leaking right-side modifier bits. A right-side or remapped modifier (Caps Lock mapped to Right Control, for example) kept its device-dependent bit after .control or .command was stripped for consumed_mods, so Ghostty saw a modifier the person was not holding. Each right-side bit is now gated on its aggregate logical flag.",
              "Stop flashing the Welcome screen while a relay token rotates. An unauthorized socket now shows a reconnecting state and waits for the refresh to fail before it reports the error and drops the client back to the welcome chrome.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0, no method was added or changed, and this release migrates no state.",
              "Nothing persisted on the Host changes shape. The Web client stores its appearance under a new warren.theme key in the browser's local storage; a browser that never opened Settings keeps following the system appearance, as before.",
              "The right-sidebar change is a Desktop interaction change only: the Inspector's tabs, their methods and the Workspace editor marker are the same, and a session that had the editor open still has it running when the Inspector is shown.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.43.0",
        dateISO: "2026-11-21",
        date: "November 21, 2026",
        title: "Warren titles sessions with a free hosted model and stops working the hot paths.",
        summary:
          "A release that adds a free hosted model for session titles, lets Antigravity sessions take the name agy gave them, and removes the work that made long sessions and large Workspaces slower than they need to be. Settings → AI titles now offers a Provider choice: Cloudflare Free, the hosted Warren title service, or the custom OpenAI-compatible API that used to be the only option. The free provider needs no key and no configuration beyond switching titles on; it sends the first exchange to title.warrenai.xyz and keeps a per-device daily quota, and a Session keeps the title it already has when the quota or the network says no. The Host also reads the name agy stores for its own conversation and prefers it over its own title request, and a shell that already runs agy in a relocated home now becomes an Agent instead of staying a plain terminal. The desktop app, the Host and the web client stop retaining, blocking and invalidating on their hot paths: the terminal no longer records every byte for a snapshot production never reads, split drags commit once instead of per pixel, the git panel and file diffs run their queries in parallel, and the web client keeps its memo boundaries and its diff worker pool. The JSON control protocol remains at 4.0: no method was added or changed, and this release migrates no state.",
        sections: [
          {
            title: "Added",
            items: [
              "Choose the free hosted title provider. Settings → AI titles gains a Provider choice between Cloudflare Free, the hosted Warren title service, and Custom API, the OpenAI-compatible endpoint that was the only option before. The free provider needs no key: the Host writes one random device ID into its settings and sends it only so the service can count that device's daily quota. It sends the first exchange when a Session starts, and recent text when a title is regenerated; conversations and generated titles are never logged or stored, and the service keeps salted hashes with daily counters. Titles stay best effort: a device's 50 a day, an address's 300 a day or the shared pool's 2,500 a day can refuse a request, and the Session then keeps the title it already had rather than waiting on one. Test Connection checks the service is reachable without saving anything.",
              "Title Antigravity sessions from agy's own name. agy names its conversations and stores the name in conversation_summaries.title, and the Host now reads that row for the bound conversation and prefers it over its own title request, the way a Codex thread name or a Claude ai-title event is already preferred. The summaries database has a live writer, so it is opened read-only with a one second busy timeout, and a conversation agy has not named yet keeps Warren's own title request as its fallback.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Stop the desktop app retaining and re-deriving on its hot paths. The terminal ANSI text and style recorder is now opt-in for TerminalProbe and tests, so a production surface no longer keeps a growing copy of a Session's lifetime output beside Ghostty, or parses the same bytes twice; the synchronized-output scan reads the payload in place instead of copying it to a heap array per frame. Dragging the editor split or a pane divider now holds the ratio locally and commits it once on release, so the layout tracks at frame rate instead of spamming an @AppStorage write or a pane-group RPC and its conflict reload per pixel. External IDE options and their normalized icons are resolved once per install rather than on every Workspace switch, the desktop event store asks SQLite for count, minimum, maximum and contiguity instead of loading every event to find them, and conversation Lead derivation and inline markdown styling are cached per feed revision, with streaming text taking a bounded path.",
              "Bound and parallelize the Host's hot paths. The git panel runs its independent reads in parallel and releases the mutation lock as soon as fetch finishes instead of holding it through status, log, branch and pull-request lookups; git status and file diffs run their git reads concurrently and skip numstat for a side that has no changes; the output ring is a fixed circular buffer with append and byte accounting that no longer rescans or shifts frames; the in-memory canonical event cache keeps the newest 2,000 events plus every interaction.* event; usage queries take a read lock and skip the attribution resolver for an event that carries no usage; and on macOS one lsof call resolves every process's working directory instead of walking the worktree and then one subprocess per pid. The program-status scanner reuses its buffer while still refusing to grow on a malformed sequence.",
              "Keep the web client's memo boundaries and its worker pool. Sidebar, TopBar and the new-session callback are stable, so terminal output and Agent batches stop re-rendering navigation and the Agent toggle; the diff worker pool stays mounted while a diff loads or fails instead of being torn down and rebuilt; momentum scrolling is frame-rate independent and measures the row height once per gesture; and the keyboard inset now adjusts when the keyboard shrinks as well as when it grows.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Turn a shell running agy in a relocated home into an Agent. A Session created as shell can still hold an Agent when the CLI is started inside it, but the Host only learned engine homes it had already seen, so a --gemini_dir it had not met kept the Session a plain terminal. The Host now reads the engine home from the running process, installs its bind hook there, and resolves the transcript from the binding's own home rather than only from ~/.gemini.",
              "Split a streaming answer that contains code. Streaming markdown stopped splitting at the first < or link definition anywhere in the text, so an answer with an HTML, JSX, XML or C++ snippet inside a fenced block fell back to one block and re-rendered the whole answer on every token. The check now applies only outside a fence.",
              "Leave browser find alone in Agent and diff views. A ⌘F or Ctrl+F while the Agent conversation or a file diff was showing now opens the browser's own find, instead of swallowing the shortcut for terminal search.",
              "Precache the Agent markdown module. The service worker's shell list was missing assets/agent-markdown.js, so an offline launch could miss the module the conversation needs.",
              "Recompute a message's overflow flag when its fold changes. The flag was only recomputed by a resize observer, so a long prompt that was expanded or collapsed could keep its old fade and scroll state.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0, no method was added or changed, and this release migrates no state. The provider rides on the existing settings read and update and on settings.testOpenAI, as a new titleProvider parameter; a Host that predates this release ignores that parameter, keeps using the custom endpoint, and reports no provider, so a client keeps the previous AI-titles page.",
              "Two optional keys are new in the Host's settings: titleProvider and titleDeviceID. An existing Host writes neither until the provider is chosen or the free provider is first used, and an empty provider keeps the custom OpenAI endpoint for a Host that already had one. Nothing persisted changes shape.",
              "A title request never blocks a Session, and the free provider cannot hold one up: a rate limit, an exhausted quota or an unreachable service leaves the existing title in place, exactly as an unreachable custom endpoint did.",
              "The hosted title service is deployed on its own from TitleService/ (a Cloudflare Worker with a D1 quota database) and is not packaged into Warren.app; the app knows only the endpoint.",
              "The Linux build no longer uploads a workflow artifact on every push. A published release attaches warren-headless-linux-amd64.tar.gz to the GitHub Release, the job can be re-run for a tag without republishing, and its checksum file names the tarball instead of the runner's absolute path.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.42.1",
        dateISO: "2026-11-19",
        date: "November 19, 2026",
        title: "Warren can copy a handoff brief instead of delivering it.",
        summary:
          "A Desktop patch that lets a handoff brief be copied instead of delivered, and keeps a shell-bound Agent named after a rebind. The Handoff page now offers Copy as Markdown beside the two ways of writing the brief, so the text can go into a Session the person starts themselves: it uses the mode the page has selected and creates no Session. The Host releases the first message's one-shot naming claim wherever it clears a Session's name, so a rebind no longer leaves a Host with no title model reading Shell for the rest of the conversation, and a shell-bound Agent no longer takes the launch's own Shell default as its name. The JSON control protocol remains at 4.0, no method was added or changed, and this release migrates no state.",
        sections: [
          {
            title: "Added",
            items: [
              "Copy a handoff brief as Markdown. The Handoff page now offers Copy as Markdown beside the two ways of writing the brief, so a person can paste the text into a Session they start themselves instead of having Warren create and fill one. It uses the mode the page has selected and requests no new Session. Agent mode asks the source Agent for its turn as the delivered brief does, so the row is offered only where that Agent can still take one.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Keep the first-message fallback naming a Session after its Agent rebinds. A provider rebind clears the Session's name, but the fallback's one-shot claim was not released with it, so a Host with no title model left a shell-bound Agent reading as Shell for the rest of its life. The claim is now released wherever the projection and the name are reset.",
              "Stop a shell-bound Agent from taking the launch's Shell default as its own name. The Host fixed that title when it launched the shell, so it names the launch, not the Agent: the row reads the Agent's name instead, and the name the conversation earned still outranks both.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0, no method was added or changed, and this release migrates no state. session.handoff.brief is the one method the copy uses, so a Host that predates 0.42.0 reports the error instead of returning text; nothing else is affected.",
              "Nothing persisted changes shape. Copying a brief reads the same method a handoff does and writes nothing; the naming fix only changes when the Host releases a claim it already kept in memory.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.42.0",
        dateISO: "2026-11-18",
        date: "November 18, 2026",
        title: "Warren hands a long Session to a fresh one from a brief.",
        summary:
          "A release that lets a long Agent Session start a fresh one from a brief. The + menu gains a Handoff row for an Agent Session, with a countdown of the prompt cache that Session still has. Its page chooses who writes the brief (the source Agent, cheap while its cache is warm and a full read once it is cold, or Warren extracting it from the recorded conversation with no model call) and the Agent to continue in. The new Session opens at once, and the brief lands in its input for the person to send. The Host answers three methods for it: session.handoff.status, session.handoff.brief and session.draft. A quit now ends the embedded editor's server instead of leaving it to launchd, and the next launch sweeps what an earlier run left behind. The JSON control protocol remains at 4.0, since the three methods are additions and no existing method changed, and this release migrates no state.",
        sections: [
          {
            title: "Added",
            items: [
              "Hand off an Agent Session from the + menu. A long Session carries decisions and context that a new one cannot see, and retyping them is what people skip. The menu now offers Handoff for an Agent Session with how much of its prompt cache is left beside it, redrawn each second while the menu is open. The page picks the brief and the Agent to continue in; a target that supports both interfaces offers Terminal and Chat on hover, as the preset rows do. The new Session is created at once rather than after the brief, so the Tab appears immediately, and the brief arrives in its input without being sent, which leaves the person the last look before it goes.",
              "Report what a handoff would start from. session.handoff.status answers the source Session's provider and model, when it last took a model response, the cache lifetime to count that against, the input tokens of that last call, and whether the Agent can take a turn now. The Host does not see the provider's cache, so the lifetime is the documented one (Claude five minutes, OpenAI the lower end of its range) and is flagged as an estimate where no value is documented, such as Gemini's implicit cache. An Agent that is working, blocked, exited or waiting on an approval is reported as unable to answer.",
              "Write the brief from either side. session.handoff.brief takes a mode. In extract mode the Host assembles it from the recorded conversation with no model call: the person's messages verbatim within a character budget that keeps the newest, the files edit and write tools changed named relative to the Workspace, and the Agent's last reply. In agent mode the source Agent answers a fixed section prompt in a turn of its own, bounded at five minutes, and its reply becomes the brief. Both are appended with what Git can report about the Workspace (path, branch, ahead and behind, uncommitted changes) and a pointer to the earlier conversation, so the new Agent does not take those facts from recollection or read the whole transcript to find them.",
              "Type the brief into a new terminal Agent. session.draft writes text into a terminal Agent's input without submitting it. A Session that has just started has not drawn its prompt yet, so the Host waits for output that has stopped changing, no earlier than two seconds and no later than forty-five, and types only then; a Session with no terminal, such as a Chat, is refused rather than silently skipped.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Create and select a Session through one path. Creating a Session ran inside one long block, so nothing else could start one alongside it. It is now split into a guard the caller holds and a create-and-select step, which lets a handoff start the new Session and ask for the brief at the same time, and keeps the existing rule that one Workspace never runs two creations at once.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Name the files pi edits in a brief. pi reports an edited file only in its tool input, so a brief extracted from a pi Session named no changed files at all. The path is now read from the tool input when a provider reports no file list, and files inside the Workspace are named relative to it the way Git status names them.",
              "Fit the cache label on the + menu row. The row carries a short label, so a warm cache reads without being clipped by the row's trailing chevron.",
              "End the editor server instead of leaving it to launchd. Closing the last window terminates the app before SwiftUI reaches the editor model's stop(), so the code-server the model launched was reparented to launchd and outlived Warren; nothing collected those, and they had accumulated one per quit, each holding a loopback port and a process group. A quit now ends the servers this process launched from applicationWillTerminate, matched on parent pid, and forwards SIGTERM and SIGINT to NSApp.terminate with a two second backstop, which is the path the install and run scripts fall back to. A launch still sweeps what earlier runs left: the sweep starts in the model's init and settles before any server is launched, only servers reparented to launchd are signalled, and session sockets are recognised by their file type rather than their name (a path past the kernel's 104 byte limit loses its .sock suffix) and removed when no surviving command names them.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0: three methods were added and none changed, and this release migrates no state. A Host that predates them answers them as unknown, so the Handoff row shows no cache and a handoff reports the error instead of a brief; the Session itself is unaffected.",
              "Nothing persisted changes shape. A handoff reads the journal and types into a live terminal; no Session record, binding or projection gains a field.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.41.0",
        dateISO: "2026-11-17",
        date: "November 17, 2026",
        title: "Warren finds the Agent a Session is actually running.",
        summary:
          "A release that finds the Agent a Session is actually running. A launcher may give every provider a directory of its own and state it in the session's environment as WARREN_AGENT_HOME, and the Host could not see it: a session in its own claude config_dir, codex_home or agy gemini_dir bound nothing, so its Agent view stayed empty. The hook now carries that directory into the binding, the Host installs its hook there, and the directory lookups try the homes the Host has learned in the order it learned them. A title request that fails now falls back to the person's first message, a stopped Session without a Tab leaves the sidebar with it, and a folded sidebar row keeps only the dots it was already drawing. The JSON control protocol remains at 4.0, no method was added or changed, and this release migrates no state.",
        sections: [
          {
            title: "Added",
            items: [
              "Learn an engine home a launcher states, and bind there. The Host covers the engine's shared home when it installs its hooks at startup, but a launcher that gives every provider a directory of its own states that in the session's environment, and the Host could not see it, so such a session bound nothing and its Agent view stayed empty. The hook now records the directory in the binding and the Host installs its hook there, which makes the next session in that directory bind exactly. Before the first hook fires the running engine is asked instead: agy names its directory on the command line, which both platforms expose. macOS does not hand another process's environment to a reader, so a launcher's variable is learnable there only through the hook the engine runs. Nothing in this path knows which launcher created the session: one variable, one hook, and the engine's own layout.",
              "Try the directories the Host knows, in the order it learned them. A session with no binding yet was matched only against the engine's default home, or the running engine was inspected, so a directory another session had already reported stayed invisible until something re-read it and a new session in a known directory stayed unbound for a poll. The Host now keeps the homes it knows per provider, its own first and then each one a session reported, and tries them in that order before looking at processes. Learning appends to the order, so it happens once per directory. It also fixes what a reported directory holds for agy: it is the gemini_dir, and the conversations live in the product directory under it, whose name differs between the CLI and the desktop build.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Find the engine by name instead of walking the workspace. Learning a home ran the workspace-wide process scan, which on macOS walks the whole tree with lsof every time; once the binding was missing, that was every few seconds in a large checkout. One pass of the process table now names the engines, and only those processes have their cwd resolved.",
              "Keep only the dots on a folded sidebar row. A folded Project, Task or Workspace row drew one dot per Session with a state and then the number of Sessions; the number was a second thing to read on a row whose job is only to say something is hidden here, and it sat between the dots and the fold chevron. The dots stay, drawn inside the row's trailing rail beside the chevron, with the plus slot arriving on their left on hover, which is where a folded Workspace row already put them.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Name a Session from its first message when the title request fails. A configured title endpoint that could not answer (an unreachable host, a handshake that timed out, a response the validator rejected) left the Session reading as the name the Host gave its kind for the life of the conversation, because the first-message fallback only ran when no endpoint was configured at all. The failure path now writes the same label the unconfigured Host writes, through the same guards: a manual rename is never replaced, a provider name that lands afterwards still wins, and a conversation that was rebound or cleared is not labelled from the old one.",
              "Never let a guess take a conversation another Session holds. Looking a directory up by workspace and time is a guess, and the Host already refused such a guess when another running session held the file, but that rule only guarded the fallback finder, so the new directory lookups could bind two sessions to one conversation and then persist it. Every workspace-time result now answers to the same rule through one helper, and a session without a hook waits for its own hook instead of sharing another's conversation. The lookups also tighten what they may touch: the CLI reads its own product directory even when it shares a gemini_dir with the desktop build, a hook is installed only in a directory the engine already made, a path that cannot go into the binding's JSON is left out rather than escaped into a different path, the learned list is bounded, and the directory search runs on its own cadence instead of every reconcile tick.",
              "Drop a stopped Session's sidebar row with its Tab. The sidebar listed every ended Session while the Tab list and the click path kept only the ones the Host still has a Tab for. After a Resume the old record lost its Tab but kept its row: quiet, and inert, because the row's open was refused. The same dead row appeared for any Session closed in a Workspace that still had a live one. The tree now lists exactly what can be opened: every active Session, and the stopped ones whose Tab the projection was built with.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0, no method was added or changed, and this release migrates no state. The engine home is an added field in the Host's own binding file, which the Host rewrites; no persisted Session shape changed.",
              "A session in a directory the Host has learned binds from its next hook. A session that never bound needs no migration, and no Agent conversation is rewritten.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.40.0",
        dateISO: "2026-11-16",
        date: "November 16, 2026",
        title: "A program says what it is doing, and an Agent names itself.",
        summary:
          "A release that lets the program inside a terminal say what it is doing, and lets an Agent name itself. Any program can report its state over OSC 7501, and the Host now parses that protocol on every Session's output path and answers its feature query, so the Desktop, iOS and the Web all draw a program's state through the one activity mark beside a Session's name. A program that reports a title names the Session it runs in, and a Host with no title model configured names a Session from the person's first message instead of leaving it at its directory. The JSON control protocol remains at 4.0, no method was added or changed, and this release migrates no state.",
        sections: [
          {
            title: "Added",
            items: [
              "Read program status from terminal output on the Host. Any program can say what it is doing (idle, working, done, blocked, error) over OSC 7501, and the Host now implements the spec's pair grammar, base64 free text, id tree and hard limits, keeps one record set per terminal, and answers the feature query a program waits for before it reports. It runs on the output path for every Session, attached or not, so a program's state is already known when a client attaches later, and no client parses the escape sequence. A malformed report is discarded whole: an unknown state never degrades into idle, and decoded free text is refused when it carries a control character, so a record can never act as markup or as a terminal command.",
              "Draw a program's state through the one activity mark. A program status rides the roster snapshot and the dedicated metadata delta beside the OSC 133 state, so a program that reports on every progress tick does not re-send the Session entity, and an omitted status means the records were cleared. The Desktop, iOS and the Web resolve it against the same mark table an Agent's status uses instead of a second mark type, so there is one ladder, one palette and one trailing dot per row: working animates, blocked takes the attention hue split by kind (permission reads as approval, question as input, anything else as unnamed), error reads as failed, and idle draws nothing. An Agent status still outranks a program status, because it is the richer fact about the same process, and a program that never binds an Agent still gets a mark. done draws the finished mark and keeps drawing until a new report replaces it, since a report carries no record of having been read; the program's own message leads the row's second line.",
              "Name an Agent by its own program title. The protocol makes the root record's label the window title, so a program that names itself now ranks above the name Warren generated for the Session and below the user's own rename: the custom title first, then the program's title, then the Host's title. Only an Agent takes it (a shell is named by where it is, so a program reporting plan does not rename the Session it runs in), and only the root record counts, because a child record's label names one thing the program is doing rather than the program. The Host carries the title beside the summary, which stays the most urgent record, and Transport, the Desktop, iOS and the Web all read it from there.",
              "Name a Session from the person's first message when no title model is configured. A Host with no title model left every Agent Session named by its directory for the whole conversation; it now keeps the first thing the person wrote, stripped of the scaffolding around it (provider context blocks, front matter, a pasted code block or JSON body, a leading slash command, a list marker, inline markup), and writes no name when nothing readable is left. The fallback runs on the lifecycle tick, after the provider's own name has had its chance and only while no title model is configured, so nothing above it in the chain is displaced. It writes one name per conversation and records it as the Host's own, so a provider name that lands later still replaces it while a manual rename never does. A provider that names its own conversations but stays silent now falls back to the same label instead of issuing a request it has no endpoint for.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Make the sidebar's Host foot one line at rest. The foot kept a 34pt tile row open beside its count, so a rest-state foot was a label after a row of empty squares. At rest it is the count alone, on the rows' own inset; under the pointer the tiles fan in ahead of it, each with its letter and its reachability, and the label follows them so the pointer never sits on the name it is reading out. At rest the tiles overlap to 7pt, so they stay plain swatches until the pointer fans them, and the label reads 2 more hosts instead of Other hosts beside the same count. The label names what the foot can switch to, so the window's own Host is visibly uncounted: a window on one of two saved Hosts reads 1 more host, where naming the whole set read 2 hosts beside a single tile.",
              "Drop the initial tile from the sidebar's header. The lettered tile sat in front of the Host name while the row under it already spelled out the connection, so the header read twice; the name and its subtitle now take the full width, and the tile stays on the collapsed rail and the foot's stack.",
              "Retire the onboarding film and refresh the screenshots. The film was recorded against the two-Host sidebar and no longer matched the Desktop, so the page and the README keep the terminal demo as the only demo in that section; the screenshots now show a real single-Host session, and their alt text describes what each one shows.",
              "Remove the em dashes from the English prose across the documentation.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Answer the program status query before the batch's other replies. A program that asks for its device attributes in the same write stops listening for the feature answer once they arrive, and pi does exactly that, so an answer that followed the device report was dropped and pi never enabled OSC 7501. Answering first makes an unattached Session, where the Host's own responder answers the device report, behave like an attached one, where the client's emulator does. The scanner also stops copying every output batch: an ordinary 32 KiB batch went from 10.9µs and a 41 KiB allocation to 1.1µs and none.",
              "Advance the roster revision when a program's status changes, so a client reads the change as a new snapshot instead of a repeat of the last one.",
              "Keep the shell's own inference beside the program's report in a Desktop row. The row takes the louder of the program report and the shell's OSC 133 inference, and the Tab keeps following the row.",
              "Centre the Host tiles that carry no letter. A Text with nothing in it still took the line box, so the rest-state swatch in the foot's stack sat off centre inside its square.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0, no method was added or changed, and this release migrates no state. A program status is a roster-only projection and is never persisted with the Session record, so a Host restart begins with an empty record set, which matches the protocol's rule that a full reset clears every record.",
              "The Web bundle is rebuilt for the new mark. A client older than this release shows no program status and no program title, and continues to work.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.39.0",
        dateISO: "2026-11-13",
        date: "November 13, 2026",
        title: "Every Host keeps its own row in the sidebar's foot.",
        summary:
          "A Desktop release that closes the multi-Host sidebar's last two gaps. The sidebar's foot no longer stands the window's own Host in as Multiple hosts: every row in its panel names its own machine and carries its own add/remove control, so a Host that was put into the tree can be taken out again. Inside the tree, a Host's heading loses the tile that led it and takes Avenir Next's condensed cut, and the empty states under it move off the system face onto Avenir Next. The JSON control protocol remains at 4.0, nothing outside the Desktop app changed, and this release migrates no state.",
        sections: [
          {
            title: "Fixed",
            items: [
              "Name the Host in the sidebar's foot panel, not the tree. Once the sidebar listed a second Host, the panel's selected first row took the sidebar header's Multiple hosts summary as its name, so the one row a person switches from named no machine. It now reads like every other row there: the endpoint's label, then where the Host is and how it is reached.",
              "Let the window's own Host leave the sidebar. That row hard-coded itself as displayed and carried no membership control, so the Host the window was on could be added to the tree but never removed. Each row in the panel now owns its own switch. A catalog with no display section keeps no switch on the current Host, because the sidebar lists it by definition and there is nothing to toggle.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Set a Host's heading inside the sidebar's tree in Avenir Next Condensed. The heading shares its row with the rule, the Session marks and the disclosure, so the wide cut pushed those aside on a long machine name; the condensed face keeps the name with the project names below it and leaves the row its room. A Chinese name keeps the system face at a half point less.",
              "Drop the tile in front of a Host's heading. It repeated the first letter and a connection dot the name and the trailing state already say, and without it the name starts on the same edge as the section labels, as a Host header should. The heading is now one labelled rule.",
              "Set the sidebar's empty states in Avenir Next: the line that says why a section is empty, the one that says how many Workspaces a filter hid, and the way out of each. The copy is read once, like the headings beside it, rather than scanned like the rows.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0, no method was added or changed, and this release migrates no state. No Host, CLI, Web, iOS or Relay behaviour changed; the work is confined to the Desktop app's sidebar.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.38.1",
        dateISO: "2026-11-13",
        date: "November 13, 2026",
        title: "The last two system surfaces, drawn by Warren.",
        summary:
          "A Desktop patch that draws the last two surfaces Warren still handed to the system and makes the release gate see the Desktop app's own tests. The question a mounted disk image asks, and a Conversation answer's More menu, now come from Warren in Warren's own type instead of from a system alert and a system menu; the embedded editor's file tree narrowing script installs last, where it can act; and scripts/verify.sh now runs swift test at the repository root and the onboarding tests, so the app test that went stale in 0.38.0 is fixed. The JSON control protocol remains at 4.0, nothing outside the Desktop app changed, and this release migrates no state.",
        sections: [
          {
            title: "Changed",
            items: [
              "Ask the disk image install question in Warren's own dialog. A mounted Warren disk image used to raise a system alert in the system's type; it now draws the one dialog every other confirmation uses, with the same footer, so the release that installs Warren asks its one question in Warren's own voice. Installing an older build still reads as destructive (the confirm button says Install Older Version), and the question waits in the app until the window can show it, so a prompt raised while the window is still mounting is not lost. A newer mount replaces an unanswered question and declines the older one, which keeps the image usable after it was dismissed.",
              "Open a Conversation answer's More menu as Warren's own menu. The ellipsis beside an answer was the one list in the window drawn as a system menu; it now uses the same context menu as every other menu, with the same Copy Markdown and Retry Turn actions, and keeps its More tip and its button role for assistive technology.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Install the embedded editor's file tree narrowing script last, at document end. It only acts once the workbench has laid out, so it now runs after the scripts that paint the ground and rearrange the workbench rather than between them, and its test covers the order, the injection time and the source it injects instead of only counting the scripts.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "scripts/verify.sh now also runs the app target's own tests (swift test at the repository root) and the onboarding Worker's tests, beside the package tests, the Relay and Headless race tests and the non-visual UI probes. 0.38.0 shipped with one stale app test because verify never ran them; that test is fixed here.",
              "The JSON control protocol remains at 4.0, no method was added or changed, and this release migrates no state. No Host, CLI, Web or iOS behaviour changed; the work is confined to the Desktop app and the release script.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.38.0",
        dateISO: "2026-11-13",
        date: "November 13, 2026",
        title: "One type system across three apps, and one bubble for what floats.",
        summary:
          "A release that carries one type system across Desktop, iOS and the Web and draws every floating surface with one bubble of Warren's own. Text a person reads once (a title, a name, a dialog, a popover row, a settings page, an empty state, a tooltip) takes Avenir Next, a branch ref takes its condensed cut, and the dense rows beside them keep the system face. Tooltips and hover cards are drawn by Warren now rather than by the system; every confirmation goes through one dialog; the right sidebar's tabs share one external-editor button; a Shell Session's Tab says whether it is running and what, and its second line says where. The JSON control protocol remains at 4.0 and this release migrates no state.",
        sections: [
          {
            title: "Changed",
            items: [
              "Set the text a person reads once in Avenir Next across all three apps: page and screen titles, project names, dialog titles, popover rows, settings page and group headings, the settings navigation, empty states and tooltips. Each size sits a half point over the SF size it replaces, because Avenir's lowercase sits lower. Only Latin runs change (Avenir Next has no CJK glyphs, so a Chinese name keeps the system face and its fallback), and every iOS size is set relativeTo: its text style so Dynamic Type still scales it.",
              "Set a branch ref in Avenir Next Condensed Medium wherever a ref is named: the sidebar, the Inspector's branch strip and branch card, the iOS Changes page and the Web's Git panel. The face moved into WarrenTypography so app-target views set branches the way the sidebar always did.",
              "Name the remaining roles instead of restating a size at each call site. A dense row keeps the system face, but its cells now take named tokens, including a new count for a number drawn on its own: the Inspector's section counts and the sidebar's tab count were three sizes of one role, and count sets it in tabular digits so a changing number does not shift the text beside it. A +12 -3 sum stays monospaced, because those digits form a column down the rows.",
              "Draw tooltips with one shared bubble. The remaining AppKit .help tips on Desktop moved onto warrenTooltip, so every tooltip takes the same Avenir Next bubble, the same dwell and the same wrapping, which breaks a long tip at 320 points instead of running off the window. On the Web the native title tips became one delegated bubble per page: the first waits 450ms, the next shows at once while one is up or within 300ms of it hiding, a 60ms grace lets it glide between neighbours, and click, key or scroll dismisses it. It flips above a control with no room below, stays 8 points inside the viewport, shows nothing on touch input, and drops the glide under reduced motion. Since the drawn bubble is hidden from assistive technology, a control whose tip also describes it now carries that text as its description.",
              "Give every Session hover one shared detail card: shell rows, Agent rows and the pane title rest on one card with one dwell and one placement, with each value in its own face. A list row's tip also stopped trailing the pointer: it waits a full second every time and never glides between rows.",
              "Ask every confirmation through one dialog. Task, Workspace, project and Host deletion and the usage reset now use the same confirmation dialog and the same footer, a field's label is Avenir Next Medium at 12, and input fields default to the proportional face the names in them want, with code-like fields opting into monospaced.",
              "Draw the update card from the popover tokens and say one thing per line: the footnote says Sessions keep running, and a slow restart says it is still restarting rather than repeating the progress above it. The update chip takes Avenir Next, with letter spacing kept for the BUILD capitals only.",
              "Give the Settings rail an icon per page, so the navigation names what it leads to instead of asking the label to carry it alone.",
              "Set the right sidebar's Changes, History, Files and Editor tabs in Avenir Next, medium at rest and demibold when selected, each reserving its selected width so switching one does not nudge its neighbour. The external editor's split button became a single button drawn with the editor's own app icon; choosing another editor moved to its right-click menu, which also links to Manage Editors.",
              "Report a Shell Session on its Tab: a dot says whether it is running or failed and the label carries the running command, so the state is readable without opening the pane. The sidebar's second line says the full command when there is room and the tail of the path when the row is working in a directory.",
              "Quiet the empty stage: its title and line take Avenir Next, and its tile drops to 40 points with a light glyph and a softer border. A worktree with no Session now says so instead of showing the stage bare, and an iPhone Workspace with no Sessions says what the empty state is and what starts one, in the words Desktop uses.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Narrow the sidebar's trailing overflow fade from 14 points to 10: at 14 it still ate most of the last word, and 10 is about one glyph, enough to say the line goes on.",
              "Size a Session row's age column to the age it draws, and let the activity line run to the row's edge. The line reserved the title's 30-point age column on every row, so when the title had no age the line stopped 30 points short and that empty band read as a fade three times its width.",
              "End the solo pane pill at its title until the pointer reveals its controls, so a single pane no longer draws an empty strip beside its own name.",
              "Name the Host in the sidebar header without its address. The second line no longer falls back to the endpoint's ip:port: it reads This Mac or Remote, then an endpoint label when that says more than the name, or the connection state in its tone, and the address moves to the hover card.",
              "Open the embedded editor's file tree at its minimum width, so the tree starts where a file name still fits and the editor keeps the rest of the pane.",
              "Keep a Session's card closed once its row is clicked: a click, key or scroll while the pointer rests on a Session now ends the card and holds it shut until the pointer leaves.",
              "Keep the Web settings search text clear of its icon: the generic settings rule outranked the search field's own, so the text took a monospaced face and padding meant for another control, and the placeholder ran under the icon.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0, no method was added or changed, and this release migrates no state. The Host, CLI and Relay are unchanged; the work is in the design system's text tokens and the Desktop, iOS and Web views that read them, plus the two iOS-only build fixes needed to compile that target.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.37.0",
        dateISO: "2026-11-13",
        date: "November 13, 2026",
        title: "One window, more than one face, and a rule for each.",
        summary:
          "A Desktop-only release that gives the window a type system instead of one face: what a person reads once (a project name, a settings page, an empty state, a menu caption, a tooltip) takes Avenir Next, a branch ref takes its condensed cut, the Projects / Tasks tabs take Seravek, and everything scanned in a dense row keeps the system face. The tree's four levels, its row kinds and its 300-point width are unchanged; the JSON control protocol remains at 4.0 and this release migrates no state.",
        sections: [
          {
            title: "Changed",
            items: [
              "Give the tree a second family where it earns one: Projects and Tasks are the rows a person reads first, so their names are Avenir Next Medium at 14. Only Latin runs change: Avenir Next has no CJK glyphs, so a Chinese name keeps the system face and its fallback rather than losing its shape.",
              "Set a branch name in Avenir Next Condensed Medium at 12.5: it belongs to the project name's family, so the two read as one block, and the narrower cut leaves a long ref more of its letters than the proportional system face did at 11.5; it is half a point larger and still narrower.",
              "Set a Session title in regular weight: it was 13.5 medium, and a column of medium titles read heavier than the project names above them, so the titles now defer to the names a person reads first. The 13.5 / 11 step still separates a title from its second line.",
              "Set the Projects / Tasks tabs in Seravek at 14, selected medium. Avenir's geometric capitals stood apart from the lowercase in a mixed-case word like \"Projects\" and Seravek's do not. Regular and medium, not medium and bold: the tabs sit above every row, and a bold heading there took the eye before the list did, while ink and the underline already mark the selection. The count keeps the family with tabular digits, and each tab reserves its selected width so switching one does not nudge the tab after it.",
              "Set a folded-count row in Avenir Next italic: \"N idle worktrees\" and \"N inactive projects\" are notes about the rows they fold, not one more name, and the slant says so without another shade of grey. The count stays upright, medium and tabular so a changing number does not shift the words beside it.",
              "Move the headings that are read once onto Avenir Next, half a point over the SF sizes they replace because its lowercase sits lower: an empty state's title and body, a settings page title, a settings group heading, and the uppercase tracked labels in the settings navigation. Menu group captions and submenu titles follow, at 12 medium and 13.5 demi-bold, while the rows under them stay in the system face: a native menu sets its controls in the system face and its labels apart from them.",
              "Set a tooltip's text and a hover card's labels in Avenir Next medium, at 12.5 and 11.5: they are read once and pass, at a size where the floating surface makes the regular cut look thin, so they take the family's medium weight rather than a heavier system face.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Draw a single idle worktree as a row instead of folding it: \"1 idle worktree\" saved a line by hiding a name, so one idle worktree is drawn with the live ones, and a project whose only worktree has no Session lists that worktree instead of leaving its name out of the tree. The folded row now only ever folds two or more.",
              "Narrow the trailing overflow fade from 24 points to 14: at the sidebar's edge, 24 ate most of a word, and 14 is about two glyphs, enough to say the line goes on.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0, no method was added or changed, and this release migrates no state. No Host, CLI, Web or iOS behaviour changed; the work is confined to the design system's type tokens and the Desktop views that read them.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.36.2",
        dateISO: "2026-11-12",
        date: "November 12, 2026",
        title: "The sidebar's names, its branch refs, and its gaps, all measured.",
        summary:
          "A Desktop-only patch that finishes the sidebar: its names are set the way the reference interface sets its own, a branch name keeps the part that identifies it, and the gaps between rows are derived from measured ink rather than chosen by eye. The tree's four levels, its row kinds and its 300-point width are unchanged; the JSON control protocol remains at 4.0 and this release migrates no state.",
        sections: [
          {
            title: "Changed",
            items: [
              "Keep the tree's names in the window's own face: the project name is SF Pro medium at 14 and the Session title medium at 13.5. A rounded SF, Optima and a slab were each tried and each read as an import in a column of system text, worst of all beside a Chinese name that falls back to PingFang anyway.",
              "Set a branch name in proportional text at 11.5 medium, one ink step louder: a ref is not code anyone reads glyph by glyph, and a cell of fixed-width glyphs among proportional labels cost about a seventh of the row's width.",
              "Give up a branch name's width a segment at a time (`release/web/interaction-report-fields-long` becomes `r/web/…`, then `r/w/…`) and only a ref too wide even at that elides its head, which keeps the leaf. The leaf is never touched and nothing is invented.",
              "Derive the gaps from ink: 14 from a worktree's label to the first Session's title, 17.5 to 19.5 between two Sessions, 27 to 29.5 from a block up to the next label, about 36 from a project to the next one and 30 from a summary row. Session rows are 46, projects 32, worktrees and folded rows 22.",
              "Sink a group's name four points in its row and a worktree's label three, with no gap to its first Session, and space the inactive-projects row as the boundary it is: it takes the group gap plus nine, because its avatar stack starts higher in its row than a project tile does.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0, no method was added or changed, and this release migrates no state. No Host, CLI, Web or iOS behaviour changed.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.36.1",
        dateISO: "2026-11-11",
        date: "November 11, 2026",
        title: "A quieter sidebar, and a packaged app that can find its own resources.",
        summary:
          "A Desktop-only patch that retunes the sidebar's type, its ink and its rhythm, and stops a packaged app from trapping when it looks for its own resource bundle. The tree's four levels, its row kinds and its 300-point width are unchanged; the JSON control protocol remains at 4.0, nothing outside the Desktop app changed, and this release migrates no state.",
        sections: [
          {
            title: "Changed",
            items: [
              "Set the sidebar's type on four sizes instead of six: a Session title at 13.5, its second line at 12, the meta tier at 11.5 and numerals at 11. Six sizes used to span three points, so 12 and 11.5 (or 11 and 10.5) were indistinguishable in one row.",
              "Give the ink ladder four steps instead of five. Times, counts, glyphs and the second line sat at 32% of the ink, 2.4:1 on the card, under the floor for text that small; they moved up one step, the remaining steps spread to 82 / 64 / 52, and the fractions now resolve per appearance so paper clears the same floor.",
              "Rework the rhythm: a Session row 46 high, a project 32, a worktree 22, folded and idle rows carrying the height of the rows they fold; gaps of 0, 2, 8, 16 and 28, with 10 between projects when the one above ends in a one-line row.",
              "End both Session lines on one column: the age is right-aligned in a fixed 30-point column that the second line also reserves, and the icon column shrank from 18 to 16, so the title gained six points of width.",
              "Set a worktree's branch name in medium weight, so the name that heads a block outranks the activity line above it without borrowing a brighter ink.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Stop a packaged app from trapping when it reads its own resources: `Bundle.module` only looks beside the app bundle and at the build machine's absolute path, so any other Mac hit `fatalError` when Settings showed the app-icon picker. The resolver now searches the app, `swift run` and test layouts and returns nil instead of trapping.",
              "Draw a folded row at the height of the rows it folds, so a project that ends in \"N idle worktrees\" stops at a row rather than trailing off in a strip two points shorter than every row above it.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0, no method was added or changed, and this release migrates no state. No Host, CLI, Web or iOS behaviour changed.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.36.0",
        dateISO: "2026-11-10",
        date: "November 10, 2026",
        title: "Warren finishes the surface pass and one vocabulary for updates.",
        summary:
          "A Desktop-only release that finishes the surface pass: the update card is drawn around the wait it explains, the header chip and the sidebar footer say a failed update the same way, and the Inspector, the Conversation pane and the Lead panels are pulled onto the type scale and the grid the window already used. The JSON control protocol remains at 4.0, nothing outside the Desktop app's appearance changed, and this release migrates no state.",
        sections: [
          {
            title: "Changed",
            items: [
              "Draw the update card around what the wait means: the app's own icon, the version under the title, a 3pt segment sweeping a track instead of a percentage the updater never reports (still under Reduce Motion), and a footnote saying Sessions keep running. The card takes the popover rung of the elevation ladder at a 340-point width instead of a shadow radius of its own.",
              "Give the update markers one vocabulary: a failed update is an exclamation in the header chip and in the sidebar footer, which no longer draws a circular retry arrow, and the chip keeps one 11pt medium label and one glyph slot in every state instead of dropping to 12pt light with no glyph for a failure. The label says \"Update failed\".",
              "Set a menu's group header as a 12pt sentence-case caption instead of 11pt tracked capitals, and say it the same way in the preset bar, the approval tray, the notices popover, the Hosts panel and the SSH host list.",
              "Take the shared type tokens where the window still carried literals of its own: the notice toast's 12.5/11.5 title and message, and the approval tray's 13/11.5/12 title, header meta and action. `WarrenTypography` gains `footnote` for a card's closing line and `statusChip` for a state that is still a control.",
              "Audit the three surfaces the shot gallery cannot reach: eight Inspector text fades became solid tiers, its status letter grew to 11pt in a 13-point column, \"Read-only\" took the footnote token, and off-grid paddings (5, 7, 9, 11, 22, 34) and two 5 and 6-point radii went to the scale across the Inspector, the Conversation pane and the Lead panels.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Read a blocked primary in the Lead panels as an outlined control instead of a grey fill under grey text: it keeps its outline, drops its fill and lifts its label a tier, as a dialog's disabled confirm does.",
              "Give the gallery the surfaces it could not photograph: the Lead panels mount in the Conversation dock they sit in, the approval tray panel mounts on the menu surface that caps its height, and the Inspector harness paints the pane's ground before caching, because a transparent capture read as a white page. The UI shot now waits a full second, so the update card's delayed reveal is in frame.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0, no method was added or changed, and this release migrates no state. No Host, CLI, Web or iOS behaviour changed; the work is confined to the Desktop app's appearance and the render harnesses that judge it.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.35.0",
        dateISO: "2026-11-09",
        date: "November 9, 2026",
        title: "Warren reaches a Host from anywhere and draws one chrome.",
        summary:
          "A minor release that lets phones and browsers reach a Host through a stateless, end-to-end encrypted relay with no account, port or certificate, opens that Host from a share link in a browser, answers how a device reaches this Mac on one Access page, and gives the Desktop app one chrome: a palette derived from three authored colours, one spacing grid, one row anatomy, one overlay language and a Settings window drawn on Warren's own surface. The JSON control protocol remains at 4.0 with no new or changed method, and this release migrates no state.",
        sections: [
          {
            title: "Added",
            items: [
              "Reach a Host from anywhere with `warren remote status|enable|disable|share|rotate`: a stateless relay that sees only ciphertext, the official one by default or your own, with device authorization kept on the Host. A share link carries a ten-minute invite, rotating the connect code revokes every remotely paired device, and `remote.status`, the `remote.*` methods and `status.remote` report the relay, its source and how many devices are paired.",
              "Open the same Host in a browser: a share link also hands on a Web link whose page runs an end-to-end encrypted session through the relay, pairs the browser as its own client and remembers the Host, so the connect code and token never reach a server.",
              "Pair a phone by scanning or pasting a share link; iOS keeps the connect code in the Keychain and shows that Host as one encrypted path with a relay picker.",
              "See and control remote access in Settings: whether it is on, which relay, how many devices are paired, the switch, a ten-minute Create Link QR, and Rotate Code.",
              "Merge Relay, LAN Pairing, Public Access and Remote Access into one Access page ordered from anywhere to this network, with the old section links still landing there.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Derive the palette: a theme authors ground, ink and recess plus its status and identity hues, and every surface and ink is mixed from them, with text tiers as solid steps instead of fades of one ink.",
              "Hold chrome to one grid (even points except a 1pt hairline, radii one step apart) and fail a test when a Desktop value leaves it.",
              "Name a row's parts once, so a hover-only \"+\" keeps its slot and cannot re-truncate a name, and a worktree's chevron shares its group's column.",
              "Draw every floating surface as one family: menus, popovers, toasts, hover cards and the folded rail share one tone and one elevation, right-click menus are drawn in-window, keys are drawn as keys, and every dialog ends on one footer, so no confirm label wraps and a confirmation without a body pays no body inset.",
              "Tune Settings: it opens on Appearance and shows the app version, rows sit on a 56-point floor at 16/14, forms grow to 1040 and Usage to 1240, a paragraph stops at a 560-point reading measure, and the Settings window paints one surface from its top edge instead of wearing the system's grey.",
              "Give the app's own dialogs and menus the overlay language: shortcuts are one run of dim text, dividers stop at the row margin, the palette drops from seven greys to three, and the command palette ends where its results end.",
              "Read a disabled primary or destructive action as a quiet outlined control instead of the same filled plate at 42% opacity.",
              "Rest the split group's stacked icons 10 apart instead of 5, so a three-member group keeps every mark readable.",
              "Serve the Web client as one entry with the Desktop Workbench chrome, a phone inbox that pushes a single Session, the Host's result sentence as a row's second line, folded inactive Projects, and a clearer chat face that names its target.",
              "Say \"Official relay\" for the build's relay and print an address only for a self-hosted one; the share panel hands the link on through its QR code and copy buttons.",
              "Refuse a share while remote access is off, and accept a relay registration key so a gated relay enrolls this Host.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Keep a Session switch made while the browser socket is down: the Web client holds the intent, asks for a reconnect and replays it on the roster that follows the next welcome, instead of answering that the switch is unavailable.",
              "Keep a terminal recoverable after it is narrowed while a full-screen app runs with line wrapping off, by building on Ghostty v1.4.0 through ghostline v1.6.1 and GhosttyKit v1.1.0.",
              "Give an anonymous public visitor its own `scope-public` instead of the owner's scope, with every request passing one authorization point; visitors keep the rights of a paired device and cannot touch Host settings.",
              "Show the Host's remote access state after the switch is clicked, by taking every Settings value from the key that rebuilds the page.",
              "Walk past an interpreter to the agent that started a Session, so a probe script an agent runs can no longer rebind that Session's provider, transcript and icon.",
              "Keep one language in an AI title and bound it by the prompt: at most 30 latin characters or 16 CJK characters, with a verb in the request's own language.",
              "Configure a self-hosted GitLab host with `WARREN_GITLAB_HOSTS`; the binary no longer carries a work host name.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0: no method was added or changed, no state schema moves, and this release migrates no state.",
              "Remote access is end-to-end encrypted: the relay sees only ciphertext, and connect codes and paired-client tokens stay on the Host and in the client's Keychain. Bolthole 0.2.0 raises the per-stream window to 4 MiB with a 64 MiB per-session window, so both ends should run this release.",
              "The Public Web link only works with the enrolled Server relay, not with serverless remote access.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.34.1",
        dateISO: "2026-10-27",
        date: "October 27, 2026",
        title: "Warren gives a shell row its command and the sidebar one right edge.",
        summary:
          "A patch release that finishes the new Desktop sidebar: a plain shell row leads with the command it runs, its second line says where and how it went, every row ends at one right edge, worktrees with Sessions come first, and branch names keep a readable ink on the dark Ember sidebar. The JSON control protocol remains at 4.0 and this release migrates no state.",
        sections: [
          {
            title: "Changed",
            items: [
              "Lead a plain shell's sidebar row with the command it runs or last ran, and its directory before anything runs. The second line says where it runs relative to the worktree and whether it is running, done, stopped, or failed with an exit code; the Tab and pane header keep naming where the shell is, and a name the user gave still wins.",
              "End every Session's second line at the age column so rows share one right edge, draw project names a half step larger, and keep the bright title ink for Sessions that are working, waiting, or failed.",
              "Space the tree in four steps (0 inside a block, 2 between one-line summaries, 10 between blocks, and 20 between projects and Tasks) and order worktrees with Sessions first.",
              "Seat branch rows closer to their Sessions in a quieter 11pt face, fade a long branch instead of cutting its prefix, give every chevron one column, and drop a lone default branch from its project row.",
              "Show the pin and Task link on hover only, keep an inactive row's avatars as plain swatches, and let a Task lead with a drawn flag. A project whose worktrees all belong to Tasks now says so and leads to the Tasks tab.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Give the dark sidebar's branch names their own ink, so a branch and its prefix stay legible on Ember instead of sitting below 3:1 contrast.",
              "Lift the pi tile off its card.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0 and this release migrates no state.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.34.0",
        dateISO: "2026-10-26",
        date: "October 26, 2026",
        title: "Warren runs work on a schedule and shows a Lead's Crew.",
        summary:
          "A minor release that lets a Host run Agent prompts and commands on a cron or one-off schedule, keeps a stopped Session's last output and resumes it from its Tab or all at once, presents a Lead Agent's references, decisions, checks and Crew on the Conversation, splits the Desktop sidebar into Projects and Tasks tabs with a new rhythm and ink ladder, and asks before installing a mounted disk image. The JSON control protocol remains at 4.0 with additive `session.history`, `session.resume`, and `schedule.*` methods, and this release migrates no state.",
        sections: [
          {
            title: "Added",
            items: [
              "Run Agent prompts and commands on a Host schedule with `warren schedule create|list|view|remove|pause|resume|run|runs`: a cron expression or one instant in the Host's local time zone, kept in `schedules.json` across daemon restarts. An agent action starts one turn and holds the prompt while the Agent is mid-turn; a command action runs a new shell Session in a Workspace. `--provider` creates a fresh Agent per run, with `--when-busy` and `--keep N` to bound the runs.",
              "Keep a stopped Session: the Host records why it ended, retains its last output through `session.history`, and shows it as a quiet Tab with Resume for an Agent or Restart in the same directory for a shell. A stopped banner's Resume All resumes the Session on screen first, then the others in place.",
              "Present a Lead Agent's markers as structure: `#agent` references become inline Session capsules, `#ask` a decision panel, `#accept` a checklist, and its Crew a strip on the Conversation. A LEAD word marks the Session and only an unanswered request raises the attention dot.",
              "Split the sidebar into Projects and Tasks tabs with their counts, a waiting dot for the hidden list, the add action and the fold-all action.",
              "Ask before installing a mounted disk image: the window names the image's version beside the installed one, says whether it is newer, the same or older, and spells out a downgrade.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Give the sidebar four steps of rhythm and a five-step ink ladder: Agent rows at 44pt, a plain shell on one 28pt line, branch labels at 11.5pt, Task and project tiles, and sentence-case section headings with a quiet count.",
              "Draw group names at one optical size per script, with wide scripts half a step down, and read a tooltip's anchor when it opens instead of on every scroll frame.",
              "Shape the provider permission dock like the Lead's panels: the attention hue is only the eyebrow's dot, choices are rows, and one filled default action.",
              "Drop the sample-session chip from the web hero.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Resolve `warren project add PATH` at the client, so `.`, `..`, and `~/repo` name the repository the user meant.",
              "Open a stopped Session from its sidebar row, draw its title in the quiet ink, and put a resumed Session in the stopped Tab's place.",
              "Keep Task links and worktrees marked by a quiet badge, keep a Task's long external ID in its tooltip, and overlay Agent message actions without shifting the layout.",
              "Show provider diagnostics as quiet warnings, align the composer caret with its placeholder, and keep Lead replies and Tab titles distinct.",
              "Refuse a second resume writer inside the state transaction, so two clients cannot resume one conversation into two running Sessions.",
              "Stop re-measuring the window and rebuilding sidebar rows on every scroll frame, and pause sidebar hover while it scrolls.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0; the Host adds `session.history`, `session.resume`, and `schedule.*` methods, and the Host state schema is unchanged. This release migrates no state.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.33.0",
        dateISO: "2026-10-21",
        date: "October 21, 2026",
        title: "Warren stops a turn the way the provider expects.",
        summary:
          "A minor release that stops an Agent's running turn from the CLI and from the Desktop with the key its provider reads as \"stop\"; a restarted Host serves its roster at once instead of after the Agent journal opens; a workspace branch counts as merged only when it has commits of its own and the default branch contains them; and the product film, screenshots and onboarding page show the current Desktop. The JSON control protocol remains at 4.0 and this release migrates no state.",
        sections: [
          {
            title: "Added",
            items: [
              "Stop an Agent's running turn from the CLI with `warren agent cancel AGENT_ID [--current] [--wait]`. The Host drives the provider's own interrupt, so a terminal Agent and a protocol-driven Agent are both stopped the way they expect, and `--wait` reports the turn once it actually ends.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Serve the first roster right after a Host restart instead of waiting for the Agent journal, which used to block every client for about five seconds on a cold start.",
              "Report a workspace branch as merged only when it has commits of its own and the default branch contains them.",
              "Stop a pi or Codex Agent with the key it reads as \"stop the turn\", and end a turn pi reports as stopped instead of leaving the Agent working.",
              "Keep `warren agent wait` on the turn that is running.",
            ],
          },
          {
            title: "Changed",
            items: [
              "The onboarding film is re-cut from the current Desktop, with camera moves over real pointer work: hovering the tree, switching Tabs, splitting the stage from the top bar, folding the sidebar away, switching Host, the Inspector's changes, a browser an Agent drives, and the same Session in the browser and on the phone.",
              "The README and the onboarding page show screenshots from the same build.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0 and this release migrates no state.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.32.0",
        dateISO: "2026-10-20",
        date: "October 20, 2026",
        title: "Warren installs from a disk image.",
        summary:
          "A minor release that ships a drag-to-install disk image, and opening a newer one installs it and restarts the app; the Command+K search panel is redrawn to the Workbench spec; iPhone Host reachability, pairing, and Relay fallback are fixed, and the Desktop recovers SSH and Relay connections after sleep, a network change, or a token refresh. The JSON control protocol remains at 4.0 and this release migrates no state.",
        sections: [
          {
            title: "Added",
            items: [
              "Download Warren as a disk image. Its window shows where to drag the app and how to approve the first launch in Privacy & Security. The zip stays in each release for the in-app updater.",
              "Install a downloaded disk image without dragging or a second approval. When Warren is running, opening a newer Warren disk image brings Warren forward, checks that the app is signed by the same developer, installs it, ejects the disk image, and restarts Warren.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Draw the Command+K search panel like the rest of the Workbench: the dialog surface at 600 points, a larger search field, menu-style rows with the app icon each Session wears on its Tab, and a key-hint bar that also lists the scope filters.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Show each Launch Commands preset in Settings with the app icon the + menu, Tabs and sidebar use, instead of the older bare logo.",
              "Say why a Host cannot be reached on iPhone. Once a loss outlasts the grace period, the Inbox and the Session title show the reason, such as \"Mac is offline · last seen 3 minutes ago\", and a first load that cannot connect says so instead of showing placeholder rows.",
              "Ask for a new pairing code when a Host no longer accepts a device. A removed device or a reset pairing used to retry forever while the app said it was waiting for the Mac; the iPhone and the Desktop now stop and say to pair again.",
              "Keep a device paired when a Relay token refresh loses its reply on a weak network. Relay accepts the same refresh again for 60 seconds instead of revoking the device.",
              "Fall back to Relay on iPhone when the phone leaves the Host's network, even with automatic LAN switching off, and return to the same LAN address when it answers again. Editing a Host no longer switches it to its LAN address.",
              "Name Hosts paired over Relay after the Host instead of \"Warren Host\", keep a second Host's pairing code from joining the first Host, and keep every saved credential when a Host is renamed.",
              "Show pairing progress and failures in the iPhone Hosts list, and whether each saved Host answers on this network or when it last connected. Switching Hosts shows the new Host at once.",
              "Recover SSH Hosts on the Desktop after sleep or a network change. The SSH connection sends keepalives, a dead tunnel is rebuilt, and sidebar Hosts that could not connect retry on their own.",
              "Keep a Desktop Relay connection when its token refreshes instead of reconnecting it.",
              "Reconnect a Host to Relay as soon as its Mac wakes instead of waiting out the rest of its backoff.",
              "Keep terminal output aligned while a split pane resizes. The Desktop changes a terminal's grid only at the output position where the Host reports the PTY actually resized, so text written for the old width is never drawn on the new grid and the pane no longer shows garbled rows.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0 and this release migrates no state.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.31.0",
        dateISO: "2026-10-19",
        date: "October 19, 2026",
        title: "Warren answers Agents sooner over a slow link.",
        summary:
          "A minor release that removes fixed waits from the Agent path: the transcript watcher reads at 50ms after input and while a turn works, PTY submission continues as soon as the TUI echoes and goes quiet, and the new opt-in `output-ack-v1` capability bounds terminal output in flight to about one round trip. It also counts waiting Agents on the Dock icon and posts a macOS notification while Warren is in the background. The JSON control protocol remains at 4.0 and this release migrates no state.",
        sections: [
          {
            title: "Added",
            items: [
              "Bound terminal output in flight with `output-ack-v1`. A client that negotiates the capability acknowledges received output with `session.ack`; the Host keeps about one round trip plus 200ms in flight and pauses the reader beyond that, so a keystroke echo or Agent event is no longer stuck behind seconds of queued PTY output on a slow link. A reader held back for over a second skips its backlog and receives a fresh terminal state in place, instead of the connection closing for a re-anchor.",
              "Tell a person away from the window that an Agent is waiting. The Desktop counts the current Host's waiting Sessions on the Dock icon, posts one macOS notification per new request while Warren is in the background, lets an approval be allowed or rejected from the notification, and withdraws the notification once nobody is asking. Settings > Notifications has a switch for each.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Answer Agent messages without fixed waits. The transcript watcher reads at 50ms right after input and while a turn is working, then back at 500ms when idle, and PTY submission continues once the TUI has echoed the input and gone quiet, still capped at 300ms. Codex's queue poll stays on the idle cadence.",
              "Open an iOS Agent Session without terminal output. The Agent view subscribes to the Agent stream directly and no longer carries TUI redraws it never shows; the terminal stream attaches when the user switches to the terminal.",
              "Name a Session the same way on every client. The kind promotion moves into `SessionTitle`, iOS resolves with the owning Workspace's path, and the roster carries `resultSentence` so the iOS Inbox row says what a finished Agent did. A new iOS Agent Session is named New Session.",
              "Cut Relay round trips on resume, reconnect, and session switch: an expiring access capability is refreshed before dialing, the Session holding the control lease is restored first, the resume probe ceiling grows with measured round trips, and iOS sends the old unsubscribe alongside the new subscribe.",
              "Say Host instead of server or endpoint in Desktop copy.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Keep a slow Relay stream from stalling the Host socket. Each stream drains its own bounded inbound queue, and a delivery failure closes only that stream instead of reconnecting every client; the connector also probes the Relay right after the machine wakes from sleep.",
              "Close races in output flow control and Relay streams: record output as sent before enqueueing it, allow a held-back reader 1s plus two round trips before skipping its backlog, let a backlog skip yield to a subscribe already in flight, check and clear the terminal attachment atomically, and queue a Relay CLOSE behind undelivered body frames.",
              "Keep the iOS terminal reachable after opening a Session in the Agent view.",
              "Keep a panel that rises above its anchor inside the window.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0 and this release migrates no state. It adds the opt-in `output-ack-v1` capability; a client that does not negotiate it behaves as before.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.30.0",
        dateISO: "2026-10-19",
        date: "October 19, 2026",
        title: "Warren rebuilds the Desktop workbench.",
        summary:
          "A major release that rebuilds the Desktop workbench (sidebar, top bar, menus, the conversation pane, and a separate Settings window) around what a Session is really doing: a shell's own prompt state, an agent's own conversation name, and one row per running subagent. Terminal Groups are removed, so every Session now belongs to a Workspace. The JSON control protocol remains at 4.0 and this release migrates no state.",
        sections: [
          {
            title: "Added",
            items: [
              "Let a Host record per-provider ACP server commands in `~/.warren/settings.json` (`acpCommands`). A Chat Session created without an explicit command now uses that entry, so Desktop, Web, iOS, and `warren agent create --agent-handler acp` can route chat through an ACP server that carries the provider's credentials instead of the built-in adapter resolved from `PATH`. An explicit request `command` still wins, and an empty entry keeps the built-in.",
              "Give every Session row the same two lines. A row no longer changes height as turns start and end: every row draws what the Session is doing and what it last did and how long ago, with the resting line one colour tier below a working one, a slow highlight on a working Agent's line that Reduce Motion removes, a fade at the tail instead of a truncation glyph, and a chip that counts the subagents a Session is running and opens their rows in place.",
              "Read a shell's prompt state from the shell itself. With OSC 133 marks in the shell integration (zsh and fish), a shell row's title says where it is instead of repeating its command, and its second line says what it is running, what it last ran, and, when that command exited non-zero without being interrupted, its exit code. The state comes from ghostline v1.5.0's `SessionMetadata.Shell`; a shell that reports no marks keeps the foreground-process line it had. A command that starts an agent CLI turns the Session back into an Agent.",
              "Rebuild the conversation pane. Answers occupy the reading column with no bubble; user messages sit in a right-aligned bubble that folds past eight lines; one line carries the turn's work and expands into its steps; thinking collapses to its own line; changed files open in the inspector's Changes tab; and the composer holds attachments, the permission mode, the context figure, and the model beside a send key that becomes a stop key while the agent works. Decisions, plans, and queued prompts stack on the composer, and a decision is the only thing in the pane drawn with the accent colour.",
              "Show what a subagent is doing. Warren tails the child transcripts Claude and Codex write and attaches every event to the child's stable identity (`subagentId`), with `parentCallId` linking the spawn call. A Session shows one row per subagent and the commands it is running, and a subagent's activity never changes the parent Session's status, attention, or turn.",
              "Use the name an agent CLI generates for its own conversation as the Session title. Codex, Claude Code, OpenCode, and Qoder all name the conversation they are running, so Warren reads those names instead of spending a second model call on the same exchange. A name the user set still wins, and a Host-generated name is replaced by the agent's own. Subagent conversations are never used.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Polish the Web client's chrome. The sidebar and tab strips fade their scroll edges with a seven-stop non-linear alpha ramp, structural separators are true hairlines on Retina, compact controls press with a sampled spring, and keyboard focus draws the ring plus a soft accent halo. The sidebar list and both tab strips are single Tab stops now, with the arrows, Home/End, and PageUp/PageDown to walk them.",
              "Shorten what a row reports to the width it has: a path keeps its last segment, a `--flag value` pair either becomes the object it names or goes away, a compound command keeps its first command, and a generated title is bounded by display width with the verb first. A title the user set, and a name an agent generated for its own conversation, are never rewritten.",
              "Unify the sidebar's time format and count vocabulary. Ages read `now / 5m / 2h / 3d / 2w` and then a date; durations read `18s / 3m / 1h`; a turn's counts rank edits, Git writes, commands, fetches, searches, and reads, with unknown tools folded into one `Used n tools`.",
              "Keep the Host's own title request as a fallback for every agent. An agent that names its own conversation gets a 30-second grace period first, a name that arrives later still replaces the Host's title for another minute, and an agent that never names the conversation falls back to the configured LLM request as before. The Settings switch now reads as the fallback it is.",
              "Give every Session one name. The top bar, the sidebar row, a split pane's header, a tab, and the window title now resolve the same `SessionTitle`: the user's name wins, then an Agent's own or generated name, then a kind name, then a custom command's summary, then a shell's location. A shell's running command travels beside the title rather than inside it.",
              "Drop the verb from a shell row's second line. It says only the command now, in the monospaced face, shortened by the same `CommandSummary` the top bar uses.",
              "Let a resting shell's row collapse to one line. Ten minutes after its last command ends, or right away if it never ran, a shell row drops to a 30pt line, and running a command brings the second line back. A failed command stays two lines until the Session has been looked at once.",
              "Make a section's add control a permanent part of its heading. Projects and Tasks always show the small grey `+` left of the fold arrow instead of revealing it on hover.",
              "Slide the selected plate between top-bar tabs. A Tab's selection is the sidebar's fill with a hairline border, and the plate travels on the shared `WarrenMotion.selection` spring instead of fading in place. The tab track no longer sits in an outer capsule.",
              "Put the blocking dialogs on one container. `WarrenDialog` owns the ground, the padding, the title block and the S/M/L widths (400 / 480 / 720), so the rename prompt, the message dialog, and the task, workspace and project delete confirmations draw inside it.",
              "Draw settings in its own window. ⌘, opens one 860×620 window that can sit beside the terminal it changes while the main window stays live. The navigation is 220pt wide with monochrome SF Symbols, settings rows are 44pt tall, and Settings' palette derives every value from the shared tokens.",
              "Give a resting Agent row the Host's result sentence. At the end of a turn the Host asks its title endpoint for one past-tense line describing what the turn did, so a resting row says what happened instead of `Edited 2 files`; when the endpoint is not configured or fails, the row keeps its counts.",
              "Give Settings the shared code chip and a real setup-script editor. `$1`, `$2`, and `WARREN_*` draw as one monospaced code chip, and a project's setup script shows its first line with a `+N lines` marker and an Edit… button that opens the whole script.",
              "Merge the Launch Commands list. One row per preset carries its order, its visibility, and its command on a second monospaced line; clicking the row opens the command editor under it.",
              "Put the editor choice in the Settings editor list. Each row carries the same white checkmark column a single-choice menu uses, and a chosen colour card draws the same white ring a focused field uses.",
              "Let a Launch Commands row be dragged onto another to reorder it; a row that holds the keyboard also answers ⌥↑ / ⌥↓.",
              "Give the Relay connection row its on/off switch. Enrolling a Host keeps it enrolled; the switch only starts or stops the tunnel, so pausing a Relay no longer means resetting the enrollment.",
              "Draw New workspace, New Task, the worktree importer, the Superset importer, and the setup-script editor in the shared `WarrenDialog`, so every blocking flow shares one ground, one padding scale, and keycap buttons.",
              "Give the AI Titles page the shared validated form. Its fields stay a page-local draft, a primary Save & Test saves and checks the endpoint with a spinner, and a Test button (disabled until there is a draft) checks without saving.",
              "Keep the Relay invite and the LAN pairing PIN inline with a countdown bar. The invite's QR no longer opens a popover, and both rows show how much of their window is left as a thin bar under the text.",
              "Rework the Terminal page's previews. The font preview keeps a fixed 132pt height, the pane-title template renders its result right under it behind a ↳, and the placeholder chips show only the placeholder so all nine fit in two rows.",
              "Use the app's own segmented control for the Usage range instead of the system one, so the chart does not borrow the platform accent.",
              "Size Tabs by the room the track has. A Tab is 200pt wide when there are few and narrows evenly down to a 96pt floor; past the floor the track scrolls under its two edge fades and a `⌄ N` control lists every Tab.",
              "Put Public Access's state in a header row: a dot, the address it serves (or not published), and a switch at the tail.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Stop the sidebar jumping under a shell row's hover card. Hover cards now draw without the menu layer's click-catching scrim and never take the pointer, and a shell row's collapse and expansion animate the rows below it instead of only itself.",
              "Give the chrome's state changes their motion. Menus and hover cards fade in and out, the sidebar's rows move when a Session opens or closes or a Workspace folds, the controls that hovering reveals fade in, the solo pill grows into a shell's running command, and the Hosts heading cross-fades to its count.",
              "Keep a Session's pane arrangement when its activity line changes. The projection copy that updates that line rebuilt every relationship by hand and left the pane groups behind, so an Agent step could erase the Host's split arrangements until the next roster snapshot.",
              "Stop truncating a public response when a route's delivery queue fills. A route's buffer is now bounded in bytes by the sender's whole window, and a per-route delivery goroutine hands frames to the consumer in order, so a full handoff buffer never stalls the tunnel or loses a frame.",
              "Install the managed agent hooks even when the agent CLI has never run, so its configuration directory does not exist yet. Codex, Claude Code, and Qoder were all affected, and the failure was invisible because every developer machine already had those directories.",
              "Stop binding an OpenCode Session to a session OpenCode created to delegate work. Every subagent task runs in its own child session, and Warren treated the newest `session.created` as the conversation the terminal was in. The bind plugin now ignores a child session (`parentID`), discovery only offers root conversations, and a binding that already names a child is repaired to the conversation that owns it.",
            ],
          },
          {
            title: "Removed",
            items: [
              "Remove Terminal Groups, the Host-owned containers (default `Inbox`) for standalone shell Sessions. Every Session now belongs to a Workspace. The `terminal-group.*` methods are gone, the roster no longer carries `terminalGroups`, `session.create` requires a `workspace`, and the CLI drops the `warren terminal-group` resource and every `--group` flag. The Web client, search, and docs drop the group surface, and the Raycast extension is removed.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0 and this release migrates no state.",
              "Terminal Groups are removed, a breaking change for clients and scripts: `session.create` requires a `workspace`, the `terminal-group.*` methods and every `--group` flag are gone, and the roster no longer carries `terminalGroups`. Update clients and scripts to this release.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.25.0",
        dateISO: "2026-10-12",
        date: "October 12, 2026",
        title: "Warren adds an opt-in translucent window.",
        summary:
          "A minor release that adds an opt-in Translucent Window material to the Desktop, so the window itself can carry one Ember coat over the desktop, and stacks a Conversation's pending work on the composer while it is on. The JSON control protocol remains at 4.0 and this release migrates no state.",
        sections: [
          {
            title: "Added",
            items: [
              "Add an opt-in Translucent Window switch under Settings > Appearance, off by default. With it on the main window is the material: a behind-window blur with one translucent coat of the Ember background drawn at the root. Regions (sidebar, top bar, tabs, preset bar, panes, inspector, conversation timeline, settings) stop painting their own ground, raised surfaces (composer, cards, inputs) take the same Ember tone made denser, and floating surfaces add an in-window blur. Terminals paint no default background, so the coat shows through and OSC 11 still reports what is on screen.",
              "Stack a Conversation's pending work on the composer while the preference is on: a dismissible problem banner, the decision dock, and one raised panel carrying the plan and the queued follow-ups, which can be edited back into the composer or dropped. The transcript scrolls beneath the stack, a sent message can be brought back into the composer to edit and resend, a long message folds after eight lines, and an empty Conversation names the workspace it will work in.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Name the setting Translucent Window, and let the arrangement it turns on follow the preference rather than the window material, so Reduce Transparency keeps the layout while forcing the window back to opaque. With it off nothing changes.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Bind a fresh Agent to its hook-reported transcript before the file exists. Claude creates its JSONL only with the first prompt, so a new Session had no timeline and clients kept showing it as starting while the TUI was already usable; the Host now trusts the path a SessionStart binding reports for the conversation the Session was started with, and the watcher retries the missing file. A switch to another conversation still waits for its file.",
              "Pair Claude queue rows instead of reopening delivered prompts. Claude writes a `queued_command` attachment when a queued prompt is delivered, after its dequeue/remove row; it was projected as an enqueue nothing cleared, so idle conversations showed queued messages. The parser now numbers each enqueue and resolves dequeue and remove to that queueId.",
              "Lift a worktree row's title to the project foreground only while the row is active.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0 and this release migrates no state.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.24.0",
        dateISO: "2026-10-08",
        date: "October 8, 2026",
        title: "Warren redraws the Inspector's diffs.",
        summary:
          "A minor release that redraws the Desktop Inspector's diffs in one text view, so a large diff lays out in one pass instead of drawing every row at once, and tightens the branch card. The JSON control protocol remains at 4.0 and this release migrates no state.",
        sections: [
          {
            title: "Changed",
            items: [
              "Tighten the Inspector's branch card: upstream and the branch's standing on the main line fold into one quiet line under the branch name, the pull-request row shrinks to a single line, and a drawn branch mark replaces the SF fork arrow in the card and the header.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Draw the Inspector's diffs with one text view at fixed row heights. Rows inside the horizontal scroller could not be lazy, so opening a large diff laid out every row at once (about 820ms for 1,500 lines) and left blank gaps where estimated row heights met real ones. A vertical swipe now goes to the Inspector's list, and Copy takes only the code.",
              "Keep code from showing through the line-number gutter, index line starts once per edit instead of recounting the file on every scroll frame, and build the Files tree's change map once per render rather than once per row.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0 and this release migrates no state.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.23.0",
        dateISO: "2026-09-29",
        date: "September 29, 2026",
        title: "Warren runs Agents over ACP and opens an Inspector.",
        summary:
          "A minor release that adds ACP (Agent Client Protocol) Sessions and one Conversation surface for every Agent across Desktop, Web, and iOS, an Inspector beside the Desktop terminal for changes, history, and files, and a rebuilt iOS navigation. The JSON control protocol remains at 4.0; the Host advertises two additive capabilities, `agent-config-v1` and `agent-streams-v1`, and the Host state schema is unchanged.",
        sections: [
          {
            title: "Added",
            items: [
              "Drive Agents over the Agent Client Protocol (RFC 0023). An ACP Session has no PTY: the Host launches the provider's ACP server through the login shell, translates `session/update`, permissions, and prompt results into canonical Agent events, and survives an agent crash or Host restart through `session/resume` or `session/load`. A detached holder keeps the agent alive across a Host restart, and the CLI creates one with `--agent-handler acp`.",
              "Open an ACP Session in one Conversation surface on all three clients (a trailing prompt bubble, one collapsed work trail, reasoning on demand, an edited-files card, and a decision dock above the composer), shared with terminal Agents. The new-session sheet offers Chat or Terminal for Claude, Codex, and OpenCode.",
              "Publish the agent's model, mode, and effort selectors under `agent-config-v1` and accept `agent.config.set`; back ACP `terminal/create` with a visible terminal Session; and hand a conversation off to a resuming terminal Session with `session.handoff`.",
              "Keep every running Agent Session current in the background: iOS and Desktop negotiate `agent-streams-v1` for one stream per subscribed Session, with `agent.events.unsubscribe`.",
              "Draw plan proposals as their own card (Codex `<proposed_plan>` and Claude `ExitPlanMode`), answer Claude's `AskUserQuestion` from the Agent view, and answer Codex's “Implement this plan?” picker.",
              "Add an Inspector beside the Desktop terminal (⌥⌘B) for changes, history, and files, with inline diffs and a pull-request flow; Swift clients get `git.panel`, `git.diff`, `git.commit`, `git.push`, `git.pull`, and `git.pr.create`.",
              "Notify on iOS when a running Agent Session needs approval or input, fails, or finishes a turn, and carry the latest config, plan, and context events with every history page.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Encode Agent activity as one dot all three clients share: motion means work is progressing, color says what a state asks of a person, and an attention payload outranks the lifecycle it arrives with. Four priority ladders collapse into one table.",
              "Treat a finished turn as a completion notice: `ready` stops being drawn once seen, device-locally and persistently; `exited` is no longer drawn; the word is “Done”, and the working pulse is quieter.",
              "Rebuild iOS navigation on native chrome and grouped lists, quiet the Conversation type, move its controls into the composer, and queue a message written while the Agent works.",
              "Set each Desktop Host on a tinted plate, and, when collapsed, report its project count and most actionable Agent mark.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Re-read the Git panel's local status, log, and branches after two seconds so files an Agent changes appear, and report a fresh branch as having no commits beyond main rather than as merged.",
              "Keep the Desktop terminal mounted when the Inspector or editor opens, reach the local daemon at its launched address, and fail half-open sockets on a probe deadline that a probe can also cut short.",
              "Fall back from a dead direct route to Relay, keep a turn working when a tool fails, and project Claude and Codex task and plan tools to Todo/Plan.",
              "Fix the iOS notice tap that aborted the app, the Relay invite rejection, and the Web blank page on first render.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0 and the Host state schema stays at 4; this release migrates no state. The Host adds the `agent-config-v1` and `agent-streams-v1` capabilities, and a client that does not negotiate them behaves as before.",
              "ACP requires the provider's ACP server reachable through the login shell, and an ACP Session has no PTY, so terminal attach and read are refused on it.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.22.0",
        dateISO: "2026-09-23",
        date: "September 23, 2026",
        title: "Warren adds a browser an Agent can drive.",
        summary:
          "A minor release that adds Warren Browser, a Host-owned Chromium Session an Agent drives, makes the browser an ordinary Desktop pane, and gives both clients one shared connection presentation; the JSON control protocol remains at 4.0.",
        sections: [
          {
            title: "Added",
            items: [
              "Add Warren Browser (RFC 0022): a browser Session owns a Chromium process instead of a PTY, and an Agent drives it through 21 actions over the new `browser-v1` capability, a `browser.*` RPC surface, an HTTP viewer page and frame stream, and a `warren browser` CLI. Frames carry their own `browserFrame` binary kind, and each Session keeps its own profile directory.",
              "Make the browser an ordinary Desktop pane with a Browser preset in the command bar and a WKWebView viewer that reports its own viewport, and let a Session row be dragged out of the sidebar tree into a pane.",
              "Keep a sent message on screen until the timeline owns it: both clients hold an `accepted` state between the Host's receipt and the provider's echo, matched through the new `agent-causation-v1` capability.",
              "Persist the unsent message queue per endpoint and session on both clients, so a tab close or an app relaunch no longer discards messages, and grow the iOS composer for multi-line drafts.",
              "Tell an established client why its Host went away, with the Host's name and last-seen time, and keep the LAN advertisement aligned with the Host's current addresses.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Report connection state through one presentation layer both clients share (live, settling, and interrupted with a 1.2s grace), so sub-second flaps no longer paint a red banner while an absent Host is still reported at once.",
              "Prove liveness to the Host: iOS advertises and sends `app-heartbeat-v1` pings, and all three Relay hops count any inbound frame as liveness, not only pongs.",
              "Run Agent turns through a per-session ordered dispatcher on the Headless reader, so a slow turn no longer delays the heartbeat while two turns for one session keep the CLI's arrival order.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Acknowledge every screencast frame, recover a page target that dies under a running Chromium, render the live view at the density the viewer reports, and follow CDP's scroll convention; the viewer also reconnects with a keepalive ping instead of stalling.",
              "Resolve `CausedBy` as a late-bound annotation rather than part of event identity, and tighten the echo matcher so a longer message cannot claim a shorter pending one.",
              "Decode a denied `AskUserQuestion` whose `toolUseResult` is a plain string, and derive sided modifier flags for remapped keyboards so AppKit control keys are encoded from hardware input.",
              "Stop the iOS Agent view from rescanning the transcript for every row, let a long pane title truncate instead of pushing the sidebar off screen, and stop reserving the editor's width while the editor is closed.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0 and the Host state schema is unchanged; this release migrates no state.",
              "Warren Browser requires a Chromium the Host can launch, and only a local endpoint can render the viewer, so a remote Host drops the Desktop preset.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.21.0",
        dateISO: "2026-09-20",
        date: "September 20, 2026",
        title: "Warren keeps Agent hooks and the embedded editor in sync.",
        summary:
          "A maintenance release that repairs stale Warren-owned Agent hooks so provider arguments survive, and reloads live embedded editor web views when appearance changes; the JSON control protocol remains at 4.0.",
        sections: [
          {
            title: "Fixed",
            items: [
              "Normalize every Warren-owned Agent hook entry for an event and keep exactly one, removing stale comment-form duplicates while preserving user entries and the first owned entry's matcher. Manual Claude overlays no longer lose their provider argument or get mislabeled as Codex after a restart.",
              "Reload live embedded editor web views after an appearance change so code-server picks up the selected theme without losing open tabs or edits; settings, injected scripts, and page chrome now move together.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0 and the Host state schema stays at 4; this release migrates no state.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.20.0",
        dateISO: "2026-09-20",
        date: "September 20, 2026",
        title: "Warren brings a complete light appearance to Desktop and Terminal.",
        summary:
          "A minor release that adds a client-local System, Light, and Dark appearance across Desktop, Terminal, TUIs, and the embedded editor, and tightens terminal focus and pointer delivery; the JSON control protocol remains at 4.0.",
        sections: [
          {
            title: "Added",
            items: [
              "Add a client-local appearance setting with System, Light, and Dark choices. The new Ember Paper palette covers Desktop chrome, terminal ANSI colors, TUIs, and the embedded editor, and switches live with the selected appearance.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Make the terminal and its TUIs follow Warren's selected appearance, including Ghostty's bold and contrast behavior, OSC color answers, and the editor's embedded workbench theme.",
              "Refresh the CLI help and glossary to match the shipped surface: document `session panes`, the accepted Agent providers and options, both removal spellings, and the Host-owned Pane model.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Deliver terminal pointer, resize, and text callbacks through the live surface path, so focus answers where the keyboard actually is and returns to a Terminal that kept its pane.",
              "Recover an embedded editor region after its model stops, keep its workspace and cursor registrations current, and prevent its row badges from overlapping.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The JSON control protocol remains at 4.0 and the Host state schema stays at 4; this release migrates no state.",
              "Appearance is client-local and existing installations remain Dark by default; System and Light are opt-in from Desktop settings.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.19.0",
        dateISO: "2026-09-18",
        date: "September 18, 2026",
        title: "Warren puts the embedded editor beside the Terminal.",
        summary:
          "A minor release that mounts the embedded editor as a region beside the Terminal instead of a page that replaces it, and gives iOS taps a visible acknowledgement with bubbles sized to the screen; the JSON control protocol remains at 4.0.",
        sections: [
          {
            title: "Added",
            items: [
              "Mount the embedded editor as a region beside the Terminal (RFC 0021): one code-server surface split from the Terminal by a single divider, with the Terminal left mounted and subscribed instead of parked by a whole-page content mode.",
              "Open the editor per Workspace and durably on this Mac: a marker keyed by Endpoint and Workspace records that it is open and which document was left, so an editor-only Workspace survives `Active only`; the retired content mode's set migrates into markers.",
              "Acknowledge taps on iOS: `IOSPressableStyle` dims rows and transcript blocks under the finger, and additionally settles floating chrome toward it; the scale is dropped under reduce motion.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Size iOS transcript bubbles as a fraction of the column (0.89) instead of a fixed 345pt, measured once at the transcript and handed down, so bubbles no longer re-measure every scroll frame.",
              "Open the Terminal and the editor on even halves, reserving 180pt for the Explorer beside code-server's 220pt editor floor.",
              "Give the 22 RFCs an index, archive the three that describe no current behaviour, and correct the README (duplicate entry, abandoned RFC, stale 0.12.0 migration section).",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Register a semantic node's action as a stable trampoline, so a state-dependent control stops performing the direction it was born with.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The protocol remains at 4.0 and the state schema stays at 4 with no migration; an editor opened in the retired content mode is migrated into a marker and opens as a region.",
              "The editor region has no PTY, lifecycle, input lease, or Host ownership, so it is not a Host pane leaf and follows the Desktop's layout instead of a Host-owned arrangement.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is for internal or temporary testing.",
            ],
          },
        ],
      },
      {
        version: "0.18.0",
        dateISO: "2026-09-18",
        date: "September 18, 2026",
        title: "Warren counts Usage once and pairs with opaque invites.",
        summary:
          "A minor release that makes Usage count each billable model call once and derive cost on read, replaces host-scoped pairing links with opaque invites, prunes the Host's canonical journal, and removes the stalls, mislabelled waits, and guessed states between a client, a Host, and a Relay; the JSON control protocol remains at 4.0.",
        sections: [
          {
            title: "Added",
            items: [
              "Prune retired Agent streams from the Host's canonical journal with a bounded background sweep, so `agent-journal.db` stops growing without limit.",
              "Bind live Codex Sessions from every profile home, so a Session running under a profile-specific `CODEX_HOME` gets a live transcript.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Pairing links are opaque invites only: the host-scoped `/h/<host>/#t=<code>` form is gone, along with the Relay's exchange route, the body ticket fields, and the Host-side acceptance.",
              "A Relay route and a Host identity are two different ids on iOS, so LAN pairing and discovery no longer overwrite the Relay record id, and a Relay-only Host adopts the identity a verified LAN probe reports.",
              "Usage counts Codex history from every profile home, shows where the money went beside where the tokens went, filters the intraday curve by Agent or model, and says how long ago its figures were rebuilt.",
              "The Host rotates `headless.log` while it runs, and install detects a running app from any bundle path.",
              "An authenticated client waiting for its Host says \"Waiting for Mac…\" and waits up to 15 seconds instead of being told the Host is offline.",
              "Relay compresses by frame size, forwards each client stream in both directions independently, and queues up to 1024 control frames bounded by 8 MiB.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Usage counts each billable model call once, derives cost from tokens on every read, and no longer clears providers it cannot re-read.",
              "Resume the websocket ping continuation only once, which crashed `WarrenIOSApp` with SIGTRAP during Relay reconnects.",
              "Claim Agent control without waiting for capability negotiation, so a new Agent Session no longer reports the Host as offline.",
              "The rich sidebar's session rail lights only for a pointer that moved onto the group, or for the workspace the center is showing.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The protocol remains at 4.0 and the state schema stays at 4 with no migration; a host-scoped pairing link is no longer accepted, so reissue an opaque invite for a client that still holds one.",
              "The Host prunes retired Agent streams, but a deleted Session's conversation is not reconstructible; back up `~/.warren` before upgrading a Host you rely on.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is for internal or temporary testing.",
            ],
          },
        ],
      },
      {
        version: "0.17.0",
        dateISO: "2026-09-16",
        date: "September 16, 2026",
        title: "Warren drops the guessed Agent stall states.",
        summary:
          "A minor release that removes the Agent `stalled` activity and the `warning` attention kind, so Agent state means only what a provider explicitly reports; the JSON control protocol remains at 4.0.",
        sections: [
          {
            title: "Removed",
            items: [
              "Remove the Agent `stalled` activity: the 30-second grace-period warning fired on ordinary long-running work and withheld client input, so activity is now `ready | working | blocked | failed | exited` and attention comes only from an explicit provider input or approval observation.",
              "Remove the Agent `warning` attention kind, which only ever carried the stalled warning; `attention.kind` is now `input | approval`, and a client receiving an unknown kind renders no banner.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The protocol remains at 4.0 with no state migration, and a rolling upgrade stays compatible: a Host that still sends `stalled` or an unknown attention kind renders no indicator on an upgraded client instead of an error.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is for internal or temporary testing.",
            ],
          },
        ],
      },
      {
        version: "0.16.1",
        dateISO: "2026-09-16",
        date: "September 16, 2026",
        title: "Warren keeps rich mode's pane bar to the panes on screen.",
        summary:
          "A patch release that stops rich mode's pane bar from pinning a split group to the top chrome when the user visits a Session outside the layout; the JSON control protocol remains at 4.0.",
        sections: [
          {
            title: "Fixed",
            items: [
              "Stop the pane bar from pinning a split group on the top chrome in rich mode: the sidebar already lists Sessions there, so the bar draws only the panes on screen, and compact mode keeps the group on the strip as the way back into the split.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "No control-protocol or state-schema change. Local packaging uses the available Apple Development signing identity and is not notarized; the archive is for internal or temporary testing.",
            ],
          },
        ],
      },
      {
        version: "0.16.0",
        dateISO: "2026-09-16",
        date: "September 16, 2026",
        title: "Warren restores the Desktop's host-owned split panes.",
        summary:
          "A fix release that restores the Desktop's pane-group writes, which 0.15.0 dropped because the Swift client never advertised the `pane-groups-v1` capability, and repairs the split-adoption path that made a scope's second split revert or land on the wrong pair; the JSON control protocol remains at 4.0.",
        sections: [
          {
            title: "Added",
            items: [
              "Keep the sidebar rail lit for the workspace the center is showing, so the tree marks the live workspace with no pointer on it.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Keep the pane bar's group on the strip while another Session is visited, so the strip stays the way back into the split.",
              "Keep the sidebar's content column on the rail when the rail narrows, instead of pushing every row's leading text off the window.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Advertise `pane-groups-v1` from the Swift transport client so the Host's negotiated set includes it and the Desktop can create, split, rename, move, and remove arrangements again; 0.15.0 shipped only the Host-side advertisement, so those writes were silently dropped while CLI layouts kept working.",
              "Keep pane groups through a projection copy, so the Tab move that ends a split no longer empties them and a second split in the same scope can land.",
              "Stop a stale roster from collapsing a split in flight, split the Session the user aimed at instead of a stale pane, and drop a scope's local tree once the Host owns no group for it.",
              "Show a spinner in the iOS send button while sending or uploading, and stop the bottom status text from flickering.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The protocol remains at 4.0 and this release migrates no state; a Host that already owns pane groups keeps them. If 0.15.0 is installed, upgrade the Desktop to 0.16.0 before relying on split panes there.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is for internal or temporary testing.",
            ],
          },
        ],
      },
      {
        version: "0.15.0",
        dateISO: "2026-09-16",
        date: "September 16, 2026",
        title: "Warren makes split layouts durable and search consistent.",
        summary:
          "A minor release that makes a split terminal arrangement durable Host state any client can render, shares one search engine across Desktop, iOS, and Web, and turns selecting a pane into a reparent instead of a cold attach; the JSON control protocol remains at 4.0.",
        sections: [
          {
            title: "Added",
            items: [
              "Make a split arrangement durable Host state: a Workspace or Terminal Group holds several arrangements, and `warren pane` lists, creates, splits, closes, renames, moves, and removes them.",
              "Share one search engine across Desktop, iOS, and Web with the same ranking and `w:`/`p:`/`s:`/`t:`/`g:`/`@blocked` grammar, with results led by the provider's own mark.",
              "Inject an OSC 7 working-directory hook for zsh and fish sessions so the pane title, tab, and sidebar track `cd`.",
              "Share Session label rules across clients, add `RUN` and `CWD` columns to `warren session list`, and stream foreground metadata in its own roster delta.",
              "Support GFM markdown callout alerts in iOS Agent transcripts.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Render exactly one of a scope's arrangements per window, with Cycle Pane Group (⌘`) and Previous Pane Group (⇧⌘`) to step through them.",
              "Gather a split's Sessions into one labelled, unbroken run in the pane bar so no Tab can fall inside the group.",
              "Stop a rich-mode workspace row from navigating on a single click; hovering now lights the group's rail, and double-click starts a new Session.",
              "Read a sidebar Session leaf as its running command and directory, with a fallback to the launch directory until the shell reports OSC 7.",
              "Promote every retained surface so selecting a visible pane is a reparent instead of a snapshot re-seed.",
              "Raise the warm surface budget to 32 surfaces and a 3 GiB byte limit.",
              "Pace iOS chat streaming, cache markdown layout, and hand a send off without re-rendering the transcript.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Keep a split group on screen while another Session is visited and land a pending split as soon as its Session exists.",
              "Make every close command act on the layout its chip belongs to, and stop deleting a local arrangement the Host has not seen yet.",
              "Apply PTY resizes and focus viewports off the connection reader so a slow resize no longer delays later commands.",
              "Recover a retained surface whose renderer is gone, and treat restored Agent turns as a baseline instead of new completions.",
              "Present the iOS photo picker from the composer menu, stop the composer from dropping IME input or lagging on each keystroke, and smooth compact chat bubbles and send-time transitions.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The protocol remains at 4.0 with the `pane-group.*` methods behind the `pane-groups-v1` capability, and Host state moves to schema 4 additively. Validate host-owned pane groups across a rolling Host upgrade.",
              "The warm surface budget raises the worst-case retained pool to roughly 2-3 GB; watch resident memory on a long-running Desktop.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is for internal or temporary testing.",
            ],
          },
        ],
      },
      {
        version: "0.14.0",
        dateISO: "2026-09-14",
        date: "September 14, 2026",
        title: "Warren brings native split terminals and richer Usage insights.",
        summary:
          "A minor release that adds native split terminal workflows, historical Usage analytics, thread-oriented sidebar organization, and runtime-aware Session titles across Desktop, Web, and Headless clients; the JSON control protocol remains at 4.0.",
        sections: [
          {
            title: "Added",
            items: [
              "Add native AppKit split terminal panes with drag-and-drop placement, independent PTY sizing, and screen reporting.",
              "Rebuild Usage from historical transcripts with per-day Agent, model, and project breakdowns, a selectable heatmap, an intraday curve, and cached fetches.",
              "Add a thread-oriented sidebar mode with Sessions as leaves, Task pinning, Projects and Workspaces cards, and quick setup scripts.",
              "Show a Session's foreground command line and OSC 7 working directory in its pane title, tab, and sidebar.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Make pane close actions Session commands: closing a pane, other panes, or all panes now ends the Sessions shown there.",
              "Rework Desktop Settings and Usage into categorized two-column layouts with grouped cards, refined typography, and a clearer sidebar tree rail.",
              "Keep startup work, Relay device listing, state-store reads, and loopback handoff work off the terminal attach path to improve reconnect reliability.",
              "Remove the Tasks section from the Web client; Task management remains on Desktop and the CLI.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Keep a Session on its retired Agent conversation until the replacement transcript is on disk, preventing stale title updates.",
              "Apply Usage range changes made during an in-flight fetch and scope missing-token caveats to the requested range.",
              "Improve terminal search highlight contrast and use Menlo in the find field.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "The release adds no control-protocol version change or state-schema migration; validate split-pane focus and close behavior, Usage history reconstruction, and OSC 7 title reporting on a clean host.",
              "Local packaging uses the available Apple Development signing identity and is not notarized; the archive is suitable for internal or temporary testing, not general public distribution.",
            ],
          },
        ],
      },
      {
        version: "0.13.0",
        dateISO: "2026-09-11",
        date: "September 11, 2026",
        title: "Warren makes Hosts discoverable and workflows multi-Host.",
        summary:
          "A minor release that adds local-network Host discovery, explicit Host-armed pairing, multi-Host navigation, and iOS Host management. It also strengthens canonical Agent projections and terminal recovery across macOS, iOS, Web, and Headless clients; the JSON control protocol remains at 4.0.",
        sections: [
          {
            title: "Added",
            items: [
              "Add mDNS/DNS-SD Host discovery, stable Host identity, candidate probing, direct-LAN routing, and endpoint aggregation across changing network addresses.",
              "Add an explicit Host-armed LAN pairing flow with a short-lived PIN and scoped client credentials; discovery alone never grants access.",
              "Add multi-Host Desktop navigation with Host-scoped Projects and Workspaces, endpoint display names, active-session filtering, clearer empty states, and Task-aware navigation.",
              "Add iOS Host management with local discovery, direct-LAN and Relay route selection, QR/PIN pairing, Agent history reload, and richer Agent cards.",
              "Record anonymous onboarding download starts in Workers Analytics Engine with release, visitor, platform, location, language, and referrer dimensions.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Keep Desktop, Web, CLI, and iOS Agent surfaces on the canonical projection while normalizing plan events, compaction summaries, provider markup, diffs, and legacy read responses.",
              "Make endpoint identity explicit in transport and sidebar state so focus, resize, routing, and resource selection remain scoped to the correct Host.",
              "Keep the terminal sidebar and embedded editor state stable while improving attach/reconnect behavior and preserving workspace context.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Preserve terminal connections across output resets and guard focus claims and resizes against stale layout generations.",
              "Route task-linked Workspaces to their actionable Task row and distinguish unavailable Hosts, active-only filtering, and Hosts without Projects.",
              "Preserve embedded-editor workspace state across presentation and navigation changes.",
            ],
          },
          {
            title: "Release notes",
            items: [
              "LAN discovery is a reachability mechanism, not a trust grant. Pairing must be explicitly armed on the Host, and existing Relay/direct endpoints remain available when LAN discovery is unavailable.",
              "The release adds no control-protocol version change or state-schema migration; validate direct-LAN pairing, multi-Host routing, and iOS local-network permissions on real devices before publishing.",
            ],
          },
        ],
      },
      {
        version: "0.12.2",
        dateISO: "2026-09-09",
        date: "September 9, 2026",
        title: "Warren makes remote Hosts easier to understand and recover.",
        summary:
          "A patch release that improves Host diagnostics and compatibility handling, strengthens Agent interaction fidelity, and stabilizes terminal attachment. Covers macOS, Web, and Headless clients; iOS changes remain outside this release.",
        sections: [
          {
            title: "Added",
            items: [
              "Add advisory Host health probes for direct endpoints and show reachability, Headless build, protocol status, and connection errors in the Desktop Execution Server menu, with a manual Check hosts action.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Extend Relay and remote WebSocket handshake windows for slower DNS, TLS, proxy, and mobile-network negotiation.",
              "Preserve Codex question schemas while exposing optional notes and completed answer labels through the provider-neutral interaction response.",
              "Keep terminal attach and focus reconciliation generation-safe, coalesce duplicate attaches, and avoid redundant layout work during presentation.",
              "Keep external IDE discovery cached across repeated Desktop menu opens.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Stop reconnect loops when the Host reports an incompatible protocol or terminal-state format, while retaining retry behavior for transient failures.",
              "Match resolved Agent interactions by request or interaction identity so replayed responses retain their original questions and options.",
            ],
          },
        ],
      },
      {
        version: "0.12.1",
        dateISO: "2026-09-08",
        date: "September 8, 2026",
        title: "Warren makes Agent workflows calmer and more predictable.",
        summary:
          "A patch release that improves Agent interaction reliability, cross-client control flow, task and workspace navigation, external IDE discovery, and embedded editor typography. Covers macOS, Web, and Headless clients; iOS changes remain outside this release.",
        sections: [
          {
            title: "Changed",
            items: [
              "Keep canonical Agent View operations independent from the terminal PTY control lease so Web and Headless Agent actions do not contend with terminal focus.",
              "Keep model and reasoning choices in launch-time/provider configuration instead of issuing in-session switch commands in the Web Agent surface.",
              "Cache external IDE options, align embedded editor typography with the native editor, and keep task-linked workspaces anchored to Task navigation.",
              "Avoid unnecessary sidebar recentering, make workspace selection state clearer across Desktop and Web, and keep disabled workspace rows visually quiet.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Resolve structured question responses by option index, including multi-choice keyboard navigation, custom answers, and multi-step interactions.",
              "Prevent Agent interaction submissions from getting stuck behind terminal control ownership or a stale loading state.",
            ],
          },
        ],
      },
      {
        version: "0.12.0",
        dateISO: "2026-09-08",
        date: "September 8, 2026",
        title: "Warren adopts canonical Agent execution and Relay control.",
        summary:
          "A minor release that advances the JSON control protocol to 4.0, adds durable canonical Agent execution across Codex, Claude, OpenCode, Pi, Qoder, and Antigravity, and makes Relay an independently deployed control plane. Host state schemas 1 and 2 migrate to schema 3; pre-4.0 clients and Ghostline v0 sockets are not compatible. Targets arm64 Apple Silicon on macOS 13+; Public Access uses Relay routes.",
        sections: [
          {
            title: "Added",
            items: [
              "Add canonical Agent events, durable command admission, history recovery, structured interactions, queues, attachments, goals, and model/reasoning controls.",
              "Add normalized Agent providers for Codex, Claude, OpenCode, Pi, Qoder, and Antigravity; Trae remains an interactive shell preset.",
              "Add Relay enrollment keys, opaque share links, signed capabilities, refresh tokens, device revocation, and IP/path routes.",
              "Add embedded SSH endpoints, a bundled forwarding helper, and terminal-link opening in the embedded editor.",
              "Add safer Task, Workspace, and Session workflows with ordering, worktree import, MRU navigation, preflight checks, and guarded undo.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Move terminal recovery to atomic DENB state snapshots with durable Ghostline cursors and rolling handoff across compatible v1 runtimes.",
              "Bound CLI list and transcript output by default; use --all, --full, --tool-output, filtering, quiet mode, or explicit truncation for automation.",
            ],
          },
          {
            title: "Breaking",
            items: [
              "Advance the JSON control protocol to 4.0 and remove legacy Agent aliases, JSON input fallback, old session lifecycle paths, the Ghostline v0 bridge, and the legacy PTY alias.",
              "Ship the 0.12.0 Host and client surface together; pre-4.0 clients are rejected during authentication and Ghostline v0 sockets require recreation.",
            ],
          },
          {
            title: "RFCs",
            items: [
              "Include RFC 0012, 0013, 0014, 0015, 0016, 0017, 0018, and 0019 with their current proposed, draft, or implemented status.",
            ],
          },
        ],
      },
      {
        version: "0.11.3",
        dateISO: "2026-08-30",
        date: "August 30, 2026",
        title: "Warren makes Codex Working visibly blink.",
        summary:
          "A patch release that adds a visible blinking Working indicator, preserves configured terminal colors after snapshot restore, and marks interrupted agent messages consistently. Targets arm64 Apple Silicon on macOS 13+; Public Access uses Relay routes.",
        sections: [
          {
            title: "Changed",
            items: [
              "Show a visible blinking Working indicator while Codex is actively producing output.",
              "Reapply Warren's terminal color configuration after native snapshot restoration so Working output remains visible.",
            ],
          },
          {
            title: "Fixed",
            items: ["Mark interrupted agent messages consistently in the Web view."],
          },
        ],
      },
      {
        version: "0.11.2",
        dateISO: "2026-08-29",
        date: "August 29, 2026",
        title: "Warren adds Host-owned Tasks and a durable Host schema.",
        summary:
          "A patch release that adds Host-owned Tasks aggregating Workspaces across Projects and migrates Host state to schema 2 so Task data is durable. Targets arm64 Apple Silicon on macOS 13+; Public Access uses Relay routes.",
        sections: [
          {
            title: "Added",
            items: [
              "Add Host-owned Tasks that aggregate Workspaces across Projects, with provider-neutral external work-item metadata, Web and CLI lifecycle controls, and Web/Desktop Workspace attach and detach actions.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Migrate Host state from schema 1 to schema 2 so Task data is durable and unknown future schemas fail closed.",
            ],
          },
        ],
      },
      {
        version: "0.11.1",
        dateISO: "2026-08-29",
        date: "August 29, 2026",
        title: "Warren hardens endpoint switching and Public Access state.",
        summary:
          "A patch release that hardens endpoint switching, preserves Public Access state across restarts, fixes web-link auth and mobile scrolling, and improves Linux terminfo handling. Targets arm64 Apple Silicon on macOS 13+; Public Access uses Relay routes.",
        sections: [
          {
            title: "Added",
            items: [
              "Add endpoint hang diagnostics with a main-thread watchdog, detailed switching logs, and a freeze-capture helper for weblink and host switching stalls.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Preserve Codex shimmer while lifting black text for clearer Working visibility.",
              "Build and verify Linux headless artifacts in CI.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Persist Public Access route state across daemon restarts by checking the Relay route metadata.",
              "Preserve the auth fragment when copying web links so pasted links can authenticate the protected WebSocket.",
              "Keep warm promotion for remote endpoints and rebuild the connection when endpoint locality changes.",
              "Allow initial input for dedicated codex, claude, and opencode sessions before the agent transcript is bound.",
              "Install xterm-ghostty terminfo on Linux by supporting both x and 78 tic output directories.",
              "Restore vertical swipe scrolling for the agent view on mobile by fixing flex sizing and touch-action hints.",
            ],
          },
        ],
      },
      {
        version: "0.11.0",
        dateISO: "2026-08-28",
        date: "August 28, 2026",
        title: "Warren refreshes terminal rendering and workspace creation.",
        summary:
          "A minor release that bundles xterm-ghostty truecolor terminfo, tightens terminal rendering around warm promotion and resize, and hardens Ghostline handoff and workspace creation. Targets arm64 Apple Silicon on macOS 13+; Public Access uses Relay routes.",
        sections: [
          {
            title: "Added",
            items: [
              "Add Refresh Runtime to the daemon menubar for manual runtime refresh with failure feedback and automatic version polling.",
              "Bundle xterm-ghostty terminfo with Tc (truecolor) so Ghostline sessions inherit correct truecolor without requiring Ghostty; auto-installs to ~/.terminfo when missing.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Make warm promotion jump to the latest frame without visible replay; background subscriptions keep the grid current while hidden and scrollback remains intact.",
              "Debounce resize handling so actively outputting shells settle at the new width before reveal and avoid missing color blocks.",
              "Tune terminal palette for codex Working visibility: restore bold-bright palette, set minimum-contrast to 1.8, and draw at synchronized-output boundaries.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Make workspace creation visible and reliable: auto-expand the owning project while collapsed, keep the dialog open on failure with inline error, and surface Not connected and daemon errors.",
              "Harden Ghostline handoff by restricting version checks to canonical semver tags, exposing WarrenVersion in State, and guarding synchronized-output tracking across Data boundaries with stall recovery.",
              "Isolate OpenCode SQLite tailer memory failures by avoiding GROUP BY on large payloads and containing SQLITE_NOMEM panics at the tailer boundary.",
              "Unify shell and direct codex Working blink color so both share the same amber truecolor.",
            ],
          },
        ],
      },
      {
        version: "0.10.1",
        dateISO: "2026-08-28",
        date: "August 28, 2026",
        title: "Warren fixes codex Working blink and OpenCode bind.",
        summary: "A patch release that fixes codex Working blink color/visibility and the OpenCode bind plugin payload format.",
        sections: [
          {
            title: "Fixed",
            items: [
              "Prevent the codex Working blink from appearing black in shell overlays by skipping Ghostty draws when the terminal view is not presentable.",
              "Align direct codex Working color with shell sessions by defaulting COLORTERM to truecolor for ghostline children.",
              "Correct the OpenCode bind plugin to use PluginModule and real newlines for bind/state payloads.",
            ],
          },
        ],
      },
      {
        version: "0.10.0",
        dateISO: "2026-08-28",
        date: "August 28, 2026",
        title: "Warren upgrades Ghostline semantics.",
        summary:
          "A super-major release that upgrades to incompatible Ghostline runtime semantics with automatic session handoff. Downgrading without recreating sessions is not supported. Targets arm64 Apple Silicon on macOS 13+; Public Access uses Relay routes.",
        sections: [
          {
            title: "Added",
            items: ["Add upgraded Ghostline semantic handling for the new runtime contract."],
          },
          {
            title: "Changed",
            items: [
              "Upgrade Ghostline to the new incompatible semantics with automatic session handoff; legacy v1 sessions are transferred without loss when the handoff is verified.",
              "Refresh terminal and session coordination to align with the new Ghostline contract.",
            ],
          },
          {
            title: "Fixed",
            items: ["Harden Ghostline rolling upgrades and recovery around the new semantic boundary."],
          },
        ],
      },
      {
        version: "0.9.1",
        dateISO: "2026-08-25",
        date: "August 25, 2026",
        title: "Warren refreshes Ghostline v1 migration.",
        summary:
          "A patch release that updates Ghostline v1.0.0 to commit 773f4fff and ships corrected binary migration and crash-window handling.",
        sections: [
          {
            title: "Changed",
            items: [
              "Refresh the Ghostline v1.0.0 module content and checksum to commit 773f4fffbc9879a8b724b1873e230dcaa39dd58e.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Ship Ghostline's updated binary migration and crash-window handling for rolling upgrades from the v0 compatibility bridge.",
            ],
          },
        ],
      },
      {
        version: "0.9.0",
        dateISO: "2026-08-25",
        date: "August 25, 2026",
        title: "Warren moves to Ghostline v1.",
        summary:
          "A major release that adds an embedded workspace editor, improves command palette and terminal responsiveness, and migrates existing sessions through a bundled Ghostline v0 compatibility bridge.",
        sections: [
          {
            title: "Added",
            items: [
              "Add a workspace-scoped embedded editor for local workspaces, with an isolated code-server profile, managed layout, and background language extension setup.",
              "Add build identity diagnostics covering the release version, source revision, and dirty working-tree state.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Migrate the default Ghostline runtime to v1 and bundle a v0.8 compatibility bridge and arm64 library for one-time migration of retained sessions.",
              "Replace command-palette graph scans with a normalized, ranked resource index, native keyboard navigation, IME-safe input handling, contextual match status, and a bounded visible result set.",
              "Improve terminal and session responsiveness by reusing output and roster state, bounding transcript assembly, and making output replay more efficient.",
              "Defer native terminal split panes while the embedded editor and existing terminal surfaces remain the supported workflow.",
            ],
          },
        ],
      },
      {
        version: "0.8.2",
        dateISO: "2026-08-23",
        date: "August 23, 2026",
        title: "Warren ships Relay route support.",
        summary:
          "A maintenance release that aligns Public Access with Relay routes and keeps the onboarding page at the top until the terminal demo is explicitly requested.",
        sections: [
          {
            title: "Changed",
            items: [
              "Align Public Access route lifecycle with the Relay protocol.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Prevent ghostty-web's initial focus from scrolling onboarding to the WASM terminal; the #demo link remains an explicit opt-in.",
            ],
          },
        ],
      },
      {
        version: "0.8.1",
        dateISO: "2026-08-22",
        date: "August 22, 2026",
        title: "Warren reaches macOS 13+.",
        summary:
          "A compatibility release for arm64 Apple Silicon Macs with Ghostline v0.6.4, safer runtime cleanup, and a bundled Raycast terminal launcher.",
        sections: [
          {
            title: "Added",
            items: [
              "Add macOS 13 deployment support across the desktop app and Swift packages, with compatibility fallbacks for APIs introduced in macOS 14.",
              "Add a bundled Raycast terminal command and Warren icon for launching terminal groups from Raycast.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Update the Ghostline runtime dependency to v0.6.4 and keep rolling upgrades keyed to the expected release tag.",
              "Build and package the release app for arm64 macOS 13+ with the Ghostline-provided libghostty-vt.dylib and stable release signing checks.",
              "Refresh terminal environment defaults before starting Ghostline or tmux child processes.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Clean up stale Ghostline sockets, pid files, and logs before reconnecting or adopting a runtime.",
              "Preserve desktop state observation and file-dialog behavior on macOS 13 while keeping newer macOS affordances available when supported.",
            ],
          },
        ],
      },
      {
        version: "0.8.0",
        dateISO: "2026-08-22",
        date: "August 22, 2026",
        title: "Warren opens a secure path to every Host.",
        summary:
          "A major release with self-hosted Public Access, agent-first workflows, scoped resource links, and clearer desktop notifications with cross-client navigation.",
        sections: [
          {
            title: "Added",
            items: [
              "Add Public Access through a self-hosted Relay with Save & Test, pairing, lifecycle controls, restart recovery, and credential-free endpoint reporting.",
              "Add agent-first CLI commands for Codex and Claude Agents, normalized transcript reads, bounded turn waits, and explicit targeting.",
              "Add provider-neutral Agent activity and human-attention status across Host, Web, Desktop, and CLI with Workspace and Terminal Group aggregation.",
              "Add scoped warren://terminal and Web links for Project, Workspace, and Session targets, plus warren://settings links for Public Access setup.",
              "Add a bounded desktop notice center with unread and mute controls, a compact Workspace More menu, and shared Unix editing shortcuts for non-terminal inputs.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Use Relay route metadata and scoped capabilities without packaging a local reachability worker.",
              "Keep Agent, roster, terminal, and transcript projections explicit and bounded while preserving terminal dimensions through responsive chrome and notices.",
              "Roll Ghostline upgrades by release tag and require stable code signing for distributable macOS builds.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Harden Public Access Relay enrollment, route lifecycle recovery, secret handling, setup defaults, and explicit browser authentication links.",
              "Preserve Warren terminal colors across appearance changes and restore the Codex composer background.",
              "Harden compact chrome, Web input fallback, session labels, and notice controls across reconnect, mobile, and narrow desktop states.",
            ],
          },
        ],
      },
      {
        version: "0.7.0",
        dateISO: "2026-08-20",
        date: "August 20, 2026",
        title: "Warren brings Git into the workspace.",
        summary:
          "A major workflow release with Git operations, deterministic agent waits, configurable multi-agent presets, and hardened recovery and safety boundaries.",
        sections: [
          {
            title: "Added",
            items: [
              "Add a complete Git panel with status, line counts, branch checkout, upstream sync, history, and pull request workflows.",
              "Add virtualized Diff and File views with syntax highlighting, unified and split layouts, saved UI state, and shareable URLs.",
              "Add blocking agent turn waits with agent wait and session send --wait, bounded timeouts, and structured turn results.",
              "Add configurable multi-agent presets with Trae Agent support, visibility controls, ordering, and per-agent launch commands across macOS and Web.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Cache and revalidate Git data in the background, and show an explicit notice when an exceptional file view reaches the 16 MiB system limit.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Harden Git references, workspace paths, commit rollback, mutation ordering, reconnect recovery, saved views, and compact desktop layouts.",
            ],
          },
        ],
      },
      {
        version: "0.6.3",
        dateISO: "2026-08-20",
        date: "August 20, 2026",
        title: "Warren finds new releases immediately.",
        summary:
          "A patch release that prevents stale local release responses from hiding newly published updates.",
        sections: [
          {
            title: "Fixed",
            items: [
              "Force manual update checks to bypass the local URLSession cache so newly published releases appear immediately.",
            ],
          },
        ],
      },
      {
        version: "0.6.2",
        dateISO: "2026-08-20",
        date: "August 20, 2026",
        title: "Warren stays smooth while you search and resize.",
        summary:
          "A maintenance release that broadens command-palette search, makes workspace activity clearer, and stabilizes terminal resizing and reconnection.",
        sections: [
          {
            title: "Added",
            items: [
              "Search projects, workspaces, terminal groups, sessions, and tabs from the command palette.",
              "Show concurrent workspace activity in the desktop sidebar.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Coalesce terminal resize requests and defer AppKit/Ghostty metric synchronization so window and pane resizing settles cleanly.",
              "Keep transient daemon restart gaps out of the Inspector while reconnecting, and cancel stale remote requests safely.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Keep healthy WebSocket clients connected during brief resize contention, reanchoring only after the bounded wait expires.",
              "Focus terminal search and command palette fields reliably after presentation so the terminal does not steal input.",
            ],
          },
        ],
      },
      {
        version: "0.6.1",
        dateISO: "2026-08-20",
        date: "August 20, 2026",
        title: "Warren makes terminal launching easier.",
        summary:
          "A maintenance release with a stable terminal deep link, a bundled Raycast launcher, and safer workspace deletion cleanup.",
        sections: [
          {
            title: "Added",
            items: [
              "Add the warren://terminal deep link for opening a terminal group from external launchers.",
              "Bundle a Raycast Script Command and Warren icon with the release app.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Keep workspace deletion cleanup isolated from roster publication and active session lifecycle so deletion cannot block unrelated session operations.",
              "Focus the command palette input when it opens so keyboard-first use remains reliable.",
            ],
          },
        ],
      },
      {
        version: "0.6.0",
        dateISO: "2026-08-20",
        date: "August 20, 2026",
        title: "Warren makes session operations safe.",
        summary:
          "Important release: session targeting now fails closed, explains its target, and supports safe recovery when context changes.",
        sections: [
          {
            title: "Added",
            items: [
              "Add session current, safe current-session moves, explicit confirmation, dry-run preflight output, and compare-and-swap context guards.",
              "Mark the current Warren Session separately from agent, thread, and transcript IDs, and record reversible move operation IDs with session undo.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Publish project and workspace removals before slow runtime and filesystem cleanup so active session operations remain responsive.",
              "Bound destructive mutations independently from the initiating WebSocket, allowing cleanup to finish safely after a client disconnects.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Prevent workspace deletion from blocking session creation, closing, or other session operations.",
              "Suppress stale terminal focus reports during tab transitions.",
            ],
          },
        ],
      },
      {
        version: "0.5.2",
        dateISO: "2026-08-20",
        date: "August 20, 2026",
        title: "Warren keeps release notes in sync.",
        summary:
          "The onboarding changelog now follows the repository while remaining useful when the network is unavailable.",
        sections: [
          {
            title: "Added",
            items: [
              "Load the onboarding changelog from the repository at runtime and keep the last successful response available for offline use.",
              "Add parser coverage for wrapped Markdown release notes and links.",
              "Proxy release metadata through a Cloudflare Worker with cached GitHub API/page fallbacks and a documented updater endpoint.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Serve cached changelog entries while refreshing stale data so the public release history remains available during transient repository failures.",
              "Route the desktop updater through the release service and show update status in optimized builds without the development BUILD marker.",
            ],
          },
        ],
      },
      {
        version: "0.5.1",
        dateISO: "2026-08-20",
        date: "August 20, 2026",
        title: "Warren starts lighter.",
        summary:
          "The first workspace becomes available sooner while optional startup work continues safely in the background.",
        sections: [
          {
            title: "Added",
            items: [
              "Document cold-start milestones, ownership boundaries, deferral rules, and the measurement checklist for future startup changes.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Defer optional CLI installation, tunnel status refresh, and agent hook installation so the first usable workspace is not blocked by setup work.",
              "Let the authenticated WebSocket own local daemon readiness instead of issuing a duplicate state probe during launch.",
            ],
          },
        ],
      },
      {
        version: "0.5.0",
        dateISO: "2026-08-20",
        date: "August 20, 2026",
        title: "Warren can update itself.",
        summary:
          "Warren makes new releases easier to adopt while keeping deletion flows and terminal layout predictable.",
        sections: [
          {
            title: "Added",
            items: [
              "Check GitHub Releases every three hours and offer one-click download and installation from the in-app update banner or Warren menu.",
              "Show project and workspace deletion progress directly in the desktop sidebar.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Preserve legacy Warren-managed worktree ownership during startup migration while leaving external checkouts user-owned.",
              "Keep desktop workspace actions in an explicit, stable order.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Reconcile pending project and workspace deletions across roster refreshes and reconnects without leaving stale loading indicators.",
              "Flush the AppKit layout before creating a terminal surface so the initial shell cursor and viewport use the final pane geometry.",
            ],
          },
        ],
      },
      {
        version: "0.4.0",
        dateISO: "2026-08-19",
        date: "August 19, 2026",
        title: "Worktrees fit the workflow.",
        summary:
          "Projects, worktrees, and empty workspaces become easier to configure across Warren's clients.",
        sections: [
          {
            title: "Added",
            items: [
              "Add project-scoped controls for importing existing Git worktrees, including one-time selection and automatic import from Desktop, Web, and CLI.",
              "Show merged worktrees in the macOS sidebar and keep their terminal groups accessible.",
              "Configure empty-workspace defaults for opening a shell and starting an AI session.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Keep imported worktrees protected from destructive workspace operations.",
              "Present the terminal-group editor from the desktop window for predictable modal behavior.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Make workspace removal resilient when Git worktree cleanup fails.",
              "Correct tmux session listing when separators appear in session names.",
              "Preserve workspace initializer argument order during worktree-backed workspace creation.",
            ],
          },
        ],
      },
      {
        version: "0.3.1",
        dateISO: "2026-08-19",
        date: "August 19, 2026",
        title: "First launch connects cleanly.",
        summary: "The local daemon now becomes available reliably on a clean first launch.",
        sections: [
          {
            title: "Fixed",
            items: [
              "Re-read the local daemon token on every connection attempt so first-run startup can connect after the daemon writes it.",
            ],
          },
        ],
      },
      {
        version: "0.3.0",
        dateISO: "2026-08-19",
        date: "August 19, 2026",
        title: "Worktrees become first-class.",
        summary:
          "Warren adds worktree-aware projects, smarter session defaults, and a more capable workspace sidebar.",
        sections: [
          {
            title: "Added",
            items: [
              "Import project Git worktrees behind a configurable project setting.",
              "Start a default AI session for new workspaces on macOS and the web.",
              "Configure the order of session presets.",
              "Open worktrees in external IDEs with installed IDE detection and custom IDE entries.",
              "Drag projects to reorder the sidebar directly on the web.",
              "Add an onboarding changelog page.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Make the worktree import setting toggleable in settings.",
              "Avoid restoring sessions during web restoration.",
              "Reject invalid Git worktree records.",
            ],
          },
        ],
      },
      {
        version: "0.2.0",
        dateISO: "2026-08-19",
        date: "August 19, 2026",
        title: "Sessions move with you.",
        summary:
          "A release focused on session control, agent context, and a calmer way to move through workspaces.",
        sections: [
          {
            title: "Added",
            items: [
              "Move sessions between terminal groups and workspaces with tab-scoped targets.",
              "Read agent transcripts in the headless service and surface agent chat updates on the web.",
              "Remember scoped navigation positions and merge them into workspace state.",
              "Track worktree branches merged into the default branch.",
              "Add merge projection state and session locking in the headless service.",
            ],
          },
          {
            title: "Changed",
            items: [
              "Improve session title precedence and merged-workspace reconciliation.",
              "Remove activity drag-to-dismiss in favor of the context-menu flow.",
              "Bound session attach preparation and harden terminal surface/output lifecycle handling.",
            ],
          },
          {
            title: "Fixed",
            items: [
              "Prevent fullscreen teardown deadlocks and merge projection refresh saturation.",
              "Preserve terminal search keyboard handling.",
              "Harden agent transcript parsing and stream handling.",
              "Scope relay web assets under the host route when Vite emits relative URLs.",
            ],
          },
        ],
      },
      {
        version: "0.1.1",
        dateISO: "2026-08-18",
        date: "August 18, 2026",
        title: "A smoother first launch.",
        summary:
          "Warren became easier to install and easier to discover, with a bundled CLI and a public onboarding site.",
        sections: [
          {
            title: "Added",
            items: [
              "Install the bundled Warren CLI on first launch and expose it in the shell path.",
              "Publish the Warren onboarding site with an interactive terminal demo and direct downloads.",
            ],
          },
          {
            title: "Changed",
            items: ["Keep the Chinese locale hidden until its typeface rendering is ready."],
          },
        ],
      },
      {
        version: "0.1.0",
        dateISO: "2026-08-18",
        date: "August 18, 2026",
        title: "The first public release.",
        summary:
          "Warren launched as a local-first development workbench for durable terminal sessions.",
        sections: [
          {
            title: "Included",
            items: [
              "A native macOS desktop app with a menu bar daemon.",
              "A bundled warren-headless daemon and Warren CLI.",
              "A responsive Web/PWA client served by the daemon.",
              "Durable terminal sessions that survive disconnects, app quits, and network changes.",
            ],
          },
        ],
      },
    ],
  },
  zh: {
    "nav.label": "页面导航",
    "nav.howItWorks": "工作方式",
    "nav.demo": "演示",
    "nav.changelog": "更新日志",
    "nav.download": "下载",
    "download.loading": "获取最新版…",
    "download.ready": "开始下载…",
    "download.fallback": "正在打开 Releases…",
    "hero.titleA": "退出应用，",
    "hero.titleB": "Agent 还在干活。",
    "hero.lede":
      "Host 跑在你自己的 Mac 或服务器上，终端和 Agent 都存在它里面。桌面端、浏览器和手机连的都是它。",
    "hero.download": "下载 Mac 版",
    "hero.source": "查看源码",
    "hero.requirements": "macOS 13+，Apple 芯片，Host 也能跑在 Linux 上",
    "hero.shotAlt": "macOS 上的 Warren：左侧边栏展示 Claude 与 Pi 两个活跃 Agent 会话，右侧为实时运行的 Pi 终端会话",
    "anywhere.title": "每块屏幕，同一个会话。",
    "anywhere.lede":
      "会话属于 Host。从桌面端、浏览器或手机打开，看到的是同一段对话，停在同一处。",
    "anywhere.browser": "浏览器",
    "anywhere.soon": "即将推出",
    "anywhere.browserAlt": "浏览器里的 Warren，显示同一个 Agent 会话，以及它给出的 registry API 三条要点",
    "anywhere.phoneAlt": "Warren iPhone 应用里的同一个 Agent 会话",
    "anywhere.note": "两张截图是同一台 Mac 上的同一个 Agent 会话：同样三条要点、同一个改动过的测试文件。",
    "lifecycle.title": "只有关掉 Tab 才会结束会话。",
    "lifecycle.lede": "没有客户端连着的时候，输出照样写进 Host，重连时补齐落下的部分。",
    "lifecycle.label": "运行中的会话会怎样",
    "lifecycle.running": "继续运行",
    "lifecycle.ends": "结束",
    "lifecycle.rows": [
      {
        action: "退出 Warren",
        why: "重新打开应用，终端还在原处，回滚记录也在。",
      },
      {
        action: "断网或合上电脑",
        why: "网络恢复后客户端自动重连，期间的输出会补回来。",
      },
      {
        action: "切换 Workspace",
        why: "每个 Workspace 保留自己的 Tab，切回来看到的是它们现在的样子。",
      },
      {
        action: "重启 Host",
        why: "Agent 在单独的进程里继续跑，重启后的 Host 再连回它。",
      },
      {
        action: "关掉 Tab",
        why: "主动停止会话和进程的唯一方式。",
        ends: true,
      },
    ],
    "demo.title": "先看，再试。",
    "demo.lede": "桌面端的终端引擎，直接在浏览器里跑。",
    "terminal.title": "终端",
    "terminal.loading": "正在加载 Ghostty…",
    "terminal.error": "终端引擎无法在这个浏览器里加载。",
    "terminal.captionA": "点进去输入 ",
    "terminal.captionB": "。Host 是模拟的，终端本身是编译成 WebAssembly 的 Ghostty。",
    "details.title": "里面有什么。",
    "details.items": [
      {
        title: "终端、Agent 和编辑器在同一个 Workspace",
        body: "一个终端，Claude、Codex 和 OpenCode 的结构化视图，旁边是兼容 VS Code 的编辑器。",
      },
      {
        title: "Worktree 和跨仓库任务",
        body: "主仓库和 Git worktree 都能直接当 Workspace。一个任务可以把多个仓库的 Workspace 归到一起。",
      },
      {
        title: "你的 Mac，或你的服务器",
        body: "Host 可以跑在本机，也可以跑在 VPS 上，在同一个侧栏里切换。",
      },
      {
        title: "终端输出按程序本来的样子显示",
        body: "桌面端用 Ghostty，Web 用 xterm.js。颜色、Unicode 和全屏 TUI 都正常显示。",
      },
      {
        title: "每个客户端同一套数据",
        body: "项目、Workspace 和会话在桌面端、Web 和 CLI 上是同一份数据。",
      },
      {
        title: "由你决定何时可访问",
        body: "Host 只在你自己的网络里监听。想从外面用 Web 客户端时，通过你自己的 Relay 打开 Public Access。",
      },
    ],
    "how.title": "怎么连起来。",
    "how.lede": "每个客户端都用同一条 WebSocket 协议连同一个 daemon，会话归 daemon 所有。",
    "how.clients": ["macOS 应用", "浏览器", "CLI"],
    "how.host": "你的 Mac 或服务器",
    "how.session": "会话",
    "how.store": "持久存储",
    "how.note": "SSH 和 Relay 只负责让 Host 能被访问到，从不保存终端输出或输入。",
    "close.title": "跑个长任务，然后合上电脑。",
    "close.changelog": "看更新日志",
    "close.license": "源码以 FSL-1.1-ALv2 许可公开",
    "footer.label": "页脚",
    "footer.license": "许可",
    "changelog.title": "更新日志",
    "changelog.lede": "Warren 每个版本改了什么。",
    "changelog.viewRelease": "查看 Release",
    "changelog.releaseTitle": "Warren 版本",
    "changelog.stale": "仓库暂时无法访问，当前显示的是上次缓存的更新日志。",
    "changelog.error": "更新日志暂时不可用，可以先查看仓库。",
    // Offline fallback; live entries come from the repository changelog API.
    "changelog.entries": [
      {
        version: "0.48.0",
        dateISO: "2026-12-27",
        date: "2026 年 12 月 27 日",
        title: "修复打包启动崩溃，新增独立目录工作区、外部打开与 OSC 133 命令时间线。",
        summary:
          "这一版修复了 0.47.0 打包应用启动即崩溃的问题，重绘全套斜切金属 W 图标，并补齐了独立终端工作台能力。现在任意本地文件夹无需 Git 仓库即可直接作为工作区打开，可通过 warren open、warren://open、Finder 与系统服务直达终端，同时通过三层 OSC 133 壳层集成在 Desktop、Web 与 iOS 上提供命令历史、耗时与退出码追踪、提示符跳转以及一键转发给当前 Agent 会话。",
        sections: [
          {
            title: "修正",
            items: [
              "修复 0.47.0 打包版启动即崩溃的问题：将 WarrenDesignSystem 中依赖 SwiftPM Bundle.module 的字体加载改为查找 Contents/Resources 且不崩溃的资源定位器，在打包脚本中强制校验 DesignSystem 资源包，并新增源码防回退测试禁止生产代码调用 Bundle.module。",
              "侧栏会话标题在所有状态下保持常规字重，避免中文 PingFang 回退字形在分支行旁显得过粗。",
            ],
          },
          {
            title: "新增",
            items: [
              "支持非 Git 的独立目录工作区（贯穿 Headless、Desktop、Web 与 iOS），新增侧栏目录分组与 Session > Open Folder…（⌘O）。",
              "统一外部路径打开入口：新增 workspace.resolvePath RPC、warren open CLI、warren://open 与 file:// 链接、Finder 文件夹/脚本与系统服务打开，以及向终端拖入文件时的 POSIX 单引号安全转义。",
              "三层 OSC 133 命令时间线：支持 ⌘↑ / ⌘↓ 提示符跳转、Host 侧环形缓冲记录最近 50 条命令与 64 KB 脱敏输出、session.commands.list / session.commands.output RPC、Desktop/Web/iOS 命令历史（⇧⌘H）、复制上条命令输出（⇧⌘C）、一键发送到 Agent（⇧⌘A）、长命令完成提醒与运行中关闭确认。",
            ],
          },
          {
            title: "调整",
            items: [
              "回归并重绘斜切金属 W 品牌图标，同步更新五套 macOS/iOS 配色图标、Web 图标与引导页资源。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0，state schema 仍是 4；本版不迁移状态，升级前没有需要备份的东西。",
              "0.48.0 替代 0.47.0（后者的 macOS 打包产物在构建目录不存在时会启动崩溃）。",
            ],
          },
        ],
      },
      {
        version: "0.47.0",
        dateISO: "2026-12-14",
        date: "2026 年 12 月 14 日",
        title: "排版更利落、程序图标视觉归一，跨端 Agent 流同步对齐。",
        summary:
          "这一版打磨了 macOS 与 Web 端的排版细节、程序图标和跨端 Agent 流一致性。铺满画布的 Simple Icons 程序图标现在做了光学缩放，视觉分量和 Kubai 线性图标、Agent 标志保持一致；curl、htop、composer 等在小字号下偏碎或残缺的图标也直接换成了清晰的 Kubai 线性图标。快捷键徽章改用系统无衬线字体，⌘⌥⇧⌃↵⏎ 等修饰符不再因为等宽字体回退而错位；Markdown 行内代码则在保持拉丁字符紧凑的同时，让中日韩文字维持正文大小。底层方面，对话区长文阅读排版更舒展，Desktop 与 iOS 共用一套与 Web 契约对齐的 Agent 流同步策略，单测窗口也改为离屏运行，不再在跑测试时闪烁。",
        sections: [
          {
            title: "修正",
            items: [
              "统一了所有 Simple Icons 程序图标的光学缩放比例，使运行中 CLI 图标与 Kubai 终端、Agent 标志视觉齐平；将 curl、htop、composer、homebrew、podman、raylib、flask、mysql、postgres 替换为清晰的 Kubai 线性图标，并消除了内置 SVG 的 CoreSVG 弧线解析警告。",
              "macOS 与 Web 端的快捷键徽章统一改用系统无衬线字体，修饰符字形不再因等宽字体回退而偏斜或错位。",
              "macOS 端按文字脚本拆分行内代码并重新贴合胶囊边界，Web 端同步调整行内等宽字体栈与 CJK 回退顺序，让行内代码里的中日韩文字保持与正文一致的可读字号。",
              "AppKit 单测窗口改为离屏运行，跑测试不再闪窗，并清理了剩余的 Swift 编译警告。",
            ],
          },
          {
            title: "调整",
            items: [
              "细调对话区的正文排版、代码块呈现、提示词气泡、输入框控件与 Inspector 文件列表，更适合长文阅读。",
              "将 Desktop 与 iOS 共用的 Agent 流同步策略下沉到 WarrenTransport，同步对齐 Web 端的流同步契约，并清理了冗余 CSS。",
              "替换了 Web 与 Desktop 端依赖源码文本匹配的脆弱单测，并精简了仓库文档。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0，state schema 仍是 4；本版不迁移状态，升级前没有需要备份的东西。",
            ],
          },
        ],
      },
      {
        version: "0.46.1",
        dateISO: "2026-12-12",
        date: "2026 年 12 月 12 日",
        title: "所有图标都来自 Kubai 图标集，重启也不再暂停 Agent 流。",
        summary:
          "通知里的 info、warning 这类图标此前会静默退回系统符号集，原因是图标目录里缺了这些名字的映射；这次补齐映射，并新增一个扫描源码的测试，未映射的图标会直接让构建失败，而不是悄悄画成错的形状。暂停流是一个只在重启时出现的记账 bug：事件超过 500 条的流，其连续窗口可能被重置为 0，之后补缺口时向 Host 要了一页已经读过的内容，拿到空页就把流隔离了。现在重启会保住原来的窗口。",
        sections: [
          {
            title: "修正",
            items: [
              "通知图标、Markdown 提示框、会话类型、设置分节与命令面板全部改用 Kubai 字形；扫描源码的测试会拦住任何直出的系统符号，这个问题不会再退回来。",
              "事件超过 500 条的流在重启后保住连续窗口，补缺口不再把反向分页当成新缺口，也不会在已经空了的页上反复请求。",
              "瞬时断连改为指数退避重连而不是暂停流；真正的冲突按流只报一次警告，不再反复弹信息通知。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0，state schema 仍是 4；本版不迁移状态，升级前没有需要备份的东西。",
              "两处改动都在 Desktop 侧且贴合 Host 的 API，0.46.0 的 Host 依旧能和这个 Desktop 配合。",
              "本地打包使用可用的 Apple Development 签名身份，不做公证；这个包适合内部测试，不适合公开分发。",
            ],
          },
        ],
      },
      {
        version: "0.46.0",
        dateISO: "2026-12-10",
        date: "2026 年 12 月 10 日",
        title: "Warren 围绕一条会话流重做 Desktop，Settings 收敛为七页，Inspector 更安静。",
        summary:
          "这个版本围绕一条安静的会话流重做了 Desktop，并让 Host 自己的那些控制项共用一套视觉语言。左侧边栏现在是一条按状态分组的 Session 流，进行中的、等你处理的、已结束的各自待在抽屉里，你去看别的东西时，正在干活的 Session 不会跳走。Settings 重做成七页 —— 外观、终端、启动命令、AI 标题、用量、Workspace、访问 —— 导航按「本机存什么」与「选中的 Host 存什么」分成两组。窗口里每个浮层（Host 选择器、网址、通知、在别的应用里打开 workspace、窗口自身的控件）现在由同一套菜单实现，pane group 货架按真实单位取数而不是猜像素，整个应用改用 Kubai 线性图标，并可选择界面字体。右侧边栏回归 Inspector：应用内编辑器模式与它渲染的 Markdown、HTML 预览已经移除，在里面点开文件会交给配置好的外部编辑器。自动 Session 标题现在按对话本身的语言向模型提问，把最近一轮当作主体、更早的内容只当参考，并用更低的温度采样。",
        sections: [
          {
            title: "新增",
            items: [
              "把侧边栏当会话流来读。Session 待在进行中、等你处理、已结束这几个抽屉里，而不是待在一棵会自己重排的树上；正在跑活的 Session 在你四处走动时会守住自己的位置。",
              "Settings 按两种作用域导航。七页被分成「这台 Mac 存的」和「选中的 Host 存的」，一眼能看出自己在改哪台机器；指向 Splits、Terminal Runtime、Editors、Notifications、Relay、LAN Pairing、Public Access、Remote Access 的旧链接仍然能解析。",
              "把别的设备接触这台 Host 的每种方式收进一页访问：无服务端的 relay、已登记的 Relay、局域网 PIN 窗口、以及对外 Web 路由。",
              "启动命令改为用把手拖动，并在终端里实时预览，而不是盲改。",
              "可选界面字体（Geist、系统字体、或你自己的字体），整个应用改用 Kubai 线性图标集，运行中应用的图标目录收录 136 个应用。",
              "用量页围绕真正重要的数字重做，Settings 的主题卡片围绕它们真正会改的东西重做。",
            ],
          },
          {
            title: "调整",
            items: [
              "右侧边栏重新是 Inspector。内嵌编辑器模式、应用内编辑器、以及渲染出来的 Markdown 与 HTML 预览都已移除；Inspector 的变更、历史、文件三个标签仍在，点开文件会交给配置好的外部编辑器。",
              "所有浮层共用一套菜单。Host 选择器、网址、通知、在别的应用里打开 workspace、以及窗口自身的控件现在共用同一套菜单与锚定实现，因此它们开在指向的地方，长得也一样。",
              "pane group 货架按真实单位取数，不再猜像素；pane group 胶囊与 Host 页脚在没人碰时保持安静。",
              "按对话自己的语言取标题。自动标题的提示词现在把中文与英文的指示分开，把最近一轮标为主体、更早的上下文只当参考，并用低温度采样，标题不再四处乱飘。",
            ],
          },
          {
            title: "修正",
            items: [
              "在挂载前调解时保住冷终端画面。恢复 Host 不再丢掉它正要显示的那个画面，于是重连后的第一帧是你离开时的终端，而不是一块空白。",
              "你在导航时，运行中的 Session 不再弹进进行中抽屉。",
              "同一个 Settings 分节连开两次。指向已经打开的分节的深链现在会激活它，过期的变更回调也不再覆盖更新的链接所指的页面。",
              "CLI 退出时恢复 shell 覆盖层，并让刚创建的 Agent Session 在第一次回合真正结束前保持空闲，而不是显示成忙碌。",
              "从 Xcode.app/Contents/Developer 这个 bundle 前缀里也能解析出 CLI 图标；Pi、OpenCode、Qoder 的字形视觉尺寸已归一，不再有图标比邻居大一号。",
              "浅色画布与终端对齐到 #FCFCFC，统一蓝色 token 与按钮字重，把徽章、toast、标签栏、Host 选择器与空态收进同一套网格。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0。没有新增方法，也没有方法改形状；本版不迁移状态：state schema 仍是 4，已有的状态文件按原样读取，升级前没有需要备份的东西。",
              "可见的改动都是 Desktop 的交互。Session、它的转录与持久历史仍按原样存放，旧版 Desktop 依旧能和 0.46.0 的 Host 对话。",
              "去掉应用内编辑器是刻意的：Markdown 与 HTML 文件会在 Settings › Workspaces › Editors 里配置的外部编辑器中打开，本版不再提供窗口内的渲染预览。",
              "本地打包使用可用的 Apple Development 签名身份，不做公证；这个包适合内部或临时测试，不适合作为公开分发。",
            ],
          },
        ],
      },
      {
        version: "0.45.2",
        dateISO: "2026-12-03",
        date: "2026 年 12 月 3 日",
        title: "Warren 让被接续或重启的已停止 Session 彻底退场，并让侧边栏的 Host 顺序保持稳定。",
        summary:
          "这个版本让被接续或重启过的已停止 Session 彻底退场，而不是再冒回来；同时让你在另一个 Host 里选中东西时，侧边栏不再重排它的 Host 分节。接续一个 Agent 对话或者重启一个已停止的 shell 时，那条已结束的记录会在创建后继的那一次写入里被标为已被取代，于是后继被关闭或再次结束之后，旧的停止 Tab 不会再回来；Host 也会为本次升级之前写下的状态补上这条继承关系，而 Desktop 会隐藏对话已经被运行中 Session 占着的停止 Tab。重启 shell Session 现在向 Host 请求 session.restart，把旧记录原子地替换掉；对于不认识该方法的 Host，则退回为先创建再删除。在另一个 Host 里选中项目不再让侧边栏的 Host 分节换位置。JSON 控制协议仍为 4.0：session.restart 是新增的，Session 记录多了一个可选的 supersededBy，旧客户端会忽略它。",
        sections: [
          {
            title: "修正",
            items: [
              "让被取代的停止 Session 彻底退场。接续原先不动那条已结束的记录，于是它的后继一结束或被关闭，旧的停止 Tab 就又回来了；重启则只创建一个普通 Session，把被替换的那条留在原处。现在接续与重启会在添加后继的同一次写入里，给被替换的记录写上 supersededBy；已结束且已经指名后继的 Session 不再留在花名册里；后继启动失败时，会把刚写下的标记清掉。Host 也会为本次升级之前写下的状态补上这条继承关系，所以更早退场的祖先链也不会重新冒出来。",
              "原子地重启已停止的 shell Session。重启原先走的是一般创建路径，所以被替换的记录会一直留在花名册里，直到别的东西把它清掉。现在它会向 Host 请求 session.restart，在同一个 workspace 里启动同一条命令并在一次写入里退回旧记录；不认识该方法的 Host 则退回为先创建、再尽力删除。对已经重启或接续过的 Session 再重启会被拒绝，并告知后继是谁。",
              "让侧边栏的 Host 分节保持顺序。在另一个 Host 里选中项目会让分节重排，因为新激活的 Host 总被提到最前。现在已经在配置列表里的 Host 会保持原位，只有不在列表里的窗口 Host 才会被放到最前。",
            ],
          },
          {
            title: "变更",
            items: [
              "侧边栏的 workspace 分组会列出停止的 Tab。这个分组原先只读运行中的 Session，于是花名册保留的停止 Tab 在 tab 栏里看得见，在侧边栏里却等于不存在。现在它读同一份已列出的集合，所以只有一个停止 Tab 的 workspace 也会显示它，而被运行中 Session 已经接续的停止 Tab 仍然隐藏。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0。session.restart 是唯一新增的方法，已有方法没有改形状；旧 Host 会以 unknown method 报错回应，Desktop 会把它转成先创建再删除。",
              "持久化的 Session 记录多了一个可选的 supersededBy。该字段是新增的，旧客户端会忽略它，状态 schema 仍为 4，不需要迁移步骤：已有的状态文件原样读取，并在原地补齐。",
              "被本版本退回的停止记录不再作为 Tab 出现。它的 transcript 与持久历史不变，也没有删除任何 Session 数据。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.45.1",
        dateISO: "2026-12-01",
        date: "2026 年 12 月 1 日",
        title: "Warren 让更新控件兑现它的点击，并在编辑器里渲染 Markdown 与 HTML。",
        summary:
          "这个版本让更新控件兑现它的点击，让内嵌编辑器把 Markdown 与 HTML 当作渲染后的页面打开，并让 Host 不再把被动订阅者当作能替终端回话的人。点一下更新圆盘现在会在后台下载，暂存好之后才变成重启动作，只有那一次点击才会显示安装遮罩；圆盘保留自己的箭头，下载期间则用转动的一圈代替它。.md、.html 与 .htm 文件会自动以预览打开，用 ⇧⌘V 切回源码。终端查询由 Host 回答，除非收到这些字节的正是持有焦点的对端、它自己能回；于是询问某个模式的 TUI 不再等一个永远不来的回答。JSON 控制协议仍为 4.0：没有新增或改动任何方法，本版本不迁移任何状态。",
        sections: [
          {
            title: "修正",
            items: [
              "点一下就开始下载，暂存好之后再提供重启。更新指示原先只在下载已经暂存后才出现，所以第一次点击直接落到安装遮罩上，应用在还没取到任何东西时就显得很忙。现在只要发现有新版本，指示就会出现；点它会安静地在后台下载（期间不可再点）；暂存完成后指示变成重启动作，只有那一次点击才会显示安装遮罩。",
              "让更新圆盘显示出里面的箭头。图标背后的光晕会用同一个色调画出一块实心核心，于是把镂空的箭头填满，只剩一个蓝色圆点。现在图标用自己的颜色绘制，下载时则在转动的一圈里显示强调色的箭头，而不是一个静止的标记。",
              "终端查询由 Host 回答，除非收到字节的是持有焦点的对端。原先只要有任何对端连着，Host 就跳过自己的查询应答器，但被动或无焦点订阅者无法把输入写回 PTY，而新订阅的对端只会收到 checkpoint 之后的快照，收不到追平的那些字节。这样的会话什么也不回答，于是等待 DECRQM 或 OSC 回复的 TUI 超时，并把它刚才询问的功能关掉。现在 Host 会回答，除非收到这些字节的对端已经持有焦点控制租约。",
              "编辑器通过 payload URL 打开文件。文件 URI 原先靠字符串拼接，于是需要百分号转义的路径、或带端口的 remote authority，会生成编辑器解析不了的 URI。现在 URI 用 URLComponents 构造，并通过 open 的 payload 传入。",
              "Markdown 与 HTML 自动预览。内嵌编辑器原先没有为这两种格式装任何关联，于是 .md 或 .html 文件以源码打开。托管配置现在把 .md 关联到 VS Code 内置的 Markdown 预览，把 .html/.htm 关联到一个很小的内置 Warren 预览扩展，用 ⇧⌘V 或侧边控件切回源码。该扩展在 prepare 阶段写入托管的扩展目录，所以离线也能预览，而用户自己已经建立的关联会保留。",
              "去掉空 worktree 面板上的图标。面板原先在「No sessions here yet」上方画了一个终端图标；现在图标已经去掉，标题是「No sessions here」，于是空状态指向 tab 栏，而不是重复一个窗口里已经有的图标。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0，没有新增或改动任何方法，本版本不迁移任何状态。",
              "没有任何持久化的形状改变。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.45.0",
        dateISO: "2026-11-26",
        date: "2026 年 11 月 26 日",
        title: "Warren 修正了终端在重绘中途画出的东西，以及它对一个模式的回答。",
        summary:
          "这个版本修正了终端在程序重绘到一半时画出的东西，以及 TUI 问某个模式是否已经打开时它给出的回答。同步输出块现在是一种能跨 chunk 边界保留的状态，所以被拆到两个 payload 里的 ESC[?2026h 或 ESC[?2026l 不会再被漏掉；一个块只有真的沉默了才算卡住，而不是因为整块重绘比旧窗口慢；普通的 10–20 KB 帧不会再呈现出画了一半的 grid。Host 对私有模式的 DECRQM 查询现在默认回答 reset，于是打开同步输出的 TUI 不会被告知终端早就开着它、然后整个会话都不再用它。Desktop 也认识 kip CLI：会画 Kip 的图标（包括 bun 通过 bun …/kip-cli.js 启动它的时候），以 shell 启动、实际在跑 Kip 的 Session 也以 Kip 为标题，而不是跟着 shell 叫。JSON 控制协议仍为 4.0：没有新增或改动任何方法，本版本不迁移任何状态。",
        sections: [
          {
            title: "新增",
            items: [
              "认识 Kip。Desktop 的程序图标多了 Kip，kip 与 kip-cli 都会解析到它的图标，包括打包的启动器把它藏在 bun 后面、命令是 bun …/kip-cli.js 的时候。以 shell 启动而在跑 Kip 的 Session 标题显示为 Kip，而不是跟着 shell 叫；对话自己挣来的名字仍然优先。",
            ],
          },
          {
            title: "修正",
            items: [
              "同步输出现在能跨 chunk 边界追踪。原先只在一个 payload 内部查找 ESC[?2026h 与 ESC[?2026l，所以被拆到同一帧的两个 chunk 里的序列从来没被看到：漏掉 open 会提前画出一帧，漏掉 close 则会让写入方一直等一个其实已经结束的块。现在一个 payload 的最后七个字节会带入下一个，块也改成一个布尔值，于是嵌套的 open 不会累加，而 close 总是能结束它。",
              "只有真正沉默的同步块才算卡住，而不是慢的块。旧窗口从块的第一个字节开始算，于是一个 10–20 KB、约 70ms 才能排完的整块重绘在还在到达时就被判为卡住，面板于是呈现出画了一半的 grid。现在只有连续 250ms 没有字节（总共 2s）才算卡住，属于一个已打开块的那些 chunk 会背靠背排完，于是块能更早闭合，而不是在切片之间等那个让出周期。",
              "私有模式的 DECRQM 默认回答 reset。Host 原先回答每个被查询的模式都已经打开，于是 Bubble Tea v2 与 Ultraviolet 这类 TUI 会以为同步输出（模式 2026）在它们打开之前就已经开着，从此整个会话都不再使用它。现在被识别的模式会回答 reset，只除了本来就默认打开的两个：7（自动换行）与 25（光标可见）。这些回答来自 ghostline v1.6.2，它现在是打了 tag 的依赖，而不是本地模块覆盖。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0，没有新增或改动任何方法，本版本不迁移任何状态。",
              "v0.44.1 打了 tag，但没有发布任何构建，而且它那个终端改动（抑制重复的视口尺寸请求）在本次发布前已经 revert：它想要止住的重排，真正原因是上面那个卡住窗口，而不是重复请求。0.45.0 是第一个带有替代修复的已发布构建，所以它的说明覆盖了自 0.44.0 以来的全部改动。",
              "Host 现在依赖打了 tag 的 github.com/abcdlsj/ghostline v1.6.2，于是全新 checkout 和 Linux 构建都能从 Go module proxy 解析它；本地模块覆盖已经删除。",
              "没有任何持久化的形状改变。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.44.0",
        dateISO: "2026-11-22",
        date: "2026 年 11 月 22 日",
        title: "Warren 把编辑器变成右侧栏的一种独立模式，Web 客户端有了外观设置。",
        summary:
          "这个版本把内嵌编辑器变成右侧栏的一种独立模式，给 Web 客户端加了浅色外观和一轮整体打磨，并修掉了 Desktop 和 iPhone 上碍手碍脚的交互细节。右侧栏仍然保留 Inspector 的 Changes、History 与 Files 三个标签，内嵌编辑器现在从外部 IDE 图标旁边的尾端按钮打开；进入 Editor 模式后，它的头部带有回到 Inspector 的切换和关闭按钮，关闭会一并关掉右侧栏并清掉 Workspace 的编辑器标记。Web 客户端新增外观设置（System、Light、Dark），在首次绘制前生效，并贯穿终端调色板、搜索高亮与 diff 高亮；手机布局新增跳到最新、在输入区请求控制、单选组的方向键漫游，以及会随键盘抬起的浮层。Desktop 不再让后台快捷键、阻塞对话框或 Inspector 里的输入框和终端抢键盘，对话阅读面也换回了更安静的排版尺度。macOS 13 上开着输入法时终端恢复了 ⌘C 与 ⌘V，被重映射的修饰键也不再往 Ghostty 里漏一个并不存在的右侧修饰位。JSON 控制协议仍为 4.0：没有新增或改动任何方法，本版本不迁移任何状态。",
        sections: [
          {
            title: "新增",
            items: [
              "内嵌编辑器成为右侧栏的一种独立模式。Inspector 的三个标签仍然靠左排在头部，外部 IDE 图标旁边的尾端按钮把侧栏切到 Editor 模式，而不是在 Changes、History 与 Files 旁边再塞一个第四个标签。Editor 模式有自己的精简头部，带回到 Inspector 的切换、外部 IDE 控件和关闭按钮；关闭编辑器会一并关掉右侧栏并清掉 Workspace 的编辑器标记，切回 Inspector 则让编辑器继续运行。标签栏仍然只有一个右侧栏开关，DESIGN.md 的 Inspector 一节也改成了两种模式的描述。",
              "在 Web 客户端选择外观。设置里多了 Appearance，可选 System、Light 与 Dark，按浏览器记住。这个选择由一段内联脚本在首次绘制前应用，所以浅色读者不会先看到一瞬黑底；它也贯穿到终端的 ember-paper 浅色调色板、它的搜索高亮、diff 高亮器、浏览器主题色以及对话面的浅色对比度。",
              "在 Web 的新建 Session 面板里选择 Workspace。启动 Session 的面板现在会写明目标并允许改选；从某个 Workspace 自己的菜单选 preset 时，Session 会在那个 Workspace 里启动，而不是碰巧处于激活状态的那个。",
            ],
          },
          {
            title: "调整",
            items: [
              "Desktop 上键盘焦点一次只属于一个面。阻塞对话框、更新浮层、命令面板、菜单与 Inspector 自己的输入框现在都会接着键盘并让终端交出去，模态持有的全局快捷键在它弹着时不再被响应。commit 输入框与 PR 编辑器会把焦点报给 Inspector，于是终端不会在一片正在输入的字段下面继续穿着聚焦时的外观；commit 框会说明它是暂存并提交全部文件还是只提交已暂存的。普通 Return 在 commit 消息里换行、⌘Return 提交，分支刷新移到了分支卡片上，折叠的侧栏也不再占着窗口的最小宽度。",
              "对话改用自己的一套阅读尺度。回答正文是 14/21，标题、列表、表格与代码都对齐到这个网格，每一轮带有自己的页脚行，待处理面板在输入区上方堆成独立的卡片而不是共用一个盒子。展开箭头保留固定的前置槽位，让 work trail 与 thought 共用一条竖向轴；短表格的每一列保持弹性，从而与整宽的代码块和卡片对齐。",
              "打磨 Web 客户端的手机与桌面界面。读者不在底部时 Agent 视图会给出 Jump to latest；只读输入区会明说自己只读并在点击时取得控制权；单选选项组换成 radio 语义并支持方向键漫游，tooltip 会写出快捷键。文件 diff 在代码滚动时保留头部、跟随外观切换语法主题、Diff 与 File 标签之间支持方向键；Inbox、搜索与 PWA 睗标现在也会统计程序自己的状态标记，而不只是 Agent 的。软键盘的高度发布到 :root 上，于是对话框、面板、搜索与 Git 面板都能随键盘抬起，iOS 回弹产生的负 viewport offset 也不再伪造出一个并不存在的键盘高度。",
              "让 iPhone 保持可读、可点。状态颜色统一到一张表，输入区在任何字号下都把 + 固定在左侧、Send 固定在右侧，中间的选择器改为横向滚动而不是把按钮挤掉；单行草稿不会再被自己的渐变遮住，diff 头部固定在被横向滚动的代码上方。Inbox 的筛选带上了状态点与计数，配对扫描器的准星在上下文字之间居中，终端只会打开明确的 http 或 https 链接。code-server 的动作栏因启动注水、掠拉变窄或缩放而重渲染时，侧栏控件会被重新注入；状态栏还没挂上 status.editor.mode 时，Markdown 预览的判断会回退到编辑器的 data-uri。",
            ],
          },
          {
            title: "修正",
            items: [
              "macOS 13 终端恢复 ⌘C 与 ⌘V。输入法开着时 NSEvent.characters(byApplyingModifiers: []) 可能什么都拿不到，于是这个 command 快捷键到达 Ghostty 时缺了它做键位匹配需要的无修饰码点，在终端里复制粘贴就没反应。现在会先从当前键盘布局读出那个码点，读不到再回退；没绑定任何键的 command 组合也不再往 PTY 里输出字面文本。",
              "不再泄露右侧修饰键的位。为 consumed_mods 去掉 .control 或 .command 之后，右侧或重映射的修饰键（比如把 Caps Lock 映射成 Right Control）仍然带着那个与设备位相关的位，于是 Ghostty 以为用户按着一个实际并不存在的修饰键。现在每个右侧位都会由它对应的聚合逻辑位把关。",
              "relay token 轮换时不再闪出欢迎页。现在 unauthorized 的套接字会先显示重连中，等刷新真的失败才报错并把客户端退回欢迎界面。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0，没有新增或改动任何方法，本版本不迁移任何状态。",
              "Host 上没有任何持久化的形状改变。Web 客户端把外观存在浏览器本地存储的新 warren.theme 键里；从没打开过设置的浏览器仍然像以前一样跟随系统外观。",
              "右侧栏的变化只是 Desktop 的交互变化：Inspector 的标签、它们的方法与 Workspace 的编辑器标记都没有变，原本开着编辑器的 Session 在切回 Inspector 时它仍然在运行。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.43.0",
        dateISO: "2026-11-21",
        date: "2026 年 11 月 21 日",
        title: "Warren 用免费的托管模型给 Session 起名，并让热路径不再白干活。",
        summary:
          "这个版本给 Session 标题加了一个免费的托管模型，让 Antigravity 的 Session 用 agy 自己起的名字，并去掉了让长 Session 和大 Workspace 变慢的那些活。设置 → AI titles 现在多了一个 Provider 选择：Cloudflare Free、托管的 Warren 标题服务，或者原先唯一可选的、自定义的 OpenAI 兼容 API。免费的那个不需要 key，除了打开自动标题以外不需要任何配置；它把第一轮对话发给 title.warrenai.xyz，并按设备记每日额度，额度或网络拒绝的时候 Session 保留它已有的标题。Host 还会读 agy 为自己这段对话存下的名字，并优先于它自己的起名请求；一个已经在别的 home 里跑着 agy 的 shell，现在会变成 Agent，而不是一直当普通终端。Desktop 应用、Host 和 Web 客户端都不再在热路径上留存、阻塞和反复失效：终端不再为一份生产环境从不读取的快照记录每一个字节，拖动分隔条只在松手时提交一次而不是每像素一次，git 面板和文件 diff 的查询并行执行，Web 客户端保住它的 memo 边界和 diff worker 池。JSON 控制协议仍为 4.0：没有新增或改动任何方法，本版本不迁移任何状态。",
        sections: [
          {
            title: "新增",
            items: [
              "选择免费的托管标题 provider。设置 → AI titles 现在有 Provider 选择：Cloudflare Free（托管的 Warren 标题服务）与 Custom API（原先唯一可选的 OpenAI 兼容端点）。免费的这个不需要 key：Host 往自己的设置里写一个随机的设备 ID，发出去只为让服务统计这台设备的每日额度。Session 启动时它只发第一轮对话，重新生成标题时只发最近的文本；对话与生成的标题从不被记录或存储，服务只保留加盐哈希与每日计数。标题始终是尽力而为：单设备每天 50 次、单地址每天 300 次或共享池每天 2,500 次都可能拒绝请求，这时 Session 保留它已有的标题，而不是等一个标题。Test Connection 只检查服务可达，不保存任何东西。",
              "用 agy 自己的名字给 Antigravity Session 起名。agy 会给自己的对话起名，并存进 conversation_summaries.title；Host 现在会为绑定的那段对话读这一行，并优先于它自己的起名请求，就像已经优先使用 Codex 的 thread 名或 Claude 的 ai-title 事件一样。那个 summaries 数据库有活跃写入方，所以以只读打开，并带一秒的 busy timeout；agy 还没起名的对话仍然回退到 Warren 自己的起名请求。",
            ],
          },
          {
            title: "调整",
            items: [
              "Desktop 应用不再在热路径上留存和反复推导。终端的 ANSI 文本与样式记录器现在是可选项，只给 TerminalProbe 和测试用，于是生产界面不再在 Ghostty 旁边保留一份整个 Session 生命周期的输出副本，也不会把同样的字节解析两次；同步输出扫描直接在原始数据上读，而不是每帧先拷进一个堆数组。拖动编辑器分栏或 pane 分隔条时比例只保存在本地，松手时提交一次，于是布局按帧率跟随，而不是每像素一次 @AppStorage 写入或一次 pane-group RPC 加它的冲突重载。外部 IDE 的选项与归一化图标每次安装只解析一次，而不是每次切换 Workspace 都重来；Desktop 的事件库向 SQLite 问数量、最小值、最大值与连续性，而不是把所有事件读出来再算；conversation 的 Lead 推导与内联 markdown 样式按 feed revision 缓存，流式文本走一条有上界的路径。",
              "给 Host 的热路径加上限并并行化。git 面板的各个独立读取并行执行，fetch 一结束就释放 mutation 锁，而不是一直持有到 status、log、branch 与 PR 查询结束；git status 与文件 diff 的 git 读取并发执行，某一侧没有改动时跳过 numstat；输出环改成固定大小的环形缓冲，追加与字节统计都不再重扫或搬移帧；内存里的 canonical 事件缓存只保留最新 2,000 条加上所有 interaction.* 事件；用量查询改用读锁，并在事件不带用量时跳过归因解析；macOS 上一次 lsof 就解析出所有进程的工作目录，而不是先遍历 worktree 再为每个 pid 起一个子进程。程序状态扫描器复用缓冲区，但仍然不会让畸形序列把它撑大。",
              "保住 Web 客户端的 memo 边界与 worker 池。Sidebar、TopBar 与新建 Session 的回调现在是稳定的，于是终端输出与 Agent 批次不再重渲染导航和 Agent 开关；diff worker 池在 diff 加载或出错期间保持挂载，而不是被拆掉再重建；惯性滚动与帧率无关，每次手势只量一次行高；键盘 inset 在键盘变小的时候也会调整，而不只是变大时。",
            ],
          },
          {
            title: "修正",
            items: [
              "把在别的 home 里跑着 agy 的 shell 变成 Agent。以 shell 创建的 Session 在 CLI 从里面启动后仍然可以持有一个 Agent，但 Host 只认识它已经见过的 engine home，于是没见过的 --gemini_dir 会让这个 Session 一直当普通终端。Host 现在从正在运行的进程读出 engine home，在那里装好自己的 bind hook，并且从 binding 自己的 home 解析 transcript，而不只是从 ~/.gemini。",
              "内容里带代码的流式回答也能正确分段。流式 markdown 原先一遇到文本里任意位置的 < 或链接定义就停止分段，于是围栏代码块里带 HTML、JSX、XML 或 C++ 片段的回答会退回成一个大块，每个 token 都把整段回答重渲染一遍。这个判断现在只在围栏之外生效。",
              "在 Agent 视图与 diff 视图里把浏览器的查找留给浏览器。Agent 对话或文件 diff 显示时按下 ⌘F 或 Ctrl+F，现在打开浏览器自己的查找，而不是被终端查找抢走。",
              "预缓存 Agent markdown 模块。service worker 的 shell 列表里漏了 assets/agent-markdown.js，于是离线启动时可能缺掉对话需要的这个模块。",
              "折叠状态变化时重新计算消息的溢出标记。这个标记原先只由 resize observer 重算，于是一条展开或收起过的长 prompt 可能保留旧的渐变和滚动状态。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0，没有新增或改动任何方法，本版本不迁移任何状态。provider 走的是已有的设置读取与更新，以及 settings.testOpenAI 的一个新参数 titleProvider；早于本版本的 Host 会忽略这个参数，继续用自定义端点，也不上报 provider，于是客户端仍然显示原来的 AI titles 页面。",
              "Host 设置里多了两个可选键：titleProvider 与 titleDeviceID。已有的 Host 在选择 provider 或第一次使用免费 provider 之前都不会写入它们；空的 provider 对已经有自定义 OpenAI 端点的 Host 保持原来的行为。没有任何持久化的形状改变。",
              "起名请求从不阻塞 Session，免费的 provider 也不会拖住它：触发限流、额度用尽或服务不可达时，已有的标题原样保留，和自定义端点不可达时完全一样。",
              "托管的标题服务由 TitleService/ 独立部署（一个带 D1 额度库的 Cloudflare Worker），不会打进 Warren.app；应用只知道它的端点。",
              "Linux 构建不再在每次 push 时上传 workflow artifact。发布后的 Release 会附上 warren-headless-linux-amd64.tar.gz，这个 job 可以针对某个 tag 重跑而不必重新发布，校验文件里写的是 tarball 的名字，而不是 runner 上的绝对路径。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.42.1",
        dateISO: "2026-11-19",
        date: "2026 年 11 月 19 日",
        title: "Warren 能把 handoff 的 brief 复制出来，而不是直接送出去。",
        summary:
          "这是一个 Desktop 补丁：handoff 的 brief 现在可以复制，而不是只交给新 Session；rebind 之后，一个绑定 shell 的 Agent 也不会再丢掉自己的名字。Handoff 页面在两种写 brief 的方式旁边多了一个 Copy as Markdown，于是这段文字可以粘进自己开的 Session：它用页面已经选好的模式，不创建任何 Session。Host 在清掉 Session 名字的地方也一并释放第一条消息的一次性命名主张，于是没有标题模型的 Host 在 rebind 之后不会让一个绑定 shell 的 Agent 一直读作 Shell；绑定 shell 的 Agent 也不会再把启动时的 Shell 当成自己的名字。JSON 控制协议仍是 4.0，没有新增或改动任何方法，本版本不迁移任何状态。",
        sections: [
          {
            title: "新增",
            items: [
              "把 handoff 的 brief 复制成 Markdown。Handoff 页面现在在两种写 brief 的方式旁边提供 Copy as Markdown，于是可以直接把这段文字粘进自己开的 Session，而不是让 Warren 创建一个再填好。它用页面已经选定的模式，不请求任何新 Session。agent 模式和真正交付的 brief 一样要去问源 Agent，所以只有那个 Agent 还能接一轮时这一行才可用。",
            ],
          },
          {
            title: "修正",
            items: [
              "Agent 重新绑定之后，第一条消息的回退命名仍然生效。provider rebind 会清掉 Session 的名字，但那条回退的一次性主张没有跟着释放，于是一个没有标题模型的 Host 会让绑定 shell 的 Agent 一辈子读作 Shell。现在凡是重置投影与名字的地方都会一并释放这条主张。",
              "绑定 shell 的 Agent 不再把启动时的 Shell 当成自己的名字。Host 在启动 shell 时就定下了那个标题，它命名的是这次启动而不是这个 Agent：现在这一行读的是 Agent 自己的名字，而这段对话挣来的名字仍然压过两者。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0，没有新增或改动任何方法，本版本不迁移任何状态。复制只用到 session.handoff.brief 这一个方法，所以早于 0.42.0 的 Host 会报告这个错误而不是返回文本，其余不受影响。",
              "没有任何持久化的形状改变。复制 brief 走的是 handoff 用的同一个方法，不写任何东西；命名修正只是改变了 Host 何时释放它本来就在内存里持有的主张。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.42.0",
        dateISO: "2026-11-18",
        date: "2026 年 11 月 18 日",
        title: "Warren 能用一个 brief 把一个长 Session 交给新的 Session。",
        summary:
          "这个版本让一个长的 Agent Session 用一个 brief 启动一个新的 Session。+ 菜单多了一个 Handoff 行，旁边是该 Session 还剩多少 prompt cache 的倒计时。它的页面选择由谁写这份 brief（缓存在热的时候让源 Agent 自己写，冷了就要把上下文整读一遍；或者由 Warren 从已经记录的对话里提取，不调用模型），以及接着在哪个 Agent 里继续。新 Session 立刻打开，brief 落在它的输入框里等人发送。为此 Host 提供三个方法：session.handoff.status、session.handoff.brief 与 session.draft。现在退出时会结束内嵌编辑器的服务，而不是把它留给 launchd，下一次启动还会清理早先运行留下的。JSON 控制协议仍是 4.0，因为这三个方法是新增的，没有改动任何已有方法，本版本不迁移任何状态。",
        sections: [
          {
            title: "新增",
            items: [
              "从 + 菜单把一个 Agent Session 交出去。长 Session 里带着新 Session 看不到的决定与上下文，而重新打一遍正是人们会跳过的事。菜单现在给 Agent Session 提供 Handoff，旁边写着它的 prompt cache 还剩多少，菜单开着时每秒重画。页面里选定 brief 与接着使用的 Agent；同时支持两种界面的目标在悬停时给出 Terminal 与 Chat，和 preset 行一样。新 Session 立刻创建，而不是等 brief 写完，于是 Tab 马上出现，brief 不发送地落进它的输入框，把发送前的最后一眼留给这个人。",
              "报告一次 handoff 的起点。session.handoff.status 回答源 Session 的 provider 与 model、最后一次模型响应的时间、用来计算它的缓存寿命、那次调用的输入 token 数，以及 Agent 现在能不能接一轮。Host 看不到 provider 的缓存，所以寿命取文档里的值（Claude 五分钟，OpenAI 取其区间的下限），没有文档值的（比如 Gemini 的隐式缓存）标成估算。正在工作、被阻塞、已退出或在等审批的 Agent，会报告为无法作答。",
              "两边都能写这份 brief。session.handoff.brief 接受一个模式。extract 模式下 Host 只从已经记录的对话里拼出来：这个人的消息原文，按字符预算保留最新的那些；edit 与 write 工具改动过的文件，按 Workspace 相对路径列出；以及 Agent 的最后一次回复。agent 模式下源 Agent 在自己的这一轮里按固定的分段提示词作答，上限五分钟，它的回复就是 brief。两种结果后面都接上 Git 能说的 Workspace 事实（路径、分支、领先与落后、未提交的改动）以及指向早先对话的入口，新 Agent 不必凭记忆写这些事实，也不必读完整个 transcript 才能找到它们。",
              "把 brief 打进新的终端 Agent。session.draft 把文本写进终端 Agent 的输入框而不提交。刚启动的 Session 还没画出提示符，所以 Host 会等输出停止变化，不早于两秒、不迟于四十五秒，然后才输入；没有终端的 Session（比如 Chat）会被明确拒绝，而不是悄悄跳过。",
            ],
          },
          {
            title: "调整",
            items: [
              "创建与选中 Session 走同一条路径。创建 Session 原先在一个长块里跑完，别的东西没法同时启动一个。现在拆成调用方持有的门禁和一个创建并选中的步骤，于是一次 handoff 可以同时启动新 Session 并去取 brief，同时保留原来的规则：一个 Workspace 不会同时跑两次创建。",
            ],
          },
          {
            title: "修正",
            items: [
              "brief 里写出 pi 改过的文件名。pi 只在工具输入里报告改动的文件，于是从 pi Session 提取出来的 brief 一个改动文件都没有。现在 provider 没有报告文件列表时从工具输入里读路径，Workspace 里的文件按 Git status 的方式以相对路径命名。",
              "+ 菜单行上的缓存标签放得下。这一行用短标签，缓存在热的时候也不会被行尾的箭头裁掉。",
              "退出时结束内嵌编辑器的服务，而不是把它留给 launchd。关闭最后一个窗口会在 SwiftUI 走到编辑器模型的 stop() 之前终止应用，于是一个 code-server 被交给 launchd、活在 Warren 之后；没有人收回这些，于是一次退出就留一个，每个都占着回环端口和一个进程组。现在退出时 applicationWillTerminate 会结束本进程启动的服务，按父 pid 匹配，SIGTERM 与 SIGINT 也被转发给 NSApp.terminate 并带两秒的兜底，安装与运行脚本回退到 pkill -TERM 时走的也是这条路。启动时仍会清理早先运行留下的：清理在模型 init 里开始，并在启动任何服务之前完成，只对交给 launchd 的服务发信号，同一轮里还会把 session socket 按文件类型而不是文件名认出来（超过内核 104 字节上限的路径会失去 .sock 后缀），并在没有存活命令引用时删掉。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0：新增了三个方法，没有改动任何已有方法，本版本不迁移任何状态。早于它们的 Host 会以未知方法作答，于是 Handoff 行不显示缓存，handoff 会报告这个错误而不是给出 brief；Session 本身不受影响。",
              "没有任何持久化的形状改变。handoff 读 journal，并往活着的终端里输入；没有 Session 记录、binding 或投影多出字段。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.41.0",
        dateISO: "2026-11-17",
        date: "2026 年 11 月 17 日",
        title: "Warren 能找到 Session 真正在跑的那个 Agent。",
        summary:
          "这个版本让 Warren 找到 Session 真正在跑的那个 Agent。启动器可以给每个 provider 一个自己的目录，并在 session 的环境里用 WARREN_AGENT_HOME 声明，而 Host 看不到它：跑在自己的 claude config_dir、codex_home 或 agy gemini_dir 里的 Session 绑不上任何对话，Agent 视图因此一直是空的。现在 hook 把这个目录带进 binding，Host 在那里装自己的 hook，目录查找按学到它们的顺序依次尝试。标题请求失败时会回落到这个人的第一句话，没有 Tab 的已停止 Session 跟着 Tab 一起离开侧边栏，折叠的侧边栏行只留下原本就在画的圆点。JSON 控制协议仍为 4.0，未新增或改动方法，本版本不迁移任何状态。",
        sections: [
          {
            title: "新增",
            items: [
              "学到启动器声明的引擎目录，并在那里绑定。Host 在启动时装 hook 只覆盖引擎共用的 home，而给每个 provider 各自目录的启动器会把这个目录写在 session 的环境里，Host 看不到，于是这种 Session 什么也绑不上，Agent 视图一直是空的。现在 hook 把目录记进 binding，Host 在那里装自己的 hook，于是一个在该目录里的新 Session 会准确绑定。在第一个 hook 触发之前，改为去问正在跑的引擎：agy 会把目录写在命令行上，两个平台都能读到。macOS 不把别的进程的环境交给读取方，所以在那里启动器的变量只能靠引擎自己跑的 hook 学到。这条路径里没有任何一处需要知道是哪个启动器创建了这个 Session：一个变量，一个 hook，加上引擎自己的目录结构。",
              "按学到的顺序尝试 Host 已知的目录。还没有 binding 的 Session 原先只对引擎默认的 home 匹配，或者去查正在跑的引擎，于是别的 Session 已经报告过的目录在有人重新读它之前是隐形的，已如目录里的新 Session 要空等一轮轮询才绑上。现在 Host 按 provider 记住它知道的 home，先自己的，再是每个 Session 报告过的，并在看进程之前按这个顺序依次尝试。学到的东西追加到顺序末尾，所以每个目录只发生一次。它同时修正了 agy 报告目录的内容：那是 gemini_dir，对话放在它下面的产品目录里，而这个目录名在 CLI 与 desktop 构建下并不相同。",
            ],
          },
          {
            title: "调整",
            items: [
              "按名字找引擎，不再扫整个 workspace。学一个 home 原先要跑 workspace 级的进程扫描，在 macOS 上那是每次都把整棵树用 lsof 走一遍；binding 一旦缺失，大仓库里就是每隔几秒一次。现在一趟进程表就能把引擎挑出来，只对这几个进程解析 cwd。",
              "折叠的侧边栏行只保留圆点。折叠的 Project、Task 或 Workspace 行原先每个有状态的 Session 画一个圆点，后面再跟一个 Session 数量；在一个只负责说“这里有东西藏着”的行上，数字是第二样要读的东西，还夹在圆点与折叠箭头之间。圆点留下，改画在行尾的导轨里、紧靠箭头，悬停时“+”槽位出现在它们左边，这也是折叠 Workspace 行原本的摆法。",
            ],
          },
          {
            title: "修正",
            items: [
              "标题请求失败时用第一句话给 Session 命名。配置了标题端点但它没能回答时（host 连不上、握手超时、校验拒了响应），Session 整场对话都停在 Host 按类型起的名字上，因为第一句话的回落只在完全没配端点时才跑。失败路径现在也写未配置时写的那同一个标签，门禁也一样：手动重命名永远不会被替换，之后到的 provider 名字仍然优先，被重新绑定或已清空的对话不会被旧对话的名字命名。",
              "永远不让一个猜测抢走另一个 Session 占着的对话。按 workspace 与时间查目录是猜测，另一个在跑的 session 占着那个文件时 Host 本来就会拒绝这种猜测，但那条规则只挡住了回落的查找器，于是新的目录查找可以把两个 session 绑到同一个对话上并写进状态。现在每个按 workspace 与时间得到的结果都走同一个辅助函数、遵守同一条规则，没有 hook 的 session 会等自己的 hook，而不是共用别人的对话。查找能碰的东西也收紧了：CLI 只读自己的产品目录，即使它与 desktop 构建共用 gemini_dir；hook 只装在引擎自己已经建好的目录里；进不了 binding JSON 的路径直接略去，而不是转义成另一个路径；学到的列表有上限；目录搜索也改成自己的节奏，不再每个 reconcile tick 都跑。",
              "已停止 Session 的侧边栏行跟着它的 Tab 一起消失。侧边栏原先列出每一个结束的 Session，而 Tab 列表与点击路径只留 Host 还有 Tab 的那些。Resume 之后旧记录失去了 Tab 却留着行：不声不响，也点不动，因为这一行的打开请求会被拒。任何在一个仍有活着的 Session 的 Workspace 里被关掉的 Session 都会出现同样的死行。现在树里只列能打开的东西：所有活着的 Session，以及构建这份投影时还有 Tab 的已停止 Session。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0，未新增或改动方法，本版本不迁移任何状态。引擎目录是 Host 自己的 binding 文件里新增的一个字段，该文件由 Host 自己重写；没有任何持久化的 Session 形状改变。",
              "Host 已经学到目录的 Session 从下一次 hook 起就能绑定。从未绑上过的 Session 不需要迁移，也不会重写任何 Agent 对话。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.40.0",
        dateISO: "2026-11-16",
        date: "2026 年 11 月 16 日",
        title: "程序自己说在做什么，Agent 自己命名。",
        summary:
          "这个版本让终端里的程序自己说在做什么，也让 Agent 自己命名。任何程序都可以用 OSC 7501 报告状态；Host 现在在每条 Session 的输出路径上解析这套协议并回答它的能力查询，于是 Desktop、iOS 与 Web 都把程序状态画在 Session 名称旁的那一个活动标记上。程序报告标题时，它所在的 Session 就用这个名字；没有配置标题模型的 Host，则用这个人的第一句话给 Session 命名，而不是一直用目录名。JSON 控制协议仍为 4.0，未新增或改动方法，本版本不迁移任何状态。",
        sections: [
          {
            title: "新增",
            items: [
              "在 Host 上从终端输出里读取程序状态。任何程序都可以用 OSC 7501 说自己正在做什么（idle、working、done、blocked、error），Host 现在实现规范里的成对语法、base64 自由文本、id 树与硬性上限，每个终端保留一套记录，并回答程序在报告前会等待的能力查询。它跑在每条 Session 的输出路径上，不论客户端是否附着，所以客户端之后附着时程序状态已经知道，且没有任何客户端需要解析这段转义序列。格式错误的报告整份丢弃：未知的 state 不会降级成 idle，解码出的自由文本里带控制字符就拒收，于是一条记录永远不会变成标记或终端命令。",
              "用同一个活动标记画出程序状态。程序状态跟随 roster 快照，以及 OSC 133 状态旁边那条专门的元数据增量，所以每次进度刷新都报告的程序不会重发整个 Session 实体；增量里省略该项即表示记录已清空。Desktop、iOS 与 Web 都按 Agent 状态用的同一张标记表解析它，而不是另立一种标记，于是一套层级、一套配色、每行一个尾随圆点：working 会动，blocked 取警示色并按 kind 区分（permission 读作 approval，question 读作 input，其余读作 unnamed），error 读作 failed，idle 什么都不画。Agent 状态仍高于程序状态，因为它是同一个进程更具体的事实；从未绑定 Agent 的程序也照样有标记。done 画完成标记并一直留着，直到新的报告替换它，因为报告本身不记录是否已读；程序自己的消息排在行内第二行最前。",
              "用程序自己的标题给 Agent 命名。协议把根记录的 label 定为窗口标题，所以自己命名的程序现在高于 Warren 为 Session 生成的名字、低于用户自己的重命名：先是 customTitle，再是程序的 title，最后是 Host 的标题。只有 Agent 采用它（shell 由所在位置命名，所以报告 plan 的程序不会重命名它所在的 Session），且只算根记录，因为子记录的 label 说的是程序正在进行的一件事，而不是程序本身。Host 把这个标题放在摘要旁边一并带出，摘要仍是最紧急的那条记录，Transport、Desktop、iOS 与 Web 都从那里读。",
              "没有配置标题模型时，用这个人的第一句话给 Session 命名。没有标题模型的 Host 原先把每条 Agent Session 整场对话都按目录命名；现在它保留这个人写下的第一句话，剥掉周围的脚手架（provider 上下文块、front matter、粘进来的代码块或 JSON 正文、开头的斜杠命令、列表标记、行内标记），读不出东西就不写名字。这个替换在 lifecycle tick 上执行，排在 provider 自己的名字之后，且只在没有配置标题模型时生效，所以命名链上面任何一级都不会被顶掉。每次对话只写一个名字，并记作 Host 自己起的，于是之后到的 provider 名字仍能替换它，而手动重命名永远不会被替换。自己会给对话命名的 provider 若一直不开口，现在也回落到同一个标签，而不是发一个它没有端点可用的请求。",
            ],
          },
          {
            title: "调整",
            items: [
              "侧边栏底部的 Host 区域静止时只占一行。底部原本在计数旁一直留着一排 34pt 的方块，于是静止状态是标签后面跟一排空方块。静止时只有计数本身，与行的内缩对齐；指针移上去时方块才在它前面展开，每个带自己的首字母与可达状态，标签跟在它们之后，指针不会压在自己正读的名字上。静止时方块重叠到 7pt，所以它们先只是色块，指针来了才展开；旁边的标签写“2 more hosts”，而不再是“Other hosts”后面跟同一个数字。标签写的是底部能切换过去的那几台，于是窗口自己那台明显不计在内：两台 Host 时读作“1 more host”，而原来的写法会在单个方块旁读作“2 hosts”。",
              "侧边栏头部去掉首字母方块。带字母的方块坐在 Host 名字前面，而下面那一行已经把连接情况写清楚了，于是头部把同一件事说了两遍；现在名字与副标题占满整行，方块只留在折叠栏与底部的方块堆里。",
              "下线 onboarding 的视频，并更新截图。那段视频是对着双 Host 侧边栏录的，已经和现在的 Desktop 不符，于是页面与 README 在这一节只保留终端演示；截图换成真实的单 Host 会话，替代文本按每张图实际展示的内容重写。",
              "去掉文档英文正文里的所有破折号。",
            ],
          },
          {
            title: "修正",
            items: [
              "把程序状态查询排在的其它回复之前。程序如果在同一次写入里请求设备属性，属性一到位就不再监听能力答复，而 pi 正是这样做的，于是跟在设备报告之后的答复被丢弃，pi 永远打不开 OSC 7501。先答复让未附着的 Session（设备报告由 Host 自己的应答者回）表现得和已附着的 Session（回的是客户端的模拟器）一致。扫描器也不再复制每个输出批次：普通的 32 KiB 批次从 10.9µs 与 41 KiB 分配降到 1.1µs 且不分配。",
              "程序状态变化时推进 roster 版本号，于是客户端把这次变化读成新的快照，而不是上一份的重复。",
              "Desktop 行里把 shell 自己的推断与程序的报告并列保留。这一行取程序报告与 shell 的 OSC 133 推断中更响的那个，Tab 继续跟随这一行。",
              "把没有字母的 Host 方块居中。内容为空的 Text 仍占着行高，于是底部方块堆里的静止色块在方框内偏了中心。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0，未新增或改动方法，本版本不迁移任何状态。程序状态只存在于 roster 投影里，从不与 Session 记录一起持久化，所以 Host 重启后记录集是空的，这也符合协议里“完全重置会清空所有记录”的规则。",
              "Web 的构建产物为新标记重新生成。比本版本旧的客户端不显示程序状态与程序标题，其余行为不变。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.39.0",
        dateISO: "2026-11-13",
        date: "2026 年 11 月 13 日",
        title: "侧边栏底部的每个 Host 都有自己的那一行。",
        summary:
          "这是 Desktop 的版本，补上多 Host 侧边栏最后两处缺口。底部面板不再用 Multiple hosts 顶替窗口所在的 Host：面板里每一行都写自己的机器名，也都带自己的加入/移出开关，于是加进侧边栏的 Host 也能再移出去。树里的 Host 标题去掉了前面的图标，改用 Avenir Next 的窄体；它下面的空状态也从系统字体改为 Avenir Next。JSON 控制协议仍为 4.0，Desktop 之外没有任何变化，本版本不迁移任何状态。",
        sections: [
          {
            title: "修正",
            items: [
              "侧边栏底部面板的那一行写 Host 自己，而不是整棵树的摘要。侧边栏列出第二个 Host 之后，面板上方被选中的那一行把头部摘要 Multiple hosts 当成了自己的名字，于是唯一用来切换的那一行反而没写出是哪台机器。现在它和其他行读法一致：先是 endpoint 的标签，再是 Host 在哪里、怎么连。",
              "窗口所在的 Host 也能移出侧边栏。这一行原先把自身写死为“已显示”，也没有加入/移出开关，于是窗口正在用的 Host 能加进树里，却永远移不出去。现在面板里每一行都有自己的开关。配置里没有 display 段的目录中，当前 Host 仍然没有开关，因为那种情况下侧边栏本来就只列它，没什么可切换。",
              "树里的 Host 标题改用 Avenir Next Condensed。标题与引导线、Session 状态点和展开箭头共用一行，机器名一长，宽体字就会把它们挤到一边；窄体让名字与下面的项目名同族，也给这一行留出位置。中文名仍用系统字体，字号小半点。",
              "去掉 Host 标题前面的图标。它重复了名字的首字母和一个连接点，而这两件事名字与行尾状态都已经说了；去掉之后名字与分节标签对齐，符合 Host 标题应有的位置。标题现在就是一条带名字的线。",
              "侧边栏的空状态改用 Avenir Next：说明某一段为什么是空的、筛选隐藏了多少个 Workspace、以及各自的出路。这些文案与旁边的标题一样是读一次的字，而不是像下面的行那样扫过去。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0，未新增或改动方法，本版本不迁移任何状态。Host、CLI、Web、iOS 与 Relay 的行为均未改动；改动限于 Desktop app 的侧边栏。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.38.1",
        dateISO: "2026-11-13",
        date: "2026 年 11 月 13 日",
        title: "最后两处系统界面也由 Warren 自己绘制。",
        summary:
          "这是 Desktop 的修补版本：把最后两处仍交给系统的界面收回来，并让发布前的检查真正跑到 Desktop app 自己的测试。挂载磁盘映像时的安装询问、对话回答上的“更多”菜单，现在都由 Warren 用自己的字体绘制，不再是系统弹窗和系统菜单；内嵌编辑器的文件树收窄脚本改为最后安装，装在工作台完成布局之后；scripts/verify.sh 现在还会在仓库根目录运行 swift test 与 onboarding 的测试，0.38.0 里那个过期未发现的 app 测试因此修好。JSON 控制协议仍为 4.0，Desktop 之外没有任何变化，本版本不迁移任何状态。",
        sections: [
          {
            title: "调整",
            items: [
              "磁盘映像的安装询问改用 Warren 自己的对话框。挂载 Warren 磁盘映像时原先弹系统警告，用的是系统字体；现在改用其他确认操作共用的那一个对话框和同一个页脚，于是安装 Warren 的那个版本用自己的语气问出自己的问题。安装旧版本仍被当作破坏性操作，确认按钮写 Install Older Version；询问会留在 app 里等窗口能显示时再显示，窗口还在挂载时提出的询问不会丢失。更新的挂载会替换尚未回答的询问，并把旧的那个按取消处理，被关掉之后映像仍然可用。",
              "对话回答上的“更多”菜单改用 Warren 自己的菜单。回答旁的省略号原是窗口里唯一用系统菜单绘制的列表；现在改用与其他菜单相同的上下文菜单，仍是 Copy Markdown 与 Retry Turn 两项，并保留 More 提示与给辅助技术的按钮角色。",
            ],
          },
          {
            title: "修正",
            items: [
              "内嵌编辑器的文件树收窄脚本改为最后安装，注入时机为文档末尾。它只有在工作台完成布局之后才会起作用，所以现在排在于画底色、重排工作台的脚本之后，而不是夹在它们中间；它的测试也改为检查顺序、注入时机与注入的源码，不再只数脚本个数。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "scripts/verify.sh 现在还会运行 app target 自己的测试（仓库根目录的 swift test）与 onboarding 的测试，与各 package 测试、Relay 与 Headless 的竞态测试、非可视的界面探针一起构成发布门禁。0.38.0 因为检查没跑到这些测试，带着一个过期测试发了出去；该测试在本次修复。",
              "JSON 控制协议仍为 4.0，未新增或改动方法，本版本不迁移任何状态。Host、CLI、Web 与 iOS 的行为均未改动；改动限于 Desktop app 与发布脚本。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.38.0",
        dateISO: "2026-11-13",
        date: "2026 年 11 月 13 日",
        title: "三端一套字体，浮起来的东西共用一个气泡。",
        summary:
          "Desktop、iOS 与 Web 共用一套字体，浮在窗口上的东西也统一由 Warren 自己画成一个气泡。只读一次的字（标题、名字、对话框、浮层行、设置页、空状态、浮层提示）改用 Avenir Next，分支名改用其窄体，旁边的密集行仍用系统字体。浮层提示与悬停卡片不再交给系统，而由 Warren 绘制；确认操作走同一个对话框；右侧栏的标签共用一个外部编辑器按钮；Shell Session 的标签标出是否在运行、在跑什么，第二行标出位置。JSON 控制协议仍为 4.0，本版本不迁移任何状态。",
        sections: [
          {
            title: "调整",
            items: [
              "三端都把只读一次的字改用 Avenir Next：页面与屏幕标题、项目名、对话框标题、浮层行、设置页与分组标题、设置导航、空状态与浮层提示。字号比它替换的 SF 大半点，因为 Avenir 的下半部分更低。只有拉丁文字变化：Avenir Next 没有中日韩字形，中文名仍用系统字体与其回退；iOS 上的每个字号都用 relativeTo: 设置，动态字体仍可缩放。",
              "凡是要写出分支名的地方都改用 Avenir Next Condensed Medium：侧边栏、Inspector 的分支条与分支卡、iOS 的 Changes 页、Web 的 Git 面板。字形移进了 WarrenTypography，app target 的视图也能像侧边栏一样设置分支名。",
              "其余角色也改成命名 token，不再在每个调用点重写字号。密集行仍用系统字体，但其中各项改用具名 token，并新增 count 表示单独画出的数字：Inspector 的分节计数与侧边栏的标签计数原本是同一角色的三种字号，count 用等宽数字设置它，数字变化时旁边的字不会跟着动。+12 -3 这类和仍用等宽，因为它们的数字要在行间排成一列。",
              "浮层提示统一用一个气泡绘制。Desktop 上剩余的 AppKit .help 提示都改用 warrenTooltip，于是所有提示共用同一个 Avenir Next 气泡、同样的悬停时长与换行，长提示在 320 点处折行，不会跑出窗口。Web 上原先的原生 title 提示换成一页一个代理气泡：第一个等 450ms，有气泡在显示或刚隐去 300ms 内则立即显示，60ms 的宽限让它能在相邻控件间滑过去，点击、按键或滚动即关闭；下方没位置时翻到控件上方，始终距视口边缘 8 点，触控输入不显示提示，开启减少动态效果时取消滑动。由于画出的气泡对辅助技术隐藏，提示同时补充控件名称的，该文本现在也作为控件的描述。",
              "Session 的悬停统一成一张详情卡：Shell 行、Agent 行与窗格标题都用同一张卡、同样的无从时长与位置，每个值用各自该用的字体。列表行的提示也不再尾随指针：每次都要等满一秒，且不在行间滑动。",
              "所有确认都走同一个对话框：Task、Workspace、项目与 Host 的删除以及用量重置现在共用同一个确认对话框和同一个页脚；字段标签用 Avenir Next Medium 12，输入框默认用比例字体（里面多半是名字），类代码的字段显式改成等宽。",
              "更新卡片改用浮层 token 绘制，并且每行只说一件事：脚注说 Session 会继续运行，重启较慢时说明仍在重启，不再重复上面的进度。更新小标签改用 Avenir Next，字距只留给 BUILD 大写。",
              "设置导航每一项都有自己的图标，导航本身就能说明会去哪里，不必全靠文字。",
              "右侧栏的 Changes、History、Files 与 Editor 标签改用 Avenir Next，未选中 medium、选中 demibold，每个标签预留选中时的宽度，切换时不会顶动旁边的标签。外部编辑器的分体按钮改成一个按钮，用编辑器自己的应用图标绘制；切换编辑器移到它的右键菜单，菜单里也能进入 Manage Editors。",
              "Shell Session 在标签上报状态：一个圆点说明在运行还是失败，标签带上正在运行的命令，不必打开窗格就知道情况。侧边栏的第二行放得下时显示完整命令，在某个目录里做事时显示路径末尾。",
              "空舞台更安静：标题与正文改用 Avenir Next，图块缩到 40 点，字形更轻、描边更淡。没有 Session 的工作树会直接说明这一点，不再只留一块空舞台；iPhone 上没有 Session 的 Workspace 也会说清空状态是什么、怎样开始，用词与 Desktop 一致。",
            ],
          },
          {
            title: "修正",
            items: [
              "侧边栏行尾溢出渐变由 14 点收窄到 10 点：14 点仍会吃掉大半个词，10 点约一个字，足够说明这一行还没结束。",
              "Session 行的年龄列按实际画出的年龄取宽，活动行也能画到行的边缘。原先每一行都预留标题那 30 点的年龄列，标题没有年龄时活动行就提前 30 点结束，那条空带看起来像宽了三倍的渐变。",
              "单一窗格的小药丸到标题就结束，指针移上去才显示控件，不再在自己的名字旁边留一段空白。",
              "侧边栏标题只写 Host 的名字，不再带上地址：第二行不再回落到端点的 ip:port，而是显示 This Mac 或 Remote，再按情况给出比名字更有信息的端点标签或按语气显示的连接状态，地址移到悬停卡片里。",
              "内嵌编辑器的文件树以最小宽度打开，树从还能放下文件名的地方开始，剩下的宽度留给编辑器。",
              "点过 Session 行之后卡片保持关闭：指针停在某个 Session 上时，点击、按键或滚动都会收起卡片，并一直保持到指针离开。",
              "Web 设置页的搜索文字不再压到图标上：通用的设置规则覆盖了搜索框自己的规则，导致文字用了等宽字体和本属于其它控件的内边距，占位文字跑到图标下面。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0，未新增或改动方法，本版本不迁移任何状态。Host、CLI 与 Relay 均未改动；改动限于设计系统的文字 token 与读取它们的 Desktop、iOS、Web 视图，以及让该平台编译通过的两处 iOS 专属修复。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.37.0",
        dateISO: "2026-11-13",
        date: "2026 年 11 月 13 日",
        title: "窗口不止一种字体，每种字体各管一类字。",
        summary:
          "仅涉及 Desktop 的版本：窗口不再只有一种字体。只读一次的字（项目名、设置页、空状态、菜单分组标题、浮层提示）改用 Avenir Next；分支名改用其窄体；Projects / Tasks 标签改用 Seravek；密集行里需要扫读的文字仍用系统字体。四层结构、行种类与 300 点宽度未变；JSON 控制协议仍为 4.0，本版本不迁移任何状态。",
        sections: [
          {
            title: "调整",
            items: [
              "树在有理由的地方引入第二种字体：Projects 与 Tasks 是人最先读的行，所以名字改用 Avenir Next Medium 14。只有拉丁文字变化：Avenir Next 没有中日韩字形，中文名仍用系统字体与其回退，不会走形。",
              "分支名改用 Avenir Next Condensed Medium 12.5：它属于项目名的同一家族，两者读起来是一块而不是一个标签加一条注脚；窄体比原先 11.5 的比例系统字体更大半点却更窄，长 ref 因此能多留几个字母。",
              "Session 标题改用 regular：原为 13.5 medium，一列 medium 标题比上方的项目名还重，而项目名才是人先读的一层，标题现在让位给它。13.5 与 11 的字号差依旧把标题与副行分开。",
              "Projects / Tasks 标签改用 Seravek 14，选中态 medium。Avenir 的几何大写在与小写混排的 \"Projects\" 里显得分开，Seravek 不会。用 regular 与 medium 而非 medium 与 bold：标签位于所有行之上，加粗会先于列表抢眼睛，而墨色与下划线已经标出选中项。计数沿用同一家族并用等宽数字，每个标签预留选中时的宽度，切换时不会顶动后一个。",
              "折叠计数行改用 Avenir Next 斜体：\"N idle worktrees\" 与 \"N inactive projects\" 是对被折叠行的说明，不是又一个名字，斜体就说明了这点，不必再换一档灰色。计数本身保持直立 medium 等宽数字，数字变化时旁边的字不会跟着晃。",
              "只读一次的标题改用 Avenir Next，字号比原来的 SF 大半点，因为它的下半部分更低：空状态的标题与正文、设置页标题、设置分组标题，以及设置导航里那些大写加字距的标签。菜单分组标题与二级页标题同样处理（12 medium 与 13.5 demi-bold），其下的行仍用系统字体：原生菜单的控制项用系统字体，标签则要与它们区分开。",
              "浮层提示的文字与悬停卡片的标签改用 Avenir Next medium（12.5 与 11.5）：它们只读一次就过，在这个字号下浮在窗口上的表面会让 regular 显得纤细，所以取同族的 medium，而不是更重的系统字体。",
            ],
          },
          {
            title: "修正",
            items: [
              "唯一一个空闲工作树改为画成行，不再折叠：\"1 idle worktree\" 为了省一行藏掉了一个名字，现在单个空闲工作树与活跃工作树一起画出；如果项目只有这一个没有 Session 的工作树，也会把它列出来，而不是让它的名字在树里消失。有两个以上才折叠。",
              "行尾溢出渐变由 24 点收窄到 14 点：在侧边栏边缘，24 点会吃掉大半个词，14 点约两个字，足够说明这一行还没结束。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0，未新增或改动方法，本版本不迁移任何状态。Host、CLI、Web 与 iOS 行为均未改动；改动限于设计系统的字体 token 与读取它们的 Desktop 视图。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.36.2",
        dateISO: "2026-11-12",
        date: "2026 年 11 月 12 日",
        title: "侧边栏的名字、分支名与间距，都按实测来。",
        summary:
          "仅涉及 Desktop 的补丁：侧边栏收尾，名字改用参考实现的做法，分支名保留能认出它的那一段，行与行之间的间距按实测墨迹推导而不是靠眼睛挑。四层结构、行种类与 300 点宽度未变；JSON 控制协议仍为 4.0，本版本不迁移任何状态。",
        sections: [
          {
            title: "调整",
            items: [
              "树里的名字回到窗口自己的字体：项目名 SF Pro medium 14，Session 标题 medium 13.5。圆体 SF、Optima 与板衬线都试过，在一列系统文字里都像外来字体，旁边还是回落到 PingFang 的中文名时尤其明显。",
              "分支名改为比例字 11.5 medium，并提亮一级：ref 不是逐字阅读的代码，而固定字宽的方块混在比例标签里，既像外来物，又吃掉约七分之一的行宽。",
              "宽度不够时按路径层级逐级缩写：`release/web/interaction-report-fields-long` 先变成 `r/web/…`，再变成 `r/w/…`；只有连最简形式都放不下时才从头部省略，叶子始终保留，也不自造字符。",
              "间距按墨迹推导：分支名到首个 Session 标题 14，Session 之间 17.5–19.5，块到下一个分支名 27–29.5，项目之间约 36，摘要行之后约 30。Session 行 46、项目行 32、工作树与折叠行 22。",
              "项目名在行内下移 4 点、分支名下移 3 点且与首个 Session 之间不留缝；inactive projects 行按组边界处理，因为它行内的头像堆比项目方块更靠上，所以取组间距再加 9 点。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0，未新增或改动方法，本版本不迁移任何状态。Host、CLI、Web 与 iOS 行为均未改动。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.36.1",
        dateISO: "2026-11-11",
        date: "2026 年 11 月 11 日",
        title: "侧边栏更安静，打包后的应用也能找到自己的资源。",
        summary:
          "仅涉及 Desktop 的补丁：重调侧边栏的字号、墨色与节奏，并修掉打包后的应用在读取自身资源时崩溃的问题。四层结构、行种类与 300 点宽度未变；JSON 控制协议仍为 4.0，Desktop 之外没有任何改动，本版本不迁移任何状态。",
        sections: [
          {
            title: "调整",
            items: [
              "侧边栏字号从六档收为四档：Session 标题 13.5、副行 12、元信息 11.5、数字 11。此前六档只跨三个点，12 与 11.5、11 与 10.5 在同一行里分辨不出来。",
              "墨色阶梯从五级收为四级。时间、计数、图标与副行原先落在 32% 墨色上，对比度 2.4:1，低于这类小字的可读门槛；它们上移一级，其余三级展开为 82 / 64 / 52，并按外观分别取值，使浅色纸面同样达标。",
              "重调节奏：Session 行 46、项目行 32、工作树行 22，折叠行与空闲行取其被折叠行的高度；间距为 0、2、8、16、28，当上一个项目以一行摘要结尾时，项目间距降为 10。",
              "Session 两行都收在同一列：时间固定在 30 点列内右对齐，副行同样预留该列；图标列由 18 收窄到 16，标题因此多出六个点的宽度。",
              "工作树的分支名改用 medium 字重：它作为一块内容的标题，用字重压过上一行的活动说明，而不必借用更亮的墨色。",
            ],
          },
          {
            title: "修复",
            items: [
              "修掉打包后的应用读取自身资源时的崩溃：`Bundle.module` 只在应用包旁与构建机的绝对路径下查找，换一台 Mac 之后，一打开设置里的图标选择器就会 `fatalError`。现在改为在应用、`swift run` 与测试三种布局中查找，找不到时返回 nil 而不是崩溃。",
              "折叠行改用它所折叠的行的高度：以“N idle worktrees”结尾的项目不再以一条比上面每行都矮两点的条子收尾。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0，未新增或改动方法，本版本不迁移任何状态。Host、CLI、Web 与 iOS 行为均未改动。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.36.0",
        dateISO: "2026-11-10",
        date: "2026 年 11 月 10 日",
        title: "Warren 收尾表面整理，更新状态只说一种话。",
        summary:
          "仅涉及 Desktop 的版本：更新卡片围绕等待本身重画，页头胶囊与侧栏底部用同一种方式表达更新失败，Inspector、对话面板与 Lead 面板回到窗口已有的字号阶梯与网格。JSON 控制协议仍为 4.0，Desktop 外观之外没有任何行为改动，本版本不迁移任何状态。",
        sections: [
          {
            title: "调整",
            items: [
              "更新卡片围绕等待本身重画：应用自己的图标、标题下方的版本、在轨道上扫过的一段 3pt 进度（更新器不报告字节，所以从不显示具体百分比，开启“减弱动态效果”时停在原地）以及一行说明 Session 仍在运行的脚注。卡片改用弹出层的抬升档、宽度固定 340 点，不再自带阴影半径。",
              "更新标记只说一种话：失败在页头胶囊与侧栏底部都是感叹号，底部不再画循环刷新箭头；胶囊在所有状态下共用 11pt medium 标签与同一个图标槽位，不再在失败时降到 12pt light 且没有图标，文案改为“Update failed”。",
              "菜单分组标题改为 12pt 句式大小写，去掉 11pt 的字距大写：启动命令栏、审批托盘、通知弹层、Hosts 面板与 SSH 主机列表都用同一种写法。",
              "窗口里仍自带字号的地方改用共享 token：通知提示的 12.5/11.5 标题与正文，审批托盘的 13/11.5/12 标题、页头元信息与操作。`WarrenTypography` 新增 `footnote`（卡片收尾的一行）与 `statusChip`（仍是控件的状态标签）。",
              "审查截图库覆盖不到的三处表面：Inspector 的八处文字透明度改为实色层级，状态字母增大到 11pt 并占 13 点列宽，“Read-only”改用脚注 token；Inspector、对话面板与 Lead 面板上离开网格的内边距（5、7、9、11、22、34）与两个 5/6 点圆角回到尺度，Lead 面板的按键提示改用 `monoSmall`。",
            ],
          },
          {
            title: "修复",
            items: [
              "Lead 面板禁用的主要按钮改为描边控件，而不再是一块灰底灰字：保留描边、去掉填充，标签提升一级，与对话框禁用的确认按钮一致。",
              "让截图库能拍到原本拍不到的表面：Lead 面板挂进它们实际所在的对话坞，审批托盘挂到菜单层用来限制高度的菜单表面上，Inspector 的渲染在缓存前先画窗格底色，因为透明截图会读成白页；UI 截图等待满 1 秒，让延迟出现的更新卡片进入画面。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0，未新增或改动方法，本版本不迁移任何状态。Host、CLI、Web 与 iOS 行为均未改动，改动仅限 Desktop 外观与用于判断外观的渲染测试。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.35.0",
        dateISO: "2026-11-09",
        date: "2026 年 11 月 9 日",
        title: "Warren 可从任意位置访问 Host，并统一整套外观。",
        summary:
          "次版本：手机与浏览器可经无状态、端到端加密的 relay 访问 Host，无需账号、端口或证书；分享链接也可在浏览器里打开同一个 Host；一台设备如何访问这台 Mac，集中在一个 Access 页回答；Desktop 统一整套外观：由三种颜色派生的调色板、一套间距网格、一套行结构、一套浮层语言，以及绘制在 Warren 自身表面上的设置窗口。JSON 控制协议仍为 4.0，未新增或改动方法，本版本不迁移任何状态。",
        sections: [
          {
            title: "新增",
            items: [
              "用 `warren remote status|enable|disable|share|rotate` 从任意位置访问 Host：无状态 relay 只看到密文，默认用官方 relay，也可自建，设备授权仍留在 Host 上。分享链接携带十分钟邀请，轮换连接码会吊销所有已远程配对的设备；`remote.status`、`remote.*` 方法与 `status.remote` 报告 relay、其来源与已配对设备数。",
              "在浏览器里打开同一个 Host：分享链接同时给出 Web 链接，页面经 relay 建立端到端加密会话，把该浏览器配对为独立客户端并记住 Host，连接码与令牌都不经过服务器。",
              "扫描或粘贴分享链接即可配对手机；iOS 将连接码保存在 Keychain 中，该 Host 显示为一条加密路径加一个 relay 选择器。",
              "在设置里查看与控制远程访问：是否开启、使用哪个 relay、已配对设备数、开关、十分钟有效的 Create Link 二维码，以及 Rotate Code。",
              "把 Relay、局域网配对、公开访问与远程访问合并为一个 Access 页，按从任意位置到本网络的顺序排列，原分区链接仍会落到此处。",
            ],
          },
          {
            title: "调整",
            items: [
              "派生调色板：主题只给出底色、墨色与凹面三种颜色及状态与身份色相，所有表面与墨色由混合得出，文字层级改为实色台阶，而非同一种墨色的透明度。",
              "外观统一到一套网格：除 1pt 细线外都用偶数点，圆角相差一级；Desktop 里离开网格的数值会让测试失败。",
              "行的各部位只定义一次，仅悬停出现的“+”保住自己的槽位，不会重新测量并截断名称；工作树的折叠箭头与分组行共用一列。",
              "所有浮层读作同一族：菜单、弹出层、提示、悬停卡片与折叠栏共用一种色调与一层高度；右键菜单改为窗内绘制；按键画成按键；所有对话框共用同一页脚，确认标签不会换行，没有正文的确认框也不再为正文预留内边距。",
              "调整设置密度：打开时停在外观页并显示应用版本；行高提高到 56 点、标签与提示为 16/14；表单加宽到 1040，Usage 到 1240；段落限制在 560 点阅读宽度；设置窗口从顶边绘制一整个表面，不再顶着系统的灰色。",
              "对话框与菜单沿用浮层语言：快捷键是一段暗色文字，分隔线止于行边距，调色板从七种灰降到三种，命令面板在结果结束时结束，而不是停在滚动上限。",
              "禁用的主要或危险操作显示为安静的描边控件，而不再是 42% 不透明的同色实心块。",
              "拆分组的堆叠图标间距从 5 改为 10，三人组的每个标记都能看清。",
              "Web 客户端统一为一个入口：Desktop Workbench 的侧栏与页头、推送单个会话的手机 Inbox、以 Host 结果句作为第二行、折叠非活动项目，以及更清晰的会话字面并标明目标会话。",
              "设置与 CLI 表格中把构建自带的 relay 称为“官方 relay”，只有自建 relay 才打印地址；分享面板改由二维码与复制按钮传递链接。",
              "远程访问关闭时拒绝分享，不再发出一条连不上的链接；接受 relay 注册密钥，使需要注册的 relay 也能登记本 Host。",
            ],
          },
          {
            title: "修复",
            items: [
              "浏览器 socket 断开期间切换会话不再丢失：Web 客户端保留意图、请求重连，并在下一次 welcome 后的名册上重放，而不是直接回答会话切换不可用。",
              "在全屏程序运行且关闭换行时收窄终端后仍可恢复：改用 Ghostty v1.4.0 构建，经 ghostline v1.6.1 与 GhosttyKit v1.1.0。",
              "匿名公开访客使用自己的 `scope-public`，不再被授予所有者作用域；每个请求都经过统一的授权入口。访客保留与已配对设备相同的权限，但不能修改 Host 设置。",
              "点击开关后设置页会显示 Host 的远程访问状态：页面所有取值都来自用于重建页面的键，值无法绕过重建进入页面。",
              "绑定代理时会越过解释器找到启动会话的那个 agent，agent 运行的探测脚本不再把会话的 provider、transcript 与图标改绑。",
              "AI 标题只使用一种语言并按提示词限制长度：最多 30 个拉丁字符或 16 个中日韩字符，动词使用请求本身的语言。",
              "自建 GitLab 主机改用 `WARREN_GITLAB_HOSTS` 配置，二进制里不再带有某个工作域名。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0：未新增或改动方法，状态 schema 不变，本版本不迁移任何状态。",
              "远程访问为端到端加密：relay 只看到密文，连接码与配对令牌留在 Host 与客户端的 Keychain 中。Bolthole 0.2.0 将每流窗口提高到 4 MiB、每会话窗口 64 MiB，两端都应升级到本版本。",
              "Public Web 链接只在已注册的 Server relay 下可用，不适用于 serverless 远程访问。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.34.1",
        dateISO: "2026-10-27",
        date: "2026 年 10 月 27 日",
        title: "Warren 让 shell 行以命令为主，并给侧栏一条右缘。",
        summary:
          "补丁版本：完善新版 Desktop 侧栏，普通 shell 行以正在或最后运行的命令为主，第二行说明运行位置与结果，所有行共用一条右缘，含 Session 的工作树排在前面，深色 Ember 侧栏中的分支名也有可读的墨色。JSON 控制协议仍为 4.0，本版本不迁移任何状态。",
        sections: [
          {
            title: "调整",
            items: [
              "普通 shell 的侧栏行以正在或最后运行的命令为主，未运行任何命令前显示所在目录。第二行说明相对工作树的运行位置，以及正在运行、完成、停止或因失败退出码；Tab 与窗格标题仍标明 shell 所在位置，用户自定义名称仍然优先。",
              "所有 Session 第二行在年龄列收束，使各行共用一条右缘；项目名放大半级；只有工作中、等待中或失败的 Session 使用明亮标题墨色。",
              "树采用四级间距：块内 0、单行摘要之间 2、块之间 10、项目与 Task 之间 20；含 Session 的工作树排在前面。",
              "分支行更靠近其 Session，使用更安静的 11pt 字面；长分支名淡出而不是截断前缀；每个折叠箭头占一列；项目行不再显示唯一的默认分支。",
              "仅在悬停时显示固定与 Task 链接；非活动行的头像改为纯色块；Task 以绘制的小旗开头。工作树全部属于 Task 的项目会说明并跳到 Tasks Tab。",
            ],
          },
          {
            title: "修复",
            items: [
              "深色侧栏的分支名使用专属墨色，使分支及其前缀在 Ember 上保持可读，而不是低于 3:1 对比度。",
              "把 pi 图标移出卡片。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0，本版本不迁移任何状态。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.34.0",
        dateISO: "2026-10-26",
        date: "2026 年 10 月 26 日",
        title: "Warren 按计划执行工作，并呈现 Lead 的 Crew。",
        summary:
          "次版本：Host 可按 cron 或一次性时间运行 Agent 提示与命令；停下的 Session 保留最后输出，可从 Tab 或一次性全部恢复；Lead Agent 的引用、决定、检查与 Crew 呈现在会话里；Desktop 侧栏分为 Projects 与 Tasks 两个 Tab，并采用新的间距与墨色层级；挂载的磁盘映像安装前会先询问。JSON 控制协议仍为 4.0，新增 `session.history`、`session.resume` 与 `schedule.*` 方法，本版本不迁移任何状态。",
        sections: [
          {
            title: "新增",
            items: [
              "用 `warren schedule create|list|view|remove|pause|resume|run|runs` 按 Host 本地时区的 cron 表达式或一次性时间运行 Agent 提示与命令；计划保存在 state 文件旁的 `schedules.json`，daemon 重启后继续触发。agent 动作启动一轮，并在 Agent 忙碌时挂起提示；command 动作在工作区里新建 shell Session。`--provider` 每次运行新建 Agent，`--when-busy` 与 `--keep N` 用来约束运行。",
              "保留停下的 Session：Host 记录结束原因，通过 `session.history` 保留最后输出，并以安静的 Tab 展示；Agent 提供 Resume，shell 在同一目录提供 Restart。停下横幅的 Resume All 先恢复当前 Session，再原地恢复其余。",
              "把 Lead Agent 的标记呈现为结构：`#agent` 引用变成内联 Session 胶囊，`#ask` 成为决定面板，`#accept` 成为检查清单，Crew 成为会话上的条带。LEAD 字样标记该 Session，只有未回答的请求点亮注意力圆点。",
              "侧栏分为 Projects 与 Tasks 两个 Tab，带各自计数、隐藏列表的等待圆点、添加动作与全部折叠动作。",
              "安装挂载的磁盘映像前先询问：窗口并列显示映像版本与已安装版本，说明更新、相同或更旧，并明确写出降级。",
            ],
          },
          {
            title: "调整",
            items: [
              "侧栏采用四级间距与五级墨色：Agent 行 44pt，普通 shell 占一行 28pt，分支标签 11.5pt，Task 与项目使用方块图标，分区标题为句首大写并带安静计数。",
              "组名按文字脚本各自取同一视觉字号，宽字符脚本低半级；tooltip 在打开时读取锚点，而不是每个滚动帧都跟踪。",
              "provider 权限停靠栏采用 Lead 面板的形状：注意力色只用于眉标的圆点，选项为行，只有一个填充的默认动作。",
              "网站首屏移除示例 Session 芯片。",
            ],
          },
          {
            title: "修复",
            items: [
              "在客户端解析 `warren project add PATH`，让 `.`、`..` 与 `~/repo` 指向用户所指的仓库。",
              "可从侧栏行打开停下的 Session，其标题使用安静墨色，恢复后的 Session 放回停下 Tab 的位置。",
              "Task 链接与工作树用安静徽标标记，Task 的长外部 ID 放进 tooltip，Agent 消息动作浮层不再挤动布局。",
              "provider 诊断显示为安静警告，composer 光标与占位符对齐，Lead 回复与 Tab 标题保持区分。",
              "在追加新 Session 的状态事务内拒绝第二个 resume 写入者，两个客户端无法把同一段对话恢复成两个运行中的 Session。",
              "不再在每个滚动帧重新测量窗口或重建侧栏行，侧栏滚动时暂停悬停处理。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0；Host 新增 `session.history`、`session.resume` 与 `schedule.*` 方法，Host 状态 schema 不变。本版本不迁移任何状态。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.33.0",
        dateISO: "2026-10-21",
        date: "2026 年 10 月 21 日",
        title: "Warren 按各家自己的方式停住一轮对话。",
        summary:
          "次版本：CLI 与 Desktop 都能用该 provider 认作「停止」的按键停住 Agent 正在跑的一轮；Host 重启后立即给出 roster，不再等待 Agent journal 打开；工作区分支只有自带提交且默认分支已包含时才计为已合并；产品影片、截图与官网展示当前 Desktop。JSON 控制协议仍为 4.0，本版本不迁移任何状态。",
        sections: [
          {
            title: "新增",
            items: [
              "用 `warren agent cancel AGENT_ID [--current] [--wait]` 从 CLI 停住 Agent 正在跑的一轮。Host 走 provider 自己的中断路径，终端 Agent 与协议驱动的 Agent 都以各自期待的方式停下，`--wait` 在该轮真正结束时才返回。",
            ],
          },
          {
            title: "修复",
            items: [
              "Host 重启后立即给出第一份 roster，不再因 Agent journal 打开而让所有客户端在冷启动时卡住约五秒。",
              "工作区分支只有自带提交、且默认分支确实包含它们时才显示为已合并。",
              "用 pi 与 Codex 各自认作的「停止」按键停住一轮，并让被 pi 标记为已停下的轮次真正结束，不再停留在工作中。",
              "`warren agent wait` 只盯正在跑的那一轮。",
            ],
          },
          {
            title: "变更",
            items: [
              "按当前 Desktop 重剪产品影片，运镜落在真实指针操作上：悬停树、切 Tab、从顶栏分屏、收起侧栏、切换 Host、Inspector 的改动、Agent 驱动的浏览器，以及同一个 Session 在浏览器与手机上。",
              "README 与官网改用同一 build 的截图。",
            ],
          },
          {
            title: "版本说明",
            items: [
              "JSON 控制协议仍为 4.0，本版本不迁移任何状态。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该归档适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.32.0",
        dateISO: "2026-10-20",
        date: "2026 年 10 月 20 日",
        title: "Warren 用磁盘映像安装。",
        summary:
          "次版本：Warren 提供拖入安装的磁盘映像，打开更新版本的映像即可完成安装并重启；Command+K 搜索面板按 Workbench 规范重绘；修复 iPhone 上 Host 可达性、配对与 Relay 回退，Desktop 在睡眠、网络切换或令牌刷新后恢复 SSH 与 Relay 连接。JSON 控制协议仍为 4.0，本版本不迁移任何状态。",
        sections: [
          {
            title: "新增",
            items: [
              "以磁盘映像下载 Warren。映像窗口显示把应用拖到哪里，以及如何在“隐私与安全性”中批准首次启动。每个版本仍保留 zip，供应用内更新使用。",
              "无需拖动或二次批准即可安装下载的磁盘映像。Warren 正在运行时，打开更新版本的 Warren 磁盘映像会前置 Warren，确认该应用由同一开发者签名，完成安装，推出磁盘映像并重启 Warren。",
            ],
          },
          {
            title: "调整",
            items: [
              "让 Command+K 搜索面板与 Workbench 其余部分一致：600 点的对话框表面、更大的搜索框、带每个 Session 在其 Tab 上所戴应用图标的菜单式行，以及同时列出范围过滤键的按键提示栏。",
            ],
          },
          {
            title: "修复",
            items: [
              "Settings 中的每个 Launch Commands 预设现在显示 + 菜单、Tab 和侧边栏所用的应用图标，而不是旧版裸标志。",
              "在 iPhone 上说明 Host 为何无法连接。断连超过宽限期后，Inbox 与 Session 标题会给出原因，例如“Mac is offline · last seen 3 minutes ago”；首次加载连不上时也直接说明，而不是显示占位行。",
              "当 Host 不再接受某设备时要求新的配对码。此前被移除的设备或重置的配对会一直重试，而应用只显示正在等待 Mac；现在 iPhone 与 Desktop 会停下并提示重新配对。",
              "弱网下 Relay 令牌刷新丢失回复时仍保持设备已配对。Relay 在 60 秒内接受同一刷新，而不是吊销设备。",
              "iPhone 离开 Host 所在网络时回退到 Relay，即使关闭了自动 LAN 切换也一样；当 LAN 地址重新可用时回到同一地址。编辑 Host 不再把它切换到 LAN 地址。",
              "通过 Relay 配对的 Host 以 Host 命名，不再叫“Warren Host”；第二个 Host 的配对码不会并入第一个 Host；重命名 Host 会保留所有已保存的凭据。",
              "在 iPhone 的 Hosts 列表中显示配对进度与失败，以及每个已保存的 Host 在当前网络上是否有响应或上次连接的时间。切换 Host 会立即显示新 Host。",
              "Desktop 在睡眠或网络切换后恢复 SSH Host。SSH 连接发送 keepalive，失效的隧道会被重建，侧边栏中连接失败的 Host 会自行重试。",
              "Desktop 的 Relay 连接在令牌刷新时保持，而不是重新连接。",
              "Mac 唤醒后立即把 Host 重连到 Relay，而不是等完剩余的退避时间。",
              "分屏面板调整大小时保持终端输出对齐。Desktop 只在 Host 报告 PTY 实际调整尺寸的那个输出位置改变终端网格，因此按旧宽度写入的文字不会画到新网格上，面板不再出现乱码行。",
            ],
          },
          {
            title: "发行说明",
            items: [
              "JSON 控制协议仍为 4.0，本版本不迁移任何状态。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该压缩包适合内部或临时测试，不适合公开发布。",
            ],
          },
        ],
      },
      {
        version: "0.31.0",
        dateISO: "2026-10-19",
        date: "2026 年 10 月 19 日",
        title: "Warren 在慢链路上更快回应 Agent。",
        summary:
          "次版本：去掉 Agent 路径上的固定等待，收到输入后以及回合进行中，transcript watcher 以 50ms 读取，PTY 提交在 TUI 回显且输出安静后立即继续，新增可选的 `output-ack-v1` 能力把在途终端输出限制在约一个往返。同时把等待中的 Agent 计数到 Dock 图标，并在 Warren 处于后台时发一条 macOS 通知。JSON 控制协议仍为 4.0，本版本不迁移任何状态。",
        sections: [
          {
            title: "新增",
            items: [
              "新增 `output-ack-v1`，限制在途终端输出。协商该能力的客户端用 `session.ack` 确认已收到的输出；Host 保持在途约一个往返加 200ms，超过就暂停读取，因此慢链路上按键回显或 Agent 事件不再堵在数秒排队输出之后。被压后超过一秒的读取方会跳过积压，就地收到一份新的终端状态，而不是断开连接重新锚定。",
              "在窗口外提醒有人 agent 在等待。Desktop 把当前 Host 等待中的 Session 计数到 Dock 图标；Warren 处于后台时，每个新请求发一条 macOS 通知；可以直接在通知里通过审批托盘放行或拒绝；无人等待时撤回通知。Settings > Notifications 为各项提供开关。",
            ],
          },
          {
            title: "调整",
            items: [
              "去掉 Agent 消息的固定等待。收到输入后以及回合进行中，transcript watcher 以 50ms 读取，空闲时回到 500ms；PTY 提交在 TUI 回显输入并安静后立即继续，仍以 300ms 为上限。Codex 的队列轮询保持空闲节奏。",
              "打开 iOS Agent Session 时不再订阅终端输出。Agent 视图直接订阅 Agent 流，不再背负它从不显示的 TUI 重绘；切换到终端时再附加终端流。未协商 `agent-streams-v1` 的 Host 保持原路径。",
              "让 Session 在所有客户端上同名。kind 提升逻辑移入 `SessionTitle`，iOS 用所属 Workspace 的路径解析，roster 携带 `resultSentence`，iOS Inbox 行因此像 Desktop 侧边栏一样说明已完成的 Agent 做了什么。iOS 上新建的 Agent Session 命名为 New Session。",
              "减少 resume、重连和切换 Session 时的 Relay 往返：即将过期的 access capability 在拨号前刷新，持有控制租约的 Session 先恢复，resume 探测上限随实测往返增长，iOS 把旧的 unsubscribe 与新的 subscribe 一起发送。",
              "Desktop 文案把 server 或 endpoint 统一称为 Host。",
            ],
          },
          {
            title: "修复",
            items: [
              "阻止慢 Relay 流卡住 Host socket。每条流各自排空有界入站队列；投递失败只关闭该流，不再让所有客户端重连；连接器在机器从睡眠唤醒后立即探测 Relay。",
              "关闭输出流控与 Relay 流中的竞态：入队前先记录输出已发送；被压后的读取方在跳过积压前允许 1 秒加两个往返；积压跳过让位于已在途的 subscribe；原子地检查并清除终端附加；把 Relay 的 CLOSE 排到未投递的 body 帧之后。",
              "在 Agent 视图中打开 Session 后，iOS 终端仍然可达。",
              "向上超出锚点的面板保持在窗口内。",
            ],
          },
          {
            title: "发行说明",
            items: [
              "JSON 控制协议仍为 4.0，本版本不迁移任何状态。新增可选的 `output-ack-v1` 能力；未协商的客户端行为不变。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该压缩包适合内部或临时测试，不适合公开发布。",
            ],
          },
        ],
      },
      {
        version: "0.30.0",
        dateISO: "2026-10-19",
        date: "2026 年 10 月 19 日",
        title: "Warren 重建 Desktop 工作台。",
        summary:
          "大版本：围绕 Session 的真实状态重建 Desktop 工作台（侧边栏、顶栏、菜单、对话面板，以及独立的 Settings 窗口），并展示 shell 自身的提示符状态、agent 自己生成的对话名，以及每个运行中子 agent 的独立行。Terminal Group 被移除，每个 Session 都归属一个 Workspace。JSON 控制协议仍为 4.0，本版本不迁移任何状态。",
        sections: [
          {
            title: "新增",
            items: [
              "让 Host 在 `~/.warren/settings.json` 中按 provider 记录 ACP server 命令（`acpCommands`）。未显式指定命令创建的 Chat Session 现在会使用该配置，因此 Desktop、Web、iOS 和 `warren agent create --agent-handler acp` 都可以把聊天交给携带该 provider 凭据的 ACP server，而不是 `PATH` 上解析到的内置适配器。请求中显式的 `command` 仍然优先，条目为空则保留内置适配器。",
              "让每个 Session 行都保持两行。行高不再随回合开始和结束而变化：每一行都显示 Session 正在做什么、上一次做了什么以及多久以前。休息态那一行比工作态低一档颜色，工作中的 Agent 那一行有缓慢高亮（“减弱动态效果”会去掉），末尾用渐隐代替截断省略号，标题行还有一个芯片统计 Session 正在运行的子 agent 数量并就地展开它们的行。",
              "从 shell 自身读取提示符状态。shell 集成（zsh 与 fish）中带有 OSC 133 标记时，shell 行的标题显示它所在的位置，而不是重复它的命令；第二行显示正在运行什么、上一次运行了什么，以及该命令未被中断且以非零退出时的退出码。状态来自 ghostline v1.5.0 的 `SessionMetadata.Shell`；没有标记的 shell 保持原有的前台进程行。启动 agent CLI 的命令会让 Session 重新变成 Agent。",
              "重建对话面板。回答占据阅读栏，不带气泡；用户消息是右对齐气泡，超过八行折叠；一行承载本回合的工作并可展开为具体步骤；thinking 折叠成自己的一行；变更文件在 inspector 的 Changes 标签页中打开；composer 上放附件、权限模式、上下文数值和模型，旁边的发送键在 agent 工作时变成停止键。决策、计划和排队 prompt 叠放在 composer 上，决策是面板中唯一使用强调色的元素。",
              "展示子 agent 正在做什么。Warren 现在跟踪 Claude 和 Codex 写入的子会话 transcript，把每个事件挂到子 agent 的稳定标识（`subagentId`）上，并用 `parentCallId` 关联发起调用的位置。Session 为每个子 agent 显示一行及其正在运行的命令，子 agent 的活动不会改变父 Session 的状态、attention 或回合。",
              "用 agent CLI 为自己对话生成的名字作为 Session 标题。Codex、Claude Code、OpenCode 和 Qoder 都会给正在运行的对话命名，Warren 现在直接读取这些名字，不必为同一次交互再花一次模型调用。用户设置的名字仍然优先，Host 生成的名字会被 agent 自己的名字替换。子 agent 的对话永不使用。",
            ],
          },
          {
            title: "调整",
            items: [
              "打磨 Web 客户端的界面。侧边栏和标签条用七段非线性 alpha 渐变软化滚动边缘；结构性分隔在 Retina 上是真正的一像素细线；紧凑控件用采样过的弹簧按压；键盘焦点同时画焦点环和柔和的强调色光晕。侧边栏列表和两条标签条各是一个 Tab 停靠点，用方向键、Home/End 和 PageUp/PageDown 在其中移动。",
              "按可用宽度缩短每一行报告的内容：路径只保留最后一段，`--flag value` 要么变成它命名的对象要么直接去掉，复合命令只保留第一条命令，生成的标题按显示宽度截断（约 30 个拉丁字符或 16 个中日韩字符）并以动词开头。用户设置的标题和 agent 为自己对话生成的名字永不改写。",
              "统一侧边栏的时间格式与计数用语。时间显示为 `now / 5m / 2h / 3d / 2w` 之后是日期；时长显示为 `18s / 3m / 1h`；一回合的计数按编辑、Git 写入、命令、拉取、搜索、读取排序，未知工具合并为一条 `Used n tools`。",
              "把 Host 自己的标题请求保留为所有 agent 的后备。会为自己对话命名的 agent 先获得 30 秒宽限期，之后到达的名字在接下来一分钟内仍会替换 Host 的标题；从不为自己对话命名的 agent 则照常走配置的 LLM 请求。Settings 中的开关现在如其名，是一个后备开关。",
              "让每个 Session 只有一个名字。顶栏、侧边栏行、分屏面板标题栏、标签和窗口标题现在都解析同一个 `SessionTitle`：用户的名字优先，其次是 Agent 自己或生成的名字，再次是 kind 名字，再次是自定义命令的摘要，最后是 shell 的位置。shell 正在运行的命令与标题并排显示，而不是嵌在标题里。",
              "去掉 shell 行第二行的动词。现在只显示命令，使用等宽字体，并由顶栏使用的同一个 `CommandSummary` 缩短。",
              "让休息中的 shell 行折叠为一行。最后一条命令结束十分钟后（或从未运行则立即）shell 行降为 30pt 高的一行，运行命令会让第二行立即恢复。失败的命令保持两行，直到该 Session 被查看过一次。",
              "让分组的添加控件常驻在它的标题中。Projects 和 Tasks 始终在折叠箭头左侧显示小的灰色 `+`，不再悬停才显示。",
              "让选中底板在顶栏标签之间滑动。标签的选中态是侧边栏的填充色加一像素描边，底板在共享的 `WarrenMotion.selection` 弹簧上滑动到新选中的标签，而不是原地淡入。标签轨道不再包在外层胶囊里。",
              "把阻塞式对话框统一到同一个容器。`WarrenDialog` 现在负责底色、内边距、标题区和 S/M/L 宽度（400 / 480 / 720），重命名提示、消息对话框，以及 Task、Workspace、Project 的删除确认都画在它内部。",
              "让设置在独立窗口中显示。⌘, 打开一个 860×620 的窗口（最小 720×480，记忆位置），可以与被修改的终端并排，主窗口保持可用。导航宽 220pt，使用单色 SF Symbols；设置行高 44pt；Settings 的调色板全部取自共享 token，不再与 App 其余部分脱节。",
              "让休息中的 Agent 行显示 Host 的结果句。回合结束时 Host 向标题接口请求一句描述本回合做了什么的过去式句子（`Fixed the resize race, added 3 tests`），休息行因此显示发生了什么，而不是 `Edited 2 files`；未配置接口或请求失败时，行仍显示计数。",
              "让 Settings 使用共享代码芯片和真正的启动脚本编辑器。`$1`、`$2` 和 `WARREN_*` 画成一个等宽代码芯片并在旁标注，项目的启动脚本显示第一行（附 `+N lines`）和一个 Edit… 按钮，打开承载完整脚本的 L 对话框。",
              "合并 Launch Commands 列表。每个预设一行，携带顺序、可见性和第二行等宽命令；点击该行在其下方打开命令编辑器。",
              "把编辑器选择放进 Settings 的编辑器列表。每行带与单项选择菜单相同的白色对勾列，点击行即为设为 Open in Editor；选中的颜色卡片画与聚焦输入框相同的白色圆环。",
              "允许把一行 Launch Command 拖到另一行上重新排序，拖动时抬起该行；持有键盘焦点的行也响应 ⌥↑ / ⌥↓。",
              "给 Relay 连接行加上开关。注册 Host 后保持注册状态，开关只启停隧道，暂停 Relay 不再需要重置注册。",
              "把 New workspace、New Task、worktree 导入器、Superset 导入器和启动脚本编辑器都画在共享的 `WarrenDialog` 中，让每个阻塞流程共用同一底色、同一内边距尺度和键帽按钮。",
              "让 AI Titles 页使用共享的校验表单。字段保持为页面本地草稿，主按钮 Save & Test 保存并带 spinner 检查接口，Test 按钮（无草稿时禁用）只检查不保存，结果显示在按钮旁。",
              "把 Relay 邀请和局域网配对 PIN 与倒计时条并排显示。邀请的二维码不再打开弹层，两行都在文字下方用细条显示剩余窗口时间。",
              "重做 Terminal 页的预览。字体预览保持固定 132pt 高度，面板标题模板在自身下方以 ↳ 开头渲染结果，占位符芯片只显示占位符（说明作为 tooltip），九个全部能放进两行。",
              "Usage 范围改用 App 自己的分段控件，不再借用系统控件和平台强调色。",
              "按轨道可用空间决定 Tab 宽度。标签少时宽 200pt，随数量增加均匀收窄至 96pt 下限；超过下限后轨道在两侧边缘渐隐下滚动，并用 `⌄ N` 控件列出所有标签。",
              "把 Public Access 的状态放进标题行：一个圆点、它提供的地址（或未发布），以及尾部的开关。",
            ],
          },
          {
            title: "修复",
            items: [
              "阻止侧边栏在 shell 行悬停卡片下跳动。悬停卡片（shell 行的和顶栏标题的）现在不再画在菜单层捕获点击的遮罩上，也永不接收指针；shell 行的折叠与展开会带动下方各行动画，而不是只动自己。",
              "给界面的状态变化补上动效。菜单和悬停卡片淡入淡出；Session 打开或关闭、Workspace 折叠进空闲行时侧边栏各行移动；悬停才出现的控件淡入；solo 胶囊长成 shell 的运行命令；Hosts 标题交叉淡变为计数。",
              "在 Session 的活动行变化时保留它的 pane 排布。更新该行的投影副本此前手工重建了每个关系，丢下了 pane 分组，因此一个 Agent 步骤可能抹掉 Host 的分屏排布，直到下一次 roster 快照。",
              "路由投递队列填满时不再截断公共响应。路由缓冲现按字节、以发送方的整个窗口为上限；每条路由的投递 goroutine 按序把帧交给消费者，因此交接缓冲写满也不会阻塞隧道或丢帧。",
              "即使 agent CLI 从未运行、配置目录还不存在，也安装托管的 agent hooks。此前安装器只创建 Warren 自己的 hook 脚本目录，然后把 `hooks.json` 写进 agent 的配置目录，因而报 `no such file or directory`；daemon 记录警告并在没有 hook 的情况下继续运行。Codex、Claude Code 和 Qoder 都受影响，而因为每台开发机都已有这些目录，故障一直不可见。",
              "不再把 OpenCode Session 绑定到 OpenCode 为委派工作而创建的会话上。每个子 agent 任务都在自己的子会话中运行，而 Warren 把最新的 `session.created` 当作终端所在的对话，于是子 agent 把绑定指向了 agent 的内部工作，投影对话、活动覆盖层和 Session 标题都跟着子会话走。bind 插件现在忽略子会话（`parentID`），发现只提供根对话，已经指向子会话的绑定会被修复到拥有它的对话，而不是丢弃。",
            ],
          },
          {
            title: "移除",
            items: [
              "移除 Terminal Groups，即 Host 为独立 shell Session 持有的容器（默认 `Inbox`）。现在每个 Session 都归属一个 Workspace。`terminal-group.*` 方法被移除，roster 和 `roster.delta` 不再携带 `terminalGroups`，Session 与 Pane Group 记录去掉 `terminalGroup` 和 `scope`。`session.create` 要求 `workspace` 且没有默认分组回退；`session.move`、`pane-group.create` 和 `browser.session.create`/`list` 只接受 `workspace`。CLI 移除 `warren terminal-group` 资源及所有 `--group` 标志，`warren session create` 要求 Workspace。Web 客户端、搜索（`g:` 与 `group:` 前缀）和文档移除分组表面，唯一命令是打开 Terminal Group 中 shell 的 Raycast 扩展也被移除。[RFC 0003](docs/rfc/0003-terminal-groups.md) 标记为已撤回。",
            ],
          },
          {
            title: "发行说明",
            items: [
              "JSON 控制协议仍为 4.0，本版本不迁移任何状态。",
              "Terminal Group 被移除，对客户端和脚本是破坏性变更：`session.create` 要求 `workspace`，`terminal-group.*` 方法和所有 `--group` 标志被移除，roster 不再携带 `terminalGroups`。客户端和脚本需升级到本版本。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该压缩包适合内部或临时测试，不适合公开发布。",
            ],
          },
        ],
      },
      {
        version: "0.25.0",
        dateISO: "2026-10-12",
        date: "2026 年 10 月 12 日",
        title: "Warren 加入可选的半透明窗口。",
        summary:
          "次版本：Desktop 新增可选的半透明窗口材质，窗口本身在桌面上覆一层 Ember 底色；开启时 Conversation 的待办事项叠放在 composer 上。JSON 控制协议仍为 4.0，本版本不迁移任何状态。",
        sections: [
          {
            title: "新增",
            items: [
              "在 Settings > Appearance 下新增可选的“半透明窗口”开关，默认关闭。开启后主窗口本身成为材质：窗口背后模糊，根部只覆一层半透明 Ember 背景。各区域（侧边栏、顶栏、标签、预设栏、面板、inspector、对话时间线、设置）不再自绘底色，浮起表面（composer、卡片、输入框）用同一 Ember 色调加重，浮动表面再加一层窗口内模糊。终端不绘制默认背景，因此底色透出，OSC 11 仍如实报告屏幕内容。",
              "开启该偏好时，Conversation 的待办事项叠放在 composer 上：可关闭的问题横幅、决策区，以及一块承载计划与排队消息的浮起面板，排队消息可以取回 composer 编辑或丢弃。记录在该叠层下方滚动，已发送的消息可以取回 composer 编辑重发，长消息超过八行折叠，空 Conversation 会标出将要在哪个 workspace 工作。",
            ],
          },
          {
            title: "调整",
            items: [
              "把该设置命名为“半透明窗口”，并让它带出的排布跟随偏好而非窗口材质，因此“降低透明度”只把窗口恢复为不透明，不会撤销布局。关闭时行为不变。",
            ],
          },
          {
            title: "修复",
            items: [
              "在新 Agent 的 hook 上报的 transcript 文件还不存在时就绑定它。Claude 只在收到第一条 prompt 时才创建 JSONL，因此新 Session 此前没有时间线，TUI 已经可用，客户端却一直显示为启动中；现在只要 SessionStart 绑定所指的对话正是该 Session 启动时所用的对话且尚无其他绑定，Host 就信任该路径，watcher 会重试缺失的文件。切换到另一个对话仍会等待其文件出现。",
              "配对 Claude 的队列行，不再把已投递的 prompt 重新显示为排队。Claude 在投递排队 prompt 时写入 `queued_command` 附件，位置在其 dequeue/remove 行之后；此前它被投影成一条永不清除的入队，空闲对话因此显示排队消息。队列行不带条目 ID，解析器现为每条入队编号，并把 dequeue 与 remove 解析到该 queueId。",
              "worktree 行的标题只在行处于活动状态时提升为项目前景色。",
            ],
          },
          {
            title: "发行说明",
            items: [
              "JSON 控制协议仍为 4.0，本版本不迁移任何状态。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该压缩包适合内部或临时测试，不适合公开发布。",
            ],
          },
        ],
      },
      {
        version: "0.24.0",
        dateISO: "2026-10-08",
        date: "2026 年 10 月 8 日",
        title: "Warren 重绘 Inspector 的 diff。",
        summary:
          "次版本：Desktop Inspector 的 diff 改用单个文本视图重绘，大 diff 一次完成布局，不再逐行绘制；分支卡片也更紧凑。JSON 控制协议仍为 4.0，本版本不迁移任何状态。",
        sections: [
          {
            title: "调整",
            items: [
              "收紧 Inspector 的分支卡片：upstream 与相对主线的位置并为分支名下一行安静的元信息，pull request 行缩为单行，卡片与标题栏中的 SF 分叉箭头换成手绘分支图标。",
            ],
          },
          {
            title: "修复",
            items: [
              "Inspector 的 diff 改用单个文本视图、固定行高绘制。水平滚动区内的 SwiftUI 行无法懒加载，打开大 diff 会一次性布局所有行（1,500 行约 820ms），并在估算行高与真实行高相接处留下空白。垂直滑动现在交给 Inspector 列表，复制只取代码。",
              "代码不再从行号栏下透出；行首索引每次编辑只建一次，不再每帧滚动都重新数文件；Files 树的变更映射每次渲染只建一次，而非每行一次。",
            ],
          },
          {
            title: "发行说明",
            items: [
              "JSON 控制协议仍为 4.0，本版本不迁移任何状态。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该压缩包适合内部或临时测试，不适合公开发布。",
            ],
          },
        ],
      },
      {
        version: "0.23.0",
        dateISO: "2026-09-29",
        date: "2026 年 9 月 29 日",
        title: "Warren 用 ACP 驱动 Agent，并加入 Inspector。",
        summary:
          "次版本：新增 ACP（Agent Client Protocol）Session，以及三个客户端共用的一套 Conversation 界面；Desktop 终端旁新增 Inspector，可看变更、历史与文件；iOS 导航按系统样式重建。JSON 控制协议仍为 4.0；Host 新增 `agent-config-v1` 与 `agent-streams-v1` 两个能力，Host 状态 schema 不变。",
        sections: [
          {
            title: "新增",
            items: [
              "用 Agent Client Protocol（RFC 0023）驱动 Agent。ACP Session 没有 PTY：Host 通过登录 shell 启动 provider 的 ACP server，把 `session/update`、权限请求与 prompt 结果翻译成标准 Agent 事件，并通过 `session/resume` 或 `session/load` 在 agent 崩溃或 Host 重启后继续。独立 holder 让 agent 跨 Host 重启存活，CLI 用 `--agent-handler acp` 创建。",
              "三个客户端共用一套 Conversation：prompt 为尾部气泡、每轮一条折叠的工作轨迹、按需的 reasoning、变更文件卡片，以及 composer 上方的决策区；终端 Agent 也用同一界面。新建面板为 Claude、Codex、OpenCode 提供 Chat 或 Terminal。",
              "在 `agent-config-v1` 下发布模型、模式、effort 选择器并接受 `agent.config.set`；用可见的终端 Session 承载 ACP `terminal/create`；用 `session.handoff` 把会话交给可续接的终端 Session。",
              "让每个运行中的 Agent Session 在后台保持最新：iOS 与 Desktop 协商 `agent-streams-v1`，每个订阅的 Session 各持一条流，并可用 `agent.events.unsubscribe` 释放。",
              "把计划提议画成独立卡片（Codex `<proposed_plan>`、Claude `ExitPlanMode`），在 Agent 界面回答 Claude 的 `AskUserQuestion`，并回答 Codex 的 “Implement this plan?” 选择框。",
              "Desktop 终端旁新增 Inspector（⌥⌘B），查看变更、历史与文件，含行内 diff 与创建 pull request；Swift 客户端获得 `git.panel`、`git.diff`、`git.commit`、`git.push`、`git.pull`、`git.pr.create`。",
              "iOS 在 Agent 需要审批或输入、失败或完成一轮时发通知；每个历史分页都带上最新的 config、plan 与 context 事件。",
            ],
          },
          {
            title: "变更",
            items: [
              "三个客户端共用一种 Agent 活动圆点：动表示正在工作，颜色表示状态对人的要求，attention 载荷优先于随行的 lifecycle。四份优先级表合并为一份。",
              "把完成的回合当作一次通知：`ready` 看过后不再显示（本地持久化）；`exited` 不再显示；措辞改为 “Done”，工作脉冲更安静。",
              "iOS 导航按系统样式与分组列表重建，Conversation 排版更安静，控制项移入 composer，Agent 工作时输入的消息进入队列。",
              "Desktop 每个 Host 放在带底色的托盘上，折叠时显示项目数与最需要处理的 Agent 标记。",
            ],
          },
          {
            title: "修复",
            items: [
              "Git 面板的本机状态、日志与分支改为两秒后重读，Agent 改动的文件即时可见；新分支不再被说成已合并，而是“相对 main 没有新提交”。",
              "打开 Inspector 或编辑器时保持终端挂载；本地 daemon 用启动时的地址连接；半开 socket 按探测超时失败，探测也能中断退避。",
              "直连路由失效后回退到 Relay；工具失败不再让整轮失败；把 Claude 与 Codex 的任务、计划工具投影为 Todo/Plan。",
              "修复 iOS 点击通知导致 App 中止、Relay 拒绝邀请交换，以及 Web 首次渲染白屏。",
            ],
          },
          {
            title: "发行说明",
            items: [
              "JSON 控制协议仍为 4.0，Host 状态 schema 仍为 4，本版本不迁移任何状态。Host 新增 `agent-config-v1` 与 `agent-streams-v1` 能力，未协商的客户端行为不变。",
              "ACP 需要 provider 的 ACP server 能通过登录 shell 启动；ACP Session 没有 PTY，因此拒绝终端 attach 与 read。",
              "本地打包使用可用的 Apple Development 签名身份，未做公证；该压缩包适合内部或临时测试，不适合公开发布。",
            ],
          },
        ],
      },
      {
        version: "0.22.0",
        dateISO: "2026-09-23",
        date: "2026 年 9 月 23 日",
        title: "Warren 新增可由 Agent 驱动的浏览器。",
        summary:
          "次版本：新增 Warren Browser，一个由 Host 持有、可被 Agent 驱动的 Chromium Session；浏览器成为普通的 Desktop pane；两个客户端共用一套连接展示状态。JSON 控制协议仍为 4.0。",
        sections: [
          {
            title: "新增",
            items: [
              "新增 Warren Browser（RFC 0022）：浏览器 Session 持有 Chromium 进程而非 PTY，Agent 通过 21 个 action 驱动它，对应新的 `browser-v1` capability、`browser.*` RPC、HTTP viewer 页面与帧流，以及 `warren browser` CLI。帧使用独立的 `browserFrame` 二进制类型，每个 Session 拥有自己的 profile 目录。",
              "浏览器成为普通的 Desktop pane：命令栏新增 Browser preset，WKWebView viewer 自行上报 viewport；侧边栏树中的 Session 行也可拖入 pane。",
              "已发送的消息在看到它出现在时间线之前不会消失：两个客户端在 Host 回执与 provider echo 之间维持 `accepted` 状态，通过新的 `agent-causation-v1` capability 匹配。",
              "两个客户端按 endpoint 与 session 持久化未发送队列，关闭 tab 或重启 App 不再丢失消息；iOS 输入框可随多行草稿长高。",
              "Host 离开时告知已连接的客户端，并带上 Host 名称与最后在线时间；LAN 广播随 Host 当前地址更新。",
            ],
          },
          {
            title: "调整",
            items: [
              "两个客户端共用一套连接展示：live、settling、interrupted，宽限期 1.2 秒；亚秒级抖动不再立刻变红，Host 确实不在了仍会立即上报。",
              "向 Host 证明活性：iOS 声明并发送 `app-heartbeat-v1` ping，Relay 三段链路都把所有入站帧计为活性，而不只看 pong。",
              "Headless 读取端用按 session 排序的 dispatcher 执行 Agent 轮次：慢轮次不再阻塞心跳，而同一 session 的两轮仍保持 CLI 的到达顺序。",
            ],
          },
          {
            title: "修复",
            items: [
              "确认每一个 screencast 帧以免流中断，在 Chromium 仍运行时恢复已死的 page target，按 viewer 上报的密度渲染实时画面，并使用 CDP 的滚动方向约定；viewer 也会用 keepalive ping 重连而不是停在启动提示上。",
              "将 `CausedBy` 视为后绑定批注而非事件身份的一部分；echo 匹配也收紧，更长的消息不会认领更短的待发消息。",
              "修复被拒绝的 `AskUserQuestion`（其 `toolUseResult` 为字符串）无法解码；为改键键盘推导左右修饰键，使 AppKit 控制键从硬件输入编码。",
              "iOS Agent 视图不再为每一行重新扫描 transcript；过长的 pane 标题改为截断而不再把侧边栏挤出屏幕；编辑器关闭时不再预留其宽度。",
            ],
          },
          {
            title: "发布说明",
            items: [
              "JSON 控制协议仍为 4.0，Host state schema 未变；本版本不迁移状态。",
              "Warren Browser 需要 Host 可启动的 Chromium，且只有本机 endpoint 能渲染 viewer，因此远端 Host 不会提供 Desktop preset。",
              "本地打包使用现有 Apple Development 签名且未 notarize；归档仅适合内部或临时测试，不适合一般公开分发。",
            ],
          },
        ],
      },
      {
        version: "0.21.0",
        dateISO: "2026-09-20",
        date: "2026 年 9 月 20 日",
        title: "Warren 修复 Agent hook，并让内嵌编辑器保持同步。",
        summary:
          "维护版本：修复过时的 Warren Agent hook，确保 provider 参数不丢失；外观变化时刷新活动中的内嵌编辑器 WebView。JSON 控制协议仍为 4.0。",
        sections: [
          {
            title: "修复",
            items: [
              "按事件规范化所有 Warren 自有的 Agent hook，并只保留一个；清理旧的注释形式重复项，同时保留用户项顺序和第一个自有项的 matcher。手动 Claude overlay 不再丢失 provider 参数，也不会在重启后被误标为 Codex。",
              "外观变化后重新加载活动中的内嵌编辑器 WebView，使 code-server 采用所选主题，同时保留打开的 tab 与编辑内容；settings、注入脚本和页面 chrome 一起更新。",
            ],
          },
          {
            title: "发布说明",
            items: [
              "JSON 控制协议仍为 4.0，Host state schema 仍为 4；本版本不迁移状态。",
              "本地打包使用现有 Apple Development 签名且未 notarize；归档仅适合内部或临时测试，不适合一般公开分发。",
            ],
          },
        ],
      },
      {
        version: "0.20.0",
        dateISO: "2026-09-20",
        date: "2026 年 9 月 20 日",
        title: "Warren 为 Desktop 与 Terminal 带来完整的浅色外观。",
        summary:
          "次版本：新增本机可选的 System、Light 与 Dark 外观，让 Desktop、Terminal、TUI 和内嵌编辑器同步，并收紧终端焦点与指针投递；JSON 控制协议仍为 4.0。",
        sections: [
          {
            title: "新增",
            items: [
              "新增本机外观设置，可选择 System、Light 或 Dark。新的 Ember Paper 调色板覆盖 Desktop chrome、终端 ANSI 颜色、TUI 与内嵌编辑器，并会随所选外观即时切换。",
            ],
          },
          {
            title: "调整",
            items: [
              "终端及其 TUI 跟随 Warren 所选外观，包括 Ghostty 的粗体与对比度行为、OSC 颜色响应，以及编辑器内嵌工作台主题。",
              "让 CLI 帮助与术语表和实际界面一致：补充 `session panes`、可用 Agent provider 与选项、两种移除写法，以及由 Host 所有的 Pane 模型。",
            ],
          },
          {
            title: "修复",
            items: [
              "通过实际运行的 surface 路径投递终端指针、resize 与文本回调，使焦点回答当前键盘所在位置，并能回到仍保留 pane 的 Terminal。",
              "编辑器模型停止后可恢复其区域，保持 Workspace 与 cursor 注册最新，并防止行徽章互相遮挡。",
            ],
          },
          {
            title: "发布说明",
            items: [
              "JSON 控制协议仍为 4.0，Host state schema 仍为 4；本版本不迁移状态。",
              "外观设置仅属于客户端，已有安装仍默认 Dark；System 与 Light 需在 Desktop 设置中主动选择。",
              "本地打包使用现有 Apple Development 签名且未 notarize；归档仅适合内部或临时测试，不适合一般公开分发。",
            ],
          },
        ],
      },
      {
        version: "0.19.0",
        dateISO: "2026-09-18",
        date: "2026 年 9 月 18 日",
        title: "Warren 把内嵌编辑器放到 Terminal 旁边。",
        summary:
          "次版本：内嵌编辑器不再替换 Terminal，而是作为 Terminal 旁的独立区域；iOS 点击有了可见反馈，气泡宽度改为随屏幕。JSON 控制协议仍为 4.0。",
        sections: [
          {
            title: "新增",
            items: [
              "内嵌编辑器改为 Terminal 旁的独立区域（RFC 0021）：一个 code-server surface 与 Terminal 由一个分隔条分开，Terminal 保持挂载与订阅，不再被整页 content mode 停放。",
              "编辑器按 Workspace 打开并在本机持久：以 (Endpoint, Workspace) 为键的记录保存打开状态与最后文档，仅剩编辑器的 Workspace 也能在 `Active only` 下保留；旧 content mode 的集合会迁移为标记。",
              "iOS 点击有了可见反馈：`IOSPressableStyle` 让行与 transcript 块在手指下变暗，浮动控件另向手指收缩；reduce motion 下取消缩放。",
            ],
          },
          {
            title: "调整",
            items: [
              "iOS transcript 气泡宽度改为列宽的 0.89 倍，不再固定 345pt，且在 transcript 处只量一次并向下传递，不再每帧重测。",
              "Terminal 与编辑器各占一半，在 code-server 220pt 编辑器下限旁为 Explorer 保留 180pt。",
              "为 22 个 RFC 建立索引，归档不再描述现行行为的三个，并修正 README（重复条目、推荐已废弃 RFC、过期的 0.12.0 迁移说明）。",
            ],
          },
          {
            title: "修复",
            items: [
              "语义节点的 action 改为稳定的 trampoline，使依赖状态的控件不再重复执行它诞生时的方向。",
            ],
          },
          {
            title: "发布说明",
            items: [
              "协议仍为 4.0，state schema 仍为 4，无 migration；旧 content mode 中打开的编辑器会迁移为标记并以区域形式打开。",
              "编辑器区域不是 Host pane leaf（无 PTY、lifecycle、input lease 与 Host 所有权），因此它跟随 Desktop 布局，而非 Host 托管的布局。",
              "本地打包使用现有 Apple Development 签名且未 notarize；归档仅适合内部或临时测试。",
            ],
          },
        ],
      },
      {
        version: "0.18.0",
        dateISO: "2026-09-18",
        date: "2026 年 9 月 18 日",
        title: "Warren 让 Usage 只计一次，并改用不透明邀请配对。",
        summary:
          "次版本：Usage 将每次可计费模型调用只计一次并在读取时现算成本，host-scoped 配对链接改为不透明邀请，Host 会清理 journal，并移除 client、Host 与 Relay 之间的停顿、误标等待与猜测状态；JSON 控制协议仍为 4.0。",
        sections: [
          {
            title: "新增",
            items: [
              "以有界后台扫描清理 Host canonical journal 中已退役的 Agent stream，使 `agent-journal.db` 不再无限增长。",
              "从每个 profile home 绑定在跑的 Codex Session，使使用 profile 专属 `CODEX_HOME` 的 Session 也能获得实时 transcript。",
            ],
          },
          {
            title: "调整",
            items: [
              "配对链接只保留不透明邀请：host-scoped 的 `/h/<host>/#t=<code>` 形式及其 Relay exchange 路由、body ticket 字段和 Host 侧接受逻辑全部移除。",
              "iOS 上 Relay 路由与 Host 身份是两个不同的 id，LAN 配对与发现不再覆盖 Relay record id；仅经 Relay 配对的 Host 会采纳经校验的 LAN 探测所报的身份。",
              "Usage 从每个 profile home 统计 Codex 历史，在 token 之外同时显示花费去向，可按 Agent 或模型过滤日内曲线，并显示上次重建距今多久。",
              "Host 在运行中轮转 `headless.log`，安装流程可从任意 bundle 路径识别正在运行的 app。",
              "等待 Host 的已认证客户端会显示「Waiting for Mac…」并最多等待 15 秒，而不是立刻被告知 Host 离线。",
              "Relay 按帧大小决定压缩，双向独立转发每条 client stream，控制帧队列提升至 1024 帧 / 8 MiB。",
            ],
          },
          {
            title: "修复",
            items: [
              "Usage 将每次可计费模型调用只计一次，成本在读取时由 token 现算，且重建不再清空无法重读的 provider。",
              "websocket ping 的 continuation 只 resume 一次，修复 Relay 重连时以 SIGTRAP 崩溃 `WarrenIOSApp` 的问题。",
              "不再等待能力协商即可 claim Agent control，新建 Agent Session 不再误报 Host 离线。",
              "富模式侧栏竖线只在指针真实移动到该 group，或该 workspace 是当前 scope 时才亮。",
            ],
          },
          {
            title: "发布说明",
            items: [
              "协议仍为 4.0，state schema 仍为 4，无 migration；host-scoped 配对链接不再被接受，持有此类链接的客户端需重新签发不透明邀请。",
              "Host 会清理已退役的 Agent stream，但被删除的 Session conversation 无法重建；升级依赖的 Host 前请备份 `~/.warren`。",
              "本地打包使用现有 Apple Development 签名且未 notarize；归档仅适合内部或临时测试。",
            ],
          },
        ],
      },
      {
        version: "0.17.0",
        dateISO: "2026-09-16",
        date: "2026 年 9 月 16 日",
        title: "Warren 移除凭猜测得出的 Agent 停滞状态。",
        summary:
          "次版本：移除 Agent 的 `stalled` activity 与 `warning` attention kind，使 Agent 状态只表达 provider 明确报告的事实；JSON 控制协议仍为 4.0。",
        sections: [
          {
            title: "移除",
            items: [
              "移除 Agent 的 `stalled` activity：30 秒宽限警告在普通长任务上误报并扣住客户端输入，现在 activity 为 `ready | working | blocked | failed | exited`，attention 只来自 provider 明确的 input 或 approval 观测。",
              "移除 Agent 的 `warning` attention kind（它只承载 stalled 警告）：`attention.kind` 现为 `input | approval`，客户端收到未知 kind 不再显示横幅。",
            ],
          },
          {
            title: "发布说明",
            items: [
              "协议仍为 4.0，无 state migration，滚动升级兼容：仍发送 `stalled` 或未知 attention kind 的 Host 在升级后的客户端上不显示指示，而不会报错。",
              "本地打包使用现有 Apple Development 签名且未 notarize；归档仅适合内部或临时测试。",
            ],
          },
        ],
      },
      {
        version: "0.16.1",
        dateISO: "2026-09-16",
        date: "2026 年 9 月 16 日",
        title: "Warren 让富模式的 pane bar 只显示在屏的 pane。",
        summary:
          "修补版本：富模式下当用户浏览布局之外的 Session 时，pane bar 不再把分屏组钉在顶部 chrome；JSON 控制协议仍为 4.0。",
        sections: [
          {
            title: "修复",
            items: [
              "富模式下 pane bar 不再把分屏组钉在顶部 chrome：该模式的侧边栏已列出全部 Session，因此条带只绘制在屏的 pane；紧凑模式仍在条带保留分组，作为回到分屏的入口。",
            ],
          },
          {
            title: "发布说明",
            items: [
              "无控制协议或 state schema 变化。本地打包使用现有 Apple Development 签名且未 notarize；归档仅适合内部或临时测试。",
            ],
          },
        ],
      },
      {
        version: "0.16.0",
        dateISO: "2026-09-16",
        date: "2026 年 9 月 16 日",
        title: "Warren 恢复 Desktop 的 Host 托管分屏。",
        summary:
          "修复版本：恢复 Desktop 的 pane group 写操作（0.15.0 因 Swift 客户端未 advertise `pane-groups-v1` 而被静默丢弃），并修复让同一作用域第二次分屏回退或落在错误组合上的采纳路径；JSON 控制协议仍为 4.0。",
        sections: [
          {
            title: "新增",
            items: [
              "当前显示的 workspace 会让侧边栏导轨常亮，无需指针悬停即可标出活动 workspace。",
            ],
          },
          {
            title: "调整",
            items: [
              "浏览其他 Session 时，pane bar 仍保留分屏组，使条带继续作为回到分屏的入口。",
              "侧边栏收窄时内容列保持在导轨上，不再把每行前导文字挤出窗口。",
            ],
          },
          {
            title: "修复",
            items: [
              "让 Swift 客户端 advertise `pane-groups-v1`，使 Host 协商结果包含它，Desktop 重新可以创建、分屏、重命名、移动和删除布局；0.15.0 只做了 Host 侧 advertise，导致这些写操作被静默丢弃，而 CLI 布局一直可用。",
              "投影副本不再丢失 pane groups，使结束分屏的 Tab 移动不再清空它们，同一作用域的第二次分屏可以落地。",
              "过期 roster 不再折叠在途分屏，分屏对准用户点击的 Session，并在 Host 不再拥有该组时清理本地树。",
              "iOS 发送按钮在发送或上传时显示 spinner，并停止底部状态文字闪烁。",
            ],
          },
          {
            title: "发布说明",
            items: [
              "协议仍为 4.0，本版本无 state migration；已拥有 pane groups 的 Host 会保留它们。若已安装 0.15.0，请在 Desktop 上先升级到 0.16.0 再使用分屏。",
              "本地打包使用现有 Apple Development 签名且未 notarize；归档仅适合内部或临时测试。",
            ],
          },
        ],
      },
      {
        version: "0.15.0",
        dateISO: "2026-09-16",
        date: "2026 年 9 月 16 日",
        title: "Warren 让分屏布局持久化，也让搜索在各端一致。",
        summary:
          "次版本：将分屏终端布局变为可由任意客户端渲染的 Host 持久状态，在 Desktop、iOS 与 Web 之间共享同一套搜索引擎，并把切换可见 pane 从冷附加变为 reparent；JSON 控制协议仍为 4.0。",
        sections: [
          {
            title: "新增",
            items: [
              "将分屏布局变为 Host 持久状态：一个 Workspace 或 Terminal Group 可容纳多套布局，`warren pane` 可列出、创建、分屏、关闭、重命名、移动和删除。",
              "在 Desktop、iOS 与 Web 之间共享同一套搜索引擎，排序规则与 `w:`/`p:`/`s:`/`t:`/`g:`/`@blocked` 语法一致，结果行以 provider 自身标识开头。",
              "为 zsh 和 fish 注入 OSC 7 工作目录钩子，让 pane 标题、Tab 与侧边栏跟随 `cd`。",
              "跨端共享 Session 标签规则，为 `warren session list` 增加 `RUN` 与 `CWD` 列，并用独立的 roster delta 推送前台元数据。",
              "在 iOS Agent transcript 中支持 GFM markdown callout。",
            ],
          },
          {
            title: "调整",
            items: [
              "每个窗口只渲染当前作用域的一套布局，可用 Cycle Pane Group（⌘`）与 Previous Pane Group（⇧⌘`）切换。",
              "在 pane bar 中把同一分屏组的 Session 聚为一段连续且带标签的区段，避免有 Tab 落在组内。",
              "富模式 workspace 行不再单击导航；悬停点亮所属组的导轨，双击在该 workspace 新建 Session。",
              "侧边栏 Session 叶子显示运行命令与目录，shell 尚未上报 OSC 7 时回退到启动目录。",
              "所有 retained surface 统一走 promotion，选中可见 pane 变为 reparent，而非重新装载快照。",
              "预热 surface 上限提升到 32 个、字节上限提升到 3 GiB。",
              "为 iOS 聊天加入流式节流、markdown 布局缓存，并让发送不再重渲染整段 transcript。",
            ],
          },
          {
            title: "修复",
            items: [
              "在浏览其他 Session 时保持分屏组显示，并在其 Session 出现后立即落地待完成的分屏。",
              "让每个关闭命令作用于其 chip 所属的布局，并停止删除 Host 尚未见过的本地布局。",
              "将 PTY resize 与 focus 视口移出连接 reader，慢 resize 不再阻塞同一连接上的后续命令。",
              "恢复原生渲染器已消失的 retained surface，并把恢复出来的 Agent turn 视为基线而非新完成。",
              "修复 iOS 相册选择器弹出、输入法丢字与逐键延迟，以及紧凑聊天气泡换行和发送时的滚动/底部栏过渡。",
            ],
          },
          {
            title: "发布说明",
            items: [
              "协议仍为 4.0，`pane-group.*` 方法由 `pane-groups-v1` capability 保护，Host state 以追加方式升至 schema 4。请在 Host 滚动升级场景下验证 Host 托管的分屏组。",
              "预热 surface 预算使最坏情况的 retained pool 约为 2-3 GB；请关注长时间运行且打开大量 Session 的 Desktop 内存占用。",
              "本地打包使用现有 Apple Development 签名且未 notarize；归档仅适合内部或临时测试。",
            ],
          },
        ],
      },
      {
        version: "0.14.0",
        dateISO: "2026-09-14",
        date: "2026 年 9 月 14 日",
        title: "Warren 带来原生分屏终端与更完整的 Usage 分析。",
        summary:
          "次版本：为 Desktop、Web 与 Headless 新增原生分屏终端、历史 Usage 分析、面向 thread 的侧边栏组织方式，以及带运行时信息的 Session 标题；JSON 控制协议仍为 4.0。",
        sections: [
          {
            title: "新增",
            items: [
              "新增原生 AppKit 分屏终端，支持拖拽放置、每个 pane 独立 PTY 尺寸与 screen report。",
              "从历史 transcript 重建 Usage，提供按天、Agent、模型和项目的明细、可选热力图、日内曲线与缓存获取。",
              "新增面向 thread 的侧边栏模式，让 Sessions 成为叶子，并支持 Task 置顶、Projects/Workspaces 卡片和快速 setup script。",
              "在 pane 标题、Tab 和侧边栏显示 Session 的 foreground command line 与 OSC 7 工作目录。",
            ],
          },
          {
            title: "调整",
            items: [
              "将 pane 关闭操作视为 Session 命令：关闭单个、其他或全部 pane 会结束其中显示的 Session。",
              "将 Desktop Settings 与 Usage 重构为分类侧栏、双栏布局和 grouped cards，并改进排版与侧边栏树形导轨。",
              "把启动工作、Relay device 列表、state store 读取和 loopback handoff 移出 terminal attach 路径，提升重连可靠性。",
              "移除 Web 客户端的 Tasks 区域；Task 管理仍保留在 Desktop 和 CLI。",
            ],
          },
          {
            title: "修复",
            items: [
              "让 Session 在替换 transcript 写入磁盘前继续绑定旧 Agent conversation，避免过期标题覆盖当前会话。",
              "修复 fetch 进行期间的 Usage 范围变更丢失问题，并将 token 缺失提示限定在请求范围内。",
              "提高 terminal search 高亮对比度，并在查找输入框使用 Menlo。",
            ],
          },
          {
            title: "发布说明",
            items: [
              "本版本没有控制协议版本变化或 state schema migration；请在干净 Host 上验证分屏焦点与关闭行为、Usage 历史重建和 OSC 7 标题。",
              "本地打包使用现有 Apple Development 签名且未 notarize；归档仅适合内部或临时测试，不适合面向公众分发。",
            ],
          },
        ],
      },
      {
        version: "0.13.0",
        dateISO: "2026-09-11",
        date: "2026 年 9 月 11 日",
        title: "Warren 让 Host 可被发现，也让工作流支持多 Host。",
        summary:
          "次版本：新增局域网 Host 发现、Host 主动配对、多 Host 导航和 iOS Host 管理，同时增强 macOS、iOS、Web 与 Headless 的统一 Agent 投影和终端恢复；JSON 控制协议仍为 4.0。",
        sections: [
          {
            title: "新增",
            items: [
              "新增 mDNS/DNS-SD Host 发现、稳定 Host 身份、候选地址探测、直连 LAN 路由，以及对变化中的网络地址做 endpoint 聚合。",
              "新增 Host 主动开启的 LAN 配对流程，使用短时 PIN 和受限客户端凭据；发现 Host 本身不会授予访问权限。",
              "新增支持多 Host 的 Desktop 导航，按 Host 作用域展示 Project 与 Workspace，支持 endpoint 显示名、活动会话过滤、更清晰的空状态和 Task 导航。",
              "新增 iOS Host 管理，支持局域网发现、直连 LAN 与 Relay 路由选择、二维码/PIN 配对、Agent 历史刷新和更完整的 Agent 卡片。",
              "在 Workers Analytics Engine 记录匿名 onboarding 下载开始事件，包含 release、visitor、platform、location、language 和 referrer 维度。",
            ],
          },
          {
            title: "调整",
            items: [
              "让 Desktop、Web、CLI 与 iOS Agent 界面统一使用 canonical projection，并规范 plan event、compaction summary、provider markup、diff 和旧 read response。",
              "让 transport 与 sidebar 状态显式携带 endpoint 身份，确保 focus、resize、路由和资源选择始终作用于正确的 Host。",
              "稳定 terminal sidebar 与 embedded editor 状态，改进 attach/reconnect 行为并保留 Workspace 上下文。",
            ],
          },
          {
            title: "修复",
            items: [
              "修复 output reset 导致终端连接丢失的问题，并防止过期 layout generation 误认 focus claim 或 resize。",
              "将关联 Task 的 Workspace 导航到可操作的 Task 行，并区分不可用 Host、仅活动过滤和没有 Project 的 Host。",
              "修复 embedded editor 在呈现和导航变化中丢失 Workspace 状态的问题。",
            ],
          },
          {
            title: "发布说明",
            items: [
              "LAN 发现只提供可达性，不代表信任。必须在 Host 上显式开启配对；LAN 不可用时仍可使用已有 Relay/直连 endpoint。",
              "本版本没有控制协议版本变化或 state schema migration；发布前必须在真实设备上验证直连 LAN 配对、多 Host 路由和 iOS 局域网权限。",
            ],
          },
        ],
      },
      {
        version: "0.12.2",
        dateISO: "2026-09-09",
        date: "2026 年 9 月 9 日",
        title: "Warren 让远程 Host 更容易理解，也更容易恢复。",
        summary:
          "修复版本：改进远程 Host 诊断与兼容性处理，增强 Agent 交互上下文保留，并稳定终端 attach。覆盖 macOS、Web 与 Headless，iOS 变化不在本次发布范围内。",
        sections: [
          {
            title: "新增",
            items: [
              "为直连 endpoint 增加提示性的 Host health probe，并在 Desktop Execution Server 菜单显示可达性、Headless build、协议状态和连接错误，同时提供手动“检查 Host”。",
            ],
          },
          {
            title: "调整",
            items: [
              "延长 Relay 与远程 WebSocket handshake 等待时间，适应较慢的 DNS、TLS、代理和移动网络协商。",
              "保留 Codex question schema，并通过 provider-neutral interaction response 暴露可选备注和已完成答案标签。",
              "让 terminal attach 与 focus reconciliation 按 generation 安全处理，合并重复 attach，并减少呈现过程中的重复 layout。",
              "缓存 Desktop 菜单重复打开时的外部 IDE 发现结果。",
            ],
          },
          {
            title: "修复",
            items: [
              "Host 报告协议或 terminal-state format 不兼容时停止无效重连，同时保留瞬时故障的重试行为。",
              "按 request 或 interaction identity 匹配已完成 Agent interaction，让 replay response 保留原始问题和选项。",
            ],
          },
        ],
      },
      {
        version: "0.12.1",
        dateISO: "2026-09-08",
        date: "2026 年 9 月 8 日",
        title: "Warren 让 Agent 工作流更稳定、更可预测。",
        summary:
          "修复版本：提升 Agent 交互可靠性、跨客户端控制流、Task 与 Workspace 导航、外部 IDE 发现和 embedded editor 排版。本版本覆盖 macOS、Web 与 Headless，iOS 变化不在发布范围内。",
        sections: [
          {
            title: "调整",
            items: [
              "统一 Agent View 操作不再争抢终端 PTY control lease，Web 与 Headless Agent 操作不会再和终端焦点互相阻塞。",
              "Web Agent 将模型与推理选项保持在启动时或 provider 配置中，不再发送 session 内切换命令。",
              "缓存外部 IDE 选项，统一 embedded editor 与原生编辑器的排版，并让关联 Task 的 Workspace 保持在 Task 导航下。",
              "避免侧边栏无必要的居中滚动，在 Desktop 与 Web 中明确 Workspace 的选择状态，并让禁用的 Workspace 行保持安静的视觉状态。",
            ],
          },
          {
            title: "修复",
            items: [
              "按 option index 解析结构化 question 响应，覆盖多选键盘导航、自定义答案与多步骤交互。",
              "避免 Agent 交互提交被终端控制权或过期 loading 状态卡住。",
            ],
          },
        ],
      },
      {
        version: "0.12.0",
        dateISO: "2026-09-08",
        date: "2026 年 9 月 8 日",
        title: "Warren 引入统一 Agent 执行协议与 Relay 控制面。",
        summary:
          "次版本：JSON 控制协议升级到 4.0，为 Codex、Claude、OpenCode、Pi、Qoder 与 Antigravity 提供持久化的统一 Agent 执行模型，并将 Relay 独立为控制面。Host state schema 1/2 原地升级到 schema 3；4.0 之前的客户端与 Ghostline v0 socket 不兼容。面向 arm64 macOS 13+，Public Access 使用 Relay 路由。",
        sections: [
          {
            title: "新增",
            items: [
              "新增统一 Agent 事件、幂等 command journal、历史恢复、结构化交互、队列、附件、目标与模型/推理控制。",
              "新增 Codex、Claude、OpenCode、Pi、Qoder、Antigravity 的统一 Agent provider；Trae 仍是交互式 shell preset。",
              "新增 Relay enrollment key、opaque 分享链接、签名 capability、refresh token、设备撤销与 IP/path 路由。",
              "新增 embedded SSH endpoint、内置转发 helper，以及默认在 embedded editor 中打开终端链接。",
              "新增更安全的 Task、Workspace、Session 操作，包括排序、worktree 导入、MRU 导航、preflight 与受保护 undo。",
            ],
          },
          {
            title: "调整",
            items: [
              "终端恢复改用原子 DENB 状态快照、持久化 Ghostline cursor，并支持兼容 Ghostline v1 runtime 的 rolling handoff。",
              "CLI list 与 transcript 默认限制输出；自动化场景请显式使用 --all、--full、--tool-output、过滤、quiet 或截断参数。",
            ],
          },
          {
            title: "不兼容变更",
            items: [
              "JSON 控制协议升级到 4.0，移除旧 Agent alias、JSON input fallback、旧 session lifecycle、Ghostline v0 bridge 与 legacy PTY alias。",
              "Host 与客户端必须一起升级到 0.12.0；4.0 之前的客户端会在认证阶段被拒绝，Ghostline v0 socket 需要重建。",
            ],
          },
          {
            title: "RFC",
            items: [
              "随版本收录 RFC 0012、0013、0014、0015、0016、0017、0018、0019，并保留各自 proposed、draft 或 implemented 状态。",
            ],
          },
        ],
      },
      {
        version: "0.11.3",
        dateISO: "2026-08-30",
        date: "2026 年 8 月 30 日",
        title: "Warren 让 Codex Working 明显闪烁。",
        summary:
          "修复版本：新增可见的 Working 闪烁指示器，在快照恢复后保持终端颜色配置，并在 Web 界面统一标记被中断的 agent 消息。面向 arm64 macOS 13+，Public Access 使用 Relay 路由。",
        sections: [
          {
            title: "调整",
            items: [
              "Codex 正在生成输出时显示可见的 Working 闪烁指示器。",
              "原生快照恢复后重新应用 Warren 的终端颜色配置，确保 Working 输出保持可见。",
            ],
          },
          {
            title: "修复",
            items: ["在 Web 界面统一标记被中断的 agent 消息。"],
          },
        ],
      },
      {
        version: "0.11.1",
        dateISO: "2026-08-29",
        date: "2026 年 8 月 29 日",
        title: "Warren 加固端点切换与 Public Access 状态。",
        summary:
          "修复版本：加固端点切换、重启后保持 Public Access 状态、修复网页链接鉴权与移动端滚动，并在 Linux 上改进 terminfo 安装。面向 arm64 macOS 13+，Public Access 使用 Relay 路由。",
        sections: [
          {
            title: "新增",
            items: [
              "为端点与 weblink 切换新增挂起诊断：主线程 watchdog、详细切换日志与 freeze 捕获脚本。",
            ],
          },
          {
            title: "调整",
            items: [
              "在提升黑字可见性的同时保留 Codex shimmer 效果。",
              "在 CI 中构建并校验 Linux headless 产物。",
            ],
          },
          {
            title: "修复",
            items: [
              "重启后通过已持久化的 Relay 路由元数据保持 Public Access 状态。",
              "复制网页链接时保留鉴权 fragment，使粘贴链接可认证受保护的 WebSocket。",
              "为远端端点保留 warm promotion，并在端点本地/远端变化时重建连接。",
              "在 agent transcript 绑定前允许 codex/claude/opencode 专属会话的初始输入。",
              "在 Linux 上同时支持 x 与 78 目录以正确安装 xterm-ghostty terminfo。",
              "修复移动端 agent 视图的纵向滑动，修正 flex 与 touch-action。",
            ],
          },
        ],
      },
      {
        version: "0.11.0",
        dateISO: "2026-08-28",
        date: "2026 年 8 月 28 日",
        title: "Warren 刷新终端渲染与工作区创建。",
        summary:
          "次版本：内置 xterm-ghostty truecolor，收紧 warm promotion 与 resize 渲染，并加固 Ghostline handoff 与工作区创建。面向 arm64 macOS 13+，Public Access 使用 Relay 路由。",
        sections: [
          {
            title: "新增",
            items: [
              "在 daemon 菜单栏新增 Refresh Runtime，支持手动刷新并在失败时显示原因。",
              "内置带 Tc 的 xterm-ghostty terminfo，使 Ghostline 会话无需安装 Ghostty 即可获得正确 truecolor；缺失时自动安装到 ~/.terminfo。",
            ],
          },
          {
            title: "调整",
            items: [
              "warm promotion 改为一帧跳到最新，无可见回放；后台保持订阅使网格常新，scrollback 保持可回滚。",
              "对 resize 做防抖处理，避免高频输出 shell 在新宽度下出现色块缺失。",
              "校正终端调色：恢复粗体亮色、将最小对比度调至 1.8，并在同步输出边界绘制前景。",
            ],
          },
          {
            title: "修复",
            items: [
              "让工作区创建更可靠：折叠时自动展开所属项目，失败时保持对话框并内联展示错误。",
              "加固 Ghostline 迁移：仅对规范 tag 触发版本 handoff，并在 Data 切片间跟踪同步深度。",
              "隔离 OpenCode 大会话的内存风险，避免在超大 payload 上 GROUP BY 并兜住 SQLITE_NOMEM panic。",
              "统一 shell 与直连 codex Working 闪烁颜色，共享同一 amber truecolor。",
            ],
          },
        ],
      },
      {
        version: "0.10.1",
        dateISO: "2026-08-28",
        date: "2026 年 8 月 28 日",
        title: "Warren 修复 codex 闪烁与 OpenCode 绑定。",
        summary: "修复版本：修复 codex Working 闪烁颜色/可见性与 OpenCode 绑定插件负载格式。",
        sections: [
          {
            title: "修复",
            items: [
              "避免在终端视图不可呈现时绘制 Ghostty 帧，防止 shell overlay 中 codex Working 闪烁变黑。",
              "为 ghostline 子进程默认设置 COLORTERM=truecolor，使直连 codex Working 颜色与 shell 会话一致。",
              "修正 OpenCode 绑定插件使用 PluginModule 并写入真实换行符。",
            ],
          },
        ],
      },
      {
        version: "0.10.0",
        dateISO: "2026-08-28",
        date: "2026 年 8 月 28 日",
        title: "Warren 升级 Ghostline 语义。",
        summary:
          "超级重大版本：升级到不兼容的 Ghostline 运行时语义，自动迁移已有会话；不支持不重建会话的回退。面向 arm64 macOS 13+，Public Access 使用 Relay 路由。",
        sections: [
          {
            title: "新增",
            items: ["新增对新运行时契约的 Ghostline 语义支持。"],
          },
          {
            title: "调整",
            items: [
              "升级到不兼容的新 Ghostline 语义，已验证 handoff 会自动迁移旧会话。",
              "刷新终端与会话协同以对齐新的 Ghostline 契约。",
            ],
          },
          {
            title: "修复",
            items: ["加固新语义边界附近的 Ghostline 滚动升级与恢复。"],
          },
        ],
      },
      {
        version: "0.9.1",
        dateISO: "2026-08-25",
        date: "2026 年 8 月 25 日",
        title: "Warren 刷新 Ghostline v1 迁移实现。",
        summary:
          "修复版本：将 Ghostline v1.0.0 更新到 commit 773f4fff，内置修正后的二进制迁移与崩溃窗口处理。",
        sections: [
          {
            title: "调整",
            items: [
              "将 Ghostline v1.0.0 模块内容和校验值刷新到 commit 773f4fffbc9879a8b724b1873e230dcaa39dd58e。",
            ],
          },
          {
            title: "修复",
            items: [
              "内置 Ghostline 更新后的二进制迁移和崩溃窗口处理，支持从 v0 兼容桥滚动升级。",
            ],
          },
        ],
      },
      {
        version: "0.9.0",
        dateISO: "2026-08-25",
        date: "2026 年 8 月 25 日",
        title: "Warren 迁移到 Ghostline v1。",
        summary:
          "重大版本：新增嵌入式 Workspace 编辑器，提升命令面板与终端响应速度，并通过内置的 Ghostline v0 兼容桥迁移已有会话。",
        sections: [
          {
            title: "新增",
            items: [
              "为本地 Workspace 新增范围明确的嵌入式编辑器，使用隔离的 code-server 配置、托管布局，并在后台安装语言扩展。",
              "新增构建身份诊断，记录发布版本、源码修订和工作树是否有未提交修改。",
            ],
          },
          {
            title: "调整",
            items: [
              "默认 Ghostline 运行时迁移到 v1，并内置 v0.8 兼容桥及 arm64 库，用于保留会话的一次性迁移。",
              "命令面板改用规范化的资源排序索引，支持原生键盘导航、IME 安全输入、上下文匹配状态和有界可见结果。",
              "通过复用输出与 roster 状态、限制 Transcript 组装范围并优化输出回放，提升终端和会话响应速度。",
              "暂缓原生终端分栏；嵌入式编辑器和现有终端界面仍是当前支持的工作流。",
            ],
          },
        ],
      },
      {
        version: "0.8.2",
        dateISO: "2026-08-23",
        date: "2026 年 8 月 23 日",
        title: "Warren 完成 Relay 路由支持。",
        summary:
          "维护版本：Public Access 对齐 Relay 路由，并保持 onboarding 首屏停留在顶部，只有明确请求时才进入终端演示。",
        sections: [
          {
            title: "调整",
            items: [
              "让 Public Access 路由生命周期与 Relay 协议保持一致。",
            ],
          },
          {
            title: "修复",
            items: [
              "避免 ghostty-web 初始化时的 focus 将 onboarding 自动滚动到 WASM Terminal；只有明确点击 #demo 才会进入演示。",
            ],
          },
        ],
      },
      {
        version: "0.8.1",
        dateISO: "2026-08-22",
        date: "2026 年 8 月 22 日",
        title: "Warren 支持 macOS 13+。",
        summary:
          "兼容性版本：面向 arm64 Apple Silicon Mac，升级 Ghostline v0.6.4，清理运行时残留，并内置 Raycast 终端启动命令。",
        sections: [
          {
            title: "新增",
            items: [
              "桌面端和 Swift 包全面支持 macOS 13，并为 macOS 14 才提供的 API 增加兼容回退。",
              "内置 Raycast 终端命令和 Warren 图标，可从 Raycast 启动 Terminal Group。",
            ],
          },
          {
            title: "调整",
            items: [
              "Ghostline 运行时依赖升级到 v0.6.4，并继续按预期发布 tag 执行滚动升级。",
              "发布版改为使用 Ghostline 提供的 libghostty-vt.dylib 构建 arm64 macOS 13+ 应用，并执行稳定签名校验。",
              "启动 Ghostline 或 tmux 子进程前刷新终端环境默认值。",
            ],
          },
          {
            title: "修复",
            items: [
              "在重新连接或接管运行时前清理残留的 Ghostline socket、pid 文件和日志，避免旧残留阻塞会话启动。",
              "在 macOS 13 上保持桌面状态观察和文件选择器行为，同时在支持时保留更新系统的能力。",
            ],
          },
        ],
      },
      {
        version: "0.8.0",
        dateISO: "2026-08-22",
        date: "2026 年 8 月 22 日",
        title: "Warren 为每个 Host 打开安全的访问路径。",
        summary:
          "重大版本：新增自托管 Public Access、Agent 优先工作流、范围明确的资源链接，以及覆盖 macOS、Web 和 CLI 的通知与导航体验。",
        sections: [
          {
            title: "新增",
            items: [
              "通过自托管 Relay 新增 Public Access，支持在设置中 Save & Test、使用 pairing 完成注册、控制生命周期、重启恢复，并报告不含凭据的公共 Endpoint。",
              "新增面向 Agent 的 CLI 命令，支持 Codex 和 Claude Agent 的创建、列表、读取、发送、等待、附加和明确定位；支持规范化 Transcript 读取与有界 turn 等待。",
              "新增跨 Host、Web、Desktop 和 CLI 的统一 Agent 活动与人工关注状态，并汇总到 Workspace 和 Terminal Group。",
              "新增范围明确的 warren://terminal 与 Web 链接，可定位 Project、Workspace 和 Session；新增可预填 Public Access 的 warren://settings 链接。",
              "新增有界桌面通知中心、未读与静音控制、紧凑 Workspace More 菜单，以及适用于非终端输入框的 Unix 编辑快捷键。",
            ],
          },
          {
            title: "调整",
            items: [
              "使用 Relay 路由元数据和范围明确的 capability，不再打包本地访问 worker。",
              "让 Agent、roster、Terminal 和 Transcript 投影保持明确且有界，并在响应式 Chrome 与通知出现时保持终端尺寸稳定。",
              "按发布 tag 滚动升级 Ghostline，并要求可分发的 macOS 构建使用稳定代码签名。",
            ],
          },
          {
            title: "修复",
            items: [
              "强化 Public Access Relay 注册、路由生命周期恢复、密钥处理、设置默认值和显式浏览器认证链接。",
              "修复 Warren 终端在外观变化时的颜色保持问题，并恢复 Codex composer 背景。",
              "强化紧凑 Chrome、Web 输入回退、Session 标签和通知控制在重连、移动端与窄桌面状态下的表现。",
            ],
          },
        ],
      },
      {
        version: "0.7.0",
        dateISO: "2026-08-20",
        date: "2026 年 8 月 20 日",
        title: "Warren 把 Git 带进了 Workspace。",
        summary:
          "工作流重大更新：新增 Git 操作、确定性的 Agent 等待、可配置的多 Agent 预设，并强化恢复能力与安全边界。",
        sections: [
          {
            title: "新增",
            items: [
              "新增完整 Git 面板，支持状态、行数统计、分支切换、上游同步、历史和 Pull Request 工作流。",
              "新增虚拟化 Diff 与文件视图，支持语法高亮、统一与分栏布局、状态保存和 URL 分享。",
              "新增阻塞式 Agent turn 等待，支持 agent wait、session send --wait、有界超时和结构化 turn 结果。",
              "新增可配置的多 Agent 预设，支持 Trae Agent、显示隐藏、排序和逐个 Agent 的启动命令，并同步覆盖 macOS 与 Web。",
            ],
          },
          {
            title: "调整",
            items: [
              "在后台缓存并刷新 Git 数据；极端文件视图达到 16 MiB 系统上限时显示明确提示。",
            ],
          },
          {
            title: "修复",
            items: [
              "强化 Git 引用、Workspace 路径、提交回滚、变更串行、断线恢复、视图恢复和紧凑桌面布局。",
            ],
          },
        ],
      },
      {
        version: "0.6.3",
        dateISO: "2026-08-20",
        date: "2026 年 8 月 20 日",
        title: "Warren 会立即发现新版本了。",
        summary: "修复本地版本缓存导致新发布版本不显示的问题。",
        sections: [
          {
            title: "修复",
            items: [
              "手动检查更新时绕过本地 URLSession 缓存，让刚发布的版本立即显示。",
            ],
          },
        ],
      },
      {
        version: "0.6.2",
        dateISO: "2026-08-20",
        date: "2026 年 8 月 20 日",
        title: "Warren 的搜索和调整大小都更顺畅了。",
        summary:
          "维护版本：扩展 Command Palette 搜索范围，让 Workspace 活动更清晰，并稳定终端调整大小与重连。",
        sections: [
          {
            title: "新增",
            items: [
              "支持从 Command Palette 搜索 Project、Workspace、Terminal Group、Session 和 Tab。",
              "在桌面侧栏显示并发 Workspace 活动。",
            ],
          },
          {
            title: "调整",
            items: [
              "合并终端 resize 请求，并延后 AppKit/Ghostty 指标同步，让窗口和面板调整大小更稳定。",
              "重连期间将守护进程短暂重启间隔从 Inspector 中隐藏，并安全取消过期远程请求。",
            ],
          },
          {
            title: "修复",
            items: [
              "resize 短暂竞争时保持健康 WebSocket 连接，只有等待超时才重新锚定。",
              "Terminal Search 和 Command Palette 弹出后可靠聚焦，避免终端抢走输入。",
            ],
          },
        ],
      },
      {
        version: "0.6.1",
        dateISO: "2026-08-20",
        date: "2026 年 8 月 20 日",
        title: "Warren 更容易启动终端了。",
        summary:
          "维护版本：增加稳定的终端 deep link、内置 Raycast 启动器，并让 Workspace 删除清理更安全。",
        sections: [
          {
            title: "新增",
            items: [
              "增加 warren://terminal deep link，支持从外部启动器打开指定 Terminal Group。",
              "在发布版应用中内置 Raycast Script Command 和 Warren 图标。",
            ],
          },
          {
            title: "修复",
            items: [
              "隔离 Workspace 删除清理与 roster 发布及活跃 Session 生命周期，避免删除操作阻塞无关的 Session 操作。",
              "打开 Command Palette 时自动聚焦输入框，保证键盘操作可靠。",
            ],
          },
        ],
      },
      {
        version: "0.6.0",
        dateISO: "2026-08-20",
        date: "2026 年 8 月 20 日",
        title: "Warren 让 Session 操作更安全。",
        summary:
          "重要版本：Session 定位现在会失败即关闭、明确展示目标，并在上下文变化时支持安全恢复。",
        sections: [
          {
            title: "新增",
            items: [
              "增加 session current、安全的当前 Session 移动、显式确认、dry-run 预检输出和 compare-and-swap 上下文保护。",
              "在 CLI 输出中明确区分 Warren Session、Agent、Thread 和 Transcript ID，并为移动操作记录可撤销的 operation ID，支持 session undo。",
            ],
          },
          {
            title: "调整",
            items: [
              "先发布 Project 和 Workspace 的移除状态，再执行耗时的运行时和文件系统清理，保持活跃 Session 操作响应。",
              "让破坏性变更脱离发起请求的 WebSocket 独立执行，即使客户端断开，清理也能安全完成。",
            ],
          },
          {
            title: "修复",
            items: [
              "修复 Workspace 删除阻塞 Session 创建、关闭和其他操作的问题。",
              "抑制终端 Tab 切换期间的过期 focus 上报。",
            ],
          },
        ],
      },
      {
        version: "0.5.2",
        dateISO: "2026-08-20",
        date: "2026 年 8 月 20 日",
        title: "Warren 的更新日志现在会保持同步。",
        summary: "Onboarding 更新日志现在跟随仓库，同时在网络不可用时仍可使用。",
        sections: [
          {
            title: "新增",
            items: [
              "运行时从仓库加载 Onboarding 更新日志，并保留最近一次成功响应供离线使用。",
              "增加对折行 Markdown 发布说明和链接的解析测试。",
              "通过 Cloudflare Worker 代理版本信息，使用带缓存的 GitHub API/页面降级，并补充更新服务接口文档。",
            ],
          },
          {
            title: "调整",
            items: [
              "刷新过期数据时继续提供缓存的更新日志，让公共版本记录在仓库短暂不可用时仍可访问。",
              "让桌面端更新器通过更新服务获取版本信息，并在优化构建中显示更新状态而不显示开发版 BUILD 标记。",
            ],
          },
        ],
      },
      {
        version: "0.5.1",
        dateISO: "2026-08-20",
        date: "2026 年 8 月 20 日",
        title: "Warren 启动更轻了。",
        summary: "首个 Workspace 更快可用，非关键启动工作会在后台安全完成。",
        sections: [
          {
            title: "新增",
            items: [
              "记录冷启动里程碑、职责边界、延后规则，以及后续启动改动的测量清单。",
            ],
          },
          {
            title: "调整",
            items: [
              "延后可选的 CLI 安装、Tunnel 状态刷新和 Agent Hook 安装，首个可用 Workspace 不再被设置工作阻塞。",
              "让已认证的 WebSocket 自己负责本地 daemon 就绪判断，启动时不再重复发起 state 探测。",
            ],
          },
        ],
      },
      {
        version: "0.5.0",
        dateISO: "2026-08-20",
        date: "2026 年 8 月 20 日",
        title: "Warren 现在会自己更新了。",
        summary: "这一版让新版本更容易获取，也让删除流程和终端布局更稳定。",
        sections: [
          {
            title: "新增",
            items: [
              "每三小时后台检查 GitHub Releases，并可从应用内更新提示或 Warren 菜单一键下载、安装。",
              "在桌面端侧栏直接显示 Project 和 Workspace 的删除进度。",
            ],
          },
          {
            title: "调整",
            items: [
              "启动迁移时保留旧版本 Warren 管理的 worktree 归属，同时把外部 checkout 留给用户管理。",
              "让桌面端 Workspace 操作保持明确、稳定的顺序。",
            ],
          },
          {
            title: "修复",
            items: [
              "在 roster 刷新和重连后协调等待中的 Project、Workspace 删除，避免加载状态残留。",
              "创建终端 surface 前先刷新 AppKit 布局，让首次 shell 光标和 viewport 使用最终 pane 尺寸。",
            ],
          },
        ],
      },
      {
        version: "0.4.0",
        dateISO: "2026-08-19",
        date: "2026 年 8 月 19 日",
        title: "Worktree 真正融入工作流。",
        summary: "Project、worktree 和空 Workspace 在各端都更容易配置。",
        sections: [
          {
            title: "新增",
            items: [
              "增加 Project 级别的已有 Git worktree 导入控制，支持一次性选择，也支持从 Desktop、Web、CLI 自动导入。",
              "在 macOS 侧栏显示已经合并的 worktree，并保留它们的 Terminal Group。",
              "配置空 Workspace 是否自动打开 Shell 和启动 AI Session。",
            ],
          },
          {
            title: "调整",
            items: [
              "保护导入的 worktree，避免 Workspace 操作误删它们。",
              "让 Terminal Group 编辑器从桌面窗口呈现，交互更可预期。",
            ],
          },
          {
            title: "修复",
            items: [
              "Git worktree 清理失败时，Workspace 删除仍能继续。",
              "修复 tmux 在 session 名称包含分隔符时的列表解析。",
              "保留基于 worktree 创建 Workspace 时的 initializer 参数顺序。",
            ],
          },
        ],
      },
      {
        version: "0.3.1",
        dateISO: "2026-08-19",
        date: "2026 年 8 月 19 日",
        title: "第一次启动也能顺利连接。",
        summary: "全新机器第一次启动时，本地 daemon 现在可以可靠连接。",
        sections: [
          {
            title: "修复",
            items: [
              "每次连接都重新读取本地 daemon token，确保 daemon 首次启动写入 token 后可以正常连接。",
            ],
          },
        ],
      },
      {
        version: "0.3.0",
        dateISO: "2026-08-19",
        date: "2026 年 8 月 19 日",
        title: "Worktree 成为一等公民。",
        summary: "Warren 增加 worktree 感知的 Project、更聪明的 Session 默认值和更完整的 Workspace 侧栏。",
        sections: [
          {
            title: "新增",
            items: [
              "支持通过 Project 设置导入 Git worktree。",
              "macOS 和 Web 新建 Workspace 时支持启动默认 AI Session。",
              "支持配置 Session preset 顺序。",
              "支持在外部 IDE 中打开 worktree，并检测已安装 IDE、配置自定义 IDE。",
              "支持在 Web 端直接拖拽调整 Project 侧栏顺序。",
              "增加 Onboarding changelog 页面。",
            ],
          },
          {
            title: "修复",
            items: [
              "让 worktree 导入设置可以在设置页切换。",
              "避免 Web 恢复时恢复 Session。",
              "拒绝无效的 Git worktree 记录。",
            ],
          },
        ],
      },
      {
        version: "0.2.0",
        dateISO: "2026-08-19",
        date: "2026 年 8 月 19 日",
        title: "会话跟着你走。",
        summary: "这一版聚焦会话控制、Agent 上下文，以及更从容的 Workspace 导航。",
        sections: [
          {
            title: "新增",
            items: [
              "支持在 Terminal Group 和 Workspace 之间移动会话，并严格限定 Tab 的目标范围。",
              "Headless 服务支持读取 Agent transcript，Web 端展示 Agent 对话更新。",
              "记住每个作用域的导航位置，并合并进 Workspace 状态。",
              "标记已经合并到默认分支的 worktree 分支。",
              "Headless 服务增加 merge projection 状态和会话锁。",
            ],
          },
          {
            title: "调整",
            items: [
              "优化会话标题优先级和合并 Workspace 的状态协调。",
              "移除拖拽关闭 Activity，改用上下文菜单流程。",
              "限制会话 attach 准备时间，并加固终端 surface/output 生命周期。",
            ],
          },
          {
            title: "修复",
            items: [
              "避免全屏 teardown 死锁和 merge projection 刷新过载。",
              "保留终端搜索快捷键行为。",
              "加固 Agent transcript 解析和流处理。",
              "Vite 使用相对资源路径时，Relay Web 资源仍正确挂在 Host 路由下。",
            ],
          },
        ],
      },
      {
        version: "0.1.1",
        dateISO: "2026-08-18",
        date: "2026 年 8 月 18 日",
        title: "更顺滑的第一次启动。",
        summary: "Warren 变得更容易安装和发现，首启 CLI 和公开 onboarding 站点都已就位。",
        sections: [
          {
            title: "新增",
            items: [
              "首次启动时安装内置 Warren CLI，并将它加入 shell PATH。",
              "发布带交互式终端演示和直接下载入口的 Warren onboarding 站点。",
            ],
          },
          {
            title: "调整",
            items: ["中文 locale 的字体渲染准备好之前，暂时隐藏中文切换。"],
          },
        ],
      },
      {
        version: "0.1.0",
        dateISO: "2026-08-18",
        date: "2026 年 8 月 18 日",
        title: "第一个公开版本。",
        summary: "Warren 作为一个本地优先、提供持久终端会话的开发工作台正式发布。",
        sections: [
          {
            title: "包含",
            items: [
              "原生 macOS 桌面端和菜单栏 daemon。",
              "内置 warren-headless daemon 和 Warren CLI。",
              "由 daemon 提供服务的响应式 Web/PWA 客户端。",
              "断开连接、退出应用和切换网络后仍然存在的持久终端会话。",
            ],
          },
        ],
      },
    ],
  },
};

const I18nContext = createContext(null);

function detectLocale() {
  try {
    const stored = localStorage.getItem("warren.locale");
    if (stored === "en" || stored === "zh") return stored;
  } catch {
    // Storage is unavailable in some private modes; fall back to the browser.
  }
  return navigator.language?.toLowerCase().startsWith("zh") ? "zh" : "en";
}

export function I18nProvider({ children }) {
  const [locale, setLocaleState] = useState(detectLocale);

  const value = useMemo(() => {
    const setLocale = (next) => {
      setLocaleState(next);
      try {
        localStorage.setItem("warren.locale", next);
      } catch {
        // Private mode; the toggle still works for this session.
      }
      document.documentElement.lang = next === "zh" ? "zh-CN" : "en";
    };
    return {
      locale,
      t: (key) => messages[locale][key] ?? messages.en[key] ?? key,
      setLocale,
    };
  }, [locale]);

  useEffect(() => {
    document.documentElement.lang = locale === "zh" ? "zh-CN" : "en";
  }, [locale]);

  return <I18nContext.Provider value={value}>{children}</I18nContext.Provider>;
}

export function useI18n() {
  return useContext(I18nContext);
}
