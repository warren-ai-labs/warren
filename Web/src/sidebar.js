import {
  activityMarkTier,
  resolveActivityMark,
} from "./activity.js";
import { resolveProgramStatusMark } from "./program-status.js";
import { sessionProvider } from "./search.js";
import { terminalTabTitle } from "./title.js";

// Desktop-aligned flat Session Feed model (mirrors WarrenDesktopSidebarFeedView).
// Live sessions stay in place as 3-line cards with inline status badges;
// stopped sessions and idle workspaces live in the collapsible Settled drawer.

export const identityTints = [
  "#689dbc",
  "#b280ad",
  "#89ae7e",
  "#c69d6a",
  "#9189be",
  "#69b1a8",
  "#bb857c",
  "#91a06f",
];

/// The tint a Project wears, matching WarrenDesktopProjectAvatar:
/// a 32-bit FNV-1a hash of the Project's ID over its UTF-8 bytes.
export function identityTint(identity) {
  let hash = 2166136261;
  for (const byte of new TextEncoder().encode(String(identity ?? ""))) {
    hash = Math.imul(hash ^ byte, 16777619) >>> 0;
  }
  return identityTints[hash % identityTints.length];
}

/// The monogram a Project or Host tile carries (1 or 2 alphanumeric characters).
export function monogram(name, length = 1) {
  const cleaned = String(name || "").trim();
  const letters = cleaned.match(/[\p{L}\p{N}]/gu);
  if (!letters || !letters.length) return "·";
  return letters.slice(0, Math.max(1, length)).join("").toUpperCase();
}

function parseTimestamp(value) {
  if (!value) return null;
  if (typeof value === "number") return Number.isFinite(value) ? value : null;
  const parsed = Date.parse(value);
  return Number.isFinite(parsed) ? parsed : null;
}

/// Relative age matching WarrenDesktopActivityAge:
/// `now`, `5m`, `2h`, `3d`, `2w`, and `Oct 3` / `Oct 3, 2025` past five weeks.
export function formatRelativeAge(timestamp, now = Date.now()) {
  const ts = parseTimestamp(timestamp);
  if (ts === null) return "";
  const seconds = Math.max(0, (now - ts) / 1000);
  const minute = 60;
  const hour = 60 * minute;
  const day = 24 * hour;
  const week = 7 * day;
  if (seconds < minute) return "now";
  if (seconds < hour) return `${Math.floor(seconds / minute)}m`;
  if (seconds < day) return `${Math.floor(seconds / hour)}h`;
  if (seconds < week) return `${Math.floor(seconds / day)}d`;
  if (seconds < 6 * week) return `${Math.floor(seconds / week)}w`;
  const date = new Date(ts);
  const nowDate = new Date(now);
  const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  const monthDay = `${months[date.getMonth()]} ${date.getDate()}`;
  return date.getFullYear() === nowDate.getFullYear()
    ? monthDay
    : `${monthDay}, ${date.getFullYear()}`;
}

/// Resolves the quiet inline status badge kind for a Session feed card,
/// mirroring WarrenDesktopSidebarFeedItem.statusKind.
export function feedStatusKind(session = {}, workspace = null) {
  const agentMark = resolveActivityMark(session.agentStatus);
  const programMark = agentMark ? null : resolveProgramStatusMark(session.programStatus);
  const mark = agentMark || programMark;
  const activity = String(session.agentStatus?.activity || "").toLowerCase();

  if (mark === "failed" || activity === "failed") {
    return { kind: "failed" };
  }
  if (mark && activityMarkTier(mark) === "actionable") {
    return { kind: "waiting" };
  }
  if (activity === "blocked") {
    return { kind: "waiting" };
  }
  if (mark === "working" || activity === "working") {
    return { kind: "working" };
  }
  if (mark === "ready" || activity === "ready") {
    return { kind: "done" };
  }
  const ts = parseTimestamp(session.activityUpdatedAt)
    ?? parseTimestamp(session.updatedAt)
    ?? parseTimestamp(session.createdAt)
    ?? parseTimestamp(workspace?.lastActiveAt);
  return { kind: "age", timestamp: ts };
}

/// Prominence rule matching WarrenDesktopSidebarFeedItem.isReceded:
/// - Selected, working, and waiting cards stay prominent in place.
/// - `done` and `failed` stay prominent while unread and recede once acknowledged.
/// - Idle (`age`) cards recede so active work stands out without moving rows.
export function isFeedItemReceded({ isSelected, statusKind, acknowledgedLifecycle = null }) {
  if (isSelected) return false;
  switch (statusKind.kind) {
    case "working":
    case "waiting":
      return false;
    case "done":
      return acknowledgedLifecycle === "ready";
    case "failed":
      return acknowledgedLifecycle === "failed";
    default:
      return true;
  }
}

