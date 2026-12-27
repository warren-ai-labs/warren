package main

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/abcdlsj/warren/Headless/internal/agent"
	"github.com/abcdlsj/warren/Headless/internal/api"
	"github.com/abcdlsj/warren/Headless/internal/config"
	"github.com/abcdlsj/warren/Headless/internal/pane"
	"github.com/abcdlsj/warren/Headless/internal/store"
	"github.com/gorilla/websocket"
)

func TestDoRelayRequestDoesNotFollowRedirect(t *testing.T) {
	targetHit := make(chan struct{}, 1)
	target := httptest.NewServer(http.HandlerFunc(func(response http.ResponseWriter, request *http.Request) {
		targetHit <- struct{}{}
		response.WriteHeader(http.StatusOK)
	}))
	defer target.Close()
	redirect := httptest.NewServer(http.HandlerFunc(func(response http.ResponseWriter, request *http.Request) {
		http.Redirect(response, request, target.URL, http.StatusTemporaryRedirect)
	}))
	defer redirect.Close()

	if _, err := doRelayRequest(http.MethodPost, redirect.URL, "host-secret", map[string]string{"secret": "host-secret"}); err == nil {
		t.Fatal("redirect response was treated as a successful Relay request")
	}
	select {
	case <-targetHit:
		t.Fatal("Relay client followed a redirect and replayed the request")
	default:
	}
}

func TestRelayClientCommandsHaveNoControlPlane(t *testing.T) {
	for _, command := range []string{"register", "enroll", "pair", "pairing", "status", "tunnel", "revoke"} {
		if err := run([]string{"relay", command}); err == nil {
			t.Fatalf("relay %s remained available", command)
		}
	}
	if err := run([]string{"relay", "share", "--host-secret", "secret"}); err == nil {
		t.Fatal("relay share accepted a Host Secret")
	}
	if err := run([]string{"relay", "share", "--url", "https://relay.example.test"}); err == nil {
		t.Fatal("relay share accepted a Relay URL")
	}
}

func TestRelayConnectConsumesEnrollmentKeyThroughLocalDaemon(t *testing.T) {
	var requests []struct {
		method string
		path   string
		auth   string
		body   map[string]any
	}
	server := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
		body := map[string]any{}
		if request.Body != nil {
			_ = json.NewDecoder(request.Body).Decode(&body)
		}
		requests = append(requests, struct {
			method string
			path   string
			auth   string
			body   map[string]any
		}{request.Method, request.URL.Path, request.Header.Get("Authorization"), body})
		writer.Header().Set("Content-Type", "application/json")
		switch request.URL.Path {
		case "/v1/relay/join":
			_, _ = io.WriteString(writer, `{"enrolled":true,"relay":{"enabled":true}}`)
		default:
			http.NotFound(writer, request)
		}
	}))
	defer server.Close()

	configFile := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configFile, config.Config{
		Current: "local",
		Endpoints: map[string]config.Endpoint{
			"local": {Name: "local", URL: server.URL, Token: "daemon-token"},
		},
	}); err != nil {
		t.Fatal(err)
	}
	previous := struct {
		json                         bool
		url, token, name, configPath string
	}{outputJSON, endpointURL, endpointToken, endpointName, configPath}
	outputJSON, endpointURL, endpointToken, endpointName, configPath = true, "", "", "", configFile
	t.Cleanup(func() {
		outputJSON, endpointURL, endpointToken, endpointName, configPath = previous.json, previous.url, previous.token, previous.name, previous.configPath
	})

	output, err := captureStdout(t, func() error {
		return run([]string{
			"--json", "--config", configFile, "relay", "connect", "--url", "https://relay.example.test",
			"--key", "AAAA-BBBB-CCCC-DDDD",
		})
	})
	if err != nil {
		t.Fatal(err)
	}
	var result map[string]any
	if err := json.Unmarshal([]byte(output), &result); err != nil {
		t.Fatalf("connect output: %v\n%s", err, output)
	}
	if result["connected"] != true {
		t.Fatalf("connect result = %#v", result)
	}
	if strings.Contains(output, "AAAA-BBBB-CCCC-DDDD") || strings.Contains(output, "daemon-token") {
		t.Fatalf("connect output leaked enrollment material: %s", output)
	}
	if len(requests) != 1 {
		t.Fatalf("requests = %#v, want local enrollment", requests)
	}
	if requests[0].method != http.MethodPost || requests[0].path != "/v1/relay/join" || requests[0].auth != "Bearer daemon-token" {
		t.Fatalf("enrollment request = %#v", requests[0])
	}
	if requests[0].body["relayUrl"] != "https://relay.example.test" || requests[0].body["enrollmentKey"] != "AAAA-BBBB-CCCC-DDDD" {
		t.Fatalf("enrollment body = %#v", requests[0].body)
	}
}

func TestRelayShareUsesLocalDaemon(t *testing.T) {
	var requests []struct{ path, auth string }
	server := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
		requests = append(requests, struct{ path, auth string }{request.URL.Path, request.Header.Get("Authorization")})
		if request.Method != http.MethodPost || request.URL.Path != "/v1/relay/pairing" {
			http.NotFound(writer, request)
			return
		}
		writer.Header().Set("Content-Type", "application/json")
		_, _ = io.WriteString(writer, `{"pairing_url":"https://relay.example.test/invite/local-ticket/","expires_in":604800,"reusable":true}`)
	}))
	defer server.Close()

	configFile := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configFile, config.Config{
		Current: "local",
		Endpoints: map[string]config.Endpoint{
			"local": {Name: "local", URL: server.URL, Token: "daemon-token"},
		},
	}); err != nil {
		t.Fatal(err)
	}
	previous := struct {
		json                         bool
		url, token, name, configPath string
	}{outputJSON, endpointURL, endpointToken, endpointName, configPath}
	outputJSON, endpointURL, endpointToken, endpointName, configPath = true, "", "", "", configFile
	t.Cleanup(func() {
		outputJSON, endpointURL, endpointToken, endpointName, configPath = previous.json, previous.url, previous.token, previous.name, previous.configPath
	})

	output, err := captureStdout(t, func() error {
		return run([]string{"--json", "--config", configFile, "relay", "share"})
	})
	if err != nil {
		t.Fatal(err)
	}
	var result map[string]any
	if err := json.Unmarshal([]byte(output), &result); err != nil {
		t.Fatalf("share output: %v\n%s", err, output)
	}
	if result["pairing_url"] != "https://relay.example.test/invite/local-ticket/" || result["reusable"] != true {
		t.Fatalf("share result = %#v", result)
	}
	if len(requests) != 1 || requests[0].path != "/v1/relay/pairing" || requests[0].auth != "Bearer daemon-token" {
		t.Fatalf("share requests = %#v", requests)
	}
}

func TestRelayConnectAcceptsSettingsLink(t *testing.T) {
	var requestBody map[string]any
	var requestAuth string
	server := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
		requestAuth = request.Header.Get("Authorization")
		_ = json.NewDecoder(request.Body).Decode(&requestBody)
		writer.Header().Set("Content-Type", "application/json")
		_, _ = io.WriteString(writer, `{"enrolled":true}`)
	}))
	defer server.Close()
	configFile := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(configFile, config.Config{
		Current: "local",
		Endpoints: map[string]config.Endpoint{
			"local": {Name: "local", URL: server.URL, Token: "daemon-token"},
		},
	}); err != nil {
		t.Fatal(err)
	}
	previous := struct {
		json                         bool
		url, token, name, configPath string
	}{outputJSON, endpointURL, endpointToken, endpointName, configPath}
	outputJSON, endpointURL, endpointToken, endpointName, configPath = true, "", "", "", configFile
	t.Cleanup(func() {
		outputJSON, endpointURL, endpointToken, endpointName, configPath = previous.json, previous.url, previous.token, previous.name, previous.configPath
	})
	setup := "warren://settings?section=relay&relayUrl=https%3A%2F%2Frelay.example.test&enrollmentKey=AAAA-BBBB-CCCC-DDDD"
	if _, err := captureStdout(t, func() error {
		return run([]string{"--json", "--config", configFile, "relay", "connect", setup})
	}); err != nil {
		t.Fatal(err)
	}
	if requestAuth != "Bearer daemon-token" {
		t.Fatalf("connect authorization = %q", requestAuth)
	}
	if requestBody["relayUrl"] != "https://relay.example.test" || requestBody["enrollmentKey"] != "AAAA-BBBB-CCCC-DDDD" {
		t.Fatalf("connect body = %#v", requestBody)
	}
}

func TestRelayConnectRejectsNonRelaySettingsLink(t *testing.T) {
	previous := struct {
		json                         bool
		url, token, name, configPath string
	}{outputJSON, endpointURL, endpointToken, endpointName, configPath}
	t.Cleanup(func() {
		outputJSON, endpointURL, endpointToken, endpointName, configPath = previous.json, previous.url, previous.token, previous.name, previous.configPath
	})
	outputJSON, endpointURL, endpointToken, endpointName, configPath = true, "", "", "", filepath.Join(t.TempDir(), "missing-config.json")
	setup := "warren://settings?section=public-access&relayUrl=https%3A%2F%2Frelay.example.test&enrollmentKey=AAAA-BBBB-CCCC-DDDD"
	if err := run([]string{"relay", "connect", setup}); err == nil || !strings.Contains(err.Error(), "Relay settings link") {
		t.Fatalf("connect accepted non-Relay settings link: %v", err)
	}
}

func TestConnectUsesRelayEndpointType(t *testing.T) {
	const hostID = "00000000-0000-4000-8000-000000000001"
	upgrader := websocket.Upgrader{}
	observed := make(chan struct {
		path string
		auth map[string]any
	}, 1)
	server := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
		connection, err := upgrader.Upgrade(writer, request, nil)
		if err != nil {
			return
		}
		defer connection.Close()
		var auth map[string]any
		if connection.ReadJSON(&auth) != nil {
			return
		}
		observed <- struct {
			path string
			auth map[string]any
		}{path: request.URL.Path, auth: auth}
		_ = connection.WriteJSON(map[string]any{"t": "welcome", "version": api.Version, "host": map[string]any{"id": "test-host"}, "accessScopeId": "test-scope"})
	}))
	defer server.Close()

	path := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(path, config.Config{
		Current: "relay",
		Endpoints: map[string]config.Endpoint{
			"relay": {Name: "relay", URL: server.URL, Token: "access-token", Type: "relay", HostID: hostID},
		},
	}); err != nil {
		t.Fatal(err)
	}
	previousURL, previousToken, previousName, previousPath := endpointURL, endpointToken, endpointName, configPath
	endpointURL, endpointToken, endpointName, configPath = "", "", "relay", path
	t.Cleanup(func() {
		endpointURL, endpointToken, endpointName, configPath = previousURL, previousToken, previousName, previousPath
	})

	_, value, err := connect()
	if err != nil {
		t.Fatal(err)
	}
	defer value.Close()
	result := <-observed
	if result.path != "/h/"+hostID+"/v1/client/connect" {
		t.Fatalf("Relay endpoint path = %q", result.path)
	}
	if result.auth["access_token"] != "access-token" || result.auth["token"] != nil {
		t.Fatalf("Relay endpoint auth = %#v", result.auth)
	}
}

func TestSessionRowsJoinsWorkspaceAndProject(t *testing.T) {
	now := time.Now().UTC()
	state := api.State{
		Projects: []api.Project{{
			ID:   "project-1",
			Name: "warren",
			Path: "/srv/warren",
		}},
		Workspaces: []api.Workspace{{
			ID:        "workspace-1",
			ProjectID: "project-1",
			Name:      "release/feature",
			Path:      "/srv/warren/.worktrees/feature",
			Branch:    "release/feature",
		}},
		Sessions: []api.Session{{
			ID:          "session-1",
			WorkspaceID: "workspace-1",
			Title:       "Codex",
			Kind:        "codex",
			Command:     "codex",
			Lifecycle:   "running",
			CreatedAt:   now,
		}},
	}

	rows := sessionRows(state, false, false)
	if len(rows) != 1 {
		t.Fatalf("rows = %d, want 1", len(rows))
	}
	row := rows[0]
	if row.ProjectID != "project-1" || row.ProjectName != "warren" {
		t.Errorf("project = %q/%q, want project-1/warren", row.ProjectID, row.ProjectName)
	}
	if row.WorkspaceName != "release/feature" {
		t.Errorf("workspace name = %q, want release/feature", row.WorkspaceName)
	}
	if row.Branch != "release/feature" || row.Path != "/srv/warren/.worktrees/feature" {
		t.Errorf("branch/path = %q/%q, want release/feature//srv/warren/.worktrees/feature", row.Branch, row.Path)
	}
	if row.Session.ID != "session-1" || row.Title != "Codex" {
		t.Errorf("embedded session lost: %+v", row.Session)
	}
}

