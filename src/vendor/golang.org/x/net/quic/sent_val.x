// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/sent_val.go
module quic

// A sentVal tracks sending some piece of information to the peer.
// It tracks whether the information has been sent, acked, and
// (when in-flight) the most recent packet to carry it.
// For example, a sentVal can track sending of a RESET_STREAM frame.
// - unset: stream is active, no need to send RESET_STREAM
// - unsent: we should send a RESET_STREAM, but have not yet
// - sent: we have sent a RESET_STREAM, but have not received an ack
// - received: we have sent a RESET_STREAM, and the peer has acked the packet that contained it
// In the "sent" state, a sentVal also tracks the latest packet number to carry
// the information. (QUIC packet numbers are always at most 62 bits in size,
// so the sentVal keeps the number in the low 62 bits and the state in the high 2 bits.)
type SentVal = uint64

const SENT_VAL_UNSET = 0

const SENT_VAL_UNSENT = 1 << 62

const SENT_VAL_SENT = 2 << 62

const SENT_VAL_RECEIVED = 3 << 62

const SENT_VAL_STATE_MASK = 3 << 62

// SentVal.is_set reports whether the value is set.
function (s: SentVal).is_set() -> boolean {
    return s != 0
}

// SentVal.should_send reports whether the value is set and has not been sent to the peer.
function (s: SentVal).should_send() -> boolean {
    return s.state() == SENT_VAL_UNSENT
}

// SentVal.should_send_pto reports whether the value needs to be sent to the peer.
// The value needs to be sent if it is set and has not been sent.
// If pto is true, indicating that we are sending a PTO probe, the value
// should also be sent if it is set and has not been acknowledged.
function (s: SentVal).should_send_pto(pto: boolean) -> boolean {
    let st = s.state()
    return st == SENT_VAL_UNSENT or (pto and st == SENT_VAL_SENT)
}

// SentVal.is_received reports whether the value has been received by the peer.
function (s: SentVal).is_received() -> boolean {
    return s == SENT_VAL_RECEIVED
}

// SentVal.set sets the value and records that it should be sent to the peer.
// If the value has already been sent, it is not resent.
function (mutable s: &SentVal).set() {
    if *s == 0 {
        *s = SENT_VAL_UNSENT
    }
}

// reset sets the value to the unsent state.
function (mutable s: &SentVal).set_unsent() {
    *s = SENT_VAL_UNSENT
}

// SentVal.clear sets the value to the unset state.
function (mutable s: &SentVal).clear() {
    *s = SENT_VAL_UNSET
}

// SentVal.set_sent sets the value to the send state and records the number of the most recent
// packet containing the value.
function (mutable s: &SentVal).set_sent(pnum: PacketNumber) {
    *s = SENT_VAL_SENT | (pnum as SentVal)
}

// SentVal.set_received sets the value to the received state.
function (mutable s: &SentVal).set_received() {
    *s = SENT_VAL_RECEIVED
}

// SentVal.ack_or_loss reports that an acknowledgement has been received for the value,
// or that the packet carrying the value has been lost.
function (mutable s: &SentVal).ack_or_loss(pnum: PacketNumber, fate: PacketFate) {
    if fate == PACKET_ACKED {
        *s = SENT_VAL_RECEIVED
    } else if *s == (pnum as SentVal) | SENT_VAL_SENT {
        *s = SENT_VAL_UNSENT
    }
}

// SentVal.ack_latest_or_loss reports that an acknowledgement has been received for the value,
// or that the packet carrying the value has been lost.
// The value is set to the acked state only if pnum is the latest packet containing it.
// We use this to handle acks for data that varies every time it is sent.
// For example, if we send a MAX_DATA frame followed by an updated MAX_DATA value in a
// second packet, we consider the data sent only upon receiving an ack for the most
// recent value.
function (mutable s: &SentVal).ack_latest_or_loss(pnum: PacketNumber, fate: PacketFate) {
    if fate == PACKET_ACKED {
        if *s == (pnum as SentVal) | SENT_VAL_SENT {
            *s = SENT_VAL_RECEIVED
        }
    } else {
        if *s == (pnum as SentVal) | SENT_VAL_SENT {
            *s = SENT_VAL_UNSENT
        }
    }
}

function (s: SentVal).state() -> uint64 {
    return (s as uint64) & SENT_VAL_STATE_MASK
}
