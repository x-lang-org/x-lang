// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/vendor/golang.org/x/net/quic/conn_close.x
module quic

import context
import errors
import time

// ConnState is the state of a connection.
type ConnState = integer

// A connection is alive when it is first created.
const CONN_STATE_ALIVE: ConnState = 0

// The connection has received a CONNECTION_CLOSE frame from the peer,
// and has not yet sent a CONNECTION_CLOSE in response.
// We will send a CONNECTION_CLOSE, and then enter the draining state.
const CONN_STATE_PEER_CLOSED: ConnState = 1

// The connection is in the closing state.
// We will send CONNECTION_CLOSE frames to the peer
// (once upon entering the closing state, and possibly again in response to peer packets).
// If we receive a CONNECTION_CLOSE from the peer, we will enter the draining state.
// Otherwise, we will eventually time out and move to the done state.
// https://www.rfc-editor.org/rfc/rfc9000#section-10.2.1
const CONN_STATE_CLOSING: ConnState = 2

// The connection is in the draining state.
// We will neither send packets nor process received packets.
// When the drain timer expires, we move to the done state.
// https://www.rfc-editor.org/rfc/rfc9000#section-10.2.2
const CONN_STATE_DRAINING: ConnState = 3

// The connection is done, and the conn loop will exit.
const CONN_STATE_DONE: ConnState = 4

// LifetimeState tracks the state of a connection.
// This is fairly coupled to the rest of a Conn, but putting it in a struct of its own helps
// reason about operations that cause state transitions.
struct LifetimeState {
    state: ConnState,
    readyc: Channel<struct {}>,
    donec: Channel<struct {}>,
    local_err: Error,
    final_err: Error,
    conn_close_sent_time: time::Time,
    conn_close_delay: time::Duration,
    drain_end_time: time::Time,
}

function (mutable c: &Conn).lifetime_init() {
    c.lifetime.readyc = Channel<struct {}>::new()
    c.lifetime.donec = Channel<struct {}>::new()
}

let err_no_peer_response = errors::new("peer did not respond to CONNECTION_CLOSE")

let err_conn_closed = errors::new("connection closed")

// advance is called when time passes.
function (mutable c: &Conn).lifetime_advance(now: time::Time) -> boolean {
    if c.lifetime.drain_end_time.is_zero() or c.lifetime.drain_end_time.after(now) {
        return false
    }
    c.lifetime.drain_end_time = time::Time {}
    if c.lifetime.state != CONN_STATE_DRAINING {
        c.set_final_error(err_no_peer_response)
    }
    c.set_state(now, CONN_STATE_DONE)
    return true
}

// Conn.set_state sets the conn state.
function (mutable c: &Conn).set_state(now: time::Time, state: ConnState) {
    if c.lifetime.state == state {
        return
    }
    c.lifetime.state = state
    when state is {
        CONN_STATE_CLOSING | CONN_STATE_DRAINING => {
            if c.lifetime.drain_end_time.is_zero() {
                c.lifetime.drain_end_time = now.add(3 * c.loss.pto_base_period())
            }
        }
        CONN_STATE_DONE => {
            c.set_final_error(nil)
        }
    }
    if state != CONN_STATE_ALIVE {
        c.streams_cleanup()
    }
}

// Conn.handshake_done is called when the TLS handshake completes.
function (c: &Conn).handshake_done() {
    c.lifetime.readyc.close()
}

// Conn.is_draining reports whether the conn is in the draining state.
// The draining state is entered once an endpoint receives a CONNECTION_CLOSE frame.
// The endpoint will no longer send any packets, but we retain knowledge of the connection
// until the end of the drain period to ensure we discard packets for the connection
// rather than treating them as starting a new connection.
// https://www.rfc-editor.org/rfc/rfc9000.html#section-10.2.2
function (c: &Conn).is_draining() -> boolean {
    when c.lifetime.state is {
        CONN_STATE_DRAINING | CONN_STATE_DONE => {
            return true
        }
    }
    return false
}

// Conn.is_alive reports whether the conn is handling packets.
function (c: &Conn).is_alive() -> boolean {
    return c.lifetime.state == CONN_STATE_ALIVE
}

// Conn.send_ok reports whether the conn can send frames at this time.
function (c: &Conn).send_ok(now: time::Time) -> boolean {
    when c.lifetime.state is {
        CONN_STATE_ALIVE => {
            return true
        }
        CONN_STATE_PEER_CLOSED => {
            if c.lifetime.local_err == nil {
                return false
            }
            return true
        }
        CONN_STATE_CLOSING => {
            if c.lifetime.conn_close_sent_time.is_zero() {
                return true
            }
            let mutable max_recv_time = c.acks[INITIAL_SPACE].max_recv_time
            {
                let t = c.acks[HANDSHAKE_SPACE].max_recv_time
                if t.after(max_recv_time) {
                    max_recv_time = t
                }
            }
            {
                let t = c.acks[APP_DATA_SPACE].max_recv_time
                if t.after(max_recv_time) {
                    max_recv_time = t
                }
            }
            if max_recv_time.before(c.lifetime.conn_close_sent_time.add(c.lifetime.conn_close_delay)) {
                return false
            }
            return true
        }
        CONN_STATE_DRAINING => {
            return false
        }
        CONN_STATE_DONE => {
            return false
        }
        _ => {
            panic("BUG: unhandled connection state")
        }
    }
}

