# Warren Operations and Performance Governance

Operational contracts for the Warren Update Service, Onboarding download analytics, and Desktop/Host cold-start performance.

---

## 1. Update Service (`Onboarding/` Cloudflare Worker)

`Warren.app` checks release metadata through the Cloudflare Worker rather than hitting the GitHub Releases API directly:

```text
Warren.app ──▶ https://warrenai.xyz/api/update/latest ──▶ Cloudflare Worker ──▶ GitHub Release
```

### Endpoint Contract

`GET /api/update/latest` (and `/api/latest-release`) returns a read-only JSON snapshot containing:
- `tag` / `tag_name`, `html_url`
- `assets`: all `Warren-*.dmg`, `.pkg`, and `.zip` entries (`name`, `browser_download_url`, `size`)
- top-level `name`, `size`, `url` (website download: prefers `.dmg`, then `.pkg`, then `.zip`; Desktop in-app updater selects `.zip`)

`GET /api/download` returns the same snapshot and writes one anonymous `download_started` event to Workers Analytics Engine. `/api/update/latest` does not count toward web downloads.

### Rate-Limit, Caching, and Deployment

- Never send unauthenticated requests to the GitHub REST API. When `GITHUB_TOKEN` is configured as a Worker secret, use authenticated API requests; otherwise fall back to parsing public GitHub release HTML pages.
- Cloudflare Cache API caches fresh snapshots for 5 minutes, serves stale-while-revalidate on refresh, and never discards a last-known-good snapshot on upstream error. Diagnostic headers: `X-Warren-Release-Source`, `X-Warren-Release-Cached-At`, `X-Warren-Release-Stale`.
- Deploy from `Onboarding/`:

```sh
cd Onboarding
npx wrangler secret put GITHUB_TOKEN   # optional, recommended for size/notes
npm run deploy
```

### Desktop Updater & In-Place DMG Install

`Sources/Warren/WarrenUpdater.swift` checks automatically every 3 hours (manual menu check always refreshes). Mounting a Warren `.dmg` while Warren is running prompts to install in place (supporting upgrades, reinstalls, and explicit downgrades), verifies Apple team signature on the bundle and every nested Mach-O binary, clears download quarantine, ejects the image, and restarts.

---

## 2. Onboarding Download Analytics

Binding in `Onboarding/wrangler.toml`: `DOWNLOAD_ANALYTICS` → dataset `warren_onboarding_downloads`.

- **Privacy**: No source IP stored. Issues a first-party `HttpOnly; Secure` 1-year random `warren_visitor` cookie for distinct browser counts.
- **Schema**: `blob1=event ("download_started")`, `blob2=release`, `blob3=asset`, `blob4=visitor_id`, `blob5=country`, `blob6=colo`, `blob7=browser`, `blob8=os`, `blob9=device`, `blob10=referrer_origin`, `blob11=language`; `double1=1`.
- **Querying**: Use the Cloudflare Analytics Engine SQL API with an account Analytics Read token (kept outside Git), always accounting for `_sample_interval`:

```sql
SELECT blob2 AS release,
       SUM(_sample_interval * double1) AS downloads,
       COUNT(DISTINCT blob4) AS visitors
FROM warren_onboarding_downloads
WHERE blob1 = 'download_started'
  AND timestamp >= NOW() - INTERVAL '30' DAY
GROUP BY release
ORDER BY downloads DESC
```

---

## 3. Startup Performance Governance

Cold-start critical path:

```text
T_process → T_window → T_token → T_transport → T_roster → T_usable
```

- **Keep on critical path only** what is strictly required for the next truthful user-visible state: single-instance lock, main window creation, bounded local token wait, WebSocket auth, authoritative first roster, and required Host store initialization.
- **Keep off critical path (background / deferred)**: CLI install & shell profile edits (`WarrenCLIInstaller`), automatic update checks, tunnel status refresh, and Codex/Claude hook installation.
- **Background rules**: Every deferred task/goroutine must have an explicit owner, cancel on disconnect/replacement/quit, verify active endpoint & generation before publishing state, and never turn an optional failure into a startup failure.
- **Change checklist**: Before changing `WarrenMain.swift`, `WarrenDaemonMenuBar`, `WarrenCompositionRoot.swift`, `WarrenRemoteApplicationModel.swift`, or `Headless/cmd/warren-headless/main.go`, verify no duplicate `/v1/state` probes are added, verify cancellation/generation guards, and measure ≥3 cold launches across `T_window` → `T_usable`.
