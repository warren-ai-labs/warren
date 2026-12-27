import React, { useEffect, useState } from "react";
import { KubaiIcon } from "./kubai-icons.jsx";
import {
  copyableCommandOutput,
  displayShellCommand,
  formatShellCommandStatus,
  formatShellDuration,
} from "./shell-commands.js";

export function ShellHistoryPanel({
  open,
  sessionTitle,
  loading,
  error,
  commands,
  selectedID,
  outputLoading,
  outputError,
  outputData,
  onSelect,
  onRefresh,
  onClose,
  onCopied,
}) {
  const [copiedID, setCopiedID] = useState(null);

  useEffect(() => {
    if (!open) return undefined;
    const onKeyDown = event => {
      if (event.key === "Escape") {
        event.preventDefault();
        onClose();
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [open, onClose]);

  useEffect(() => {
    setCopiedID(null);
  }, [selectedID, open]);

  if (!open) return null;

  const selectedRecord = outputData?.record
    || commands.find(item => item.id === selectedID)
    || null;
  const outputText = outputData?.output || "";

  async function handleCopy() {
    if (!selectedRecord) return;
    const text = copyableCommandOutput(selectedRecord, outputText);
    try {
      await navigator.clipboard.writeText(text);
      setCopiedID(selectedRecord.id);
      onCopied?.(`Copied output of ${displayShellCommand(selectedRecord)}`);
    } catch {
      onCopied?.("Clipboard unavailable");
    }
  }

  return (
    <div
      className="shell-history-backdrop"
      role="dialog"
      aria-modal="true"
      aria-label="Command history"
      onClick={event => {
        if (event.target === event.currentTarget) onClose();
      }}
    >
      <div className="shell-history-dialog">
        <header className="shell-history-header">
          <div className="shell-history-title">
            <KubaiIcon name="terminal" size={16} />
            <div>
              <h2>Command History</h2>
              {sessionTitle && <p className="shell-history-subtitle">{sessionTitle}</p>}
            </div>
          </div>
          <div className="shell-history-actions">
            <button
              type="button"
              className="shell-history-icon-btn"
              aria-label="Refresh command history"
              onClick={onRefresh}
            >
              <KubaiIcon name="rotate-cw" size={15} />
            </button>
            <button
              type="button"
              className="shell-history-icon-btn"
              aria-label="Close command history"
              onClick={onClose}
            >
              <KubaiIcon name="x" size={15} />
            </button>
          </div>
        </header>

        <div className="shell-history-body">
          {loading ? (
            <p className="shell-history-empty">Loading shell commands…</p>
          ) : error ? (
            <p className="shell-history-empty shell-history-error">{error}</p>
          ) : commands.length === 0 ? (
            <div className="shell-history-empty">
              <p>No commands recorded yet.</p>
              <p className="shell-history-hint">
                Commands appear automatically as your shell emits OSC 133 prompt markers.
              </p>
            </div>
          ) : (
            <div className="shell-history-split">
              <ul className="shell-history-list" role="listbox" aria-label="Recent commands">
                {commands.map(record => {
                  const status = formatShellCommandStatus(record);
                  const duration = formatShellDuration(record.durationMs);
                  const selected = record.id === selectedID;
                  return (
                    <li key={record.id}>
                      <button
                        type="button"
                        role="option"
                        aria-selected={selected}
                        className={`shell-history-row${selected ? " selected" : ""}`}
                        onClick={() => onSelect(record.id)}
                      >
                        <span className={`shell-history-dot tone-${status.tone}`} aria-hidden="true" />
                        <span className="shell-history-row-main">
                          <span className="shell-history-cmd">{displayShellCommand(record)}</span>
                          <span className="shell-history-meta">
                            <span>{status.label}</span>
                            {duration && <span>· {duration}</span>}
                          </span>
                        </span>
                      </button>
                    </li>
                  );
                })}
              </ul>

              <div className="shell-history-output-pane">
                {selectedRecord && (
                  <div className="shell-history-output-head">
                    <div className="shell-history-output-meta">
                      <code>{displayShellCommand(selectedRecord)}</code>
                      {selectedRecord.directory && (
                        <span className="shell-history-dir">{selectedRecord.directory}</span>
                      )}
                    </div>
                    <button
                      type="button"
                      className="shell-history-copy-btn"
                      onClick={handleCopy}
                    >
                      <KubaiIcon name={copiedID === selectedRecord.id ? "check" : "copy"} size={14} />
                      <span>{copiedID === selectedRecord.id ? "Copied" : "Copy Output"}</span>
                    </button>
                  </div>
                )}

                {outputLoading ? (
                  <p className="shell-history-empty">Loading output…</p>
                ) : outputError ? (
                  <p className="shell-history-empty shell-history-error">{outputError}</p>
                ) : !selectedRecord ? (
                  <p className="shell-history-empty">Select a command to inspect its output.</p>
                ) : outputText.length === 0 ? (
                  <p className="shell-history-empty">No captured output for this command.</p>
                ) : (
                  <div className="shell-history-output-scroll">
                    {selectedRecord.outputTruncated && (
                      <p className="shell-history-truncated">
                        Output exceeded 64 KB — showing the latest slice.
                      </p>
                    )}
                    <pre className="shell-history-pre">{outputText}</pre>
                  </div>
                )}
              </div>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
