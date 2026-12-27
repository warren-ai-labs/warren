import test from "node:test";
import assert from "node:assert/strict";
import {
  applyRosterDelta,
  buildCatalog,
  moveInCatalog,
  rosterFromMessage,
  workspaceTabs,
} from "./catalog.js";
import {
  captureNavigationPosition,
  resolveRestoredWorkspace,
  restoreNavigationPosition,
} from "./navigation.js";
import {
  abbreviateDirectory,
  compactPlaceholderMaxLength,
  defaultTitleTemplate,
  renderCompactTerminalTitle,
  renderTerminalTitle,
  sessionDisplayTitle,
  terminalTabTitle,
} from "./title.js";
import { escapeHTML } from "./view.js";

test("catalog indexes workspaces and open tabs", () => {
  const catalog = buildCatalog(rosterFromMessage({
    workspaces: [{ id: "workspace", project: "project" }],
    sessions: [{ id: "session", workspace: "workspace", lifecycle: "running", title: "Shell" }],
  }));

  assert.equal(catalog.workspacesByProject.get("project")[0].id, "workspace");
  const [tab] = workspaceTabs(catalog, "workspace");
  assert.equal(tab.id, "session");
  assert.equal(tab.session, "session");
  assert.equal(tab.workspace, "workspace");
  assert.equal(tab.tabID, "session");
  assert.equal(tab.title, "Shell");
});

test("catalog keeps agent binding fields on sessions", () => {
  const catalog = buildCatalog(rosterFromMessage({
    state: {
      projects: [{ id: "project" }],
      workspaces: [{ id: "workspace", project: "project" }],
      sessions: [{
        id: "session",
        workspace: "workspace",
        title: "Codex",
        kind: "codex",
        command: "codex",
        lifecycle: "running",
        agentSessionId: "thread-1",
        agentExecutionId: "execution-1",
        transcriptPath: "/work/rollout.jsonl",
        agentStatus: { activity: "working", attention: null },
        agentTurn: { id: 2, status: "started" },
      }],
    },
  }));
  const session = catalog.sessions.get("session");
  assert.equal(session.kind, "codex");
  assert.equal(session.agentSessionId, "thread-1");
  assert.equal(session.agentExecutionId, "execution-1");
  assert.equal(session.transcriptPath, "/work/rollout.jsonl");
  assert.deepEqual(session.agentStatus, { activity: "working", attention: null });
  assert.deepEqual(session.agentTurn, { id: 2, status: "started" });
});

test("catalog keeps the OSC 7501 program status on sessions", () => {
  const catalog = buildCatalog(rosterFromMessage({
    state: {
      projects: [{ id: "project" }],
      workspaces: [{ id: "workspace", project: "project" }],
      sessions: [{
        id: "session",
        workspace: "workspace",
        title: "Shell",
        kind: "shell",
        lifecycle: "running",
        programStatus: { state: "blocked", kind: "permission", app: "terraform" },
      }],
    },
  }));
  const session = catalog.sessions.get("session");
  assert.deepEqual(session.programStatus, { state: "blocked", kind: "permission", app: "terraform" });
});

test("catalog leaves the program status null when the Host omits it", () => {
  const catalog = buildCatalog(rosterFromMessage({
    state: {
      projects: [{ id: "project" }],
      workspaces: [{ id: "workspace", project: "project" }],
      sessions: [{ id: "session", workspace: "workspace", kind: "shell", lifecycle: "running" }],
    },
  }));
  assert.equal(catalog.sessions.get("session").programStatus, null);
});

test("roster normalizes revision and running sessions", () => {
  const roster = rosterFromMessage({
    state: {
      revision: 7,
      sessions: [
        {
          id: "workspace-session",
          workspace: "workspace",
          lifecycle: "running",
          kind: "shell",
        },
        {
          id: "ended-session",
          workspace: "workspace",
          lifecycle: "exited",
          kind: "shell",
        },
      ],
    },
  });

  assert.equal(roster.revision, 7);
  assert.deepEqual(roster.tabs.map(tab => tab.session), ["workspace-session"]);
  assert.equal(roster.tabs[0].workspace, "workspace");
  assert.equal(Object.hasOwn(roster, "terminalGroups"), false);
});

