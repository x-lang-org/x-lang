// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/tls/quic.x
module tls

import context
import errors
import fmt
import net

// QUICEncryptionLevel represents a QUIC encryption level used to transmit
// handshake messages.
export type QUICEncryptionLevel = integer

export const QUIC_ENCRYPTION_LEVEL_INITIAL: QUICEncryptionLevel = 0

export const QUIC_ENCRYPTION_LEVEL_EARLY: QUICEncryptionLevel = 1

export const QUIC_ENCRYPTION_LEVEL_HANDSHAKE: QUICEncryptionLevel = 2

export const QUIC_ENCRYPTION_LEVEL_APPLICATION: QUICEncryptionLevel = 3

export function (l: QUICEncryptionLevel).string() -> string {
    when l is {
        QUIC_ENCRYPTION_LEVEL_INITIAL => {
            return "Initial"
        }
        QUIC_ENCRYPTION_LEVEL_EARLY => {
            return "Early"
        }
        QUIC_ENCRYPTION_LEVEL_HANDSHAKE => {
            return "Handshake"
        }
        QUIC_ENCRYPTION_LEVEL_APPLICATION => {
            return "Application"
        }
        _ => {
            return fmt::sprintf("QUICEncryptionLevel(%v)", l as integer)
        }
    }
}

// A QUICConn represents a connection which uses a QUIC implementation as the underlying
// transport as described in RFC 9001.
// Methods of QUICConn are not safe for concurrent use.
export struct QUICConn {
    conn: &Conn,
    session_ticket_sent: boolean,
}

// A QUICConfig configures a `QUICConn`.
export struct QUICConfig {
    export tls_config: &Config,
    export enable_session_events: boolean,
    export client_hello_info_conn: net::Conn,
}

// A QUICEventKind is a type of operation on a QUIC connection.
export type QUICEventKind = integer

// QUIC_NO_EVENT indicates that there are no events available.
export const QUIC_NO_EVENT: QUICEventKind = 0

// QUIC_SET_READ_SECRET and QUICSetWriteSecret provide the read and write
// secrets for a given encryption level.
// QUICEvent.Level, QUICEvent.Data, and QUICEvent.Suite are set.
// Secrets for the Initial encryption level are derived from the initial
// destination connection ID, and are not provided by the QUICConn.
export const QUIC_SET_READ_SECRET: QUICEventKind = 1

export const QUIC_SET_WRITE_SECRET: QUICEventKind = 2

// QUIC_WRITE_DATA provides data to send to the peer in CRYPTO frames.
// QUICEvent.Data is set.
export const QUIC_WRITE_DATA: QUICEventKind = 3

// QUIC_TRANSPORT_PARAMETERS provides the peer's QUIC transport parameters.
// QUICEvent.Data is set.
export const QUIC_TRANSPORT_PARAMETERS: QUICEventKind = 4

// QUIC_TRANSPORT_PARAMETERS_REQUIRED indicates that the caller must provide
// QUIC transport parameters to send to the peer. The caller should set
// the transport parameters with QUICConn.SetTransportParameters and call
// QUICConn.NextEvent again.
// If transport parameters are set before calling QUICConn.Start, the
// connection will never generate a QUICTransportParametersRequired event.
export const QUIC_TRANSPORT_PARAMETERS_REQUIRED: QUICEventKind = 5

// QUIC_REJECTED_EARLY_DATA indicates that the server rejected 0-RTT data even
// if we offered it. It's returned before QUICEncryptionLevelApplication
// keys are returned.
// This event only occurs on client connections.
export const QUIC_REJECTED_EARLY_DATA: QUICEventKind = 6

// QUIC_HANDSHAKE_DONE indicates that the TLS handshake has completed.
export const QUIC_HANDSHAKE_DONE: QUICEventKind = 7

// QUIC_RESUME_SESSION indicates that a client is attempting to resume a previous session.
// `QUICEvent.session_state` is set.
// For client connections, this event occurs when the session ticket is selected.
// For server connections, this event occurs when receiving the client's session ticket.
// The application may set [QUICEvent.SessionState.EarlyData] to false before the
// next call to `QUICConn.next_event` to decline 0-RTT even if the session supports it.
export const QUIC_RESUME_SESSION: QUICEventKind = 8

