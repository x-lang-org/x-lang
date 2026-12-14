// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/writesched.go
module http2

import fmt

// WriteScheduler is the interface implemented by HTTP/2 write schedulers.
// Methods are never called concurrently.
export interface WriteScheduler {
    function open_stream(stream_id: uint32, options: OpenStreamOptions)
    function close_stream(stream_id: uint32)
    function adjust_stream(stream_id: uint32, priority: PriorityParam)
    function push(wr: FrameWriteRequest)
    function pop() -> (FrameWriteRequest, boolean)
}

// OpenStreamOptions specifies extra options for WriteScheduler.OpenStream.
export struct OpenStreamOptions {
    export pusher_id: uint32,
    priority: PriorityParam,
}

// FrameWriteRequest is a request to write a frame.
export struct FrameWriteRequest {
    write: WriteFramer,
    stream: &Stream,
    done: Channel<Error>,
}

// FrameWriteRequest.stream_id returns the id of the stream this frame will be written to.
// 0 is used for non-stream frames such as PING and SETTINGS.
export function (wr: FrameWriteRequest).stream_id() -> uint32 {
    if wr.stream == nil {
        {
            let (se, ok) = try_as<StreamError>(wr.write)
            if ok {
                return se.stream_id
            }
        }
        return 0
    }
    return wr.stream.id
}

// FrameWriteRequest.is_control reports whether wr is a control frame for MaxQueuedControlFrames
// purposes. That includes non-stream frames and RST_STREAM frames.
function (wr: FrameWriteRequest).is_control() -> boolean {
    return wr.stream == nil
}

// FrameWriteRequest.data_size returns the number of flow control bytes that must be consumed
// to write this entire frame. This is 0 for non-DATA frames.
export function (wr: FrameWriteRequest).data_size() -> integer {
    {
        let (wd, ok) = try_as<&WriteData>(wr.write)
        if ok {
            return wd.p.length()
        }
    }
    return 0
}

// FrameWriteRequest.consume consumes min(n, available) bytes from this frame, where available
// is the number of flow control bytes available on the stream. Consume returns
// 0, 1, or 2 frames, where the integer return value gives the number of frames
// returned.
// If flow control prevents consuming any bytes, this returns (_, _, 0). If
// the entire frame was consumed, this returns (wr, _, 1). Otherwise, this
// returns (consumed, rest, 2), where 'consumed' contains the consumed bytes and
// 'rest' contains the remaining bytes. The consumed bytes are deducted from the
// underlying stream's flow control budget.
export function (mutable wr: FrameWriteRequest).consume(n: int32) -> (FrameWriteRequest, FrameWriteRequest, integer) {
    let empty = FrameWriteRequest {}
    let (wd, mutable ok) = try_as<&WriteData>(wr.write)
    if not ok or wd.p.length() == 0 {
        return (wr, empty, 1)
    }
    let mutable avail: int32 = 0
    (avail, ok) = wr.stream.flow.available()
    if not ok {
        return (empty, empty, 0)
    }
    let mutable allowed = min(n, avail)
    if wr.stream.sc.max_frame_size < allowed {
        allowed = wr.stream.sc.max_frame_size
    }
    if allowed <= 0 {
        return (empty, empty, 0)
    }
    if wd.p.length() > allowed as integer {
        wr.stream.flow.take(allowed)
        let consumed = FrameWriteRequest { stream: wr.stream, write: &WriteData { stream_id: wd.stream_id, p: wd.p[..<allowed], end_stream: false }, done: nil }
        let rest = FrameWriteRequest { stream: wr.stream, write: &WriteData { stream_id: wd.stream_id, p: wd.p[allowed..], end_stream: wd.end_stream }, done: wr.done }
        return (consumed, rest, 2)
    }
    wr.stream.flow.take(wd.p.length() as int32)
    return (wr, empty, 1)
}

// FrameWriteRequest.string is for debugging only.
export function (wr: FrameWriteRequest).string() -> string {
    let mutable des: string = ""
    {
        let (s, ok) = try_as<fmt::Stringer>(wr.write)
        if ok {
            des = s.string()
        } else {
            des = fmt::sprintf("%T", wr.write)
        }
    }
    return fmt::sprintf("[FrameWriteRequest stream=%d, ch=%v, writer=%v]", wr.stream_id(), wr.done != nil, des)
}