test("roster delta applies entity changes and session lifecycle updates", () => {
  const baseline = rosterFromMessage({
    state: {
      revision: 3,
      host: { id: "host", name: "before" },
      projects: [{ id: "project-a", name: "A" }, { id: "project-b", name: "B" }],
      workspaces: [{ id: "workspace-a", project: "project-a" }],
      sessions: [
        { id: "session-a", workspace: "workspace-a", lifecycle: "running", kind: "shell" },
        { id: "session-b", workspace: "workspace-a", lifecycle: "running", kind: "shell" },
      ],
    },
  });

  const updated = applyRosterDelta(baseline, {
    t: "roster.delta",
    baseRevision: 3,
    revision: 4,
    host: { id: "host", name: "after" },
    projects: { order: ["project-b", "project-a"] },
    workspaces: {
      upsert: [{ id: "workspace-b", project: "project-b" }],
      order: ["workspace-b", "workspace-a"],
    },
    sessions: {
      upsert: [
        { id: "session-a", workspace: "workspace-a", lifecycle: "exited", kind: "shell" },
        { id: "session-c", workspace: "workspace-b", lifecycle: "running", kind: "codex" },
      ],
      order: ["session-c", "session-b", "session-a"],
    },
  });

  assert.equal(updated.revision, 4);
  assert.equal(updated.host.name, "after");
  assert.deepEqual(updated.projects.map(project => project.id), ["project-b", "project-a"]);
  assert.deepEqual(updated.workspaces.map(workspace => workspace.id), ["workspace-b", "workspace-a"]);
  assert.deepEqual(updated.tabs.map(tab => tab.session), ["session-c", "session-b"]);
  assert.equal(updated.tabs[0].workspace, "workspace-b");
});

test("roster delta applies high-frequency session metadata", () => {
  const baseline = rosterFromMessage({
    state: {
      revision: 5,
      sessions: [{
        id: "session-a", workspace: "workspace-a", lifecycle: "running", kind: "shell",
        process: "zsh", commandLine: "-zsh", directory: "/work/old",
      }],
    },
  });

  const updated = applyRosterDelta(baseline, {
    t: "roster.delta",
    baseRevision: 5,
    revision: 6,
    sessionMetadata: {
      upsert: [{ id: "session-a", process: "npm", commandLine: "npm run dev", directory: "/work/new" }],
    },
  });

  assert.equal(updated.revision, 6);
  const [tab] = updated.tabs;
  assert.equal(tab.process, "npm");
  assert.equal(tab.commandLine, "npm run dev");
  assert.equal(tab.directory, "/work/new");
});

test("roster delta clears omitted session metadata fields", () => {
  const baseline = rosterFromMessage({
    state: {
      revision: 5,
      sessions: [{
        id: "session-a", workspace: "workspace-a", lifecycle: "running", kind: "shell",
        process: "npm", commandLine: "npm run dev", directory: "/work/new",
      }],
    },
  });

  const updated = applyRosterDelta(baseline, {
    t: "roster.delta",
    baseRevision: 5,
    revision: 6,
    sessionMetadata: { upsert: [{ id: "session-a" }] },
  });

  const [tab] = updated.tabs;
  assert.equal(tab.process, "");
  assert.equal(tab.commandLine, "");
  assert.equal(tab.directory, "");
});

test("roster delta applies and clears a program status from session metadata", () => {
  const baseline = rosterFromMessage({
    state: {
      revision: 5,
      sessions: [{ id: "session-a", workspace: "workspace-a", lifecycle: "running", kind: "shell" }],
    },
  });

  const working = applyRosterDelta(baseline, {
    t: "roster.delta",
    baseRevision: 5,
    revision: 6,
    sessionMetadata: { upsert: [{ id: "session-a", programStatus: { state: "working", progress: 40 } }] },
  });
  assert.deepEqual(working.tabs[0].programStatus, { state: "working", progress: 40 });

  const cleared = applyRosterDelta(working, {
    t: "roster.delta",
    baseRevision: 6,
    revision: 7,
    sessionMetadata: { upsert: [{ id: "session-a" }] },
  });
  assert.equal(cleared.tabs[0].programStatus, null);
});

