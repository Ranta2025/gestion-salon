package whatsapp

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"testing"
	"time"

	"go.mau.fi/whatsmeow"
	"go.mau.fi/whatsmeow/types"
	"go.mau.fi/whatsmeow/types/events"
)

func open(t *testing.T) *Client {
	t.Helper()
	c, err := Open(filepath.Join(t.TempDir(), "session.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { c.Disconnect(); c.db.Close() })
	return c
}

func TestANewSessionIsNotLinked(t *testing.T) {
	c := open(t)
	if c.Linked() || c.Phone() != "" {
		t.Fatal("a new session must not be linked")
	}
	if err := c.Connect(); err == nil || err.Error() != ErrNotLinked {
		t.Fatalf("Connect: %v", err)
	}
	if err := c.Send("5350000000", "hola", c.NewMessageID()); err == nil || err.Error() != ErrOffline {
		t.Fatalf("Send: %v", err)
	}
	if err := c.Unlink(); err != nil {
		t.Fatalf("Unlink: %v", err)
	}
}

func TestSentTextsAnswerRetries(t *testing.T) {
	c := open(t)
	if _, err := c.db.Exec(`INSERT INTO salon_sent VALUES('A', 'hola', ?)`, time.Now().Unix()); err != nil {
		t.Fatal(err)
	}
	if got := c.sentMessage(types.EmptyJID, types.EmptyJID, "A"); got.GetConversation() != "hola" {
		t.Fatalf("got %v", got)
	}
	if c.sentMessage(types.EmptyJID, types.EmptyJID, "B") != nil {
		t.Fatal("an unknown id has no message")
	}
}

func TestALostAccountLeavesNoTexts(t *testing.T) {
	c := open(t)
	if _, err := c.db.Exec(`INSERT INTO salon_sent VALUES('A', 'Hola', 0)`); err != nil {
		t.Fatal(err)
	}
	c.reload(c.wa)
	if c.sentMessage(types.EmptyJID, types.EmptyJID, "A") != nil {
		t.Fatal("the text is still there")
	}
}

func TestTheFirstOutcomeOfAConnectionWins(t *testing.T) {
	c := open(t)
	for event, want := range map[any]string{
		&events.TemporaryBan{}:   ErrBanned,
		&events.ClientOutdated{}: ErrOutdated,
		&events.ConnectFailure{Reason: events.ConnectFailureServiceUnavailable}: ErrOffline,
		&events.ConnectFailure{Reason: events.ConnectFailureBadUserAgent}:       ErrRejected,
	} {
		c.ready = make(chan error, 1)
		c.handle(c.wa, c.ready, event)
		c.handle(c.wa, c.ready, &events.Connected{})
		if err := <-c.ready; err == nil || err.Error() != want {
			t.Errorf("%T: got %v, want %s", event, err, want)
		}
	}
}

func TestLateEventsStayInTheirOwnAttempt(t *testing.T) {
	c := open(t)
	attempt := func() (*whatsmeow.Client, chan error) {
		if err := c.load(context.Background(), make(chan error, 1)); err != nil {
			t.Fatal(err)
		}
		return c.wa, c.ready
	}
	old, first := attempt()
	current, second := attempt()
	old.DangerousInternals().DispatchEvent(&events.ClientOutdated{})
	current.DangerousInternals().DispatchEvent(&events.Connected{})
	if err := <-second; err != nil {
		t.Errorf("the new attempt got %v from the previous one", err)
	}
	if err := <-first; err == nil || err.Error() != ErrOutdated {
		t.Errorf("the previous attempt got %v", err)
	}
}

func TestRequestErrorsAreClassified(t *testing.T) {
	for err, want := range map[error]string{
		whatsmeow.ErrNotLoggedIn:                               ErrNotLinked,
		fmt.Errorf("%w 463", whatsmeow.ErrServerReturnedError): ErrRejected,
		whatsmeow.ErrIQRateOverLimit:                           ErrRejected,
		errors.New("websocket closed"):                         ErrOffline,
	} {
		if got := classify(err); got.Error() != want {
			t.Errorf("%v: got %v, want %s", err, got, want)
		}
	}
	if classify(nil) != nil {
		t.Error("nil must stay nil")
	}
}

// Talks to the real server, without any account: WHATSAPP_ONLINE=1 go test.
func TestTheServerOffersToLink(t *testing.T) {
	if os.Getenv("WHATSAPP_ONLINE") == "" {
		t.Skip("needs a connection")
	}
	c := open(t)
	qr, err := c.wa.GetQRChannel(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	if err := c.wa.Connect(); err != nil {
		t.Fatal(err)
	}
	select {
	case item := <-qr:
		if item.Event != whatsmeow.QRChannelEventCode {
			t.Fatalf("got %s", item.Event)
		}
	case <-time.After(30 * time.Second):
		t.Fatal("no answer")
	}
}