func TestResolveConfiguredEndpointDefaultsToLocalDaemon(t *testing.T) {
	tokenPath := filepath.Join(t.TempDir(), "token")
	if err := os.WriteFile(tokenPath, []byte("local-token\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	t.Setenv("WARREN_TOKEN_FILE", tokenPath)
	previousEndpoint := endpointName
	endpointName = ""
	t.Cleanup(func() { endpointName = previousEndpoint })

	value, err := resolveConfiguredEndpoint(config.Config{Endpoints: map[string]config.Endpoint{}})
	if err != nil {
		t.Fatal(err)
	}
	if value.Name != "local" || value.URL != "http://127.0.0.1:8789" || value.Token != "local-token" {
		t.Fatalf("local fallback = %+v", value)
	}
}

func TestResolveConfiguredEndpointFallsBackWhenLocalTokenIsEmpty(t *testing.T) {
	tokenPath := filepath.Join(t.TempDir(), "token")
	if err := os.WriteFile(tokenPath, []byte("local-token\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	t.Setenv("WARREN_TOKEN_FILE", tokenPath)

	value, err := resolveConfiguredEndpoint(config.Config{
		Current: "local",
		Endpoints: map[string]config.Endpoint{
			"local": {Name: "local", URL: "http://127.0.0.1:8789"},
		},
	})
	if err != nil {
		t.Fatal(err)
	}
	if value.Name != "local" || value.URL != "http://127.0.0.1:8789" || value.Token != "local-token" {
		t.Fatalf("local fallback = %+v", value)
	}
}

func TestEndpointUseAllowsSyntheticLocalEndpoint(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	previousPath := configPath
	configPath = path
	t.Cleanup(func() { configPath = previousPath })

	if err := run([]string{"--config", path, "endpoint", "use", "local"}); err != nil {
		t.Fatal(err)
	}
	settings, err := config.Load(path)
	if err != nil {
		t.Fatal(err)
	}
	if settings.Current != "local" {
		t.Fatalf("current endpoint = %q, want local", settings.Current)
	}
}

func TestDisplayCommandsReconcileOrderAndCurrent(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(path, config.Config{
		Current: "dev",
		Endpoints: map[string]config.Endpoint{
			"dev":  {Name: "dev", URL: "https://dev", Token: "dev-secret"},
			"prod": {Name: "prod", URL: "https://prod", Token: "prod-secret"},
		},
	}); err != nil {
		t.Fatal(err)
	}
	previousPath, previousJSON := configPath, outputJSON
	configPath, outputJSON = path, false
	t.Cleanup(func() {
		configPath, outputJSON = previousPath, previousJSON
	})

	if err := run([]string{"--config", path, "display", "set", "local", "dev", "prod"}); err != nil {
		t.Fatal(err)
	}
	if err := run([]string{"--config", path, "display", "move", "local", "--before", "prod"}); err != nil {
		t.Fatal(err)
	}
	if err := run([]string{"--config", path, "display", "remove", "dev"}); err != nil {
		t.Fatal(err)
	}

	value, err := config.Load(path)
	if err != nil {
		t.Fatal(err)
	}
	if value.Current != "dev" {
		t.Fatalf("current = %q, want independent dev endpoint after removal", value.Current)
	}
	if value.Display == nil || !reflect.DeepEqual(value.Display.Endpoints, []string{"local", "prod"}) {
		t.Fatalf("display = %#v, want [local prod]", value.Display)
	}
	if value.Endpoints["prod"].Token != "prod-secret" {
		t.Fatal("display mutation changed endpoint credentials")
	}
}

func TestEndpointUsePreservesExplicitDisplaySet(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(path, config.Config{
		Current: "local",
		Endpoints: map[string]config.Endpoint{
			"dev": {Name: "dev", URL: "https://dev", Token: "dev-secret"},
		},
		Display: &config.DisplayConfig{
			Version:   config.DisplayConfigVersion,
			Endpoints: []string{"local"},
		},
	}); err != nil {
		t.Fatal(err)
	}
	previousPath, previousJSON := configPath, outputJSON
	configPath, outputJSON = path, true
	t.Cleanup(func() {
		configPath, outputJSON = previousPath, previousJSON
	})

	if err := run([]string{"--config", path, "endpoint", "use", "dev"}); err != nil {
		t.Fatal(err)
	}
	value, err := config.Load(path)
	if err != nil {
		t.Fatal(err)
	}
	if value.Current != "dev" {
		t.Fatalf("current = %q, want dev", value.Current)
	}
	if value.Display == nil || !reflect.DeepEqual(value.Display.Endpoints, []string{"local"}) {
		t.Fatalf("display = %#v, want unchanged [local]", value.Display)
	}
}

func TestDisplayResetRestoresLegacyEffectiveSet(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(path, config.Config{
		Current: "prod",
		Endpoints: map[string]config.Endpoint{
			"prod": {Name: "prod", URL: "https://prod", Token: "secret"},
		},
	}); err != nil {
		t.Fatal(err)
	}
	previousPath, previousJSON := configPath, outputJSON
	configPath, outputJSON = path, true
	t.Cleanup(func() {
		configPath, outputJSON = previousPath, previousJSON
	})
	if err := run([]string{"--config", path, "display", "set", "local", "prod"}); err != nil {
		t.Fatal(err)
	}
	if err := run([]string{"--config", path, "display", "reset"}); err != nil {
		t.Fatal(err)
	}
	value, err := config.Load(path)
	if err != nil {
		t.Fatal(err)
	}
	if value.Display != nil {
		t.Fatalf("display = %#v, want nil after reset", value.Display)
	}
	aliases, err := value.EffectiveDisplay()
	if err != nil {
		t.Fatal(err)
	}
	if !reflect.DeepEqual(aliases, []string{"prod"}) {
		t.Fatalf("effective aliases = %v, want [prod]", aliases)
	}
}

func TestDisplayRemoveRejectsTheLastAlias(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	previousPath, previousJSON := configPath, outputJSON
	configPath, outputJSON = path, true
	t.Cleanup(func() {
		configPath, outputJSON = previousPath, previousJSON
	})
	if err := run([]string{"--config", path, "display", "set", "local"}); err != nil {
		t.Fatal(err)
	}
	if err := run([]string{"--config", path, "display", "remove", "local"}); err == nil ||
		!strings.Contains(err.Error(), "cannot be empty") {
		t.Fatalf("remove last alias error = %v", err)
	}
}

func TestDisplayMoveToSelfIsIdempotent(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(path, config.Config{
		Current: "local",
		Endpoints: map[string]config.Endpoint{
			"dev": {Name: "dev", URL: "https://dev", Token: "dev-secret"},
		},
	}); err != nil {
		t.Fatal(err)
	}
	previousPath, previousJSON := configPath, outputJSON
	configPath, outputJSON = path, true
	t.Cleanup(func() {
		configPath, outputJSON = previousPath, previousJSON
	})
	if err := run([]string{"--config", path, "display", "set", "local", "dev"}); err != nil {
		t.Fatal(err)
	}
	if err := run([]string{"--config", path, "display", "move", "dev", "--before", "dev"}); err != nil {
		t.Fatal(err)
	}
	value, err := config.Load(path)
	if err != nil {
		t.Fatal(err)
	}
	if value.Display == nil || !reflect.DeepEqual(value.Display.Endpoints, []string{"local", "dev"}) {
		t.Fatalf("display after idempotent move = %#v, want [local dev]", value.Display)
	}
}

func TestDisplayResetRecoversMalformedDisplay(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	data := []byte(`{"current":"local","endpoints":{},"display":{"version":99,"endpoints":["missing"]}}`)
	if err := os.WriteFile(path, data, 0o600); err != nil {
		t.Fatal(err)
	}
	previousPath, previousJSON := configPath, outputJSON
	configPath, outputJSON = path, true
	t.Cleanup(func() {
		configPath, outputJSON = previousPath, previousJSON
	})
	if err := run([]string{"--config", path, "display", "reset"}); err != nil {
		t.Fatal(err)
	}
	value, err := config.Load(path)
	if err != nil {
		t.Fatal(err)
	}
	if value.Display != nil {
		t.Fatalf("display after recovery reset = %#v, want nil", value.Display)
	}
}

func TestEndpointRemoveUpdatesDisplayAndRejectsMissingEndpoint(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(path, config.Config{
		Current: "dev",
		Endpoints: map[string]config.Endpoint{
			"dev":  {Name: "dev", URL: "https://dev", Token: "dev-secret"},
			"prod": {Name: "prod", URL: "https://prod", Token: "prod-secret"},
		},
		Display: &config.DisplayConfig{
			Version:   config.DisplayConfigVersion,
			Endpoints: []string{"dev", "prod"},
		},
	}); err != nil {
		t.Fatal(err)
	}
	previousPath, previousJSON := configPath, outputJSON
	configPath, outputJSON = path, true
	t.Cleanup(func() {
		configPath, outputJSON = previousPath, previousJSON
	})
	if err := run([]string{"--config", path, "endpoint", "remove", "dev"}); err != nil {
		t.Fatal(err)
	}
	value, err := config.Load(path)
	if err != nil {
		t.Fatal(err)
	}
	if value.Current != "prod" || value.Display == nil ||
		!reflect.DeepEqual(value.Display.Endpoints, []string{"prod"}) {
		t.Fatalf("catalog after endpoint removal = %#v", value)
	}
	if err := run([]string{"--config", path, "endpoint", "remove", "missing"}); err == nil ||
		!strings.Contains(err.Error(), "endpoint not found") {
		t.Fatalf("missing endpoint error = %v", err)
	}
}

func TestSendTerminalTextUsesPlainPTYInput(t *testing.T) {
	var frames [][]byte
	input := func(_ context.Context, data []byte) error {
		frames = append(frames, append([]byte(nil), data...))
		return nil
	}
	if err := sendTerminalTextWithInput(context.Background(), input, "draft", false); err != nil {
		t.Fatal(err)
	}
	if len(frames) != 1 || string(frames[0]) != "draft\r" {
		t.Fatalf("terminal frames = %#v, want one CR-terminated frame", frames)
	}
}

func TestSessionReadUsesPTYUnlessTranscriptFlagsAreExplicit(t *testing.T) {
	if sessionAgentReadFlag(parseFlags(nil)) {
		t.Fatal("default session read unexpectedly selects transcript output")
	}
	if !sessionAgentReadFlag(parseFlags([]string{"--text-only"})) ||
		!sessionAgentReadFlag(parseFlags([]string{"--recent", "5"})) ||
		!sessionAgentReadFlag(parseFlags([]string{"--tools"})) ||
		!sessionAgentReadFlag(parseFlags([]string{"--tool-output"})) {
		t.Fatal("explicit transcript flags did not select the Agent projection")
	}
}

func TestTerminalGroupResourceIsGone(t *testing.T) {
	if got := canonicalResource("group"); got != "group" {
		t.Fatalf("group alias = %q, want no alias", got)
	}
	if knownResourceAction("terminal-group", "list") {
		t.Fatal("terminal-group is still registered")
	}
	if !knownResourceAction("session", "move") {
		t.Fatal("session move action is not registered")
	}
	params := normalizedParams(parseFlags([]string{"workspace-1", "--kind", "shell"}), "session", "create")
	if params["workspace"] != "workspace-1" {
		t.Fatalf("normalized workspace = %#v", params["workspace"])
	}
}

func TestProjectAddNormalizesAutomaticWorktreeImportFlag(t *testing.T) {
	params := normalizedParams(parseFlags([]string{
		"/srv/repository", "--auto-import-worktrees",
	}), "project", "add")
	if params["path"] != "/srv/repository" {
		t.Fatalf("project path = %#v", params["path"])
	}
	if !boolValue(params, "autoImportGitWorktrees") {
		t.Fatalf("automatic import flag = %#v, want true", params["autoImportGitWorktrees"])
	}
	if _, ok := params["auto-import-worktrees"]; ok {
		t.Fatalf("kebab-case flag leaked into request: %#v", params)
	}
}

func TestSessionCreateRequiresWorkspace(t *testing.T) {
	err := run([]string{"session", "create", "--kind", "shell"})
	var usageErr *usageError
	if !errors.As(err, &usageErr) {
		t.Fatalf("error = %v, want *usageError", err)
	}
	if usageErr.message != "missing WORKSPACE_ID" {
		t.Fatalf("message = %q", usageErr.message)
	}
}

func TestSessionMoveValidatesTargetFlag(t *testing.T) {
	tests := []struct {
		name string
		args []string
		want string
	}{
		{
			name: "missing target",
			args: []string{"session", "move", "session-1"},
			want: "missing --workspace WORKSPACE_ID",
		},
	}
	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			err := run(test.args)
			var usageErr *usageError
			if !errors.As(err, &usageErr) {
				t.Fatalf("error = %v, want *usageError", err)
			}
			if usageErr.message != test.want {
				t.Fatalf("message = %q, want %q", usageErr.message, test.want)
			}
		})
	}
}

func TestSessionMoveNormalizesParams(t *testing.T) {
	params := normalizedParams(parseFlags([]string{
		"session-1", "--workspace", "workspace-1",
	}), "session", "move")
	if params["id"] != "session-1" || params["workspace"] != "workspace-1" {
		t.Fatalf("normalized params = %#v", params)
	}
}

func TestCurrentSessionIDUsesOnlyWarrenBinding(t *testing.T) {
	t.Setenv(agent.BindEnvSession, "session-current")
	if got, err := currentSessionID(); err != nil || got != "session-current" {
		t.Fatalf("currentSessionID = %q, %v; want session-current", got, err)
	}
	t.Setenv(agent.BindEnvSession, "")
	if _, err := currentSessionID(); err == nil || !strings.Contains(err.Error(), agent.BindEnvSession) {
		t.Fatalf("missing binding error = %v, want WARREN_SESSION_ID guidance", err)
	}
}

func TestSessionRowsMarkCurrentAndExposeDistinctAgentFields(t *testing.T) {
	state := api.State{Sessions: []api.Session{{
		ID: "warren-session", AgentSessionID: "codex-thread", TranscriptPath: "/tmp/transcript.jsonl",
		Title: "Codex", Kind: "codex", Lifecycle: "running",
	}}}
	rows := sessionRowsForCurrent(state, false, false, "warren-session")
	if len(rows) != 1 || !rows[0].Current || rows[0].WarrenSessionID != "warren-session" || rows[0].AgentThreadID != "codex-thread" {
		t.Fatalf("current row = %#v", rows)
	}
	data, err := json.Marshal(rows[0])
	if err != nil {
		t.Fatal(err)
	}
	for _, field := range []string{`"warrenSessionId":"warren-session"`, `"agentThreadId":"codex-thread"`, `"agentSessionId":"codex-thread"`, `"transcriptPath":"/tmp/transcript.jsonl"`, `"current":true`} {
		if !strings.Contains(string(data), field) {
			t.Fatalf("row JSON %s missing from %s", field, data)
		}
	}
}

func TestListLimitDefaultsToBoundedOutput(t *testing.T) {
	if got, err := listLimit(parseFlags(nil)); err != nil || got != defaultListLimit {
		t.Fatalf("default list limit = %d, %v; want %d", got, err, defaultListLimit)
	}
	if got, err := listLimit(parseFlags([]string{"--all"})); err != nil || got != 0 {
		t.Fatalf("all list limit = %d, %v; want unlimited", got, err)
	}
	if got, err := listLimit(parseFlags([]string{"--limit", "3"})); err != nil || got != 3 {
		t.Fatalf("explicit list limit = %d, %v; want 3", got, err)
	}
	if _, err := listLimit(parseFlags([]string{"--limit", "0"})); err == nil {
		t.Fatal("zero list limit unexpectedly accepted")
	}
	if _, err := listLimit(parseFlags([]string{"--all", "--limit", "3"})); err == nil {
		t.Fatal("--all and --limit unexpectedly accepted together")
	}
	rows := limitListRows([]string{"one", "two", "three"}, 2)
	if !reflect.DeepEqual(rows, []string{"one", "two"}) {
		t.Fatalf("limited rows = %#v, want first two rows", rows)
	}
}

func TestAgentSessionSemanticsExcludeTraePreset(t *testing.T) {
	if isAgentSession(api.Session{Kind: "trae", AgentSessionID: "thread-trae"}) {
		t.Fatal("Trae preset with a stale binding was treated as an Agent")
	}
	if !isAgentSession(api.Session{Kind: "shell", AgentSessionID: "thread-shell"}) {
		t.Fatal("bound shell overlay was not treated as an Agent")
	}
	if isAgentSession(api.Session{Kind: "custom", AgentSessionID: ""}) {
		t.Fatal("unbound custom session was treated as an Agent")
	}
}

func TestSessionMoveCurrentRequiresBindingBeforeEndpoint(t *testing.T) {
	t.Setenv(agent.BindEnvSession, "")
	err := run([]string{"session", "move", "--current", "--workspace", "workspace-1"})
	if err == nil || !strings.Contains(err.Error(), agent.BindEnvSession) {
		t.Fatalf("error = %v, want missing WARREN_SESSION_ID", err)
	}
}

func TestSessionMoveExpectedContextNormalizes(t *testing.T) {
	params := normalizedParams(parseFlags([]string{
		"session-1", "--workspace", "workspace-1", "--expected-workspace", "workspace-old", "--expected-agent-session", "thread-1",
	}), "session", "move")
	if params["expectedWorkspace"] != "workspace-old" || params["expectedAgentSession"] != "thread-1" {
		t.Fatalf("expected context = %#v", params)
	}
}

func TestSessionMoveExplicitIDRequiresIntent(t *testing.T) {
	err := run([]string{"session", "move", "session-1", "--workspace", "workspace-1"})
	var usageErr *usageError
	if !errors.As(err, &usageErr) || !strings.Contains(usageErr.message, "requires --confirm") {
		t.Fatalf("error = %v, want explicit intent usage error", err)
	}
	// --dry-run is an explicit preflight intent and should get as far as
	// endpoint resolution rather than failing the local safety check.
	err = run([]string{"session", "move", "session-1", "--workspace", "workspace-1", "--dry-run"})
	if errors.As(err, &usageErr) {
		t.Fatalf("dry-run unexpectedly returned usage error: %v", err)
	}
}

func TestEffectiveSessionTitlePrefersCustomTitle(t *testing.T) {
	session := api.Session{Title: "Shell", CustomTitle: "My Shell"}
	if got := effectiveSessionTitle(session); got != "My Shell" {
		t.Fatalf("effective title with custom = %q, want My Shell", got)
	}
	session.CustomTitle = "   "
	if got := effectiveSessionTitle(session); got != "Shell" {
		t.Fatalf("effective title with blank custom = %q, want Shell", got)
	}

	rows := sessionRows(api.State{Sessions: []api.Session{{
		ID: "session-1", Title: "Shell", CustomTitle: "My Shell",
		Kind: "shell", Lifecycle: "running",
	}}}, false, false)
	if got := sessionRowCells(rows[0])[4]; got != "My Shell" {
		t.Fatalf("session list title cell = %q, want My Shell", got)
	}
}

func TestSessionCurrentReportsPositionWithoutNamingNeighbours(t *testing.T) {
	pairs := currentSessionPairs(currentSessionValue{
		Session: api.Session{
			ID: "session-2", Kind: "shell", Lifecycle: "running",
			ScreenPosition: 2, ScreenPaneCount: 3,
		},
		WarrenSessionID: "session-2",
		Current:         true,
	})
	var position string
	for _, pair := range pairs {
		if pair[0] == "SCREEN POSITION" {
			position = pair[1]
		}
	}
	if position != "pane 2 of 3" {
		t.Fatalf("screen position = %q, want pane 2 of 3", position)
	}

	// A Session alone on screen has no position worth printing.
	alone := currentSessionPairs(currentSessionValue{
		Session: api.Session{ID: "session-2", ScreenPosition: 1, ScreenPaneCount: 1},
	})
	for _, pair := range alone {
		if pair[0] == "SCREEN POSITION" {
			t.Fatalf("unsplit session printed a screen position: %q", pair[1])
		}
	}
}

func TestScreenPaneRowsNumberEveryWindow(t *testing.T) {
	rows := screenPaneRows(api.State{}, "session-3", api.ScreenPanesResult{
		SessionID: "session-3",
		Screens: []api.ScreenLayout{
			{Position: 1, PaneCount: 2, Panes: []api.ScreenPane{
				{Index: 1, SessionID: "session-3", Title: "Shell", Current: true},
				{Index: 2, SessionID: "session-2"},
			}},
			{Position: 2, PaneCount: 2, Panes: []api.ScreenPane{
				{Index: 1, SessionID: "session-1"},
				{Index: 2, SessionID: "session-3", Current: true},
			}},
		},
	})
	if len(rows) != 4 {
		t.Fatalf("rows = %d, want 4", len(rows))
	}
	if rows[0].Screen != 1 || rows[3].Screen != 2 {
		t.Fatalf("screen numbers = %d,%d want 1,2", rows[0].Screen, rows[3].Screen)
	}
	cells := screenPaneRowCells(rows[0])
	// GROUP, NAME, PANE, PANE ID, SESSION, TITLE, REVISION, SCREEN, CURRENT
	if cells[0] != "-" || cells[2] != "1" || cells[3] != "-" || cells[4] != "session-3" ||
		cells[5] != "Shell" || cells[6] != "-" || cells[7] != "1" || cells[8] != "yes" {
		t.Fatalf("first row cells = %q", cells)
	}
	if got := screenPaneRowCells(rows[1])[5]; got != "-" {
		t.Fatalf("untitled pane cell = %q, want -", got)
	}
}

// The pane list answers from the Host's arrangement, so it stays complete when
// no client is connected; peer telemetry only fills the SCREEN column.
func TestScreenPaneRowsReadTheDurableArrangement(t *testing.T) {
	state, err := store.Open(filepath.Join(t.TempDir(), "state.json"), "test")
	if err != nil {
		t.Fatal(err)
	}
	if err := state.Update(func(value *api.State) error {
		value.PaneGroups = []api.PaneGroup{{
			ID: "group-1", WorkspaceID: "workspace-1",
			Name: "left", Revision: 7,
			Tree: api.PaneNode{
				Axis: pane.AxisHorizontal, Ratio: 0.5,
				First:  &api.PaneNode{PaneID: "pane-1", SessionID: "session-1"},
				Second: &api.PaneNode{PaneID: "pane-2", SessionID: "session-2"},
			},
		}}
		value.Sessions = []api.Session{
			{ID: "session-1", Title: "shell", Lifecycle: "running"},
			{ID: "session-2", Title: "agent", CustomTitle: "Agent", Lifecycle: "running"},
		}
		return nil
	}); err != nil {
		t.Fatal(err)
	}

	displayed := screenPaneRows(state.Snapshot(), "session-2", api.ScreenPanesResult{
		SessionID: "session-2",
		Screens: []api.ScreenLayout{{Position: 1, PaneCount: 2, Panes: []api.ScreenPane{
			{Index: 1, SessionID: "session-1"},
			{Index: 2, SessionID: "session-2", Current: true},
		}}},
	})
	if len(displayed) != 1 {
		t.Fatalf("rows = %d, want 1", len(displayed))
	}
	cells := screenPaneRowCells(displayed[0])
	if cells[0] != "group-1" || cells[1] != "left" || cells[2] != "2" || cells[3] != "pane-2" ||
		cells[4] != "session-2" || cells[5] != "Agent" || cells[6] != "7" || cells[7] != "1" || cells[8] != "yes" {
		t.Fatalf("arranged row cells = %q", cells)
	}

	// With no client connected the arrangement is still reported, and SCREEN
	// says so instead of inventing a viewer.
	offscreen := screenPaneRows(state.Snapshot(), "session-1", api.ScreenPanesResult{SessionID: "session-1"})
	if len(offscreen) != 1 {
		t.Fatalf("rows = %d, want 1", len(offscreen))
	}
	if cells := screenPaneRowCells(offscreen[0]); cells[2] != "1" || cells[3] != "pane-1" || cells[7] != "-" {
		t.Fatalf("offscreen row cells = %q", cells)
	}
}

func TestSessionPanesAcceptsAtMostOneSessionAndDefaultsToBinding(t *testing.T) {
	err := run([]string{"session", "panes", "session-1", "session-2"})
	var usageErr *usageError
	if !errors.As(err, &usageErr) {
		t.Fatalf("error = %v, want *usageError", err)
	}
	if usageErr.message != "session panes accepts at most one SESSION_ID" {
		t.Fatalf("message = %q", usageErr.message)
	}

	// Without an explicit ID the command resolves the Session it runs inside,
	// and says so instead of dialing a daemon.
	t.Setenv(agent.BindEnvSession, "")
	err = run([]string{"session", "panes"})
	if err == nil || !strings.Contains(err.Error(), "WARREN_SESSION_ID") {
		t.Fatalf("error = %v, want a WARREN_SESSION_ID hint", err)
	}
}

func TestParseFlagsBareBooleanDoesNotConsumePositional(t *testing.T) {
	params := parseFlags([]string{"session-1", "--raw", "hello world"})
	if !boolValue(params, "raw") {
		t.Fatalf("raw = false, want true")
	}
	positions := positionals(params)
	if len(positions) != 2 || positions[0] != "session-1" || positions[1] != "hello world" {
		t.Fatalf("positionals = %q, want [session-1 hello world]", positions)
	}
}

func TestParseFlagsBooleanWithExplicitValueStillConsumes(t *testing.T) {
	params := parseFlags([]string{"session-1", "--pinned", "true"})
	if stringValue(params, "pinned") != "true" {
		t.Fatalf("pinned = %q, want true", stringValue(params, "pinned"))
	}
	positions := positionals(params)
	if len(positions) != 1 || positions[0] != "session-1" {
		t.Fatalf("positionals = %q, want [session-1]", positions)
	}
}

func TestParseFlagsBooleanEqualsStillWorks(t *testing.T) {
	params := parseFlags([]string{"session-1", "--raw=true", "hello world"})
	if !boolValue(params, "raw") {
		t.Fatalf("raw = false, want true")
	}
	positions := positionals(params)
	if len(positions) != 2 || positions[1] != "hello world" {
		t.Fatalf("positionals = %q, want [session-1 hello world]", positions)
	}
}

func TestParseFlagsPreservesShortHelpAsPositionalText(t *testing.T) {
	params := parseFlags([]string{"session-1", "-h"})
	if got := positionals(params); !reflect.DeepEqual(got, []string{"session-1", "-h"}) {
		t.Fatalf("positionals = %#v, want literal -h text", got)
	}
	if boolValue(params, "h") {
		t.Fatal("shared flag parser treated literal -h as help")
	}
}

func TestValidateAgentReadArgs(t *testing.T) {
	tests := []struct {
		name string
		args []string
		want string
	}{
		{name: "all and recent", args: []string{"codex", "--all", "--recent", "10"}, want: "--all cannot"},
		{name: "full and chars", args: []string{"codex", "--full", "--chars", "10"}, want: "--full cannot"},
		{name: "unknown flag", args: []string{"agent-1", "--recnet", "10"}, want: "unknown flag"},
		{name: "missing value", args: []string{"agent-1", "--recent"}, want: "requires a value"},
		{name: "missing include value", args: []string{"codex", "--include", "--all"}, want: "requires a value"},
		{name: "short flag", args: []string{"codex", "-v"}, want: "unknown flag"},
		{name: "raw full and tools", args: []string{"agent-1", "--full", "--tools"}, want: "--full cannot"},
		{name: "raw full and text", args: []string{"agent-1", "--full", "--text-only"}, want: "--full cannot"},
	}
	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			if _, err := validateAgentReadArgs(test.args); err == nil || !strings.Contains(err.Error(), test.want) {
				t.Fatalf("validate(%q) = %v, want error containing %q", test.args, err, test.want)
			}
		})
	}
	if help, err := validateAgentReadArgs([]string{"-h"}); err != nil || !help {
		t.Fatalf("validate -h = help %v, err %v; want help", help, err)
	}
}