test("roster delta rejects malformed session metadata", () => {
  const baseline = rosterFromMessage({ state: { revision: 3 } });
  assert.equal(applyRosterDelta(baseline, {
    t: "roster.delta",
    baseRevision: 3,
    revision: 4,
    sessionMetadata: { upsert: [{}] },
  }), null);
});

test("roster delta rejects stale, gapped, and malformed revisions", () => {
  const baseline = rosterFromMessage({ state: { revision: 3 } });
  assert.equal(applyRosterDelta(baseline, { t: "roster.delta", baseRevision: 2, revision: 3 }), null);
  assert.equal(applyRosterDelta(baseline, { t: "roster.delta", baseRevision: 3, revision: 3 }), null);
  assert.equal(applyRosterDelta(baseline, { t: "roster.delta", baseRevision: 4, revision: 5 }), null);
  assert.equal(applyRosterDelta(baseline, { t: "roster.delta", baseRevision: 3, revision: "next" }), null);
  assert.equal(applyRosterDelta({ ...baseline, revision: null }, {
    t: "roster.delta",
    baseRevision: 0,
    revision: 1,
  }), null);
  assert.equal(applyRosterDelta(baseline, {
    t: "roster.delta",
    baseRevision: 3,
    revision: 4,
    sessions: [],
  }), null);
});

test("catalog keeps merge state on workspaces", () => {
  const catalog = buildCatalog(rosterFromMessage({
    state: {
      projects: [{ id: "project" }],
      workspaces: [{ id: "workspace", project: "project", mergeState: "merged" }],
    },
  }));
  assert.equal(catalog.workspaces[0].mergeState, "merged");
});

test("roster carries live process and directory over launch command", () => {
  const catalog = buildCatalog(rosterFromMessage({
    state: {
      projects: [{ id: "project" }],
      workspaces: [{ id: "workspace", project: "project", path: "/work/start" }],
      sessions: [{
        id: "session",
        workspace: "workspace",
        title: "Shell",
        kind: "shell",
        command: "zsh",
        process: "codex",
        directory: "/work/live",
        lifecycle: "running",
      }],
    },
  }));
  const session = catalog.sessions.get("session");
  assert.equal(session.process, "codex");
  assert.equal(session.directory, "/work/live");
  assert.equal(
    terminalTabTitle(session, { path: "/work/start" }),
    "codex · live",
  );
});

test("an Agent row is named by its own program title", () => {
  const catalog = buildCatalog(rosterFromMessage({
    state: {
      workspaces: [{ id: "workspace", project: "project", path: "/work/start" }],
      sessions: [{
        id: "session",
        workspace: "workspace",
        title: "Fix the resize race",
        kind: "claude",
        lifecycle: "running",
        directory: "/work/live",
        programStatus: { state: "working", app: "claude-code", title: "Audit the resize race" },
      }],
    },
  }));
  const session = catalog.sessions.get("session");
  assert.equal(terminalTabTitle(session, { path: "/work/start" }), "Audit the resize race");

  const custom = { ...session, customTitle: "My Agent" };
  assert.equal(terminalTabTitle(custom, { path: "/work/start" }), "My Agent");
});

test("a shell row keeps its location title whatever its program reports", () => {
  const catalog = buildCatalog(rosterFromMessage({
    state: {
      workspaces: [{ id: "workspace", project: "project", path: "/work/start" }],
      sessions: [{
        id: "session",
        workspace: "workspace",
        kind: "shell",
        lifecycle: "running",
        directory: "/work/live",
        programStatus: { state: "working", app: "terraform", title: "plan" },
      }],
    },
  }));
  const session = catalog.sessions.get("session");
  assert.equal(terminalTabTitle(session, { path: "/work/start" }), "live");
});

test("roster falls back to launch command when process is absent", () => {
  const session = workspaceTabs(buildCatalog(rosterFromMessage({
    state: {
      workspaces: [{ id: "workspace", project: "project", path: "/work/start" }],
      sessions: [{
        id: "session",
        workspace: "workspace",
        title: "Codex",
        kind: "codex",
        command: "codex",
        lifecycle: "running",
      }],
    },
  })), "workspace")[0];
  assert.equal(session.process, "codex");
  assert.equal(terminalTabTitle(session, { path: "/work/start" }), "codex · start");
});

