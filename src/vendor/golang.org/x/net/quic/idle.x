// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/idle.go
module quic

import time

// IdleState tracks connection idle events.
// Before the handshake is confirmed, the idle timeout is Config.HandshakeTimeout.
// After the handshake is confirmed, the idle timeout is
// the minimum of Config.MaxIdleTimeout and the peer's max_idle_timeout transport parameter.
// If KeepAlivePeriod is set, keep-alive pings are sent.
// Keep-alives are only sent after the handshake is confirmed.
// https://www.rfc-editor.org/rfc/rfc9000#section-10.1
struct IdleState {
    idle_duration: time::Duration,
    idle_timeout: time::Time,
    next_timeout: time::Time,
    sent_since_last_receive: boolean,
}

// Conn.receive_peer_max_idle_timeout handles the peer's max_idle_timeout transport parameter.
function (mutable c: &Conn).receive_peer_max_idle_timeout(peer_max_idle_timeout: time::Duration) {
    let local_max_idle_timeout = c.config.max_idle_timeout_inner()
    when {
        local_max_idle_timeout == 0 => {
            c.idle.idle_duration = peer_max_idle_timeout
        }
        peer_max_idle_timeout == 0 => {
            c.idle.idle_duration = local_max_idle_timeout
        }
        _ => {
            c.idle.idle_duration = min(local_max_idle_timeout, peer_max_idle_timeout)
        }
    }
}

function (mutable c: &Conn).idle_handle_packet_received(now: time::Time) {
    if not c.handshake_confirmed.is_set() {
        return
    }
    c.idle.sent_since_last_receive = false
    c.restart_idle_timer(now)
}

function (mutable c: &Conn).idle_handle_packet_sent(now: time::Time, sent: &SentPacket) {
    if c.idle.sent_since_last_receive or not sent.ack_eliciting or not c.handshake_confirmed.is_set() {
        return
    }
    c.idle.sent_since_last_receive = true
    c.restart_idle_timer(now)
}

function (mutable c: &Conn).restart_idle_timer(now: time::Time) {
    if not c.is_alive() {
        c.idle.idle_timeout = time::Time {}
        c.idle.next_timeout = time::Time {}
        return
    }
    let mutable idle_duration: time::Duration = 0
    if c.handshake_confirmed.is_set() {
        idle_duration = c.idle.idle_duration
    } else {
        idle_duration = c.config.handshake_timeout_inner()
    }
    if idle_duration == 0 {
        c.idle.idle_timeout = time::Time {}
    } else {
        idle_duration = max(idle_duration, 3 * c.loss.pto_period())
        c.idle.idle_timeout = now.add(idle_duration)
    }
    c.idle.next_timeout = c.idle.idle_timeout
    let keep_alive = c.config.keep_alive_period_inner()
    when {
        not c.handshake_confirmed.is_set() => {
        }
        keep_alive <= 0 => {
        }
        c.idle.sent_since_last_receive => {
        }
        idle_duration == 0 => {
            c.idle.next_timeout = now.add(keep_alive)
        }
        _ => {
            c.idle.next_timeout = now.add(min(keep_alive, idle_duration / 2))
        }
    }
}

function (mutable c: &Conn).append_keep_alive(now: time::Time) -> boolean {
    if c.idle.next_timeout.is_zero() or c.idle.next_timeout.after(now) {
        return true
    }
    if c.idle.next_timeout.equal(c.idle.idle_timeout) {
        return true
    }
    if c.idle.sent_since_last_receive {
        return true
    }
    if c.w.sent.ack_eliciting {
        return true
    }
    return c.w.append_ping_frame()
}

let err_handshake_timeout: Error = LocalTransportError { code: ERR_CONNECTION_REFUSED, reason: "handshake timeout" }

function (mutable c: &Conn).idle_advance(now: time::Time) -> boolean {
    if c.idle.idle_timeout.is_zero() or now.before(c.idle.idle_timeout) {
        return false
    }
    c.idle.idle_timeout = time::Time {}
    c.idle.next_timeout = time::Time {}
    if not c.handshake_confirmed.is_set() {
        c.abort_inner(now, err_handshake_timeout)
        return false
    }
    return true
}
