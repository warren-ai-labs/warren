export function rosterFromMessage(message = {}) {
  const source = isRecord(message?.state) ? message.state : message;
  const sessions = Array.isArray(source?.sessions) ? source.sessions : null;
  const tabs = sessions
    ? sessions
      .filter(session => session?.lifecycle === "running")
      .map(sessionToTab)
      .filter(Boolean)
    : arrayOrEmpty(source?.tabs);
  return normalizeRoster({
    revision: normalizeRevision(source?.revision),
    schema: source?.schema,
    host: isRecord(source?.host) ? source.host : {},
    projects: arrayOrEmpty(source?.projects),
    workspaces: arrayOrEmpty(source?.workspaces),
    tabs,
  });
}

/**
 * Applies one Host `roster.delta` event to the last authoritative snapshot.
 * A null result means the delta cannot be safely applied (missing revision,
 * malformed entity data, or a revision gap); callers should request a full
 * roster in that case instead of presenting a partial catalog.
 */
export function applyRosterDelta(roster, message = {}) {
  if (!isRecord(roster) || message?.t !== "roster.delta") return null;
  const current = normalizeRoster(roster);
  const baseRevision = normalizeRevision(message.baseRevision);
  const revision = normalizeRevision(message.revision);
  if (current.revision === null || baseRevision === null || revision === null
    || current.revision !== baseRevision || revision <= baseRevision) {
    return null;
  }

  const entityKeys = ["projects", "workspaces", "sessions"];
  const entityIDs = {
    projects: value => value?.id,
    workspaces: value => value?.id,
    sessions: value => value?.id,
  };
  if (Object.prototype.hasOwnProperty.call(message, "host") && !isRecord(message.host)) {
    return null;
  }
  for (const key of entityKeys) {
    if (Object.prototype.hasOwnProperty.call(message, key)
      && !validEntityChanges(message[key], entityIDs[key])) {
      return null;
    }
  }
  if (Object.prototype.hasOwnProperty.call(message, "sessions")
    && arrayOrEmpty(message.sessions.upsert).some(value => typeof value.lifecycle !== "string")) {
    return null;
  }
  if (Object.prototype.hasOwnProperty.call(message, "sessionMetadata")
    && !validSessionMetadataChanges(message.sessionMetadata)) {
    return null;
  }

  const sessionChanges = normalizeSessionChanges(message.sessions);
  const tabs = applyEntityChanges(current.tabs, sessionChanges, value => value?.session);
  return normalizeRoster({
    ...current,
    revision,
    schema: current.schema,
    host: isRecord(message.host) ? message.host : current.host,
    projects: applyEntityChanges(current.projects, message.projects, value => value?.id),
    workspaces: applyEntityChanges(current.workspaces, message.workspaces, value => value?.id),
    tabs: applySessionMetadata(tabs, message.sessionMetadata),
  });
}

/**
 * Applies a live agent status without waiting for the next roster snapshot.
 * The catalog keeps the raw tab list and all derived indexes coherent so
 * every navigation surface observes the same status immediately.
 */
export function updateSessionAgentStatus(catalog, sessionID, agentStatus) {
  if (!catalog.sessions.has(sessionID)) return catalog;
  const tabs = catalog.tabs.map(tab => (
    tab.session === sessionID ? { ...tab, agentStatus } : tab
  ));
  return buildCatalog({
    revision: catalog.revision,
    schema: catalog.schema,
    host: catalog.host,
    projects: catalog.projects,
    workspaces: catalog.workspaces,
    tabs,
  });
}

// Roster deltas and status updates keep unchanged tab objects, so the
// Session derived from one is reused and views keyed on it stay put.
const sessionsByTab = new WeakMap();

function sessionForTab(tab) {
  let session = sessionsByTab.get(tab);
  if (!session) {
    session = { ...tab, id: tab.session };
    sessionsByTab.set(tab, session);
  }
  return session;
}