test("integrated agent tab keeps its purpose when the foreground process is a shell", () => {
  for (const kind of ["claude", "codex", "opencode", "pi", "qoder"]) {
    assert.equal(
      terminalTabTitle(
        { title: kind, kind, process: "zsh", directory: "/work/warren" },
        {},
      ),
      `${kind} · warren`,
    );
  }
  assert.equal(
    terminalTabTitle(
      { title: "Codex", kind: "codex", process: "node", directory: "/work/warren" },
      {},
    ),
    "codex · warren",
  );
});

test("Trae preset remains a terminal purpose without Agent semantics", () => {
  assert.equal(
    terminalTabTitle(
      { title: "Trae", kind: "trae", process: "zsh", directory: "/work/warren" },
      {},
    ),
    "trae · warren",
  );
});

test("custom session titles win over derived tab titles", () => {
  assert.equal(
    terminalTabTitle(
      { title: "Codex", customTitle: "My Agent", process: "codex", directory: "/work/warren" },
      {},
    ),
    "My Agent",
  );
});

test("catalog keeps pinned workspaces and sessions first", () => {
  const catalog = buildCatalog(rosterFromMessage({
    projects: [
      { id: "project-b", name: "B", pinned: false },
      { id: "project-a", name: "A", pinned: true },
    ],
    workspaces: [
      { id: "workspace-b", project: "project-a", name: "B" },
      { id: "workspace-a", project: "project-a", name: "A", pinned: true },
    ],
    tabs: [
      { id: "tab-b", session: "session-b", workspace: "workspace-a", title: "B" },
      { id: "tab-a", session: "session-a", workspace: "workspace-a", title: "A", pinned: true },
    ],
  }));

  assert.equal(catalog.projects[0].id, "project-a");
  assert.equal(catalog.workspaces[0].id, "workspace-a");
  assert.equal(workspaceTabs(catalog, "workspace-a")[0].id, "session-a");
});

test("moveInCatalog reorders projects before a target", () => {
  const catalog = buildCatalog(rosterFromMessage({
    projects: [{ id: "project-a" }, { id: "project-b" }, { id: "project-c" }],
    workspaces: [],
  }));

  const moved = moveInCatalog(catalog, "projects", "project-c", "project-a");

  assert.deepEqual(moved.projects.map(project => project.id), [
    "project-c",
    "project-a",
    "project-b",
  ]);
});

test("moveInCatalog moves workspaces to the end of their project", () => {
  const catalog = buildCatalog(rosterFromMessage({
    projects: [{ id: "project" }],
    workspaces: [
      { id: "workspace-one", project: "project" },
      { id: "workspace-two", project: "project" },
      { id: "workspace-three", project: "project" },
    ],
  }));

  const moved = moveInCatalog(catalog, "workspaces", "workspace-one", null);

  assert.deepEqual(moved.workspaces.map(workspace => workspace.id), [
    "workspace-two",
    "workspace-three",
    "workspace-one",
  ]);
  assert.deepEqual(
    moved.workspacesByProject.get("project").map(workspace => workspace.id),
    ["workspace-two", "workspace-three", "workspace-one"],
  );
});

test("moveInCatalog is a no-op for an unknown id", () => {
  const catalog = buildCatalog(rosterFromMessage({
    projects: [{ id: "project-a" }],
    workspaces: [],
  }));

  assert.equal(moveInCatalog(catalog, "projects", "missing", null), catalog);
});

test("terminal title removes empty separators", () => {
  assert.equal(
    renderTerminalTitle("{command} — {directoryName}", { title: "Session" }),
    "Session",
  );
  assert.equal(
    renderTerminalTitle("{command} — {directoryName}", { process: "codex", directory: "/work/warren" }),
    "codex — warren",
  );
});