// Conn.sent_connection_close reports that the conn has sent a CONNECTION_CLOSE to the peer.
function (mutable c: &Conn).sent_connection_close(now: time::Time) {
    when c.lifetime.state is {
        CONN_STATE_PEER_CLOSED => {
            c.enter_draining(now)
        }
    }
    if c.lifetime.conn_close_sent_time.is_zero() {
        c.lifetime.conn_close_delay = c.loss.rtt.smoothed_rtt + max(4 * c.loss.rtt.rttvar, TIMER_GRANULARITY)
    } else if not c.lifetime.conn_close_sent_time.equal(now) {
        c.lifetime.conn_close_delay *= 2
    }
    c.lifetime.conn_close_sent_time = now
}

// Conn.handle_peer_connection_close handles a CONNECTION_CLOSE from the peer.
function (mutable c: &Conn).handle_peer_connection_close(now: time::Time, err: Error) {
    c.set_final_error(err)
    when c.lifetime.state is {
        CONN_STATE_ALIVE => {
            c.set_state(now, CONN_STATE_PEER_CLOSED)
        }
        CONN_STATE_PEER_CLOSED => {
        }
        CONN_STATE_CLOSING => {
            if c.lifetime.conn_close_sent_time.is_zero() {
                c.set_state(now, CONN_STATE_PEER_CLOSED)
            } else {
                c.set_state(now, CONN_STATE_DRAINING)
            }
        }
        CONN_STATE_DRAINING => {
        }
        CONN_STATE_DONE => {
        }
    }
}

// Conn.set_final_error records the final connection status we report to the user.
function (mutable c: &Conn).set_final_error(err: Error) {
    wait race {
        c.lifetime.donec.receive() => {
            return
        }
        _ => {
        }
    }
    c.lifetime.final_err = err
    c.lifetime.donec.close()
}

// Conn.final_error returns the final connection status reported to the user,
// or nil if a final status has not yet been set.
function (c: &Conn).final_error() -> Error {
    wait race {
        c.lifetime.donec.receive() => {
            return c.lifetime.final_err
        }
        _ => {
        }
    }
    return nil
}

function (c: &Conn).wait_ready(ctx: context::Context) -> Error {
    wait race {
        c.lifetime.readyc.receive() => {
            return nil
        }
        c.lifetime.donec.receive() => {
            return c.lifetime.final_err
        }
        _ => {
        }
    }
    wait race {
        c.lifetime.readyc.receive() => {
            return nil
        }
        c.lifetime.donec.receive() => {
            return c.lifetime.final_err
        }
        ctx.done().receive() => {
            return ctx.err()
        }
    }
}

// Conn.close closes the connection.
// Close is equivalent to:
// conn.Abort(nil)
// err := conn.Wait(context.Background())
export function (mutable c: &Conn).close() -> Error {
    c.abort(nil)
    c.lifetime.donec.receive()
    return c.lifetime.final_err
}

// Conn.wait waits for the peer to close the connection.
// If the connection is closed locally and the peer does not close its end of the connection,
// Wait will return with a non-nil error after the drain period expires.
// If the peer closes the connection with a NO_ERROR transport error, Wait returns nil.
// If the peer closes the connection with an application error, Wait returns an ApplicationError
// containing the peer's error code and reason.
// If the peer closes the connection with any other status, Wait returns a non-nil error.
export function (mutable c: &Conn).wait(ctx: context::Context) -> Error {
    {
        let err = c.wait_on_done(ctx, c.lifetime.donec)
        if err != nil {
            return err
        }
    }
    return c.lifetime.final_err
}

// Conn.abort closes the connection and returns immediately.
// If err is nil, Abort sends a transport error of NO_ERROR to the peer.
// If err is an ApplicationError, Abort sends its error code and text.
// Otherwise, Abort sends a transport error of APPLICATION_ERROR with the error's text.
export function (mutable c: &Conn).abort(mutable err: Error) {
    if err == nil {
        err = LocalTransportError { code: ERR_NO }
    }
    c.send_msg(function(now: time::Time, mutable c: &Conn) {
        c.enter_closing(now, err)
    })
}

// Conn.abort_inner terminates a connection with an error.
function (mutable c: &Conn).abort_inner(now: time::Time, err: Error) {
    c.set_final_error(err)
    c.enter_closing(now, err)
}

// Conn.abort_immediately terminates a connection.
// The connection does not send a CONNECTION_CLOSE, and skips the draining period.
function (mutable c: &Conn).abort_immediately(now: time::Time, err: Error) {
    c.set_final_error(err)
    c.set_state(now, CONN_STATE_DONE)
}

// Conn.enter_closing starts an immediate close.
// We will send a CONNECTION_CLOSE to the peer and wait for their response.
function (mutable c: &Conn).enter_closing(now: time::Time, err: Error) {
    when c.lifetime.state is {
        CONN_STATE_ALIVE => {
            c.lifetime.local_err = err
            c.set_state(now, CONN_STATE_CLOSING)
        }
        CONN_STATE_PEER_CLOSED => {
            c.lifetime.local_err = err
        }
    }
}

// Conn.enter_draining moves directly to the draining state, without sending a CONNECTION_CLOSE.
function (mutable c: &Conn).enter_draining(now: time::Time) {
    when c.lifetime.state is {
        CONN_STATE_ALIVE | CONN_STATE_PEER_CLOSED | CONN_STATE_CLOSING => {
            c.set_state(now, CONN_STATE_DRAINING)
        }
    }
}

// Conn.exit fully terminates a connection immediately.
function (mutable c: &Conn).exit() {
    c.send_msg(function(now: time::Time, mutable c: &Conn) {
        c.abort_immediately(now, errors::new("connection closed"))
    })
}
