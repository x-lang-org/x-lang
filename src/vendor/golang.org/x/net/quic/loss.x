// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/vendor/golang.org/x/net/quic/loss.x
module quic

import context
import log.slog
import math
import time

struct LossState {
    side: ConnSide,
    handshake_confirmed: boolean,
    max_ack_delay: time::Duration,
    timer: time::Time,
    pto_timer_armed: boolean,
    pto_expired: boolean,
    pto_backoff_count: integer,
    anti_amplification_limit: integer,
    consecutive_non_ack_eliciting_packets: integer,
    rtt: RttState,
    pacer: PacerState,
    cc: &CcReno,
    spaces: [struct { sent_packet_list: SentPacketList, max_acked: PacketNumber, last_ack_eliciting: PacketNumber }; NUMBER_SPACE_COUNT],
    ack_frame_rtt: time::Duration,
    ack_frame_contains_ack_eliciting: boolean,
}

const ANTI_AMPLIFICATION_UNLIMITED = math::MAX_INT

function (mutable c: &LossState).init(side: ConnSide, max_datagram_size: integer, now: time::Time) {
    c.side = side
    if side == CLIENT_SIDE {
        c.anti_amplification_limit = ANTI_AMPLIFICATION_UNLIMITED
    }
    c.rtt.init()
    c.cc = new_reno(max_datagram_size)
    c.pacer.init(now, c.cc.congestion_window, TIMER_GRANULARITY)
    c.max_ack_delay = 25 * time::MILLISECOND
    for space in 0..<c.spaces.length() {
        c.spaces[space].max_acked = -1
        c.spaces[space].last_ack_eliciting = -1
    }
}

// LossState.set_max_ack_delay sets the max_ack_delay transport parameter received from the peer.
function (mutable c: &LossState).set_max_ack_delay(d: time::Duration) {
    if d >= (1 << 14) * time::MILLISECOND {
        return
    }
    c.max_ack_delay = d
}

// LossState.confirm_handshake indicates the handshake has been confirmed.
function (mutable c: &LossState).confirm_handshake() {
    c.handshake_confirmed = true
}

// LossState.validate_client_address disables the anti-amplification limit after
// a server validates a client's address.
function (mutable c: &LossState).validate_client_address() {
    c.anti_amplification_limit = ANTI_AMPLIFICATION_UNLIMITED
}

// minDatagramSize is the minimum datagram size permitted by
// anti-amplification protection.
// Defining a minimum size avoids the case where, say, anti-amplification
// technically allows us to send a 1-byte datagram, but no such datagram
// can be constructed.
const MIN_PACKET_SIZE = 128

type CcLimit = integer

const CC_OK: CcLimit = 0

const CC_BLOCKED: CcLimit = 1

const CC_LIMITED: CcLimit = 2

const CC_PACED: CcLimit = 3

// LossState.send_limit reports whether sending is possible at this time.
// When sending is pacing limited, it returns the next time a packet may be sent.
function (mutable c: &LossState).send_limit(now: time::Time) -> (CcLimit, time::Time) {
    let mutable next = time::Time {}
    if c.anti_amplification_limit < MIN_PACKET_SIZE {
        return (CC_BLOCKED, time::Time {})
    }
    if c.pto_expired {
        return (CC_OK, time::Time {})
    }
    if not c.cc.can_send() {
        return (CC_LIMITED, time::Time {})
    }
    if c.cc.bytes_in_flight == 0 {
        return (CC_OK, time::Time {})
    }
    let (can_send, _re_0_1) = c.pacer.can_send(now)
    next = _re_0_1
    if not can_send {
        return (CC_PACED, next)
    }
    return (CC_OK, time::Time {})
}

// LossState.max_send_size reports the maximum datagram size that may be sent.
function (c: &LossState).max_send_size() -> integer {
    return min(c.anti_amplification_limit, c.cc.max_datagram_size)
}

// LossState.advance is called when time passes.
// The lossf function is called for each packet newly detected as lost.
function (mutable c: &LossState).advance(now: time::Time, lossf: (NumberSpace, &SentPacket, PacketFate) -> unit) {
    c.pacer.advance(now, c.cc.congestion_window, c.rtt.smoothed_rtt)
    if c.pto_timer_armed and not c.timer.is_zero() and not c.timer.after(now) {
        c.pto_expired = true
        c.timer = time::Time {}
        c.pto_backoff_count += 1
    }
    c.detect_loss(now, lossf)
}