test("default pane title uses session, directory, and command", () => {
  assert.equal(
    renderTerminalTitle(
      defaultTitleTemplate,
      { title: "Codex", customTitle: "Generated summary", process: "codex", directory: "/work/warren" },
    ),
    "Generated summary · warren · codex",
  );
});

test("compact pane titles abbreviate parent directories and preserve full titles", () => {
  const directory = "/Users/lisongjian/Workspace/gh/abcdlsj/warren";
  assert.equal(abbreviateDirectory(directory), "/U/l/W/g/a/warren");
  assert.equal(
    renderCompactTerminalTitle(
      "{command} — {directory}",
      { process: "npm", directory },
    ),
    "npm — /U/l/W/g/a/warren",
  );
  assert.equal(
    renderTerminalTitle("{command} — {directory}", { process: "npm", directory }),
    `npm — ${directory}`,
  );
});

test("foreground command line wins over the bare process name", () => {
  assert.equal(
    renderTerminalTitle(defaultTitleTemplate, {
      title: "Shell",
      kind: "shell",
      process: "npm",
      commandLine: "npm run dev",
      directory: "/work/warren",
    }),
    "warren · npm run dev",
  );
});

test("interactive shell foreground reads as its directory", () => {
  assert.equal(
    renderCompactTerminalTitle(
      "{command} — {directory}",
      { process: "zsh", commandLine: "-zsh", directory: "/Users/lisongjian/Workspace/gh/abcdlsj/warren" },
    ),
    "/U/l/W/g/a/warren",
  );
  assert.equal(
    terminalTabTitle(
      { title: "Shell", kind: "shell", process: "zsh", commandLine: "-zsh", directory: "/work/warren" },
      {},
    ),
    "warren",
  );
});

test("compact directory titles stay within the hard limit", () => {
  const directory = `/${Array.from({ length: 40 }, (_, index) => `segment-${index}`).join("/")}`;
  const compact = abbreviateDirectory(directory);
  assert.ok(compact.length <= 32);
  assert.match(compact, /^\/.+….+$/);
});

test("compact pane titles bound every placeholder independently", () => {
  const longValue = "x".repeat(40);
  const directory = `/${Array.from({ length: 40 }, (_, index) => `segment-${index}`).join("/")}`;
  const compact = renderCompactTerminalTitle(
    "{session}~{command}~{directory}~{directoryName}~{workspace}~{branch}~{host}~{user}~{os}",
    {
      title: longValue,
      customTitle: longValue,
      process: longValue,
      directory,
    },
    {
      name: longValue,
      branch: longValue,
    },
    {
      name: longValue,
      user: longValue,
      os: longValue,
    },
  );

  const values = compact.split("~");
  assert.equal(values.length, 9);
  assert.ok(values.every(value => Array.from(value).length <= compactPlaceholderMaxLength));
});

test("terminal tab title uses directory name for interactive shells", () => {
  assert.equal(
    terminalTabTitle(
      { title: "Shell", process: "zsh", directory: "/Users/me/Workspace/warren" },
      {},
    ),
    "warren",
  );
});

test("terminal tab title shows running process alongside directory", () => {
  assert.equal(
    terminalTabTitle(
      { title: "Codex", process: "codex", directory: "/Users/me/Workspace/superset" },
      {},
    ),
    "codex · superset",
  );
});

test("terminal tab title falls back without a directory", () => {
  assert.equal(terminalTabTitle({ title: "Shell" }, {}), "Shell");
});

test("terminal tab title falls back to agent kind without a directory", () => {
  assert.equal(terminalTabTitle({ title: "Codex", kind: "codex", process: "" }, {}), "codex");
});

test("session display title prefers custom title", () => {
  assert.equal(sessionDisplayTitle({ title: "Codex", customTitle: "My Agent" }), "My Agent");
  assert.equal(sessionDisplayTitle({ title: "Codex" }), "Codex");
  assert.equal(sessionDisplayTitle({ title: "Codex", customTitle: "   " }), "Codex");
  assert.equal(sessionDisplayTitle({}), "");
});

test("HTML escaping is safe for text and attributes", () => {
  assert.equal(escapeHTML(`<a title="x">&</a>`), "&lt;a title=&quot;x&quot;&gt;&amp;&lt;/a&gt;");
});

