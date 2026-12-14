// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/pacer.go
module quic

import time

// A pacerState controls the rate at which packets are sent using a leaky-bucket rate limiter.
// The pacer limits the maximum size of a burst of packets.
// When a burst exceeds this limit, it spreads subsequent packets
// over time.
// The bucket is initialized to the maximum burst size (ten packets by default),
// and fills at the rate:
// 1.25 * congestion_window / smoothed_rtt
// A sender can send one congestion window of packets per RTT,
// since the congestion window consumed by each packet is returned
// one round-trip later by the responding ack.
// The pacer permits sending at slightly faster than this rate to
// avoid underutilizing the congestion window.
// The pacer permits the bucket to become negative, and permits
// sending when non-negative. This biases slightly in favor of
// sending packets over limiting them, and permits bursts one
// packet greater than the configured maximum, but permits the pacer
// to be ignorant of the maximum packet size.
// https://www.rfc-editor.org/rfc/rfc9002.html#section-7.7
struct PacerState {
    bucket: integer,
    max_bucket: integer,
    timer_granularity: time::Duration,
    last_update: time::Time,
    next_send: time::Time,
}

function (mutable p: &PacerState).init(now: time::Time, max_burst: integer, timer_granularity: time::Duration) {
    p.max_bucket = max_burst
    p.bucket = p.max_bucket
    p.timer_granularity = timer_granularity
    p.last_update = now
    p.next_send = now
}

// pacer_bytes_for_interval returns the number of bytes permitted over an interval.
// rate  = 1.25 * congestion_window / smoothed_rtt
// bytes = interval * rate
// https://www.rfc-editor.org/rfc/rfc9002#section-7.7-6
function pacer_bytes_for_interval(interval: time::Duration, congestion_window: integer, rtt: time::Duration) -> integer {
    let mutable bytes = (interval as int64) * (congestion_window as int64) / (rtt as int64)
    bytes = bytes * 5 / 4
    return bytes as integer
}

// pacer_interval_for_bytes returns the amount of time required for a number of bytes.
// time_per_byte = (smoothed_rtt / congestion_window) / 1.25
// interval      = time_per_byte * bytes
// https://www.rfc-editor.org/rfc/rfc9002#section-7.7-8
function pacer_interval_for_bytes(bytes: integer, congestion_window: integer, rtt: time::Duration) -> time::Duration {
    let mutable interval = (rtt as int64) * (bytes as int64) / (congestion_window as int64)
    interval = interval * 4 / 5
    return interval as time::Duration
}

// PacerState.advance is called when time passes.
function (mutable p: &PacerState).advance(now: time::Time, congestion_window: integer, rtt: time::Duration) {
    let mutable elapsed = now.sub(p.last_update)
    if elapsed < 0 {
        elapsed = 0
        p.next_send = now
        if p.bucket < 0 {
            p.bucket = 0
        }
    }
    p.last_update = now
    if rtt == 0 {
        p.bucket = p.max_bucket
        return
    }
    let delta = pacer_bytes_for_interval(elapsed, congestion_window, rtt)
    p.bucket = min(p.bucket + delta, p.max_bucket)
}

// PacerState.packet_sent is called to record transmission of a packet.
function (mutable p: &PacerState).packet_sent(now: time::Time, size: integer, congestion_window: integer, rtt: time::Duration) {
    p.bucket -= size
    if p.bucket < -congestion_window {
        p.bucket = -congestion_window
    }
    if p.bucket >= 0 {
        p.next_send = now
        return
    }
    let delay = pacer_interval_for_bytes(-p.bucket, congestion_window, rtt)
    p.next_send = now.add(delay)
}

// PacerState.can_send reports whether a packet can be sent now.
// If it returns false, next is the time when the next packet can be sent.
function (p: &PacerState).can_send(now: time::Time) -> (boolean, time::Time) {
    if p.next_send.after(now.add(p.timer_granularity)) {
        return (false, p.next_send)
    }
    return (true, time::Time {})
}
