import test from "node:test";
import assert from "node:assert/strict";
import {
  copyableCommandOutput,
  displayShellCommand,
  formatShellCommandStatus,
  formatShellDuration,
  isShellHistorySession,
  normalizeShellCommandList,
  normalizeShellCommandOutput,
} from "./shell-commands.js";

test("formatShellDuration formats ms, seconds, and minutes", () => {
  assert.equal(formatShellDuration(250), "250ms");
  assert.equal(formatShellDuration(1460), "1.5s");
  assert.equal(formatShellDuration(125000), "2m 5s");
  assert.equal(formatShellDuration(null), "");
  assert.equal(formatShellDuration(-1), "");
});

test("formatShellCommandStatus maps running, exit 0, and failures", () => {
  assert.deepEqual(formatShellCommandStatus({ running: true }), {
    label: "Running",
    tone: "running",
  });
  assert.deepEqual(formatShellCommandStatus({ running: false, exitCode: 0 }), {
    label: "Exit 0",
    tone: "success",
  });
  assert.deepEqual(formatShellCommandStatus({ running: false, exitCode: 127 }), {
    label: "Exit 127",
    tone: "error",
  });
});

test("normalizeShellCommandList and normalizeShellCommandOutput preserve metadata", () => {
  const list = normalizeShellCommandList({
    session: "s-1",
    commands: [
      {
        id: "cmd-2",
        command: "go test ./...",
        exitCode: 1,
        durationMs: 4200,
        startedAt: "2026-12-27T07:00:00Z",
        outputBytes: 128,
        outputTruncated: true,
      },
      { id: "" },
    ],
  });
  assert.equal(list.length, 1);
  assert.equal(list[0].id, "cmd-2");
  assert.equal(list[0].exitCode, 1);
  assert.equal(list[0].outputTruncated, true);

  const out = normalizeShellCommandOutput({
    session: "s-1",
    record: { id: "cmd-2", command: "go test ./...", exitCode: 1 },
    output: "FAIL\tfoo\n",
  });
  assert.equal(out.record.id, "cmd-2");
  assert.equal(copyableCommandOutput(out.record, out.output), "FAIL\tfoo\n");
  assert.equal(copyableCommandOutput(out.record, ""), "go test ./...");
  assert.equal(displayShellCommand({ command: "   " }), "(command)");
});

test("isShellHistorySession excludes browser and ACP conversation sessions", () => {
  assert.equal(isShellHistorySession({ kind: "shell" }), true);
  assert.equal(isShellHistorySession({ kind: "claude", transport: "pty" }), true);
  assert.equal(isShellHistorySession({ kind: "claude", transport: "acp" }), false);
  assert.equal(isShellHistorySession({ kind: "browser" }), false);
  assert.equal(isShellHistorySession(null), false);
});