export function buildCatalog(input = rosterFromMessage()) {
  const roster = isRecord(input) && Array.isArray(input.tabs) ? input : rosterFromMessage(input);
  const sessions = new Map();
  const tabsByWorkspace = new Map();
  const workspacesByProject = new Map();
  const projects = arrayOrEmpty(roster.projects).sort(pinnedFirst);
  const workspaces = arrayOrEmpty(roster.workspaces).sort(pinnedFirst);
  const tabs = arrayOrEmpty(roster.tabs).sort(pinnedFirst);

  for (const tab of tabs) {
    sessions.set(tab.session, sessionForTab(tab));
    append(tabsByWorkspace, tab.workspace, tab);
  }
  const projectsByID = new Map(projects.map(project => [project.id, project]));
  const standaloneWorkspaces = [];
  for (const workspace of workspaces) {
    if (workspace.project) {
      append(workspacesByProject, workspace.project, workspace);
    } else {
      standaloneWorkspaces.push(workspace);
    }
  }

  return {
    ...roster,
    projects,
    workspaces,
    standaloneWorkspaces,
    sessions,
    tabsByWorkspace,
    workspacesByProject,
    projectsByID,
  };
}

/**
 * Returns a new catalog with one project or workspace moved before another
 * entry (or to the end when beforeID is omitted). The Host persists the same
 * order; this is the acting client's optimistic preview until the next roster
 * confirms it.
 */
export function moveInCatalog(catalog, kind, id, beforeID) {
  const sourceList = kind === "projects" ? catalog.projects : catalog.workspaces;
  const source = sourceList.findIndex(item => item.id === id);
  if (source < 0) return catalog;
  let target = sourceList.length;
  if (beforeID) {
    const before = sourceList.findIndex(item => item.id === beforeID);
    if (before >= 0) target = before;
  }
  const next = [...sourceList];
  const [moved] = next.splice(source, 1);
  if (source < target) target -= 1;
  next.splice(target, 0, moved);
  return buildCatalog({
    revision: catalog.revision,
    schema: catalog.schema,
    host: catalog.host,
    projects: kind === "projects" ? next : catalog.projects,
    workspaces: kind === "workspaces" ? next : catalog.workspaces,
    tabs: catalog.tabs,
  });
}

export function workspaceTabs(catalog, workspaceID) {
  return (catalog.tabsByWorkspace.get(workspaceID) || []).flatMap(tab => {
    const session = catalog.sessions.get(tab.session);
    if (!session) return [];
    return [{
      ...session,
      tabID: tab.id,
      title: tab.title || session.title,
      kind: tab.kind || session.kind,
    }];
  }).sort(pinnedFirst);
}

function append(map, key, value) {
  const values = map.get(key) || [];
  values.push(value);
  map.set(key, values);
}

function pinnedFirst(left, right) {
  return Number(Boolean(right.pinned)) - Number(Boolean(left.pinned));
}

function isRecord(value) {
  return Boolean(value) && typeof value === "object" && !Array.isArray(value);
}

function arrayOrEmpty(value) {
  return Array.isArray(value) ? value : [];
}

function normalizeRevision(value) {
  if (value === null || value === undefined || value === "") return null;
  return Number.isSafeInteger(value) && value >= 0 ? value : null;
}

function normalizeRoster(roster) {
  return {
    revision: normalizeRevision(roster?.revision),
    schema: Number.isSafeInteger(roster?.schema) ? roster.schema : null,
    host: isRecord(roster?.host) ? roster.host : {},
    projects: arrayOrEmpty(roster?.projects),
    workspaces: arrayOrEmpty(roster?.workspaces),
    tabs: arrayOrEmpty(roster?.tabs),
  };
}

function sessionToTab(session = {}) {
  if (!isRecord(session) || typeof session.id !== "string" || !session.id) return null;
  const tab = {
    id: session.id,
    session: session.id,
    workspace: session.workspace,
    title: session.title,
    customTitle: session.customTitle,
    kind: session.kind,
    // The Agent family the Host has bound to this Session, which differs from
    // the durable kind once a shell is promoted. Presentation needs it to name
    // the provider; the kind still says what Warren launched.
    agentProvider: session.agentProvider || "",
    command: session.command || "",
    lifecycle: session.lifecycle,
    process: session.process || session.command || "",
    commandLine: session.commandLine || "",
    directory: session.directory || "",
    // An ACP Session has no terminal; the runtime kind says so before any
    // Agent event has arrived.
    runtimeKind: session.runtimeKind || "",
    agentSessionId: session.agentSessionId || "",
    agentExecutionId: session.agentExecutionId || "",
    transcriptPath: session.transcriptPath || "",
    agentModel: session.agentModel || "",
    agentStatus: session.agentStatus || null,
    programStatus: session.programStatus || null,
    agentTurn: session.agentTurn || null,
    // The Host's one-line account of what the last completed turn did. It is
    // what a resting Agent row reads as its second line, as on the Desktop.
    resultSentence: session.resultSentence || "",
    pinned: session.pinned || false,
  };
  if (Object.prototype.hasOwnProperty.call(session, "agentHandler")) {
    tab.agentHandler = session.agentHandler || "";
  }
  // null distinguishes an older Host that omitted the field from a modern
  // Host's explicit empty capability set.
  if (Object.prototype.hasOwnProperty.call(session, "agentCapabilities")) {
    tab.agentCapabilities = Array.isArray(session.agentCapabilities)
      ? [...session.agentCapabilities]
      : [];
  }
  return tab;
}

