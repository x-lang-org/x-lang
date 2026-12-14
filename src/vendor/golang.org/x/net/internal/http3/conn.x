// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/internal/http3/conn.go
module http3

import context
import io
import sync
import "golang.org/x/net/quic"

interface StreamHandler {
    private function handle_control_stream(_: &Stream) -> Error
    private function handle_push_stream(_: &Stream) -> Error
    private function handle_encoder_stream(_: &Stream) -> Error
    private function handle_decoder_stream(_: &Stream) -> Error
    private function handle_request_stream(_: &Stream) -> Error
    private function abort(_: Error)
}

struct GenericConn {
    mu: sync::Mutex,
    streams_created: uint8,
}

function (mutable c: &GenericConn).accept_streams(mutable qconn: &quic::Conn, h: StreamHandler) {
    loop {
        let (mutable st, err) = qconn.accept_stream(context::background())
        if err != nil {
            return
        }
        if st.is_read_only() {
            concurrently { c.handle_unidirectional_stream(new_stream(st), h) }
        } else {
            concurrently { c.handle_request_stream(new_stream(st), h) }
        }
    }
}

function (mutable c: &GenericConn).handle_unidirectional_stream(mutable st: &Stream, h: StreamHandler) {
    let (v, mutable err) = st.read_varint()
    if err != nil {
        h.abort(&ConnectionError { code: ERR_H3_STREAM_CREATION_ERROR, message: "error reading unidirectional stream header" })
        return
    }
    let stype = v as StreamType
    {
        let err = c.check_stream_creation(stype)
        if err != nil {
            h.abort(err)
            return
        }
    }
    when stype is {
        STREAM_TYPE_CONTROL => {
            err = h.handle_control_stream(st)
        }
        STREAM_TYPE_PUSH => {
            err = h.handle_push_stream(st)
        }
        STREAM_TYPE_ENCODER => {
            err = h.handle_encoder_stream(st)
        }
        STREAM_TYPE_DECODER => {
            err = h.handle_decoder_stream(st)
        }
        _ => {
            err = nil
        }
    }
    if err == io::eof {
        err = &ConnectionError { code: ERR_H3_CLOSED_CRITICAL_STREAM, message: (stype as StreamType).string() + " stream closed" }
    }
    c.handle_stream_error(st, h, err)
}

function (mutable c: &GenericConn).handle_request_stream(st: &Stream, h: StreamHandler) {
    c.handle_stream_error(st, h, h.handle_request_stream(st))
}

function (c: &GenericConn).handle_stream_error(mutable st: &Stream, h: StreamHandler, err: Error) {
    when err is {
        &ConnectionError as err => {
            h.abort(err)
        }
        nil => {
            st.stream.close_read()
            st.stream.close_write()
        }
        &StreamError as err => {
            st.stream.close_read()
            st.stream.reset(err.code as uint64)
        }
        _ => {
            st.stream.close_read()
            st.stream.reset(ERR_H3_INTERNAL_ERROR as uint64)
        }
    }
}

function (mutable c: &GenericConn).check_stream_creation(stype: StreamType) -> Error {
    when stype is {
        STREAM_TYPE_CONTROL | STREAM_TYPE_ENCODER | STREAM_TYPE_DECODER => {
        }
        _ => {
            return nil
        }
    }
    c.mu.lock()
    defer c.mu.unlock()
    let bit = (1 as uint8) << stype
    if c.streams_created & bit != 0 {
        return &ConnectionError { code: ERR_H3_STREAM_CREATION_ERROR, message: "multiple " + stype.string() + " streams created" }
    }
    c.streams_created |= bit
    return nil
}
