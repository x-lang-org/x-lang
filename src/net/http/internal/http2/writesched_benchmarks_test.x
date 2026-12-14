// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/writesched_benchmarks_test.go
module http2

import testing

function benchmark_throughput(mutable b: &testing::B, ws_func: () -> WriteScheduler, priority: PriorityParam) {
    const MAX_FRAME_SIZE = 16
    const STREAM_COUNT = 100
    let ws = ws_func()
    let sc = &ServerConn_inner { max_frame_size: MAX_FRAME_SIZE }
    let mutable streams = ([&Stream_inner])::with_length(STREAM_COUNT)
    let streams_frame: [[byte]] = [
        ([byte])::with_length(MAX_FRAME_SIZE * 5), ([byte])::with_length(MAX_FRAME_SIZE * 10),
        ([byte])::with_length(MAX_FRAME_SIZE * 15), ([byte])::with_length(MAX_FRAME_SIZE * 20),
        ([byte])::with_length(MAX_FRAME_SIZE * 25)
    ]
    for i in 0..<streams.length() {
        let stream_id = (i as uint32) + 1
        streams[i] = &Stream_inner { id: stream_id, sc: sc }
        streams[i].flow.add(1 << 30)
        ws.open_stream(stream_id, OpenStreamOptions { priority: priority })
    }
    while b.loop() {
        for i in 0..<streams.length() {
            let stream_id = (i as uint32) + 1
            ws.push(FrameWriteRequest { write: &WriteData { stream_id: stream_id, p: streams_frame[i % streams_frame.length()], end_stream: false }, stream: streams[i] })
        }
        loop {
            let (wr, ok) = ws.pop()
            if not ok {
                break
            }
            if wr.data_size() != MAX_FRAME_SIZE {
                b.common.fatalf("wr.Pop() = %v data bytes, want %v", wr.data_size(), MAX_FRAME_SIZE)
            }
        }
    }
    for i in 0..<streams.length() {
        let stream_id = (i as uint32) + 1
        ws.close_stream(stream_id)
    }
}

function benchmark_stream_lifetime(mutable b: &testing::B, ws_func: () -> WriteScheduler, priority: PriorityParam) {
    const MAX_FRAME_SIZE = 16
    const STREAM_COUNT = 100
    let ws = ws_func()
    let sc = &ServerConn_inner { max_frame_size: MAX_FRAME_SIZE }
    let mutable streams = ([&Stream_inner])::with_length(STREAM_COUNT)
    let streams_frame: [[byte]] = [
        ([byte])::with_length(MAX_FRAME_SIZE * 5), ([byte])::with_length(MAX_FRAME_SIZE * 10),
        ([byte])::with_length(MAX_FRAME_SIZE * 15), ([byte])::with_length(MAX_FRAME_SIZE * 20),
        ([byte])::with_length(MAX_FRAME_SIZE * 25)
    ]
    for i in 0..<streams.length() {
        let stream_id = (i as uint32) + 1
        streams[i] = &Stream_inner { id: stream_id, sc: sc }
        streams[i].flow.add(1 << 30)
    }
    while b.loop() {
        for i in 0..<streams.length() {
            let stream_id = (i as uint32) + 1
            ws.open_stream(stream_id, OpenStreamOptions { priority: priority })
            ws.push(FrameWriteRequest { write: &WriteData { stream_id: stream_id, p: streams_frame[i % streams_frame.length()], end_stream: false }, stream: streams[i] })
        }
        loop {
            let (wr, ok) = ws.pop()
            if not ok {
                break
            }
            if wr.data_size() != MAX_FRAME_SIZE {
                b.common.fatalf("wr.Pop() = %v data bytes, want %v", wr.data_size(), MAX_FRAME_SIZE)
            }
        }
        for i in 0..<streams.length() {
            let stream_id = (i as uint32) + 1
            ws.close_stream(stream_id)
        }
    }
}

export function benchmark_write_scheduler_throughput_round_robin(b: &testing::B) {
    benchmark_throughput(b, new_round_robin_write_scheduler_inner, PriorityParam {})
}

export function benchmark_write_scheduler_lifetime_round_robin(b: &testing::B) {
    benchmark_stream_lifetime(b, new_round_robin_write_scheduler_inner, PriorityParam {})
}

export function benchmark_write_scheduler_throughput_priority_rfc9218_incremental(b: &testing::B) {
    benchmark_throughput(b, new_priority_write_scheduler_rfc9218_inner, PriorityParam { incremental: 1 })
}

export function benchmark_write_scheduler_lifetime_priority_rfc9218_incremental(b: &testing::B) {
    benchmark_stream_lifetime(b, new_priority_write_scheduler_rfc9218_inner, PriorityParam { incremental: 1 })
}

export function benchmark_write_scheduler_throughput_priority_rfc9218_non_incremental(b: &testing::B) {
    benchmark_throughput(b, new_priority_write_scheduler_rfc9218_inner, PriorityParam { incremental: 0 })
}

export function benchmark_write_scheduler_lifetime_priority_rfc9218_non_incremental(b: &testing::B) {
    benchmark_stream_lifetime(b, new_priority_write_scheduler_rfc9218_inner, PriorityParam { incremental: 0 })
}

export function benchmark_write_queue(mutable b: &testing::B) {
    let mutable qp: WriteQueuePool = nil
    let frame_count = 25
    while b.loop() {
        let mutable q = qp.get()
        for _ in 0..<frame_count {
            q.push(FrameWriteRequest {})
        }
        while not q.empty() {
            q.consume(1)
        }
        qp.put(q)
    }
}
