// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/acks.go
module quic

import time

// AckState tracks packets received from a peer within a number space.
// It handles packet deduplication (don't process the same packet twice) and
// determines the timing and content of ACK frames.
struct AckState {
    seen: Rangeset<PacketNumber>,
    next_ack: time::Time,
    max_recv_time: time::Time,
    max_ack_eliciting: PacketNumber,
    unacked_ack_eliciting: integer,
    ecn: EcnCounts,
}

struct EcnCounts {
    t0: integer,
    t1: integer,
    ce: integer,
}

// AckState.should_process reports whether a packet should be handled or discarded.
function (acks: &AckState).should_process(num: PacketNumber) -> boolean {
    if acks.seen.min() as PacketNumber > num {
        return false
    }
    if acks.seen.contains(num) {
        return false
    }
    return true
}

// AckState.receive records receipt of a packet.
function (mutable acks: &AckState).receive(now: time::Time, space: NumberSpace, num: PacketNumber, ack_eliciting: boolean, ecn: EcnBits) {
    if ack_eliciting {
        acks.unacked_ack_eliciting += 1
        if acks.must_ack_immediately(space, num, ecn) {
            acks.next_ack = now
        } else if acks.next_ack.is_zero() {
            acks.next_ack = now.add(MAX_ACK_DELAY - TIMER_GRANULARITY)
        }
        if num > acks.max_ack_eliciting {
            acks.max_ack_eliciting = num
        }
    }
    acks.seen.add(num, num + 1)
    if num == acks.seen.max() {
        acks.max_recv_time = now
    }
    when ecn is {
        ECN_ECT0 => {
            acks.ecn.t0 += 1
        }
        ECN_ECT1 => {
            acks.ecn.t1 += 1
        }
        ECN_CE => {
            acks.ecn.ce += 1
        }
    }
    // Limit the total number of ACK ranges by dropping older ranges.
    // Remembering more ranges results in larger ACK frames.
    // Remembering a large number of ranges could result in ACK frames becoming
    // too large to fit in a packet, in which case we will silently drop older
    // ranges during packet construction.
    // Remembering fewer ranges can result in unnecessary retransmissions,
    // since we cannot accept packets older than the oldest remembered range.
    // The limit here is completely arbitrary. If it seems wrong, it probably is.
    // https://www.rfc-editor.org/rfc/rfc9000#section-13.2.3
    const MAX_ACK_RANGES = 8
    {
        let overflow = acks.seen.num_ranges() - MAX_ACK_RANGES
        if overflow > 0 {
            acks.seen.removeranges(0, overflow)
        }
    }
}

// AckState.must_ack_immediately reports whether an ack-eliciting packet must be acknowledged immediately,
// or whether the ack may be deferred.
function (acks: &AckState).must_ack_immediately(space: NumberSpace, num: PacketNumber, ecn: EcnBits) -> boolean {
    if space != APP_DATA_SPACE {
        return true
    }
    if num < acks.max_ack_eliciting {
        return true
    }
    if acks.seen.range_containing(acks.max_ack_eliciting).end != num {
        return true
    }
    if ecn == ECN_CE {
        return true
    }
    let mutable packets_before_ack = 2
    if acks.seen.max() > 100 {
        packets_before_ack = 10
    }
    return acks.unacked_ack_eliciting >= packets_before_ack
}

// AckState.should_send_ack reports whether the connection should send an ACK frame at this time,
// in an ACK-only packet if necessary.
function (acks: &AckState).should_send_ack(now: time::Time) -> boolean {
    return not acks.next_ack.is_zero() and not acks.next_ack.after(now)
}

// AckState.acks_to_send returns the set of packet numbers to ACK at this time, and the current ack delay.
// It may return acks even if shouldSendAck returns false, when there are unacked
// ack-eliciting packets whose ack is being delayed.
function (acks: &AckState).acks_to_send(now: time::Time) -> (Rangeset<PacketNumber>, time::Duration) {
    if acks.next_ack.is_zero() and acks.unacked_ack_eliciting == 0 {
        return (nil, 0)
    }
    let mutable delay = now.sub(acks.max_recv_time)
    if delay < 0 {
        delay = 0
    }
    return (acks.seen, delay)
}

// AckState.sent_ack records that an ACK frame has been sent.
function (mutable acks: &AckState).sent_ack() {
    acks.next_ack = time::Time {}
    acks.unacked_ack_eliciting = 0
}

// AckState.handle_ack records that an ack has been received for a ACK frame we sent
// containing the given Largest Acknowledged field.
function (mutable acks: &AckState).handle_ack(largest_acked: PacketNumber) {
    acks.seen.sub(0, acks.seen.range_containing(largest_acked).start)
}

// AckState.largest_seen reports the largest seen packet.
function (acks: &AckState).largest_seen() -> PacketNumber {
    return acks.seen.max()
}
