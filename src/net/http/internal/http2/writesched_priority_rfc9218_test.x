// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/writesched_priority_rfc9218_test.go
module http2

import reflect
import testing

export function test_priority_scheduler_urgency(mutable t: &testing::T) {
    const MAX_FRAME_SIZE = 16
    let sc = &ServerConn_inner { max_frame_size: MAX_FRAME_SIZE }
    let ws = new_priority_write_scheduler_rfc9218_inner()
    let mutable streams = ([&Stream_inner])::with_length(5)
    for i in 0..<streams.length() {
        let stream_id = (i as uint32) + 1
        streams[i] = &Stream_inner { id: stream_id, sc: sc }
        streams[i].flow.add(1 << 20)
        ws.open_stream(stream_id, OpenStreamOptions { priority: PriorityParam { urgency: 7, incremental: 0 } })
        let wr = FrameWriteRequest { write: &WriteData { stream_id: stream_id, p: ([byte])::with_length(MAX_FRAME_SIZE * (i + 1)), end_stream: false }, stream: streams[i] }
        ws.push(wr)
    }
    for i in 0..<streams.length() {
        let stream_id = (i as uint32) + 1
        if stream_id % 2 == 1 {
            continue
        }
        ws.adjust_stream(stream_id, PriorityParam { urgency: 0, incremental: 0 })
    }
    const CONTROL_FRAMES = 2
    for _ in 0..<CONTROL_FRAMES {
        ws.push(make_write_non_stream_request())
    }
    for _ in 0..<CONTROL_FRAMES {
        let (wr, ok) = ws.pop()
        if not ok or wr.stream_id() != 0 {
            t.common.fatalf("wr.Pop() = stream %v, %v; want 0, true", wr.stream_id(), ok)
        }
    }
    let want: [uint32] = [2, 2, 4, 4, 4, 4, 1, 3, 3, 3, 5, 5, 5, 5, 5]
    let mutable got: [uint32] = nil
    loop {
        let (wr, ok) = ws.pop()
        if not ok {
            break
        }
        if wr.data_size() != MAX_FRAME_SIZE {
            t.common.fatalf("wr.Pop() = %v data bytes, want %v", wr.data_size(), MAX_FRAME_SIZE)
        }
        got = got.appending(wr.stream_id())
    }
    if not reflect::deep_equal(got, want) {
        t.common.fatalf("popped streams %v, want %v", got, want)
    }
}

export function test_priority_scheduler_incremental(mutable t: &testing::T) {
    const MAX_FRAME_SIZE = 16
    let sc = &ServerConn_inner { max_frame_size: MAX_FRAME_SIZE }
    let ws = new_priority_write_scheduler_rfc9218_inner()
    let mutable streams = ([&Stream_inner])::with_length(5)
    for i in 0..<streams.length() {
        let stream_id = (i as uint32) + 1
        streams[i] = &Stream_inner { id: stream_id, sc: sc }
        streams[i].flow.add(1 << 20)
        ws.open_stream(stream_id, OpenStreamOptions { priority: PriorityParam { urgency: 7, incremental: 0 } })
        let wr = FrameWriteRequest { write: &WriteData { stream_id: stream_id, p: ([byte])::with_length(MAX_FRAME_SIZE * (i + 1)), end_stream: false }, stream: streams[i] }
        ws.push(wr)
    }
    for i in 0..<streams.length() {
        let stream_id = (i as uint32) + 1
        if stream_id % 2 == 1 {
            continue
        }
        ws.adjust_stream(stream_id, PriorityParam { urgency: 7, incremental: 1 })
    }
    const CONTROL_FRAMES = 2
    for _ in 0..<CONTROL_FRAMES {
        ws.push(make_write_non_stream_request())
    }
    for _ in 0..<CONTROL_FRAMES {
        let (wr, ok) = ws.pop()
        if not ok or wr.stream_id() != 0 {
            t.common.fatalf("wr.Pop() = stream %v, %v; want 0, true", wr.stream_id(), ok)
        }
    }
    let want: [uint32] = [2, 1, 4, 3, 2, 3, 4, 3, 4, 5, 4, 5, 5, 5, 5]
    let mutable got: [uint32] = nil
    loop {
        let (wr, ok) = ws.pop()
        if not ok {
            break
        }
        if wr.data_size() != MAX_FRAME_SIZE {
            t.common.fatalf("wr.Pop() = %v data bytes, want %v", wr.data_size(), MAX_FRAME_SIZE)
        }
        got = got.appending(wr.stream_id())
    }
    if not reflect::deep_equal(got, want) {
        t.common.fatalf("popped streams %v, want %v", got, want)
    }
}

