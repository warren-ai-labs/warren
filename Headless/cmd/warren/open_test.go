package main

import (
	"net/url"
	"path/filepath"
	"runtime"
	"strings"
	"testing"
)

func TestBuildWarrenOpenURL(t *testing.T) {
	link := buildWarrenOpenURL("/Users/alice/my notes", true, "", "ls -la")
	parsed, err := url.Parse(link)
	if err != nil {
		t.Fatalf("url.Parse: %v", err)
	}
	if parsed.Scheme != "warren" || parsed.Host != "open" {
		t.Fatalf("unexpected scheme/host: %s://%s", parsed.Scheme, parsed.Host)
	}
	q := parsed.Query()
	if q.Get("path") != "/Users/alice/my notes" {
		t.Fatalf("path = %q", q.Get("path"))
	}
	if q.Get("newTab") != "1" {
		t.Fatalf("newTab = %q", q.Get("newTab"))
	}
	if q.Get("cmd") != "ls -la" {
		t.Fatalf("cmd = %q", q.Get("cmd"))
	}
	if q.Get("split") != "" {
		t.Fatalf("unexpected split = %q", q.Get("split"))
	}
}

func TestNormalizeSplitDirection(t *testing.T) {
	cases := map[string]string{
		"":           "",
		"right":      "right",
		"horizontal": "right",
		"down":       "down",
		"vertical":   "down",
	}
	for in, want := range cases {
		got, err := normalizeSplitDirection(in)
		if err != nil || got != want {
			t.Fatalf("normalizeSplitDirection(%q) = (%q, %v), want (%q, nil)", in, got, err, want)
		}
	}
	if _, err := normalizeSplitDirection("diagonal"); err == nil {
		t.Fatal("expected error for invalid split direction")
	}
}

func TestOpenCommandLaunchesDeepLinkOnDarwin(t *testing.T) {
	if runtime.GOOS != "darwin" {
		t.Skip("darwin-only deep link test")
	}
	dir := t.TempDir()
	origOpen := openExternalURL
	origJSON, origQuiet, origEndpoint, origURL := outputJSON, outputQuiet, endpointName, endpointURL
	defer func() {
		openExternalURL = origOpen
		outputJSON, outputQuiet, endpointName, endpointURL = origJSON, origQuiet, origEndpoint, origURL
	}()
	outputJSON, outputQuiet, endpointName, endpointURL = false, false, "", ""

	var captured string
	openExternalURL = func(link string) error {
		captured = link
		return nil
	}

	if err := run([]string{"open", dir, "--split", "right", "--cmd", "git status"}); err != nil {
		t.Fatalf("run(open): %v", err)
	}
	parsed, err := url.Parse(captured)
	if err != nil {
		t.Fatalf("parse captured URL %q: %v", captured, err)
	}
	wantDir, _ := filepath.Abs(dir)
	if parsed.Query().Get("path") != wantDir {
		t.Fatalf("path = %q, want %q", parsed.Query().Get("path"), wantDir)
	}
	if parsed.Query().Get("split") != "right" {
		t.Fatalf("split = %q", parsed.Query().Get("split"))
	}
	if parsed.Query().Get("cmd") != "git status" {
		t.Fatalf("cmd = %q", parsed.Query().Get("cmd"))
	}
}

func TestOpenCommandRejectsConflictingFlags(t *testing.T) {
	err := run([]string{"open", ".", "--new-tab", "--split", "down"})
	if err == nil || !strings.Contains(err.Error(), "cannot be combined") {
		t.Fatalf("expected conflict error, got %v", err)
	}
}
