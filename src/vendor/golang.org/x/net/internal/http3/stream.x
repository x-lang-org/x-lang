// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/internal/http3/stream.go
module http3

import context
import io
import "golang.org/x/net/quic"

// A stream wraps a QUIC stream, providing methods to read/write various values.
struct Stream {
    stream: &quic::Stream,
    lim: int64,
}

// new_conn_stream creates a new stream on a connection.
// It writes the stream header for unidirectional streams.
// The stream returned by newStream is not flushed,
// and will not be sent to the peer until the caller calls
// Flush or writes enough data to the stream.
function new_conn_stream(ctx: context::Context, mutable qconn: &quic::Conn, stype: StreamType) -> (&Stream, Error) {
    let mutable qs: &quic::Stream = nil
    let mutable err: Error = nil
    if stype == STREAM_TYPE_REQUEST {
        (qs, err) = qconn.new_stream(ctx)
    } else {
        (qs, err) = qconn.new_send_only_stream(ctx)
    }
    if err != nil {
        return (nil, err)
    }
    let mutable st = &Stream { stream: qs, lim: -1 }
    if stype != STREAM_TYPE_REQUEST {
        st.write_varint(stype as int64)
    }
    return (st, err)
}

function new_stream(qs: &quic::Stream) -> &Stream {
    return &Stream { stream: qs, lim: -1 }
}

// Stream.read_frame_header reads the type and length fields of an HTTP/3 frame.
// It sets the read limit to the end of the frame.
// https://www.rfc-editor.org/rfc/rfc9114.html#section-7.1
function (mutable st: &Stream).read_frame_header() -> (FrameType, Error) {
    let mutable ftype: FrameType = 0
    let mutable err: Error = nil
    if st.lim >= 0 {
        return (0, ERR_H3_FRAME_ERROR)
    }
    (ftype, err) = read_varint<FrameType>(st)
    if err != nil {
        return (0, err)
    }
    let mutable size: int64 = 0
    (size, err) = st.read_varint()
    if err != nil {
        return (0, err)
    }
    st.lim = size
    return (ftype, nil)
}

// Stream.end_frame is called after reading a frame to reset the read limit.
// It returns an error if the entire contents of a frame have not been read.
function (mutable st: &Stream).end_frame() -> Error {
    if st.lim != 0 {
        return &ConnectionError { code: ERR_H3_FRAME_ERROR, message: "invalid HTTP/3 frame" }
    }
    st.lim = -1
    return nil
}

// Stream.read_frame_data returns the remaining data in the current frame.
function (st: &Stream).read_frame_data() -> ([byte], Error) {
    if st.lim < 0 {
        return (nil, ERR_H3_FRAME_ERROR)
    }
    let b = ([byte])::with_length(st.lim)
    let (_, err) = io::read_full(st, b)
    if err != nil {
        return (nil, err)
    }
    return (b, nil)
}

// Stream.read_byte reads one byte from the stream.
export function (mutable st: &Stream).read_byte() -> (byte, Error) {
    let mutable b: byte = 0
    let mutable err: Error = nil
    {
        let err = st.record_bytes_read(1)
        if err != nil {
            return (0, err)
        }
    }
    (b, err) = st.stream.read_byte()
    if err != nil {
        if err == io::eof and st.lim < 0 {
            return (0, io::eof)
        }
        return (0, ERR_H3_FRAME_ERROR)
    }
    return (b, nil)
}

// Stream.read reads from the stream.
export function (mutable st: &Stream).read(b: [byte]) -> (integer, Error) {
    let (n, err) = st.stream.read(b)
    {
        let e2 = st.record_bytes_read(n)
        if e2 != nil {
            return (0, e2)
        }
    }
    if err == io::eof {
        if st.lim == 0 {
            return (n, nil)
        } else if st.lim > 0 {
            return (0, ERR_H3_FRAME_ERROR)
        } else {
            return (n, io::eof)
        }
    }
    if err != nil {
        return (0, ERR_H3_FRAME_ERROR)
    }
    return (n, nil)
}