func TestAgentReadOptionsMakeToolsExplicit(t *testing.T) {
	options, err := agentReadOptions(parseFlags([]string{"--tools"}))
	if err != nil {
		t.Fatal(err)
	}
	if !options.Tools || options.ToolOutput || options.Full {
		t.Fatalf("tool summary options = %#v", options)
	}

	options, err = agentReadOptions(parseFlags([]string{"--tool-output"}))
	if err != nil {
		t.Fatal(err)
	}
	if options.Tools || !options.ToolOutput || options.ContentLimit != agent.DefaultReadContentLimit {
		t.Fatalf("tool output options = %#v", options)
	}

	options, err = agentReadOptions(parseFlags([]string{"--full-content"}))
	if err != nil {
		t.Fatal(err)
	}
	if !options.Full {
		t.Fatalf("full-content options = %#v", options)
	}
}

func TestProjectCanonicalEventsRestoresConversationMessageTypes(t *testing.T) {
	events := projectCanonicalEvents([]api.CanonicalAgentEvent{
		{
			EventID:  "user-event",
			Sequence: 1,
			Type:     "message.created",
			Origin:   api.AgentEventOrigin{Provider: "codex"},
			Payload: map[string]any{
				"role": "user", "content": "question", "messageId": "user-message",
			},
		},
		{
			EventID:  "assistant-event",
			Sequence: 2,
			Type:     "message.delta",
			Origin:   api.AgentEventOrigin{Provider: "opencode"},
			Payload: map[string]any{
				"role": "assistant", "content": "answer", "messageId": "assistant-message",
			},
		},
	})
	if len(events) != 2 {
		t.Fatalf("projected events = %#v, want two messages", events)
	}
	if events[0].Type != "user" || events[0].Provider != "codex" || events[0].ID != "user-message" {
		t.Fatalf("user projection = %#v, want user/codex/user-message", events[0])
	}
	if events[1].Type != "assistant" || !events[1].ContentDelta || events[1].Provider != "opencode" || events[1].ID != "assistant-message" {
		t.Fatalf("assistant projection = %#v, want assistant delta/opencode/assistant-message", events[1])
	}
	projected, err := agent.ProjectEvents(events, agent.ReadOptions{})
	if err != nil {
		t.Fatal(err)
	}
	if len(projected) != 2 || projected[0].Type != "user" || projected[1].Type != "assistant" {
		t.Fatalf("default read projection = %#v, want user and assistant", projected)
	}
}

