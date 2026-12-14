import test from "node:test";
import assert from "node:assert/strict";
import {
  popRole,
  presentationLayer,
  pushRole,
  sessionTargetLabel,
  shouldDismissOnBackdrop,
  shouldDismissOnEscape,
  topRole,
} from "./presentation.js";

test("presentation stack keeps the topmost role", () => {
  let stack = [];
  stack = pushRole(stack, "popover");
  stack = pushRole(stack, "modal");
  assert.equal(topRole(stack), "modal");
  stack = popRole(stack);
  assert.equal(topRole(stack), "popover");
});

test("modal never dismisses on backdrop", () => {
  assert.equal(shouldDismissOnBackdrop("modal", true), false);
  assert.equal(shouldDismissOnBackdrop("modal", false), false);
});

test("sheet backdrop dismissal requires no edits", () => {
  assert.equal(shouldDismissOnBackdrop("sheet", true), false);
  assert.equal(shouldDismissOnBackdrop("sheet", false), true);
});

test("escape dismissal is limited to interactive surfaces", () => {
  for (const role of ["modal", "sheet", "commandSurface", "popover", "menu"]) {
    assert.equal(shouldDismissOnEscape(role), true, role);
  }
  assert.equal(shouldDismissOnEscape("status"), false);
  assert.equal(shouldDismissOnEscape("inline"), false);
});

test("semantic layer map matches the plan", () => {
  assert.equal(presentationLayer("modal"), 50);
  assert.equal(presentationLayer("commandSurface"), 40);
  assert.equal(presentationLayer("menu"), 60);
  assert.equal(presentationLayer("popover"), 30);
});

test("new session target names the project and workspace once", () => {
  assert.equal(sessionTargetLabel("warren", "main"), "warren · main");
  assert.equal(sessionTargetLabel("warren", ""), "warren");
  assert.equal(sessionTargetLabel("", "main"), "main");
  assert.equal(sessionTargetLabel("warren", "warren"), "warren");
  assert.equal(sessionTargetLabel("", ""), "");
});
