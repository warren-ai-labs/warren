import test from "node:test";
import assert from "node:assert/strict";
import { buildCatalog } from "./catalog.js";
import {
  buildFeedItems,
  feedStatusKind,
  formatRelativeAge,
  identityTint,
  identityTints,
  isFeedItemReceded,
  monogram,
} from "./sidebar.js";

test("feedStatusKind prioritizes failed, waiting, working, done, then age", () => {
  assert.deepEqual(
    feedStatusKind({ kind: "claude", agentStatus: { activity: "failed" } }),
    { kind: "failed" },
  );
  assert.deepEqual(
    feedStatusKind({ kind: "claude", agentStatus: { activity: "blocked", attention: { kind: "approval" } } }),
    { kind: "waiting" },
  );
  assert.deepEqual(
    feedStatusKind({ kind: "claude", agentStatus: { activity: "working" } }),
    { kind: "working" },
  );
  assert.deepEqual(
    feedStatusKind({ kind: "claude", agentStatus: { activity: "ready" } }),
    { kind: "done" },
  );
  assert.deepEqual(
    feedStatusKind({ kind: "shell", programStatus: { state: "blocked", kind: "permission" } }),
    { kind: "waiting" },
  );
  assert.deepEqual(
    feedStatusKind({ kind: "shell", programStatus: { state: "error" } }),
    { kind: "failed" },
  );
  assert.deepEqual(
    feedStatusKind({ kind: "shell", programStatus: { state: "working" } }),
    { kind: "working" },
  );
  assert.deepEqual(
    feedStatusKind({ kind: "shell", createdAt: "2026-10-16T10:00:00Z" }),
    { kind: "age", timestamp: Date.parse("2026-10-16T10:00:00Z") },
  );
});

test("isFeedItemReceded keeps selected, active, and unread completions prominent", () => {
  assert.equal(isFeedItemReceded({ isSelected: true, statusKind: { kind: "age" } }), false);
  assert.equal(isFeedItemReceded({ isSelected: false, statusKind: { kind: "working" } }), false);
  assert.equal(isFeedItemReceded({ isSelected: false, statusKind: { kind: "waiting" } }), false);
  assert.equal(isFeedItemReceded({ isSelected: false, statusKind: { kind: "done" }, acknowledgedLifecycle: null }), false);
  assert.equal(isFeedItemReceded({ isSelected: false, statusKind: { kind: "done" }, acknowledgedLifecycle: "ready" }), true);
  assert.equal(isFeedItemReceded({ isSelected: false, statusKind: { kind: "failed" }, acknowledgedLifecycle: null }), false);
  assert.equal(isFeedItemReceded({ isSelected: false, statusKind: { kind: "failed" }, acknowledgedLifecycle: "failed" }), true);
  assert.equal(isFeedItemReceded({ isSelected: false, statusKind: { kind: "age" } }), true);
});

test("buildFeedItems buckets live sessions, stopped sessions, and idle workspaces", () => {
  const catalog = buildCatalog({
    projects: [
      { id: "p1", name: "warren" },
      { id: "p2", name: "ryn" },
    ],
    workspaces: [
      { id: "w1", project: "p1", name: "main", branch: "main", lastActiveAt: "2026-10-16T10:00:00Z" },
      { id: "w2", project: "p2", name: "feat", branch: "feat/acp", lastActiveAt: "2026-10-16T09:00:00Z" },
    ],
    tabs: [
      { id: "s1", session: "s1", workspace: "w1", kind: "codex", title: "Older", createdAt: "2026-10-16T08:00:00Z" },
      { id: "s2", session: "s2", workspace: "w1", kind: "claude", title: "Pinned", pinned: true, createdAt: "2026-10-16T07:00:00Z" },
      { id: "s3", session: "s3", workspace: "w1", kind: "shell", title: "Stopped", lifecycle: "ended", createdAt: "2026-10-16T11:00:00Z" },
    ],
  });

  const { feed, settled, idleWorkspaces } = buildFeedItems(catalog, { activeSessionID: "s1" });
  assert.deepEqual(feed.map(item => item.id), ["s2", "s1"]);
  assert.deepEqual(settled.map(item => item.id), ["s3"]);
  assert.deepEqual(idleWorkspaces.map(item => item.id), ["w2"]);

  const filtered = buildFeedItems(catalog, { query: "acp" });
  assert.deepEqual(filtered.feed.map(item => item.id), []);
  assert.deepEqual(filtered.idleWorkspaces.map(item => item.id), ["w2"]);
});

test("formatRelativeAge matches Desktop relative age format", () => {
  const now = Date.UTC(2026, 9, 16, 12, 0, 0);
  assert.equal(formatRelativeAge(now - 20_000, now), "now");
  assert.equal(formatRelativeAge(now - 5 * 60_000, now), "5m");
  assert.equal(formatRelativeAge(now - 3 * 3_600_000, now), "3h");
  assert.equal(formatRelativeAge(now - 2 * 86_400_000, now), "2d");
  assert.equal(formatRelativeAge(now - 14 * 86_400_000, now), "2w");
  assert.equal(formatRelativeAge(Date.UTC(2026, 8, 4, 12, 0, 0), now), "Sep 4");
  assert.equal(formatRelativeAge(Date.UTC(2025, 9, 3, 12, 0, 0), now), "Oct 3, 2025");
});

test("monogram and identityTint stay deterministic and match Desktop's palette", () => {
  assert.equal(monogram("warren"), "W");
  assert.equal(monogram("warren", 2), "WA");
  assert.equal(monogram("   "), "·");
  assert.equal(monogram("测试", 2), "测试");
  assert.ok(identityTints.includes(identityTint("project-1")));
  assert.equal(identityTint("project-1"), identityTint("project-1"));
});