func TestProjectCanonicalEventsMapsStructuredAliasesAndLifecycleFields(t *testing.T) {
	events := projectCanonicalEvents([]api.CanonicalAgentEvent{
		{
			EventID:  "question-event",
			Sequence: 1,
			Type:     "interaction.requested",
			Origin:   api.AgentEventOrigin{Provider: "OpenCode"},
			Payload: map[string]any{
				"kind": "question", "requestId": "question-1",
			},
		},
		{
			EventID:  "todo-event",
			Sequence: 2,
			Type:     "tasks.updated",
			Origin:   api.AgentEventOrigin{Provider: "codex"},
			Payload: map[string]any{
				"taskListId": "todos-1", "items": []any{"inspect"},
			},
		},
		{
			EventID:  "completed-event",
			Sequence: 3,
			Type:     "message.completed",
			Origin:   api.AgentEventOrigin{Provider: "codex"},
			Payload: map[string]any{
				"messageId": "message-1", "content": "done", "contentDelta": true,
			},
		},
		{
			EventID:  "numeric-event",
			Sequence: 4,
			Type:     "message.delta",
			Origin:   api.AgentEventOrigin{Provider: "opencode"},
			Payload: map[string]any{
				"messageId": float64(42), "role": "assistant", "content": "!",
			},
		},
	})
	if got := events[0]; got.Type != "question" || got.ID != "question-1" || got.Provider != "opencode" || got.Payload["state"] != "pending" {
		t.Fatalf("question projection = %#v, want normalized alias, stable ID, provider, and pending state", got)
	}
	if got := events[1]; got.Type != "todo" || got.ID != "todos-1" {
		t.Fatalf("todo projection = %#v, want todo/todos-1", got)
	}
	if got := events[2]; got.Type != "assistant" || got.Role != "assistant" || got.ContentDelta || got.ID != "message-1" {
		t.Fatalf("completed message projection = %#v, want assistant/message-1 without delta", got)
	}
	if got := events[3]; got.ID != "42" || !got.ContentDelta {
		t.Fatalf("numeric delta projection = %#v, want stable numeric ID and delta", got)
	}

	projected, err := agent.ProjectEvents(events, agent.ReadOptions{IncludeTypes: []string{"question", "todo"}})
	if err != nil {
		t.Fatal(err)
	}
	if len(projected) != 2 || projected[0].Type != "question" || projected[1].Type != "todo" {
		t.Fatalf("alias include projection = %#v, want question and todo", projected)
	}

	projected, err = agent.ProjectEvents(events, agent.ReadOptions{IncludeTypes: []string{"interaction.requested"}})
	if err != nil {
		t.Fatal(err)
	}
	if len(projected) != 1 || projected[0].Type != "question" {
		t.Fatalf("canonical include projection = %#v, want one question", projected)
	}
}

func TestProjectCanonicalEventsUsesStableMessageIDForOpenCodeText(t *testing.T) {
	events := projectCanonicalEvents([]api.CanonicalAgentEvent{
		{
			EventID:  "event-1",
			Sequence: 1,
			Type:     "message.created",
			Origin:   api.AgentEventOrigin{Provider: "opencode"},
			Payload:  map[string]any{"messageId": "message-1", "role": "assistant", "content": "hel"},
		},
		{
			EventID:  "event-2",
			Sequence: 2,
			Type:     "message.delta",
			Origin:   api.AgentEventOrigin{Provider: "opencode"},
			Payload:  map[string]any{"messageId": "message-1", "role": "assistant", "content": "lo"},
		},
	})
	if events[0].ID != "message-1" || events[1].ID != "message-1" {
		t.Fatalf("OpenCode projected IDs = %#v, want both message-1", events)
	}
	if want := []string{"hello"}; !reflect.DeepEqual(agentTextLines(events), want) {
		t.Fatalf("OpenCode projected text = %#v, want %#v", agentTextLines(events), want)
	}
}

func TestCollectAgentTypeFlagsPreservesRepeatedValues(t *testing.T) {
	values := collectAgentTypeFlags([]string{
		"agent-1",
		"--include", "user,assistant",
		"--include=tool_call",
		"--filter", "usage",
	}, "include")
	if got, want := strings.Join(values, ","), "user,assistant,tool_call"; got != want {
		t.Fatalf("include values = %q, want %q", got, want)
	}
	filters := collectAgentTypeFlags([]string{"--filter", "usage", "--exclude=attachment"}, "filter", "exclude")
	if got, want := strings.Join(filters, ","), "usage,attachment"; got != want {
		t.Fatalf("filter values = %q, want %q", got, want)
	}
}

func TestValidateAgentCreateRequiresExplicitPromptMode(t *testing.T) {
	if _, err := validateAgentCreateArgs([]string{"workspace-1", "--provider", "codex"}); err == nil || !strings.Contains(err.Error(), "--prompt") {
		t.Fatalf("missing prompt mode error = %v", err)
	}
	if _, err := validateAgentCreateArgs([]string{"workspace-1", "--provider", "codex", "--agent-handler", "acp", "--no-prompt"}); err != nil {
		t.Fatalf("agent handler flag was rejected: %v", err)
	}
	if _, err := validateAgentCreateArgs([]string{"workspace-1", "--provider", "codex", "--prompt", "hello", "--no-prompt"}); err == nil || !strings.Contains(err.Error(), "mutually exclusive") {
		t.Fatalf("conflicting prompt mode error = %v", err)
	}
	if help, err := validateAgentCreateArgs([]string{"--help"}); err != nil || !help {
		t.Fatalf("validate create help = %v, %v; want true, nil", help, err)
	}
}

func TestAgentCreateProviderValidationHappensBeforeConnect(t *testing.T) {
	err := run([]string{"agent", "create", "workspace-1", "--provider", "shell", "--no-prompt"})
	var usageErr *usageError
	if !errors.As(err, &usageErr) || !strings.Contains(usageErr.message, "codex, claude, opencode, pi, qoder, or antigravity") {
		t.Fatalf("invalid provider error = %v, want local provider validation", err)
	}
}

func TestAgentCreateSeparatesProviderAndCommand(t *testing.T) {
	params := parseFlags([]string{
		"workspace-1", "--provider", "codex", "--command", "codex-alias", "--prompt", "run tests",
	})
	request := normalizedParams(params, "session", "create")
	request["kind"] = stringValue(params, "provider")
	request["command"] = stringValue(params, "command")
	delete(request, "provider")
	delete(request, "prompt")
	if request["kind"] != "codex" || request["command"] != "codex-alias" || request["workspace"] != "workspace-1" {
		t.Fatalf("agent create request = %#v, want provider and command kept separate", request)
	}
}

func TestAgentCommandRejectsProviderPrompt(t *testing.T) {
	tests := []struct {
		name     string
		provider string
		command  string
		want     string
	}{
		{name: "codex positional", provider: "codex", command: "codex-alias 'old prompt'", want: "pass it with --prompt"},
		{name: "codex prompt option", provider: "codex", command: "codex-alias --prompt='old prompt'", want: "pass it with --prompt"},
		{name: "claude positional", provider: "claude", command: "claude \"old prompt\"", want: "pass it with --prompt"},
		{name: "claude prompt option", provider: "claude", command: "claude --prompt='old prompt'", want: "pass it with --prompt"},
		{name: "explicit delimiter", provider: "codex", command: "codex-alias -- old prompt", want: "pass it with --prompt"},
		{name: "attached shell operator", provider: "codex", command: "codex-alias;echo", want: "shell"},
		{name: "command substitution", provider: "codex", command: "codex-alias \"$(printf old)\"", want: "shell"},
	}
	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			err := validateAgentCommand(test.command, test.provider)
			if err == nil || !strings.Contains(err.Error(), test.want) {
				t.Fatalf("validateAgentCommand(%q) = %v, want error containing %q", test.command, err, test.want)
			}
		})
	}
}

func TestAgentCommandRejectsClaudePrintMode(t *testing.T) {
	for _, command := range []string{"claude -p", "claude --print=true"} {
		if err := validateAgentCommand(command, "claude"); err == nil || !strings.Contains(err.Error(), "interactive mode") {
			t.Fatalf("validateAgentCommand(%q) = %v, want print mode rejection", command, err)
		}
	}
}

func TestAgentCommandRejectsOpenCodeSessionReuse(t *testing.T) {
	for _, command := range []string{"opencode --continue", "opencode --session ses_existing", "opencode --fork"} {
		if err := validateAgentCommand(command, "opencode"); err == nil || !strings.Contains(err.Error(), "start a new session") {
			t.Fatalf("validateAgentCommand(%q) = %v, want session reuse rejection", command, err)
		}
	}
}

func TestAgentCommandAllowsProviderOptions(t *testing.T) {
	for _, test := range []struct {
		provider string
		command  string
	}{
		{provider: "codex", command: "codex-alias --dangerously-bypass-hook-trust --model gpt-5.6"},
		{provider: "claude", command: "claude --dangerously-skip-permissions --model sonnet"},
		{provider: "opencode", command: "opencode --model openai/gpt-5 --agent build"},
		{provider: "antigravity", command: "agy --model auto --effort high --sandbox"},
	} {
		if err := validateAgentCommand(test.command, test.provider); err != nil {
			t.Fatalf("validateAgentCommand(%q) = %v, want options accepted", test.command, err)
		}
	}
}

func TestAgentCommandRejectsAntigravityResumeAndPrint(t *testing.T) {
	for _, command := range []string{"agy --continue", "agy -c", "agy --conversation c1"} {
		if err := validateAgentCommand(command, "antigravity"); err == nil || !strings.Contains(err.Error(), "start a new session") {
			t.Fatalf("validateAgentCommand(%q) = %v, want session resume rejection", command, err)
		}
	}
	for _, command := range []string{"agy -p 'prompt'", "agy --print 'prompt'", "agy --input-format stream-json"} {
		if err := validateAgentCommand(command, "antigravity"); err == nil || !strings.Contains(err.Error(), "interactive mode") {
			t.Fatalf("validateAgentCommand(%q) = %v, want print mode rejection", command, err)
		}
	}
}

func TestAgentCommandRejectsMissingOptionValue(t *testing.T) {
	if err := validateAgentCommand("codex-alias --model", "codex"); err == nil || !strings.Contains(err.Error(), "requires a value") {
		t.Fatalf("missing Codex option value = %v", err)
	}
	if err := validateAgentCommand("claude --session-id --bare", "claude"); err == nil || !strings.Contains(err.Error(), "requires a value") {
		t.Fatalf("missing Claude option value = %v", err)
	}
	if err := validateAgentCommand("agy --model", "antigravity"); err == nil || !strings.Contains(err.Error(), "requires a value") {
		t.Fatalf("missing Antigravity option value = %v", err)
	}
}

func TestAppendAgentInitialPromptShellQuotesText(t *testing.T) {
	got := appendAgentInitialPrompt("codex-alias --dangerously-bypass-hook-trust", "ship it's ready\nnow")
	want := "codex-alias --dangerously-bypass-hook-trust 'ship it'\"'\"'s ready\nnow'"
	if got != want {
		t.Fatalf("appendAgentInitialPrompt = %q, want %q", got, want)
	}
}

func TestAppendAgentInitialPromptUsesOpenCodeOption(t *testing.T) {
	got := appendAgentInitialPromptForProvider("opencode --model openai/gpt-5", "opencode", "ship it's ready\nnow")
	want := "opencode --model openai/gpt-5 --prompt 'ship it'\"'\"'s ready\nnow'"
	if got != want {
		t.Fatalf("appendAgentInitialPromptForProvider = %q, want %q", got, want)
	}
}

func TestAppendAgentInitialPromptUsesAntigravityOption(t *testing.T) {
	got := appendAgentInitialPromptForProvider("agy --model auto", "antigravity", "ship it's ready\nnow")
	want := "agy --model auto -i 'ship it'\"'\"'s ready\nnow'"
	if got != want {
		t.Fatalf("appendAgentInitialPromptForProvider = %q, want %q", got, want)
	}
}

func TestAgentTextLinesCoalescesOpenCodeDeltas(t *testing.T) {
	lines := agentTextLines([]api.AgentEvent{
		{Provider: "opencode", Type: "user", ID: "user-part", Content: "question"},
		{Provider: "opencode", Type: "assistant", ID: "assistant-part", Content: "hel"},
		{Provider: "opencode", Type: "assistant", ID: "assistant-part", Content: "lo", ContentDelta: true},
		{Provider: "codex", Type: "assistant", ID: "codex-event", Content: "done"},
	})
	if want := []string{"question", "hello", "done"}; !reflect.DeepEqual(lines, want) {
		t.Fatalf("agentTextLines = %#v, want %#v", lines, want)
	}
}

