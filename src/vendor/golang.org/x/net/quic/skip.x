// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/skip.go
module quic

// SkipState is state for optimistic ACK defenses.
// An endpoint performs an optimistic ACK attack by sending acknowledgements for packets
// which it has not received, potentially convincing the sender's congestion controller to
// send at rates beyond what the network supports.
// We defend against this by periodically skipping packet numbers.
// Receiving an ACK for an unsent packet number is a PROTOCOL_VIOLATION error.
// We only skip packet numbers in the Application Data number space.
// The total data sent in the Initial/Handshake spaces should generally fit into
// the initial congestion window.
// https://www.rfc-editor.org/rfc/rfc9000.html#section-21.4
struct SkipState {
    skip: PacketNumber,
    max_skip: int64,
}

function (mutable ss: &SkipState).init(c: &Conn) {
    ss.max_skip = 256
    ss.update_number_skip(c)
}

// SkipState.should_skip returns whether we should skip the given packet number.
function (ss: &SkipState).should_skip(num: PacketNumber) -> boolean {
    return ss.skip == num
}

// SkipState.update_number_skip schedules a packet to be skipped after skipping lastSkipped.
function (mutable ss: &SkipState).update_number_skip(mutable c: &Conn) {
    // Send at least this many packets before skipping.
    // Limits the impact of skipping a little,
    // plus allows most tests to ignore skipping.
    const MIN_SKIP = 64
    let skip = MIN_SKIP + c.prng.int64_n(ss.max_skip - MIN_SKIP)
    ss.skip += skip as PacketNumber
    if ss.max_skip < 128 * 1024 {
        ss.max_skip *= 2
    }
}
