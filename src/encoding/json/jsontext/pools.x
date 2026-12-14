// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/jsontext/pools.go
module jsontext

import bytes
import io
import math.bits
import sync

// This owns the internal buffer since there is no io.Writer to output to.
// Since the buffer can get arbitrarily large in normal usage,
// there is statistical tracking logic to determine whether to recycle
// the internal buffer or not based on a history of utilization.
let mutable buffered_encoder_pool = &sync::Pool { new: function() -> any {
    return &Encoder {}
} }

// This owns the internal buffer, but it is only used to temporarily store
// buffered JSON before flushing it to the underlying io.Writer.
// In a sufficiently efficient streaming mode, we do not expect the buffer
// to grow arbitrarily large. Thus, we avoid recycling large buffers.
let mutable streaming_encoder_pool = &sync::Pool { new: function() -> any {
    return &Encoder {}
} }

// This does not own the internal buffer since
// it is taken directly from the provided bytes.Buffer.
let mutable bytes_buffer_encoder_pool = &sync::Pool { new: function() -> any {
    return &Encoder {}
} }

// BufferStatistics is statistics to track buffer utilization.
// It is used to determine whether to recycle a buffer or not
// to avoid https://go.dev/issue/23199.
struct BufferStatistics {
    strikes: integer,
    prev_len: integer,
}

function get_buffered_encoder(opts: [Options]...) -> &Encoder {
    let mutable e = assert_as<&Encoder>(buffered_encoder_pool.get())
    if e.s.encode_buffer.buf == nil {
        let n = 1 << bits::len((e.s.encode_buffer.buf_stats.prev_len | 63) as uint)
        e.s.encode_buffer.buf = ([byte])::with_capacity(n)
    }
    e.s.reset(e.s.encode_buffer.buf[..<0], nil, opts...)
    return e
}

function put_buffered_encoder(mutable e: &Encoder) {
    if e.s.encode_buffer.avail_buffer.capacity() > 64 << 10 {
        e.s.encode_buffer.avail_buffer = nil
    }
    when {
        e.s.encode_buffer.buf.capacity() <= 4 << 10 => {
            e.s.encode_buffer.buf_stats.strikes = 0
        }
        e.s.encode_buffer.buf.capacity() / 4 <= e.s.encode_buffer.buf.length() => {
            e.s.encode_buffer.buf_stats.strikes = 0
        }
        e.s.encode_buffer.buf_stats.strikes < 4 => {
            e.s.encode_buffer.buf_stats.strikes += 1
        }
        _ => {
            e.s.encode_buffer.buf_stats.strikes = 0
            e.s.encode_buffer.buf_stats.prev_len = e.s.encode_buffer.buf.length()
            e.s.encode_buffer.buf = nil
        }
    }
    buffered_encoder_pool.put(e)
}

function get_streaming_encoder(w: io::Writer, opts: [Options]...) -> &Encoder {
    {
        let (_, ok) = try_as<&bytes::Buffer>(w)
        if ok {
            let mutable e = assert_as<&Encoder>(bytes_buffer_encoder_pool.get())
            e.s.reset(nil, w, opts...)
            return e
        } else {
            let mutable e = assert_as<&Encoder>(streaming_encoder_pool.get())
            e.s.reset(e.s.encode_buffer.buf[..<0], w, opts...)
            return e
        }
    }
}

function put_streaming_encoder(mutable e: &Encoder) {
    if e.s.encode_buffer.avail_buffer.capacity() > 64 << 10 {
        e.s.encode_buffer.avail_buffer = nil
    }
    {
        let (_, ok) = try_as<&bytes::Buffer>(e.s.encode_buffer.wr)
        if ok {
            (e.s.encode_buffer.wr, e.s.encode_buffer.buf) = (nil, nil)
            bytes_buffer_encoder_pool.put(e)
        } else {
            e.s.encode_buffer.wr = nil
            if e.s.encode_buffer.buf.capacity() > 64 << 10 {
                e.s.encode_buffer.buf = nil
            }
            streaming_encoder_pool.put(e)
        }
    }
}

// This does not own the internal buffer since it is externally provided.
let mutable buffered_decoder_pool = &sync::Pool { new: function() -> any {
    return &Decoder {}
} }

// This owns the internal buffer, but it is only used to temporarily store
// buffered JSON fetched from the underlying io.Reader.
// In a sufficiently efficient streaming mode, we do not expect the buffer
// to grow arbitrarily large. Thus, we avoid recycling large buffers.
let mutable streaming_decoder_pool = &sync::Pool { new: function() -> any {
    return &Decoder {}
} }

// This does not own the internal buffer since
// it is taken directly from the provided bytes.Buffer.
let mutable bytes_buffer_decoder_pool = buffered_decoder_pool

function get_buffered_decoder(b: [byte], opts: [Options]...) -> &Decoder {
    let mutable d = assert_as<&Decoder>(buffered_decoder_pool.get())
    d.s.reset(b, nil, opts...)
    return d
}

function put_buffered_decoder(mutable d: &Decoder) {
    d.s.decode_buffer.buf = nil
    buffered_decoder_pool.put(d)
}

function get_streaming_decoder(r: io::Reader, opts: [Options]...) -> &Decoder {
    {
        let (_, ok) = try_as<&bytes::Buffer>(r)
        if ok {
            let mutable d = assert_as<&Decoder>(bytes_buffer_decoder_pool.get())
            d.s.reset(nil, r, opts...)
            return d
        } else {
            let mutable d = assert_as<&Decoder>(streaming_decoder_pool.get())
            d.s.reset(d.s.decode_buffer.buf[..<0], r, opts...)
            return d
        }
    }
}

function put_streaming_decoder(mutable d: &Decoder) {
    {
        let (_, ok) = try_as<&bytes::Buffer>(d.s.decode_buffer.rd)
        if ok {
            (d.s.decode_buffer.rd, d.s.decode_buffer.buf) = (nil, nil)
            bytes_buffer_decoder_pool.put(d)
        } else {
            d.s.decode_buffer.rd = nil
            if d.s.decode_buffer.buf.capacity() > 64 << 10 {
                d.s.decode_buffer.buf = nil
            }
            streaming_decoder_pool.put(d)
        }
    }
}