func TestValidateAgentWaitArgs(t *testing.T) {
	if help, err := validateAgentWaitArgs([]string{"--help"}); err != nil || !help {
		t.Fatalf("validate help = %v, %v; want true, nil", help, err)
	}
	if _, err := validateAgentWaitArgs([]string{"session-1", "--timeout"}); err == nil || !strings.Contains(err.Error(), "requires a value") {
		t.Fatalf("missing timeout error = %v", err)
	}
	if _, err := validateAgentWaitArgs([]string{"session-1", "--callback", "echo nope"}); err == nil || !strings.Contains(err.Error(), "unknown flag") {
		t.Fatalf("callback error = %v", err)
	}
}

func TestAgentWaitTimeout(t *testing.T) {
	if got, err := agentWaitTimeout(parseFlags(nil)); err != nil || got != defaultAgentWaitTimeout {
		t.Fatalf("default timeout = %s, %v", got, err)
	}
	if got, err := agentWaitTimeout(parseFlags([]string{"--timeout", "45s"})); err != nil || got != 45*time.Second {
		t.Fatalf("explicit timeout = %s, %v", got, err)
	}
	if _, err := agentWaitTimeout(parseFlags([]string{"--timeout", "never"})); err == nil {
		t.Fatal("invalid timeout succeeded")
	}
	if _, err := agentWaitTimeout(parseFlags([]string{"--timeout"})); err == nil || !strings.Contains(err.Error(), "requires a value") {
		t.Fatalf("missing timeout error = %v", err)
	}
}

func TestValidateAgentSendWaitRejectsRunningTurn(t *testing.T) {
	if err := validateAgentSendWait(api.AgentExecution{
		ActiveTurn: &api.AgentTurn{ID: 2, Status: api.AgentTurnStarted},
	}); err == nil || !strings.Contains(err.Error(), "already has a running turn") {
		t.Fatalf("running turn error = %v", err)
	}
	if err := validateAgentSendWait(api.AgentExecution{
		ActiveTurn: &api.AgentTurn{ID: 2, Status: api.AgentTurnCompleted},
	}); err != nil {
		t.Fatalf("completed baseline rejected: %v", err)
	}
}

func TestAgentWaitCursorJoinsRunningOrJustCompletedTurn(t *testing.T) {
	after, current := agentWaitCursor(api.AgentExecution{
		ActiveTurn: &api.AgentTurn{ID: 4, Status: api.AgentTurnStarted},
	})
	if after != 4 || current != 4 {
		t.Fatalf("running cursor = after %d current %d, want 4 and 4", after, current)
	}
	// A terminal turn is history: the wait targets the turn after it. Accepting
	// turn 4 again let a replayed boundary end a wait for the work still to come.
	after, current = agentWaitCursor(api.AgentExecution{
		ActiveTurn: &api.AgentTurn{ID: 4, Status: api.AgentTurnCompleted},
	})
	if after != 4 || current != 0 {
		t.Fatalf("completed cursor = after %d current %d, want 4 and 0", after, current)
	}
	after, current = agentWaitCursor(api.AgentExecution{
		ActiveTurn: &api.AgentTurn{Status: api.AgentTurnIdle},
	})
	if after != 0 || current != 0 {
		t.Fatalf("idle cursor = after %d current %d, want zeroes", after, current)
	}
}

func TestSessionRowsKeepsOrphanSessionUsable(t *testing.T) {
	state := api.State{
		Sessions: []api.Session{{
			ID:          "session-1",
			WorkspaceID: "missing-workspace",
			Title:       "Shell",
			Kind:        "shell",
			Lifecycle:   "running",
		}},
	}

	rows := sessionRows(state, false, false)
	if len(rows) != 1 {
		t.Fatalf("rows = %d, want 1", len(rows))
	}
	row := rows[0]
	if row.ProjectName != "" || row.WorkspaceName != "" || row.Branch != "" {
		t.Errorf("orphan row should stay empty, got %+v", row)
	}
	if row.Session.ID != "session-1" {
		t.Errorf("session id = %q, want session-1", row.Session.ID)
	}
}

func TestProjectRowsCountWorkspaces(t *testing.T) {
	state := api.State{
		Projects: []api.Project{
			{ID: "project-1", Name: "warren", Path: "/srv/warren"},
			{ID: "project-2", Name: "empty", Path: "/srv/empty"},
		},
		Workspaces: []api.Workspace{
			{ID: "workspace-1", ProjectID: "project-1"},
			{ID: "workspace-2", ProjectID: "project-1"},
		},
	}

	rows := projectRows(state)
	if len(rows) != 2 {
		t.Fatalf("rows = %d, want 2", len(rows))
	}
	if rows[0].ID != "project-1" || rows[0].Workspaces != 2 {
		t.Errorf("project-1 rows = %d, want 2 (id %q)", rows[0].Workspaces, rows[0].ID)
	}
	if rows[1].ID != "project-2" || rows[1].Workspaces != 0 {
		t.Errorf("project-2 rows = %d, want 0 (id %q)", rows[1].Workspaces, rows[1].ID)
	}
}

func TestTaskRowsCountCrossProjectWorkspaces(t *testing.T) {
	state := api.State{
		Tasks: []api.Task{{ID: "task-1", Name: "Delivery"}},
		Workspaces: []api.Workspace{
			{ID: "workspace-a", ProjectID: "project-a", TaskID: "task-1"},
			{ID: "workspace-b", ProjectID: "project-b", TaskID: "task-1"},
			{ID: "workspace-c", ProjectID: "project-b"},
		},
	}
	rows := taskRows(state)
	if len(rows) != 1 || rows[0].Workspaces != 2 {
		t.Fatalf("task rows = %#v", rows)
	}
}

func TestTaskParamsNormalizeExternalIdentityAndMembership(t *testing.T) {
	create := normalizedParams(parseFlags([]string{
		"--name", "Delivery", "--source", "tapd", "--external-id", "12345",
	}), "task", "create")
	if create["externalID"] != "12345" || create["external-id"] != nil {
		t.Fatalf("create params = %#v", create)
	}
	attach := normalizedParams(parseFlags([]string{"task-1", "workspace-1"}), "task", "attach")
	if attach["id"] != "task-1" || attach["workspace"] != "workspace-1" {
		t.Fatalf("attach params = %#v", attach)
	}
}

func TestTaskWorkspaceCommandMapsNestedMutations(t *testing.T) {
	tests := []struct {
		arguments []string
		resource  string
		action    string
		want      map[string]any
	}{
		{
			arguments: []string{"attach", "task-1", "workspace-1"},
			resource:  "task",
			action:    "attach",
			want:      map[string]any{"id": "task-1", "workspace": "workspace-1"},
		},
		{
			arguments: []string{"detach", "task-1", "workspace-1"},
			resource:  "task",
			action:    "detach",
			want:      map[string]any{"id": "task-1", "workspace": "workspace-1"},
		},
		{
			arguments: []string{"create", "task-1", "project-1", "--branch", "feature/demo", "--name", "Demo", "--path", "/tmp/demo"},
			resource:  "workspace",
			action:    "create",
			want: map[string]any{
				"project": "project-1", "task": "task-1", "branch": "feature/demo", "name": "Demo", "path": "/tmp/demo",
			},
		},
	}

	for _, test := range tests {
		resource, action, params, err := taskWorkspaceMutation(test.arguments)
		if err != nil {
			t.Fatalf("taskWorkspaceMutation(%v): %v", test.arguments, err)
		}
		if resource != test.resource || action != test.action || !reflect.DeepEqual(params, test.want) {
			t.Fatalf("taskWorkspaceMutation(%v) = %q, %q, %#v; want %q, %q, %#v", test.arguments, resource, action, params, test.resource, test.action, test.want)
		}
	}
}

func TestTaskWorkspaceRowsSelectAttachedOrAvailableAndValidateTask(t *testing.T) {
	state := api.State{
		Tasks: []api.Task{{ID: "task-1", Name: "Delivery"}},
		Projects: []api.Project{
			{ID: "project-1", Name: "First"},
			{ID: "project-2", Name: "Second"},
		},
		Workspaces: []api.Workspace{
			{ID: "attached", ProjectID: "project-1", TaskID: "task-1"},
			{ID: "available", ProjectID: "project-2"},
			{ID: "other-task", ProjectID: "project-2", TaskID: "task-2"},
		},
	}

	attached, err := taskWorkspaceRows(state, "task-1", false)
	if err != nil || len(attached) != 1 || attached[0].ID != "attached" || attached[0].ProjectName != "First" {
		t.Fatalf("attached rows = %#v, %v", attached, err)
	}
	available, err := taskWorkspaceRows(state, "task-1", true)
	if err != nil || len(available) != 1 || available[0].ID != "available" || available[0].ProjectName != "Second" {
		t.Fatalf("available rows = %#v, %v", available, err)
	}
	if _, err := taskWorkspaceRows(api.State{}, "missing-task", false); err == nil || !strings.Contains(err.Error(), "task not found") {
		t.Fatalf("missing task error = %v", err)
	}
}

func TestWorkspaceCreateOutputIncludesOptionalTaskMembership(t *testing.T) {
	previousOutputJSON := outputJSON
	t.Cleanup(func() { outputJSON = previousOutputJSON })
	result := api.WorkspaceCreateResult{
		Workspace: api.Workspace{
			ID: "workspace-1", ProjectID: "project-1", TaskID: "task-1", Name: "feature/demo",
			Branch: "feature/demo", Path: "/tmp/demo", Kind: "worktree",
		},
		Created: true, GitWorktree: true,
	}

	outputJSON = false
	human := capturePrintedValue(t, result)
	if !strings.Contains(human, "TASK          task-1\n") {
		t.Fatalf("human output missing Task membership:\n%s", human)
	}
	standalone := result
	standalone.TaskID = ""
	standaloneHuman := capturePrintedValue(t, standalone)
	if strings.Contains(standaloneHuman, "TASK") {
		t.Fatalf("standalone human output changed:\n%s", standaloneHuman)
	}

	outputJSON = true
	jsonOutput := capturePrintedValue(t, result)
	var decoded api.WorkspaceCreateResult
	if err := json.Unmarshal([]byte(jsonOutput), &decoded); err != nil {
		t.Fatalf("decode JSON output: %v\n%s", err, jsonOutput)
	}
	if decoded.TaskID != "task-1" {
		t.Fatalf("JSON task = %q, want task-1", decoded.TaskID)
	}
}

func capturePrintedValue(t *testing.T, value any) string {
	t.Helper()
	output, err := captureStdout(t, func() error { return printValue(value) })
	if err != nil {
		t.Fatal(err)
	}
	return output
}

func captureStdout(t *testing.T, call func() error) (string, error) {
	t.Helper()
	reader, writer, err := os.Pipe()
	if err != nil {
		t.Fatal(err)
	}
	previousStdout := os.Stdout
	os.Stdout = writer
	defer func() { os.Stdout = previousStdout }()
	callErr := call()
	if err := writer.Close(); err != nil {
		t.Fatal(err)
	}
	os.Stdout = previousStdout
	data, err := io.ReadAll(reader)
	if err != nil {
		t.Fatal(err)
	}
	if err := reader.Close(); err != nil {
		t.Fatal(err)
	}
	return string(data), callErr
}

func TestWorkspaceRowsJoinProjectAndCountRunningSessions(t *testing.T) {
	now := time.Now().UTC()
	state := api.State{
		Projects: []api.Project{{
			ID:   "project-1",
			Name: "warren",
			Path: "/srv/warren",
		}},
		Workspaces: []api.Workspace{{
			ID:         "workspace-1",
			ProjectID:  "project-1",
			Name:       "release/feature",
			Path:       "/srv/warren/.worktrees/feature",
			Branch:     "release/feature",
			Kind:       "worktree",
			CreatedAt:  now,
			MergeState: api.MergeStateMerged,
		}},
		Sessions: []api.Session{
			{ID: "session-1", WorkspaceID: "workspace-1", Lifecycle: "running", CreatedAt: now},
			{ID: "session-2", WorkspaceID: "workspace-1", Lifecycle: "exited", CreatedAt: now},
			{ID: "session-3", WorkspaceID: "missing", Lifecycle: "running", CreatedAt: now},
		},
	}

	rows := workspaceRows(state)
	if len(rows) != 1 {
		t.Fatalf("rows = %d, want 1", len(rows))
	}
	row := rows[0]
	if row.ProjectName != "warren" {
		t.Errorf("project name = %q, want warren", row.ProjectName)
	}
	if row.Sessions != 1 {
		t.Errorf("running sessions = %d, want 1", row.Sessions)
	}
	if row.Workspace.ID != "workspace-1" || row.Kind != "worktree" {
		t.Errorf("embedded workspace lost: %+v", row.Workspace)
	}
	if row.MergeState != api.MergeStateMerged {
		t.Errorf("merge state = %q, want merged", row.MergeState)
	}
}

func TestDisplayMergeState(t *testing.T) {
	if got := displayMergeState(api.MergeStateMerged); got != "merged" {
		t.Errorf("displayMergeState(merged) = %q, want merged", got)
	}
	if got := displayMergeState(api.MergeStateUnmerged); got != "" {
		t.Errorf("displayMergeState(unmerged) = %q, want empty", got)
	}
	if got := displayMergeState(""); got != "" {
		t.Errorf("displayMergeState(unknown) = %q, want empty", got)
	}
}

func TestSessionRowsHideEndedByDefault(t *testing.T) {
	now := time.Now().UTC()
	endedAt := now.Add(-time.Hour)
	state := api.State{
		Sessions: []api.Session{
			{ID: "session-running", WorkspaceID: "workspace-1", Lifecycle: "running", CreatedAt: now},
			{ID: "session-ended", WorkspaceID: "workspace-1", Lifecycle: "ended", EndedAt: &endedAt, CreatedAt: now},
		},
	}

	rows := sessionRows(state, false, false)
	if len(rows) != 1 {
		t.Fatalf("rows = %d, want 1 (default hides ended)", len(rows))
	}
	if rows[0].ID != "session-running" {
		t.Errorf("row id = %q, want session-running", rows[0].ID)
	}
}

