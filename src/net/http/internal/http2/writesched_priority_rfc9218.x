// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/writesched_priority_rfc9218.go
module http2

import fmt
import math

struct StreamMetadata {
    location: &WriteQueue,
    priority: PriorityParam,
}

struct PriorityWriteSchedulerRFC9218 {
    control: WriteQueue,
    heads: [[&WriteQueue; 2]; 8],
    streams: {uint32: StreamMetadata},
    queue_pool: WriteQueuePool,
    prioritize_incremental: boolean,
    priority_update_buf: struct { stream_id: uint32, priority: PriorityParam },
}

function new_priority_write_scheduler_rfc9218() -> WriteScheduler {
    let ws = &PriorityWriteSchedulerRFC9218 { streams: ({uint32: StreamMetadata})::new() }
    return ws
}

export function (mutable ws: &PriorityWriteSchedulerRFC9218).open_stream(stream_id: uint32, mutable opt: OpenStreamOptions) {
    if ws.streams[stream_id].location != nil {
        panic(fmt::errorf("stream %d already opened", stream_id))
    }
    if stream_id == ws.priority_update_buf.stream_id {
        ws.priority_update_buf.stream_id = 0
        opt.priority = ws.priority_update_buf.priority
    }
    let mutable q = ws.queue_pool.get()
    ws.streams[stream_id] = StreamMetadata { location: q, priority: opt.priority }
    let u = opt.priority.urgency
    let i = opt.priority.incremental
    if ws.heads[u][i] == nil {
        ws.heads[u][i] = q
        q.next = q
        q.prev = q
    } else {
        q.prev = ws.heads[u][i].prev
        q.next = ws.heads[u][i]
        q.prev.next = q
        q.next.prev = q
    }
}

export function (mutable ws: &PriorityWriteSchedulerRFC9218).close_stream(stream_id: uint32) {
    let metadata = ws.streams[stream_id]
    let mutable q = metadata.location
    let u = metadata.priority.urgency
    let i = metadata.priority.incremental
    if q == nil {
        return
    }
    if q.next == q {
        ws.heads[u][i] = nil
    } else {
        q.prev.next = q.next
        q.next.prev = q.prev
        if ws.heads[u][i] == q {
            ws.heads[u][i] = q.next
        }
    }
    ws.streams.remove(stream_id)
    ws.queue_pool.put(q)
}

export function (mutable ws: &PriorityWriteSchedulerRFC9218).adjust_stream(stream_id: uint32, priority: PriorityParam) {
    let metadata = ws.streams[stream_id]
    let mutable q = metadata.location
    let mutable u = metadata.priority.urgency
    let mutable i = metadata.priority.incremental
    if q == nil {
        ws.priority_update_buf.stream_id = stream_id
        ws.priority_update_buf.priority = priority
        return
    }
    if q.next == q {
        ws.heads[u][i] = nil
    } else {
        q.prev.next = q.next
        q.next.prev = q.prev
        if ws.heads[u][i] == q {
            ws.heads[u][i] = q.next
        }
    }
    (u, i) = (priority.urgency, priority.incremental)
    if ws.heads[u][i] == nil {
        ws.heads[u][i] = q
        q.next = q
        q.prev = q
    } else {
        q.prev = ws.heads[u][i].prev
        q.next = ws.heads[u][i]
        q.prev.next = q
        q.next.prev = q
    }
    ws.streams[stream_id] = StreamMetadata { location: q, priority: priority }
}

export function (mutable ws: &PriorityWriteSchedulerRFC9218).push(wr: FrameWriteRequest) {
    if wr.is_control() {
        ws.control.push(wr)
        return
    }
    let mutable q = ws.streams[wr.stream_id()].location
    if q == nil {
        if wr.data_size() > 0 {
            panic("add DATA on non-open stream")
        }
        ws.control.push(wr)
        return
    }
    q.push(wr)
}

export function (mutable ws: &PriorityWriteSchedulerRFC9218).pop() -> (FrameWriteRequest, boolean) {
    if not ws.control.empty() {
        return (ws.control.shift(), true)
    }
    ws.prioritize_incremental = not ws.prioritize_incremental
    for u in 0..<ws.heads.length() {
        for i in 0..<ws.heads[u].length() {
            if ws.prioritize_incremental {
                i = (i + 1) % 2
            }
            let mutable q = ws.heads[u][i]
            if q == nil {
                continue
            }
            loop {
                {
                    let (wr, ok) = q.consume(math::MAX_INT32)
                    if ok {
                        if i == 1 {
                            ws.heads[u][i] = q.next
                        } else {
                            ws.heads[u][i] = q
                        }
                        return (wr, true)
                    }
                }
                q = q.next
                if q == ws.heads[u][i] {
                    break
                }
            }
        }
    }
    return (FrameWriteRequest {}, false)
}