// LossState.next_number returns the next packet number to use in a space.
function (c: &LossState).next_number(space: NumberSpace) -> PacketNumber {
    return c.spaces[space].sent_packet_list.next_num
}

// LossState.skip_number skips a packet number as a defense against optimistic ACK attacks.
function (mutable c: &LossState).skip_number(now: time::Time, space: NumberSpace) {
    let mutable sent = new_sent_packet()
    sent.num = c.spaces[space].sent_packet_list.next_num
    sent.time = now
    sent.state = SENT_PACKET_UNSENT
    c.spaces[space].sent_packet_list.add(sent)
}

// LossState.packet_sent records a sent packet.
function (mutable c: &LossState).packet_sent(now: time::Time, log: &slog::Logger, space: NumberSpace, mutable sent: &SentPacket) {
    sent.time = now
    c.spaces[space].sent_packet_list.add(sent)
    let size = sent.size
    if c.anti_amplification_limit != ANTI_AMPLIFICATION_UNLIMITED {
        c.anti_amplification_limit = max(0, c.anti_amplification_limit - size)
    }
    if sent.in_flight {
        c.cc.packet_sent(now, log, space, sent)
        c.pacer.packet_sent(now, size, c.cc.congestion_window, c.rtt.smoothed_rtt)
        if sent.ack_eliciting {
            c.spaces[space].last_ack_eliciting = sent.num
            c.pto_expired = false
        }
        c.schedule_timer(now)
        if log_enabled(log, Q_LOG_LEVEL_PACKET) {
            log_bytes_in_flight(log, c.cc.bytes_in_flight)
        }
    }
    if sent.ack_eliciting {
        c.consecutive_non_ack_eliciting_packets = 0
    } else {
        c.consecutive_non_ack_eliciting_packets += 1
    }
}

// LossState.datagram_received records a datagram (not packet!) received from the peer.
function (mutable c: &LossState).datagram_received(now: time::Time, size: integer) {
    if c.anti_amplification_limit != ANTI_AMPLIFICATION_UNLIMITED {
        c.anti_amplification_limit += 3 * size
        c.schedule_timer(now)
        if c.pto_timer_armed and not c.timer.is_zero() and not c.timer.after(now) {
            c.pto_expired = true
            c.timer = time::Time {}
        }
    }
}

// LossState.receive_ack_start starts processing an ACK frame.
// Call receiveAckRange for each range in the frame.
// Call receiveAckFrameEnd after all ranges are processed.
function (mutable c: &LossState).receive_ack_start() {
    c.ack_frame_contains_ack_eliciting = false
    c.ack_frame_rtt = -1
}

// LossState.receive_ack_range processes a range within an ACK frame.
// The ackf function is called for each newly-acknowledged packet.
function (mutable c: &LossState).receive_ack_range(now: time::Time, space: NumberSpace, range_index: integer, mutable start: PacketNumber, end: PacketNumber, ackf: (NumberSpace, &SentPacket, PacketFate) -> unit) -> Error {
    {
        let s = c.spaces[space].sent_packet_list.start()
        if start < s {
            start = s
        }
    }
    {
        let e = c.spaces[space].sent_packet_list.end()
        if end > e {
            return LocalTransportError { code: ERR_PROTOCOL_VIOLATION, reason: "acknowledgement for unsent packet" }
        }
    }
    if start >= end {
        return nil
    }
    if range_index == 0 {
        let sent = c.spaces[space].sent_packet_list.num(end - 1)
        if sent.state == SENT_PACKET_SENT {
            c.ack_frame_rtt = max(0, now.sub(sent.time))
        }
    }
    {
        let mutable pnum = start
        while pnum < end {
            let mutable sent = c.spaces[space].sent_packet_list.num(pnum)
            if sent.state == SENT_PACKET_UNSENT {
                return LocalTransportError { code: ERR_PROTOCOL_VIOLATION, reason: "acknowledgement for unsent packet" }
            }
            if sent.state != SENT_PACKET_SENT {
                pnum += 1
                continue
            }
            if pnum > c.spaces[space].max_acked {
                c.spaces[space].max_acked = pnum
            }
            sent.state = SENT_PACKET_ACKED
            c.cc.packet_acked(now, sent)
            ackf(space, sent, PACKET_ACKED)
            if sent.ack_eliciting {
                c.ack_frame_contains_ack_eliciting = true
            }
            pnum += 1
        }
    }
    return nil
}