// QUIC_STORE_SESSION indicates that the server has provided state permitting
// the client to resume the session.
// `QUICEvent.session_state` is set.
// The application should use `QUICConn.store_session` session to store the `SessionState`.
// The application may modify the `SessionState` before storing it.
// This event only occurs on client connections.
export const QUIC_STORE_SESSION: QUICEventKind = 9

// QUIC_ERROR_EVENT indicates that a fatal error has occurred.
// The handshake cannot proceed and the connection must be closed.
// QUICEvent.Err is set.
export const QUIC_ERROR_EVENT: QUICEventKind = 10

// A QUICEvent is an event occurring on a QUIC connection.
// The type of event is specified by the Kind field.
// The contents of the other fields are kind-specific.
export struct QUICEvent {
    export kind: QUICEventKind,
    export level: QUICEncryptionLevel,
    export data: [byte],
    export suite: uint16,
    export session_state: &SessionState,
    export err: Error,
}

struct QuicState {
    events: [QUICEvent],
    next_event: integer,
    event_arr: [QUICEvent; 8],
    started: boolean,
    signalc: Channel<struct {}>,
    blockedc: Channel<struct {}>,
    ctx: context::Context,
    cancel: context::CancelFunc,
    waiting_for_drain: boolean,
    error_returned: boolean,
    readbuf: [byte],
    transport_params: [byte],
    enable_session_events: boolean,
    client_hello_info_conn: net::Conn,
}

// quic_client returns a new TLS client side connection using QUICTransport as the
// underlying transport. The config cannot be nil.
export function quic_client(config: &QUICConfig) -> &QUICConn {
    return new_quic_conn(client(nil, config.tls_config), config)
}

// quic_server returns a new TLS server side connection using QUICTransport as the
// underlying transport. The config cannot be nil.
export function quic_server(config: &QUICConfig) -> &QUICConn {
    return new_quic_conn(server(nil, config.tls_config), config)
}

function new_quic_conn(mutable conn: &Conn, config: &QUICConfig) -> &QUICConn {
    conn.quic = &QuicState {
        signalc: Channel<struct {}>::new(),
        blockedc: Channel<struct {}>::new(),
        enable_session_events: config.enable_session_events,
        client_hello_info_conn: config.client_hello_info_conn,
    }
    conn.quic.events = conn.quic.event_arr[..<0]
    return &QUICConn { conn: conn }
}

// QUICConn.start starts the client or server handshake protocol.
// It may produce connection events, which may be read with `QUICConn.next_event`.
// Start must be called at most once.
export function (mutable q: &QUICConn).start(ctx: context::Context) -> Error {
    if q.conn.quic.started {
        return quic_error(errors::new("tls: Start called more than once"))
    }
    q.conn.quic.started = true
    concurrently { q.conn.handshake_context(ctx) }
    {
        let (_, ok) = q.conn.quic.blockedc.receive()
        if not ok {
            return q.conn.handshake_err
        }
    }
    return nil
}

// QUICConn.next_event returns the next event occurring on the connection.
// It returns an event with a Kind of `QUIC_NO_EVENT` when no events are available.
export function (q: &QUICConn).next_event() -> QUICEvent {
    let mutable qs = q.conn.quic
    {
        let last = qs.next_event - 1
        if last >= 0 and qs.events[last].data.length() > 0 {
            qs.events[last].data[0] = 0
        }
    }
    if qs.next_event >= qs.events.length() and qs.waiting_for_drain {
        qs.waiting_for_drain = false
        qs.signalc.receive()
        qs.blockedc.receive()
    }
    {
        let err = q.conn.handshake_err
        if err != nil {
            if qs.error_returned {
                return QUICEvent { kind: QUIC_NO_EVENT }
            }
            qs.error_returned = true
            qs.events = nil
            qs.next_event = 0
            return QUICEvent { kind: QUIC_ERROR_EVENT, err: q.conn.handshake_err }
        }
    }
    if qs.next_event >= qs.events.length() {
        qs.events = qs.events[..<0]
        qs.next_event = 0
        return QUICEvent { kind: QUIC_NO_EVENT }
    }
    let e = qs.events[qs.next_event]
    qs.events[qs.next_event] = QUICEvent {}
    qs.next_event += 1
    return e
}