function normalizeSessionChanges(changes) {
  if (!isRecord(changes)) return null;
  const upsert = [];
  const remove = new Set(arrayOrEmpty(changes.remove).filter(value => typeof value === "string"));
  for (const value of arrayOrEmpty(changes.upsert)) {
    const id = typeof value?.id === "string" ? value.id : "";
    if (!id) continue;
    if (value.lifecycle !== "running") {
      remove.add(id);
      continue;
    }
    const tab = sessionToTab(value);
    if (tab) upsert.push(tab);
  }
  return {
    upsert,
    remove: [...remove],
    order: Array.isArray(changes.order)
      ? changes.order.filter(value => typeof value === "string")
      : undefined,
  };
}

function applyEntityChanges(current, changes, id) {
  if (!isRecord(changes)) return arrayOrEmpty(current);
  const valuesByID = new Map();
  for (const value of arrayOrEmpty(current)) {
    const valueID = id(value);
    if (typeof valueID === "string" && valueID) valuesByID.set(valueID, value);
  }
  for (const value of arrayOrEmpty(changes.upsert)) {
    const valueID = id(value);
    if (typeof valueID === "string" && valueID) valuesByID.set(valueID, value);
  }
  for (const valueID of arrayOrEmpty(changes.remove)) {
    if (typeof valueID === "string") valuesByID.delete(valueID);
  }

  const result = [];
  const emitted = new Set();
  const appendID = valueID => {
    if (!valuesByID.has(valueID) || emitted.has(valueID)) return;
    emitted.add(valueID);
    result.push(valuesByID.get(valueID));
  };
  if (Array.isArray(changes.order)) changes.order.forEach(appendID);
  arrayOrEmpty(current).forEach(value => appendID(id(value)));
  arrayOrEmpty(changes.upsert).forEach(value => appendID(id(value)));
  return result;
}

/**
 * Validates a high-frequency session metadata delta. An omitted field means
 * empty, so the client clears it rather than keeping the previous value.
 */
function validSessionMetadataChanges(changes) {
  if (!isRecord(changes)) return false;
  if (changes.upsert !== undefined && !Array.isArray(changes.upsert)) return false;
  return arrayOrEmpty(changes.upsert).every(value => (
    isRecord(value) && typeof value.id === "string" && value.id.length > 0
  ));
}

function applySessionMetadata(tabs, changes) {
  if (!isRecord(changes) || !Array.isArray(changes.upsert) || changes.upsert.length === 0) {
    return tabs;
  }
  const byID = new Map();
  for (const change of changes.upsert) {
    if (typeof change?.id === "string" && change.id) byID.set(change.id, change);
  }
  if (byID.size === 0) return tabs;
  return arrayOrEmpty(tabs).map(tab => {
    const change = byID.get(tab.session);
    if (!change) return tab;
    return {
      ...tab,
      process: change.process || "",
      commandLine: change.commandLine || "",
      directory: change.directory || "",
      // The OSC 7501 projection rides the metadata channel because a program
      // may report on every progress tick. Omitted means cleared.
      programStatus: change.programStatus || null,
    };
  });
}

function validEntityChanges(changes, id) {
  if (!isRecord(changes)) return false;
  if (changes.upsert !== undefined && !Array.isArray(changes.upsert)) return false;
  if (changes.remove !== undefined && !Array.isArray(changes.remove)) return false;
  if (changes.order !== undefined && !Array.isArray(changes.order)) return false;
  if (arrayOrEmpty(changes.upsert).some(value => {
    if (!isRecord(value)) return true;
    const valueID = id(value);
    return typeof valueID !== "string" || !valueID;
  })) return false;
  if (arrayOrEmpty(changes.remove).some(value => typeof value !== "string" || !value)) return false;
  if (arrayOrEmpty(changes.order).some(value => typeof value !== "string" || !value)) return false;
  return true;
}
