// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/vendor/golang.org/x/net/quic/conn_streams.x
module quic

import context
import sync
import sync.atomic
import time

struct StreamsState {
    queue: Queue<&Stream>,
    streams: {StreamID: MaybeStream},
    local_limit: [LocalStreamLimits; STREAM_TYPE_COUNT],
    remote_limit: [RemoteStreamLimits; STREAM_TYPE_COUNT],
    peer_initial_max_stream_data_remote: [int64; STREAM_TYPE_COUNT],
    peer_initial_max_stream_data_bidi_local: int64,
    inflow: ConnInflow,
    outflow: ConnOutflow,
    need_send: atomic::Bool,
    send_mu: sync::Mutex,
    queue_meta: StreamRing,
    queue_data: StreamRing,
}

// MaybeStream is a possibly nil *Stream. See streamsState.streams.
struct MaybeStream {
    s: &Stream,
}

function (mutable c: &Conn).streams_init() {
    c.streams.streams = ({StreamID: MaybeStream})::new()
    c.streams.queue = new_queue<&Stream>()
    c.streams.local_limit[BIDI_STREAM].init()
    c.streams.local_limit[UNI_STREAM].init()
    c.streams.remote_limit[BIDI_STREAM].init(c.config.max_bidi_remote_streams_inner())
    c.streams.remote_limit[UNI_STREAM].init(c.config.max_uni_remote_streams_inner())
    c.inflow_init()
}

function (mutable c: &Conn).streams_cleanup() {
    c.streams.queue.close(err_conn_closed)
    c.streams.local_limit[BIDI_STREAM].conn_has_closed()
    c.streams.local_limit[UNI_STREAM].conn_has_closed()
    for s in c.streams.streams.values() {
        if s.s != nil {
            s.s.conn_has_closed()
        }
    }
}

// Conn.accept_stream waits for and returns the next stream created by the peer.
export function (mutable c: &Conn).accept_stream(ctx: context::Context) -> (&Stream, Error) {
    return c.streams.queue.get(ctx)
}

// Conn.new_stream creates a stream.
// If the peer's maximum stream limit for the connection has been reached,
// NewStream blocks until the limit is increased or the context expires.
export function (mutable c: &Conn).new_stream(ctx: context::Context) -> (&Stream, Error) {
    return c.new_local_stream(ctx, BIDI_STREAM)
}

// Conn.new_send_only_stream creates a unidirectional, send-only stream.
// If the peer's maximum stream limit for the connection has been reached,
// NewSendOnlyStream blocks until the limit is increased or the context expires.
export function (mutable c: &Conn).new_send_only_stream(ctx: context::Context) -> (&Stream, Error) {
    return c.new_local_stream(ctx, UNI_STREAM)
}

function (mutable c: &Conn).new_local_stream(ctx: context::Context, styp: StreamType) -> (&Stream, Error) {
    let (num, err) = c.streams.local_limit[styp].open(ctx, c)
    if err != nil {
        return (nil, err)
    }
    let mutable s = new_stream(c, new_stream_id(c.side, styp, num))
    s.outmaxbuf = c.config.max_stream_write_buffer_size_inner()
    s.outwin = c.streams.peer_initial_max_stream_data_remote[styp]
    if styp == BIDI_STREAM {
        s.inmaxbuf = c.config.max_stream_read_buffer_size_inner()
        s.inwin = c.config.max_stream_read_buffer_size_inner()
    }
    s.in_unlock()
    s.out_unlock()
    {
        let err = c.run_on_loop(ctx, function(now: time::Time, mutable c: &Conn) {
            c.streams.streams[s.id_field] = MaybeStream { s: s }
        })
        if err != nil {
            return (nil, err)
        }
    }
    return (s, nil)
}

// StreamFrameType identifies which direction of a stream,
// from the local perspective, a frame is associated with.
// For example, STREAM is a recvStream frame,
// because it carries data from the peer to us.
type StreamFrameType = uint8

const SEND_STREAM: StreamFrameType = 0

const RECV_STREAM: StreamFrameType = 1

// Conn.stream_for_id returns the stream with the given id.
// If the stream does not exist, it returns nil.
function (c: &Conn).stream_for_id(id: StreamID) -> &Stream {
    return c.streams.streams[id].s
}

