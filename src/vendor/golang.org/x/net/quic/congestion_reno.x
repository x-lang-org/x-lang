// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/congestion_reno.go
module quic

import context
import log.slog
import math
import time

// CcReno is the NewReno-based congestion controller defined in RFC 9002.
// https://www.rfc-editor.org/rfc/rfc9002.html#section-7
struct CcReno {
    max_datagram_size: integer,
    congestion_window: integer,
    bytes_in_flight: integer,
    slow_start_threshold: integer,
    recovery_start_time: time::Time,
    congestion_pending_acks: integer,
    send_one_packet_in_recovery: boolean,
    in_recovery: boolean,
    underutilized: boolean,
    ack_last_loss: time::Time,
    persistent_congestion: [struct { start: time::Time, end: time::Time, next: PacketNumber }; NUMBER_SPACE_COUNT],
}

function new_reno(max_datagram_size: integer) -> &CcReno {
    let mutable c = &CcReno { max_datagram_size: max_datagram_size }
    c.congestion_window = min(10 * max_datagram_size, max(14720, c.minimum_congestion_window()))
    c.slow_start_threshold = math::MAX_INT
    for space in 0..<c.persistent_congestion.length() {
        c.persistent_congestion[space].next = -1
    }
    return c
}

// CcReno.can_send reports whether the congestion controller permits sending
// a maximum-size datagram at this time.
// "An endpoint MUST NOT send a packet if it would cause bytes_in_flight [...]
// to be larger than the congestion window [...]"
// https://www.rfc-editor.org/rfc/rfc9002#section-7-7
// For simplicity and efficiency, we don't permit sending undersized datagrams.
function (c: &CcReno).can_send() -> boolean {
    if c.send_one_packet_in_recovery {
        return true
    }
    return c.bytes_in_flight + c.max_datagram_size <= c.congestion_window
}

// CcReno.set_underutilized indicates that the congestion window is underutilized.
// The congestion window is underutilized if bytes in flight is smaller than
// the congestion window and sending is not pacing limited; that is, the
// congestion controller permits sending data, but no data is sent.
// https://www.rfc-editor.org/rfc/rfc9002#section-7.8
function (mutable c: &CcReno).set_underutilized(log: &slog::Logger, v: boolean) {
    if c.underutilized == v {
        return
    }
    let old_state = c.state()
    c.underutilized = v
    if log_enabled(log, Q_LOG_LEVEL_PACKET) {
        log_congestion_state_updated(log, old_state, c.state())
    }
}

// CcReno.packet_sent indicates that a packet has been sent.
function (mutable c: &CcReno).packet_sent(now: time::Time, log: &slog::Logger, space: NumberSpace, sent: &SentPacket) {
    if not sent.in_flight {
        return
    }
    c.bytes_in_flight += sent.size
    if c.send_one_packet_in_recovery {
        c.send_one_packet_in_recovery = false
    }
}

// CcReno.packet_acked indicates that a packet has been newly acknowledged.
function (mutable c: &CcReno).packet_acked(now: time::Time, sent: &SentPacket) {
    if not sent.in_flight {
        return
    }
    c.bytes_in_flight -= sent.size
    if c.underutilized {
        return
    }
    if sent.time.before(c.recovery_start_time) {
        return
    }
    c.congestion_pending_acks += sent.size
}

// CcReno.packet_lost indicates that a packet has been newly marked as lost.
// Lost packets must be reported in increasing order.
function (mutable c: &CcReno).packet_lost(now: time::Time, space: NumberSpace, sent: &SentPacket, rtt: &RttState) {
    let is_valid_persistent_congestion_sample = sent.ack_eliciting and not rtt.first_sample_time.is_zero() and not sent.time.before(rtt.first_sample_time)
    if is_valid_persistent_congestion_sample {
        if sent.num != c.persistent_congestion[space].next {
            c.persistent_congestion[space].start = sent.time
        }
        c.persistent_congestion[space].end = sent.time
        c.persistent_congestion[space].next = sent.num + 1
    } else {
        if sent.num == c.persistent_congestion[space].next {
            c.persistent_congestion[space].next = sent.num + 1
        }
    }
    if not sent.in_flight {
        return
    }
    c.bytes_in_flight -= sent.size
    if sent.time.after(c.ack_last_loss) {
        c.ack_last_loss = sent.time
    }
}

