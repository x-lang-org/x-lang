// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/writesched_test.go
module http2

import fmt
import math
import reflect
import testing

function make_write_non_stream_request() -> FrameWriteRequest {
    return FrameWriteRequest { write: WriteSettingsAck {}, stream: nil, done: nil }
}

function make_write_headers_request(stream_id: uint32) -> FrameWriteRequest {
    let st = &Stream_inner { id: stream_id }
    return FrameWriteRequest { write: &WriteResHeaders { stream_id: stream_id, http_res_code: 200 }, stream: st, done: nil }
}

function make_handler_panic_rst(stream_id: uint32) -> FrameWriteRequest {
    let st = &Stream_inner { id: stream_id }
    return FrameWriteRequest { write: &HandlerPanicRST { stream_id: stream_id }, stream: st, done: nil }
}

function make_write_rst_stream(stream_id: uint32) -> FrameWriteRequest {
    return FrameWriteRequest { write: stream_error(stream_id, ERR_CODE_INTERNAL) }
}

function check_consume(wr: FrameWriteRequest, nbytes: int32, want: [FrameWriteRequest]) -> Error {
    let (consumed, rest, n) = wr.consume(nbytes)
    let mutable want_consumed = FrameWriteRequest {}
    let mutable want_rest = FrameWriteRequest {}
    when want.length() is {
        0 => {
        }
        1 => {
            want_consumed = want[0]
        }
        2 => {
            want_consumed = want[0]
            want_rest = want[1]
        }
    }
    if not reflect::deep_equal(consumed, want_consumed) or not reflect::deep_equal(rest, want_rest) or n != want.length() {
        return fmt::errorf("got %v, %v, %v\nwant %v, %v, %v", consumed, rest, n, want_consumed, want_rest, want.length())
    }
    return nil
}

export function test_frame_write_request_non_data(mutable t: &testing::T) {
    let mutable wr = make_write_non_stream_request()
    {
        let got = wr.data_size()
        let want = 0
        if got != want {
            t.common.errorf("DataSize: got %v, want %v", got, want)
        }
    }
    {
        let err = check_consume(wr, 0, [wr])
        if err != nil {
            t.common.errorf("Consume:\n%v", err)
        }
    }
    wr = make_write_rst_stream(123)
    {
        let got = wr.data_size()
        let want = 0
        if got != want {
            t.common.errorf("DataSize: got %v, want %v", got, want)
        }
    }
    {
        let err = check_consume(wr, 0, [wr])
        if err != nil {
            t.common.errorf("Consume:\n%v", err)
        }
    }
}

// #49741 RST_STREAM and Control frames should have more priority than data
// frames to avoid blocking streams caused by clients not able to drain the
// queue.
export function test_frame_write_request_with_data(mutable t: &testing::T) {
    let mutable st = &Stream_inner { id: 1, sc: &ServerConn_inner { max_frame_size: 16 } }
    st.flow.conn = &ConnOutflow {}
    const SIZE = 32
    let mutable wr = FrameWriteRequest { write: &WriteData { stream_id: st.id, p: ([byte])::with_length(SIZE), end_stream: true }, stream: st, done: Channel<Error>::new() }
    {
        let got = wr.data_size()
        let want = SIZE
        if got != want {
            t.common.errorf("DataSize: got %v, want %v", got, want)
        }
    }
    {
        let err = check_consume(wr, math::MAX_INT32, [])
        if err != nil {
            t.common.errorf("Consume(limited by flow control):\n%v", err)
        }
    }
    wr = make_write_non_stream_request()
    {
        let got = wr.data_size()
        let want = 0
        if got != want {
            t.common.errorf("DataSize: got %v, want %v", got, want)
        }
    }
    {
        let err = check_consume(wr, 0, [wr])
        if err != nil {
            t.common.errorf("Consume:\n%v", err)
        }
    }
    wr = make_write_rst_stream(1)
    {
        let got = wr.data_size()
        let want = 0
        if got != want {
            t.common.errorf("DataSize: got %v, want %v", got, want)
        }
    }
    {
        let err = check_consume(wr, 0, [wr])
        if err != nil {
            t.common.errorf("Consume:\n%v", err)
        }
    }
}

export function test_frame_write_request_data(mutable t: &testing::T) {
    let mutable st = &Stream_inner { id: 1, sc: &ServerConn_inner { max_frame_size: 16 } }
    st.flow.conn = &ConnOutflow {}
    st.flow.conn.add(MAX_FLOW_WINDOW)
    const SIZE = 32
    let wr = FrameWriteRequest { write: &WriteData { stream_id: st.id, p: ([byte])::with_length(SIZE), end_stream: true }, stream: st, done: Channel<Error>::new() }
    {
        let got = wr.data_size()
        let want = SIZE
        if got != want {
            t.common.errorf("DataSize: got %v, want %v", got, want)
        }
    }
    {
        let err = check_consume(wr, math::MAX_INT32, [])
        if err != nil {
            t.common.errorf("Consume(limited by flow control):\n%v", err)
        }
    }
    st.flow.add(SIZE)
    let mutable want: [FrameWriteRequest] = [FrameWriteRequest { write: &WriteData { stream_id: st.id, p: ([byte])::with_length(st.sc.max_frame_size), end_stream: false }, stream: st, done: nil }, FrameWriteRequest { write: &WriteData { stream_id: st.id, p: ([byte])::with_length(SIZE - st.sc.max_frame_size), end_stream: true }, stream: st, done: wr.done }]
    {
        let err = check_consume(wr, math::MAX_INT32, want)
        if err != nil {
            t.common.errorf("Consume(limited by maxFrameSize):\n%v", err)
        }
    }
    let mutable rest = want[1]
    want = [FrameWriteRequest { write: &WriteData { stream_id: st.id, p: ([byte])::with_length(8), end_stream: false }, stream: st, done: nil }, FrameWriteRequest { write: &WriteData { stream_id: st.id, p: ([byte])::with_length(SIZE - st.sc.max_frame_size - 8), end_stream: true }, stream: st, done: wr.done }]
    {
        let err = check_consume(rest, 8, want)
        if err != nil {
            t.common.errorf("Consume(8):\n%v", err)
        }
    }
    rest = want[1]
    want = [FrameWriteRequest { write: &WriteData { stream_id: st.id, p: ([byte])::with_length(SIZE - st.sc.max_frame_size - 8), end_stream: true }, stream: st, done: wr.done }]
    {
        let err = check_consume(rest, math::MAX_INT32, want)
        if err != nil {
            t.common.errorf("Consume(remainder):\n%v", err)
        }
    }
}

export function test_frame_write_request_stream_id(mutable t: &testing::T) {
    const STREAM_ID = 123
    let wr = FrameWriteRequest { write: stream_error(STREAM_ID, ERR_CODE_NO) }
    {
        let got = wr.stream_id()
        if got != STREAM_ID {
            t.common.errorf("FrameWriteRequest(StreamError) = %v; want %v", got, STREAM_ID)
        }
    }
}