test("settings return restores the last workspace and session", () => {
  const catalog = buildCatalog(rosterFromMessage({
    workspaces: [
      { id: "workspace-main", project: "project" },
      { id: "workspace-review", project: "project" },
    ],
    tabs: [
      { id: "tab-main", session: "session-main", workspace: "workspace-main", title: "Main" },
      { id: "tab-review", session: "session-review", workspace: "workspace-review", title: "Review" },
    ],
  }));

  const position = captureNavigationPosition({
    activeWorkspace: "workspace-review",
    activeSession: "session-review",
  });
  assert.deepEqual(restoreNavigationPosition(position, catalog), {
    workspaceID: "workspace-review",
    sessionID: "session-review",
  });
});

test("settings return keeps the workspace when its previous session disappeared", () => {
  const catalog = buildCatalog(rosterFromMessage({
    workspaces: [{ id: "workspace-main", project: "project" }],
    tabs: [],
  }));

  assert.deepEqual(
    restoreNavigationPosition({ workspaceID: "workspace-main", sessionID: "deleted" }, catalog),
    { workspaceID: "workspace-main", sessionID: null },
  );
  assert.equal(
    restoreNavigationPosition({ workspaceID: "deleted", sessionID: "deleted" }, catalog),
    null,
  );
});

test("refresh restore prefers the saved session's workspace", () => {
  const catalog = buildCatalog(rosterFromMessage({
    workspaces: [
      { id: "workspace-main", project: "project" },
      { id: "workspace-review", project: "project" },
    ],
    tabs: [
      { id: "tab-main", session: "session-main", workspace: "workspace-main", title: "Main" },
      { id: "tab-review", session: "session-review", workspace: "workspace-review", title: "Review" },
    ],
  }));

  assert.equal(
    resolveRestoredWorkspace(catalog, "workspace-main", "session-review"),
    "workspace-review",
  );
  assert.equal(
    resolveRestoredWorkspace(catalog, "workspace-main", "deleted"),
    "workspace-main",
  );
  assert.equal(
    resolveRestoredWorkspace(catalog, "deleted", "deleted"),
    "workspace-main",
  );
});

test("a roster delta keeps the Session objects it did not change", () => {
  const baseline = rosterFromMessage({
    state: {
      revision: 1,
      workspaces: [{ id: "workspace-a", project: "project-a" }],
      sessions: [
        { id: "session-a", workspace: "workspace-a", lifecycle: "running", kind: "shell" },
        { id: "session-b", workspace: "workspace-a", lifecycle: "running", kind: "shell" },
      ],
    },
  });
  const before = buildCatalog(baseline);
  const after = buildCatalog(applyRosterDelta(baseline, {
    t: "roster.delta",
    baseRevision: 1,
    revision: 2,
    sessions: { upsert: [{ id: "session-b", workspace: "workspace-a", lifecycle: "running", kind: "codex" }] },
  }));
  assert.equal(after.sessions.get("session-a"), before.sessions.get("session-a"));
  assert.notEqual(after.sessions.get("session-b"), before.sessions.get("session-b"));
  assert.equal(after.sessions.get("session-b").kind, "codex");
});

test("catalog indexes standalone directory workspaces without a project", () => {
  const catalog = buildCatalog(rosterFromMessage({
    projects: [{ id: "project-a", name: "warren", path: "/repos/warren" }],
    workspaces: [
      { id: "ws-repo", project: "project-a", kind: "root", name: "warren", path: "/repos/warren", branch: "main" },
      { id: "ws-dir", kind: "directory", name: "notes", path: "/Users/alice/notes" },
    ],
    sessions: [
      { id: "session-dir", workspace: "ws-dir", lifecycle: "running", title: "Shell" },
    ],
  }));

  assert.equal(catalog.workspacesByProject.get("project-a").length, 1);
  assert.equal(catalog.workspacesByProject.has(undefined), false);
  assert.equal(catalog.standaloneWorkspaces.length, 1);
  assert.equal(catalog.standaloneWorkspaces[0].id, "ws-dir");
  assert.equal(workspaceTabs(catalog, "ws-dir")[0].id, "session-dir");
});