// LossState.receive_ack_end finishes processing an ack frame.
// The lossf function is called for each packet newly detected as lost.
function (mutable c: &LossState).receive_ack_end(now: time::Time, mutable log: &slog::Logger, space: NumberSpace, ack_delay: time::Duration, lossf: (NumberSpace, &SentPacket, PacketFate) -> unit) {
    c.spaces[space].sent_packet_list.clean()
    if c.ack_frame_rtt >= 0 and c.ack_frame_contains_ack_eliciting {
        c.rtt.update_sample(now, c.handshake_confirmed, space, c.ack_frame_rtt, ack_delay, c.max_ack_delay)
    }
    if not (c.side == CLIENT_SIDE and space == INITIAL_SPACE) {
        c.pto_backoff_count = 0
    }
    c.timer = time::Time {}
    c.detect_loss(now, lossf)
    c.cc.packet_batch_end(now, log, space, &c.rtt, c.max_ack_delay)
    if log_enabled(log, Q_LOG_LEVEL_PACKET) {
        let mutable ssthresh = slog::Attr {}
        if c.cc.slow_start_threshold != math::MAX_INT {
            ssthresh = slog::int_val("ssthresh", c.cc.slow_start_threshold)
        }
        log.log_attrs(context::background(), Q_LOG_LEVEL_PACKET, "recovery:metrics_updated", slog::duration("min_rtt", c.rtt.min_rtt), slog::duration("smoothed_rtt", c.rtt.smoothed_rtt), slog::duration("latest_rtt", c.rtt.latest_rtt), slog::duration("rtt_variance", c.rtt.rttvar), slog::int_val("congestion_window", c.cc.congestion_window), slog::int_val("bytes_in_flight", c.cc.bytes_in_flight), ssthresh)
    }
}

// LossState.discard_packets declares that packets within a number space will not be delivered
// and that data contained in them should be resent.
// For example, after receiving a Retry packet we discard already-sent Initial packets.
function (mutable c: &LossState).discard_packets(space: NumberSpace, log: &slog::Logger, lossf: (NumberSpace, &SentPacket, PacketFate) -> unit) {
    {
        let mutable i = 0
        while i < c.spaces[space].sent_packet_list.size {
            let mutable sent = c.spaces[space].sent_packet_list.nth(i)
            if sent.state != SENT_PACKET_SENT {
                i += 1
                continue
            }
            sent.state = SENT_PACKET_LOST
            c.cc.packet_discarded(sent)
            lossf(space as NumberSpace, sent, PACKET_LOST)
            i += 1
        }
    }
    c.spaces[space].sent_packet_list.clean()
    if log_enabled(log, Q_LOG_LEVEL_PACKET) {
        log_bytes_in_flight(log, c.cc.bytes_in_flight)
    }
}

// LossState.discard_keys is called when dropping packet protection keys for a number space.
function (mutable c: &LossState).discard_keys(now: time::Time, log: &slog::Logger, space: NumberSpace) {
    {
        let mutable i = 0
        while i < c.spaces[space].sent_packet_list.size {
            let sent = c.spaces[space].sent_packet_list.nth(i)
            if sent.state != SENT_PACKET_SENT {
                i += 1
                continue
            }
            c.cc.packet_discarded(sent)
            i += 1
        }
    }
    c.spaces[space].sent_packet_list.discard()
    c.spaces[space].max_acked = -1
    c.spaces[space].last_ack_eliciting = -1
    c.schedule_timer(now)
    if log_enabled(log, Q_LOG_LEVEL_PACKET) {
        log_bytes_in_flight(log, c.cc.bytes_in_flight)
    }
}

function (c: &LossState).loss_duration() -> time::Duration {
    return max(9 * max(c.rtt.smoothed_rtt, c.rtt.latest_rtt) / 8, TIMER_GRANULARITY)
}