// Conn.stream_for_frame returns the stream with the given id.
// If the stream does not exist, it may be created.
// streamForFrame aborts the connection if the stream id, state, and frame type don't align.
// For example, it aborts the connection with a STREAM_STATE error if a MAX_DATA frame
// is received for a receive-only stream, or if the peer attempts to create a stream that
// should be originated locally.
// streamForFrame returns nil if the stream no longer exists or if an error occurred.
function (mutable c: &Conn).stream_for_frame(now: time::Time, id: StreamID, ftype: StreamFrameType) -> &Stream {
    if id.stream_type() == UNI_STREAM {
        if (id.initiator() == c.side) != (ftype == SEND_STREAM) {
            c.abort_inner(now, LocalTransportError { code: ERR_STREAM_STATE, reason: "invalid frame for unidirectional stream" })
            return nil
        }
    }
    let (ms, is_open) = c.streams.streams[id]
    if ms.s != nil {
        return ms.s
    }
    let num = id.num()
    let styp = id.stream_type()
    if id.initiator() == c.side {
        if c.streams.local_limit[styp].was_opened(num) {
            return nil
        }
        c.abort_inner(now, LocalTransportError { code: ERR_STREAM_STATE, reason: "received frame for unknown stream" })
        return nil
    } else {
        if not is_open and num < c.streams.remote_limit[styp].opened {
            return nil
        }
    }
    let prev_opened = c.streams.remote_limit[styp].opened
    {
        let err = c.streams.remote_limit[styp].open(id)
        if err != nil {
            c.abort_inner(now, err)
            return nil
        }
    }
    {
        let mutable n = new_stream_id(id.initiator(), id.stream_type(), prev_opened)
        while n < id {
            c.streams.streams[n] = MaybeStream {}
            n += 4
        }
    }
    let mutable s = new_stream(c, id)
    s.inmaxbuf = c.config.max_stream_read_buffer_size_inner()
    s.inwin = c.config.max_stream_read_buffer_size_inner()
    if id.stream_type() == BIDI_STREAM {
        s.outmaxbuf = c.config.max_stream_write_buffer_size_inner()
        s.outwin = c.streams.peer_initial_max_stream_data_bidi_local
    }
    s.in_unlock()
    s.out_unlock()
    c.streams.streams[id] = MaybeStream { s: s }
    c.streams.queue.put(s)
    return s
}

// Conn.maybe_queue_stream_for_send marks a stream as containing frames that need sending.
function (mutable c: &Conn).maybe_queue_stream_for_send(mutable s: &Stream, mutable state: StreamState) {
    if state.want_queue() == state.in_queue() {
        return
    }
    c.streams.send_mu.lock()
    defer c.streams.send_mu.unlock()
    state = s.state.load()
    c.queue_stream_for_send_locked(s, state)
    c.streams.need_send.store(true)
    c.wake()
}

// Conn.queue_stream_for_send_locked moves a stream to the correct send queue,
// or removes it from all queues.
// state is the last known stream state.
function (mutable c: &Conn).queue_stream_for_send_locked(mutable s: &Stream, mutable state: StreamState) {
    loop {
        let want_queue = state.want_queue()
        let in_queue = state.in_queue()
        if in_queue == want_queue {
            return
        }
        when in_queue is {
            META_QUEUE => {
                c.streams.queue_meta.remove(s)
            }
            DATA_QUEUE => {
                c.streams.queue_data.remove(s)
            }
        }
        when want_queue is {
            META_QUEUE => {
                c.streams.queue_meta.append(s)
                state = s.state.set(STREAM_QUEUE_META, STREAM_QUEUE_META | STREAM_QUEUE_DATA)
            }
            DATA_QUEUE => {
                c.streams.queue_data.append(s)
                state = s.state.set(STREAM_QUEUE_DATA, STREAM_QUEUE_META | STREAM_QUEUE_DATA)
            }
            NO_QUEUE => {
                state = s.state.set(0, STREAM_QUEUE_META | STREAM_QUEUE_DATA)
            }
        }
    }
}

