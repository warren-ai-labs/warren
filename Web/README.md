# Warren Web

The responsive Web/PWA client uses React + Vite. React component source lives in `Web/src/`, and production build output is written to `Web/dist/`, which is embedded by both the Go daemon and the Go Relay Service.

## Development

```sh
npm --prefix Web install
mise run web:dev
```

The Vite dev server only serves frontend assets; React owns the UI component tree and client state, and xterm mounts onto the terminal node through a component ref. To connect to a local Warren WebSocket, keep using the daemon's 8789 port, or configure a temporary reverse proxy for Vite.

## Build and Verify

```sh
mise run web:build
mise run verify:web
```

Do not edit `Web/dist/` directly. It is Vite build output and is cleared and regenerated on every build.

Runtime parameters are injected through meta placeholders in `index.html`:

- `__WARREN_INJECTED_PARAMS__`: local Web host and token parameters.
- `__WARREN_RELAY_HOST_ID__`: Host ID injected when Relay renders a
  host-scoped Web page (the Host ID is allocated during Headless claim, not by
  this client).

SSH, the WebSocket protocol, and the Host resource model do not belong to the Vite project; they are maintained by the Go server side.

## Layout

The web client mirrors the macOS Desktop's flat Session Feed workbench across desktop and mobile viewports:

- **Desktop (≥1024px)**: The Session Feed sidebar sits beside the main session card. Each card shows a 3-line summary (16px project monogram avatar, inline status/age pill `Working`/`Waiting`/`Done`/`Failed`, session title, and branch/provider glyph) with an inline search bar at the top and a collapsible `Settled` drawer for stopped sessions and idle workspaces. The header names the active Session with its Terminal/Agent switch, Inspector toggle, and `+` new-session launcher.
- **Compact & Mobile (<1024px)**: The same Session Feed opens as an overlay drawer so the terminal or Agent conversation keeps full width, with a collapsible control-key shortcut bar (`Esc`, `Tab`, `Ctrl-C`, `Ctrl-D`, arrows) and soft-keyboard inset handling for touch devices.

## Installing on iPhone

Safari has no install prompt, so the client explains it itself: the Welcome
screen and a dismissible hint in a connected Safari tab point to Share › Add to
Home Screen. A Home Screen app keeps its own storage, separate from Safari, so
paste the Web link inside the installed app. Once installed, the app icon badge
shows how many Sessions are waiting on you (iOS 16.4+), and the service worker
opens the cached shell when the Host or the network is unreachable.
