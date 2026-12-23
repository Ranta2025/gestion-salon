// Package whatsapp links the phone to a WhatsApp account as one more device
// (like WhatsApp Web) and sends text messages from it. It is compiled for
// Android by build.sh; WhatsAppSession.kt is its only caller.
//
// Errors carry a stable code as their text (see the Err constants), because
// gomobile only passes the message on to Kotlin.
package whatsapp

import (
	"context"
	"database/sql"
	"errors"
	"net/http"
	"sync"
	"time"

	_ "github.com/mattn/go-sqlite3" // Driver of the session database.
	"go.mau.fi/whatsmeow"
	"go.mau.fi/whatsmeow/proto/waCompanionReg"
	"go.mau.fi/whatsmeow/proto/waE2E"
	"go.mau.fi/whatsmeow/store"
	"go.mau.fi/whatsmeow/store/sqlstore"
	"go.mau.fi/whatsmeow/types"
	"go.mau.fi/whatsmeow/types/events"
	waLog "go.mau.fi/whatsmeow/util/log"
	"google.golang.org/protobuf/proto"
)

// Codes of the errors that reach the app.
const (
	ErrOffline    = "offline"     // No connection, or it was lost: try later.
	ErrNotLinked  = "not_linked"  // The account has to be linked (again).
	ErrNoWhatsApp = "no_whatsapp" // The number has no WhatsApp account.
	ErrBanned     = "banned"      // WhatsApp restricted the account.
	ErrOutdated   = "outdated"    // WhatsApp no longer accepts this version.
	ErrRejected   = "rejected"    // Any other refusal of the server.
)

// How long sent texts are kept, to answer phones that could not decrypt one.
const keepSent = 14 * 24 * time.Hour

// Client is one linked account, stored in a single database file.
type Client struct {
	db     *sql.DB
	device *sqlstore.Container

	mu    sync.Mutex
	wa    *whatsmeow.Client
	ready chan error // Outcome of the connection in progress.
}

// Open loads the session of the database at path, creating it if needed.
func Open(path string) (*Client, error) {
	db, err := sql.Open("sqlite3", "file:"+path+"?_foreign_keys=on&_busy_timeout=5000")
	if err != nil {
		return nil, err
	}
	db.SetMaxOpenConns(1)
	ctx := context.Background()
	container := sqlstore.NewWithDB(db, "sqlite3", waLog.Noop)
	if err := container.Upgrade(ctx); err != nil {
		db.Close()
		return nil, err
	}
	if _, err := db.Exec(`CREATE TABLE IF NOT EXISTS salon_sent(
		id TEXT PRIMARY KEY, body TEXT NOT NULL, sent_at INTEGER NOT NULL)`); err != nil {
		db.Close()
		return nil, err
	}
	c := &Client{db: db, device: container}
	if err := c.load(ctx, nil); err != nil {
		db.Close()
		return nil, err
	}
	return c, nil
}

// load prepares a client for the stored device, or for a new one. The first
// outcome of its connection goes to ready. Every attempt gets a client of its
// own, so late events of the previous one cannot be taken for its outcome.
func (c *Client) load(ctx context.Context, ready chan error) error {
	// The name shown under "Linked devices" on the phone.
	store.DeviceProps.Os = proto.String("Gestión Salón")
	store.DeviceProps.PlatformType = waCompanionReg.DeviceProps_CHROME.Enum()
	device, err := c.device.GetFirstDevice(ctx)
	if err != nil {
		return err
	}
	wa := whatsmeow.NewClient(device, waLog.Noop)
	// Connections are short and the app decides when to try again.
	wa.EnableAutoReconnect = false
	// Past chats are neither needed nor worth the mobile data.
	wa.ManualHistorySyncDownload = true
	wa.GetMessageForRetry = c.sentMessage
	wa.AddEventHandler(func(event any) { c.handle(wa, ready, event) })
	c.wa, c.ready = wa, ready
	return nil
}

// Linked tells whether there is an account to send from.
func (c *Client) Linked() bool {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.wa.Store.ID != nil
}

// Phone returns the number of the linked account, or an empty text.
func (c *Client) Phone() string {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.wa.Store.ID == nil {
		return ""
	}
	return c.wa.Store.ID.User
}

