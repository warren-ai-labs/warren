/// Pure helpers for OSC 133 shell command history & copyable output blocks.

export function formatShellDuration(durationMs) {
  if (typeof durationMs !== "number" || !Number.isFinite(durationMs) || durationMs < 0) {
    return "";
  }
  if (durationMs < 1000) {
    return `${Math.round(durationMs)}ms`;
  }
  const seconds = durationMs / 1000;
  if (seconds < 60) {
    return `${seconds.toFixed(1)}s`;
  }
  const minutes = Math.floor(seconds / 60);
  const remSeconds = Math.round(seconds % 60);
  return `${minutes}m ${remSeconds}s`;
}

export function formatShellCommandStatus(record) {
  if (!record) return { label: "", tone: "neutral" };
  if (record.running) return { label: "Running", tone: "running" };
  if (typeof record.exitCode === "number") {
    return record.exitCode === 0
      ? { label: "Exit 0", tone: "success" }
      : { label: `Exit ${record.exitCode}`, tone: "error" };
  }
  return { label: "Done", tone: "neutral" };
}

export function displayShellCommand(record) {
  const command = typeof record?.command === "string" ? record.command.trim() : "";
  return command || "(command)";
}

export function normalizeShellCommandList(result) {
  if (!result || !Array.isArray(result.commands)) return [];
  return result.commands
    .filter(item => item && typeof item.id === "string" && item.id.length > 0)
    .map(item => ({
      id: item.id,
      command: typeof item.command === "string" ? item.command : "",
      directory: typeof item.directory === "string" ? item.directory : "",
      exitCode: typeof item.exitCode === "number" ? item.exitCode : null,
      startedAt: typeof item.startedAt === "string" ? item.startedAt : "",
      finishedAt: typeof item.finishedAt === "string" ? item.finishedAt : null,
      durationMs: typeof item.durationMs === "number" ? item.durationMs : null,
      running: Boolean(item.running),
      outputBytes: typeof item.outputBytes === "number" ? item.outputBytes : 0,
      outputTruncated: Boolean(item.outputTruncated),
    }));
}

export function normalizeShellCommandOutput(result) {
  if (!result || typeof result !== "object") {
    return { record: null, output: "" };
  }
  const list = result.record ? normalizeShellCommandList({ commands: [result.record] }) : [];
  return {
    record: list[0] || null,
    output: typeof result.output === "string" ? result.output : "",
  };
}

export function copyableCommandOutput(record, output) {
  const text = typeof output === "string" ? output : "";
  if (text.length > 0) return text;
  return displayShellCommand(record);
}

export function isShellHistorySession(session) {
  if (!session) return false;
  if (session.kind === "browser") return false;
  if (session.transport === "acp") return false;
  return true;
}