// Conn.append_stream_frames writes stream-related frames to the current packet.
// It returns true if no more frames need appending,
// false if not everything fit in the current packet.
function (mutable c: &Conn).append_stream_frames(w: &PacketWriter, pnum: PacketNumber, pto: boolean) -> boolean {
    if not c.append_max_data_frame(w, pnum, pto) {
        return false
    }
    if pto {
        return c.append_stream_frames_pto(w, pnum)
    }
    if not c.streams.need_send.load() {
        return c.append_max_streams(w, pnum, pto)
    }
    c.streams.send_mu.lock()
    defer c.streams.send_mu.unlock()
    while c.streams.queue_meta.head != nil {
        let mutable s = c.streams.queue_meta.head
        let mutable state = s.state.load()
        if state & (STREAM_QUEUE_META | STREAM_CONN_REMOVED) != STREAM_QUEUE_META {
            panic("BUG: queueMeta stream is not streamQueueMeta")
        }
        if state & STREAM_IN_SEND_META != 0 {
            s.ingate.lock()
            let ok = s.append_in_frames_locked(w, pnum, pto)
            state = s.in_unlock_no_queue()
            if not ok {
                return false
            }
            if state & STREAM_IN_SEND_META != 0 {
                panic("BUG: streamInSendMeta set after successfully appending frames")
            }
        }
        if state & STREAM_OUT_SEND_META != 0 {
            s.outgate.lock()
            let ok = s.append_out_frames_locked(w, pnum, pto)
            state = s.out_unlock_no_queue()
            if not ok and state & STREAM_OUT_SEND_META != 0 {
                return false
            }
            if state & STREAM_OUT_SEND_META != 0 {
                panic("BUG: streamOutSendMeta set after successfully appending frames")
            }
        }
        c.streams.queue_meta.remove(s)
        if state & (STREAM_IN_DONE | STREAM_OUT_DONE) == STREAM_IN_DONE | STREAM_OUT_DONE {
            state = s.state.set(STREAM_CONN_REMOVED, STREAM_QUEUE_META | STREAM_CONN_REMOVED)
            c.streams.streams.remove(s.id_field)
            if s.id_field.initiator() != c.side {
                c.streams.remote_limit[s.id_field.stream_type()].close()
            }
        } else {
            state = s.state.set(0, STREAM_QUEUE_META | STREAM_CONN_REMOVED)
        }
        c.queue_stream_for_send_locked(s, state)
    }
    if not c.append_max_streams(w, pnum, pto) {
        return false
    }
    while c.streams.queue_data.head != nil {
        let avail = c.streams.outflow.avail()
        if avail == 0 {
            break
        }
        let mutable s = c.streams.queue_data.head
        s.outgate.lock()
        let ok = s.append_out_frames_locked(w, pnum, pto)
        let mutable state = s.out_unlock_no_queue()
        if not ok {
            if avail > 512 {
                c.streams.queue_data.head = s.next
            }
            return false
        }
        if state & STREAM_QUEUE_DATA == 0 {
            panic("BUG: queueData stream is not streamQueueData")
        }
        if state & STREAM_OUT_SEND_DATA != 0 {
            if c.streams.outflow.avail() != 0 {
                panic("BUG: streamOutSendData set and flow control available after send")
            }
            c.streams.queue_data.head = s.next
            return true
        }
        c.streams.queue_data.remove(s)
        state = s.state.set(0, STREAM_QUEUE_DATA)
        c.queue_stream_for_send_locked(s, state)
    }
    if c.streams.queue_meta.head == nil and c.streams.queue_data.head == nil {
        c.streams.need_send.store(false)
    }
    return true
}

// Conn.append_stream_frames_pto writes stream-related frames to the current packet
// for a PTO probe.
// It returns true if no more frames need appending,
// false if not everything fit in the current packet.
function (mutable c: &Conn).append_stream_frames_pto(w: &PacketWriter, pnum: PacketNumber) -> boolean {
    const PTO = true
    if not c.append_max_streams(w, pnum, PTO) {
        return false
    }
    c.streams.send_mu.lock()
    defer c.streams.send_mu.unlock()
    for ms in c.streams.streams.values() {
        let mutable s = ms.s
        if s == nil {
            continue
        }
        const PTO = true
        s.ingate.lock()
        let in_ok = s.append_in_frames_locked(w, pnum, PTO)
        s.in_unlock_no_queue()
        if not in_ok {
            return false
        }
        s.outgate.lock()
        let out_ok = s.append_out_frames_locked(w, pnum, PTO)
        s.out_unlock_no_queue()
        if not out_ok {
            return false
        }
    }
    return true
}

function (mutable c: &Conn).append_max_streams(w: &PacketWriter, pnum: PacketNumber, pto: boolean) -> boolean {
    if not c.streams.remote_limit[UNI_STREAM].append_frame(w, UNI_STREAM, pnum, pto) {
        return false
    }
    if not c.streams.remote_limit[BIDI_STREAM].append_frame(w, BIDI_STREAM, pnum, pto) {
        return false
    }
    return true
}

// A streamRing is a circular linked list of streams.
struct StreamRing {
    head: &Stream,
}

// StreamRing.remove removes s from the ring.
// s must be on the ring.
function (mutable r: &StreamRing).remove(mutable s: &Stream) {
    if s.next == s {
        r.head = nil
    } else {
        s.prev.next = s.next
        s.next.prev = s.prev
        if r.head == s {
            r.head = s.next
        }
    }
}

// StreamRing.append places s at the last position in the ring.
// s must not be attached to any ring.
function (mutable r: &StreamRing).append(mutable s: &Stream) {
    if r.head == nil {
        r.head = s
        s.next = s
        s.prev = s
    } else {
        s.prev = r.head.prev
        s.next = r.head
        s.prev.next = s
        s.next.prev = s
    }
}