func TestSessionRowsAllIncludesEnded(t *testing.T) {
	now := time.Now().UTC()
	endedAt := now.Add(-time.Hour)
	state := api.State{
		Sessions: []api.Session{
			{ID: "session-running", WorkspaceID: "workspace-1", Lifecycle: "running", CreatedAt: now},
			{ID: "session-ended", WorkspaceID: "workspace-1", Lifecycle: "ended", EndedAt: &endedAt, CreatedAt: now},
		},
	}

	rows := sessionRows(state, true, false)
	if len(rows) != 2 {
		t.Fatalf("rows = %d, want 2 (--all includes ended)", len(rows))
	}
}

func TestSessionRowsEndedOnly(t *testing.T) {
	now := time.Now().UTC()
	endedAt := now.Add(-time.Hour)
	state := api.State{
		Sessions: []api.Session{
			{ID: "session-running", WorkspaceID: "workspace-1", Lifecycle: "running", CreatedAt: now},
			{ID: "session-ended", WorkspaceID: "workspace-1", Lifecycle: "ended", EndedAt: &endedAt, CreatedAt: now},
		},
	}

	rows := sessionRows(state, false, true)
	if len(rows) != 1 {
		t.Fatalf("rows = %d, want 1 (--ended lists only ended)", len(rows))
	}
	if rows[0].ID != "session-ended" {
		t.Errorf("row id = %q, want session-ended", rows[0].ID)
	}
}

func TestHoistGlobalFlagsMovesFlagsFromAnyPosition(t *testing.T) {
	tests := []struct {
		name string
		args []string
		want []string
	}{
		{
			name: "json after subcommand",
			args: []string{"session", "list", "--json"},
			want: []string{"--json", "session", "list"},
		},
		{
			name: "json before subcommand",
			args: []string{"--json", "session", "list"},
			want: []string{"--json", "session", "list"},
		},
		{
			name: "value flag mixed with json",
			args: []string{"session", "list", "--endpoint", "vps", "--json"},
			want: []string{"--endpoint", "vps", "--json", "session", "list"},
		},
		{
			name: "equals form is preserved",
			args: []string{"session", "list", "--config=/tmp/cfg.json", "--json=false"},
			want: []string{"--config=/tmp/cfg.json", "--json=false", "session", "list"},
		},
		{
			name: "headless flags are untouched",
			args: []string{"headless", "--name", "host-a"},
			want: []string{"headless", "--name", "host-a"},
		},
		{
			name: "missing value stays for flag parser",
			args: []string{"session", "list", "--token"},
			want: []string{"session", "list", "--token"},
		},
		{
			name: "relay token stays local",
			args: []string{"relay", "status", "--token", "access"},
			want: []string{"relay", "status", "--token", "access"},
		},
		{
			name: "global token before relay is hoisted",
			args: []string{"--token", "access", "relay", "status"},
			want: []string{"--token", "access", "relay", "status"},
		},
	}
	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			if got := hoistGlobalFlags(test.args); !reflect.DeepEqual(got, test.want) {
				t.Errorf("hoistGlobalFlags(%v) = %v, want %v", test.args, got, test.want)
			}
		})
	}
}

func TestHoistGlobalFlagsLeavesTokenForEndpointAdd(t *testing.T) {
	tests := []struct {
		name string
		args []string
		want []string
	}{
		{
			name: "endpoint add token stays local",
			args: []string{"endpoint", "add", "spike", "--url", "http://127.0.0.1:8789", "--token", "secret"},
			want: []string{"endpoint", "add", "spike", "--url", "http://127.0.0.1:8789", "--token", "secret"},
		},
		{
			name: "server alias also keeps token",
			args: []string{"server", "add", "spike", "--token=secret", "--url", "http://127.0.0.1:8789"},
			want: []string{"server", "add", "spike", "--token=secret", "--url", "http://127.0.0.1:8789"},
		},
		{
			name: "json still hoists for endpoint add",
			args: []string{"endpoint", "add", "spike", "--url", "http://127.0.0.1:8789", "--token", "secret", "--json"},
			want: []string{"--json", "endpoint", "add", "spike", "--url", "http://127.0.0.1:8789", "--token", "secret"},
		},
		{
			name: "config still hoists for endpoint add",
			args: []string{"--config", "/tmp/cfg.json", "endpoint", "add", "spike", "--token", "secret"},
			want: []string{"--config", "/tmp/cfg.json", "endpoint", "add", "spike", "--token", "secret"},
		},
		{
			name: "other commands still hoist token",
			args: []string{"session", "list", "--token", "secret"},
			want: []string{"--token", "secret", "session", "list"},
		},
	}
	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			if got := hoistGlobalFlags(test.args); !reflect.DeepEqual(got, test.want) {
				t.Errorf("hoistGlobalFlags(%v) = %v, want %v", test.args, got, test.want)
			}
		})
	}
}

func TestEndpointAddKeepsTokenFlag(t *testing.T) {
	configPath = filepath.Join(t.TempDir(), "config.json")
	t.Cleanup(func() { configPath = config.DefaultPath() })

	if err := run([]string{
		"--config", configPath,
		"endpoint", "add", "spike",
		"--url", "http://127.0.0.1:8789",
		"--token", "secret",
	}); err != nil {
		t.Fatal(err)
	}
	settings, err := config.Load(configPath)
	if err != nil {
		t.Fatal(err)
	}
	endpoint, ok := settings.Endpoints["spike"]
	if !ok {
		t.Fatalf("endpoint spike not saved: %#v", settings.Endpoints)
	}
	if endpoint.Token != "secret" {
		t.Errorf("token = %q, want secret", endpoint.Token)
	}
}

func TestResolveEndpointDefaultsToLocalWhenUnambiguous(t *testing.T) {
	settings := config.Config{Endpoints: map[string]config.Endpoint{
		"local": {Name: "local", URL: "http://127.0.0.1:8789", Token: "secret"},
	}}
	value, err := resolveEndpoint(settings, "")
	if err != nil {
		t.Fatal(err)
	}
	if value.Name != "local" {
		t.Fatalf("endpoint = %q, want local", value.Name)
	}
}

func TestResolveEndpointRequiresNameWhenMultipleAreConfigured(t *testing.T) {
	settings := config.Config{Endpoints: map[string]config.Endpoint{
		"local": {Name: "local"},
		"vps":   {Name: "vps"},
	}}
	_, err := resolveEndpoint(settings, "")
	if err == nil || !strings.Contains(err.Error(), "--endpoint NAME") || !strings.Contains(err.Error(), "warren endpoint list") {
		t.Fatalf("error = %v, want endpoint selection hint", err)
	}
}

func TestResolveEndpointHonorsExplicitNameWhenMultipleAreConfigured(t *testing.T) {
	settings := config.Config{Endpoints: map[string]config.Endpoint{
		"local": {Name: "local"},
		"vps":   {Name: "vps", URL: "http://vps", Token: "secret"},
	}}
	value, err := resolveEndpoint(settings, " vps ")
	if err != nil {
		t.Fatal(err)
	}
	if value.Name != "vps" {
		t.Fatalf("endpoint = %q, want vps", value.Name)
	}
}

func TestRunHelpExitsSuccessfully(t *testing.T) {
	for _, arguments := range [][]string{
		{"help"},
		{"-h"},
		{"--help"},
		{"agent", "--help"},
		{"agent", "create", "--help"},
		{"agent", "send", "--help"},
		{"agent", "read", "--help"},
		{"agent", "attach", "--help"},
		{"workspace", "--help"},
		{"workspace", "-h"},
		{"worktree", "--help"},
		{"worktree", "-h"},
		{"project", "--help"},
		{"task", "--help"},
		{"task", "workspace", "--help"},
		{"task", "workspace", "list", "--help"},
		{"task", "workspace", "create", "--help"},
		{"task", "create", "--help"},
		{"session", "--help"},
	} {
		if err := run(arguments); err != nil {
			t.Errorf("run(%v) = %v, want nil", arguments, err)
		}
	}
}

func TestRunResourceHelpDoesNotConnect(t *testing.T) {
	// These commands must not reach connect(); validation and help happen
	// before any server dial, so they succeed even without an endpoint.
	for _, arguments := range [][]string{
		{"workspace", "create", "--help"},
		{"worktree", "create", "--help"},
		{"agent", "current", "--help"},
	} {
		if err := run(arguments); err != nil {
			t.Errorf("run(%v) = %v, want nil", arguments, err)
		}
	}
}

func TestTaskWorkspaceActionHelpDoesNotConnect(t *testing.T) {
	tests := []struct {
		name      string
		arguments []string
		usage     string
	}{
		{name: "list short help", arguments: []string{"list", "-h"}, usage: "warren task workspace list TASK_ID"},
		{name: "create long help", arguments: []string{"create", "--help"}, usage: "warren task workspace create TASK_ID PROJECT_ID"},
		{name: "attach short help", arguments: []string{"attach", "-h"}, usage: "warren task workspace attach TASK_ID WORKSPACE_ID"},
		{name: "detach h flag", arguments: []string{"detach", "--h"}, usage: "warren task workspace detach TASK_ID WORKSPACE_ID"},
		{
			name:      "help ignores extra positionals after strict validation",
			arguments: []string{"list", "task-1", "extra", "--help"},
			usage:     "warren task workspace list TASK_ID",
		},
	}
	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			requests := useTaskWorkspaceRequestCounter(t)
			output, err := captureStdout(t, func() error { return taskWorkspaceCommand(test.arguments) })
			if err != nil {
				t.Fatalf("taskWorkspaceCommand(%v) = %v, want help success", test.arguments, err)
			}
			if !strings.Contains(output, test.usage) {
				t.Fatalf("output = %q, want it to contain %q", output, test.usage)
			}
			if got := requests.Load(); got != 0 {
				t.Fatalf("daemon requests = %d, want 0", got)
			}
		})
	}
}

func TestTaskWorkspaceRejectsInvalidArgumentsBeforeConnect(t *testing.T) {
	tests := []struct {
		name      string
		arguments []string
		message   string
		usage     string
	}{
		{
			name:      "list extra positional",
			arguments: []string{"list", "task-1", "extra"},
			message:   "expected exactly 1 positional argument, got 2",
			usage:     "warren task workspace list TASK_ID",
		},
		{
			name:      "list unknown flag even with help",
			arguments: []string{"list", "task-1", "--unknown", "--help"},
			message:   `unknown flag "--unknown"`,
			usage:     "warren task workspace list TASK_ID",
		},
		{
			name:      "list unknown short flag",
			arguments: []string{"list", "task-1", "-v"},
			message:   `unknown flag "-v"`,
			usage:     "warren task workspace list TASK_ID",
		},
		{
			name:      "list value flag missing value",
			arguments: []string{"list", "task-1", "--limit"},
			message:   "--limit requires a value",
			usage:     "warren task workspace list TASK_ID",
		},
		{
			name:      "create extra positional with equals value",
			arguments: []string{"create", "task-1", "project-1", "extra", "--branch=feature/demo"},
			message:   "expected exactly 2 positional arguments, got 3",
			usage:     "warren task workspace create TASK_ID PROJECT_ID",
		},
		{
			name:      "create extra positional with hyphen-leading value",
			arguments: []string{"create", "task-1", "project-1", "extra", "--branch", "-feature/demo"},
			message:   "expected exactly 2 positional arguments, got 3",
			usage:     "warren task workspace create TASK_ID PROJECT_ID",
		},
		{
			name:      "create misspelled flag",
			arguments: []string{"create", "task-1", "project-1", "--branch", "feature/demo", "--pathh", "/tmp/demo"},
			message:   `unknown flag "--pathh"`,
			usage:     "warren task workspace create TASK_ID PROJECT_ID",
		},
		{
			name:      "create value flag missing value",
			arguments: []string{"create", "task-1", "project-1", "--branch"},
			message:   "--branch requires a value",
			usage:     "warren task workspace create TASK_ID PROJECT_ID",
		},
		{
			name:      "attach extra positional",
			arguments: []string{"attach", "task-1", "workspace-1", "extra"},
			message:   "expected exactly 2 positional arguments",
			usage:     "warren task workspace attach TASK_ID WORKSPACE_ID",
		},
		{
			name:      "attach unknown flag",
			arguments: []string{"attach", "task-1", "workspace-1", "--force"},
			message:   `unknown flag "--force"`,
			usage:     "warren task workspace attach TASK_ID WORKSPACE_ID",
		},
		{
			name:      "detach extra positional",
			arguments: []string{"detach", "task-1", "workspace-1", "extra"},
			message:   "expected exactly 2 positional arguments",
			usage:     "warren task workspace detach TASK_ID WORKSPACE_ID",
		},
		{
			name:      "detach unknown flag",
			arguments: []string{"detach", "task-1", "workspace-1", "--keep-worktree"},
			message:   `unknown flag "--keep-worktree"`,
			usage:     "warren task workspace detach TASK_ID WORKSPACE_ID",
		},
	}

	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			requests := useTaskWorkspaceRequestCounter(t)
			err := taskWorkspaceCommand(test.arguments)
			var usageErr *usageError
			if !errors.As(err, &usageErr) {
				t.Fatalf("error = %v, want *usageError", err)
			}
			if !strings.Contains(usageErr.message, test.message) {
				t.Fatalf("message = %q, want it to contain %q", usageErr.message, test.message)
			}
			if !strings.Contains(usageErr.text, test.usage) {
				t.Fatalf("usage = %q, want it to contain %q", usageErr.text, test.usage)
			}
			if got := requests.Load(); got != 0 {
				t.Fatalf("daemon requests = %d, want 0", got)
			}
		})
	}
}

func useTaskWorkspaceRequestCounter(t *testing.T) *atomic.Int64 {
	t.Helper()
	requests := &atomic.Int64{}
	server := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, _ *http.Request) {
		requests.Add(1)
		http.Error(writer, "unexpected daemon request", http.StatusServiceUnavailable)
	}))
	previousEndpointURL, previousEndpointToken := endpointURL, endpointToken
	endpointURL, endpointToken = server.URL, "test"
	t.Cleanup(func() {
		endpointURL, endpointToken = previousEndpointURL, previousEndpointToken
		server.Close()
	})
	return requests
}