// Stream.discard_unknown_frame discards an unknown frame.
// HTTP/3 requires that unknown frames be ignored on all streams.
// However, a known frame appearing in an unexpected place is a fatal error,
// so this returns an error if the frame is one we know.
function (mutable st: &Stream).discard_unknown_frame(ftype: FrameType) -> Error {
    when ftype is {
        FRAME_TYPE_DATA | FRAME_TYPE_HEADERS | FRAME_TYPE_CANCEL_PUSH | FRAME_TYPE_SETTINGS | FRAME_TYPE_PUSH_PROMISE | FRAME_TYPE_GOAWAY | FRAME_TYPE_MAX_PUSH_ID => {
            return &ConnectionError { code: ERR_H3_FRAME_UNEXPECTED, message: "unexpected " + ftype.string() + " frame" }
        }
    }
    return st.discard_frame()
}

// Stream.discard_frame discards any remaining data in the current frame and resets the read limit.
function (mutable st: &Stream).discard_frame() -> Error {
    for _ in 0..<st.lim {
        let (_, err) = st.stream.read_byte()
        if err != nil {
            return &StreamError { code: ERR_H3_FRAME_ERROR, message: err.error() }
        }
    }
    st.lim = -1
    return nil
}

// Stream.write writes to the stream.
export function (mutable st: &Stream).write(b: [byte]) -> (integer, Error) {
    return st.stream.write(b)
}

// Stream.flush commits data written to the stream.
export function (mutable st: &Stream).flush() -> Error {
    return st.stream.flush()
}

// Stream.read_varint reads a QUIC variable-length integer from the stream.
function (mutable st: &Stream).read_varint() -> (int64, Error) {
    let mutable v: int64 = 0
    let mutable err: Error = nil
    let mutable b: byte = 0
    (b, err) = st.stream.read_byte()
    if err != nil {
        return (0, err)
    }
    v = (b & 0x3f) as int64
    let n = 1 << (b >> 6)
    {
        let mutable i = 1
        while i < n {
            let (b, err) = st.stream.read_byte()
            if err != nil {
                return (0, ERR_H3_FRAME_ERROR)
            }
            v = (v << 8) | (b as int64)
            i += 1
        }
    }
    {
        let err = st.record_bytes_read(n)
        if err != nil {
            return (0, err)
        }
    }
    return (v, nil)
}

// read_varint reads a varint of a particular type.
function read_varint<T: int64 | uint64>(mutable st: &Stream) -> (T, Error) {
    let (v, err) = st.read_varint()
    return (v as T, err)
}

// Stream.write_varint writes a QUIC variable-length integer to the stream.
function (mutable st: &Stream).write_varint(v: int64) {
    when {
        v <= (1 << 6) - 1 => {
            st.stream.write_byte(v as byte)
        }
        v <= (1 << 14) - 1 => {
            st.stream.write_byte((1 << 6) | ((v >> 8) as byte))
            st.stream.write_byte(v as byte)
        }
        v <= (1 << 30) - 1 => {
            st.stream.write_byte((2 << 6) | ((v >> 24) as byte))
            st.stream.write_byte((v >> 16) as byte)
            st.stream.write_byte((v >> 8) as byte)
            st.stream.write_byte(v as byte)
        }
        v <= (1 << 62) - 1 => {
            st.stream.write_byte((3 << 6) | ((v >> 56) as byte))
            st.stream.write_byte((v >> 48) as byte)
            st.stream.write_byte((v >> 40) as byte)
            st.stream.write_byte((v >> 32) as byte)
            st.stream.write_byte((v >> 24) as byte)
            st.stream.write_byte((v >> 16) as byte)
            st.stream.write_byte((v >> 8) as byte)
            st.stream.write_byte(v as byte)
        }
        _ => {
            panic("varint too large")
        }
    }
}

// Stream.record_bytes_read records that n bytes have been read.
// It returns an error if the read passes the current limit.
function (mutable st: &Stream).record_bytes_read(n: integer) -> Error {
    if st.lim < 0 {
        return nil
    }
    st.lim -= n as int64
    if st.lim < 0 {
        st.stream = nil
        return &ConnectionError { code: ERR_H3_FRAME_ERROR, message: "invalid HTTP/3 frame" }
    }
    return nil
}
