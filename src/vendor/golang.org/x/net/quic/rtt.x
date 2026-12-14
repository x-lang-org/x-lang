// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/rtt.go
module quic

import time

struct RttState {
    min_rtt: time::Duration,
    latest_rtt: time::Duration,
    smoothed_rtt: time::Duration,
    rttvar: time::Duration,
    first_sample_time: time::Time,
}

function (mutable r: &RttState).init() {
    r.min_rtt = -1
    // "[...] the initial RTT SHOULD be set to 333 milliseconds."
    // https://www.rfc-editor.org/rfc/rfc9002.html#section-6.2.2-1
    const INITIAL_RTT = 333 * time::MILLISECOND
    r.smoothed_rtt = INITIAL_RTT
    r.rttvar = INITIAL_RTT / 2
}

function (mutable r: &RttState).establish_persistent_congestion() {
    r.min_rtt = r.latest_rtt
}

// RttState.update_sample is called when we generate a new RTT sample.
// https://www.rfc-editor.org/rfc/rfc9002.html#section-5
function (mutable r: &RttState).update_sample(now: time::Time, handshake_confirmed: boolean, space_id: NumberSpace, latest_rtt: time::Duration, mutable ack_delay: time::Duration, max_ack_delay: time::Duration) {
    r.latest_rtt = latest_rtt
    if r.min_rtt < 0 {
        r.min_rtt = latest_rtt
        r.smoothed_rtt = latest_rtt
        r.rttvar = latest_rtt / 2
        r.first_sample_time = now
        return
    }
    r.min_rtt = min(r.min_rtt, latest_rtt)
    if handshake_confirmed {
        ack_delay = min(ack_delay, max_ack_delay)
    }
    let mutable adjusted_rtt = latest_rtt - ack_delay
    if adjusted_rtt < r.min_rtt {
        adjusted_rtt = latest_rtt
    }
    let rttvar_sample = abs(r.smoothed_rtt - adjusted_rtt)
    r.rttvar = (3 * r.rttvar + rttvar_sample) / 4
    r.smoothed_rtt = (7 * r.smoothed_rtt + adjusted_rtt) / 8
}