// FrameWriteRequest.reply_to_writer sends err to wr.done and panics if the send must block
// This does nothing if wr.done is nil.
function (mutable wr: &FrameWriteRequest).reply_to_writer(err: Error) {
    if wr.done == nil {
        return
    }
    wait race {
        wr.done.send(err) => {
        }
        _ => {
            panic(fmt::sprintf("unbuffered done channel passed in for type %T", wr.write))
        }
    }
    wr.write = nil
}

// WriteQueue is used by implementations of WriteScheduler.
// Each writeQueue contains a queue of FrameWriteRequests, meant to store all
// FrameWriteRequests associated with a given stream. This is implemented as a
// two-stage queue: currQueue[currPos:] and nextQueue. Removing an item is done
// by incrementing currPos of currQueue. Adding an item is done by appending it
// to the nextQueue. If currQueue is empty when trying to remove an item, we
// can swap currQueue and nextQueue to remedy the situation.
// This two-stage queue is analogous to the use of two lists in Okasaki's
// purely functional queue but without the overhead of reversing the list when
// swapping stages.
// writeQueue also contains prev and next, this can be used by implementations
// of WriteScheduler to construct data structures that represent the order of
// writing between different streams (e.g. circular linked list).
struct WriteQueue {
    curr_queue: [FrameWriteRequest],
    next_queue: [FrameWriteRequest],
    curr_pos: integer,
    prev: &WriteQueue,
    next: &WriteQueue,
}

function (q: &WriteQueue).empty() -> boolean {
    return q.curr_queue.length() - q.curr_pos + q.next_queue.length() == 0
}

function (mutable q: &WriteQueue).push(wr: FrameWriteRequest) {
    q.next_queue = q.next_queue.appending(wr)
}

function (mutable q: &WriteQueue).shift() -> FrameWriteRequest {
    if q.empty() {
        panic("invalid use of queue")
    }
    if q.curr_pos >= q.curr_queue.length() {
        (q.curr_queue, q.curr_pos, q.next_queue) = (q.next_queue, 0, q.curr_queue[..<0])
    }
    let wr = q.curr_queue[q.curr_pos]
    q.curr_queue[q.curr_pos] = FrameWriteRequest {}
    q.curr_pos += 1
    return wr
}

function (mutable q: &WriteQueue).peek() -> &FrameWriteRequest {
    if q.curr_pos < q.curr_queue.length() {
        return &q.curr_queue[q.curr_pos]
    }
    if q.next_queue.length() > 0 {
        return &q.next_queue[0]
    }
    return nil
}

// WriteQueue.consume consumes up to n bytes from q.s[0]. If the frame is
// entirely consumed, it is removed from the queue. If the frame
// is partially consumed, the frame is kept with the consumed
// bytes removed. Returns true iff any bytes were consumed.
function (mutable q: &WriteQueue).consume(n: int32) -> (FrameWriteRequest, boolean) {
    if q.empty() {
        return (FrameWriteRequest {}, false)
    }
    let (consumed, rest, numresult) = q.peek().consume(n)
    when numresult is {
        0 => {
            return (FrameWriteRequest {}, false)
        }
        1 => {
            q.shift()
        }
        2 => {
            *q.peek() = rest
        }
    }
    return (consumed, true)
}

type WriteQueuePool = [&WriteQueue]

// WriteQueuePool.put inserts an unused writeQueue into the pool.
function (mutable p: &WriteQueuePool).put(mutable q: &WriteQueue) {
    for i in 0..<q.curr_queue.length() {
        q.curr_queue[i] = FrameWriteRequest {}
    }
    for i in 0..<q.next_queue.length() {
        q.next_queue[i] = FrameWriteRequest {}
    }
    q.curr_queue = q.curr_queue[..<0]
    q.next_queue = q.next_queue[..<0]
    q.curr_pos = 0
    *p = (*p).appending(q)
}

// WriteQueuePool.get returns an empty writeQueue.
function (mutable p: &WriteQueuePool).get() -> &WriteQueue {
    let ln = (*p).length()
    if ln == 0 {
        return &WriteQueue {}
    }
    let x = ln - 1
    let q = (*p)[x]
    (*p)[x] = nil
    *p = (*p)[..<x]
    return q
}