function (mutable c: &LossState).detect_loss(now: time::Time, lossf: (NumberSpace, &SentPacket, PacketFate) -> unit) {
    // https://www.rfc-editor.org/rfc/rfc9002.html#section-6.1.1-1
    const LOSS_THRESHOLD = 3
    let loss_time = now.add(-c.loss_duration())
    {
        let mutable space = 0 as NumberSpace
        while space < NUMBER_SPACE_COUNT {
            {
                let mutable i = 0
                while i < c.spaces[space].sent_packet_list.size {
                    let mutable sent = c.spaces[space].sent_packet_list.nth(i)
                    if sent.state != SENT_PACKET_SENT {
                        i += 1
                        continue
                    }
                    when {
                        c.spaces[space].max_acked - sent.num >= LOSS_THRESHOLD => {
                            sent.state = SENT_PACKET_LOST
                            lossf(space, sent, PACKET_LOST)
                            if sent.in_flight {
                                c.cc.packet_lost(now, space, sent, &c.rtt)
                            }
                        }
                        sent.num <= c.spaces[space].max_acked and not sent.time.after(loss_time) => {
                            sent.state = SENT_PACKET_LOST
                            lossf(space, sent, PACKET_LOST)
                            if sent.in_flight {
                                c.cc.packet_lost(now, space, sent, &c.rtt)
                            }
                        }
                    }
                    if sent.state != SENT_PACKET_LOST {
                        break
                    }
                    i += 1
                }
            }
            c.spaces[space].sent_packet_list.clean()
            space += 1
        }
    }
    c.schedule_timer(now)
}

// LossState.schedule_timer sets the loss or PTO timer.
// The connection is responsible for arranging for advance to be called after
// the timer expires.
// The timer may be set to a point in the past, in which advance should be called
// immediately. We don't do this here, because executing the timer can cause
// packet loss events, and it's simpler for the connection if loss events only
// occur when advancing time.
function (mutable c: &LossState).schedule_timer(now: time::Time) {
    c.pto_timer_armed = false
    let mutable oldest_potentially_lost = time::Time {}
    {
        let mutable space = 0 as NumberSpace
        while space < NUMBER_SPACE_COUNT {
            if c.spaces[space].sent_packet_list.size > 0 and c.spaces[space].sent_packet_list.start() <= c.spaces[space].max_acked {
                let first_time = c.spaces[space].sent_packet_list.nth(0).time
                if oldest_potentially_lost.is_zero() or first_time.before(oldest_potentially_lost) {
                    oldest_potentially_lost = first_time
                }
            }
            space += 1
        }
    }
    if not oldest_potentially_lost.is_zero() {
        c.timer = oldest_potentially_lost.add(c.loss_duration())
        return
    }
    if c.pto_expired {
        c.timer = time::Time {}
        return
    }
    if c.anti_amplification_limit >= 0 and c.anti_amplification_limit < MIN_PACKET_SIZE {
        c.timer = time::Time {}
        return
    }
    let mutable last = time::Time {}
    if not c.handshake_confirmed {
        {
            let mutable space = INITIAL_SPACE
            while space <= HANDSHAKE_SPACE {
                let sent = c.spaces[space].sent_packet_list.num(c.spaces[space].last_ack_eliciting)
                if sent == nil {
                    space += 1
                    continue
                }
                if last.is_zero() or last.after(sent.time) {
                    last = sent.time
                }
                space += 1
            }
        }
    } else {
        let sent = c.spaces[APP_DATA_SPACE].sent_packet_list.num(c.spaces[APP_DATA_SPACE].last_ack_eliciting)
        if sent != nil {
            last = sent.time
        }
    }
    if last.is_zero() and c.side == CLIENT_SIDE and c.spaces[HANDSHAKE_SPACE].max_acked < 0 and not c.handshake_confirmed {
        if not c.timer.is_zero() {
            c.pto_timer_armed = true
            return
        }
        last = now
    } else if last.is_zero() {
        c.timer = time::Time {}
        return
    }
    c.timer = last.add(c.pto_period())
    c.pto_timer_armed = true
}

function (mutable c: &LossState).pto_period() -> time::Duration {
    return c.pto_base_period() << c.pto_backoff_count
}

function (c: &LossState).pto_base_period() -> time::Duration {
    let mutable pto = c.rtt.smoothed_rtt + max(4 * c.rtt.rttvar, TIMER_GRANULARITY)
    if c.handshake_confirmed {
        pto += c.max_ack_delay
    }
    return pto
}

function log_bytes_in_flight(mutable log: &slog::Logger, bytes_in_flight: integer) {
    log.log_attrs(context::background(), Q_LOG_LEVEL_PACKET, "recovery:metrics_updated", slog::int_val("bytes_in_flight", bytes_in_flight))
}
