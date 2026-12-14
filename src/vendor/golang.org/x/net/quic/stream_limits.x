// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/stream_limits.go
module quic

import context

// LocalStreamLimits are limits on the number of open streams created by us.
struct LocalStreamLimits {
    gate: Gate,
    max: int64,
    opened: int64,
}

function (mutable lim: &LocalStreamLimits).init() {
    lim.gate = new_gate()
}

// LocalStreamLimits.open creates a new local stream, blocking until MAX_STREAMS quota is available.
function (mutable lim: &LocalStreamLimits).open(ctx: context::Context, c: &Conn) -> (int64, Error) {
    let mutable num: int64 = 0
    {
        let err = lim.gate.wait_and_lock(ctx)
        if err != nil {
            return (0, err)
        }
    }
    defer lim.unlock()
    if lim.opened < 0 {
        return (0, err_conn_closed)
    }
    num = lim.opened
    lim.opened += 1
    return (num, nil)
}

// LocalStreamLimits.unlock is a wrapper around lim.gate.unlock. This should be used in lieu of
// lim.gate.unlock directly so that out gate-state-setting logic is consistent
// across multiple calls.
function (mutable lim: &LocalStreamLimits).unlock() {
    lim.gate.unlock(lim.opened < lim.max)
}

// LocalStreamLimits.was_opened reports whether the given stream was opened by us.
function (mutable lim: &LocalStreamLimits).was_opened(num: int64) -> boolean {
    lim.gate.lock()
    defer lim.unlock()
    return num < lim.opened
}

// LocalStreamLimits.conn_has_closed indicates the connection has been closed, locally or by the peer.
function (mutable lim: &LocalStreamLimits).conn_has_closed() {
    lim.gate.lock()
    lim.opened = -1
    lim.unlock()
}

// LocalStreamLimits.set_max sets the MAX_STREAMS provided by the peer.
function (mutable lim: &LocalStreamLimits).set_max(max_streams: int64) {
    lim.gate.lock()
    lim.max = max(lim.max, max_streams)
    lim.unlock()
}

// RemoteStreamLimits are limits on the number of open streams created by the peer.
struct RemoteStreamLimits {
    max: int64,
    opened: int64,
    closed: int64,
    max_open: int64,
    send_max: SentVal,
}

function (mutable lim: &RemoteStreamLimits).init(max_open: int64) {
    lim.max_open = max_open
    lim.max = min(max_open, IMPLICIT_STREAM_LIMIT)
    lim.opened = 0
}

// RemoteStreamLimits.open handles the peer opening a new stream.
function (mutable lim: &RemoteStreamLimits).open(id: StreamID) -> Error {
    let num = id.num()
    if num >= lim.max {
        return LocalTransportError { code: ERR_STREAM_LIMIT, reason: "stream limit exceeded" }
    }
    if num >= lim.opened {
        lim.opened = num + 1
        lim.maybe_update_max()
    }
    return nil
}

// RemoteStreamLimits.close handles the peer closing an open stream.
function (mutable lim: &RemoteStreamLimits).close() {
    lim.closed += 1
    lim.maybe_update_max()
}

// RemoteStreamLimits.maybe_update_max updates the MAX_STREAMS value we will send to the peer.
function (mutable lim: &RemoteStreamLimits).maybe_update_max() {
    let new_max = min(lim.closed + lim.max_open, lim.opened + IMPLICIT_STREAM_LIMIT)
    let avail = lim.max - lim.opened
    if new_max > lim.max and (avail < 8 or new_max - lim.max >= 2 * avail) {
        lim.max = new_max
        lim.send_max.set_unsent()
    }
}

// RemoteStreamLimits.append_frame appends a MAX_STREAMS frame to the current packet, if necessary.
// It returns true if no more frames need appending,
// false if not everything fit in the current packet.
function (mutable lim: &RemoteStreamLimits).append_frame(mutable w: &PacketWriter, typ: StreamType, pnum: PacketNumber, pto: boolean) -> boolean {
    if lim.send_max.should_send_pto(pto) {
        if not w.append_max_streams_frame(typ, lim.max) {
            return false
        }
        lim.send_max.set_sent(pnum)
    }
    return true
}