// RequestCode returns the code to type in WhatsApp to link phone (digits only,
// with country code). Call WaitLinked next: the code only works while the
// connection stays open.
func (c *Client) RequestCode(phone string) (string, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.wa.Store.ID != nil {
		return "", errors.New(ErrRejected)
	}
	c.wa.Disconnect()
	if err := c.load(context.Background(), make(chan error, 1)); err != nil {
		return "", err
	}
	qr, err := c.wa.GetQRChannel(context.Background())
	if err != nil {
		return "", errors.New(ErrRejected)
	}
	if err := c.wa.Connect(); err != nil {
		return "", errors.New(ErrOffline)
	}
	// The server accepts the request once it has offered the first QR.
	select {
	case item := <-qr:
		if item.Event != whatsmeow.QRChannelEventCode {
			return "", c.outcome(errors.New(ErrRejected))
		}
	case <-time.After(30 * time.Second):
		c.wa.Disconnect()
		return "", errors.New(ErrOffline)
	}
	go func() {
		for range qr { // Drained: the codes are not shown.
		}
	}()
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	code, err := c.wa.PairPhone(ctx, phone, true, whatsmeow.PairClientChrome, "Chrome (Linux)")
	if err != nil {
		c.wa.Disconnect()
		return "", classify(err)
	}
	return code, nil
}

// WaitLinked blocks until the code is typed, and then lets the phone finish
// setting up the new device before disconnecting.
func (c *Client) WaitLinked(seconds int) error {
	c.mu.Lock()
	wa, ready := c.wa, c.ready
	c.mu.Unlock()
	defer wa.Disconnect()
	if ready == nil {
		return errors.New(ErrRejected)
	}
	select {
	case err := <-ready:
		if err != nil {
			return err
		}
	case <-time.After(time.Duration(seconds) * time.Second):
		return errors.New(ErrNotLinked)
	}
	time.Sleep(15 * time.Second)
	return nil
}

// Cancel closes the connection, which also gives up on linking.
func (c *Client) Cancel() {
	c.mu.Lock()
	wa, ready := c.wa, c.ready
	c.mu.Unlock()
	signal(ready, errors.New(ErrNotLinked))
	wa.Disconnect()
}

// Connect opens the connection of the linked account.
func (c *Client) Connect() error {
	err := c.connect()
	if err == nil || err.Error() != ErrOutdated {
		return err
	}
	// WhatsApp retires old versions of its web client: say the current one.
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	latest, fetchErr := whatsmeow.GetLatestVersion(ctx, http.DefaultClient)
	if fetchErr != nil {
		return err
	}
	store.SetWAVersion(*latest)
	return c.connect()
}

func (c *Client) connect() error {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.wa.Store.ID == nil {
		return errors.New(ErrNotLinked)
	}
	if c.wa.IsLoggedIn() {
		return nil
	}
	c.wa.Disconnect()
	if err := c.load(context.Background(), make(chan error, 1)); err != nil {
		return err
	}
	if err := c.wa.Connect(); err != nil {
		return errors.New(ErrOffline)
	}
	return c.outcome(nil)
}

// outcome waits for the server to accept or refuse the connection. early is
// returned if the server says nothing more in a short time.
func (c *Client) outcome(early error) error {
	limit := 40 * time.Second
	if early != nil {
		limit = 2 * time.Second
	}
	select {
	case err := <-c.ready:
		if err != nil {
			c.wa.Disconnect()
		}
		return err
	case <-time.After(limit):
		c.wa.Disconnect()
		if early != nil {
			return early
		}
		return errors.New(ErrOffline)
	}
}

// NewMessageID returns an id for Send.
func (c *Client) NewMessageID() string { return whatsmeow.GenerateMessageID() }