// QUICConn.close closes the connection and stops any in-progress handshake.
export function (q: &QUICConn).close() -> Error {
    if q.conn.quic.ctx == nil {
        return nil
    }
    q.conn.quic.cancel()
    q.conn.quic.signalc.receive()
    for _ in q.conn.quic.blockedc {
    }
    return q.conn.handshake_err
}

// QUICConn.handle_data handles handshake bytes received from the peer.
// It may produce connection events, which may be read with `QUICConn.next_event`.
export function (mutable q: &QUICConn).handle_data(level: QUICEncryptionLevel, data: [byte]) -> Error {
    let mutable c = q.conn
    if c.in.level != level {
        return quic_error(c.in.set_error_locked(errors::new("tls: handshake data received at wrong level")))
    }
    c.quic.readbuf = data
    c.quic.signalc.receive()
    let (_, ok) = c.quic.blockedc.receive()
    if ok {
        return nil
    }
    c.handshake_mutex.lock()
    defer c.handshake_mutex.unlock()
    c.hand.write(c.quic.readbuf)
    c.quic.readbuf = nil
    while q.conn.hand.len() >= 4 and q.conn.handshake_err == nil {
        let b = q.conn.hand.bytes()
        let n = ((b[1] as integer) << 16) | ((b[2] as integer) << 8) | (b[3] as integer)
        if n > MAX_HANDSHAKE {
            q.conn.handshake_err = fmt::errorf("tls: handshake message of length %d bytes exceeds maximum of %d bytes", n, MAX_HANDSHAKE)
            break
        }
        if b.length() < 4 + n {
            return nil
        }
        {
            let err = q.conn.handle_post_handshake_message()
            if err != nil {
                q.conn.handshake_err = err
            }
        }
    }
    if q.conn.handshake_err != nil {
        return quic_error(q.conn.handshake_err)
    }
    return nil
}

export struct QUICSessionTicketOptions {
    export early_data: boolean,
    export extra: [[byte]],
}

// QUICConn.send_session_ticket sends a session ticket to the client.
// It produces connection events, which may be read with `QUICConn.next_event`.
// Currently, it can only be called once.
export function (mutable q: &QUICConn).send_session_ticket(opts: QUICSessionTicketOptions) -> Error {
    let mutable c = q.conn
    if c.config.session_tickets_disabled {
        return nil
    }
    if not c.is_handshake_complete.load() {
        return quic_error(errors::new("tls: SendSessionTicket called before handshake completed"))
    }
    if c.is_client {
        return quic_error(errors::new("tls: SendSessionTicket called on the client"))
    }
    if q.session_ticket_sent {
        return quic_error(errors::new("tls: SendSessionTicket called multiple times"))
    }
    q.session_ticket_sent = true
    return quic_error(c.send_session_ticket(opts.early_data, opts.extra))
}

// QUICConn.store_session stores a session previously received in a QUICStoreSession event
// in the ClientSessionCache.
// The application may process additional events or modify the SessionState
// before storing the session.
export function (q: &QUICConn).store_session(session: &SessionState) -> Error {
    let mutable c = q.conn
    if not c.is_client {
        return quic_error(errors::new("tls: StoreSessionTicket called on the server"))
    }
    let cache_key = c.client_session_cache_key()
    if cache_key == "" {
        return nil
    }
    let cs = &ClientSessionState { session: session }
    c.config.client_session_cache.put(cache_key, cs)
    return nil
}

// QUICConn.connection_state returns basic TLS details about the connection.
export function (mutable q: &QUICConn).connection_state() -> ConnectionState {
    return q.conn.connection_state()
}

// QUICConn.set_transport_parameters sets the transport parameters to send to the peer.
// Server connections may delay setting the transport parameters until after
// receiving the client's transport parameters. See `QUIC_TRANSPORT_PARAMETERS_REQUIRED`.
export function (mutable q: &QUICConn).set_transport_parameters(mutable params: [byte]) {
    if params == nil {
        params = ([byte])::with_length(0)
    }
    q.conn.quic.transport_params = params
    if q.conn.quic.started {
        q.conn.quic.signalc.receive()
        q.conn.quic.blockedc.receive()
    }
}

