import test from "node:test";
import assert from "node:assert/strict";
import {
  agentStreamRetryDelayMs,
  classifyEmptyAgentHistoryPage,
  isTransientAgentStreamError,
  nextAgentGapAfterSequence,
  shouldResetLocalAgentStream,
} from "./agent-sync.js";

test("shouldResetLocalAgentStream detects Host head regression without looping on empty cold start", () => {
  assert.equal(shouldResetLocalAgentStream({
    requestedAfter: 50,
    localHighestSequence: 50,
    responseHeadSequence: 12,
    responseEventsEmpty: false,
  }), true);
  assert.equal(shouldResetLocalAgentStream({
    requestedAfter: 0,
    localHighestSequence: 30,
    responseHeadSequence: 12,
    responseEventsEmpty: true,
  }), true);
  assert.equal(shouldResetLocalAgentStream({
    requestedAfter: 0,
    localHighestSequence: 30,
    responseHeadSequence: 0,
    responseEventsEmpty: true,
  }), false);
  assert.equal(shouldResetLocalAgentStream({
    requestedAfter: 50,
    localHighestSequence: 50,
    responseHeadSequence: 50,
    responseEventsEmpty: true,
  }), false);
});

test("classifyEmptyAgentHistoryPage reconciles, resets, installs boundaries, retries, and fails cleanly", () => {
  assert.deepEqual(classifyEmptyAgentHistoryPage({
    afterSequence: 40,
    pageHeadSequence: 40,
    pageRetainedFromSequence: 1,
    emptyGapRetries: 0,
    didResetStaleStream: false,
  }), { action: "reconcile", headSequence: 40, retainedFromSequence: 1 });

  assert.deepEqual(classifyEmptyAgentHistoryPage({
    afterSequence: 40,
    pageHeadSequence: 10,
    pageRetainedFromSequence: 1,
    emptyGapRetries: 0,
    didResetStaleStream: false,
  }), { action: "reset", headSequence: 10 });

  assert.deepEqual(classifyEmptyAgentHistoryPage({
    afterSequence: 10,
    pageHeadSequence: 100,
    pageRetainedFromSequence: 50,
    emptyGapRetries: 0,
    didResetStaleStream: false,
  }), { action: "boundary", retainedFromSequence: 50, headSequence: 100 });

  assert.deepEqual(classifyEmptyAgentHistoryPage({
    afterSequence: 10,
    pageHeadSequence: 100,
    pageRetainedFromSequence: 1,
    emptyGapRetries: 0,
    didResetStaleStream: false,
  }), { action: "retry", delayMs: 200 });

  assert.deepEqual(classifyEmptyAgentHistoryPage({
    afterSequence: 10,
    pageHeadSequence: 100,
    pageRetainedFromSequence: 1,
    emptyGapRetries: 2,
    didResetStaleStream: false,
  }), { action: "reset", headSequence: 100 });

  assert.deepEqual(classifyEmptyAgentHistoryPage({
    afterSequence: 10,
    pageHeadSequence: 100,
    pageRetainedFromSequence: 1,
    emptyGapRetries: 2,
    didResetStaleStream: true,
  }), { action: "fail" });
});

test("nextAgentGapAfterSequence handles reverse cold-start windows and forward catch-up", () => {
  assert.equal(nextAgentGapAfterSequence({
    requestedAfter: 0,
    pageEvents: [{ sequence: 500 }],
    pageHeadSequence: 500,
    pageHasMore: true,
    savedState: { contiguousThrough: 500, headSequence: 500 },
  }), null);

  assert.equal(nextAgentGapAfterSequence({
    requestedAfter: 0,
    pageEvents: [{ sequence: 450 }],
    pageHeadSequence: 500,
    pageHasMore: true,
    savedState: { contiguousThrough: 450, headSequence: 500 },
  }), 450);

  assert.equal(nextAgentGapAfterSequence({
    requestedAfter: 400,
    pageEvents: [{ sequence: 460 }],
    pageHeadSequence: 500,
    pageHasMore: true,
    savedState: { contiguousThrough: 450, headSequence: 500 },
  }), 460);
});

test("isTransientAgentStreamError and retry delay separate transport outages from integrity conflicts", () => {
  assert.equal(isTransientAgentStreamError(new Error("Host is disconnected")), true);
  assert.equal(isTransientAgentStreamError(new Error("agent.events.history timed out; retry.")), true);
  assert.equal(isTransientAgentStreamError(new Error("Agent event sequence conflict at s1:10")), false);
  assert.equal(isTransientAgentStreamError(new Error("Invalid canonical Agent event envelope")), false);
  assert.equal(agentStreamRetryDelayMs(1), 500);
  assert.equal(agentStreamRetryDelayMs(2), 1000);
  assert.equal(agentStreamRetryDelayMs(4), 4000);
  assert.equal(agentStreamRetryDelayMs(6), 4000);
});
