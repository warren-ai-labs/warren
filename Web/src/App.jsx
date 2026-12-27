import { lazy, Suspense, useCallback, useEffect, useMemo, useRef, useState } from "react";
import { Terminal } from "@xterm/xterm";
import { FitAddon } from "@xterm/addon-fit";
import { SearchAddon } from "@xterm/addon-search";
import { Unicode11Addon } from "@xterm/addon-unicode11";
import { WebglAddon } from "@xterm/addon-webgl";
import "@xterm/xterm/css/xterm.css";
import "./style.css";

import {
  applyRosterDelta,
  buildCatalog,
  rosterFromMessage,
  workspaceTabs,
} from "./catalog.js";
import {
  ConnectionPresenter,
  WarrenConnection,
  appHeartbeatCapability,
  agentCapabilities,
  agentCausationCapability,
  connectionErrorDetail,
  connectionSettling,
  hostOfflineDetail,
  hostWaitCopyDelayMs,
  rejectPendingRequests,
  waitingForHostMessage,
} from "./connection.js";
import {
  captureNavigationPosition,
  createNavigationMemory,
  rememberNavigation,
  resolveNavigationTarget,
  resolveProjectWorkspace,
  resolveRestoredWorkspace,
  restoreNavigationPosition,
  resolveWorkspaceSession,
} from "./navigation.js";
import { openRemoteLink, parseAuthInput, runtime, serviceWorkerURL, tokenReady, webSocketURL, hasRelayHostID, hasRelayInviteID } from "./runtime.js";
import {
  automaticSessionKind,
  defaultHiddenSessionPresetKinds,
  defaultSessionPresetOrder,
  defaultPresetCommands,
  loadHiddenSessionPresetKinds,
  loadSessionPresetOrder,
  moveSessionPreset,
  orderedSessionPresets,
  releaseWorkspaceSession,
  reserveWorkspaceSession,
  sessionPresets,
  isAgentSession as isSupportedAgentSession,
  shouldAttachCreatedSession,
  visibleSessionPresets,
} from "./session.js";
import {
  defaultTitleTemplate,
  renderCompactTerminalTitle,
  renderTerminalTitle,
  sessionDisplayTitle,
  titlePlaceholders,
} from "./title.js";
import {
  attachTerminalMessage,
  fitTerminalToHost,
  terminalSize,
  waitForTerminalFont,
} from "./terminal.js";
import { encodeInput } from "./wire.js";
import {
  AgentMessageQueue,
  agentAttachmentReference,
  agentLaunchCommand,
  defaultAgentLaunchCommand,
  agentQueueKey,
  encodeAgentAttachmentChunk,
  loadAgentQueue,
  mergeAgentEvents,
  retireEchoedAgentMessages,
  projectAgentControlState,
  removeAgentDraft,
  removeAgentQueue,
  saveAgentQueue,
  validateAgentAttachment,
} from "./agent.js";
import {
  agentReplicaNamespace,
  clearAgentStream,
  saveAgentEventsForStream,
  installAgentHistoryBoundary,
  loadRecentAgentEventsForStream,
  getAgentSyncState,
} from "./agent-store.js";
import {
  classifyEmptyAgentHistoryPage,
  isTransientAgentStreamError,
  nextAgentGapAfterSequence,
  shouldResetLocalAgentStream,
} from "./agent-sync.js";
import { AgentView } from "./agent.jsx";
import { isACPSession } from "./conversation.js";
import {
  AgentCompletionEventChannel,
  AgentCompletionSound,
  AgentTurnCompletionTracker,
  loadAgentCompletionSoundEnabled,
  saveAgentCompletionSoundEnabled,
} from "./notifications.js";

function supportsSessionAgentCapability(catalog, connectionCapabilities, sessionID, capability) {
  if (!connectionCapabilities?.has(capability)) return false;
  const session = catalog?.sessions?.get?.(sessionID);
  if (!session || !Array.isArray(session.agentCapabilities)) return true;
  return session.agentCapabilities.includes(capability);
}

function sessionAgentCapabilities(catalog, connectionCapabilities, sessionID) {
  const session = catalog?.sessions?.get?.(sessionID);
  if (!session || !Array.isArray(session.agentCapabilities)) {
    return [...(connectionCapabilities || [])];
  }
  return session.agentCapabilities.filter(capability => connectionCapabilities?.has(capability));
}
const FileDiffHost = lazy(() => import("./filediff.jsx").then(module => ({ default: module.FileDiffHost })));
import { handleUnixTextEditingKey, InputQueue, MobileInputDeduper } from "./input.js";
import { sessionTargetLabel } from "./presentation.js";
import { OutputBatcher } from "./output.js";
import { decodeFrame, isBinaryEnvelope } from "./wire.js";
import { useKeyboardInset } from "./keyboard.js";
import { mobileMoreMenuItems, projectMenuItems, sessionMenuItems, workspaceMenuItems } from "./contextmenu.js";
import {
  isShellHistorySession,
  normalizeShellCommandList,
  normalizeShellCommandOutput,
} from "./shell-commands.js";
import { ShellHistoryPanel } from "./shell-history.jsx";
import {
  acknowledgeActivity,
  loadActivityAcknowledgments,
  reconcileActivityAcknowledgments,
  saveActivityAcknowledgments,
} from "./activity.js";
import {
  ActivityAcknowledgmentsContext,
  ConfirmationDialog,
  EmptyTerminal,
  ContextMenu,
  InstallHint,
  MobileShell,
  MobileKeys,
  SearchPanel,
  SessionSheet,
  SettingsPage,
  Sidebar,
  TerminalSearch,
  TextInputDialog,
  TopBar,
  TransientFeedback,
  WelcomeScreen,
  WorktreeImportDialog,
} from "./components.jsx";
import {
  actionableSessionCount,
  isAppleMobileWebKit,
  isStandaloneDisplay,
  readInstallHintDismissedAt,
  requestPersistentStorage,
  shouldOfferInstallHint,
  syncAppBadge,
  writeInstallHintDismissedAt,
} from "./pwa.js";
import { GitPanel } from "./gitpanel.jsx";
import { loadGitPanelUI, saveGitPanelUI, gitPanelUIFileView } from "./gitui.js";
import {
  hasNavigationQuery,
  navigationLocationKey,
  replaceNavigationQuery,
  uiStateFromQuery,
} from "./urlstate.js";
import { enableTerminalTouchScroll } from "./touch.js";

const storageKeys = {
  activeWorkspace: "warren.activeWorkspace",
  activeSession: "warren.activeSession",
  navigationMemory: "warren.navigationMemory",
  fontFamily: "warren.terminalFontFamily",
  fontSize: "warren.terminalFontSize",
  titleTemplate: "warren.terminalTitleTemplate",
  presetCommands: "warren.presetCommands",
  presetOrder: "warren.presetOrder",
  hiddenPresets: "warren.hiddenPresets",
  theme: "warren.theme",
};

// How often the open git panel re-fetches remote refs while it stays visible.
const GIT_PANEL_POLL_MS = 5 * 60_000;
// A request can outlive a healthy WebSocket when the Host is busy or has
// stopped processing control messages. Keep every UI pending state finite so
// callers receive an actionable failure instead of a permanent spinner.
const REQUEST_TIMEOUT_MS = 30_000;

const defaultFontFamily = 'ui-monospace, "SFMono-Regular", Menlo, Consolas, monospace';
const defaultFontSize = matchMedia("(max-width: 767px)").matches ? 12 : 13;
// The Desktop's dark and Ember Paper light terminal palettes, so a Session
// looks the same in either client and follows the active appearance.
const darkTerminalTheme = {
  background: "#0b0b0b",
  foreground: "#ededed",
  cursor: "#e07850",
  cursorAccent: "#0b0b0b",
  selectionBackground: "rgba(224, 120, 80, 0.25)",
  black: "#0b0b0b",
  red: "#dc6b6b",
  green: "#7ec699",
  yellow: "#e5c07b",
  blue: "#61afef",
  magenta: "#c678dd",
  cyan: "#56b6c2",
  white: "#ededed",
  brightBlack: "#5c5c5c",
  brightRed: "#e88888",
  brightGreen: "#98d1a8",
  brightYellow: "#ecd08f",
  brightBlue: "#7ec0f5",
  brightMagenta: "#d494e6",
  brightCyan: "#73c7d3",
  brightWhite: "#ffffff",
};
const lightTerminalTheme = {
  background: "#ffffff",
  foreground: "#1c1917",
  cursor: "#b7522c",
  cursorAccent: "#ffffff",
  selectionBackground: "rgba(183, 82, 44, 0.22)",
  black: "#1c1917",
  red: "#b3261e",
  green: "#2f7d51",
  yellow: "#8a5a00",
  blue: "#1c6fb8",
  magenta: "#85467f",
  cyan: "#2a7b72",
  white: "#e2ddd9",
  brightBlack: "#6e6863",
  brightRed: "#c93b3b",
  brightGreen: "#3c8f60",
  brightYellow: "#9c6808",
  brightBlue: "#2b7fd1",
  brightMagenta: "#9a5794",
  brightCyan: "#348e84",
  brightWhite: "#ffffff",
};
const pendingInputLimit = 64 * 1024;
const terminalRecoveryTimeoutMs = 15_000;
const darkTerminalSearchDecorations = {
  matchBackground: "#3a3837",
  matchOverviewRuler: "#f59e0b",
  activeMatchBackground: "#e07850",
  activeMatchColorOverviewRuler: "#e07850",
};
const lightTerminalSearchDecorations = {
  matchBackground: "#ebe7e3",
  matchOverviewRuler: "#8a5a00",
  activeMatchBackground: "#e5b8a4",
  activeMatchColorOverviewRuler: "#b7522c",
};
const isCoarsePointer = () => (
  typeof window.matchMedia === "function"
    ? window.matchMedia("(pointer: coarse)").matches
    : false
);
const previewSession = {
  title: "Claude",
  process: "claude",
  directory: "/Users/me/Workspace/warren",
  kind: "claude",
};
const previewWorkspace = {
  name: "warren",
  branch: "main",
  path: "/Users/me/Workspace/warren",
};

// One shared empty list, so a Session without Agent rows does not hand the
// transcript a new array on every render.
const EMPTY_LIST = Object.freeze([]);

function clearPendingRequest(pending, id) {
  if (!id) return;
  const handler = pending.get(id);
  if (handler?.timer !== undefined && handler?.timer !== null) {
    clearTimeout(handler.timer);
  }
  pending.delete(id);
}

/// Applies one persisted live Agent batch to the per-Session state, exactly
/// as if it had been its own state update.
function applyAgentBatch(previous, batch) {
  const { sessionID, streamID, executionID, incoming, replicaState } = batch;
  const current = previous[sessionID] || {};
  const streamChanged = current.streamId && current.streamId !== streamID;
  const merged = mergeAgentEvents(streamChanged ? [] : (current.events || []), incoming);
  const control = projectAgentControlState(merged, streamChanged ? {} : current);
  return {
    ...previous,
    [sessionID]: {
      ...current,
      streamId: streamID,
      executionId: executionID,
      events: merged,
      ...control,
      headSequence: Math.max(Number(current.headSequence) || 0, replicaState.headSequence),
      contiguousThrough: replicaState.contiguousThrough,
      historyLoaded: true,
    },
  };
}

