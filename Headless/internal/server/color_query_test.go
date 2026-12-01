package server

import (
	"context"
	"testing"

	"github.com/abcdlsj/ghostline"
	"github.com/abcdlsj/warren/Headless/internal/output"
)

func TestWarrenColorQuery(t *testing.T) {
	tests := []struct {
		name string
		kind ghostline.ColorQueryKind
		want string
	}{
		{name: "foreground", kind: ghostline.ColorQueryForeground, want: warrenTerminalForeground},
		{name: "background", kind: ghostline.ColorQueryBackground, want: warrenTerminalBackground},
	}
	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			got, ok := WarrenColorQuery(test.kind)
			if !ok || got != test.want {
				t.Fatalf("WarrenColorQuery(%d) = %q, %t; want %q, true", test.kind, got, ok, test.want)
			}
		})
	}
	if got, ok := WarrenColorQuery(0); ok || got != "" {
		t.Fatalf("WarrenColorQuery(0) = %q, %t; want empty, false", got, ok)
	}
}

func TestServiceQueryResponderUsesColorQuery(t *testing.T) {
	service := &Service{
		ColorQuery: func(kind ghostline.ColorQueryKind) (string, bool) {
			if kind == ghostline.ColorQueryBackground {
				return "#151110", true
			}
			return "", false
		},
	}
	responder := service.newQueryResponder()
	replies := responder.Feed([]byte("\x1b]11;?\x1b\\"))
	if len(replies) != 1 || string(replies[0]) != "\x1b]11;rgb:1515/1111/1010\x1b\\" {
		t.Fatalf("service responder replies = %q; want Warren background reply", replies)
	}
}

func TestServiceDoesNotAnswerColorQueryWhenSessionFocused(t *testing.T) {
	runtime := &memoryRuntime{sessions: map[string][]byte{"runtime": nil}}
	peer := &wsPeer{outbound: make(chan outboundMessage, 1), closed: make(chan struct{})}
	service := &Service{
		Runtime: runtime,
		ColorQuery: func(kind ghostline.ColorQueryKind) (string, bool) {
			if kind == ghostline.ColorQueryBackground {
				return "#151110", true
			}
			return "", false
		},
		outputs: map[string]*outputSession{
			"session": {
				sessionID:   "session",
				runtimeName: "runtime",
				ring:        output.NewRing(0, 1, 1024, 0),
				responder:   nil,
			},
		},
		peers: map[string]map[*wsPeer]struct{}{
			"session": {peer: {}},
		},
		focusedPeers: map[string]*wsPeer{
			"session": peer,
		},
	}
	service.outputs["session"].responder = service.newQueryResponder()

	service.recordOutput("session", []byte("\x1b]11;?\x1b\\\x1b[?2026$p"))

	got, err := runtime.Capture(context.Background(), "runtime")
	if err != nil {
		t.Fatal(err)
	}
	if len(got) != 0 {
		t.Fatalf("focused session runtime input = %q; want no server reply", got)
	}
}

func TestServiceAnswersQueriesWhenOnlyPassivePeerAttached(t *testing.T) {
	runtime := &memoryRuntime{sessions: map[string][]byte{"runtime": nil}}
	passivePeer := &wsPeer{outbound: make(chan outboundMessage, 1), closed: make(chan struct{})}
	service := &Service{
		Runtime: runtime,
		ColorQuery: func(kind ghostline.ColorQueryKind) (string, bool) {
			if kind == ghostline.ColorQueryBackground {
				return "#151110", true
			}
			return "", false
		},
		outputs: map[string]*outputSession{
			"session": {
				sessionID:   "session",
				runtimeName: "runtime",
				ring:        output.NewRing(0, 1, 1024, 0),
			},
		},
		peers: map[string]map[*wsPeer]struct{}{
			"session": {passivePeer: {}},
		},
		focusedPeers: map[string]*wsPeer{},
	}
	service.outputs["session"].responder = service.newQueryResponder()

	service.recordOutput("session", []byte("\x1b]11;?\x1b\\\x1b[?2026$p\x1b[?2027$p"))

	got, err := runtime.Capture(context.Background(), "runtime")
	if err != nil {
		t.Fatal(err)
	}
	want := "\x1b]11;rgb:1515/1111/1010\x1b\\\x1b[?2026;2$y\x1b[?2027;2$y"
	if string(got) != want {
		t.Fatalf("passive-attached session query reply = %q; want %q", got, want)
	}
}

func TestServiceAnswersDECRQMInSubscribeCatchUpGap(t *testing.T) {
	runtime := &memoryRuntime{sessions: map[string][]byte{"runtime": nil}}
	subscribingPeer := &wsPeer{outbound: make(chan outboundMessage, 1), closed: make(chan struct{})}
	service := &Service{
		Runtime: runtime,
		outputs: map[string]*outputSession{
			"session": {
				sessionID:   "session",
				runtimeName: "runtime",
				ring:        output.NewRing(0, 1, 1024, 0),
			},
		},
		peers: map[string]map[*wsPeer]struct{}{
			"session": {subscribingPeer: {}},
		},
		focusedPeers: map[string]*wsPeer{
			"session": subscribingPeer,
		},
	}
	service.outputs["session"].responder = service.newQueryResponder()

	// Catch-up bytes are folded into the subscribing peer's atomic snapshot and
	// are not streamed to it as raw output, so the Host must answer queries in
	// that gap even when the subscribing peer just claimed focus.
	service.recordOutputWithCursorMode("session", []byte("\x1b[?2026$p"), nil, false, subscribingPeer)

	got, err := runtime.Capture(context.Background(), "runtime")
	if err != nil {
		t.Fatal(err)
	}
	want := "\x1b[?2026;2$y"
	if string(got) != want {
		t.Fatalf("subscribe catch-up DECRQM reply = %q; want %q", got, want)
	}

	// When a different peer already held focus and received the raw stream,
	// another peer's catch-up must not send a duplicate reply.
	otherPeer := &wsPeer{outbound: make(chan outboundMessage, 1), closed: make(chan struct{})}
	service.peers["session"][otherPeer] = struct{}{}
	service.focusedPeers["session"] = otherPeer
	service.recordOutputWithCursorMode("session", []byte("\x1b[?2026$p"), nil, false, subscribingPeer)

	gotAfter, err := runtime.Capture(context.Background(), "runtime")
	if err != nil {
		t.Fatal(err)
	}
	if string(gotAfter) != want {
		t.Fatalf("catch-up with other focused peer produced duplicate reply: %q; want %q", gotAfter, want)
	}
}

func TestServiceAnswersSyncOutputDECRQMAsResetWhenDetached(t *testing.T) {
	runtime := &memoryRuntime{sessions: map[string][]byte{"runtime": nil}}
	service := &Service{
		Runtime: runtime,
		outputs: map[string]*outputSession{
			"session": {
				sessionID:   "session",
				runtimeName: "runtime",
				ring:        output.NewRing(0, 1, 1024, 0),
			},
		},
		peers: map[string]map[*wsPeer]struct{}{},
	}
	service.outputs["session"].responder = service.newQueryResponder()

	service.recordOutput("session", []byte("\x1b[?2026$p\x1b[?2027$p"))

	got, err := runtime.Capture(context.Background(), "runtime")
	if err != nil {
		t.Fatal(err)
	}
	want := "\x1b[?2026;2$y\x1b[?2027;2$y"
	if string(got) != want {
		t.Fatalf("detached session DECRQM reply = %q; want %q", got, want)
	}
}