// quic_error ensures err is an AlertError.
// If err is not already, quicError wraps it with alertInternalError.
function quic_error(err: Error) -> Error {
    if err == nil {
        return nil
    }
    {
        let (_, ok) = errors::as_type<AlertError>(err)
        if ok {
            return err
        }
    }
    let (mutable a, ok) = errors::as_type<Alert>(err)
    if not ok {
        a = ALERT_INTERNAL_ERROR
    }
    return fmt::errorf("%w%.0w", err, a as AlertError)
}

function (mutable c: &Conn).quic_read_handshake_bytes(n: integer) -> Error {
    while c.hand.len() < n {
        {
            let err = c.quic_wait_for_signal()
            if err != nil {
                return err
            }
        }
    }
    return nil
}

function (mutable c: &Conn).quic_set_read_secret(level: QUICEncryptionLevel, suite: uint16, secret: [byte]) -> Error {
    if c.hand.len() != 0 {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return errors::new("tls: handshake buffer not empty before setting read traffic secret")
    }
    c.quic.events = c.quic.events.appending(QUICEvent { kind: QUIC_SET_READ_SECRET, level: level, suite: suite, data: secret })
    return nil
}

function (mutable c: &Conn).quic_set_write_secret(level: QUICEncryptionLevel, suite: uint16, secret: [byte]) {
    c.quic.events = c.quic.events.appending(QUICEvent { kind: QUIC_SET_WRITE_SECRET, level: level, suite: suite, data: secret })
}

function (mutable c: &Conn).quic_write_crypto_data(level: QUICEncryptionLevel, data: [byte]) {
    let mutable last: &QUICEvent = nil
    if c.quic.events.length() > 0 {
        last = &c.quic.events[c.quic.events.length() - 1]
    }
    if last == nil or last.kind != QUIC_WRITE_DATA or last.level != level {
        c.quic.events = c.quic.events.appending(QUICEvent { kind: QUIC_WRITE_DATA, level: level })
        last = &c.quic.events[c.quic.events.length() - 1]
    }
    last.data = last.data.extend(data)
}

function (mutable c: &Conn).quic_resume_session(session: &SessionState) -> Error {
    c.quic.events = c.quic.events.appending(QUICEvent { kind: QUIC_RESUME_SESSION, session_state: session })
    c.quic.waiting_for_drain = true
    while c.quic.waiting_for_drain {
        {
            let err = c.quic_wait_for_signal()
            if err != nil {
                return err
            }
        }
    }
    return nil
}

function (mutable c: &Conn).quic_store_session(session: &SessionState) {
    c.quic.events = c.quic.events.appending(QUICEvent { kind: QUIC_STORE_SESSION, session_state: session })
}

function (mutable c: &Conn).quic_set_transport_parameters(params: [byte]) {
    c.quic.events = c.quic.events.appending(QUICEvent { kind: QUIC_TRANSPORT_PARAMETERS, data: params })
}

function (mutable c: &Conn).quic_get_transport_parameters() -> ([byte], Error) {
    if c.quic.transport_params == nil {
        c.quic.events = c.quic.events.appending(QUICEvent { kind: QUIC_TRANSPORT_PARAMETERS_REQUIRED })
    }
    while c.quic.transport_params == nil {
        {
            let err = c.quic_wait_for_signal()
            if err != nil {
                return (nil, err)
            }
        }
    }
    return (c.quic.transport_params, nil)
}

function (mutable c: &Conn).quic_handshake_complete() {
    c.quic.events = c.quic.events.appending(QUICEvent { kind: QUIC_HANDSHAKE_DONE })
}

function (mutable c: &Conn).quic_rejected_early_data() {
    c.quic.events = c.quic.events.appending(QUICEvent { kind: QUIC_REJECTED_EARLY_DATA })
}

// Conn.quic_wait_for_signal notifies the QUICConn that handshake progress is blocked,
// and waits for a signal that the handshake should proceed.
// The handshake may become blocked waiting for handshake bytes
// or for the user to provide transport parameters.
function (mutable c: &Conn).quic_wait_for_signal() -> Error {
    c.handshake_mutex.unlock()
    defer c.handshake_mutex.lock()
    c.quic.blockedc.send(struct {})
    c.quic.signalc.send(struct {})
    if c.quic.ctx.err() != nil {
        return c.send_alert_locked(ALERT_CLOSE_NOTIFY)
    }
    c.hand.write(c.quic.readbuf)
    c.quic.readbuf = nil
    return nil
}