// Send sends text to phone (digits only, with country code). Trying again
// with the same id is safe: phones show a repeated id only once.
func (c *Client) Send(phone, text, id string) error {
	c.mu.Lock()
	wa := c.wa
	c.mu.Unlock()
	if !wa.IsLoggedIn() {
		return errors.New(ErrOffline)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()
	found, err := wa.IsOnWhatsApp(ctx, []string{"+" + phone})
	if err != nil {
		return classify(err)
	}
	if len(found) == 0 || !found[0].IsIn {
		return errors.New(ErrNoWhatsApp)
	}
	now := time.Now()
	if _, err := c.db.ExecContext(ctx,
		`INSERT OR REPLACE INTO salon_sent(id, body, sent_at) VALUES(?, ?, ?)`,
		id, text, now.Unix()); err != nil {
		return err
	}
	// Best effort: old rows only take space.
	_, _ = c.db.ExecContext(ctx, `DELETE FROM salon_sent WHERE sent_at < ?`,
		now.Add(-keepSent).Unix())
	_, err = wa.SendMessage(ctx, found[0].JID, message(text),
		whatsmeow.SendRequestExtra{ID: id, Timeout: 45 * time.Second})
	return classify(err)
}

// Disconnect closes the connection; the account stays linked. While linking
// it does nothing: that connection is closed with Cancel.
func (c *Client) Disconnect() {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.wa.Store.ID != nil {
		c.wa.Disconnect()
	}
}

// Unlink removes this device from the account. Without a connection the phone
// keeps listing it, but the session is deleted here anyway.
func (c *Client) Unlink() error {
	_ = c.Connect()
	c.mu.Lock()
	defer c.mu.Unlock()
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	if c.wa.Store.ID != nil {
		if err := c.wa.Logout(ctx); err != nil {
			c.wa.Disconnect()
			if err := c.wa.Store.Delete(context.Background()); err != nil {
				return err
			}
		}
	}
	c.forgetSent()
	return c.load(context.Background(), nil)
}

func (c *Client) handle(wa *whatsmeow.Client, ready chan error, event any) {
	switch e := event.(type) {
	case *events.Connected:
		signal(ready, nil)
	case *events.LoggedOut:
		// The library already deleted the session: get ready for a new one.
		signal(ready, errors.New(ErrNotLinked))
		go c.reload(wa)
	case *events.TemporaryBan:
		signal(ready, errors.New(ErrBanned))
	case *events.ClientOutdated:
		signal(ready, errors.New(ErrOutdated))
	case *events.ConnectFailure:
		if e.Reason == events.ConnectFailureInternalServerError ||
			e.Reason == events.ConnectFailureServiceUnavailable {
			signal(ready, errors.New(ErrOffline))
		} else {
			signal(ready, errors.New(ErrRejected))
		}
	case *events.PairError:
		signal(ready, errors.New(ErrRejected))
	}
}

// reload replaces the client of a session that no longer exists.
func (c *Client) reload(old *whatsmeow.Client) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.wa == old {
		old.Disconnect()
		c.forgetSent()
		_ = c.load(context.Background(), nil)
	}
}

// signal keeps the first outcome: the ones after it are its consequences.
func signal(ready chan error, err error) {
	if ready == nil {
		return
	}
	select {
	case ready <- err:
	default:
	}
}

// forgetSent deletes the texts kept for the account that is gone.
func (c *Client) forgetSent() { _, _ = c.db.Exec(`DELETE FROM salon_sent`) }

func (c *Client) sentMessage(_, _ types.JID, id types.MessageID) *waE2E.Message {
	var text string
	if c.db.QueryRow(`SELECT body FROM salon_sent WHERE id = ?`, id).Scan(&text) != nil {
		return nil
	}
	return message(text)
}

func message(text string) *waE2E.Message {
	return &waE2E.Message{Conversation: proto.String(text)}
}

// classify maps the errors of a request to the codes of the app.
func classify(err error) error {
	switch {
	case err == nil:
		return nil
	case errors.Is(err, whatsmeow.ErrNotLoggedIn):
		return errors.New(ErrNotLinked)
	case errors.Is(err, whatsmeow.ErrServerReturnedError),
		errors.Is(err, whatsmeow.ErrIQBadRequest),
		errors.Is(err, whatsmeow.ErrIQNotAcceptable),
		errors.Is(err, whatsmeow.ErrIQForbidden),
		errors.Is(err, whatsmeow.ErrIQRateOverLimit):
		return errors.New(ErrRejected)
	default:
		return errors.New(ErrOffline)
	}
}
