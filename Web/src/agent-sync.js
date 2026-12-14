/**
 * Pure decision rules for canonical Agent event stream synchronization on Web.
 * Mirrors `WarrenAgentStreamSyncPolicy` in `WarrenTransport` so macOS, iOS, and
 * Web share the exact same bootstrap, reset, gap-recovery, and retry semantics.
 */

export const MAX_EMPTY_GAP_RETRIES = 2;
export const MAX_TRANSIENT_RETRY_ATTEMPTS = 5;

export function agentStreamRetryDelayMs(attempt) {
  const exponent = Math.max(0, Number(attempt || 1) - 1);
  return Math.min(4000, 500 * (2 ** exponent));
}

/**
 * Returns true when the Host's stream head moved behind the client's cached
 * cursor (for example after a Host journal reset/restart), meaning the local
 * replica should be cleared and re-subscribed silently.
 */
export function shouldResetLocalAgentStream({
  requestedAfter = 0,
  localHighestSequence = 0,
  responseHeadSequence = 0,
  responseEventsEmpty = false,
} = {}) {
  const after = Math.max(0, Number(requestedAfter) || 0);
  const localHighest = Math.max(0, Number(localHighestSequence) || 0);
  const hostHead = Math.max(0, Number(responseHeadSequence) || 0);
  return (after > 0 && hostHead < after)
    || (responseEventsEmpty && hostHead > 0 && localHighest > hostHead);
}

/**
 * Classifies an empty `agent.events.history` response during gap recovery.
 */
export function classifyEmptyAgentHistoryPage({
  afterSequence = 0,
  pageHeadSequence = 0,
  pageRetainedFromSequence = 0,
  emptyGapRetries = 0,
  didResetStaleStream = false,
} = {}) {
  const after = Math.max(0, Number(afterSequence) || 0);
  const head = Math.max(0, Number(pageHeadSequence) || 0);
  const retained = Math.max(0, Number(pageRetainedFromSequence) || 0);

  if (head <= after) {
    if (head < after && !didResetStaleStream) {
      return { action: "reset", headSequence: head };
    }
    return { action: "reconcile", headSequence: head, retainedFromSequence: retained || null };
  }
  if (retained > after + 1) {
    return { action: "boundary", retainedFromSequence: retained, headSequence: head };
  }
  if (emptyGapRetries < MAX_EMPTY_GAP_RETRIES) {
    return { action: "retry", delayMs: (emptyGapRetries + 1) * 200 };
  }
  if (!didResetStaleStream) {
    return { action: "reset", headSequence: head };
  }
  return { action: "fail" };
}

/**
 * Computes the next `afterSequence` cursor after persisting a non-empty gap
 * recovery page, or null when the stream has converged.
 */
export function nextAgentGapAfterSequence({
  requestedAfter = 0,
  pageEvents = [],
  pageHeadSequence = 0,
  pageHasMore = false,
  savedState = null,
} = {}) {
  const after = Math.max(0, Number(requestedAfter) || 0);
  const contiguous = Math.max(0, Number(savedState?.contiguousThrough) || 0);
  const savedHead = Math.max(0, Number(savedState?.headSequence) || 0);
  const pageHead = Math.max(0, Number(pageHeadSequence) || 0);

  if (contiguous >= savedHead) return null;
  if (after === 0) {
    return contiguous > 0 ? contiguous : null;
  }
  let maxSeq = 0;
  for (const event of pageEvents || []) {
    const seq = Number(event?.sequence) || 0;
    if (seq > maxSeq) maxSeq = seq;
  }
  if (maxSeq <= after) return null;
  const next = Math.max(maxSeq, contiguous);
  if (!pageHasMore && next >= pageHead) return null;
  return next;
}

/**
 * Distinguishes transient transport/storage failures from immutable sequence or
 * event identity conflicts.
 */
export function isTransientAgentStreamError(error, failure = null) {
  const message = String(error?.message || error || "").toLowerCase();
  if (message.includes("conflict") || message.includes("invalid canonical")) return false;
  if (failure?.code === "history_boundary") return false;
  return message.includes("disconnected")
    || message.includes("timed out")
    || message.includes("timeout")
    || message.includes("closed")
    || message.includes("offline")
    || message.includes("not found")
    || message.includes("abort")
    || message.includes("unavailable")
    || message.includes("cancel");
}