// CcReno.packet_batch_end is called at the end of processing a batch of acked or lost packets.
function (mutable c: &CcReno).packet_batch_end(now: time::Time, log: &slog::Logger, space: NumberSpace, mutable rtt: &RttState, max_ack_delay: time::Duration) {
    if log_enabled(log, Q_LOG_LEVEL_PACKET) {
        let old_state = c.state()
        defer function() {
            log_congestion_state_updated(log, old_state, c.state())
        }()
    }
    if not c.ack_last_loss.is_zero() and not c.ack_last_loss.before(c.recovery_start_time) {
        c.recovery_start_time = now
        c.slow_start_threshold = c.congestion_window / 2
        c.congestion_window = max(c.slow_start_threshold, c.minimum_congestion_window())
        c.send_one_packet_in_recovery = true
        c.congestion_pending_acks = 0
        c.in_recovery = true
    } else if c.congestion_pending_acks > 0 {
        c.in_recovery = false
        if c.congestion_window < c.slow_start_threshold {
            let d = min(c.slow_start_threshold - c.congestion_window, c.congestion_pending_acks)
            c.congestion_window += d
            c.congestion_pending_acks -= d
        }
        while c.congestion_pending_acks > c.congestion_window {
            c.congestion_pending_acks -= c.congestion_window
            c.congestion_window += c.max_datagram_size
        }
    }
    if not c.ack_last_loss.is_zero() {
        // Check for persistent congestion.
        // https://www.rfc-editor.org/rfc/rfc9002.html#section-7.6
        // "A sender [...] MAY use state for just the packet number space that
        // was acknowledged."
        // https://www.rfc-editor.org/rfc/rfc9002#section-7.6.2-5
        // For simplicity, we consider each number space independently.
        const PERSISTENT_CONGESTION_THRESHOLD = 3
        let d = (rtt.smoothed_rtt + max(4 * rtt.rttvar, TIMER_GRANULARITY) + max_ack_delay) * PERSISTENT_CONGESTION_THRESHOLD
        let start = c.persistent_congestion[space].start
        let end = c.persistent_congestion[space].end
        if end.sub(start) >= d {
            c.congestion_window = c.minimum_congestion_window()
            c.recovery_start_time = time::Time {}
            rtt.establish_persistent_congestion()
        }
    }
    c.ack_last_loss = time::Time {}
}

// CcReno.packet_discarded indicates that the keys for a packet's space have been discarded.
function (mutable c: &CcReno).packet_discarded(sent: &SentPacket) {
    if sent.in_flight {
        c.bytes_in_flight -= sent.size
    }
}

function (c: &CcReno).minimum_congestion_window() -> integer {
    return 2 * c.max_datagram_size
}

function log_congestion_state_updated(mutable log: &slog::Logger, old_state: CongestionState, new_state: CongestionState) {
    if old_state == new_state {
        return
    }
    log.log_attrs(context::background(), Q_LOG_LEVEL_PACKET, "recovery:congestion_state_updated", slog::string_val("old", old_state.string()), slog::string_val("new", new_state.string()))
}

type CongestionState = string

export function (s: CongestionState).string() -> string {
    return s as string
}

const CONGESTION_SLOW_START = "slow_start" as CongestionState

const CONGESTION_CONGESTION_AVOIDANCE = "congestion_avoidance" as CongestionState

const CONGESTION_APPLICATION_LIMITED = "application_limited" as CongestionState

const CONGESTION_RECOVERY = "recovery" as CongestionState

function (c: &CcReno).state() -> CongestionState {
    when {
        c.in_recovery => {
            return CONGESTION_RECOVERY
        }
        c.underutilized => {
            return CONGESTION_APPLICATION_LIMITED
        }
        c.congestion_window < c.slow_start_threshold => {
            return CONGESTION_SLOW_START
        }
        _ => {
            return CONGESTION_CONGESTION_AVOIDANCE
        }
    }
}