export function matchesFeedQuery(item, rawQuery = "") {
  const query = String(rawQuery || "").trim().toLowerCase();
  if (!query) return true;
  const haystacks = [
    item.title,
    item.project?.name,
    item.workspace?.name,
    item.workspace?.path,
    item.workspace?.branch,
    item.provider,
  ];
  return haystacks.some(value => value && String(value).toLowerCase().includes(query));
}

function sessionSortTimestamp(session, workspace) {
  return parseTimestamp(session.activityUpdatedAt)
    ?? parseTimestamp(session.updatedAt)
    ?? parseTimestamp(session.createdAt)
    ?? parseTimestamp(workspace?.lastActiveAt)
    ?? 0;
}

/// Projects the catalog into Desktop's Session Feed buckets:
/// - `feed`: live sessions sorted by pinned -> most recent activity -> title
/// - `settled`: stopped sessions
/// - `idleWorkspaces`: workspaces with no live sessions, sorted by lastActiveAt desc
export function buildFeedItems(
  catalog,
  { activeSessionID = null, activeWorkspaceID = null, acknowledgments = {}, query = "" } = {},
) {
  const feed = [];
  const settled = [];
  const liveWorkspaceIDs = new Set();

  const projectsByID = catalog?.projectsByID || new Map();
  const workspacesByID = new Map((catalog?.workspaces || []).map(w => [w.id, w]));

  for (const session of catalog?.tabs || []) {
    const workspace = workspacesByID.get(session.workspace) || null;
    const project = workspace ? projectsByID.get(workspace.project) || null : null;
    const isStopped = Boolean(session.lifecycle && session.lifecycle !== "running");
    const isSelected = Boolean(activeSessionID && session.id === activeSessionID);
    const title = terminalTabTitle(session, workspace || {});
    const isDirectoryWorkspace = workspace?.kind === "directory" || (workspace && !workspace.project);
    const branch = workspace?.branch
      || (isDirectoryWorkspace ? (workspace.path || workspace.name || "") : (workspace?.name || "main"));
    const provider = sessionProvider(session);
    const statusKind = feedStatusKind(session, workspace);
    const acknowledgedLifecycle = acknowledgments[session.id] ?? null;
    const receded = isFeedItemReceded({ isSelected, statusKind, acknowledgedLifecycle });
    const sortTime = sessionSortTimestamp(session, workspace);

    const item = {
      id: session.id,
      session,
      workspace,
      project,
      title,
      branch,
      provider,
      statusKind,
      isSelected,
      isReceded: receded,
      pinned: Boolean(session.pinned),
      sortTime,
    };

    if (!isStopped && workspace) {
      liveWorkspaceIDs.add(workspace.id);
    }
    if (!matchesFeedQuery(item, query)) continue;
    if (isStopped) {
      settled.push(item);
    } else {
      feed.push(item);
    }
  }

  const sortFeed = (lhs, rhs) => {
    if (lhs.pinned !== rhs.pinned) return lhs.pinned ? -1 : 1;
    if (lhs.sortTime !== rhs.sortTime) return rhs.sortTime - lhs.sortTime;
    return lhs.title.localeCompare(rhs.title, undefined, { sensitivity: "base" });
  };
  feed.sort(sortFeed);
  settled.sort(sortFeed);

  const idleWorkspaces = [];
  for (const workspace of catalog?.workspaces || []) {
    if (liveWorkspaceIDs.has(workspace.id)) continue;
    const project = projectsByID.get(workspace.project) || null;
    const isDirectoryWorkspace = workspace.kind === "directory" || !workspace.project;
    const label = workspace.branch
      || (isDirectoryWorkspace ? (workspace.name || workspace.path || "") : (workspace.name || "main"));
    const item = {
      id: workspace.id,
      workspace,
      project,
      title: label,
      branch: label,
      isSelected: Boolean(activeWorkspaceID && workspace.id === activeWorkspaceID && !activeSessionID),
      sortTime: parseTimestamp(workspace.lastActiveAt) ?? parseTimestamp(workspace.createdAt) ?? 0,
    };
    if (!matchesFeedQuery(item, query)) continue;
    idleWorkspaces.push(item);
  }
  idleWorkspaces.sort((lhs, rhs) => rhs.sortTime - lhs.sortTime);

  return { feed, settled, idleWorkspaces };
}