export default function App() {
  const [catalog, setCatalog] = useState(() => buildCatalog());
  const [activeWorkspace, setActiveWorkspace] = useState(() => localStorage.getItem(storageKeys.activeWorkspace));
  const [activeSession, setActiveSession] = useState(() => localStorage.getItem(storageKeys.activeSession));
  const [navigationMemory, setNavigationMemory] = useState(() => loadNavigationMemory());
  // Completions this person has already read here (DESIGN.md §8.2.6).
  const [activityAcknowledgments, setActivityAcknowledgments] = useState(
    () => loadActivityAcknowledgments(localStorage, webSocketURL()),
  );
  const [attachedSession, setAttachedSession] = useState(null);
  // Transport readiness and presentation readiness are deliberately separate.
  // The daemon acknowledges a subscription before it sends the atomic state;
  // accepting input at that point keeps PTY interaction responsive, while the
  // neutral overlay remains in place until the snapshot and its live tail have
  // rendered completely.
  const [terminalReadySession, setTerminalReadySession] = useState(null);
  const [hasNewTerminalOutput, setHasNewTerminalOutput] = useState(false);
  const [fontFamily, setFontFamily] = useState(() => localStorage.getItem(storageKeys.fontFamily) || defaultFontFamily);
  const [fontSize, setFontSize] = useState(() => Number(localStorage.getItem(storageKeys.fontSize)) || defaultFontSize);
  const [titleTemplate, setTitleTemplate] = useState(() => localStorage.getItem(storageKeys.titleTemplate) || defaultTitleTemplate);
  const [themePreference, setThemePreference] = useState(() => {
    const stored = localStorage.getItem(storageKeys.theme);
    return stored === "light" || stored === "dark" || stored === "system" ? stored : "system";
  });
  const systemLight = useMediaQuery("(prefers-color-scheme: light)");
  const resolvedTheme = themePreference === "light" || (themePreference === "system" && systemLight) ? "light" : "dark";
  const resolvedThemeRef = useRef(resolvedTheme);
  resolvedThemeRef.current = resolvedTheme;
  useEffect(() => {
    document.documentElement.dataset.theme = resolvedTheme;
    const meta = document.querySelector('meta[name="theme-color"]');
    if (meta) meta.setAttribute("content", resolvedTheme === "light" ? "#ffffff" : "#0b0b0b");
    try {
      localStorage.setItem(storageKeys.theme, themePreference);
    } catch {
      // Theme preference persistence is optional in private browsing.
    }
  }, [resolvedTheme, themePreference]);
  const [presetCommands, setPresetCommands] = useState(() => loadPresetCommands());
  const [presetOrder, setPresetOrder] = useState(() => loadPresetOrder());
  const [hiddenPresets, setHiddenPresets] = useState(() => loadHiddenPresets());
  const [autoOpenShell, setAutoOpenShell] = useState(false);
  const [autoStartAI, setAutoStartAI] = useState(false);
  const [openaiBaseURL, setOpenaiBaseURL] = useState("");
  const [openaiModel, setOpenaiModel] = useState("");
  const [openaiTitleEnabled, setOpenaiTitleEnabled] = useState(false);
  const [agentCompletionSoundEnabled, setAgentCompletionSoundEnabled] = useState(() => (
    loadAgentCompletionSoundEnabled()
  ));
  const [connectionStatus, setConnectionStatus] = useState({ message: "Connecting…", online: false });
  // What the user is told, which is not the same as what the transport is
  // doing: a sub-second flap stays invisible, a confirmed loss is named.
  const [connectionPresentation, setConnectionPresentation] = useState(
    { state: connectionSettling, detail: "" },
  );
  const [feedback, setFeedback] = useState(null);
  const [pendingSessionID, setPendingSessionID] = useState(null);
  const [creatingSessionKind, setCreatingSessionKind] = useState(null);
  const [creatingWorkspaceIDs, setCreatingWorkspaceIDs] = useState(() => new Set());
  const [focusedSessionID, setFocusedSessionID] = useState(null);
  const [emptyOverride, setEmptyOverride] = useState(null);
  // Whether this browser arrived holding a link. Without one the Welcome
  // screen explains where links come from; with one that stopped working it
  // says so instead.
  const [credentialAtLaunch] = useState(() => runtime.usesControlPlane || Boolean(runtime.token));
  const [hostReached, setHostReached] = useState(false);
  const [installHintVisible, setInstallHintVisible] = useState(() => shouldOfferInstallHint({
    standalone: isStandaloneDisplay(),
    appleMobile: isAppleMobileWebKit(),
    dismissedAt: readInstallHintDismissedAt(),
  }));
  const [drawerOpen, setDrawerOpen] = useState(false);
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [searchOpen, setSearchOpen] = useState(false);
  const [gitOpen, setGitOpen] = useState(false);
  const gitOpenRef = useRef(false);
  const previousGitOpenRef = useRef(false);
  const [gitPanel, setGitPanel] = useState(null);
  const [gitRefreshing, setGitRefreshing] = useState(false);
  const [gitError, setGitError] = useState("");
  const gitLoadingRef = useRef(null);
  const gitLoadGenerationRef = useRef(0);
  const gitWorkspaceGenerationRef = useRef(0);
  const gitNeedsReloadRef = useRef(false);
  const [gitAction, setGitAction] = useState("");
  const [searchQuery, setSearchQuery] = useState("");
  const [terminalSearchOpen, setTerminalSearchOpen] = useState(false);
  const [commandHistoryOpen, setCommandHistoryOpen] = useState(false);
  const [commandHistorySessionID, setCommandHistorySessionID] = useState(null);
  const [commandHistoryLoading, setCommandHistoryLoading] = useState(false);
  const [commandHistoryError, setCommandHistoryError] = useState("");
  const [commandHistoryItems, setCommandHistoryItems] = useState([]);
  const [commandHistorySelectedID, setCommandHistorySelectedID] = useState(null);
  const [commandHistoryOutputLoading, setCommandHistoryOutputLoading] = useState(false);
  const [commandHistoryOutputError, setCommandHistoryOutputError] = useState("");
  const [commandHistoryOutputData, setCommandHistoryOutputData] = useState(null);
  // The query lives in the search field; App keeps only what a step needs,
  // so typing re-renders the field rather than all of App.
  const terminalSearchQueryRef = useRef("");
  const terminalSearchTimerRef = useRef(null);
  const [terminalSearchIndex, setTerminalSearchIndex] = useState(-1);
  const [terminalSearchCount, setTerminalSearchCount] = useState(0);
  const [terminalSearchFocusNonce, setTerminalSearchFocusNonce] = useState(0);
  const [contextMenu, setContextMenu] = useState(null);
  const [agentStateBySession, setAgentStateBySession] = useState({});
  // Agent event subscriptions belong to one authenticated WebSocket. A
  // reconnect keeps the same Host identity, so the namespace values alone
  // cannot fence late history callbacks or re-run the live subscription.
  const [agentConnectionGeneration, setAgentConnectionGeneration] = useState(0);
  const [agentQueueBySession, setAgentQueueBySession] = useState({});
  const [agentActionError, setAgentActionError] = useState("");
  const agentCapabilitiesRef = useRef(new Set());
  const agentReplicaNamespaceRef = useRef(null);
  const agentConnectionGenerationRef = useRef(0);
  // Live Agent batches arrive many times a second while an answer streams.
  // They are folded into one state update per frame, so App and the
  // transcript re-render once per paint rather than once per batch.
  const pendingAgentBatchesRef = useRef([]);
  const agentBatchFlushRef = useRef(null);
  const quarantinedAgentStreamsRef = useRef(new Set());
  const agentGapRequestsRef = useRef(new Set());
  const agentQueueRef = useRef({});
  const agentInterruptInFlightRef = useRef(new Set());
  const agentViewActiveRef = useRef(false);
  const [agentViewOverride, setAgentViewOverride] = useState(null);
  const [sessionSheetOpen, setSessionSheetOpen] = useState(false);
  const [sessionSheetInitialKind, setSessionSheetInitialKind] = useState("");
  const [worktreeImportDialog, setWorktreeImportDialog] = useState(null);
  const [renameDialog, setRenameDialog] = useState(null);
  const [deleteDialog, setDeleteDialog] = useState(null);
  const [renamePending, setRenamePending] = useState(false);
  const [deletePending, setDeletePending] = useState(false);

  const connectionRef = useRef(null);
  const mainRef = useRef(null);
  const terminalHostRef = useRef(null);
  const terminalRef = useRef(null);
  const fitAddonRef = useRef(null);
  const searchAddonRef = useRef(null);
  const webglAddonRef = useRef(null);
  const fitTimerRef = useRef(null);
  const resizeTimerRef = useRef(null);
  const pendingTerminalSizeRef = useRef(null);
  const sentTerminalSizeRef = useRef(null);
  const focusedSessionRef = useRef(null);
  const batcherRef = useRef(null);
  const recoveryAnchorRef = useRef(null);
  const recoveryTimeoutRef = useRef(null);
  const subscriptionRef = useRef({
    sessionID: null,
    status: "idle",
    generation: 0,
    requestID: null,
    cancelRequestID: null,
    attachmentID: null,
  });
  const subscriptionCleanupRef = useRef(() => {});
  const snapshotPendingRef = useRef(false);
  const recoveryApplyingRef = useRef(false);
  const pendingAtomicStateRef = useRef(null);
  const stagedRecoveryOutputRef = useRef([]);
  const messageHandlerRef = useRef(() => {});
  const connectionStateHandlerRef = useRef(() => {});
  // Names the machine in the waiting copy. Learned from a welcome, so it is
  // available on every reconnect but not on a cold first load.
  const hostNameRef = useRef("");
  const [hostName, setHostName] = useState("");
  const hostWaitCopyTimerRef = useRef(null);
  const maintenanceTimeoutRef = useRef(null);
  const feedbackTimerRef = useRef(null);
  const pendingSessionRef = useRef(null);
  // A Session switch the user asked for while the socket was down. Relay closes
  // every client route when a Host tunnel is replaced, so a click can land in a
  // sub-second gap; the intent is replayed once the next socket is authorized
  // instead of being rejected as unavailable.
  const deferredSwitchRef = useRef(null);
  // Sessions known to have no terminal before the roster says so: a just
  // created ACP Session, or one whose subscribe answered without a terminal.
  const terminalFreeSessionsRef = useRef(new Set());
  const attachSessionRef = useRef(null);
  const creatingSessionKindRef = useRef(null);
  const renamePendingRef = useRef(false);
  const deletePendingRef = useRef(false);

  const isAgentReplicaIntegrityError = error => {
    const message = String(error?.message || error || "").toLowerCase();
    return message.includes("invalid canonical agent event envelope")
      || message.includes("agent event id conflict")
      || message.includes("agent event sequence conflict");
  };

  const flushAgentBatches = useCallback(() => {
    const scheduled = agentBatchFlushRef.current;
    agentBatchFlushRef.current = null;
    if (scheduled) {
      cancelAnimationFrame(scheduled.frame);
      clearTimeout(scheduled.timer);
    }
    // A batch queued before a reconnect or a Host change is fenced exactly as
    // it was when it applied on arrival.
    const batches = pendingAgentBatchesRef.current.filter(batch => (
      agentReplicaNamespaceRef.current === batch.namespace
      && agentConnectionGenerationRef.current === batch.connectionGeneration
    ));
    pendingAgentBatchesRef.current = [];
    if (batches.length) setAgentStateBySession(previous => batches.reduce(applyAgentBatch, previous));
  }, []);

  const queueAgentBatch = useCallback(batch => {
    pendingAgentBatchesRef.current.push(batch);
    if (agentBatchFlushRef.current) return;
    // A hidden tab gets no animation frames; the timer keeps state (and the
    // completion notices that read it) moving there.
    agentBatchFlushRef.current = {
      frame: requestAnimationFrame(flushAgentBatches),
      timer: setTimeout(flushAgentBatches, 100),
    };
  }, [flushAgentBatches]);

  useEffect(() => () => {
    const scheduled = agentBatchFlushRef.current;
    if (!scheduled) return;
    cancelAnimationFrame(scheduled.frame);
    clearTimeout(scheduled.timer);
  }, []);

  const persistAgentEvents = (streamID, events, options = {}, namespace = agentReplicaNamespaceRef.current) => {
    if (!namespace || !streamID || !Array.isArray(events)) return Promise.reject(new Error("Agent replica identity is unavailable"));
    const key = JSON.stringify([namespace.hostId, namespace.accessScopeId, streamID]);
    if (quarantinedAgentStreamsRef.current.has(key)) return Promise.reject(new Error("Agent stream is quarantined"));
    const hasAuthoritativeHead = options.headSequence != null && Number.isFinite(Number(options.headSequence));
    if (events.length === 0 && !options.checkpoint && !options.historyBoundary && !hasAuthoritativeHead) return Promise.resolve();
    return saveAgentEventsForStream(namespace, streamID, events, options).catch(error => {
      // Only an immutable-envelope conflict is a stream-integrity failure.
      // IndexedDB quota/transaction errors and a temporarily unavailable
      // browser storage must remain retryable after reconnect; poisoning the
      // stream for the lifetime of the page turns a transient disk problem
      // into a permanent blank Agent timeline.
      if (isAgentReplicaIntegrityError(error)) {
        quarantinedAgentStreamsRef.current.add(key);
      }
      // A reconnect rotates the namespace object even when the Host identity
      // is unchanged. Do not let a rejected IndexedDB write from the old
      // socket surface an error in the newly authenticated UI.
      if (agentReplicaNamespaceRef.current === namespace) {
        setAgentActionError(error?.message || "Unable to persist Agent events");
      }
      throw error;
    });
  };

  const recoverAgentGap = async (sessionID, streamID, namespace) => {
    const connectionGeneration = agentConnectionGenerationRef.current;
    const key = JSON.stringify([namespace.hostId, namespace.accessScopeId, streamID, connectionGeneration]);
    if (agentGapRequestsRef.current.has(key)) return;
    agentGapRequestsRef.current.add(key);
    try {
      const initial = await getAgentSyncState(namespace, streamID);
      if (!initial || initial.contiguousThrough >= initial.headSequence) return;
      let after = Number(initial.contiguousThrough) || 0;
      let emptyGapRetries = 0;
      let didResetStaleStream = false;
      while (agentReplicaNamespaceRef.current === namespace
        && agentConnectionGenerationRef.current === connectionGeneration) {
        const result = await new Promise((resolve, reject) => {
          if (!request("agent.events.history", { streamId: streamID, afterSequence: after, beforeSequence: 0, limit: 200 }, resolve, reject)) {
            reject(new Error("Host is disconnected"));
          }
        });
        if (agentReplicaNamespaceRef.current !== namespace
          || agentConnectionGenerationRef.current !== connectionGeneration) break;
        const events = Array.isArray(result?.events) ? result.events : [];
        if (events.length === 0) {
          const decision = classifyEmptyAgentHistoryPage({
            afterSequence: after,
            pageHeadSequence: Number(result?.headSequence) || 0,
            pageRetainedFromSequence: Number(result?.retainedFromSequence) || 0,
            emptyGapRetries,
            didResetStaleStream,
          });
          if (decision.action === "reconcile") {
            await persistAgentEvents(streamID, [], {
              headSequence: decision.headSequence,
              retainedFromSequence: decision.retainedFromSequence,
            }, namespace);
            break;
          }
          if (decision.action === "reset") {
            await clearAgentStream(namespace, streamID);
            didResetStaleStream = true;
            emptyGapRetries = 0;
            setAgentStateBySession(previous => {
              const current = previous[sessionID];
              if (!current || current.streamId !== streamID) return previous;
              return { ...previous, [sessionID]: { ...current, events: [], contiguousThrough: 0, headSequence: decision.headSequence } };
            });
            if (decision.headSequence === 0) break;
            after = 0;
            continue;
          }
          if (decision.action === "boundary") {
            await installAgentHistoryBoundary(namespace, streamID, {
              retainedFromSequence: decision.retainedFromSequence,
              headSequence: decision.headSequence,
              checkpointSequence: decision.headSequence,
            });
            after = decision.retainedFromSequence - 1;
            emptyGapRetries = 0;
            continue;
          }
          if (decision.action === "retry") {
            emptyGapRetries += 1;
            await new Promise(resolve => setTimeout(resolve, decision.delayMs));
            continue;
          }
          throw new Error("Host did not return the missing Agent events");
        }
        emptyGapRetries = 0;
        const next = await persistAgentEvents(streamID, events, {
          headSequence: Number.isFinite(Number(result?.headSequence)) ? Number(result.headSequence) : null,
          retainedFromSequence: Number(result?.retainedFromSequence) || null,
          seedContiguousWindow: after === 0,
        }, namespace);
        if (agentReplicaNamespaceRef.current !== namespace
          || agentConnectionGenerationRef.current !== connectionGeneration) break;
        setAgentStateBySession(previous => {
          const current = previous[sessionID] || {};
          if (current.streamId !== streamID) return previous;
          const merged = mergeAgentEvents(current.events || [], events, { cap: false });
          return {
            ...previous,
            [sessionID]: {
              ...current,
              ...projectAgentControlState(merged, current),
              events: merged,
              contiguousThrough: next.contiguousThrough,
              headSequence: next.headSequence,
            },
          };
        });
        const nextAfter = nextAgentGapAfterSequence({
          requestedAfter: after,
          pageEvents: events,
          pageHeadSequence: Number(result?.headSequence) || 0,
          pageHasMore: Boolean(result?.hasMore),
          savedState: next,
        });
        if (nextAfter == null) break;
        after = nextAfter;
      }
    } catch (error) {
      if (agentReplicaNamespaceRef.current === namespace
        && agentConnectionGenerationRef.current === connectionGeneration
        && !isTransientAgentStreamError(error)) {
        setAgentActionError(error?.message || "Unable to recover Agent events");
      }
    } finally {
      agentGapRequestsRef.current.delete(key);
    }
  };
  const renameOperationRef = useRef(null);
  const deleteOperationRef = useRef(null);
  const gitActionRef = useRef(null);
  const focusRequestGenerationRef = useRef(0);
  const agentQueueGenerationRef = useRef(0);
  const agentMessageRequestRef = useRef(new Map());
  const agentHistoryRequestRef = useRef(new Map());
  const agentHistoryRequestSequenceRef = useRef(0);
  const agentInterruptGenerationRef = useRef(0);
  const worktreeImportInFlightRef = useRef(false);
  const worktreeLoadRequestRef = useRef(null);
  const worktreeImportRequestRef = useRef(null);
  const appStateRef = useRef({});
  const pendingRequestsRef = useRef(new Map());
  const inputSequenceRef = useRef(0);
  const rosterRef = useRef(null);
  const rosterRefreshInFlightRef = useRef(false);
  const relayRefreshInFlightRef = useRef(false);
  const fileDiffNeedsReloadRef = useRef(false);
  const creatingSessionWorkspaceIDsRef = useRef(new Set());
  const settingsLoadedRef = useRef(false);
  const inputQueueRef = useRef(null);
  const navigationBeforeSettingsRef = useRef(null);
  const autoFocusOnAttachRef = useRef(true);
  const agentTurnCompletionTrackerRef = useRef(null);
  const agentCompletionEventsRef = useRef(null);
  const agentCompletionSoundRef = useRef(null);
  const agentCompletionSoundEnabledRef = useRef(agentCompletionSoundEnabled);
  const isMobile = useMediaQuery("(max-width: 767px)");
  const orderedPresets = useMemo(() => orderedSessionPresets(presetOrder), [presetOrder]);
  const visiblePresets = useMemo(
    () => visibleSessionPresets(orderedPresets, hiddenPresets),
    [hiddenPresets, orderedPresets],
  );
  useKeyboardInset(mainRef);
  if (agentTurnCompletionTrackerRef.current === null) {
    agentTurnCompletionTrackerRef.current = new AgentTurnCompletionTracker();
  }
  if (agentCompletionEventsRef.current === null) {
    agentCompletionEventsRef.current = new AgentCompletionEventChannel();
  }
  if (agentCompletionSoundRef.current === null) {
    agentCompletionSoundRef.current = new AgentCompletionSound();
  }
  agentCompletionSoundEnabledRef.current = agentCompletionSoundEnabled;
  useEffect(() => {
    const handleKeyDown = event => {
      handleUnixTextEditingKey(event);
    };
    // Capture before component handlers so every input shares the same
    // readline vocabulary, while the xterm helper textarea opts out.
    document.addEventListener("keydown", handleKeyDown, true);
    return () => document.removeEventListener("keydown", handleKeyDown, true);
  }, []);

  useEffect(() => {
    const armSound = () => {
      void agentCompletionSoundRef.current?.arm();
    };
    window.addEventListener("pointerdown", armSound, { passive: true });
    window.addEventListener("keydown", armSound);
    return () => {
      window.removeEventListener("pointerdown", armSound);
      window.removeEventListener("keydown", armSound);
    };
  }, []);

  useEffect(() => {
    const channel = agentCompletionEventsRef.current;
    if (!channel) return undefined;
    return channel.subscribe(event => {
      if (!agentCompletionSoundEnabledRef.current) return;
      const pageIsFocused = document.visibilityState === "visible" && document.hasFocus();
      if (!pageIsFocused || appStateRef.current.activeSession !== event.sessionID) {
        void agentCompletionSoundRef.current?.play();
      }
    });
  }, []);
  const sendEncodedInput = useCallback(data => {
    const state = appStateRef.current;
    const subscription = subscriptionRef.current;
    const sessionID = state.activeSession;
    const attachmentID = subscription.attachmentID;
    if (!sessionID || subscription.sessionID !== sessionID || !attachmentID) return false;
    const payload = typeof data === "string"
      ? new TextEncoder().encode(data)
      : (data instanceof Uint8Array ? data : new Uint8Array(data || []));
    const frame = encodeInput(payload, {
      sessionID,
      attachmentID,
      sequence: inputSequenceRef.current++,
    });
    return Boolean(frame && connectionRef.current?.sendFrame(frame));
  }, []);

  if (inputQueueRef.current === null) {
    inputQueueRef.current = new InputQueue({
      limit: pendingInputLimit,
      send: sendEncodedInput,
      onSendFailure: () => connectionRef.current?.reconnectNow(),
    });
  }

  const announceFeedback = useCallback((message, kind = "success", duration = 1800) => {
    const value = String(message || "").trim();
    if (!value) return;
    if (feedbackTimerRef.current !== null) {
      clearTimeout(feedbackTimerRef.current);
      feedbackTimerRef.current = null;
    }
    setFeedback({ id: `${Date.now()}-${Math.random()}`, message: value, kind });
    if (duration > 0) {
      feedbackTimerRef.current = setTimeout(() => {
        feedbackTimerRef.current = null;
        setFeedback(null);
      }, duration);
    }
  }, []);

  const clearPendingSession = useCallback(() => {
    pendingSessionRef.current = null;
    setPendingSessionID(null);
    setFeedback(previous => previous?.kind === "pending" ? null : previous);
  }, []);

  const clearDeferredSwitch = useCallback(() => {
    const deferred = deferredSwitchRef.current;
    if (!deferred) return;
    deferredSwitchRef.current = null;
    clearTimeout(deferred.timer);
  }, []);

  // Holds a switch the transport could not carry. Losing the socket is not the
  // user's mistake and not their business for a second: the next authorized
  // socket replays the intent, and only a wait past the recovery budget is
  // reported, because by then the switch has failed rather than slipped.
  const deferSwitch = useCallback(sessionID => {
    clearDeferredSwitch();
    deferredSwitchRef.current = {
      sessionID,
      timer: setTimeout(() => {
        const deferred = deferredSwitchRef.current;
        if (!deferred || deferred.sessionID !== sessionID) return;
        deferredSwitchRef.current = null;
        if (appStateRef.current.activeSession !== sessionID) return;
        pendingSessionRef.current = null;
        setPendingSessionID(null);
        announceFeedback("Session switch unavailable", "error");
      }, terminalRecoveryTimeoutMs),
    };
  }, [announceFeedback, clearDeferredSwitch]);

  useEffect(() => () => {
    if (feedbackTimerRef.current !== null) clearTimeout(feedbackTimerRef.current);
  }, []);

  const markWorkspaceCreation = useCallback((workspaceID, active) => {
    if (!workspaceID) return;
    setCreatingWorkspaceIDs(previous => {
      const next = new Set(previous);
      if (active) next.add(workspaceID);
      else next.delete(workspaceID);
      return next;
    });
  }, []);

  const clearMaintenanceTimeout = useCallback(() => {
    if (maintenanceTimeoutRef.current !== null) {
      clearTimeout(maintenanceTimeoutRef.current);
      maintenanceTimeoutRef.current = null;
    }
  }, []);

  const clearHostWaitCopy = useCallback(() => {
    if (hostWaitCopyTimerRef.current !== null) {
      clearTimeout(hostWaitCopyTimerRef.current);
      hostWaitCopyTimerRef.current = null;
    }
  }, []);

  // One presenter for the app's lifetime. It owns the grace period, so the
  // render never has to reason about how long the transport has been down.
  // The last status the user was actually shown, held so a settling stretch can
  // keep displaying it.
  const settledConnectionRef = useRef({ message: "Connecting…", online: false });
  const presenterRef = useRef(null);
  const presenter = useCallback(() => {
    if (presenterRef.current === null) {
      presenterRef.current = new ConnectionPresenter({ onChange: setConnectionPresentation });
    }
    return presenterRef.current;
  }, []);
  useEffect(() => () => presenterRef.current?.stop(), []);

  // An authenticated socket whose welcome has not arrived is usually Relay
  // holding this client while it waits for an absent Host. Say that instead of
  // showing "Authenticating…" for the whole wait.
  const scheduleHostWaitCopy = useCallback(() => {
    clearHostWaitCopy();
    hostWaitCopyTimerRef.current = setTimeout(() => {
      hostWaitCopyTimerRef.current = null;
      const message = waitingForHostMessage(hostNameRef.current);
      setConnectionStatus(previous => (previous.online
        ? previous
        : { message, online: false }));
      // The presenter owns the banner's reason once the grace expires, so its
      // copy has to move with this one. unsettled() only rewrites the detail
      // while settling — an announced reason such as "unauthorized" is kept —
      // and it does not re-arm the deadline, so the wait is still reported on
      // the original schedule.
      presenter().unsettled(message);
    }, hostWaitCopyDelayMs);
  }, [clearHostWaitCopy, presenter]);

  const scheduleMaintenanceTimeout = useCallback(() => {
    clearMaintenanceTimeout();
    maintenanceTimeoutRef.current = setTimeout(() => {
      maintenanceTimeoutRef.current = null;
      setConnectionStatus({ message: "Reconnecting…", online: false });
    }, 10_000);
  }, [clearMaintenanceTimeout]);

  const selectedWorkspaceID = useMemo(() => {
    if (activeWorkspace && catalog.workspaces.some(workspace => workspace.id === activeWorkspace)) {
      return activeWorkspace;
    }
    return catalog.workspaces[0]?.id || null;
  }, [activeWorkspace, catalog.workspaces]);
  const selectedWorkspace = useMemo(
    () => catalog.workspaces.find(workspace => workspace.id === selectedWorkspaceID) || null,
    [catalog.workspaces, selectedWorkspaceID],
  );
  const sessionSheetTarget = useMemo(() => {
    if (!selectedWorkspace) return "";
    const projectName = catalog.projectsByID.get(selectedWorkspace.project)?.name || "";
    return sessionTargetLabel(projectName, selectedWorkspace.branch || selectedWorkspace.name || "");
  }, [catalog.projectsByID, selectedWorkspace]);
  const sessionSheetWorkspaces = useMemo(() => {
    const options = [];
    for (const project of catalog.projects) {
      const workspaces = catalog.workspacesByProject.get(project.id) || [];
      for (const workspace of workspaces) {
        options.push({
          id: workspace.id,
          label: sessionTargetLabel(project.name || "", workspace.branch || workspace.name || "") || workspace.id,
        });
      }
    }
    for (const workspace of catalog.standaloneWorkspaces || []) {
      options.push({
        id: workspace.id,
        label: workspace.name || workspace.path || workspace.id,
      });
    }
    return options;
  }, [catalog.projects, catalog.standaloneWorkspaces, catalog.workspacesByProject]);
  const tabs = useMemo(
    () => selectedWorkspaceID ? workspaceTabs(catalog, selectedWorkspaceID) : [],
    [catalog, selectedWorkspaceID],
  );
  const selectedSession = activeSession ? catalog.sessions.get(activeSession) || null : null;

  // A completion is a notice, not a state: opening the Session reads it, and
  // the record retires by itself once the Agent moves past what was read, so
  // `ready → (seen) → working → ready` lights up again. Unlisted Sessions are
  // forgotten only once a real roster has arrived.
  useEffect(() => {
    setActivityAcknowledgments(previous => {
      const reconciled = reconcileActivityAcknowledgments(previous, catalog.sessions.values(), {
        prune: catalog.revision !== null && catalog.revision !== undefined,
      });
      return selectedSession
        ? acknowledgeActivity(reconciled, selectedSession.id, selectedSession.agentStatus)
        : reconciled;
    });
  }, [catalog, selectedSession]);

  useEffect(() => {
    saveActivityAcknowledgments(localStorage, webSocketURL(), activityAcknowledgments);
  }, [activityAcknowledgments]);
  // The browser tab and the installed app's window carry the compact title,
  // as the Desktop's pane header does; "Copy" there keeps the full one.
  const paneTitle = selectedSession
    ? renderCompactTerminalTitle(titleTemplate, selectedSession, selectedWorkspace, catalog.host)
    : "";
  useEffect(() => {
    document.title = paneTitle ? `${paneTitle} — Warren` : "Warren";
  }, [paneTitle]);
  const titlePreview = renderTerminalTitle(
    titleTemplate,
    selectedSession || previewSession,
    selectedWorkspace || previewWorkspace,
    catalog.host,
  );

  appStateRef.current = {
    catalog,
    activeWorkspace: selectedWorkspaceID,
    activeSession,
    attachedSession,
    navigationMemory,
  };
  const request = useCallback((method, params = {}, onResult = null, onError = null) => {
    const id = connectionRef.current?.request(method, params);
    if (!id) return false;
    if (onResult || onError) {
      const timer = setTimeout(() => {
        const pending = pendingRequestsRef.current.get(id);
        if (!pending) return;
        pendingRequestsRef.current.delete(id);
        pending.onError?.(`${method} timed out; retry.`, {
          code: "request_timeout",
          indeterminate: true,
          requeue: true,
        });
      }, REQUEST_TIMEOUT_MS);
      pendingRequestsRef.current.set(id, { onResult, onError, timer });
    }
    return true;
  }, []);

  const requestAgent = useCallback((method, params = {}) => new Promise((resolve, reject) => {
    const sent = request(method, params, resolve, reject);
    if (!sent) reject(new Error("Connection unavailable"));
  }), [request]);

  const uploadAgentAttachments = useCallback(async (files, onProgress = () => {}) => {
    const sessionID = appStateRef.current.activeSession;
    if (!sessionID || !supportsSessionAgentCapability(appStateRef.current.catalog, agentCapabilitiesRef.current, sessionID, "agent-attachments-v1")) {
      throw new Error("This Host does not support attachments");
    }
    const ensureCurrentSession = () => {
      if (appStateRef.current.activeSession !== sessionID) {
        throw new Error("Session changed; attachment upload canceled.");
      }
    };
    const references = [];
    const executionID = appStateRef.current.catalog?.sessions?.get?.(sessionID)?.agentExecutionId || "";
    if (!executionID) throw new Error("Agent execution is not available");
    for (let index = 0; index < files.length; index += 1) {
      const file = files[index];
      const validation = validateAgentAttachment(file);
      if (!validation.ok) throw new Error(validation.error);
      let uploadID = "";
      const commandID = `attachment-${globalThis.crypto?.randomUUID?.() || `${Date.now()}-${index}`}`;
      try {
        const data = await file.arrayBuffer();
        ensureCurrentSession();
        const digest = globalThis.crypto?.subtle
          ? await globalThis.crypto.subtle.digest("SHA-256", data)
          : null;
        ensureCurrentSession();
        const sha256 = digest
          ? [...new Uint8Array(digest)].map(value => value.toString(16).padStart(2, "0")).join("")
          : "";
        const prepared = await requestAgent("agent.attachment.prepare", {
          executionId: executionID,
          commandId: commandID,
          name: file.name,
          mime: file.type,
          size: file.size,
          ...(sha256 ? { sha256 } : {}),
        });
        ensureCurrentSession();
        const attachmentID = String(prepared?.attachmentId || "").trim();
        uploadID = String(prepared?.uploadId || "").trim();
        const chunkSize = Number(prepared?.chunkSize) > 0 ? Number(prepared.chunkSize) : 256 * 1024;
        if (!attachmentID || !uploadID) throw new Error("Host returned an invalid attachment upload");
        let sentBytes = 0;
        for (let sequence = 0; sentBytes < data.byteLength || (data.byteLength === 0 && sequence === 0); sequence += 1) {
          ensureCurrentSession();
          const chunk = new Uint8Array(data, sentBytes, Math.min(chunkSize, data.byteLength - sentBytes));
          const chunkDigest = globalThis.crypto?.subtle
            ? await globalThis.crypto.subtle.digest("SHA-256", chunk)
            : null;
          const chunkSHA = chunkDigest
            ? [...new Uint8Array(chunkDigest)].map(value => value.toString(16).padStart(2, "0")).join("")
            : "";
          const chunkResult = await requestAgent("agent.attachment.chunk", {
            executionId: executionID,
            commandId: `${uploadID}-chunk-${sequence}`,
            uploadId: uploadID,
            chunk: sequence,
            length: chunk.byteLength,
            ...(chunkSHA ? { sha256: chunkSHA } : {}),
            data: encodeAgentAttachmentChunk(chunk),
          });
          ensureCurrentSession();
          if (!chunkResult?.accepted) {
            throw new Error(chunkResult?.error || "Host rejected an attachment chunk");
          }
          sentBytes += chunk.byteLength;
          onProgress(index, data.byteLength === 0 ? 1 : sentBytes / data.byteLength);
          if (data.byteLength === 0) break;
        }
        const completed = await requestAgent("agent.attachment.complete", {
          executionId: executionID,
          commandId: `${uploadID}-complete`,
          uploadId: uploadID,
          length: data.byteLength,
          ...(sha256 ? { sha256 } : {}),
        });
        ensureCurrentSession();
        if (!completed?.accepted || String(completed.attachmentId || attachmentID).trim() !== attachmentID) {
          throw new Error(completed?.error || "Host rejected attachment completion");
        }
        const reference = agentAttachmentReference({ attachmentId: attachmentID }, file);
        if (!reference) throw new Error("Host returned an invalid attachment reference");
        references.push(reference);
        onProgress(index, 1, "", reference);
      } catch (error) {
        if (uploadID) {
          try {
            await requestAgent("agent.attachment.abort", {
              executionId: executionID,
              commandId: `${uploadID}-abort`,
              uploadId: uploadID,
            });
          } catch { /* best effort */ }
        }
        onProgress(index, 0, String(error?.message || error || "Upload failed"));
        throw error;
      }
    }
    return references;
  }, [requestAgent]);

  const applyRemoteSettings = useCallback(result => {
    if (!result || typeof result !== "object") return;
    if (typeof result.autoOpenShell === "boolean") {
      setAutoOpenShell(result.autoOpenShell);
    }
    if (typeof result.autoStartAI === "boolean") {
      setAutoStartAI(result.autoStartAI);
    }
    if (typeof result.openaiBaseURL === "string") setOpenaiBaseURL(result.openaiBaseURL);
    if (typeof result.openaiModel === "string") setOpenaiModel(result.openaiModel);
    if (typeof result.openaiTitleEnabled === "boolean") setOpenaiTitleEnabled(result.openaiTitleEnabled);
  }, []);

  const loadRemoteSettings = useCallback(() => {
    if (settingsLoadedRef.current) return;
    settingsLoadedRef.current = true;
    if (!request("settings.get", {}, applyRemoteSettings, () => {
      settingsLoadedRef.current = false;
    })) {
      settingsLoadedRef.current = false;
    }
  }, [applyRemoteSettings, request]);

  const setGitOpenState = useCallback(value => {
    gitOpenRef.current = typeof value === "function" ? value(gitOpenRef.current) : value;
    setGitOpen(value);
  }, []);

  // On a phone the Git panel and the navigation drawer are both full-height
  // overlays, and the drawer must never open underneath the panel.
  const openDrawer = useCallback(() => {
    if (isMobile) setGitOpenState(false);
    setDrawerOpen(true);
  }, [isMobile, setGitOpenState]);

  const loadGitPanel = useCallback((force = false, requestedWorkspaceID = selectedWorkspaceID) => {
    const workspaceID = requestedWorkspaceID;
    if (!workspaceID || gitLoadingRef.current === workspaceID) return;
    const generation = ++gitLoadGenerationRef.current;
    gitLoadingRef.current = workspaceID;
    setGitRefreshing(true);
    setGitError("");
    // A background refresh must not erase the pending label for an explicit
    // Git mutation. The action ref is the duplicate-submission guard and is
    // intentionally authoritative while the request is in flight.
    if (!gitActionRef.current) setGitAction("");
    const finish = () => {
      if (gitLoadingRef.current === workspaceID && gitLoadGenerationRef.current === generation) {
        gitLoadingRef.current = null;
        setGitRefreshing(false);
      }
    };
    const sent = request("git.panel", { workspace: workspaceID, fetch: true, force }, result => {
      if (appStateRef.current.activeWorkspace !== workspaceID
        || gitLoadGenerationRef.current !== generation) {
        finish();
        return;
      }
      setGitPanel(result);
      finish();
    }, error => {
      if (appStateRef.current.activeWorkspace !== workspaceID
        || gitLoadGenerationRef.current !== generation) {
        finish();
        return;
      }
      setGitError(error);
      finish();
    });
    if (!sent) {
      gitNeedsReloadRef.current = true;
      setGitError("Not connected");
      finish();
    }
  }, [request, selectedWorkspaceID]);

  useEffect(() => {
    // A workspace can be left and re-entered before a Git request settles.
    // Bump the scope generation so that an old response is never mistaken for
    // the result of the newly mounted panel.
    gitWorkspaceGenerationRef.current += 1;
    gitLoadGenerationRef.current += 1;
    gitLoadingRef.current = null;
    setGitRefreshing(false);
    const action = gitActionRef.current;
    if (action && action.workspaceID !== selectedWorkspaceID) {
      // A mutation may finish after the user changes workspaces. Drop only
      // its visual gate; the request callback still carries the original
      // workspace and is ignored for the newly selected panel.
      gitActionRef.current = null;
      setGitAction("");
    }
  }, [selectedWorkspaceID]);

  useEffect(() => {
    if (!gitOpen) return;
    const timer = setInterval(() => loadGitPanel(), GIT_PANEL_POLL_MS);
    return () => clearInterval(timer);
  }, [gitOpen, loadGitPanel]);

  const runGitAction = useCallback((method, params, options = {}) => {
    const workspaceID = params?.workspace || appStateRef.current.activeWorkspace || selectedWorkspaceID;
    if (!workspaceID) return false;
    const startsInCurrentWorkspace = appStateRef.current.activeWorkspace === workspaceID;
    const showVisualState = options.visual !== false && startsInCurrentWorkspace;
    if (showVisualState && gitActionRef.current?.workspaceID === workspaceID) return false;
    const workspaceGeneration = gitWorkspaceGenerationRef.current;
    const token = { method, workspaceID, workspaceGeneration };
    const isCurrentWorkspace = () => appStateRef.current.activeWorkspace === workspaceID;
    const isCurrentOperation = () => isCurrentWorkspace()
      && gitWorkspaceGenerationRef.current === workspaceGeneration;
    if (showVisualState) {
      gitActionRef.current = token;
      setGitAction(method);
      setGitError("");
    }
    const finish = () => {
      if (gitActionRef.current !== token) return;
      gitActionRef.current = null;
      setGitAction("");
    };
    const sent = request(method, { ...params, workspace: workspaceID }, () => {
      if (!isCurrentOperation()) {
        finish();
        return;
      }
      finish();
      announceFeedback(`${gitActionLabel(method)} complete`, "success");
      loadGitPanel(false, workspaceID);
    }, error => {
      if (!isCurrentOperation()) {
        finish();
        return;
      }
      finish();
      setGitError(error);
      announceFeedback(error || `${gitActionLabel(method)} failed`, "error");
    });
    if (!sent) {
      finish();
      if (isCurrentOperation()) {
        setGitError("Not connected");
        announceFeedback("Git action unavailable while disconnected", "error");
      }
    }
    return sent;
  }, [announceFeedback, loadGitPanel, request, selectedWorkspaceID]);

  const runGitCommit = useCallback(message => {
    const workspaceID = selectedWorkspaceID || appStateRef.current.activeWorkspace;
    if (!workspaceID) return false;
    if (gitActionRef.current?.workspaceID === workspaceID) return false;
    const workspaceGeneration = gitWorkspaceGenerationRef.current;
    const token = { method: "git.commit", workspaceID, workspaceGeneration };
    gitActionRef.current = token;
    const isCurrentWorkspace = () => appStateRef.current.activeWorkspace === workspaceID;
    const isCurrentOperation = () => isCurrentWorkspace()
      && gitWorkspaceGenerationRef.current === workspaceGeneration;
    if (isCurrentWorkspace()) {
      setGitAction("git.commit");
      setGitError("");
    }
    const finish = () => {
      if (gitActionRef.current !== token) return;
      gitActionRef.current = null;
      setGitAction("");
    };
    const sent = request("git.commit", { workspace: workspaceID, message }, () => {
      if (!isCurrentOperation()) {
        finish();
        // Preserve the requested Commit & Push sequence without allowing the
        // background push to claim the newly selected workspace's UI state.
        runGitAction("git.push", { workspace: workspaceID }, { visual: false });
        return;
      }
      finish();
      announceFeedback("Commit complete", "success");
      loadGitPanel(false, workspaceID);
      runGitAction("git.push", { workspace: workspaceID });
    }, error => {
      if (!isCurrentOperation()) {
        finish();
        return;
      }
      finish();
      setGitError(error);
      announceFeedback(error || "Commit failed", "error");
    });
    if (!sent) {
      finish();
      if (isCurrentOperation()) {
        setGitError("Not connected");
        announceFeedback("Commit unavailable while disconnected", "error");
      }
    }
    return sent;
  }, [announceFeedback, loadGitPanel, request, runGitAction, selectedWorkspaceID]);

  const [fileView, setFileView] = useState(null);
  const [fileDiffMounted, setFileDiffMounted] = useState(false);
  const [fileDiff, setFileDiff] = useState({ loading: false, diff: "", content: "", error: "" });
  const fileViewKeyRef = useRef(null);
  const fileViewRef = useRef(null);
  const fileDiffRequestRef = useRef(null);
  const [gitPanelSavedUI, setGitPanelSavedUI] = useState({});
  const gitPanelUIStateRef = useRef({});
  const [fileDiffViewTab, setFileDiffViewTabState] = useState("diff");
  const [fileDiffStyle, setFileDiffStyleState] = useState("unified");
  const fileDiffViewRef = useRef({ viewTab: "diff", diffStyle: "unified" });

  const setCurrentFileView = useCallback(value => {
    if (!value) {
      fileViewKeyRef.current = null;
      fileDiffRequestRef.current = null;
      fileDiffNeedsReloadRef.current = false;
    }
    fileViewRef.current = value;
    setFileView(value);
  }, []);

  const setFileDiffViewTab = useCallback(value => {
    const next = value === "file" ? "file" : "diff";
    fileDiffViewRef.current = { ...fileDiffViewRef.current, viewTab: next };
    setFileDiffViewTabState(next);
  }, []);

  const setFileDiffStyle = useCallback(value => {
    const next = value === "split" ? "split" : "unified";
    fileDiffViewRef.current = { ...fileDiffViewRef.current, diffStyle: next };
    setFileDiffStyleState(next);
  }, []);

  const setFileDiffView = useCallback(({ viewTab, diffStyle } = {}) => {
    const narrow = typeof window !== "undefined" && window.matchMedia("(max-width: 767px)").matches;
    const next = {
      viewTab: viewTab === "file" ? "file" : "diff",
      diffStyle: diffStyle === "split" && !narrow ? "split" : "unified",
    };
    fileDiffViewRef.current = next;
    setFileDiffViewTabState(next.viewTab);
    setFileDiffStyleState(next.diffStyle);
  }, []);

  const openFileView = useCallback((change, commit = "", workspaceID = selectedWorkspaceID) => {
    setFileDiffMounted(true);
    const key = commit ? `${workspaceID}:${commit}:${change.path}` : `${workspaceID}:${change.staged ? "s" : "u"}:${change.path}`;
    const requestToken = { key, workspaceID };
    fileDiffRequestRef.current = requestToken;
    fileViewKeyRef.current = key;
    setCurrentFileView({ key, path: change.path, staged: change.staged, commit });
    setFileDiff({ loading: true, diff: "", content: "", error: "" });
    const params = { path: change.path, staged: change.staged };
    if (commit) params.commit = commit;
    const sent = request("git.diff", { workspace: workspaceID, ...params }, result => {
      if (fileViewKeyRef.current !== key || fileDiffRequestRef.current !== requestToken) return;
      fileDiffNeedsReloadRef.current = false;
      const truncatedParts = [
        result?.diffTruncated ? "diff" : "",
        result?.contentTruncated ? "file content" : "",
      ].filter(Boolean);
      const notice = truncatedParts.length > 0
        ? `Result truncated at the 16 MiB system limit: ${truncatedParts.join(" and ")}.`
        : "";
      setFileDiff({
        loading: false,
        diff: result?.diff || "",
        content: result?.content || "",
        error: "",
        notice,
      });
    }, diffError => {
      if (fileViewKeyRef.current !== key || fileDiffRequestRef.current !== requestToken) return;
      setFileDiff({ loading: false, diff: "", content: "", error: diffError });
    });
    if (!sent && fileViewKeyRef.current === key && fileDiffRequestRef.current === requestToken) {
      gitNeedsReloadRef.current = true;
      fileDiffNeedsReloadRef.current = true;
      setFileDiff({ loading: false, diff: "", content: "", error: "Not connected; the diff will retry after reconnecting." });
    }
  }, [request, selectedWorkspaceID, setCurrentFileView]);

  const persistCurrentGitUI = useCallback(workspaceID => {
    if (!workspaceID) return;
    saveGitPanelUI(localStorage, workspaceID, {
      ...gitPanelUIStateRef.current,
      viewTab: fileDiffViewRef.current.viewTab,
      diffStyle: fileDiffViewRef.current.diffStyle,
      fileView: fileViewRef.current ? gitPanelUIFileView(fileViewRef.current) : null,
    });
  }, []);

  const closeFileView = useCallback(() => {
    setCurrentFileView(null);
    persistCurrentGitUI(selectedWorkspaceID);
  }, [persistCurrentGitUI, selectedWorkspaceID, setCurrentFileView]);

  const handleGitUIChange = useCallback(ui => {
    gitPanelUIStateRef.current = ui;
    persistCurrentGitUI(selectedWorkspaceID);
  }, [persistCurrentGitUI, selectedWorkspaceID]);

  const restoreGitUIForWorkspace = useCallback(workspaceID => {
    if (!workspaceID) return;
    const snapshot = loadGitPanelUI(localStorage, workspaceID);
    gitPanelUIStateRef.current = snapshot;
    setGitPanelSavedUI(snapshot);
    setFileDiffView(snapshot);
    if (gitOpenRef.current && snapshot.fileView) {
      openFileView(snapshot.fileView, snapshot.fileView.commit || "", workspaceID);
    } else {
      setCurrentFileView(null);
    }
  }, [openFileView, setCurrentFileView, setFileDiffView]);

  useEffect(() => {
    if (gitOpen) {
      setGitPanel(null);
      loadGitPanel();
    }
  }, [gitOpen, loadGitPanel]);

  const loadAgentHistory = useCallback((sessionID, before = 0) => {
    const namespace = agentReplicaNamespaceRef.current;
    const session = appStateRef.current.catalog?.sessions?.get?.(sessionID);
    const streamID = String(session?.agentExecutionId || "").trim();
    const connectionGeneration = agentConnectionGenerationRef.current;
    if (!namespace || !streamID) return false;
    const params = { streamId: streamID, limit: 200 };
    if (before > 0) params.beforeSequence = before;
    const token = {
      id: ++agentHistoryRequestSequenceRef.current,
      sessionID,
      before,
      namespace,
      connectionGeneration,
    };
    agentHistoryRequestRef.current.set(sessionID, token);
    setAgentStateBySession(previous => {
      const current = previous[sessionID] || {};
      return {
        ...previous,
        [sessionID]: { ...current, historyLoading: true, historyError: "" },
      };
    });
    if (!request("agent.events.history", params, async result => {
        if (agentHistoryRequestRef.current.get(sessionID) !== token
          || agentReplicaNamespaceRef.current !== namespace
          || agentConnectionGenerationRef.current !== connectionGeneration) return;
        const events = Array.isArray(result?.events) ? result.events : [];
        const resultStreamID = String(result?.streamId || streamID).trim();
        const resultExecutionID = String(result?.executionId || streamID).trim();
        if (resultStreamID !== streamID || resultExecutionID !== streamID) {
          setAgentStateBySession(previous => ({
            ...previous,
            [sessionID]: {
              ...(previous[sessionID] || {}),
              historyLoading: false,
              historyError: "Host returned Agent history for a different execution.",
            },
          }));
          return;
        }
        // The first row is the next exclusive before cursor for older pages.
        // `nextAfterSequence` remains useful for gap repair, but is not the
        // pagination boundary when the request is ordered backwards.
        const cursor = Number(events[0]?.sequence) || 0;
        const hasMore = Boolean(result?.hasMore);
        const headSequence = Number(result?.headSequence) || 0;
        try {
          await persistAgentEvents(streamID, events, {}, namespace);
          if (agentReplicaNamespaceRef.current !== namespace
            || agentConnectionGenerationRef.current !== connectionGeneration) return;
          if (agentHistoryRequestRef.current.get(sessionID) !== token) return;
          setAgentStateBySession(previous => {
            if (agentHistoryRequestRef.current.get(sessionID) !== token) return previous;
            const current = previous[sessionID] || {};
            return {
              ...previous,
              [sessionID]: {
                ...current,
                streamId: streamID,
                executionId: result?.executionId || current.executionId || streamID,
                headSequence: Math.max(current.headSequence || 0, headSequence),
                events: mergeAgentEvents(current.events || [], events, { cap: before === 0 }),
                stateEvents: Array.isArray(result?.stateEvents) && result.stateEvents.length ? result.stateEvents : current.stateEvents || [],
                status: current.status || null,
                historyCursor: cursor,
                historyHasMore: hasMore,
                historyLoading: false,
                historyLoaded: true,
                historyError: "",
              },
            };
          });
        } catch (error) {
          if (agentHistoryRequestRef.current.get(sessionID) !== token
            || agentReplicaNamespaceRef.current !== namespace
            || agentConnectionGenerationRef.current !== connectionGeneration) return;
          setAgentStateBySession(previous => {
            if (agentHistoryRequestRef.current.get(sessionID) !== token) return previous;
            const current = previous[sessionID] || {};
            return {
              ...previous,
              [sessionID]: {
                ...current,
                historyLoading: false,
                historyError: String(error?.message || error || "Unable to persist Agent history."),
              },
            };
          });
        }
      }, (error, failure = {}) => {
        if (agentHistoryRequestRef.current.get(sessionID) !== token
          || agentReplicaNamespaceRef.current !== namespace
          || agentConnectionGenerationRef.current !== connectionGeneration) return;
        if (failure.code === "history_boundary" && failure.details) {
          const details = failure.details;
          installAgentHistoryBoundary(namespace, streamID, details).then(next => {
            if (agentReplicaNamespaceRef.current !== namespace
              || agentConnectionGenerationRef.current !== connectionGeneration) return;
            if (agentHistoryRequestRef.current.get(sessionID) !== token) return;
            setAgentStateBySession(previous => {
              const current = previous[sessionID] || {};
              const checkpoint = details.checkpoint && typeof details.checkpoint === "object"
                ? { sequence: next.checkpointSequence, state: details.checkpoint }
                : null;
              const projected = checkpoint
                ? projectAgentControlState(current.events || [], current, checkpoint)
                : {};
              return {
                ...previous,
                [sessionID]: {
                  ...current,
                  streamId: streamID,
                  executionId: current.executionId || streamID,
                  headSequence: Math.max(Number(current.headSequence) || 0, next.headSequence || 0),
                  contiguousThrough: next.contiguousThrough,
                  historyCursor: next.retainedFromSequence || 0,
                  historyHasMore: false,
                  historyLoading: false,
                  historyLoaded: true,
                  historyError: "",
                  ...projected,
                },
              };
            });
            if (next.contiguousThrough < next.headSequence) {
              void recoverAgentGap(sessionID, streamID, namespace);
            }
          }).catch(boundaryError => {
            if (agentHistoryRequestRef.current.get(sessionID) !== token
              || agentReplicaNamespaceRef.current !== namespace
              || agentConnectionGenerationRef.current !== connectionGeneration) return;
            setAgentStateBySession(previous => ({
              ...previous,
              [sessionID]: {
                ...(previous[sessionID] || {}),
                historyLoading: false,
                historyError: String(boundaryError?.message || boundaryError || "Unable to install Agent history boundary."),
              },
            }));
          });
          return;
        }
        // A failed history request must not leave the loader spinning. Keep an
        // actionable retry affordance in the conversation surface instead of
        // silently dropping the user's only way to load older messages.
        setAgentStateBySession(previous => {
            if (agentHistoryRequestRef.current.get(sessionID) !== token
              || agentReplicaNamespaceRef.current !== namespace
              || agentConnectionGenerationRef.current !== connectionGeneration) return previous;
          const current = previous[sessionID] || {};
          return {
            ...previous,
            [sessionID]: {
              ...current,
              historyLoading: false,
              historyError: String(error || "Unable to load Agent history. Try again."),
            },
          };
        });
      })) {
      // Not connected yet; clear the loading flag so the effect can retry
      // once the transport is back.
      setAgentStateBySession(previous => {
        if (agentHistoryRequestRef.current.get(sessionID) !== token
          || agentReplicaNamespaceRef.current !== namespace
          || agentConnectionGenerationRef.current !== connectionGeneration) return previous;
        const current = previous[sessionID] || {};
        return {
          ...previous,
          [sessionID]: {
            ...current,
            historyLoading: false,
            historyError: "The daemon is not connected. Reconnect and try again.",
          },
        };
      });
    }
    return true;
  }, [request]);

  const markAttachReady = useCallback((sessionID, flush = true, focus = true) => {
    const state = appStateRef.current;
    if (state.activeSession !== sessionID) return;
    // The attach response is ordered before subsequent WebSocket frames, so
    // it is safe to accept input even while the presentation gate is still
    // holding the terminal behind the neutral recovery surface.
    state.attachedSession = sessionID;
    setAttachedSession(sessionID);
    // The switch the user asked for while the socket was down has landed, so
    // stop counting down its budget.
    if (deferredSwitchRef.current?.sessionID === sessionID) clearDeferredSwitch();
    if (flush) inputQueueRef.current.flush(sessionID);
    // Touch devices must not pop the software keyboard as a side effect of
    // attaching a session; the user focuses the terminal by tapping it.
    if (focus && autoFocusOnAttachRef.current && !isCoarsePointer()) terminalRef.current?.focus();
  }, [clearDeferredSwitch]);

  const markPresentationReady = useCallback(sessionID => {
    const subscription = subscriptionRef.current;
    if (appStateRef.current.activeSession !== sessionID
      || subscription.sessionID !== sessionID
      || subscription.status !== "applying") return;
    subscription.status = "synced";
    if (recoveryTimeoutRef.current !== null) {
      clearTimeout(recoveryTimeoutRef.current);
      recoveryTimeoutRef.current = null;
    }
    setTerminalReadySession(sessionID);
    if (pendingSessionRef.current === sessionID) {
      pendingSessionRef.current = null;
      setPendingSessionID(null);
    }
  }, []);

  const clearRecoveryTimeout = useCallback(() => {
    if (recoveryTimeoutRef.current !== null) {
      clearTimeout(recoveryTimeoutRef.current);
      recoveryTimeoutRef.current = null;
    }
  }, []);

  const clearRecoveryState = useCallback(() => {
    clearRecoveryTimeout();
    snapshotPendingRef.current = true;
    recoveryApplyingRef.current = false;
    pendingAtomicStateRef.current = null;
    stagedRecoveryOutputRef.current = [];
    recoveryAnchorRef.current = null;
    batcherRef.current?.reset();
    setTerminalReadySession(null);
  }, [clearRecoveryTimeout]);

  const cancelSubscription = useCallback((sendUnsubscribe = true) => {
    const previous = subscriptionRef.current;
    const previousSessionID = previous.sessionID;
    if (previous.requestID) clearPendingRequest(pendingRequestsRef.current, previous.requestID);
    if (previous.cancelRequestID) clearPendingRequest(pendingRequestsRef.current, previous.cancelRequestID);
    focusRequestGenerationRef.current += 1;
    agentQueueGenerationRef.current += 1;
    agentInterruptGenerationRef.current += 1;
    agentInterruptInFlightRef.current.clear();
    subscriptionRef.current = {
      sessionID: null,
      status: "idle",
      generation: previous.generation + 1,
      requestID: null,
      cancelRequestID: null,
      attachmentID: null,
    };
    clearRecoveryState();
    if (sendUnsubscribe && previousSessionID) {
      // Unsubscribe is best effort. The generation check below makes a late
      // response harmless even when the socket closes before it is answered.
      request("session.unsubscribe", { id: previousSessionID });
    }
    return previousSessionID;
  }, [clearRecoveryState, request]);

  // Keep an always-current cleanup callback for effects whose lifetime is
  // intentionally independent from React render dependencies (the terminal
  // and WebSocket are long-lived resources).
  subscriptionCleanupRef.current = cancelSubscription;

  const beginSubscription = useCallback((sessionID, terminal) => {
    if (!sessionID) return false;
    // A switch asked for while the socket was down belongs to one Session. A
    // later, deliberate switch elsewhere retires the queued one.
    if (deferredSwitchRef.current && deferredSwitchRef.current.sessionID !== sessionID) clearDeferredSwitch();
    const previous = subscriptionRef.current;
    const generation = previous.generation + 1;
    const previousSessionID = previous.sessionID;
    const state = {
      sessionID,
      status: previousSessionID ? "cancelling" : "subscribing",
      generation,
      requestID: null,
      cancelRequestID: null,
      attachmentID: null,
    };
    subscriptionRef.current = state;
    if (previous.requestID) clearPendingRequest(pendingRequestsRef.current, previous.requestID);
    if (previous.cancelRequestID) clearPendingRequest(pendingRequestsRef.current, previous.cancelRequestID);
    clearRecoveryState();

    const sendSubscribe = () => {
      if (subscriptionRef.current !== state
        || state.generation !== subscriptionRef.current.generation
        || appStateRef.current.activeSession !== sessionID) return false;
      state.status = "subscribing";
      const message = attachTerminalMessage(
        sessionID,
        terminal,
        null,
        !document.hidden && document.hasFocus(),
      );
      const sent = request(message.method, message.params, result => {
        if (subscriptionRef.current !== state
          || appStateRef.current.activeSession !== sessionID) return;
        if (result?.terminal === false) {
          // The Session has no terminal (an ACP Agent the roster had not
          // described yet). Switch to its Conversation surface.
          state.status = "synced";
          clearRecoveryTimeout();
          terminalFreeSessionsRef.current.add(sessionID);
          attachSessionRef.current?.(sessionID, true);
          return;
        }
        state.attachmentID = String(result?.attachmentId || "").trim() || null;
        if (!state.attachmentID) {
          state.status = "failed";
          setConnectionStatus({ message: "Host did not return a terminal attachment", online: false });
          connectionRef.current?.reset();
          return;
        }
        state.status = "acknowledged";
        // The Host registers the output subscription before acknowledging the
        // request. Accepting input here keeps the PTY responsive while the
        // atomic state is still behind the presentation gate.
        markAttachReady(sessionID, true, false);
      }, detail => {
        if (subscriptionRef.current !== state
          || appStateRef.current.activeSession !== sessionID) return;
        state.status = "failed";
        clearRecoveryTimeout();
        setConnectionStatus({ message: detail, online: false });
        setEmptyOverride({ loading: false, message: detail });
        if (pendingSessionRef.current === sessionID) {
          pendingSessionRef.current = null;
          setPendingSessionID(null);
          announceFeedback(detail || "Session unavailable", "error");
        }
      });
      state.requestID = sent || null;
      if (!sent) {
        // The socket is not open. Over Relay that is the common case and not a
        // fault: replacing a Host tunnel closes every client route, so a click
        // can land inside a gap of well under a second. Keep the intent, ask
        // for a reconnect, and let the roster that follows the next welcome
        // replay it, rather than reporting a switch the user did make as
        // unavailable.
        state.status = "deferred";
        deferSwitch(sessionID);
        connectionRef.current?.reconnectNow();
        return false;
      }
      clearDeferredSwitch();
      clearRecoveryTimeout();
      recoveryTimeoutRef.current = setTimeout(() => {
        if (subscriptionRef.current !== state || state.status === "synced") return;
        state.status = "failed";
        setConnectionStatus({ message: "Terminal recovery timed out", online: false });
        if (pendingSessionRef.current === sessionID) {
          pendingSessionRef.current = null;
          setPendingSessionID(null);
          announceFeedback("Session recovery timed out", "error");
        }
        connectionRef.current?.reset();
      }, terminalRecoveryTimeoutMs);
      return true;
    };

    if (previousSessionID) {
      // `session.subscribe` runs in a background handler on the Host. Wait for
      // the explicit unsubscribe response before starting the replacement so
      // rapid same-session switches cannot let old markers win the queue.
      const sent = request(
        "session.unsubscribe",
        { id: previousSessionID },
        () => sendSubscribe(),
        () => sendSubscribe(),
      );
      state.cancelRequestID = sent || null;
      if (!sent) return sendSubscribe();
      return true;
    }
    return sendSubscribe();
  }, [announceFeedback, clearDeferredSwitch, clearRecoveryState, clearRecoveryTimeout, deferSwitch, markAttachReady, request]);

  // The Session a queued switch still wants, or null once the intent is stale
  // (the user moved on, or the Session is gone with the roster that replaced it).
  const deferredSwitchSession = useCallback(() => {
    const deferred = deferredSwitchRef.current;
    if (!deferred) return null;
    const state = appStateRef.current;
    if (state.activeSession !== deferred.sessionID
      || !state.catalog?.sessions?.get?.(deferred.sessionID)) return null;
    return deferred.sessionID;
  }, []);

  // Replays a switch the previous socket could not carry. The roster that
  // follows a welcome is the first moment the Host can answer again, so this
  // hangs off that decision point rather than off a timer.
  const resumeDeferredSwitch = useCallback(() => {
    if (!deferredSwitchRef.current) return false;
    const sessionID = deferredSwitchSession();
    if (!sessionID) {
      clearDeferredSwitch();
      return false;
    }
    const subscription = subscriptionRef.current;
    if (subscription.sessionID === sessionID && subscription.status !== "failed") {
      // Already attached, on its way, or queued and waiting for the same socket
      // this retry would wait for; markAttachReady retires the intent.
      return false;
    }
    clearDeferredSwitch();
    return beginSubscription(sessionID, terminalRef.current);
  }, [beginSubscription, clearDeferredSwitch, deferredSwitchSession]);

  const sendInput = useCallback(data => {
    const state = appStateRef.current;
    if (!data || !state.activeSession) return false;
    if (state.attachedSession !== state.activeSession || !subscriptionRef.current.attachmentID) {
      if (!inputQueueRef.current.enqueue(state.activeSession, data)) {
        announceFeedback("Input buffer is full; reconnect before typing more.", "error");
      }
      return false;
    }
    if (!sendEncodedInput(data)) {
      if (!inputQueueRef.current.enqueue(state.activeSession, data)) {
        announceFeedback("Input buffer is full; reconnect before typing more.", "error");
      }
      connectionRef.current?.reconnectNow();
      return false;
    }
    return true;
  }, [announceFeedback, sendEncodedInput]);

  const publishAgentQueue = useCallback((sessionID, queue) => {
    const items = queue.items.map(item => ({ ...item, attachments: [...(item.attachments || [])] }));
    // Every queue mutation funnels through here, so persisting alongside the
    // render keeps storage and the screen from drifting. A message the user
    // typed must survive a reload: closing the tab is not a decision to
    // discard work the Agent has not answered yet.
    saveAgentQueue(localStorage, webSocketURL(), sessionID, queue);
    setAgentQueueBySession(previous => ({ ...previous, [sessionID]: items }));
  }, []);

  // Brings a Session's pending messages back when it is opened after a reload.
  // Draining immediately is safe: `queued` items were never sent, and anything
  // whose outcome the reload destroyed came back as an indeterminate failure
  // that waits for the user rather than resending itself.
  useEffect(() => {
    const sessionID = activeSession;
    if (!sessionID) return;
    const queueKey = agentQueueKey(webSocketURL(), sessionID);
    if (agentQueueRef.current[queueKey]) return;
    const queue = loadAgentQueue(localStorage, webSocketURL(), sessionID);
    if (queue.items.length === 0) return;
    agentQueueRef.current[queueKey] = queue;
    publishAgentQueue(sessionID, queue);
    drainAgentQueueRef.current?.(sessionID);
  }, [activeSession, publishAgentQueue]);

  // Retires local bubbles the Host has now echoed into the canonical timeline.
  // Called wherever agent events land, so one message is represented by exactly
  // one bubble whether it arrived live, from a replay, or from the local cache.
  const reconcileAgentQueueWithEvents = useCallback((sessionID, events) => {
    const queue = agentQueueRef.current[agentQueueKey(webSocketURL(), sessionID)];
    if (!queue || queue.items.length === 0) return;
    // Connection-level, not per-Session: the Host correlates on the shared
    // provider observation path, so this must not be filtered through a
    // Session's agentCapabilities projection.
    const causationSupported = agentCapabilitiesRef.current.has(agentCausationCapability);
    if (retireEchoedAgentMessages(queue, events, { causationSupported }).length > 0) {
      publishAgentQueue(sessionID, queue);
      drainAgentQueueRef.current?.(sessionID);
    }
  }, [publishAgentQueue]);

  // Interaction cards and Agent messages can be used while the Agent view is
  // passive. Await the Host's lease receipt before sending a mutation; an
  // optimistic focusedSessionID would race the lease update and produce a
  // misleading "accepted" click followed by a permission error.
  const claimSessionFocus = useCallback((sessionID, agentOnly = false) => {
    const state = appStateRef.current;
    if (!sessionID
      || state.activeSession !== sessionID
      || (!agentOnly && state.attachedSession !== sessionID)) return Promise.resolve(false);
    if (focusedSessionRef.current === sessionID) return Promise.resolve(true);
    const generation = ++focusRequestGenerationRef.current;
    const params = { id: sessionID, focused: "true", ...(agentOnly ? { agent: "true" } : {}) };
    const next = terminalSize(terminalRef.current);
    if (next) Object.assign(params, next);
    return new Promise(resolve => {
      let settled = false;
      const finish = focused => {
        if (settled) return;
        settled = true;
        if (appStateRef.current.activeSession !== sessionID
          || (!agentOnly && appStateRef.current.attachedSession !== sessionID)
          || focusRequestGenerationRef.current !== generation) {
          resolve(false);
          return;
        }
        focusedSessionRef.current = focused ? sessionID : null;
        setFocusedSessionID(focused ? sessionID : null);
        resolve(focused);
      };
      const sent = request(
        "session.focus",
        params,
        result => finish(Boolean(result?.focused)),
        () => finish(false),
      );
      if (!sent) finish(false);
    });
  }, [request]);

  // Lets the echo reconciler, which runs on the event path, kick the queue
  // without the two callbacks having to depend on each other.
  const drainAgentQueueRef = useRef(null);

  const drainAgentQueue = useCallback(sessionID => {
    // A queue belongs to both its endpoint and Session. Turns are structured
    // Host commands that need no terminal lease, so a message queued in a
    // Session the person has since left still goes out when its Agent is
    // ready. Only the open Session's live stream is current; any other Session
    // reads its status from the roster.
    const isActive = appStateRef.current.activeSession === sessionID;
    const catalogStatus = appStateRef.current.catalog?.sessions?.get?.(sessionID)?.agentStatus;
    const status = (isActive ? agentStateBySession[sessionID]?.status : null) || catalogStatus;
    const activity = String(status?.activity || "").toLowerCase();
    // Answering a question with a queued message stays with the open Session,
    // where the person can see what it answers.
    const inputAttention = isActive && status?.attention?.kind === "input";
    if (activity !== "ready" && !(activity === "blocked" && inputAttention)) return;
    const queueKey = agentQueueKey(webSocketURL(), sessionID);
    const queue = agentQueueRef.current[queueKey];
    if (!queue) return;
    const inFlight = agentMessageRequestRef.current.get(queueKey);
    if (queue.items.some(item => item.status === "sending")) {
      // A focus/session generation change makes the old request's delivery
      // ambiguous. Re-queue it before trying again; the stable client ID lets
      // the Host deduplicate a late success.
      if (!inFlight || inFlight.generation !== agentQueueGenerationRef.current) {
        queue.items
          .filter(item => item.status === "sending")
          .forEach(item => queue.markQueued(item.id));
        if (inFlight) agentMessageRequestRef.current.delete(queueKey);
        publishAgentQueue(sessionID, queue);
      }
      return;
    }
    const item = queue.items.find(value => value.status === "queued");
    if (!item) return;
    queue.markSending(item.id);
    publishAgentQueue(sessionID, queue);
    const requestToken = {
      itemID: item.id,
      sessionID,
      generation: agentQueueGenerationRef.current,
      endpoint: webSocketURL(),
    };
    agentMessageRequestRef.current.set(queueKey, requestToken);
    const isCurrentRequest = () => (
      agentMessageRequestRef.current.get(queueKey) === requestToken
      && requestToken.generation === agentQueueGenerationRef.current
    );
    const delivered = () => {
      if (agentMessageRequestRef.current.get(queueKey) !== requestToken) return;
      if (!isCurrentRequest()) {
        if (queue.items.some(value => value.id === item.id && value.status === "sending")) {
          queue.markQueued(item.id);
          publishAgentQueue(sessionID, queue);
        }
        agentMessageRequestRef.current.delete(queueKey);
        return;
      }
      agentMessageRequestRef.current.delete(queueKey);
      // The receipt only means the text reached the provider. The item keeps
      // its place until the provider echoes it into the timeline, so the
      // bubble never disappears and comes back a second later over Relay.
      queue.markAccepted(item.id);
      publishAgentQueue(sessionID, queue);
      drainAgentQueue(sessionID);
    };
    const failed = (detail, metadata = {}) => {
      if (agentMessageRequestRef.current.get(queueKey) !== requestToken) return;
      if (!isCurrentRequest()) {
        if (queue.items.some(value => value.id === item.id && value.status === "sending")) {
          queue.markQueued(item.id);
          publishAgentQueue(sessionID, queue);
        }
        agentMessageRequestRef.current.delete(queueKey);
        return;
      }
      agentMessageRequestRef.current.delete(queueKey);
      const requeue = Boolean(metadata?.requeue);
      const indeterminate = Boolean(metadata?.indeterminate)
        || metadata?.code === "command_indeterminate";
      if (!requeue && !indeterminate) {
        queue.markFailed(item.id, detail, {
          code: metadata?.code || "",
          indeterminate: false,
        });
      } else {
        // A disconnect/timeout means the command may already have reached the
        // Host. Keep its stable commandId for an idempotent reconnect retry.
        queue.markQueued(item.id);
        if (indeterminate && !requeue) {
          // The Host explicitly could not determine whether it ran. This is
          // terminal for the current identity; queue.retry() will mint a new
          // commandId before the user retries it.
          queue.markFailed(item.id, detail, {
            code: metadata?.code || "command_indeterminate",
            indeterminate: true,
          });
        }
      }
      publishAgentQueue(sessionID, queue);
    };
    if (item.attachments?.length > 0 && !supportsSessionAgentCapability(appStateRef.current.catalog, agentCapabilitiesRef.current, sessionID, "agent-attachments-v1")) {
      failed("This Host does not support attachments");
    } else if (supportsSessionAgentCapability(appStateRef.current.catalog, agentCapabilitiesRef.current, sessionID, "agent-timeline-v1")) {
      const executionID = appStateRef.current.catalog?.sessions?.get?.(sessionID)?.agentExecutionId || "";
      if (!executionID) {
        failed("Agent execution is not available");
        return;
      }
      const params = {
        executionId: executionID,
        commandId: item.id,
        text: item.text,
        ...(item.attachments?.length ? { attachments: item.attachments } : {}),
      };
      const sent = request(
        "agent.turn.start",
        params,
        result => result?.accepted ? delivered() : failed("Host did not accept the message"),
        failed,
      );
      if (!sent) failed("Connection unavailable", {
        code: "connection_unavailable",
        requeue: true,
      });
    } else {
      failed("This Host does not expose the canonical Agent timeline");
    }
  }, [agentStateBySession, publishAgentQueue, request]);

  drainAgentQueueRef.current = drainAgentQueue;

  const queueAgentMessage = useCallback((sessionID, text, attachments = []) => {
    const queueKey = agentQueueKey(webSocketURL(), sessionID);
    const queue = agentQueueRef.current[queueKey] || new AgentMessageQueue();
    agentQueueRef.current[queueKey] = queue;
    const item = queue.enqueue({ text, attachments });
    publishAgentQueue(sessionID, queue);
    return item;
  }, [publishAgentQueue]);

  const sendAgentMessageFromView = useCallback(async (text, attachments = []) => {
    const sessionID = appStateRef.current.activeSession;
    if (!sessionID) return false;
    if (focusedSessionRef.current !== sessionID) {
      await claimSessionFocus(sessionID, true);
    }
    // Every composer submission gets a stable local ID first. The queue then
    // submits exactly one canonical turn.start command, preserving idempotency
    // across reconnects and late responses.
    queueAgentMessage(sessionID, text, attachments);
    drainAgentQueue(sessionID);
    return true;
  }, [claimSessionFocus, drainAgentQueue, queueAgentMessage]);

  const editAgentQueueItem = useCallback((sessionID, itemID, text, attachments) => {
    const queue = agentQueueRef.current[agentQueueKey(webSocketURL(), sessionID)];
    if (!queue || !queue.edit(itemID, text, attachments)) return;
    publishAgentQueue(sessionID, queue);
    drainAgentQueue(sessionID);
  }, [drainAgentQueue, publishAgentQueue]);

  const deleteAgentQueueItem = useCallback((sessionID, itemID) => {
    const queue = agentQueueRef.current[agentQueueKey(webSocketURL(), sessionID)];
    if (!queue) return;
    // A queued or failed message is cancelled; an accepted one was already
    // handed to the Agent, so the same control only clears an overdue row.
    if (!queue.remove(itemID) && !queue.dismissAccepted(itemID)) return;
    publishAgentQueue(sessionID, queue);
  }, [publishAgentQueue]);

  const moveAgentQueueItemToFront = useCallback((sessionID, itemID) => {
    const queue = agentQueueRef.current[agentQueueKey(webSocketURL(), sessionID)];
    if (!queue || !queue.moveToFront(itemID)) return;
    publishAgentQueue(sessionID, queue);
    drainAgentQueue(sessionID);
  }, [drainAgentQueue, publishAgentQueue]);

  const reorderAgentQueueItem = useCallback((sessionID, itemID, beforeID) => {
    const queue = agentQueueRef.current[agentQueueKey(webSocketURL(), sessionID)];
    if (!queue || !queue.reorder(itemID, beforeID)) return;
    publishAgentQueue(sessionID, queue);
    drainAgentQueue(sessionID);
  }, [drainAgentQueue, publishAgentQueue]);

  const retryAgentQueueItem = useCallback((sessionID, itemID) => {
    const queue = agentQueueRef.current[agentQueueKey(webSocketURL(), sessionID)];
    if (!queue || !queue.retry(itemID)) return;
    publishAgentQueue(sessionID, queue);
    drainAgentQueue(sessionID);
  }, [drainAgentQueue, publishAgentQueue]);

  useEffect(() => {
    for (const [sessionID, state] of Object.entries(agentStateBySession)) {
      if (state?.status?.activity === "ready"
        || (state?.status?.activity === "blocked" && state?.status?.attention?.kind === "input")) {
        drainAgentQueue(sessionID);
      }
    }
  }, [agentStateBySession, drainAgentQueue]);

  useEffect(() => {
    // Live events only reach the open Session; the roster is what reports that
    // an Agent in another Session became ready.
    const endpoint = webSocketURL();
    for (const [key, queue] of Object.entries(agentQueueRef.current)) {
      if (!queue?.items?.some(item => item.status === "queued")) continue;
      const [queueEndpoint, sessionID] = JSON.parse(key);
      if (queueEndpoint === endpoint && catalog.sessions?.has?.(sessionID)) drainAgentQueue(sessionID);
    }
  }, [catalog, drainAgentQueue]);

  // Retire echoed bubbles from the projected transcript rather than from each
  // arrival path. Events reach this state live, from history, from a replay,
  // from gap recovery, and from the local cache; reconciling here covers all of
  // them with one rule instead of five call sites that can drift.
  useEffect(() => {
    for (const [sessionID, state] of Object.entries(agentStateBySession)) {
      if (state?.events?.length) reconcileAgentQueueWithEvents(sessionID, state.events);
    }
  }, [agentStateBySession, reconcileAgentQueueWithEvents]);

  useEffect(() => {
    // Focus is granted asynchronously after the composer/terminal request;
    // retry the active Session's queue at that exact control boundary.
    if (focusedSessionID) drainAgentQueue(focusedSessionID);
  }, [focusedSessionID, drainAgentQueue]);

  const activeAgentTurn = useCallback(sessionID => {
    const state = agentStateBySession[sessionID];
    const explicit = state?.turn?.id || state?.turn;
    if (Number(explicit) > 0) return Number(explicit);
    const events = state?.events || [];
    const value = [...events].reverse().find(event => Number(event?.turn) > 0)?.turn;
    return Number(value) || 0;
  }, [agentStateBySession]);

  const cancelAgentTurn = useCallback(async sessionID => {
    if (!supportsSessionAgentCapability(appStateRef.current.catalog, agentCapabilitiesRef.current, sessionID, "agent-interrupt-v1")) return;
    const turn = activeAgentTurn(sessionID);
    if (!turn || agentInterruptInFlightRef.current.has(sessionID)) return;
    agentInterruptInFlightRef.current.add(sessionID);
    const requestGeneration = agentInterruptGenerationRef.current;
    setAgentActionError("");
    const executionID = appStateRef.current.catalog?.sessions?.get?.(sessionID)?.agentExecutionId || "";
    if (!executionID) {
      agentInterruptInFlightRef.current.delete(sessionID);
      setAgentActionError("Agent execution is not available");
      return;
    }
    if (focusedSessionRef.current !== sessionID) {
      await claimSessionFocus(sessionID, true);
    }
    const params = {
      executionId: executionID,
      commandId: `cancel-${executionID}-${turn}`,
      turnId: String(turn),
      reason: "cancel",
    };
    const sent = request(
      "agent.turn.cancel",
      params,
      () => {
        if (agentInterruptGenerationRef.current === requestGeneration) {
          agentInterruptInFlightRef.current.delete(sessionID);
        }
      },
      error => {
        if (agentInterruptGenerationRef.current === requestGeneration) {
          agentInterruptInFlightRef.current.delete(sessionID);
        }
        if (appStateRef.current.activeSession === sessionID) {
          setAgentActionError(String(error || "Cancel failed"));
        }
      },
    );
    if (!sent) {
      if (agentInterruptGenerationRef.current === requestGeneration) {
        agentInterruptInFlightRef.current.delete(sessionID);
      }
      if (appStateRef.current.activeSession === sessionID) {
        setAgentActionError("Connection unavailable");
      }
    }
  }, [activeAgentTurn, claimSessionFocus, request]);

  const sendAgentMessageNow = useCallback(async (sessionID, text, attachments = []) => {
    if (!supportsSessionAgentCapability(appStateRef.current.catalog, agentCapabilitiesRef.current, sessionID, "agent-interrupt-v1")) {
      return Promise.reject(new Error("This Host does not support interrupting turns"));
    }
    if (attachments.length > 0 && !supportsSessionAgentCapability(appStateRef.current.catalog, agentCapabilitiesRef.current, sessionID, "agent-attachments-v1")) {
      return Promise.reject(new Error("This Host does not support attachments"));
    }
    const turn = activeAgentTurn(sessionID);
    const value = String(text || "").trim();
    if (!turn || (!value && attachments.length === 0) || agentInterruptInFlightRef.current.has(sessionID)) {
      return Promise.reject(new Error("The active Agent turn is unavailable"));
    }
    if (focusedSessionRef.current !== sessionID) {
      await claimSessionFocus(sessionID, true);
    }
    const item = queueAgentMessage(sessionID, value, attachments);
    const queueKey = agentQueueKey(webSocketURL(), sessionID);
    const queue = agentQueueRef.current[queueKey];
    const requestGeneration = agentInterruptGenerationRef.current;
    queue.markSending(item.id);
    publishAgentQueue(sessionID, queue);
    agentInterruptInFlightRef.current.add(sessionID);
    setAgentActionError("");
    return new Promise((resolve, reject) => {
      const finish = (result, error = "", metadata = {}) => {
        const currentInterrupt = requestGeneration === agentInterruptGenerationRef.current;
        if (currentInterrupt) agentInterruptInFlightRef.current.delete(sessionID);
        const stillFocused = appStateRef.current.activeSession === sessionID
          && focusedSessionRef.current === sessionID
          && currentInterrupt;
        if (error || !result?.accepted) {
          const reason = error || "Host did not accept Send now";
          const indeterminate = Boolean(metadata?.indeterminate)
            || metadata?.code === "command_indeterminate";
          if (stillFocused && !metadata?.requeue && !indeterminate) {
            queue.markFailed(item.id, reason, {
              code: metadata?.code || "",
              indeterminate: false,
            });
          } else {
            queue.markQueued(item.id);
            if (stillFocused && indeterminate && !metadata?.requeue) {
              queue.markFailed(item.id, reason, {
                code: metadata?.code || "command_indeterminate",
                indeterminate: true,
              });
            }
          }
          publishAgentQueue(sessionID, queue);
          const detail = reason;
          if (appStateRef.current.activeSession === sessionID) {
            setAgentActionError(detail);
          }
          reject(new Error(detail));
          return;
        }
        // Send now shares the ordinary lifecycle: the Host accepted it, and the
        // provider's echo is what finally retires the local bubble.
        queue.markAccepted(item.id);
        publishAgentQueue(sessionID, queue);
        resolve(result);
      };
      const executionID = appStateRef.current.catalog?.sessions?.get?.(sessionID)?.agentExecutionId || "";
      if (!executionID) {
        finish(null, "Agent execution is not available");
        return;
      }
      const params = {
        executionId: executionID,
        commandId: item.id,
        turnId: String(turn),
        text: value,
        ...(attachments.length ? { attachments } : {}),
      };
      const sent = request(
        "agent.turn.steer",
        params,
        result => finish(result),
        (error, metadata) => finish(null, String(error || "Send now failed"), metadata),
      );
      if (!sent) finish(null, "Connection unavailable", {
        code: "connection_unavailable",
        requeue: true,
      });
    });
  }, [activeAgentTurn, claimSessionFocus, publishAgentQueue, queueAgentMessage, request]);

  const fitTerminal = useCallback(() => {
    if (fitTimerRef.current !== null) {
      clearTimeout(fitTimerRef.current);
      fitTimerRef.current = null;
    }
    const node = terminalHostRef.current;
    fitTerminalToHost(fitAddonRef.current, node);
  }, []);

  const focusTerminal = useCallback(() => {
    const state = appStateRef.current;
    if (state.activeSession && state.attachedSession === state.activeSession) {
      terminalRef.current?.focus();
    }
  }, []);

  const clearTerminalSearch = useCallback(() => {
    setTerminalSearchOpen(false);
    terminalSearchQueryRef.current = "";
    clearTimeout(terminalSearchTimerRef.current);
    terminalSearchTimerRef.current = null;
    setTerminalSearchIndex(-1);
    setTerminalSearchCount(0);
    searchAddonRef.current?.clearDecorations();
  }, []);

  const openTerminalSearch = useCallback(() => {
    if (isCoarsePointer()) return;
    setTerminalSearchOpen(true);
    setTerminalSearchFocusNonce(value => value + 1);
  }, []);

  const closeTerminalSearch = useCallback(() => {
    clearTerminalSearch();
    terminalRef.current?.focus();
  }, [clearTerminalSearch]);

  const loadShellCommandOutput = useCallback((sessionID, commandID) => {
    if (!sessionID || !commandID) return;
    setCommandHistorySelectedID(commandID);
    setCommandHistoryOutputLoading(true);
    setCommandHistoryOutputError("");
    const sent = request(
      "session.commands.output",
      { session: sessionID, commandId: commandID },
      result => {
        setCommandHistoryOutputLoading(false);
        setCommandHistoryOutputData(normalizeShellCommandOutput(result));
      },
      err => {
        setCommandHistoryOutputLoading(false);
        setCommandHistoryOutputError(err?.message || "Unable to load command output.");
      },
    );
    if (!sent) {
      setCommandHistoryOutputLoading(false);
      setCommandHistoryOutputError("Not connected to Host.");
    }
  }, [request]);

  const loadShellCommandHistory = useCallback(sessionID => {
    if (!sessionID) return;
    setCommandHistorySessionID(sessionID);
    setCommandHistoryLoading(true);
    setCommandHistoryError("");
    setCommandHistoryOutputError("");
    const sent = request(
      "session.commands.list",
      { session: sessionID, limit: 50 },
      result => {
        const items = normalizeShellCommandList(result);
        setCommandHistoryLoading(false);
        setCommandHistoryItems(items);
        if (items.length > 0) {
          loadShellCommandOutput(sessionID, items[0].id);
        } else {
          setCommandHistorySelectedID(null);
          setCommandHistoryOutputData(null);
        }
      },
      err => {
        setCommandHistoryLoading(false);
        setCommandHistoryError(err?.message || "Unable to load command history.");
      },
    );
    if (!sent) {
      setCommandHistoryLoading(false);
      setCommandHistoryError("Not connected to Host.");
    }
  }, [loadShellCommandOutput, request]);

  const openCommandHistory = useCallback(sessionOverride => {
    const state = appStateRef.current;
    const targetID = sessionOverride?.id || state.activeSession;
    if (!targetID) return;
    setCommandHistoryOpen(true);
    loadShellCommandHistory(targetID);
  }, [loadShellCommandHistory]);

  const closeCommandHistory = useCallback(() => {
    setCommandHistoryOpen(false);
    terminalRef.current?.focus();
  }, []);

  const runTerminalSearchQuery = useCallback(() => {
    clearTimeout(terminalSearchTimerRef.current);
    terminalSearchTimerRef.current = null;
    const query = terminalSearchQueryRef.current;
    const addon = searchAddonRef.current;
    if (!addon) return;
    if (!query) {
      addon.clearDecorations();
      setTerminalSearchIndex(-1);
      setTerminalSearchCount(0);
      return;
    }
    addon.findNext(query, {
      incremental: true,
      decorations: resolvedThemeRef.current === "light"
        ? lightTerminalSearchDecorations
        : darkTerminalSearchDecorations,
    });
  }, []);

  // Each pass decorates every match in the scrollback; run it once typing
  // pauses rather than on every keystroke.
  const updateTerminalSearchQuery = useCallback(query => {
    terminalSearchQueryRef.current = query;
    clearTimeout(terminalSearchTimerRef.current);
    terminalSearchTimerRef.current = setTimeout(runTerminalSearchQuery, 120);
  }, [runTerminalSearchQuery]);

  useEffect(() => () => clearTimeout(terminalSearchTimerRef.current), []);

  const stepTerminalSearch = useCallback(direction => {
    // A step taken before the pending pass ran applies to the current query.
    if (terminalSearchTimerRef.current !== null) runTerminalSearchQuery();
    const addon = searchAddonRef.current;
    const query = terminalSearchQueryRef.current;
    if (!addon || !query) return;
    const options = {
      decorations: resolvedThemeRef.current === "light"
        ? lightTerminalSearchDecorations
        : darkTerminalSearchDecorations,
    };
    if (direction === "next") addon.findNext(query, options);
    else addon.findPrevious(query, options);
  }, [runTerminalSearchQuery]);
  const findNextInTerminal = useCallback(() => stepTerminalSearch("next"), [stepTerminalSearch]);
  const findPreviousInTerminal = useCallback(() => stepTerminalSearch("previous"), [stepTerminalSearch]);

  const refreshTerminal = useCallback(() => {
    const terminal = terminalRef.current;
    if (!terminal || terminal.rows <= 0) return;
    // Re-entering the shell after a page (settings/search) can leave the
    // renderer with a stale frame; force one repaint so the terminal never
    // waits for the next keystroke or click.
    terminal.refresh(0, terminal.rows - 1);
    terminal.scrollToBottom();
  }, []);

  const scheduleTerminalFit = useCallback(() => {
    // Keyboard animations resize the terminal host every frame; fitting on
    // each event makes the canvas re-render continuously and flicker. Wait
    // until the resize stream settles so a single fit lands after the
    // keyboard (or window) stops moving.
    if (fitTimerRef.current !== null) clearTimeout(fitTimerRef.current);
    fitTimerRef.current = setTimeout(() => {
      fitTimerRef.current = null;
      fitTerminal();
    }, 80);
  }, [fitTerminal]);

  const returnFocusToTerminal = useCallback(() => {
    requestAnimationFrame(() => {
      scheduleTerminalFit();
      refreshTerminal();
      if (!isCoarsePointer()) focusTerminal();
    });
  }, [focusTerminal, refreshTerminal, scheduleTerminalFit]);

  const scheduleRemoteResize = useCallback(size => {
    pendingTerminalSizeRef.current = size;
    if (resizeTimerRef.current !== null) return;
    resizeTimerRef.current = setTimeout(() => {
      resizeTimerRef.current = null;
      const next = pendingTerminalSizeRef.current;
      pendingTerminalSizeRef.current = null;
      if (!next || (next.cols === sentTerminalSizeRef.current?.cols && next.rows === sentTerminalSizeRef.current?.rows)) return;
      const state = appStateRef.current;
      if (state.activeSession
        && state.attachedSession === state.activeSession
        && focusedSessionRef.current === state.activeSession) {
        if (request("session.resize", {
          id: state.activeSession,
          cols: next.cols,
          rows: next.rows,
        })) {
          sentTerminalSizeRef.current = next;
        }
      }
    }, 40);
  }, [request]);

  const requestSessionFocus = useCallback((focused, size = null) => {
    const state = appStateRef.current;
    const sessionID = state.activeSession;
    if (!sessionID || state.attachedSession !== sessionID) return false;
    if (isACPSession(state.catalog.sessions.get(sessionID)) || terminalFreeSessionsRef.current.has(sessionID)) {
      // No terminal lease exists for an ACP Session; keep its Agent-only
      // lease across window focus changes.
      if (focused && focusedSessionRef.current !== sessionID) claimSessionFocus(sessionID, true);
      return focused;
    }
    const generation = ++focusRequestGenerationRef.current;
    // A passive Web subscription deliberately does not claim control during
    // background/hidden-page attach. Carry the session id so the Host can
    // promote that already-registered subscription when the page becomes
    // visible again; omitting it would make `session.focus` depend on the
    // legacy attached pointer and leave the page unable to send input after a
    // background handoff.
    const params = { focused, id: sessionID };
    if (focused) {
      const next = size || terminalSize(terminalRef.current);
      if (next) Object.assign(params, next);
    }
    const sent = request("session.focus", params, result => {
      if (appStateRef.current.activeSession !== sessionID
        || appStateRef.current.attachedSession !== sessionID
        || focusRequestGenerationRef.current !== generation) return;
      if (focused) {
        focusedSessionRef.current = result?.focused ? sessionID : null;
        setFocusedSessionID(result?.focused ? sessionID : null);
      } else if (focusedSessionRef.current === sessionID) {
        focusedSessionRef.current = null;
        setFocusedSessionID(null);
      }
    }, () => {
      if (appStateRef.current.activeSession !== sessionID
        || appStateRef.current.attachedSession !== sessionID
        || focusRequestGenerationRef.current !== generation) return;
      focusedSessionRef.current = null;
      setFocusedSessionID(null);
    });
    if (!sent) return false;
    // Do not publish a focused Session before the Host acknowledges the lease.
    // Queue draining and Agent mutations use focusedSessionRef as their
    // admission gate; an optimistic value races the lease update and loses
    // the first prompt on a cold connection. Releasing is safe to apply
    // immediately because it only disables local input.
    if (!focused) {
      focusedSessionRef.current = null;
      setFocusedSessionID(null);
    }
    return true;
  }, [claimSessionFocus, request]);

  const respondAgentInteraction = useCallback(async (sessionID, value) => {
    if (!supportsSessionAgentCapability(appStateRef.current.catalog, agentCapabilitiesRef.current, sessionID, "agent-interactions-v1")) {
      throw new Error("This Host does not support interactions");
    }
    setAgentActionError("");
    const requestID = String(value?.requestId || value?.interactionId || "").trim();
    const version = Number(value?.version) || 0;
    if (!requestID || version <= 0) {
      const error = new Error("Interaction identity is missing; reload the Agent timeline.");
      setAgentActionError(error.message);
      throw error;
    }
    if (focusedSessionRef.current !== sessionID) {
      await claimSessionFocus(sessionID, true);
    }
    return new Promise((resolve, reject) => {
      const failed = detail => {
        const error = String(detail || "Interaction response failed");
        if (appStateRef.current.activeSession === sessionID) {
          setAgentActionError(error);
        }
        reject(new Error(error));
      };
      const executionID = appStateRef.current.catalog?.sessions?.get?.(sessionID)?.agentExecutionId || "";
      if (!executionID) {
        failed("Agent execution is not available");
        return;
      }
      const sent = request(
        "agent.interaction.resolve",
        {
          executionId: executionID,
          commandId: `resolve-${executionID}-${requestID}-${version}`,
          interactionId: requestID,
          version,
          resolution: value.response || {},
        },
        result => {
          if (result?.accepted === false) {
            failed("Host did not accept the interaction response");
            return;
          }
          resolve(result);
        },
        failed,
      );
      if (!sent) failed("Connection unavailable");
    });
  }, [claimSessionFocus, request]);

  // Changes one agent selector (model, mode) of a chat Session (RFC 0023
  // §6.11). The agent's answer arrives as the next config.updated.
  const setAgentConfig = useCallback(async (sessionID, configID, value) => {
    const executionID = appStateRef.current.catalog?.sessions?.get?.(sessionID)?.agentExecutionId || "";
    if (!executionID) throw new Error("Agent execution is not available");
    if (focusedSessionRef.current !== sessionID) await claimSessionFocus(sessionID, true);
    const nonce = Math.random().toString(36).slice(2, 10);
    return requestAgent("agent.config.set", {
      executionId: executionID,
      commandId: `config-${executionID}-${configID}-${nonce}`,
      configId: configID,
      value,
    });
  }, [claimSessionFocus, requestAgent]);

  const toggleAgentView = useCallback(view => {
    setAgentViewOverride(view);
    if (view !== "terminal") return;
    // Re-entering the terminal after a chat view must reclaim the shared PTY
    // geometry right away: touch devices keep protocol focus while viewing,
    // and desktop needs DOM focus back once the hidden terminal is visible.
    requestAnimationFrame(() => {
      if (isCoarsePointer()) requestSessionFocus(true);
      else focusTerminal();
    });
  }, [focusTerminal, requestSessionFocus]);

  const recordNavigation = useCallback((catalogValue, workspaceID, sessionID = null) => {
    const state = appStateRef.current;
    const next = rememberNavigation(
      state.navigationMemory,
      catalogValue,
      workspaceID,
      sessionID,
    );
    if (sameNavigationMemory(state.navigationMemory, next)) return;
    state.navigationMemory = next;
    setNavigationMemory(next);
  }, []);

  const attachSession = useCallback((sessionID, force = false, autoFocus = true, explicit = true) => {
    if (!sessionID) return;
    const state = appStateRef.current;
    if (!force && pendingSessionRef.current === sessionID) return;
    const workspaceID = state.catalog.sessions.get(sessionID)?.workspace;
    if (workspaceID) recordNavigation(state.catalog, workspaceID, sessionID);
    autoFocusOnAttachRef.current = autoFocus;
    if (isACPSession(state.catalog.sessions.get(sessionID)) || terminalFreeSessionsRef.current.has(sessionID)) {
      if (!force && sessionID === state.attachedSession) {
        if (focusedSessionRef.current !== sessionID) claimSessionFocus(sessionID, true);
        return;
      }
      // An ACP Session has no terminal to attach. Release any terminal
      // subscription, show the Conversation surface at once, and take the
      // Agent-only lease its commands need.
      const changed = sessionID !== state.activeSession;
      cancelSubscription(true);
      clearPendingSession();
      state.activeSession = sessionID;
      state.attachedSession = sessionID;
      if (changed) {
        agentQueueGenerationRef.current += 1;
        agentInterruptGenerationRef.current += 1;
        agentInterruptInFlightRef.current.clear();
        inputQueueRef.current.clear();
        terminalRef.current?.clear();
        clearTerminalSearch();
        recoveryAnchorRef.current = null;
        setAgentViewOverride(null);
      }
      focusedSessionRef.current = null;
      setFocusedSessionID(null);
      setActiveSession(sessionID);
      setAttachedSession(sessionID);
      setEmptyOverride(null);
      setHasNewTerminalOutput(false);
      setTerminalReadySession(sessionID);
      claimSessionFocus(sessionID, true);
      return;
    }
    if (!force && sessionID === state.attachedSession) {
      // Roster broadcasts re-enter this branch too, but the session is
      // already attached and streaming. Only an explicit entry (tab click)
      // should force a repaint and reclaim DOM focus; doing that on every
      // roster makes mobile redraw the terminal constantly. Mobile still
      // reclaims protocol focus so a re-adopted runtime gets the phone
      // viewport back; the server now treats same-size claims as no-ops.
      if (explicit) {
        refreshTerminal();
        if (isCoarsePointer()) requestSessionFocus(true);
        else terminalRef.current?.focus();
      } else if (isCoarsePointer()) {
        requestSessionFocus(true);
      }
      return;
    }
    pendingSessionRef.current = sessionID;
    setPendingSessionID(sessionID);
    setHasNewTerminalOutput(false);
    const changed = sessionID !== state.activeSession;
    state.activeSession = sessionID;
    state.attachedSession = null;
    focusRequestGenerationRef.current += 1;
    if (changed) {
      agentQueueGenerationRef.current += 1;
      agentInterruptGenerationRef.current += 1;
      agentInterruptInFlightRef.current.clear();
    }
    setTerminalReadySession(null);
    snapshotPendingRef.current = true;
    recoveryApplyingRef.current = false;
    pendingAtomicStateRef.current = null;
    stagedRecoveryOutputRef.current = [];
    batcherRef.current?.reset();
    focusedSessionRef.current = null;
    setFocusedSessionID(null);
    if (changed) inputQueueRef.current.clear();
    setActiveSession(sessionID);
    setAttachedSession(null);
    setEmptyOverride(null);
    sentTerminalSizeRef.current = null;
    if (changed) {
      terminalRef.current?.clear();
      clearTerminalSearch();
      recoveryAnchorRef.current = null;
      setAgentViewOverride(null);
    }
    beginSubscription(sessionID, terminalRef.current);
  }, [announceFeedback, beginSubscription, cancelSubscription, claimSessionFocus, clearPendingSession, clearTerminalSearch, recordNavigation, refreshTerminal]);

  // Replaces a chat Session with a terminal Session that resumes the same
  // provider conversation (RFC 0023 §6.12), launched with this device's
  // terminal preset for the provider.
  const handoffChatSession = useCallback(async sessionID => {
    const session = appStateRef.current.catalog?.sessions?.get?.(sessionID);
    const kind = String(session?.agentProvider || session?.kind || "").toLowerCase();
    const command = String(presetCommands[kind] || "").trim() || defaultAgentLaunchCommand(kind);
    const result = await requestAgent("session.handoff", { id: sessionID, command });
    terminalFreeSessionsRef.current.delete(sessionID);
    if (result?.id && appStateRef.current.activeSession === sessionID) attachSession(result.id);
    return result;
  }, [attachSession, presetCommands, requestAgent]);
  attachSessionRef.current = attachSession;

  const createSession = useCallback((kind, targetWorkspaceID = null, settings = {}) => {
    const workspaceID = targetWorkspaceID
      || appStateRef.current.activeWorkspace
      || selectedWorkspaceID;
    if (!reserveWorkspaceSession(creatingSessionWorkspaceIDsRef.current, workspaceID)) {
      return false;
    }
    const preset = orderedPresets.find(value => value.kind === kind) || orderedPresets[0];
    const creationToken = { workspaceID, kind: preset.kind };
    markWorkspaceCreation(workspaceID, true);
    const finish = () => {
      releaseWorkspaceSession(creatingSessionWorkspaceIDsRef.current, workspaceID);
      markWorkspaceCreation(workspaceID, false);
      if (creatingSessionKindRef.current === creationToken) {
        creatingSessionKindRef.current = null;
        setCreatingSessionKind(null);
      }
    };
    if (appStateRef.current.activeWorkspace === workspaceID) {
      creatingSessionKindRef.current = creationToken;
      setCreatingSessionKind(preset.kind);
    }
    // The preset title is presentation copy for the button and the starting
    // message; it must not become the session's user-set custom title, which
    // would suppress automatic AI title generation. The Host derives the
    // default display title from the kind when no explicit title is given.
    // A Chat session is the same provider driven over ACP: the Host picks the
    // provider's ACP server, so no terminal launch command is sent.
    const createParams = settings?.handler === "acp"
      ? { workspace: workspaceID, kind: preset.kind, agentHandler: "acp" }
      : {
        workspace: workspaceID,
        kind: preset.kind,
        command: agentLaunchCommand(presetCommands[preset.kind] || "", preset.kind, settings),
      };
    const sent = request("session.create", createParams, result => {
      finish();
      const isCurrentWorkspace = appStateRef.current.activeWorkspace === workspaceID;
      if (isCurrentWorkspace) {
        setSessionSheetOpen(false);
        setSessionSheetInitialKind("");
        announceFeedback(`${preset.title} session created`, "success");
      }
      const sessionID = result?.id;
      if (sessionID && isACPSession(result)) terminalFreeSessionsRef.current.add(sessionID);
      if (sessionID && shouldAttachCreatedSession(
        appStateRef.current.activeWorkspace,
        workspaceID,
      )) {
        attachSession(sessionID);
      }
    }, detail => {
      finish();
      const isCurrentWorkspace = appStateRef.current.activeWorkspace === workspaceID;
      if (isCurrentWorkspace) {
        setConnectionStatus({ message: detail, online: false });
        announceFeedback(detail || `Unable to create ${preset.title} session`, "error");
        setEmptyOverride({ loading: false, message: detail });
      }
    });
    if (appStateRef.current.activeWorkspace === workspaceID) {
      setEmptyOverride({
        loading: true,
        message: sent ? `Starting ${preset.title}…` : "Waiting for connection…",
      });
    }
    if (!sent) {
      finish();
      if (appStateRef.current.activeWorkspace === workspaceID) {
        announceFeedback("Session creation unavailable while disconnected", "error");
      }
      connectionRef.current?.reconnectNow();
    }
    return sent;
  }, [announceFeedback, attachSession, markWorkspaceCreation, orderedPresets, presetCommands, request, selectedWorkspaceID]);

  const chooseWorkspace = useCallback((workspaceID, preferredSessionID = null, automaticEntry = true) => {
    const state = appStateRef.current;
    // A workspace gesture supersedes an in-flight tab handoff. Clear its
    // visual gate before rendering the new workspace so a stale tab ID cannot
    // disable the next workspace's controls.
    clearPendingSession();
    const previousWorkspaceID = state.activeWorkspace;
    if (previousWorkspaceID && previousWorkspaceID !== workspaceID) {
      persistCurrentGitUI(previousWorkspaceID);
    }
    const sessionID = resolveWorkspaceSession(
      state.catalog,
      workspaceID,
      state.navigationMemory,
      preferredSessionID,
    );
    const nextTabs = workspaceTabs(state.catalog, workspaceID);
    recordNavigation(state.catalog, workspaceID, sessionID);
    state.activeWorkspace = workspaceID;
    state.activeSession = null;
    state.attachedSession = null;
    setTerminalReadySession(null);
    focusedSessionRef.current = null;
    setFocusedSessionID(null);
    setActiveWorkspace(workspaceID);
    if (previousWorkspaceID !== workspaceID) {
      if (creatingSessionKindRef.current?.workspaceID === previousWorkspaceID) {
        creatingSessionKindRef.current = null;
        setCreatingSessionKind(null);
      }
      restoreGitUIForWorkspace(workspaceID);
    }
    setActiveSession(null);
    setAttachedSession(null);
    setEmptyOverride(null);
    setAgentViewOverride(null);
    batcherRef.current?.reset();
    terminalRef.current?.clear();
    clearTerminalSearch();
    recoveryAnchorRef.current = null;
    snapshotPendingRef.current = true;
    recoveryApplyingRef.current = false;
    pendingAtomicStateRef.current = null;
    stagedRecoveryOutputRef.current = [];
    setDrawerOpen(false);

    if (sessionID) attachSession(sessionID, true);
    else if (nextTabs.length) attachSession(nextTabs[0].id, true);
    else {
      cancelSubscription();
      const automaticKind = automaticSessionKind({
        tabs: nextTabs,
        pending: creatingSessionWorkspaceIDsRef.current.has(workspaceID),
        explicit: automaticEntry,
        autoStartAI,
        presets: visiblePresets,
      });
      if (automaticKind) createSession(automaticKind, workspaceID);
    }
  }, [attachSession, autoStartAI, cancelSubscription, clearPendingSession, clearTerminalSearch, createSession, persistCurrentGitUI, recordNavigation, restoreGitUIForWorkspace, visiblePresets]);

  const chooseSessionPreset = useCallback((kind, settings, workspaceID = null) => {
    const targetWorkspaceID = workspaceID || selectedWorkspaceID;
    if (targetWorkspaceID && targetWorkspaceID !== appStateRef.current.activeWorkspace) {
      chooseWorkspace(targetWorkspaceID, null, false);
    }
    createSession(kind, targetWorkspaceID, settings);
  }, [chooseWorkspace, createSession, selectedWorkspaceID]);

  const openSessionSheet = useCallback((kind = "") => {
    setSessionSheetInitialKind(kind);
    setSessionSheetOpen(true);
  }, []);

  const closeSessionSheet = useCallback(() => {
    setSessionSheetOpen(false);
    setSessionSheetInitialKind("");
  }, []);

  const updatePresetCommand = useCallback((kind, command) => {
    setPresetCommands(previous => {
      const next = { ...previous, [kind]: command };
      localStorage.setItem(storageKeys.presetCommands, JSON.stringify(next));
      return next;
    });
  }, []);

  const movePreset = useCallback((kind, offset) => {
    setPresetOrder(previous => {
      const next = moveSessionPreset(previous, kind, offset);
      localStorage.setItem(storageKeys.presetOrder, JSON.stringify(next));
      return next;
    });
  }, []);

  const updatePresetVisibility = useCallback((kind, visible) => {
    setHiddenPresets(previous => {
      const hidden = new Set(previous);
      if (visible) hidden.delete(kind);
      else hidden.add(kind);
      const next = sessionPresets.map(preset => preset.kind).filter(value => hidden.has(value));
      localStorage.setItem(storageKeys.hiddenPresets, JSON.stringify(next));
      return next;
    });
  }, []);

  const openWorkspace = useCallback((workspaceID, explicit = false) => {
    // A normal workspace-open gesture is opt-in through Settings. The
    // project-row plus button passes explicit=true and remains a deliberate
    // New Session action regardless of this default.
    chooseWorkspace(workspaceID, null, !explicit);
    const tabs = workspaceTabs(appStateRef.current.catalog, workspaceID);
    if (!creatingSessionWorkspaceIDsRef.current.has(workspaceID)
      && (explicit || (autoOpenShell && tabs.length === 0))) {
      createSession("shell", workspaceID);
    }
  }, [autoOpenShell, chooseWorkspace, createSession]);

  const acceptRoster = useCallback(message => {
    const isDelta = message?.t === "roster.delta";
    const nextRoster = isDelta
      ? applyRosterDelta(rosterRef.current, message)
      : rosterFromMessage(message);
    if (!nextRoster) {
      // A delta without the matching baseline (or with a revision gap) is not
      // safe to merge. Ask the Host for a fresh authoritative snapshot once;
      // reconnecting is reserved for an actually broken transport.
      if (!rosterRefreshInFlightRef.current) {
        rosterRefreshInFlightRef.current = true;
        const sent = request("roster", {}, result => {
          rosterRefreshInFlightRef.current = false;
          acceptRoster(result);
        }, detail => {
          rosterRefreshInFlightRef.current = false;
          setConnectionStatus({ message: detail || "Unable to refresh roster", online: false });
        });
        if (!sent) rosterRefreshInFlightRef.current = false;
      }
      return;
    }
    // A full snapshot is authoritative. Delta responses can race a recovery
    // request, so never roll a known revision backwards.
    const previousRoster = rosterRef.current;
    if (!isDelta && previousRoster?.revision != null && nextRoster.revision !== null
      && nextRoster.revision < previousRoster.revision) {
      rosterRefreshInFlightRef.current = false;
      return;
    }
    rosterRef.current = nextRoster;
    if (!isDelta) rosterRefreshInFlightRef.current = false;
    clearMaintenanceTimeout();
    connectionRef.current?.markStable();
    loadRemoteSettings();
    const nextCatalog = buildCatalog(nextRoster);
    const state = appStateRef.current;
    const completedSessions = agentTurnCompletionTrackerRef.current.observe(nextCatalog.sessions.values());
    const previousWorkspaceID = state.activeWorkspace;
    const nextWorkspaceID = resolveRestoredWorkspace(nextCatalog, state.activeWorkspace, state.activeSession);
    const nextSessionID = nextWorkspaceID
      ? resolveWorkspaceSession(nextCatalog, nextWorkspaceID, state.navigationMemory, state.activeSession)
      : null;
    const nextTabs = nextWorkspaceID ? workspaceTabs(nextCatalog, nextWorkspaceID) : [];
    const activeTabWasRemoved = state.activeSession && !nextTabs.some(tab => tab.id === state.activeSession);

    state.catalog = nextCatalog;
    state.activeWorkspace = nextWorkspaceID;
    setCatalog(nextCatalog);
    setActiveWorkspace(nextWorkspaceID);
    if (previousWorkspaceID !== nextWorkspaceID) {
      if (previousWorkspaceID) persistCurrentGitUI(previousWorkspaceID);
      restoreGitUIForWorkspace(nextWorkspaceID);
    }
    setEmptyOverride(null);

    if (activeTabWasRemoved) {
      state.activeSession = null;
      state.attachedSession = null;
      setTerminalReadySession(null);
      focusedSessionRef.current = null;
      setFocusedSessionID(null);
      setActiveSession(null);
      setAttachedSession(null);
      setAgentViewOverride(null);
      batcherRef.current?.reset();
      terminalRef.current?.clear();
      clearTerminalSearch();
      recoveryAnchorRef.current = null;
      snapshotPendingRef.current = true;
      recoveryApplyingRef.current = false;
      pendingAtomicStateRef.current = null;
      stagedRecoveryOutputRef.current = [];
    }

    // Every roster delta lands here; keep the status object when it already
    // reads Connected so the delta does not re-render on its account.
    setConnectionStatus(previous => (previous.online && previous.message === "Connected"
      ? previous
      : { message: "Connected", online: true }));
    presenter().live();
    setEmptyOverride(null);
    if (gitNeedsReloadRef.current || fileDiffNeedsReloadRef.current) {
      gitNeedsReloadRef.current = false;
      gitLoadingRef.current = null;
      if (gitOpenRef.current && nextWorkspaceID) {
        loadGitPanel(true, nextWorkspaceID);
        if (fileDiffNeedsReloadRef.current && fileViewRef.current) {
          const pendingView = fileViewRef.current;
          openFileView(pendingView, pendingView.commit || "", nextWorkspaceID);
        }
      }
    }
    if (nextSessionID) {
      const rememberedSessionID = state.navigationMemory?.sessionByWorkspaceID?.[nextWorkspaceID];
      const hasRememberedSession = rememberedSessionID
        && nextTabs.some(tab => tab.id === rememberedSessionID);
      const preferred = (!state.activeSession || activeTabWasRemoved) && !hasRememberedSession
        ? nextTabs.find(tab =>
          isSupportedAgentSession(tab),
        )
        : null;
      // A switch the user made while the socket was down outranks whatever the
      // roster would otherwise restore, so the queued click is not quietly
      // replaced by the Session the workspace gets back by default.
      const sessionID = deferredSwitchSession() || preferred?.id || nextSessionID;
      recordNavigation(nextCatalog, nextWorkspaceID, sessionID);
      attachSession(sessionID, false, false, false);
    }
    else if (activeTabWasRemoved) {
      cancelSubscription();
    }
    // A switch asked for while the socket was down is replayed here: the roster
    // above already reattached the Session when it could, so this only fires
    // for an intent the roster did not resolve on its own.
    resumeDeferredSwitch();
    for (const sessionID of completedSessions) {
      agentCompletionEventsRef.current.emit({ sessionID });
    }
  }, [applyRosterDelta, attachSession, cancelSubscription, clearMaintenanceTimeout, clearTerminalSearch, deferredSwitchSession, loadGitPanel, loadRemoteSettings, openFileView, persistCurrentGitUI, presenter, recordNavigation, request, resumeDeferredSwitch, restoreGitUIForWorkspace]);

  const acceptMessage = useCallback((event, parsed) => {
    if (event.data instanceof ArrayBuffer) {
      const bytes = new Uint8Array(event.data);
      const decoded = decodeFrame(bytes);
      const active = appStateRef.current.activeSession;
      const subscription = subscriptionRef.current;
      if (decoded?.type === "atomicState") {
        if (active !== decoded.header.sessionID
          || subscription.sessionID !== decoded.header.sessionID
          || !["syncing", "applying"].includes(subscription.status)) return;
        if (decoded.header.format !== "ghostline-vt-replay-v1") {
          setConnectionStatus({ message: "Unsupported terminal state", online: false });
          connectionRef.current?.stop();
          return;
        }
        // The state is installed only at the synced boundary. Keeping it
        // opaque here prevents a renderer from exposing a partial snapshot.
        pendingAtomicStateRef.current = decoded;
        snapshotPendingRef.current = true;
        return;
      }
      if (decoded?.type === "output"
        && active === decoded.header.sessionID
        && subscription.sessionID === decoded.header.sessionID
        && ["syncing", "applying", "synced"].includes(subscription.status)) {
        const current = recoveryAnchorRef.current;
        if (snapshotPendingRef.current || recoveryApplyingRef.current) {
          stagedRecoveryOutputRef.current.push(decoded);
          return;
        }
        if (current) {
          if (decoded.header.epoch !== current.epoch || decoded.header.sequence !== current.sequence) {
            // Protocol 4 recovery always starts from a fresh atomic state;
            // never render an out-of-order frame into the visible surface.
            connectionRef.current?.reset();
            return;
          }
          recoveryAnchorRef.current = {
            epoch: decoded.header.epoch,
            sequence: current.sequence + decoded.header.payloadLength,
          };
        }
        batcherRef.current?.enqueue(decoded.payload);
      } else if (isBinaryEnvelope(bytes)) {
        // Every protocol-4 binary message is a DENB frame. Raw PTY bytes and
        // malformed envelopes are rejected instead of being fed to xterm.
        connectionRef.current?.reset();
      } else {
        connectionRef.current?.reset();
      }
      return;
    }

    let message;
    try {
      message = parsed !== undefined ? parsed : JSON.parse(event.data);
    } catch {
      batcherRef.current?.flush();
      setConnectionStatus({ message: "Protocol error", online: false });
      connectionRef.current?.reset();
      return;
    }

    // Control messages, exit messages, and recovery markers must never jump
    // ahead of buffered terminal bytes; flush the batch first. Agent batches
    // and runtime metadata never touch the terminal, and while an answer
    // streams they would otherwise flush it many times a frame.
    if (message?.t !== "agent.events" && message?.t !== "runtimeMetadata") batcherRef.current?.flush();

    switch (message.t) {
    case "welcome":
      clearHostWaitCopy();
      setHostReached(true);
      if (typeof message.host?.name === "string" && message.host.name.trim()) {
        hostNameRef.current = message.host.name.trim();
        setHostName(hostNameRef.current);
      }
      try {
        if (!message.host?.id || !message.accessScopeId) throw new Error("Host welcome is missing host.id or accessScopeId");
        const previousNamespace = agentReplicaNamespaceRef.current;
        // Rotate the object identity even when host/scope values are unchanged.
        // This fences async work started on the previous socket while keeping
        // the durable IndexedDB namespace stable.
        agentReplicaNamespaceRef.current = agentReplicaNamespace(message.host.id, message.accessScopeId);
        if (previousNamespace?.hostId !== message.host.id || previousNamespace?.accessScopeId !== message.accessScopeId) {
          setAgentStateBySession({});
          agentHistoryRequestRef.current.clear();
        }
        agentConnectionGenerationRef.current += 1;
        setAgentConnectionGeneration(agentConnectionGenerationRef.current);
      } catch {
        agentReplicaNamespaceRef.current = null;
        setConnectionStatus({ message: "Invalid Host identity", online: false });
        connectionRef.current?.stop();
        break;
      }
      agentCapabilitiesRef.current = new Set(
        Array.isArray(message.capabilities)
          ? message.capabilities.filter(value => typeof value === "string")
          : [],
      );
      // Relay only sends a welcome once it holds an authorized Host tunnel, so
      // the connection is usable here. Waiting for the roster would spend
      // another round trip inside the grace period, which measured as the
      // difference between a silent reconnect and a flash of the red banner.
      presenter().live();
      break;
    case "response": {
      const handler = pendingRequestsRef.current.get(message.id);
      clearPendingRequest(pendingRequestsRef.current, message.id);
      if (!message.ok) {
        const detail = typeof message.error === "object"
          ? (message.error?.message || "Request failed")
          : (message.error || "Request failed");
        const structured = {
          code: typeof message.code === "string" ? message.code : "",
          details: message.details && typeof message.details === "object" ? message.details : null,
          indeterminate: message.code === "command_indeterminate",
        };
        if (handler?.onError) {
          // Keep the first argument source-compatible for existing UI code,
          // while exposing the RFC 0016 error code/details to recovery paths.
          handler.onError(detail, structured);
        } else {
          setConnectionStatus({ message: detail, online: false });
          setEmptyOverride({ loading: false, message: detail });
        }
      } else {
        handler?.onResult?.(message.result);
      }
      break;
    }
    case "roster":
    case "roster.delta":
      acceptRoster(message);
      break;
    case "attached": {
      const subscription = subscriptionRef.current;
      if (appStateRef.current.activeSession !== message.session
        || subscription.sessionID !== message.session
        || subscription.status !== "acknowledged") break;
      subscription.status = "syncing";
      focusedSessionRef.current = null;
      setFocusedSessionID(null);
      setActiveSession(message.session);
      // `attached` only acknowledges the subscription. The terminal remains
      // behind the neutral loading surface until the atomic state has been
      // written and the matching `synced` marker has rendered.
      terminalRef.current?.reset();
      batcherRef.current?.reset();
      pendingAtomicStateRef.current = null;
      stagedRecoveryOutputRef.current = [];
      recoveryApplyingRef.current = false;
      snapshotPendingRef.current = true;
      // Input may be sent as soon as the subscription is acknowledged. The
      // terminal itself remains covered until the matching synced marker has
      // finished applying the atomic state below.
      markAttachReady(message.session, true, false);
      setTerminalReadySession(null);
      setEmptyOverride(null);
      if (Number.isFinite(message.epoch) && Number.isFinite(message.sequence)) {
        recoveryAnchorRef.current = {
          epoch: message.epoch,
          sequence: message.sequence,
        };
      } else {
        // A v4 Host always pairs the attached marker with an atomic recovery
        // boundary; missing metadata is a protocol error, never a raw-stream
        // fallback.
        connectionRef.current?.reset();
        break;
      }
      break;
    }
    case "created":
      appStateRef.current.activeSession = null;
      appStateRef.current.attachedSession = null;
      setTerminalReadySession(null);
      focusedSessionRef.current = null;
      setFocusedSessionID(null);
      setActiveSession(null);
      setAttachedSession(null);
      setEmptyOverride(null);
      attachSession(message.session);
      break;
    case "synced": {
      const subscription = subscriptionRef.current;
      if (appStateRef.current.activeSession !== message.session
        || subscription.sessionID !== message.session
        || subscription.status !== "syncing") break;
      subscription.status = "applying";
      const generation = subscription.generation;
      const state = pendingAtomicStateRef.current;
      if (!state
        || state.header.sessionID !== message.session
        || state.header.epoch !== message.epoch
        || state.header.sequence !== message.sequence) {
        subscription.status = "failed";
        connectionRef.current?.reset();
        break;
      }
      pendingAtomicStateRef.current = null;
      recoveryApplyingRef.current = true;
      snapshotPendingRef.current = true;
      const terminal = terminalRef.current;
      if (!terminal) {
        subscription.status = "failed";
        connectionRef.current?.reset();
        break;
      }
      terminal.reset();
      const write = (payload, callback) => {
        // xterm does not guarantee that an empty write invokes its callback;
        // an empty Ghostline checkpoint is still a valid atomic state and
        // must release the gate at the same boundary as a non-empty one.
        if (payload.length === 0) {
          queueMicrotask(callback);
        } else {
          terminal.write(payload, callback);
        }
      };
      const finish = () => {
        if (subscriptionRef.current !== subscription
          || subscription.generation !== generation
          || appStateRef.current.activeSession !== message.session
          || subscription.status !== "applying") {
          recoveryApplyingRef.current = false;
          return;
        }
        const staged = stagedRecoveryOutputRef.current;
        stagedRecoveryOutputRef.current = [];
        if (staged.length > 0) {
          let total = 0;
          for (const frame of staged) total += frame.payload.length;
          const merged = new Uint8Array(total);
          let offset = 0;
          for (const frame of staged) {
            if (frame.header.epoch !== message.epoch
              || frame.header.sequence !== message.sequence + offset) {
              subscription.status = "failed";
              connectionRef.current?.reset();
              return;
            }
            merged.set(frame.payload, offset);
            offset += frame.payload.length;
          }
          write(merged, finish);
          return;
        }
        recoveryAnchorRef.current = {
          epoch: message.epoch,
          sequence: message.sequence,
        };
        recoveryApplyingRef.current = false;
        snapshotPendingRef.current = false;
        requestAnimationFrame(() => {
          if (subscriptionRef.current !== subscription
            || subscription.generation !== generation
            || appStateRef.current.activeSession !== message.session
            || subscription.status !== "applying") return;
          fitTerminal();
          terminal.scrollToBottom();
          // The write callback means xterm has consumed the bytes; release
          // the neutral surface one frame later so its renderer has also
          // painted the restored grid before the overlay disappears.
          markPresentationReady(message.session);
          if (autoFocusOnAttachRef.current && document.hasFocus() && !isCoarsePointer()) {
            terminal.focus();
            if (focusedSessionRef.current !== message.session) requestSessionFocus(true);
          }
        });
      };
      write(state.payload, finish);
      break;
    }
    case "agent.events": {
      const namespace = agentReplicaNamespaceRef.current;
      const connectionGeneration = agentConnectionGenerationRef.current;
      const streamID = String(message.streamId || "").trim();
      const incoming = Array.isArray(message.events) ? message.events : [];
      if (!namespace || !streamID || incoming.length === 0) break;
      const sessionEntry = [...(appStateRef.current.catalog?.sessions?.values?.() || [])]
        .find(session => session.agentExecutionId === streamID);
      const sessionID = sessionEntry?.id;
      if (!sessionID) break;
      const executionID = String(sessionEntry?.agentExecutionId || streamID).trim();
      if (message.executionId && String(message.executionId).trim() !== executionID) break;
      if (incoming.some(event => (
        String(event?.streamId || "").trim() !== streamID
        || String(event?.executionId || "").trim() !== executionID
      ))) {
        setAgentActionError("Host returned an Agent event for a different execution.");
        connectionRef.current?.reset();
        break;
      }
      void (async () => {
        try {
          const replicaState = await persistAgentEvents(streamID, incoming, {}, namespace);
          if (agentReplicaNamespaceRef.current !== namespace
            || agentConnectionGenerationRef.current !== connectionGeneration) return;
          queueAgentBatch({
            namespace,
            connectionGeneration,
            sessionID,
            streamID,
            executionID: message.executionId || streamID,
            incoming,
            replicaState,
          });
          if (replicaState.contiguousThrough < replicaState.headSequence) void recoverAgentGap(sessionID, streamID, namespace);
        } catch (error) {
          if (agentReplicaNamespaceRef.current !== namespace
            || agentConnectionGenerationRef.current !== connectionGeneration) return;
          setAgentStateBySession(previous => ({
            ...previous,
            [sessionID]: {
              ...(previous[sessionID] || {}),
              historyError: isAgentReplicaIntegrityError(error)
                ? "Agent stream integrity check failed; reload from Host."
                : String(error?.message || error || "Unable to persist Agent events; retrying."),
            },
          }));
          // A malformed or conflicting batch cannot be repaired by applying
          // later deltas. Reconnect through the canonical history handshake.
          connectionRef.current?.reset();
        }
      })();
      break;
    }
    case "runtimeMetadata":
      setCatalog(previous => {
        const session = previous.sessions.get(message.session);
        if (!session) return previous;
        const process = message.process || "";
        const commandLine = message.commandLine || "";
        const directory = message.directory || "";
        if (session.process === process
          && session.commandLine === commandLine
          && session.directory === directory) {
          return previous;
        }
        const sessions = new Map(previous.sessions);
        sessions.set(message.session, {
          ...session,
          process,
          commandLine,
          directory,
        });
        return { ...previous, sessions };
      });
      break;
    case "sessionDeleted":
      if (appStateRef.current.activeSession === message.session) {
        cancelSubscription();
        appStateRef.current.activeSession = null;
        appStateRef.current.attachedSession = null;
        setTerminalReadySession(null);
        focusedSessionRef.current = null;
        setFocusedSessionID(null);
        setActiveSession(null);
        setAttachedSession(null);
        batcherRef.current?.reset();
        terminalRef.current?.clear();
        clearTerminalSearch();
        recoveryAnchorRef.current = null;
        snapshotPendingRef.current = false;
        recoveryApplyingRef.current = false;
        pendingAtomicStateRef.current = null;
        stagedRecoveryOutputRef.current = [];
      }
      break;
    case "exited":
      if (appStateRef.current.activeSession === message.session
        || appStateRef.current.attachedSession === message.session) {
        cancelSubscription();
        appStateRef.current.activeSession = null;
        appStateRef.current.attachedSession = null;
        setTerminalReadySession(null);
        focusedSessionRef.current = null;
        setFocusedSessionID(null);
        setActiveSession(null);
        setAttachedSession(null);
        batcherRef.current?.reset();
        clearTerminalSearch();
        snapshotPendingRef.current = false;
        recoveryApplyingRef.current = false;
        pendingAtomicStateRef.current = null;
        stagedRecoveryOutputRef.current = [];
        terminalRef.current?.clear();
        setEmptyOverride({ loading: false, message: "Session ended" });
      }
      break;
    case "error":
      {
        clearHostWaitCopy();
        // Relay names the Host in an offline error, which is the one case where
        // a cold first load can still say which machine is away.
        if (typeof message.host_name === "string" && message.host_name.trim()) {
          hostNameRef.current = message.host_name.trim();
        }
        const detail = hostOfflineDetail(message) || connectionErrorDetail(message);
        const reportConnectionError = () => {
          setConnectionStatus({ message: detail, online: false });
          // Relay waited ~15s for the Host before sending this, and an
          // unauthorized socket will not fix itself either. Both are facts, not
          // flaps, so they skip the grace period.
          presenter().lost(detail);
          setEmptyOverride({ loading: false, message: detail });
          clearPendingSession();
          // A stated reason replaces a queued switch: the user is being told what
          // is wrong, so retrying silently underneath it would only confuse.
          clearDeferredSwitch();
          announceFeedback(detail || "Connection failed", "error");
        };
        if (detail === "unauthorized") {
          // Relay access capabilities are intentionally short lived. Rotate
          // through the HttpOnly refresh cookie once before treating an
          // unauthorized socket as terminal; defer WelcomeScreen and error
          // chrome until refresh fails so a silent rotation never flashes.
          const hasRelayConfig = hasRelayHostID || hasRelayInviteID;
          if (hasRelayConfig) {
            if (!relayRefreshInFlightRef.current) {
              relayRefreshInFlightRef.current = true;
              presenter().unsettled("Reconnecting…");
              runtime.refresh().then(token => {
                relayRefreshInFlightRef.current = false;
                const connection = connectionRef.current;
                if (!token || !connection) {
                  runtime.clearToken?.();
                  connection?.stop();
                  reportConnectionError();
                  return;
                }
                connection.token = token;
                connection.reset();
              }).catch(() => {
                relayRefreshInFlightRef.current = false;
                runtime.clearToken?.();
                connectionRef.current?.stop();
                reportConnectionError();
              });
            }
          } else {
            reportConnectionError();
            if (!runtime.usesControlPlane || !hasRelayConfig) {
              runtime.clearToken?.();
              connectionRef.current?.stop();
            }
          }
        } else {
          reportConnectionError();
        }
      }
      break;
    case "maintenance":
      scheduleMaintenanceTimeout();
      setConnectionStatus({ message: message.message || "Updating Warren…", online: false });
      // The Host announced this itself, so it is worth showing at once: the
      // wait is real and the user should know why the screen stopped moving.
      presenter().lost(message.message || "Updating Warren…");
      break;
    default:
      break;
    }
  }, [
    acceptRoster,
    announceFeedback,
    attachSession,
    cancelSubscription,
    clearHostWaitCopy,
    clearMaintenanceTimeout,
    clearPendingSession,
    clearDeferredSwitch,
    clearTerminalSearch,
    fitTerminal,
    markAttachReady,
    markPresentationReady,
    presenter,
    requestSessionFocus,
    scheduleMaintenanceTimeout,
  ]);

  const acceptConnectionState = useCallback(state => {
    clearMaintenanceTimeout();
    // Every transition invalidates a pending wait notice, including one armed by
    // a socket that has since been replaced.
    clearHostWaitCopy();
    if (state === "connecting") {
      // A new socket cannot carry the previous peer's subscriptions. Invalidate
      // every recovery callback before the reconnect roster reattaches the
      // selected session; do not send an unsubscribe over the closing socket.
      cancelSubscription(false);
      const namespace = agentReplicaNamespaceRef.current;
      if (namespace) {
        // Preserve the durable key values but change the reference so work
        // scheduled by the closing socket cannot publish into the new one.
        agentReplicaNamespaceRef.current = agentReplicaNamespace(namespace.hostId, namespace.accessScopeId);
      }
      rosterRef.current = null;
      rosterRefreshInFlightRef.current = false;
      settingsLoadedRef.current = false;
      agentCapabilitiesRef.current = new Set();
      setConnectionStatus({ message: "Connecting…", online: false });
      // Even the first attempt goes through the grace period, so a fast
      // connect never flashes "Connecting…" on screen.
      presenter().unsettled("Connecting…");
      clearPendingSession();
      return;
    }
    if (state === "open") {
      setConnectionStatus({ message: "Authenticating…", online: false });
      // The socket is up but nothing is usable until the welcome lands.
      presenter().unsettled("Authenticating…");
      scheduleHostWaitCopy();
      return;
    }
    cancelSubscription(false);
    rejectPendingRequests(pendingRequestsRef.current, "Connection lost; reconnect and retry.");
    clearPendingSession();
    // A reconnect's first roster is a baseline. Do not ring for work that
    // finished while this browser was disconnected.
    agentTurnCompletionTrackerRef.current?.reset();
    gitNeedsReloadRef.current = true;
    if (fileViewRef.current) fileDiffNeedsReloadRef.current = true;
    creatingSessionWorkspaceIDsRef.current.clear();
    setCreatingWorkspaceIDs(new Set());
    creatingSessionKindRef.current = null;
    setCreatingSessionKind(null);
    appStateRef.current.attachedSession = null;
    focusedSessionRef.current = null;
    setFocusedSessionID(null);
    setAttachedSession(null);
    setTerminalReadySession(null);
    sentTerminalSizeRef.current = null;
    batcherRef.current?.reset();
    snapshotPendingRef.current = true;
    recoveryApplyingRef.current = false;
    pendingAtomicStateRef.current = null;
    stagedRecoveryOutputRef.current = [];
    recoveryAnchorRef.current = null;
    setConnectionStatus({ message: "Reconnecting…", online: false });
    presenter().unsettled("Reconnecting…");
  }, [
    cancelSubscription,
    clearHostWaitCopy,
    clearMaintenanceTimeout,
    clearPendingSession,
    presenter,
    scheduleHostWaitCopy,
  ]);

  messageHandlerRef.current = acceptMessage;
  connectionStateHandlerRef.current = acceptConnectionState;

  useEffect(() => clearMaintenanceTimeout, [clearMaintenanceTimeout]);

  useEffect(() => clearHostWaitCopy, [clearHostWaitCopy]);

  useEffect(() => {
    const terminalHost = terminalHostRef.current;
    if (!terminalHost) return undefined;

    const terminal = new Terminal({
      theme: resolvedThemeRef.current === "light" ? lightTerminalTheme : darkTerminalTheme,
      fontFamily,
      fontSize,
      lineHeight: 1.12,
      cursorBlink: true,
      scrollback: 20000,
      allowTransparency: false,
      allowProposedApi: true,
    });
    const fitAddon = new FitAddon();
    terminal.loadAddon(fitAddon);
    terminal.loadAddon(new Unicode11Addon());
    terminal.unicode.activeVersion = "11";
    terminal.open(terminalHost);
    terminalRef.current = terminal;
    fitAddonRef.current = fitAddon;
    const stopTouchScroll = enableTerminalTouchScroll(terminal, terminalHost);
    const textarea = terminal.textarea;
    if (textarea) {
      // Hint mobile keyboards toward the English layout by default; the user
      // can still switch IMEs when they actually need CJK input.
      textarea.lang = "en-US";
      textarea.setAttribute("autocorrect", "off");
      textarea.setAttribute("autocapitalize", "off");
      textarea.setAttribute("spellcheck", "false");
      textarea.setAttribute("autocomplete", "off");
    }
    // Mobile GPUs churn through WebGL contexts while the keyboard resizes
    // the terminal, which reads as flicker. The DOM renderer is steadier on
    // touch devices; desktop keeps WebGL for large outputs.
    if (!isCoarsePointer()) {
      try {
        const webglAddon = new WebglAddon();
        terminal.loadAddon(webglAddon);
        webglAddon.onContextLoss(() => {
          // Desktop GPUs can still drop the context under memory pressure.
          // Dispose and let xterm fall back to its DOM renderer.
          webglAddonRef.current?.dispose();
          webglAddonRef.current = null;
        });
        webglAddonRef.current = webglAddon;
      } catch {
        // WebGL is optional; older browsers and some embedded webviews keep
        // the DOM renderer.
      }
    }
    const searchAddon = new SearchAddon({ highlightLimit: 2000 });
    terminal.loadAddon(searchAddon);
    searchAddonRef.current = searchAddon;
    const searchResultsSubscription = searchAddon.onDidChangeResults(({ resultIndex, resultCount }) => {
      setTerminalSearchIndex(resultIndex);
      setTerminalSearchCount(resultCount);
    });
    let overflowWhileHidden = false;
    const resyncTerminal = () => {
      // Keep the transport alive: re-attach in place and let the daemon
      // replay from the pending anchor (or a fresh snapshot). Dropping the
      // WebSocket here flashes "Connecting…" and re-auths on every output
      // burst while the user scrolls history.
      const sessionID = appStateRef.current.activeSession;
      recoveryAnchorRef.current = null;
      snapshotPendingRef.current = true;
      recoveryApplyingRef.current = false;
      pendingAtomicStateRef.current = null;
      stagedRecoveryOutputRef.current = [];
      batcher.reset();
      terminal.reset();
      if (!sessionID) return;
      appStateRef.current.attachedSession = null;
      focusedSessionRef.current = null;
      setFocusedSessionID(null);
      setAttachedSession(null);
      setTerminalReadySession(null);
      if (!beginSubscription(sessionID, terminal)) {
        // The socket is gone after all; fall back to a full reconnect.
        connectionRef.current?.reset();
      }
    };
    const batcher = new OutputBatcher({
      write: bytes => {
        const buffer = terminal.buffer.active;
        const followsOutput = buffer.viewportY === buffer.baseY;
        terminal.write(bytes);
        // Keep a terminal that is already pinned to the bottom glued to new
        // output; a user who scrolled up keeps their place.
        if (followsOutput) {
          terminal.scrollToBottom();
          setHasNewTerminalOutput(false);
        } else {
          setHasNewTerminalOutput(true);
        }
      },
      // Match the daemon's output ring retention so a dropped batch can
      // always be replayed from its anchor instead of forcing a reanchor.
      maxPending: 8 * 1024 * 1024,
      onOverflow: () => {
        // A hidden tab has no rAF ticks to drain the batcher. Reconnecting
        // there just re-serves the retained tail and overflows again, which
        // reads as a "Connecting…" loop; reset once when the tab is visible.
        if (document.hidden) {
          overflowWhileHidden = true;
          return;
        }
        resyncTerminal();
      },
    });
    batcherRef.current = batcher;
    // Scrolling through history is WebGL's worst case: the renderer rebuilds
    // texture buffers for every row, which can starve the output batcher's
    // animation frames and trigger the overflow resync above. Fall back to
    // the DOM renderer while the user is up in history, then restore WebGL
    // shortly after they return to the live output.
    let webglScrollTimer = null;
    let webglDegraded = false;
    const degradeWebGLForScroll = () => {
      if (webglDegraded || isCoarsePointer()) return;
      const addon = webglAddonRef.current;
      if (!addon) return;
      webglDegraded = true;
      webglAddonRef.current = null;
      addon.dispose();
    };
    const restoreWebGL = () => {
      if (!webglDegraded || isCoarsePointer()) return;
      webglDegraded = false;
      try {
        const addon = new WebglAddon();
        terminal.loadAddon(addon);
        addon.onContextLoss(() => {
          webglAddonRef.current?.dispose();
          webglAddonRef.current = null;
        });
        webglAddonRef.current = addon;
      } catch {
        // The context could not be rebuilt; stay on the DOM renderer.
      }
    };
    const scheduleWebGLForScroll = () => {
      const inHistory = terminal.buffer.active.viewportY < terminal.buffer.active.baseY;
      clearTimeout(webglScrollTimer);
      webglScrollTimer = null;
      if ((inHistory && webglDegraded) || (!inHistory && !webglDegraded)) return;
      webglScrollTimer = setTimeout(
        inHistory ? degradeWebGLForScroll : restoreWebGL,
        inHistory ? 250 : 1200
      );
    };
    const onTerminalScroll = () => {
      scheduleWebGLForScroll();
      const buffer = terminal.buffer.active;
      if (buffer.viewportY >= buffer.baseY) {
        setHasNewTerminalOutput(previous => (previous ? false : previous));
      }
    };
    const scrollSubscription = terminal.onScroll(onTerminalScroll);
    // xterm opens at its fallback 80x24 grid. Fit once synchronously and once
    // on the next frame so the first focus claim carries the real viewport,
    // even when fonts/layout settle after the DOM mount.
    fitTerminalToHost(fitAddon, terminalHost);
    requestAnimationFrame(() => {
      if (terminalRef.current === terminal) fitTerminalToHost(fitAddon, terminalHost);
    });
    waitForTerminalFont({ fontFamily, fontSize }).then(() => {
      if (terminalRef.current === terminal) scheduleTerminalFit();
    });

    // Mobile soft keyboards and CJK IMEs can fire xterm onData twice for the
    // same keystroke (compositionend plus the following input event). Track
    // composition state and drop exact duplicates inside a short window.
    const isTouch = isCoarsePointer();
    const deduper = new MobileInputDeduper({ isTouch });
    const onCompositionStart = () => {
      deduper.onCompositionStart();
    };
    const onCompositionEnd = () => {
      deduper.onCompositionEnd();
    };
    textarea?.addEventListener("compositionstart", onCompositionStart);
    textarea?.addEventListener("compositionend", onCompositionEnd);
    const sendDeduped = data => {
      if (!data) return;
      if (deduper.shouldSend(data)) sendInput(data);
    };
    const dataSubscription = terminal.onData(sendDeduped);
    const onTextareaInput = event => {
      // Mobile Chinese keyboards can commit full-width punctuation as an
      // `insertCompositionText`/`insertText` input event that xterm ignores
      // (it only forwards keydown and plain insertText). Forward the final
      // committed data ourselves; the deduper absorbs any xterm echo.
      if (deduper.isComposing || !event.data) return;
      const inputType = event.inputType || "";
      // Keep paste/drop/autofill on xterm's own handler so bracketed paste
      // and quoting semantics stay intact.
      if (inputType === "insertFromPaste"
        || inputType === "insertFromDrop"
        || inputType === "insertFromYank"
        || inputType === "insertReplacementText"
        || inputType.startsWith("history")
        || inputType.startsWith("delete")) {
        return;
      }
      sendDeduped(event.data);
    };
    textarea?.addEventListener("input", onTextareaInput);
    const resizeSubscription = terminal.onResize(scheduleRemoteResize);
    const onTerminalFocus = () => requestSessionFocus(true);
    const onTerminalBlur = () => {
      // Touch devices keep the protocol focus after the keyboard closes so
      // later layout changes (rotation, keyboard collapse) still reflow the
      // shell while the user is just viewing.
      if (!isCoarsePointer()) requestSessionFocus(false);
    };
    const copySelectionOnMouseUp = event => {
      // Ghostty on macOS copies a completed selection to the clipboard; mirror
      // that behavior for web mouse users. Touch selection is left to the
      // platform because automatic copying is fragile on mobile.
      if (event.pointerType !== "mouse" || !terminal.hasSelection()) return;
      const text = terminal.getSelection();
      if (text && navigator.clipboard?.writeText) {
        navigator.clipboard.writeText(text).catch(() => {});
      }
    };
    terminal.element?.addEventListener("pointerup", copySelectionOnMouseUp);
    terminal.textarea?.addEventListener("focus", onTerminalFocus);
    terminal.textarea?.addEventListener("blur", onTerminalBlur);
    const releaseWindowFocus = () => {
      if (!isCoarsePointer()) requestSessionFocus(false);
    };
    const claimTerminalFocus = () => {
      // A plain window refocus (no tab visibility change) should not steal
      // the shared PTY while search/settings keeps DOM focus. Only reclaim
      // when the terminal itself still owns DOM focus.
      if (!isCoarsePointer()
        && terminal.element?.contains(document.activeElement)) {
        requestSessionFocus(true);
      }
    };
    const claimAfterVisibility = () => {
      // Another endpoint (usually a phone) can claim the shared PTY while
      // this tab was hidden. Reclaim protocol focus with the current
      // viewport size on return so the shell is not stuck at the other
      // endpoint's geometry. DOM focus is intentionally left alone so an
      // open search/settings input keeps its keyboard focus. Touch devices
      // also reclaim here because they deliberately keep protocol focus
      // while viewing but must re-assert it after a background handoff.
      if (document.hasFocus()) requestSessionFocus(true);
    };
    let wasHidden = false;
    const handleVisibilityChange = () => {
      if (document.hidden) {
        wasHidden = true;
        releaseWindowFocus();
      } else if (wasHidden) {
        wasHidden = false;
        claimAfterVisibility();
      }
    };
    window.addEventListener("blur", releaseWindowFocus);
    window.addEventListener("focus", claimTerminalFocus);
    document.addEventListener("visibilitychange", handleVisibilityChange);
    const resizeObserver = new ResizeObserver(() => scheduleTerminalFit());
    resizeObserver.observe(terminalHost);
    const onVisibilityChange = () => {
      if (document.hidden) return;
      batcherRef.current?.wake();
      if (overflowWhileHidden) {
        overflowWhileHidden = false;
        resyncTerminal();
      }
    };
    document.addEventListener("visibilitychange", onVisibilityChange);

    return () => {
      // Invalidate callbacks before disposing xterm. A queued write callback
      // may run after this cleanup when a tab is replaced or the component is
      // unmounted; the subscription generation then makes it harmless.
      subscriptionCleanupRef.current(false);
      dataSubscription.dispose();
      resizeSubscription.dispose();
      searchResultsSubscription.dispose();
      terminal.element?.removeEventListener("pointerup", copySelectionOnMouseUp);
      textarea?.removeEventListener("compositionstart", onCompositionStart);
      textarea?.removeEventListener("compositionend", onCompositionEnd);
      textarea?.removeEventListener("input", onTextareaInput);
      terminal.textarea?.removeEventListener("focus", onTerminalFocus);
      terminal.textarea?.removeEventListener("blur", onTerminalBlur);
      window.removeEventListener("blur", releaseWindowFocus);
      window.removeEventListener("focus", claimTerminalFocus);
      document.removeEventListener("visibilitychange", handleVisibilityChange);
      resizeObserver.disconnect();
      document.removeEventListener("visibilitychange", onVisibilityChange);
      clearTimeout(webglScrollTimer);
      scrollSubscription.dispose();
      stopTouchScroll();
      if (fitTimerRef.current !== null) {
        clearTimeout(fitTimerRef.current);
        fitTimerRef.current = null;
      }
      webglAddonRef.current?.dispose();
      webglAddonRef.current = null;
      searchAddon.dispose();
      searchAddonRef.current = null;
      terminal.dispose();
      terminalRef.current = null;
      fitAddonRef.current = null;
      batcher.dispose();
      batcherRef.current = null;
    };
  }, [beginSubscription, request, requestSessionFocus, scheduleRemoteResize, scheduleTerminalFit, sendInput]);

  useEffect(() => {
    const terminal = terminalRef.current;
    if (!terminal) return;
    terminal.options.theme = resolvedTheme === "light" ? lightTerminalTheme : darkTerminalTheme;
  }, [resolvedTheme]);

  useEffect(() => {
    const terminal = terminalRef.current;
    if (!terminal) return;
    terminal.options.fontFamily = fontFamily;
    terminal.options.fontSize = fontSize;
    scheduleTerminalFit();
    waitForTerminalFont({ fontFamily, fontSize }).then(() => {
      if (terminalRef.current === terminal) scheduleTerminalFit();
    });
  }, [fontFamily, fontSize, scheduleTerminalFit]);

  useEffect(() => {
    if (activeWorkspace !== selectedWorkspaceID) setActiveWorkspace(selectedWorkspaceID);
  }, [activeWorkspace, selectedWorkspaceID]);

  useEffect(() => {
    // A new Session starts with a clean output affordance. If output arrives
    // while the user is already in its terminal, the renderer callback below
    // decides whether the prompt is needed from the actual viewport position.
    setHasNewTerminalOutput(false);
  }, [activeSession]);

  useEffect(() => {
    localStorage.setItem(storageKeys.activeWorkspace, selectedWorkspaceID || "");
  }, [selectedWorkspaceID]);

  useEffect(() => {
    localStorage.setItem(storageKeys.activeSession, activeSession || "");
  }, [activeSession]);

  useEffect(() => {
    const wasOpen = previousGitOpenRef.current;
    previousGitOpenRef.current = gitOpen;
    const opened = gitOpen && !wasOpen;
    if (opened && selectedWorkspaceID) {
      restoreGitUIForWorkspace(selectedWorkspaceID);
    } else if (!gitOpen && wasOpen && selectedWorkspaceID) {
      persistCurrentGitUI(selectedWorkspaceID);
    }
  }, [gitOpen, persistCurrentGitUI, restoreGitUIForWorkspace, selectedWorkspaceID]);

  const navigationInitializedRef = useRef(false);
  const navigationApplyKeyRef = useRef(null);
  const navigationApplyFailedRef = useRef(false);
  useEffect(() => {
    if (!navigationInitializedRef.current) {
      navigationInitializedRef.current = true;
      return;
    }
    const navigationState = uiStateFromQuery(window.location.search);
    const navigationKey = navigationLocationKey(window.location.search);
    const hasPendingResourceTarget = navigationState.projectID || navigationState.workspaceID || navigationState.sessionID;
    if (hasPendingResourceTarget && navigationApplyKeyRef.current !== navigationKey) return;
    if (navigationApplyFailedRef.current && navigationApplyKeyRef.current === navigationKey) return;
    if (!selectedWorkspaceID) return;
    const targetState = {
      projectID: selectedWorkspace?.project || null,
      workspaceID: selectedWorkspaceID,
      sessionID: activeSession,
      fileView: gitOpen && fileViewRef.current ? gitPanelUIFileView(fileViewRef.current) : null,
      viewTab: fileDiffViewRef.current.viewTab,
      diffStyle: fileDiffViewRef.current.diffStyle,
    };
    const targetSearch = replaceNavigationQuery(window.location.search, targetState);
    if (window.location.search !== targetSearch) {
      window.history.pushState(
        null,
        "",
        `${window.location.pathname}${targetSearch}${window.location.hash}`,
      );
      navigationApplyKeyRef.current = targetSearch;
      navigationApplyFailedRef.current = false;
    }
  }, [activeSession, fileDiffStyle, fileDiffViewTab, fileView, gitOpen, selectedWorkspace?.project, selectedWorkspaceID]);

  const applyNavigationStateRef = useRef(null);
  applyNavigationStateRef.current = () => {
    const currentSearch = window.location.search;
    const currentKey = navigationLocationKey(currentSearch);
    if (navigationApplyKeyRef.current === currentKey) return;
    const navigationState = uiStateFromQuery(currentSearch);
    const hasResourceTarget = navigationState.projectID || navigationState.workspaceID || navigationState.sessionID;
    if (hasResourceTarget && !connectionStatus.online) return;
    const target = resolveNavigationTarget(catalog, navigationState);
    if (target.error) {
      setEmptyOverride({ loading: false, message: target.error });
      navigationApplyKeyRef.current = currentKey;
      navigationApplyFailedRef.current = true;
      return;
    }
    navigationApplyKeyRef.current = currentKey;
    navigationApplyFailedRef.current = false;
    if (!target.workspaceID) {
      setCurrentFileView(null);
      setFileDiffView(navigationState);
      return;
    }
    chooseWorkspace(target.workspaceID, target.sessionID || null, false);
    if (navigationState.fileView) {
      setGitOpenState(true);
      openFileView(navigationState.fileView, navigationState.fileView.commit || "", target.workspaceID);
    } else {
      setCurrentFileView(null);
    }
    setFileDiffView(navigationState);
  };

  useEffect(() => {
    const listener = () => applyNavigationStateRef.current?.();
    window.addEventListener("popstate", listener);
    listener();
    return () => {
      window.removeEventListener("popstate", listener);
    };
  }, []);

  useEffect(() => {
    applyNavigationStateRef.current?.();
  }, [catalog, connectionStatus.online]);

  useEffect(() => {
    localStorage.setItem(storageKeys.navigationMemory, JSON.stringify(navigationMemory));
  }, [navigationMemory]);

  useEffect(() => {
    localStorage.setItem(storageKeys.fontFamily, fontFamily);
    localStorage.setItem(storageKeys.fontSize, String(fontSize));
  }, [fontFamily, fontSize]);

  useEffect(() => {
    localStorage.setItem(storageKeys.titleTemplate, titleTemplate);
  }, [titleTemplate]);

  useEffect(() => {
    let connection;
    let cancelled = false;
    tokenReady.then(() => {
      if (cancelled) return;
      connection = new WarrenConnection({
        url: webSocketURL(),
        token: runtime.token,
        clientID: runtime.clientID,
        getToken: () => runtime.token,
        WebSocketClass: runtime.WebSocketClass,
        capabilities: [
          "roster-delta",
          appHeartbeatCapability,
          agentCausationCapability,
          ...agentCapabilities,
        ],
        onMessage: (event, parsed) => messageHandlerRef.current(event, parsed),
        onState: state => connectionStateHandlerRef.current(state),
      });
      connectionRef.current = connection;
      // A browser with no link has nothing to authenticate with, and on a page
      // not served by a Host there is no socket to try either. Go straight to
      // the Welcome screen; pasting a link starts the connection.
      if (!runtime.token && !runtime.usesControlPlane) {
        setEmptyOverride({ loading: false, message: "unauthorized" });
        setConnectionStatus({ message: "unauthorized", online: false });
        return;
      }
      connection.start();
    });
    return () => {
      cancelled = true;
      subscriptionCleanupRef.current(false);
      connection?.stop();
      connectionRef.current = null;
    };
  }, []);

  useEffect(() => {
    // A network transition invalidates whatever delay the backoff had computed,
    // so start the next sequence from scratch.
    const reconnectForNetwork = () => connectionRef.current?.resume({ resetBackoff: true });
    // Returning to the foreground is the moment the user expects the terminal to
    // be live. A backgrounded tab has its timers throttled or frozen, so the
    // pending reconnect may be far away, and a socket frozen by the OS still
    // reports OPEN until a write fails; resume() reconnects or probes as needed.
    const resumeIfVisible = () => {
      if (document.hidden) return;
      connectionRef.current?.resume();
    };
    window.addEventListener("online", reconnectForNetwork);
    document.addEventListener("visibilitychange", resumeIfVisible);
    window.addEventListener("pageshow", resumeIfVisible);
    window.addEventListener("focus", resumeIfVisible);
    return () => {
      window.removeEventListener("online", reconnectForNetwork);
      document.removeEventListener("visibilitychange", resumeIfVisible);
      window.removeEventListener("pageshow", resumeIfVisible);
      window.removeEventListener("focus", resumeIfVisible);
    };
  }, []);

  // The Home Screen icon carries how many Sessions are waiting on a person.
  const actionableCount = useMemo(() => actionableSessionCount(catalog.tabs), [catalog.tabs]);
  useEffect(() => {
    syncAppBadge(actionableCount);
  }, [actionableCount]);

  useEffect(() => {
    if (isStandaloneDisplay()) requestPersistentStorage();
  }, []);

  const dismissInstallHint = useCallback(() => {
    writeInstallHintDismissedAt();
    setInstallHintVisible(false);
  }, []);

  useEffect(() => {
    if ("serviceWorker" in navigator && location.protocol !== "file:") {
      navigator.serviceWorker.register(serviceWorkerURL()).catch(() => {});
    }
  }, []);

  const reconnectWithAuth = useCallback(async input => {
    if (openRemoteLink(input)) return;
    const { token, url } = parseAuthInput(input);
    if (url && (url.origin !== location.origin || (url.pathname !== location.pathname && !url.hash.startsWith("#t=")))) {
      window.location.assign(url.href);
      return;
    }
    if (!token) {
      throw new Error("Please enter a valid link or token");
    }
    setEmptyOverride({ loading: true, message: "Connecting…" });
    setConnectionStatus({ message: "Connecting…", online: false });
    try {
      const authToken = await runtime.authenticate(token);
      const connection = connectionRef.current;
      if (connection) {
        connection.token = authToken;
        if (!connection.running) {
          connection.start();
        } else {
          connection.reset();
        }
      }
    } catch (error) {
      setEmptyOverride({ loading: false, message: "unauthorized" });
      setConnectionStatus({ message: "unauthorized", online: false });
      throw error;
    }
  }, []);

  const closeContextMenu = useCallback(() => setContextMenu(null), []);

  const showContextMenu = useCallback((event, items) => {
    event.preventDefault();
    // Context-menu events do not consistently move focus (notably on
    // trackpads and touch adapters). Claim the invoking control before the
    // menu mounts so its focus is restored after Escape, outside-click, or an
    // action closes the surface.
    const focusableSelector = [
      "button:not(:disabled)",
      "a[href]",
      "input:not(:disabled)",
      "select:not(:disabled)",
      "textarea:not(:disabled)",
      '[tabindex]:not([tabindex="-1"])',
    ].join(",");
    const nearestFocusable = node => {
      if (!(node instanceof HTMLElement)) return null;
      if (node.matches(focusableSelector)) return node;
      return node.closest(focusableSelector) || node.querySelector(focusableSelector);
    };
    const target = nearestFocusable(event.target)
      || nearestFocusable(event.currentTarget)
      || (document.activeElement instanceof HTMLElement ? document.activeElement : null);
    target?.focus({ preventScroll: true });
    setContextMenu({ x: event.clientX, y: event.clientY, items });
  }, []);

  const renameProject = useCallback(project => {
    setRenameDialog({
      kind: "project",
      id: project.id,
      title: "Rename project",
      message: "Choose a new name for this project.",
      fieldLabel: "Project name",
      initialValue: project.name || "",
      confirmLabel: "Rename",
    });
  }, []);

  const renameWorkspace = useCallback(workspace => {
    setRenameDialog({
      kind: "workspace",
      id: workspace.id,
      title: "Rename workspace",
      message: "Choose a new name for this workspace.",
      fieldLabel: "Workspace name",
      initialValue: workspace.name || "",
      confirmLabel: "Rename",
    });
  }, []);

  const renameSession = useCallback(session => {
    setRenameDialog({
      kind: "session",
      id: session.id,
      title: "Rename session",
      message: "Choose a new title for this session.",
      fieldLabel: "Session title",
      initialValue: sessionDisplayTitle(session),
      confirmLabel: "Rename",
    });
  }, []);

  const confirmRename = useCallback(value => {
    const dialog = renameDialog;
    if (!dialog || renamePendingRef.current) return false;
    const trimmed = value.trim();
    if (!trimmed) return false;
    const operation = { kind: dialog.kind, id: dialog.id || "" };
    renameOperationRef.current = operation;
    renamePendingRef.current = true;
    setRenamePending(true);
    const label = dialog.kind === "session" ? "Session" : dialog.kind === "workspace" ? "Workspace" : "Project";
    const succeed = () => {
      if (renameOperationRef.current !== operation) return;
      renameOperationRef.current = null;
      renamePendingRef.current = false;
      setRenamePending(false);
      setRenameDialog(null);
      announceFeedback(`${label} renamed`, "success");
    };
    const showError = detail => {
      if (renameOperationRef.current !== operation) return;
      renameOperationRef.current = null;
      renamePendingRef.current = false;
      setRenamePending(false);
      setConnectionStatus({ message: detail, online: false });
      setRenameDialog(current => current ? { ...current, error: detail || `Unable to rename ${label.toLowerCase()}.` } : current);
      announceFeedback(detail || `Unable to rename ${label.toLowerCase()}.`, "error");
    };
    let sent = false;
    if (dialog.kind === "project") {
      sent = request("project.rename", { id: dialog.id, name: trimmed }, succeed, showError);
    } else if (dialog.kind === "workspace") {
      sent = request("workspace.rename", { id: dialog.id, name: trimmed }, succeed, showError);
    } else if (dialog.kind === "session") {
      sent = request("session.rename", { id: dialog.id, title: trimmed }, succeed, showError);
    }
    if (!sent) showError("Not connected");
    return sent;
  }, [announceFeedback, renameDialog, request]);

  const toggleProjectPin = useCallback(project => {
    request("project.pin", { id: project.id, pinned: !project.pinned });
  }, [request]);

  const toggleProjectAutoImport = useCallback(project => {
    request("project.autoImportGitWorktrees", {
      project: project.id,
      enabled: !project.autoImportGitWorktrees,
    });
  }, [request]);

  const openWorktreeImport = useCallback(project => {
    if (worktreeImportInFlightRef.current) return;
    const token = { projectID: project.id, sequence: Date.now() };
    worktreeLoadRequestRef.current = token;
    setWorktreeImportDialog({
      project,
      candidates: [],
      selectedPaths: [],
      loading: true,
      error: "",
    });
    const sent = request("project.worktrees", { project: project.id }, result => {
      if (worktreeLoadRequestRef.current !== token) return;
      worktreeLoadRequestRef.current = null;
      const candidates = Array.isArray(result) ? result : [];
      setWorktreeImportDialog(current => current?.project.id === project.id
        ? { ...current, candidates, loading: false, error: "" }
        : current);
    }, detail => {
      if (worktreeLoadRequestRef.current !== token) return;
      worktreeLoadRequestRef.current = null;
      setWorktreeImportDialog(current => current?.project.id === project.id
        ? { ...current, loading: false, error: detail || "Unable to read Git worktrees." }
        : current);
    });
    if (!sent) {
      if (worktreeLoadRequestRef.current === token) worktreeLoadRequestRef.current = null;
      setWorktreeImportDialog(current => current?.project.id === project.id
        ? { ...current, loading: false, error: "The daemon is not connected. Reconnect and try again." }
        : current);
    }
  }, [request]);

  const closeWorktreeImport = useCallback(() => {
    worktreeLoadRequestRef.current = null;
    // Closing the dialog does not cancel a Host-side import. Keep the
    // duplicate-submission gate until that request settles, otherwise a quick
    // reopen can submit the same paths twice while the first import is still
    // being processed.
    if (!worktreeImportInFlightRef.current) {
      worktreeImportRequestRef.current = null;
    }
    setWorktreeImportDialog(null);
  }, []);

  const toggleWorktreeCandidate = useCallback(path => {
    setWorktreeImportDialog(current => {
      if (!current) return current;
      const candidate = current.candidates.find(value => value.path === path);
      if (!candidate || candidate.imported) return current;
      const selected = new Set(current.selectedPaths);
      if (selected.has(path)) selected.delete(path);
      else selected.add(path);
      return { ...current, selectedPaths: [...selected] };
    });
  }, []);

  const importSelectedWorktrees = useCallback(() => {
    const current = worktreeImportDialog;
    if (!current || !current.selectedPaths.length || worktreeImportInFlightRef.current) return;
    worktreeImportInFlightRef.current = true;
    const token = { projectID: current.project.id, sequence: Date.now() };
    worktreeImportRequestRef.current = token;
    worktreeLoadRequestRef.current = null;
    setWorktreeImportDialog(previous => previous ? { ...previous, loading: true, error: "" } : previous);
    const sent = request("project.worktrees.import", {
      project: current.project.id,
      paths: current.selectedPaths,
    }, () => {
      if (worktreeImportRequestRef.current !== token) return;
      worktreeImportRequestRef.current = null;
      worktreeImportInFlightRef.current = false;
      setWorktreeImportDialog(previous => previous?.project.id === current.project.id ? null : previous);
    }, detail => {
      if (worktreeImportRequestRef.current !== token) return;
      worktreeImportRequestRef.current = null;
      worktreeImportInFlightRef.current = false;
      setWorktreeImportDialog(previous => previous?.project.id === current.project.id
          ? { ...previous, loading: false, error: detail || "Unable to import selected worktrees." }
          : previous);
    });
    if (!sent) {
      if (worktreeImportRequestRef.current === token) worktreeImportRequestRef.current = null;
      worktreeImportInFlightRef.current = false;
      setWorktreeImportDialog(previous => previous?.project.id === current.project.id
          ? { ...previous, loading: false, error: "The daemon is not connected. Reconnect and try again." }
          : previous);
    }
  }, [request, worktreeImportDialog]);

  const toggleWorkspacePin = useCallback(workspace => {
    request("workspace.pin", { id: workspace.id, pinned: !workspace.pinned });
  }, [request]);

  const toggleSessionPin = useCallback(session => {
    request("session.pin", { id: session.id, pinned: !session.pinned });
  }, [request]);

  const projectContextMenu = useCallback((event, project) => {
    showContextMenu(event, projectMenuItems(project, {
      togglePin: toggleProjectPin,
      rename: renameProject,
      openImport: openWorktreeImport,
      toggleAutoImport: toggleProjectAutoImport,
    }));
  }, [openWorktreeImport, renameProject, showContextMenu, toggleProjectAutoImport, toggleProjectPin]);

  const workspaceContextMenu = useCallback((event, workspace) => {
    showContextMenu(event, workspaceMenuItems(workspace, {
      togglePin: toggleWorkspacePin,
      rename: renameWorkspace,
    }));
  }, [renameWorkspace, showContextMenu, toggleWorkspacePin]);

  const deleteSession = useCallback(session => {
    const label = sessionDisplayTitle(session) || session.id;
    setDeleteDialog({
      kind: "session",
      id: session.id,
      title: "Delete session?",
      message: `“${label}” will be terminated and removed from Warren.`,
      confirmLabel: "Delete",
    });
  }, []);

  const confirmDelete = useCallback(() => {
    const dialog = deleteDialog;
    if (!dialog || deletePendingRef.current) return false;
    const operation = { kind: dialog.kind, id: dialog.id || "" };
    deleteOperationRef.current = operation;
    deletePendingRef.current = true;
    setDeletePending(true);
    const label = dialog.kind === "session" ? "Session" : "Item";
    const succeed = () => {
      if (deleteOperationRef.current !== operation) return;
      deleteOperationRef.current = null;
      deletePendingRef.current = false;
      setDeletePending(false);
      setDeleteDialog(null);
      announceFeedback(`${label} deleted`, "success");
    };
    const failed = detail => {
      if (deleteOperationRef.current !== operation) return;
      deleteOperationRef.current = null;
      deletePendingRef.current = false;
      setDeletePending(false);
      const message = detail || `Unable to delete ${label.toLowerCase()}.`;
      setConnectionStatus({ message, online: false });
      setDeleteDialog(current => current ? { ...current, error: message } : current);
      announceFeedback(message, "error");
    };
    // Capture the endpoint identity at mutation start. A delayed response
    // from an old Host must clear only that Host's local queue and draft.
    const endpointIdentity = webSocketURL();
    const queueKey = agentQueueKey(endpointIdentity, dialog.id);
    const sent = request("session.delete", { id: dialog.id }, () => {
      if (deleteOperationRef.current !== operation) return;
      agentMessageRequestRef.current.delete(queueKey);
      delete agentQueueRef.current[queueKey];
      setAgentQueueBySession(previous => {
        if (!(dialog.id in previous)) return previous;
        const next = { ...previous };
        delete next[dialog.id];
        return next;
      });
      removeAgentDraft(localStorage, endpointIdentity, dialog.id);
      removeAgentQueue(localStorage, endpointIdentity, dialog.id);
      // If the deleted session owns the visible terminal, clear it right away
      // instead of waiting for the next roster broadcast. The empty-state
      // overlay is opaque, but the xterm surface behind it must not keep the
      // last agent screen.
      const current = appStateRef.current;
      if (current.activeSession === dialog.id || current.attachedSession === dialog.id) {
        cancelSubscription();
        current.activeSession = null;
        current.attachedSession = null;
        setActiveSession(null);
        setAttachedSession(null);
        terminalRef.current?.clear();
        batcherRef.current?.reset();
        recoveryAnchorRef.current = null;
        setTerminalReadySession(null);
        snapshotPendingRef.current = false;
        recoveryApplyingRef.current = false;
        pendingAtomicStateRef.current = null;
        stagedRecoveryOutputRef.current = [];
      }
      succeed();
    }, failed);
    if (!sent) failed("Not connected");
    return sent;
  }, [announceFeedback, cancelSubscription, deleteDialog, request]);

  const sessionContextMenu = useCallback((event, session) => {
    showContextMenu(event, sessionMenuItems(session, {
      togglePin: toggleSessionPin,
      rename: renameSession,
      commandHistory: isShellHistorySession(session) ? openCommandHistory : undefined,
      search: openTerminalSearch,
      delete: deleteSession,
    }));
  }, [deleteSession, openCommandHistory, openTerminalSearch, renameSession, showContextMenu, toggleSessionPin]);

  const openMobileMoreMenu = useCallback(event => {
    const state = appStateRef.current;
    const session = state.activeSession ? state.catalog?.sessions.get(state.activeSession) : null;
    // Mobile has no right-click; the menu renders as a bottom action sheet.
    showContextMenu(event, mobileMoreMenuItems(session, {
      gitOpen: gitOpenRef.current,
      openSearch: () => setSearchOpen(true),
      toggleGit: () => setGitOpenState(open => !open),
      togglePin: toggleSessionPin,
      rename: renameSession,
      commandHistory: isShellHistorySession(session) ? openCommandHistory : undefined,
      search: openTerminalSearch,
      delete: deleteSession,
    }));
  }, [deleteSession, openCommandHistory, openTerminalSearch, renameSession, setGitOpenState, showContextMenu, toggleSessionPin]);

  const openSettings = useCallback(() => {
    navigationBeforeSettingsRef.current = captureNavigationPosition(appStateRef.current);
    setSearchOpen(false);
    clearTerminalSearch();
    setSettingsOpen(true);
  }, [clearTerminalSearch]);

  const closeSettings = useCallback(() => {
    const previousPosition = navigationBeforeSettingsRef.current;
    navigationBeforeSettingsRef.current = null;
    const restoredPosition = restoreNavigationPosition(previousPosition, appStateRef.current.catalog);
    const state = appStateRef.current;
    const sessionWasInvalidated = Boolean(previousPosition?.sessionID && !restoredPosition?.sessionID);
    if (restoredPosition && (
      restoredPosition.workspaceID !== state.activeWorkspace
      || restoredPosition.sessionID !== state.activeSession
      || state.attachedSession !== restoredPosition.sessionID
      || sessionWasInvalidated
    )) {
      chooseWorkspace(restoredPosition.workspaceID, restoredPosition.sessionID, false);
    }
    setSettingsOpen(false);
    returnFocusToTerminal();
  }, [chooseWorkspace, returnFocusToTerminal]);

  const closeSearch = useCallback(() => {
    setSearchOpen(false);
    returnFocusToTerminal();
  }, [returnFocusToTerminal]);

  useEffect(() => {
    const handleKeyDown = event => {
      const modifier = event.metaKey || event.ctrlKey;
      if (renameDialog || deleteDialog) return;
      if (event.key === "Escape" && terminalSearchOpen) {
        closeTerminalSearch();
        return;
      }
      if (event.key === "Escape" && gitOpen && fileView) {
        event.preventDefault();
        closeFileView();
        return;
      }
      if (event.key === "Escape" && drawerOpen) {
        setDrawerOpen(false);
        return;
      }
      if (event.key === "Escape" && searchOpen) {
        closeSearch();
        return;
      }
      if (event.key === "Escape" && settingsOpen) {
        closeSettings();
        return;
      }
      if (settingsOpen || searchOpen || !modifier) return;
      if (event.key.toLowerCase() === "k") {
        event.preventDefault();
        setSearchOpen(true);
      } else if (event.key.toLowerCase() === "f") {
        // Leave browser find intact when the terminal is hidden behind the
        // Agent conversation or a file diff view.
        if (agentViewActiveRef.current || (gitOpen && fileView)) return;
        event.preventDefault();
        openTerminalSearch();
      } else if (event.key === ",") {
        event.preventDefault();
        openSettings();
      }
    };
    document.addEventListener("keydown", handleKeyDown);
    return () => document.removeEventListener("keydown", handleKeyDown);
  }, [searchOpen, settingsOpen, drawerOpen, terminalSearchOpen, renameDialog, deleteDialog, gitOpen, fileView, openSettings, closeFileView, closeSearch, closeSettings, closeTerminalSearch, openTerminalSearch]);

  const chooseSearchWorkspace = useCallback(workspaceID => {
    closeSearch();
    chooseWorkspace(workspaceID);
  }, [chooseWorkspace, closeSearch]);

  const chooseSearchProject = useCallback(projectID => {
    const workspaceID = resolveProjectWorkspace(
      catalog,
      projectID,
      appStateRef.current.navigationMemory,
    );
    if (workspaceID) chooseSearchWorkspace(workspaceID);
  }, [catalog, chooseSearchWorkspace]);

  /// A search result names a resource, not a screen. A session opens inside the
  /// workspace that owns it, so the terminal the user picked is the one attached.
  const chooseSearchTarget = useCallback(target => {
    if (!target) return;
    if (target.kind === "session") {
      if (!target.workspace) return;
      closeSearch();
      chooseWorkspace(target.workspace, target.id);
      return;
    }
    if (target.kind === "workspace") {
      chooseSearchWorkspace(target.id);
      return;
    }
    if (target.kind === "project") chooseSearchProject(target.id);
  }, [chooseSearchProject, chooseSearchWorkspace, chooseWorkspace, closeSearch]);

  const updateFontFamily = useCallback(value => {
    setFontFamily(value.trim() || defaultFontFamily);
  }, []);

  const updateFontSize = useCallback(value => {
    setFontSize(clamp(Number(value) || defaultFontSize, 8, 32));
  }, []);

  const updateTitleTemplate = useCallback(value => {
    setTitleTemplate(value.trim() || defaultTitleTemplate);
  }, []);

  const updateAutoOpenShell = useCallback(enabled => {
    const previous = autoOpenShell;
    setAutoOpenShell(enabled);
    if (!request("settings.put", { autoOpenShell: enabled }, applyRemoteSettings, () => {
      setAutoOpenShell(previous);
    })) {
      setAutoOpenShell(previous);
    }
  }, [applyRemoteSettings, autoOpenShell, request]);

  const updateAutoStartAI = useCallback(enabled => {
    const previous = autoStartAI;
    setAutoStartAI(enabled);
    if (!request("settings.put", { autoStartAI: enabled }, applyRemoteSettings, () => {
      setAutoStartAI(previous);
    })) {
      setAutoStartAI(previous);
    }
  }, [applyRemoteSettings, autoStartAI, request]);

  const updateOpenAISetting = useCallback((keyOrPatch, value) => {
    const params = typeof keyOrPatch === "object" && keyOrPatch !== null
      ? { ...keyOrPatch }
      : { [keyOrPatch]: value };
    request("settings.put", params, applyRemoteSettings);
    if ("openaiBaseURL" in params) setOpenaiBaseURL(params.openaiBaseURL);
    if ("openaiModel" in params) setOpenaiModel(params.openaiModel);
    if ("openaiTitleEnabled" in params) setOpenaiTitleEnabled(params.openaiTitleEnabled);
  }, [applyRemoteSettings, request]);

  const updateAgentCompletionSound = useCallback(enabled => {
    const next = Boolean(enabled);
    setAgentCompletionSoundEnabled(next);
    saveAgentCompletionSoundEnabled(next);
  }, []);

  const previewAgentCompletionSound = useCallback(() => {
    void agentCompletionSoundRef.current?.play();
  }, []);

  const appendPlaceholder = useCallback(placeholder => {
    setTitleTemplate(previous => `${previous}${previous && !previous.endsWith(" ") ? " " : ""}${placeholder}`);
  }, []);

  const restoreDefaults = useCallback(() => {
    setTitleTemplate(defaultTitleTemplate);
    setFontFamily(defaultFontFamily);
    setFontSize(defaultFontSize);
    setPresetCommands({ ...defaultPresetCommands });
    setPresetOrder([...defaultSessionPresetOrder]);
    setHiddenPresets([...defaultHiddenSessionPresetKinds]);
    localStorage.removeItem(storageKeys.presetCommands);
    localStorage.removeItem(storageKeys.presetOrder);
    localStorage.removeItem(storageKeys.hiddenPresets);
  }, []);

  const selectedAgentEvents = selectedSession
    ? agentStateBySession[selectedSession.id]?.events || EMPTY_LIST
    : EMPTY_LIST;
  // The transcript's turns are memoized; stable callbacks let a streamed
  // batch re-render only the turn it touched.
  const openAgentLinkedSession = useCallback(sessionID => attachSessionRef.current?.(sessionID), []);
  const catalogSessionsRef = useRef(catalog?.sessions);
  catalogSessionsRef.current = catalog?.sessions;
  const agentSessionExists = useCallback(sessionID => Boolean(catalogSessionsRef.current?.get?.(sessionID)), []);
  const handleNewSession = useCallback(() => openSessionSheet(), [openSessionSheet]);
  const openSessionFromSidebar = useCallback((workspaceID, sessionID) => {
    chooseWorkspace(workspaceID, sessionID);
  }, [chooseWorkspace]);
  const chooseWorkspaceFromSidebar = useCallback(workspaceID => {
    chooseWorkspace(workspaceID);
  }, [chooseWorkspace]);
  const openWorkspaceFromSidebar = useCallback(workspaceID => {
    openWorkspace(workspaceID);
  }, [openWorkspace]);
  const openSearchPanel = useCallback(() => setSearchOpen(true), []);
  const toggleGitPanel = useCallback(() => setGitOpenState(open => !open), [setGitOpenState]);
  const isAgentSession = isSupportedAgentSession(selectedSession);
  // An ACP Session has no terminal: the Conversation surface is all there is.
  const isConversationSession = isACPSession(selectedSession)
    || Boolean(selectedSession && terminalFreeSessionsRef.current.has(selectedSession.id));
  // An integrated Codex/Claude session is only safe to message once its CLI
  // has actually started. Before the binding/transcript exists, the TUI may
  // still be on a first-run trust or resume prompt, where typed text is dropped
  // and Enter is treated as a confirmation key instead of a submit.
  const agentViewReady = Boolean(
    selectedSession?.agentSessionId || selectedAgentEvents.length > 0,
  );
  const agentViewActive = isConversationSession || Boolean(
    isAgentSession
      && (agentViewOverride === "agent" || agentViewReady)
      && agentViewOverride !== "terminal",
  );
  agentViewActiveRef.current = agentViewActive;
  const selectedAgentAttention = Boolean(
    agentStateBySession[selectedSession?.id]?.status?.attention
    || selectedSession?.agentStatus?.attention,
  );
  const showTopBarAgentToggle = isAgentSession && !isConversationSession;
  const topBarAgentToggle = useMemo(() => (
    showTopBarAgentToggle ? {
      active: agentViewActive,
      attention: selectedAgentAttention,
      onSelect: toggleAgentView,
    } : null
  ), [showTopBarAgentToggle, agentViewActive, selectedAgentAttention, toggleAgentView]);

  // Load the first history page when an agent view becomes active. Live
  // batches arrive through the WebSocket, but the full conversation is
  // fetched page by page so a huge transcript never arrives as one message.
  useEffect(() => {
    if (!agentViewActive || !selectedSession) return;
    const sessionID = selectedSession.id;
    const streamID = String(selectedSession.agentExecutionId || "").trim();
    const namespace = agentReplicaNamespaceRef.current;
    const connectionGeneration = agentConnectionGenerationRef.current;
    if (!namespace || !streamID) return;

    loadRecentAgentEventsForStream(namespace, streamID, 100).then(cached => {
      if (cached && cached.length > 0) {
        setAgentStateBySession(prev => {
          const cur = prev[sessionID] || {};
          if (!cur.events || cur.events.length === 0) {
            if (agentReplicaNamespaceRef.current !== namespace
              || agentConnectionGenerationRef.current !== connectionGeneration) return prev;
            return { ...prev, [sessionID]: { ...cur, streamId: streamID, events: mergeAgentEvents([], cached) } };
          }
          return prev;
        });
      }
    }).catch(error => {
      if (agentReplicaNamespaceRef.current !== namespace
        || agentConnectionGenerationRef.current !== connectionGeneration
        || appStateRef.current.activeSession !== sessionID) return;
      setAgentStateBySession(previous => ({
        ...previous,
        [sessionID]: {
          ...(previous[sessionID] || {}),
          historyError: String(error?.message || error || "Unable to read cached Agent events."),
        },
      }));
    });

    const state = agentStateBySession[sessionID];
    getAgentSyncState(namespace, streamID).then(syncState => {
      if (agentReplicaNamespaceRef.current !== namespace
        || agentConnectionGenerationRef.current !== connectionGeneration) return;
      const lastSeq = Number(syncState?.contiguousThrough) || 0;
      const localHighest = Math.max(lastSeq, Number(syncState?.headSequence) || 0);
      const applySubscribeResult = async (result, requestedAfter, didReset = false) => {
        if (agentReplicaNamespaceRef.current !== namespace
          || agentConnectionGenerationRef.current !== connectionGeneration
          || appStateRef.current.activeSession !== sessionID) return;
        const replay = Array.isArray(result?.events) ? result.events : [];
        const resultStreamID = String(result?.streamId || streamID).trim();
        const resultExecutionID = String(result?.executionId || streamID).trim();
        if (resultStreamID !== streamID || resultExecutionID !== streamID) {
          setAgentStateBySession(prev => ({
            ...prev,
            [sessionID]: {
              ...(prev[sessionID] || {}),
              historyError: "Host returned Agent events for a different execution.",
            },
          }));
          return;
        }
        const responseHead = Number(result?.headSequence);
        if (!didReset && Number.isFinite(responseHead) && shouldResetLocalAgentStream({
          requestedAfter,
          localHighestSequence: localHighest,
          responseHeadSequence: responseHead,
          responseEventsEmpty: replay.length === 0,
        })) {
          await clearAgentStream(namespace, streamID);
          if (agentReplicaNamespaceRef.current !== namespace
            || agentConnectionGenerationRef.current !== connectionGeneration
            || appStateRef.current.activeSession !== sessionID) return;
          setAgentStateBySession(prev => ({
            ...prev,
            [sessionID]: {
              ...(prev[sessionID] || {}),
              streamId: streamID,
              events: [],
              contiguousThrough: 0,
              headSequence: responseHead,
              historyError: "",
            },
          }));
          request("agent.events.subscribe", { streamId: streamID, afterSequence: 0, limit: 200 }, resetResult => {
            void applySubscribeResult(resetResult, 0, true);
          }, (resetError) => {
            if (agentReplicaNamespaceRef.current !== namespace
              || agentConnectionGenerationRef.current !== connectionGeneration
              || appStateRef.current.activeSession !== sessionID) return;
            setAgentStateBySession(previous => ({
              ...previous,
              [sessionID]: {
                ...(previous[sessionID] || {}),
                historyError: String(resetError || "Unable to subscribe to Agent events."),
              },
            }));
          });
          return;
        }
        try {
          const saved = await persistAgentEvents(streamID, replay, {
            headSequence: Number.isFinite(responseHead) ? responseHead : null,
            retainedFromSequence: Number(result?.retainedFromSequence) || null,
            seedContiguousWindow: requestedAfter === 0 && replay.length > 0,
            checkpointSequence: Number(result?.checkpoint?.sequence) || 0,
            checkpoint: result?.checkpoint?.state || null,
          }, namespace);
          if (agentReplicaNamespaceRef.current !== namespace
            || agentConnectionGenerationRef.current !== connectionGeneration) return;
          setAgentStateBySession(prev => {
            const cur = prev[sessionID] || {};
            const baseEvents = didReset ? [] : (cur.events || []);
            const merged = mergeAgentEvents(baseEvents, replay);
            return {
              ...prev,
              [sessionID]: {
                ...cur,
                streamId: streamID,
                executionId: result?.executionId || cur.executionId || streamID,
                events: merged,
                // The Session's selectors, plan, and context from before the
                // replayed window; the conversation projection reads them.
                stateEvents: Array.isArray(result?.stateEvents) ? result.stateEvents : cur.stateEvents || [],
                ...projectAgentControlState(merged, cur, result.checkpoint),
                contiguousThrough: saved?.contiguousThrough ?? cur.contiguousThrough ?? 0,
                headSequence: saved?.headSequence ?? Math.max(cur.headSequence || 0, Number(result?.checkpoint?.sequence) || 0),
                historyError: "",
              },
            };
          });
          if (saved && saved.contiguousThrough < saved.headSequence) {
            void recoverAgentGap(sessionID, streamID, namespace);
          }
        } catch (error) {
          if (agentReplicaNamespaceRef.current !== namespace
            || agentConnectionGenerationRef.current !== connectionGeneration
            || appStateRef.current.activeSession !== sessionID) return;
          setAgentStateBySession(prev => ({
            ...prev,
            [sessionID]: {
              ...(prev[sessionID] || {}),
              historyError: isAgentReplicaIntegrityError(error)
                ? "Unable to persist Agent events; stream quarantined."
                : String(error?.message || error || "Unable to persist Agent events; retrying."),
            },
          }));
        }
      };
      request("agent.events.subscribe", { streamId: streamID, afterSequence: lastSeq, limit: 200 }, result => {
        void applySubscribeResult(result, lastSeq, false);
      }, (error, failure = {}) => {
        if (agentReplicaNamespaceRef.current !== namespace
          || agentConnectionGenerationRef.current !== connectionGeneration
          || appStateRef.current.activeSession !== sessionID) return;
        if (failure.code !== "history_boundary" || !failure.details) {
          setAgentStateBySession(previous => ({
            ...previous,
            [sessionID]: {
              ...(previous[sessionID] || {}),
              historyError: String(error || "Unable to subscribe to Agent events."),
            },
          }));
          return;
        }
        installAgentHistoryBoundary(namespace, streamID, failure.details).then(next => {
          if (agentReplicaNamespaceRef.current !== namespace
            || agentConnectionGenerationRef.current !== connectionGeneration) return;
          setAgentStateBySession(previous => ({
            ...previous,
            [sessionID]: {
              ...(previous[sessionID] || {}),
              streamId: streamID,
              contiguousThrough: next.contiguousThrough,
              headSequence: Math.max(next.headSequence || 0, Number(failure.details.headSequence) || 0),
              historyLoaded: true,
              historyError: "",
            },
          }));
          if (next.contiguousThrough < next.headSequence) void recoverAgentGap(sessionID, streamID, namespace);
        }).catch(boundaryError => {
          if (agentReplicaNamespaceRef.current !== namespace
            || agentConnectionGenerationRef.current !== connectionGeneration
            || appStateRef.current.activeSession !== sessionID) return;
          setAgentStateBySession(previous => ({
            ...previous,
            [sessionID]: {
              ...(previous[sessionID] || {}),
              historyError: String(boundaryError?.message || boundaryError || "Unable to install Agent history boundary."),
            },
          }));
        });
      });
    }).catch(error => {
      if (agentReplicaNamespaceRef.current !== namespace
        || agentConnectionGenerationRef.current !== connectionGeneration
        || appStateRef.current.activeSession !== sessionID) return;
      setAgentStateBySession(previous => ({
        ...previous,
        [sessionID]: {
          ...(previous[sessionID] || {}),
          historyError: String(error?.message || error || "Unable to read Agent sync state."),
        },
      }));
    });

    if (!state?.historyLoaded && !state?.historyLoading && !state?.historyError) {
      loadAgentHistory(sessionID);
    }
  }, [agentConnectionGeneration, agentViewActive, selectedSession?.id]);

  // While settling, the copy stays on the last thing the user was told. The
  // dot breathes; the words do not change, because a word change reads as an
  // event and a 900ms flap is not one.
  const needsPairing = emptyOverride?.message === "unauthorized";

  const connectionView = useMemo(() => {
    const settling = connectionPresentation.state === connectionSettling;
    if (!settling) settledConnectionRef.current = connectionStatus;
    return {
      ...(settling ? settledConnectionRef.current : connectionStatus),
      presentation: connectionPresentation.state,
    };
  }, [connectionPresentation, connectionStatus]);

  return (
    <ActivityAcknowledgmentsContext.Provider value={activityAcknowledgments}>
      <TransientFeedback feedback={feedback} />
      <h1 className="visually-hidden">Warren</h1>
      {needsPairing && (
        <WelcomeScreen
          onConnect={reconnectWithAuth}
          remote={runtime.remoteApp}
          initialError={runtime.remoteError}
          expired={credentialAtLaunch || hostReached}
          installHint={installHintVisible}
        />
      )}
      {!needsPairing && !isMobile && hostReached && installHintVisible && <InstallHint onDismiss={dismissInstallHint} />}
      <div className={`app${drawerOpen ? " drawer-open" : ""}${gitOpen && !isMobile ? " git-panel-open" : ""}`} hidden={settingsOpen || needsPairing}>
        <a className="skip-link" href="#main">Skip to content</a>
        <Sidebar
          catalog={catalog}
          activeWorkspace={selectedWorkspaceID}
          activeSession={activeSession}
          hostName={hostName}
          connection={connectionView}
          onOpenSession={openSessionFromSidebar}
          onSessionContextMenu={sessionContextMenu}
          onChooseWorkspace={chooseWorkspaceFromSidebar}
          onOpenWorkspace={openWorkspaceFromSidebar}
          onNewSession={handleNewSession}
          onOpenSearch={openSearchPanel}
          onOpenSettings={openSettings}
          onWorkspaceContextMenu={workspaceContextMenu}
          creatingWorkspaceIDs={creatingWorkspaceIDs}
          creatingSession={Boolean(creatingSessionKind)}
        />
        <button type="button" className="backdrop" aria-label="Close navigation" onClick={() => setDrawerOpen(false)} />
        <main id="main" className="main" ref={mainRef} tabIndex={-1}>
          {isMobile ? (
            <MobileShell
              workspace={selectedWorkspace}
              projectName={selectedWorkspace ? catalog.projectsByID.get(selectedWorkspace.project)?.name || "" : ""}
              tabs={tabs}
              activeSession={activeSession}
              connection={connectionView}
              agentSession={isAgentSession && !isConversationSession ? selectedSession : null}
              agentViewActive={agentViewActive}
              agentAttention={selectedAgentAttention}
              onAttachSession={attachSession}
              onToggleAgentView={toggleAgentView}
              onOpenMenu={openDrawer}
              onNewSession={handleNewSession}
              onOpenMoreMenu={openMobileMoreMenu}
              onSessionContextMenu={sessionContextMenu}
              pendingSessionID={pendingSessionID}
              creatingSession={Boolean(creatingSessionKind)}
            />
          ) : (
            <>
              <TopBar
                session={selectedSession}
                workspace={selectedWorkspace}
                onNewSession={handleNewSession}
                onOpenMenu={openDrawer}
                onOpenSearch={openSearchPanel}
                onOpenCommandHistory={isShellHistorySession(selectedSession) ? () => openCommandHistory(selectedSession) : null}
                onToggleGit={toggleGitPanel}
                gitActive={gitOpen}
                creatingSession={Boolean(creatingSessionKind)}
                agentToggle={topBarAgentToggle}
              />
            </>
          )}
          <section
            className="terminal-shell"
            aria-label="Terminal"
            onPointerDown={event => {
              if (event.pointerType === "mouse" && !(gitOpen && fileView)) focusTerminal();
            }}
            onClick={event => {
              if (!(gitOpen && fileView)) focusTerminal();
            }}
          >
            <div id="terminal" ref={terminalHostRef} hidden={agentViewActive || (gitOpen && Boolean(fileView))} />
            {fileDiffMounted && (
              <Suspense fallback={gitOpen && fileView ? <p className="git-empty file-diff-empty">Loading diff viewer…</p> : null}>
                <FileDiffHost
                  active={gitOpen && Boolean(fileView)}
                  path={fileView?.path || ""}
                  staged={Boolean(fileView?.staged)}
                  commit={fileView?.commit || ""}
                  loading={fileDiff.loading}
                  diff={fileDiff.diff}
                  content={fileDiff.content}
                  error={fileDiff.error}
                  notice={fileDiff.notice}
                  onClose={closeFileView}
                  viewTab={fileDiffViewTab}
                  diffStyle={fileDiffStyle}
                  theme={resolvedTheme}
                  onViewTabChange={setFileDiffViewTab}
                  onDiffStyleChange={setFileDiffStyle}
                />
              </Suspense>
            )}
            {(agentViewActive || isConversationSession) && (
              // One view for every Agent. A chat (ACP) Session has no
              // terminal behind it, so it is always ready and in control.
              <AgentView
                hidden={gitOpen && Boolean(fileView)}
                session={selectedSession}
                turn={agentStateBySession[selectedSession.id]?.turn || selectedSession.agentTurn || null}
                events={selectedAgentEvents}
                stateEvents={agentStateBySession[selectedSession.id]?.stateEvents || EMPTY_LIST}
                status={agentStateBySession[selectedSession.id]?.status || selectedSession.agentStatus || null}
                onSend={sendAgentMessageFromView}
                onRequestControl={() => requestSessionFocus(true)}
                onOpenTerminal={isConversationSession ? undefined : () => toggleAgentView("terminal")}
                ready={isConversationSession || agentViewReady}
                hasControl={isConversationSession || focusedSessionID === selectedSession.id}
                onSetConfig={(configID, value) => setAgentConfig(selectedSession.id, configID, value)}
                canHandoff={isConversationSession && Boolean(selectedSession.agentSessionId)}
                onHandoff={() => handoffChatSession(selectedSession.id)}
                onOpenSession={openAgentLinkedSession}
                sessionExists={agentSessionExists}
                endpointIdentity={webSocketURL()}
                capabilities={sessionAgentCapabilities(catalog, agentCapabilitiesRef.current, selectedSession.id)}
                actionError={agentActionError}
                onCancel={() => cancelAgentTurn(selectedSession.id)}
                onSendNow={(text, attachments) => sendAgentMessageNow(selectedSession.id, text, attachments)}
                onInteraction={value => respondAgentInteraction(selectedSession.id, value)}
                onUploadAttachments={uploadAgentAttachments}
                queueItems={agentQueueBySession[selectedSession.id] || EMPTY_LIST}
                onQueueEdit={(itemID, text, attachments) => editAgentQueueItem(selectedSession.id, itemID, text, attachments)}
                onQueueDelete={itemID => deleteAgentQueueItem(selectedSession.id, itemID)}
                onQueueMoveToFront={itemID => moveAgentQueueItemToFront(selectedSession.id, itemID)}
                onQueueReorder={(itemID, beforeID) => reorderAgentQueueItem(selectedSession.id, itemID, beforeID)}
                onQueueRetry={itemID => retryAgentQueueItem(selectedSession.id, itemID)}
                hasMore={Boolean(agentStateBySession[selectedSession.id]?.historyHasMore)}
                loadingMore={Boolean(agentStateBySession[selectedSession.id]?.historyLoading)}
                historyError={agentStateBySession[selectedSession.id]?.historyError || ""}
                onLoadMore={() => {
                  const state = agentStateBySession[selectedSession.id];
                  loadAgentHistory(selectedSession.id, state?.historyCursor || 0);
                }}
              />
            )}
            <TerminalSearch
              open={terminalSearchOpen}
              resultIndex={terminalSearchIndex}
              resultCount={terminalSearchCount}
              focusNonce={terminalSearchFocusNonce}
              onQueryChange={updateTerminalSearchQuery}
              onNext={findNextInTerminal}
              onPrevious={findPreviousInTerminal}
              onClose={closeTerminalSearch}
            />
            {!agentViewActive
              && hasNewTerminalOutput
              && terminalReadySession === activeSession
              && !(gitOpen && fileView)
              && (
              <button
                type="button"
                className="terminal-new-output"
                aria-label="Jump to latest output"
                onPointerDown={event => event.stopPropagation()}
                onClick={event => {
                  event.stopPropagation();
                  terminalRef.current?.scrollToBottom();
                  setHasNewTerminalOutput(false);
                }}
              >
                ↓ New output
              </button>
            )}
            {!(gitOpen && fileView && !emptyOverride) && (
            <EmptyTerminal
              activeWorkspace={selectedWorkspaceID}
              activeSession={activeSession}
              terminalReadySession={terminalReadySession}
              tabCount={tabs.length}
              projectCount={catalog.projects.length}
              override={emptyOverride}
              onNewSession={handleNewSession}
              onReconnect={() => connectionRef.current?.reconnectNow()}
            />
            )}
          </section>
          {!agentViewActive && <MobileKeys onInput={sendInput} />}
        </main>
        {gitOpen && (!isMobile || !fileView) && (
          <GitPanel
            key={selectedWorkspaceID}
            workspaceName={selectedWorkspace?.branch || selectedWorkspace?.name}
            panel={gitPanel}
            refreshing={gitRefreshing}
            error={gitError}
            action={gitAction}
            fileView={fileView}
            onRefresh={() => loadGitPanel(true)}
            onPull={() => runGitAction("git.pull", { workspace: selectedWorkspaceID })}
            onPush={() => runGitAction("git.push", { workspace: selectedWorkspaceID })}
            onCheckout={(branch, create) => runGitAction("git.checkout", { workspace: selectedWorkspaceID, branch, create })}
            onOpenFile={openFileView}
            onCommit={runGitCommit}
            onCreatePR={(title, body) => runGitAction("git.pr.create", { workspace: selectedWorkspaceID, title, body })}
            onClose={() => setGitOpenState(false)}
            saved={gitPanelSavedUI}
            onUIChange={handleGitUIChange}
          />
        )}
      </div>
      <ShellHistoryPanel
        open={commandHistoryOpen}
        sessionTitle={
          commandHistorySessionID
            ? sessionDisplayTitle(
                catalog.sessions.get(commandHistorySessionID) || selectedSession,
                selectedWorkspace,
                titleTemplate,
              )
            : ""
        }
        loading={commandHistoryLoading}
        error={commandHistoryError}
        commands={commandHistoryItems}
        selectedID={commandHistorySelectedID}
        outputLoading={commandHistoryOutputLoading}
        outputError={commandHistoryOutputError}
        outputData={commandHistoryOutputData}
        onSelect={commandID => loadShellCommandOutput(commandHistorySessionID, commandID)}
        onRefresh={() => loadShellCommandHistory(commandHistorySessionID)}
        onClose={closeCommandHistory}
        onCopied={announceFeedback}
      />
      <SettingsPage
        open={settingsOpen}
        themePreference={themePreference}
        fontFamily={fontFamily}
        fontSize={fontSize}
        titleTemplate={titleTemplate}
        presetCommands={presetCommands}
        presets={orderedPresets}
        hiddenPresets={hiddenPresets}
        autoOpenShell={autoOpenShell}
        autoStartAI={autoStartAI}
        openaiBaseURL={openaiBaseURL}
        openaiModel={openaiModel}
        openaiTitleEnabled={openaiTitleEnabled}
        agentCompletionSoundEnabled={agentCompletionSoundEnabled}
        titlePreview={titlePreview}
        placeholders={Object.entries(titlePlaceholders)}
        onClose={closeSettings}
        onThemePreferenceChange={setThemePreference}
        onFontFamilyChange={updateFontFamily}
        onFontSizeChange={updateFontSize}
        onTitleTemplateChange={updateTitleTemplate}
        onPresetCommandChange={updatePresetCommand}
        onPresetVisibilityChange={updatePresetVisibility}
        onAutoOpenShellChange={updateAutoOpenShell}
        onAutoStartAIChange={updateAutoStartAI}
        onOpenAISettingChange={updateOpenAISetting}
        onAgentCompletionSoundChange={updateAgentCompletionSound}
        onPreviewAgentCompletionSound={previewAgentCompletionSound}
        onMovePreset={movePreset}
        onAppendPlaceholder={appendPlaceholder}
        onRestore={restoreDefaults}
      />
      <SearchPanel
        open={searchOpen}
        query={searchQuery}
        catalog={catalog}
        onQueryChange={setSearchQuery}
        onClose={closeSearch}
        onChooseTarget={chooseSearchTarget}
      />
      {sessionSheetOpen && (
        <SessionSheet
          open={sessionSheetOpen}
          presets={visiblePresets}
          onChoose={chooseSessionPreset}
          onClose={closeSessionSheet}
          pendingKind={creatingSessionKind}
          initialKind={sessionSheetInitialKind}
          target={sessionSheetTarget}
          workspaces={sessionSheetWorkspaces}
          selectedWorkspaceID={selectedWorkspaceID}
        />
      )}
      <WorktreeImportDialog
        dialog={worktreeImportDialog}
        onClose={closeWorktreeImport}
        onToggle={toggleWorktreeCandidate}
        onImport={importSelectedWorktrees}
      />
      {renameDialog && (
        <TextInputDialog
          title={renameDialog.title}
          message={renameDialog.message}
          fieldLabel={renameDialog.fieldLabel}
          initialValue={renameDialog.initialValue}
          confirmLabel={renameDialog.confirmLabel}
          error={renameDialog.error || ""}
          pending={renamePending}
          onCancel={() => { if (!renamePendingRef.current) setRenameDialog(null); }}
          onConfirm={confirmRename}
        />
      )}
      {deleteDialog && (
        <ConfirmationDialog
          title={deleteDialog.title}
          message={deleteDialog.message}
          confirmLabel={deleteDialog.confirmLabel}
          error={deleteDialog.error || ""}
          pending={deletePending}
          onCancel={() => { if (!deletePendingRef.current) setDeleteDialog(null); }}
          onConfirm={confirmDelete}
        />
      )}
      <ContextMenu menu={contextMenu} onClose={closeContextMenu} />
    </ActivityAcknowledgmentsContext.Provider>
  );
}