func TestRunMissingArgumentsReturnUsageError(t *testing.T) {
	tests := []struct {
		arguments []string
		message   string
		usage     string
	}{
		{[]string{"workspace", "create"}, "missing PROJECT_ID --branch BRANCH or --path PATH", "warren workspace create PROJECT_ID"},
		{[]string{"worktree", "create"}, "missing PROJECT_ID --branch BRANCH or --path PATH", "warren worktree create PROJECT_ID"},
		{[]string{"worktree", "create", "PROJECT_ID"}, "missing --branch BRANCH", "warren worktree create PROJECT_ID"},
		{[]string{"workspace"}, "workspace command is required", "warren workspace list"},
		{[]string{"task", "create"}, "missing --name NAME", "warren task create --name NAME"},
		{[]string{"task", "attach", "task-1"}, "missing WORKSPACE_ID", "warren task attach TASK_ID WORKSPACE_ID"},
		{[]string{"task", "workspace"}, "task workspace command is required", "warren task workspace list TASK_ID"},
		{[]string{"task", "workspace", "list"}, "missing TASK_ID", "warren task workspace list TASK_ID"},
		{[]string{"task", "workspace", "attach", "task-1"}, "missing WORKSPACE_ID", "warren task workspace attach TASK_ID WORKSPACE_ID"},
		{[]string{"task", "workspace", "create", "task-1"}, "missing PROJECT_ID", "warren task workspace create TASK_ID PROJECT_ID"},
		{[]string{"task", "workspace", "create", "task-1", "project-1"}, "missing --branch BRANCH", "warren task workspace create TASK_ID PROJECT_ID"},
		{[]string{"session", "send"}, "missing SESSION_ID", "warren session send SESSION_ID"},
		{[]string{"endpoint", "add"}, "missing ENDPOINT_NAME", "warren endpoint add NAME"},
		{[]string{"ssh"}, "missing SSH_TARGET", "warren ssh TARGET"},
	}
	for _, test := range tests {
		err := run(test.arguments)
		var usageErr *usageError
		if !errors.As(err, &usageErr) {
			t.Errorf("run(%v) error = %v, want *usageError", test.arguments, err)
			continue
		}
		if usageErr.message != test.message {
			t.Errorf("run(%v) message = %q, want %q", test.arguments, usageErr.message, test.message)
		}
		if !contains(usageErr.text, test.usage) {
			t.Errorf("run(%v) usage = %q, want it to contain %q", test.arguments, usageErr.text, test.usage)
		}
	}
}

func TestSSHListReadsAnExplicitOpenSSHConfig(t *testing.T) {
	directory := t.TempDir()
	configPath := filepath.Join(directory, "config")
	if err := os.WriteFile(configPath, []byte("Host staging\n    HostName 192.0.2.10\n    User deploy\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	previousJSON := outputJSON
	outputJSON = true
	defer func() { outputJSON = previousJSON }()
	if err := run([]string{"ssh", "list", "--ssh-config", configPath}); err != nil {
		t.Fatalf("ssh list returned an error: %v", err)
	}
}

func TestSessionCreateRejectsAgentProviders(t *testing.T) {
	for _, provider := range []string{"codex", "claude"} {
		err := run([]string{"session", "create", "workspace-1", "--kind", provider})
		var usageErr *usageError
		if !errors.As(err, &usageErr) {
			t.Fatalf("session create %s error = %v, want usage error", provider, err)
		}
		if !strings.Contains(usageErr.message, "use agent create") {
			t.Fatalf("session create %s message = %q, want agent guidance", provider, usageErr.message)
		}
	}
}

func TestSessionAgentTurnFlagsRequireAgentCommands(t *testing.T) {
	for _, test := range []struct {
		args []string
		want string
	}{
		{args: []string{"session", "send", "session-1", "hello", "--wait"}, want: "use agent send"},
		{args: []string{"session", "read", "session-1", "--text-only"}, want: "use agent read"},
	} {
		err := run(test.args)
		var usageErr *usageError
		if !errors.As(err, &usageErr) || !strings.Contains(usageErr.message, test.want) {
			t.Fatalf("run(%v) = %v, want usage error containing %q", test.args, err, test.want)
		}
	}
}

func TestRunUnsupportedActionUsesAliasInError(t *testing.T) {
	err := run([]string{"worktree", "bogus"})
	var usageErr *usageError
	if !errors.As(err, &usageErr) {
		t.Fatalf("error = %v, want *usageError", err)
	}
	if usageErr.message != "unsupported command: worktree bogus" {
		t.Errorf("message = %q, want %q", usageErr.message, "unsupported command: worktree bogus")
	}
	if !contains(usageErr.text, "warren worktree list") {
		t.Errorf("usage should use the typed alias, got %q", usageErr.text)
	}
}

func TestRunSessionListAllEndedMutuallyExclusive(t *testing.T) {
	err := run([]string{"session", "list", "--all", "--ended"})
	var usageErr *usageError
	if !errors.As(err, &usageErr) {
		t.Fatalf("error = %v, want *usageError", err)
	}
	if usageErr.message != "--all and --ended are mutually exclusive" {
		t.Errorf("message = %q", usageErr.message)
	}
	if !contains(usageErr.text, "warren session list [--all | --ended]") {
		t.Errorf("usage should mention --all/--ended, got %q", usageErr.text)
	}
}

func TestRunUnknownCommandReturnsUsageError(t *testing.T) {
	err := run([]string{"nope"})
	var usageErr *usageError
	if !errors.As(err, &usageErr) {
		t.Fatalf("error = %v, want *usageError", err)
	}
	if usageErr.message != "unknown command \"nope\"; run 'warren help'" {
		t.Errorf("message = %q", usageErr.message)
	}
}

func contains(text, substring string) bool {
	return strings.Contains(text, substring)
}

func TestDisplayTruncatedAndPath(t *testing.T) {
	if got := displayTruncated("short", 10); got != "short" {
		t.Errorf("displayTruncated short = %q, want short", got)
	}
	if got := displayTruncated("this is a very long string", 12); got != "this is a..." {
		t.Errorf("displayTruncated long = %q, want 'this is a...'", got)
	}
	if got := displayTruncated("", 10); got != "-" {
		t.Errorf("displayTruncated empty = %q, want -", got)
	}
	if got := displayTruncatedPath("/home/user/workspace/repo/.warren/worktree/feature-xyz", 25); got != "...n/worktree/feature-xyz" {
		t.Errorf("displayTruncatedPath = %q, want '...n/worktree/feature-xyz'", got)
	}
	if got := cleanTableCell("hello\nworld\t!"); got != "hello world !" {
		t.Errorf("cleanTableCell = %q, want 'hello world !'", got)
	}
}

func TestFilterSessionRows(t *testing.T) {
	rows := []SessionRow{
		{
			Session:       api.Session{ID: "sess-1", WorkspaceID: "ws-1", Kind: "shell", Lifecycle: "running", Title: "zsh", Command: "/bin/zsh", Pinned: true},
			WorkspaceName: "feature-1",
			ProjectID:     "proj-1",
			ProjectName:   "my-repo",
			Branch:        "feat/login",
		},
		{
			Session:       api.Session{ID: "sess-2", WorkspaceID: "ws-2", Kind: "codex", Lifecycle: "running", Title: "Codex Agent", Command: "codex run", AgentStatus: &api.AgentStatus{Activity: api.AgentActivityBlocked}},
			WorkspaceName: "feature-2",
			ProjectID:     "proj-1",
			ProjectName:   "my-repo",
			Branch:        "feat/auth",
		},
		{
			Session:       api.Session{ID: "sess-3", WorkspaceID: "ws-3", Kind: "shell", Lifecycle: "ended", Title: "Bash", Command: "/bin/bash"},
			WorkspaceName: "server-logs",
		},
	}

	// Default: running only
	got, err := filterSessionRows(rows, map[string]any{}, "")
	if err != nil || len(got) != 2 {
		t.Fatalf("filterSessionRows default got %d rows (err: %v), want 2", len(got), err)
	}

	// Status ended
	got, err = filterSessionRows(rows, map[string]any{"status": "ended"}, "")
	if err != nil || len(got) != 1 || got[0].ID != "sess-3" {
		t.Fatalf("filterSessionRows status ended got %v, want sess-3", got)
	}

	// Status running
	got, err = filterSessionRows(rows, map[string]any{"status": "running"}, "")
	if err != nil || len(got) != 2 {
		t.Fatalf("filterSessionRows status running got %d rows, want 2", len(got))
	}

	// Filter by workspace
	got, err = filterSessionRows(rows, map[string]any{"workspace": "ws-1"}, "")
	if err != nil || len(got) != 1 || got[0].ID != "sess-1" {
		t.Fatalf("filterSessionRows workspace ws-1 got %v, want sess-1", got)
	}
	got, err = filterSessionRows(rows, map[string]any{"workspace": "feature-2"}, "")
	if err != nil || len(got) != 1 || got[0].ID != "sess-2" {
		t.Fatalf("filterSessionRows workspace feature-2 got %v, want sess-2", got)
	}

	// Filter by project
	got, err = filterSessionRows(rows, map[string]any{"project": "proj-1"}, "")
	if err != nil || len(got) != 2 {
		t.Fatalf("filterSessionRows project proj-1 got %d rows, want 2", len(got))
	}

	got, err = filterSessionRows(rows, map[string]any{"workspace": "server-logs", "all": true}, "")
	if err != nil || len(got) != 1 || got[0].ID != "sess-3" {
		t.Fatalf("filterSessionRows workspace server-logs got %v, want sess-3", got)
	}

	// Filter by kind
	got, err = filterSessionRows(rows, map[string]any{"kind": "codex"}, "")
	if err != nil || len(got) != 1 || got[0].ID != "sess-2" {
		t.Fatalf("filterSessionRows kind codex got %v, want sess-2", got)
	}

	// Filter by activity
	got, err = filterSessionRows(rows, map[string]any{"activity": "attention"}, "")
	if err != nil || len(got) != 1 || got[0].ID != "sess-2" {
		t.Fatalf("filterSessionRows activity attention got %v, want sess-2", got)
	}

	// Filter by pinned
	got, err = filterSessionRows(rows, map[string]any{"pinned": true}, "")
	if err != nil || len(got) != 1 || got[0].ID != "sess-1" {
		t.Fatalf("filterSessionRows pinned true got %v, want sess-1", got)
	}

	// Filter by search
	got, err = filterSessionRows(rows, map[string]any{"search": "login"}, "")
	if err != nil || len(got) != 1 || got[0].ID != "sess-1" {
		t.Fatalf("filterSessionRows search login got %v, want sess-1", got)
	}

	// Filter by current
	got, err = filterSessionRows(rows, map[string]any{"current": true}, "sess-1")
	if err != nil || len(got) != 1 || got[0].ID != "sess-1" {
		t.Fatalf("filterSessionRows current sess-1 got %v, want sess-1", got)
	}

	// Invalid status
	if _, err := filterSessionRows(rows, map[string]any{"status": "invalid"}, ""); err == nil {
		t.Fatal("filterSessionRows with invalid status should return error")
	}
}

func TestFilterWorkspaceRows(t *testing.T) {
	rows := []WorkspaceRow{
		{
			Workspace:   api.Workspace{ID: "ws-1", ProjectID: "proj-1", TaskID: "task-1", Name: "main-ws", Branch: "main", MergeState: api.MergeStateMerged, Path: "/repo/main"},
			ProjectName: "core-repo",
			TaskName:    "Setup CI",
			Sessions:    2,
		},
		{
			Workspace:   api.Workspace{ID: "ws-2", ProjectID: "proj-1", TaskID: "", Name: "feat-auth", Branch: "feature/auth", MergeState: "", Path: "/repo/feat-auth", Pinned: true},
			ProjectName: "core-repo",
			Sessions:    0,
		},
		{
			Workspace:   api.Workspace{ID: "ws-3", ProjectID: "proj-2", TaskID: "task-2", Name: "bug-fix", Branch: "fix/123", MergeState: "", Path: "/other/bug-fix"},
			ProjectName: "web-ui",
			TaskName:    "Fix Layout",
			Sessions:    1,
		},
	}

	// Filter by project
	got, err := filterWorkspaceRows(rows, map[string]any{"project": "proj-1"})
	if err != nil || len(got) != 2 {
		t.Fatalf("filterWorkspaceRows project proj-1 got %d rows, want 2", len(got))
	}
	got, err = filterWorkspaceRows(rows, map[string]any{"project": "web-ui"})
	if err != nil || len(got) != 1 || got[0].ID != "ws-3" {
		t.Fatalf("filterWorkspaceRows project web-ui got %v, want ws-3", got)
	}

	// Filter by task
	got, err = filterWorkspaceRows(rows, map[string]any{"task": "task-1"})
	if err != nil || len(got) != 1 || got[0].ID != "ws-1" {
		t.Fatalf("filterWorkspaceRows task task-1 got %v, want ws-1", got)
	}

	// Filter unattached
	got, err = filterWorkspaceRows(rows, map[string]any{"unattached": true})
	if err != nil || len(got) != 1 || got[0].ID != "ws-2" {
		t.Fatalf("filterWorkspaceRows unattached got %v, want ws-2", got)
	}

	// Filter merged
	got, err = filterWorkspaceRows(rows, map[string]any{"merged": true})
	if err != nil || len(got) != 1 || got[0].ID != "ws-1" {
		t.Fatalf("filterWorkspaceRows merged got %v, want ws-1", got)
	}

	// Filter unmerged
	got, err = filterWorkspaceRows(rows, map[string]any{"unmerged": true})
	if err != nil || len(got) != 2 {
		t.Fatalf("filterWorkspaceRows unmerged got %d rows, want 2", len(got))
	}

	// Filter branch
	got, err = filterWorkspaceRows(rows, map[string]any{"branch": "feature/auth"})
	if err != nil || len(got) != 1 || got[0].ID != "ws-2" {
		t.Fatalf("filterWorkspaceRows branch got %v, want ws-2", got)
	}

	// Filter has-sessions
	got, err = filterWorkspaceRows(rows, map[string]any{"has-sessions": true})
	if err != nil || len(got) != 2 {
		t.Fatalf("filterWorkspaceRows has-sessions got %d rows, want 2", len(got))
	}

	// Filter pinned
	got, err = filterWorkspaceRows(rows, map[string]any{"pinned": true})
	if err != nil || len(got) != 1 || got[0].ID != "ws-2" {
		t.Fatalf("filterWorkspaceRows pinned got %v, want ws-2", got)
	}

	// Filter search
	got, err = filterWorkspaceRows(rows, map[string]any{"search": "Layout"})
	if err != nil || len(got) != 1 || got[0].ID != "ws-3" {
		t.Fatalf("filterWorkspaceRows search Layout got %v, want ws-3", got)
	}

	// Merged and unmerged mutually exclusive
	if _, err := filterWorkspaceRows(rows, map[string]any{"merged": true, "unmerged": true}); err == nil {
		t.Fatal("expected error for merged and unmerged together")
	}
}

func TestFilterTaskRows(t *testing.T) {
	rows := []TaskRow{
		{
			Task:       api.Task{ID: "task-1", Name: "Implement feature", Source: "linear", ExternalID: "ENG-101", URL: "https://linear.app/issue/1", Pinned: true},
			Workspaces: 2,
		},
		{
			Task:       api.Task{ID: "task-2", Name: "Fix crash", Source: "github", ExternalID: "gh-404"},
			Workspaces: 0,
		},
	}

	// Filter source
	got, err := filterTaskRows(rows, map[string]any{"source": "linear"})
	if err != nil || len(got) != 1 || got[0].ID != "task-1" {
		t.Fatalf("filterTaskRows source linear got %v, want task-1", got)
	}

	// Filter has-workspaces
	got, err = filterTaskRows(rows, map[string]any{"has-workspaces": true})
	if err != nil || len(got) != 1 || got[0].ID != "task-1" {
		t.Fatalf("filterTaskRows has-workspaces got %v, want task-1", got)
	}

	// Filter unattached
	got, err = filterTaskRows(rows, map[string]any{"unattached": true})
	if err != nil || len(got) != 1 || got[0].ID != "task-2" {
		t.Fatalf("filterTaskRows unattached got %v, want task-2", got)
	}

	// Filter search
	got, err = filterTaskRows(rows, map[string]any{"search": "ENG-101"})
	if err != nil || len(got) != 1 || got[0].ID != "task-1" {
		t.Fatalf("filterTaskRows search ENG-101 got %v, want task-1", got)
	}
}

func TestListCommandsPositionalValidation(t *testing.T) {
	// Session list rejects >1 positional
	err := run([]string{"session", "list", "ws-1", "ws-2"})
	var usageErr *usageError
	if !errors.As(err, &usageErr) || !strings.Contains(usageErr.message, "at most one workspace ID") {
		t.Errorf("session list multiple positionals error = %v", err)
	}

	// Workspace list rejects >1 positional
	err = run([]string{"workspace", "list", "proj-1", "proj-2"})
	if !errors.As(err, &usageErr) || !strings.Contains(usageErr.message, "at most one project ID") {
		t.Errorf("workspace list multiple positionals error = %v", err)
	}

	// Task list rejects any positional
	err = run([]string{"task", "list", "extra"})
	if !errors.As(err, &usageErr) || !strings.Contains(usageErr.message, "does not accept positional arguments") {
		t.Errorf("task list positional error = %v", err)
	}
}

func TestQuietOutput(t *testing.T) {
	previousQuiet := outputQuiet
	outputQuiet = true
	defer func() { outputQuiet = previousQuiet }()

	reader, writer, _ := os.Pipe()
	oldStdout := os.Stdout
	os.Stdout = writer

	err := printValue([]SessionRow{
		{Session: api.Session{ID: "sess-abc"}},
		{Session: api.Session{ID: "sess-def"}},
	})
	writer.Close()
	os.Stdout = oldStdout

	out, _ := io.ReadAll(reader)
	if err != nil {
		t.Fatalf("printValue quiet error = %v", err)
	}
	if string(out) != "sess-abc\nsess-def\n" {
		t.Fatalf("printValue quiet out = %q, want sess-abc\\nsess-def\\n", string(out))
	}
}

func TestDefaultUsageTextDescribesFilteringAndBestPractices(t *testing.T) {
	text := usageText()
	required := []string{
		"List filtering & display:",
		"Best practices:",
		"--search TEXT",
		"-q, --quiet",
		"warren session list --current",
	}
	for _, req := range required {
		if !strings.Contains(text, req) {
			t.Errorf("usageText() missing %q", req)
		}
	}
}

func TestSessionForegroundCommandPrefersRuntimeCommandLine(t *testing.T) {
	if got := sessionForegroundCommand(api.Session{Process: "sleep", CommandLine: "sleep 30"}); got != "sleep 30" {
		t.Fatalf("sessionForegroundCommand = %q, want the command line", got)
	}
	if got := sessionForegroundCommand(api.Session{Process: "sleep"}); got != "sleep" {
		t.Fatalf("sessionForegroundCommand = %q, want the process name", got)
	}
	if got := sessionForegroundCommand(api.Session{}); got != "" {
		t.Fatalf("sessionForegroundCommand = %q, want empty", got)
	}
}

func TestFilterPaneGroupRowsScopesByOwner(t *testing.T) {
	groups := []api.PaneGroup{
		{ID: "group-a", WorkspaceID: "workspace-1", Name: "left"},
		{ID: "group-b", WorkspaceID: "workspace-2", Name: "right"},
	}
	byWorkspace, err := filterPaneGroupRows(groups, map[string]any{"workspace": "workspace-2"})
	if err != nil {
		t.Fatal(err)
	}
	if len(byWorkspace) != 1 || byWorkspace[0].ID != "group-b" {
		t.Fatalf("workspace filter = %#v", byWorkspace)
	}
	bySearch, err := filterPaneGroupRows(groups, map[string]any{"search": "RIGH"})
	if err != nil {
		t.Fatal(err)
	}
	if len(bySearch) != 1 || bySearch[0].ID != "group-b" {
		t.Fatalf("search filter = %#v", bySearch)
	}
}

func TestPaneGroupContainingFindsByPaneAndSession(t *testing.T) {
	state := api.State{PaneGroups: []api.PaneGroup{{
		ID: "group-a", WorkspaceID: "workspace-1",
		Tree: api.PaneNode{
			Axis: pane.AxisHorizontal, Ratio: 0.5,
			First:  &api.PaneNode{PaneID: "pane-1", SessionID: "session-1"},
			Second: &api.PaneNode{PaneID: "pane-2", SessionID: "session-2"},
		},
	}}}
	if group, ok := paneGroupContaining(state, "pane-2", ""); !ok || group.ID != "group-a" {
		t.Fatalf("pane lookup = %#v, %t", group, ok)
	}
	if group, ok := paneGroupContaining(state, "", "session-1"); !ok || group.ID != "group-a" {
		t.Fatalf("session lookup = %#v, %t", group, ok)
	}
	if _, ok := paneGroupContaining(state, "pane-9", ""); ok {
		t.Fatal("an unknown pane must not resolve")
	}
}

// paneSplit reads the arrangement from the roster and writes one replacement
// tree under the revision it observed: the read-compute-write is the
// compare-and-swap, so a concurrent edit fails instead of being overwritten.
func TestPaneSplitSendsOneGuardedTreeUpdate(t *testing.T) {
	upgrader := websocket.Upgrader{}
	requests := make(chan map[string]any, 8)
	server := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
		connection, err := upgrader.Upgrade(writer, request, nil)
		if err != nil {
			return
		}
		defer connection.Close()
		var auth map[string]any
		if connection.ReadJSON(&auth) != nil {
			return
		}
		if err := connection.WriteJSON(map[string]any{
			"t": "welcome", "version": api.Version,
			"host": map[string]any{"id": "test-host"}, "accessScopeId": "test-scope",
		}); err != nil {
			return
		}
		for {
			var envelope map[string]any
			if connection.ReadJSON(&envelope) != nil {
				return
			}
			method, _ := envelope["method"].(string)
			id, _ := envelope["id"].(string)
			requests <- envelope
			switch method {
			case "roster":
				_ = connection.WriteJSON(map[string]any{
					"t": "response", "id": id, "ok": true,
					"result": api.State{
						PaneGroups: []api.PaneGroup{{
							ID: "group-a", WorkspaceID: "workspace-1",
							Name: "left", Revision: 4,
							Tree: api.PaneNode{PaneID: "pane-1", SessionID: "session-1"},
						}},
					},
				})
			case "pane-group.update":
				_ = connection.WriteJSON(map[string]any{
					"t": "response", "id": id, "ok": true,
					"result": api.PaneGroup{ID: "group-a", WorkspaceID: "workspace-1", Revision: 5},
				})
			default:
				_ = connection.WriteJSON(map[string]any{"t": "response", "id": id, "ok": false, "error": "unsupported"})
			}
		}
	}))
	defer server.Close()

	path := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(path, config.Config{
		Current:   "test",
		Endpoints: map[string]config.Endpoint{"test": {Name: "test", URL: server.URL, Token: "token", Type: "daemon"}},
	}); err != nil {
		t.Fatal(err)
	}
	// The endpoint travels as a flag: run() re-parses the global flags, so
	// mutating the package variables before the call would be overwritten and
	// the command would fall back to the local daemon.
	if err := run([]string{
		"--config", path, "--endpoint", "test", "--json",
		"pane", "split", "--pane", "pane-1", "--session", "session-2", "--axis", "vertical",
	}); err != nil {
		t.Fatalf("pane split: %v", err)
	}
	close(requests)
	var update map[string]any
	for envelope := range requests {
		if envelope["method"] == "pane-group.update" {
			update = envelope
		}
	}
	if update == nil {
		t.Fatal("no pane-group.update was sent")
	}
	params, _ := update["params"].(map[string]any)
	if params["id"] != "group-a" {
		t.Fatalf("update id = %#v", params["id"])
	}
	if params["expectedRevision"] != float64(4) {
		t.Fatalf("expectedRevision = %#v, want the revision read from the roster", params["expectedRevision"])
	}
	tree, _ := params["tree"].(map[string]any)
	if tree["axis"] != "vertical" {
		t.Fatalf("tree axis = %#v", tree["axis"])
	}
	first, _ := tree["first"].(map[string]any)
	second, _ := tree["second"].(map[string]any)
	if first["paneId"] != "pane-1" || first["sessionId"] != "session-1" {
		t.Fatalf("the existing pane was not preserved: %#v", first)
	}
	if second["sessionId"] != "session-2" || second["paneId"] != nil {
		t.Fatalf("the new pane must arrive without an id for the Host to assign: %#v", second)
	}
}