export function test_priority_scheduler_urgency_and_incremental(mutable t: &testing::T) {
    const MAX_FRAME_SIZE = 16
    let sc = &ServerConn_inner { max_frame_size: MAX_FRAME_SIZE }
    let ws = new_priority_write_scheduler_rfc9218_inner()
    let mutable streams = ([&Stream_inner])::with_length(6)
    for i in 0..<streams.length() {
        let stream_id = (i as uint32) + 1
        streams[i] = &Stream_inner { id: stream_id, sc: sc }
        streams[i].flow.add(1 << 20)
        ws.open_stream(stream_id, OpenStreamOptions { priority: PriorityParam { urgency: 7, incremental: 0 } })
        let wr = FrameWriteRequest { write: &WriteData { stream_id: stream_id, p: ([byte])::with_length(MAX_FRAME_SIZE * (i + 1)), end_stream: false }, stream: streams[i] }
        ws.push(wr)
    }
    for i in 0..<streams.length() {
        let stream_id = (i as uint32) + 1
        if stream_id % 2 == 1 {
            continue
        }
        ws.adjust_stream(stream_id, PriorityParam { urgency: 0, incremental: 1 })
    }
    ws.close_stream(1)
    ws.close_stream(4)
    const CONTROL_FRAMES = 2
    for _ in 0..<CONTROL_FRAMES {
        ws.push(make_write_non_stream_request())
    }
    for _ in 0..<CONTROL_FRAMES {
        let (wr, ok) = ws.pop()
        if not ok or wr.stream_id() != 0 {
            t.common.fatalf("wr.Pop() = stream %v, %v; want 0, true", wr.stream_id(), ok)
        }
    }
    let want: [uint32] = [2, 6, 2, 6, 6, 6, 6, 6, 3, 3, 3, 5, 5, 5, 5, 5]
    let mutable got: [uint32] = nil
    loop {
        let (wr, ok) = ws.pop()
        if not ok {
            break
        }
        if wr.data_size() != MAX_FRAME_SIZE {
            t.common.fatalf("wr.Pop() = %v data bytes, want %v", wr.data_size(), MAX_FRAME_SIZE)
        }
        got = got.appending(wr.stream_id())
    }
    if not reflect::deep_equal(got, want) {
        t.common.fatalf("popped streams %v, want %v", got, want)
    }
}

export function test_priority_scheduler_idempotent_update(mutable t: &testing::T) {
    const MAX_FRAME_SIZE = 16
    let sc = &ServerConn_inner { max_frame_size: MAX_FRAME_SIZE }
    let ws = new_priority_write_scheduler_rfc9218_inner()
    let mutable streams = ([&Stream_inner])::with_length(6)
    for i in 0..<streams.length() {
        let stream_id = (i as uint32) + 1
        streams[i] = &Stream_inner { id: stream_id, sc: sc }
        streams[i].flow.add(1 << 20)
        ws.open_stream(stream_id, OpenStreamOptions { priority: PriorityParam { urgency: 7, incremental: 0 } })
        let wr = FrameWriteRequest { write: &WriteData { stream_id: stream_id, p: ([byte])::with_length(MAX_FRAME_SIZE * (i + 1)), end_stream: false }, stream: streams[i] }
        ws.push(wr)
    }
    for i in 0..<streams.length() {
        let stream_id = (i as uint32) + 1
        if stream_id % 2 == 1 {
            continue
        }
        ws.adjust_stream(stream_id, PriorityParam { urgency: 0, incremental: 1 })
    }
    ws.close_stream(1)
    for i in 0..<streams.length() {
        let stream_id = (i as uint32) + 1
        if stream_id % 2 == 1 {
            continue
        }
        ws.adjust_stream(stream_id, PriorityParam { urgency: 0, incremental: 1 })
    }
    ws.close_stream(2)
    const CONTROL_FRAMES = 2
    for _ in 0..<CONTROL_FRAMES {
        ws.push(make_write_non_stream_request())
    }
    for _ in 0..<CONTROL_FRAMES {
        let (wr, ok) = ws.pop()
        if not ok or wr.stream_id() != 0 {
            t.common.fatalf("wr.Pop() = stream %v, %v; want 0, true", wr.stream_id(), ok)
        }
    }
    let want: [uint32] = [4, 6, 4, 6, 4, 6, 4, 6, 6, 6, 3, 3, 3, 5, 5, 5, 5, 5]
    let mutable got: [uint32] = nil
    loop {
        let (wr, ok) = ws.pop()
        if not ok {
            break
        }
        if wr.data_size() != MAX_FRAME_SIZE {
            t.common.fatalf("wr.Pop() = %v data bytes, want %v", wr.data_size(), MAX_FRAME_SIZE)
        }
        got = got.appending(wr.stream_id())
    }
    if not reflect::deep_equal(got, want) {
        t.common.fatalf("popped streams %v, want %v", got, want)
    }
}

export function test_priority_scheduler_buffers_priority_update(mutable t: &testing::T) {
    const MAX_FRAME_SIZE = 16
    let sc = &ServerConn_inner { max_frame_size: MAX_FRAME_SIZE }
    let ws = new_priority_write_scheduler_rfc9218_inner()
    ws.adjust_stream(1, PriorityParam { urgency: 0 })
    ws.adjust_stream(5, PriorityParam { urgency: 0 })
    for stream_id in [1, 3, 5] {
        let mutable stream = &Stream_inner { id: stream_id, sc: sc }
        stream.flow.add(1 << 20)
        ws.open_stream(stream_id, OpenStreamOptions { priority: PriorityParam { urgency: 7, incremental: 1 } })
        let wr = FrameWriteRequest { write: &WriteData { stream_id: stream_id, p: ([byte])::with_length(MAX_FRAME_SIZE * 3), end_stream: false }, stream: stream }
        ws.push(wr)
    }
    const CONTROL_FRAMES = 2
    for _ in 0..<CONTROL_FRAMES {
        ws.push(make_write_non_stream_request())
    }
    for _ in 0..<CONTROL_FRAMES {
        let (wr, ok) = ws.pop()
        if not ok or wr.stream_id() != 0 {
            t.common.fatalf("wr.Pop() = stream %v, %v; want 0, true", wr.stream_id(), ok)
        }
    }
    let want: [uint32] = [5, 5, 5, 1, 3, 1, 3, 1, 3]
    let mutable got: [uint32] = nil
    loop {
        let (wr, ok) = ws.pop()
        if not ok {
            break
        }
        if wr.data_size() != MAX_FRAME_SIZE {
            t.common.fatalf("wr.Pop() = %v data bytes, want %v", wr.data_size(), MAX_FRAME_SIZE)
        }
        got = got.appending(wr.stream_id())
    }
    if not reflect::deep_equal(got, want) {
        t.common.fatalf("popped streams %v, want %v", got, want)
    }
}
