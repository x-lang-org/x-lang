// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/internal/http3/http3.go
module http3

import context
import fmt

// Stream types.
// For unidirectional streams, the value is the stream type sent over the wire.
// For bidirectional streams (which are always request streams),
// the value is arbitrary and never sent on the wire.
type StreamType = int64

// Bidirectional request stream.
// All bidirectional streams are request streams.
// This stream type is never sent over the wire.
// https://www.rfc-editor.org/rfc/rfc9114.html#section-6.1
const STREAM_TYPE_REQUEST = (-1) as StreamType

// https://www.rfc-editor.org/rfc/rfc9114.html#section-6.2
const STREAM_TYPE_CONTROL = 0x00 as StreamType

const STREAM_TYPE_PUSH = 0x01 as StreamType

// https://www.rfc-editor.org/rfc/rfc9204.html#section-4.2
const STREAM_TYPE_ENCODER = 0x02 as StreamType

const STREAM_TYPE_DECODER = 0x03 as StreamType

// canceled_ctx is a canceled Context.
// Used for performing non-blocking QUIC operations.
let canceled_ctx = function() -> context::Context {
    let (ctx, cancel) = context::with_cancel(context::background())
    cancel()
    return ctx
}()

export function (stype: StreamType).string() -> string {
    when stype is {
        STREAM_TYPE_REQUEST => {
            return "request"
        }
        STREAM_TYPE_CONTROL => {
            return "control"
        }
        STREAM_TYPE_PUSH => {
            return "push"
        }
        STREAM_TYPE_ENCODER => {
            return "encoder"
        }
        STREAM_TYPE_DECODER => {
            return "decoder"
        }
        _ => {
            return "unknown"
        }
    }
}

// Frame types.
type FrameType = int64

// https://www.rfc-editor.org/rfc/rfc9114.html#section-7.2
const FRAME_TYPE_DATA = 0x00 as FrameType

const FRAME_TYPE_HEADERS = 0x01 as FrameType

const FRAME_TYPE_CANCEL_PUSH = 0x03 as FrameType

const FRAME_TYPE_SETTINGS = 0x04 as FrameType

const FRAME_TYPE_PUSH_PROMISE = 0x05 as FrameType

const FRAME_TYPE_GOAWAY = 0x07 as FrameType

const FRAME_TYPE_MAX_PUSH_ID = 0x0d as FrameType

export function (ftype: FrameType).string() -> string {
    when ftype is {
        FRAME_TYPE_DATA => {
            return "DATA"
        }
        FRAME_TYPE_HEADERS => {
            return "HEADERS"
        }
        FRAME_TYPE_CANCEL_PUSH => {
            return "CANCEL_PUSH"
        }
        FRAME_TYPE_SETTINGS => {
            return "SETTINGS"
        }
        FRAME_TYPE_PUSH_PROMISE => {
            return "PUSH_PROMISE"
        }
        FRAME_TYPE_GOAWAY => {
            return "GOAWAY"
        }
        FRAME_TYPE_MAX_PUSH_ID => {
            return "MAX_PUSH_ID"
        }
        _ => {
            return fmt::sprintf("UNKNOWN_%d", ftype as int64)
        }
    }
}