// A relative path typed at the client must be resolved against the client's
// working directory. The Host resolves relative paths against its own working
// directory, which is unrelated to the directory the user typed the command in.
func TestProjectAddResolvesRelativePathAtClient(t *testing.T) {
	upgrader := websocket.Upgrader{}
	requests := make(chan map[string]any, 8)
	server := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
		connection, err := upgrader.Upgrade(writer, request, nil)
		if err != nil {
			return
		}
		defer connection.Close()
		var auth map[string]any
		if connection.ReadJSON(&auth) != nil {
			return
		}
		if err := connection.WriteJSON(map[string]any{
			"t": "welcome", "version": api.Version,
			"host": map[string]any{"id": "test-host"}, "accessScopeId": "test-scope",
		}); err != nil {
			return
		}
		for {
			var envelope map[string]any
			if connection.ReadJSON(&envelope) != nil {
				return
			}
			requests <- envelope
			method, _ := envelope["method"].(string)
			id, _ := envelope["id"].(string)
			switch method {
			case "project.add":
				_ = connection.WriteJSON(map[string]any{
					"t": "response", "id": id, "ok": true,
					"result": api.Project{ID: "project-1"},
				})
			default:
				_ = connection.WriteJSON(map[string]any{"t": "response", "id": id, "ok": false, "error": "unsupported"})
			}
		}
	}))
	defer server.Close()

	path := filepath.Join(t.TempDir(), "config.json")
	if err := config.Save(path, config.Config{
		Current:   "test",
		Endpoints: map[string]config.Endpoint{"test": {Name: "test", URL: server.URL, Token: "token", Type: "daemon"}},
	}); err != nil {
		t.Fatal(err)
	}
	repository := filepath.Join(t.TempDir(), "repository")
	nested := filepath.Join(repository, "nested")
	if err := os.MkdirAll(nested, 0o755); err != nil {
		t.Fatal(err)
	}
	t.Chdir(nested)

	if _, err := captureStdout(t, func() error {
		return run([]string{"--config", path, "--endpoint", "test", "--json", "project", "add", ".."})
	}); err != nil {
		t.Fatalf("project add: %v", err)
	}
	close(requests)
	var add map[string]any
	for envelope := range requests {
		if envelope["method"] == "project.add" {
			add = envelope
		}
	}
	if add == nil {
		t.Fatal("no project.add was sent")
	}
	params, _ := add["params"].(map[string]any)
	if params["path"] != repository {
		t.Fatalf("project path = %#v, want the client-resolved %q", params["path"], repository)
	}
}

func TestAbsoluteProjectPathExpandsHomeAndCleans(t *testing.T) {
	home, err := os.UserHomeDir()
	if err != nil {
		t.Fatal(err)
	}
	working, err := os.Getwd()
	if err != nil {
		t.Fatal(err)
	}
	tests := []struct {
		name string
		path string
		want string
	}{
		{name: "dot", path: ".", want: working},
		{name: "parent", path: "../repo", want: filepath.Join(filepath.Dir(working), "repo")},
		{name: "home", path: "~/repo", want: filepath.Join(home, "repo")},
		{name: "home alone", path: "~", want: home},
		{name: "absolute stays", path: "/srv/repo", want: "/srv/repo"},
		{name: "empty stays empty", path: "", want: ""},
	}
	for _, test := range tests {
		got, err := absoluteProjectPath(test.path)
		if err != nil {
			t.Fatalf("%s: %v", test.name, err)
		}
		if got != test.want {
			t.Fatalf("%s: %q resolved to %q, want %q", test.name, test.path, got, test.want)
		}
	}
}
