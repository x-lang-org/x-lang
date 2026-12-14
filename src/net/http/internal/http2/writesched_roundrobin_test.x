// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/writesched_roundrobin_test.go
module http2

import reflect
import testing

export function test_round_robin_scheduler(mutable t: &testing::T) {
    const MAX_FRAME_SIZE = 16
    let sc = &ServerConn_inner { max_frame_size: MAX_FRAME_SIZE }
    let ws = new_round_robin_write_scheduler_inner()
    let mutable streams = ([&Stream_inner])::with_length(4)
    for i in 0..<streams.length() {
        let stream_id = (i as uint32) + 1
        streams[i] = &Stream_inner { id: stream_id, sc: sc }
        streams[i].flow.add(1 << 20)
        ws.open_stream(stream_id, OpenStreamOptions {})
        let wr = FrameWriteRequest { write: &WriteData { stream_id: stream_id, p: ([byte])::with_length(MAX_FRAME_SIZE * (i + 1)), end_stream: false }, stream: streams[i] }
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
    let want: [uint32] = [1, 2, 3, 4, 2, 3, 4, 3, 4, 4]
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