function loadSet(key) {
  try {
    return new Set(JSON.parse(localStorage.getItem(key) || "[]"));
  } catch {
    return new Set();
  }
}

function loadNavigationMemory() {
  try {
    return createNavigationMemory(
      JSON.parse(localStorage.getItem(storageKeys.navigationMemory) || "{}"),
    );
  } catch {
    return createNavigationMemory();
  }
}

function sameNavigationMemory(left, right) {
  const compare = (leftMap, rightMap) => {
    const leftKeys = Object.keys(leftMap || {});
    const rightKeys = Object.keys(rightMap || {});
    return leftKeys.length === rightKeys.length
      && leftKeys.every(key => leftMap[key] === rightMap[key]);
  };
  return compare(left?.workspaceByProjectID, right?.workspaceByProjectID)
    && compare(left?.sessionByWorkspaceID, right?.sessionByWorkspaceID);
}

function useMediaQuery(query) {
  const [matches, setMatches] = useState(() => window.matchMedia(query).matches);
  useEffect(() => {
    const media = window.matchMedia(query);
    const onChange = event => setMatches(event.matches);
    media.addEventListener("change", onChange);
    setMatches(media.matches);
    return () => media.removeEventListener("change", onChange);
  }, [query]);
  return matches;
}

function loadPresetCommands() {
  try {
    return { ...defaultPresetCommands, ...JSON.parse(localStorage.getItem(storageKeys.presetCommands) || "{}") };
  } catch {
    return { ...defaultPresetCommands };
  }
}

function loadPresetOrder() {
  return loadSessionPresetOrder(localStorage, storageKeys.presetOrder);
}

function loadHiddenPresets() {
  return loadHiddenSessionPresetKinds(localStorage, storageKeys.hiddenPresets);
}

function clamp(value, minimum, maximum) {
  return Math.min(maximum, Math.max(minimum, value));
}

function gitActionLabel(method) {
  return {
    "git.pull": "Pull",
    "git.push": "Push",
    "git.checkout": "Branch switch",
    "git.commit": "Commit",
    "git.pr.create": "Pull request",
  }[method] || "Git action";
}
