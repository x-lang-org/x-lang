// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/internal/benchmarks/handlers.go
module benchmarks

import context
import fmt
import io
import log.slog
import log.slog.internal.buffer
import strconv
import time

// A fastTextHandler writes a Record to an io.Writer in a format similar to
// slog.TextHandler, but without quoting or locking. It has a few other
// performance-motivated shortcuts, like writing times as seconds since the
// epoch instead of strings.
// It is intended to represent a high-performance Handler that synchronously
// writes text (as opposed to binary).
struct FastTextHandler {
    w: io::Writer,
}

function new_fast_text_handler(w: io::Writer) -> slog::Handler {
    return &FastTextHandler { w: w }
}

export function (h: &FastTextHandler).enabled(_: context::Context, _: slog::Level) -> boolean {
    return true
}

export function (mutable h: &FastTextHandler).handle(_: context::Context, r: slog::Record) -> Error {
    let mutable buf = buffer::new()
    defer buf.free()
    if not r.time.is_zero() {
        buf.write_string("time=")
        h.append_time(buf, r.time)
        buf.write_byte(' ')
    }
    buf.write_string("level=")
    *buf = strconv::append_int(*buf, r.level as int64, 10)
    buf.write_byte(' ')
    buf.write_string("msg=")
    buf.write_string(r.message)
    r.attrs(function(a: slog::Attr) -> boolean {
        buf.write_byte(' ')
        buf.write_string(a.key)
        buf.write_byte('=')
        h.append_value(buf, a.value)
        return true
    })
    buf.write_byte('\n')
    let (_, err) = h.w.write(*buf)
    return err
}

function (mutable h: &FastTextHandler).append_value(mutable buf: &buffer::Buffer, v: slog::Value) {
    when v.kind() is {
        slog::KIND_STRING => {
            buf.write_string(v.string())
        }
        slog::KIND_INT64 => {
            *buf = strconv::append_int(*buf, v.int64(), 10)
        }
        slog::KIND_UINT64 => {
            *buf = strconv::append_uint(*buf, v.uint64(), 10)
        }
        slog::KIND_FLOAT64 => {
            *buf = strconv::append_float(*buf, v.float64(), 'g', -1, 64)
        }
        slog::KIND_BOOL => {
            *buf = strconv::append_bool(*buf, v.bool())
        }
        slog::KIND_DURATION => {
            *buf = strconv::append_int(*buf, v.duration().nanoseconds(), 10)
        }
        slog::KIND_TIME => {
            h.append_time(buf, v.time())
        }
        slog::KIND_ANY => {
            let a = v.any()
            {
                let a = a
                when a is {
                    Error as a => {
                        buf.write_string(a.error())
                    }
                    _ => {
                        fmt::fprint(buf, a)
                    }
                }
            }
        }
        _ => {
            panic(fmt::sprintf("bad kind: %s", v.kind()))
        }
    }
}

function (h: &FastTextHandler).append_time(mutable buf: &buffer::Buffer, t: time::Time) {
    *buf = strconv::append_int(*buf, t.unix(), 10)
}

export function (h: &FastTextHandler).with_attrs(_: [slog::Attr]) -> slog::Handler {
    panic("fastTextHandler: With unimplemented")
}

export function (&FastTextHandler).with_group(_: string) -> slog::Handler {
    panic("fastTextHandler: WithGroup unimplemented")
}

// An asyncHandler simulates a Handler that passes Records to a
// background task for processing.
// Because sending to a channel can be expensive due to locking,
// we simulate a lock-free queue by adding the Record to a ring buffer.
// Omitting the locking makes this little more than a copy of the Record,
// but that is a worthwhile thing to measure because Records are on the large
// side. Since nothing actually reads from the ring buffer, it can handle an
// arbitrary number of Records without either blocking or allocation.
struct AsyncHandler {
    ring_buffer: [slog::Record; 100],
    next: integer,
}

function new_async_handler() -> &AsyncHandler {
    return &AsyncHandler {}
}

export function (&AsyncHandler).enabled(_: context::Context, _: slog::Level) -> boolean {
    return true
}

export function (mutable h: &AsyncHandler).handle(_: context::Context, r: slog::Record) -> Error {
    h.ring_buffer[h.next] = r.clone()
    h.next = (h.next + 1) % h.ring_buffer.length()
    return nil
}

export function (&AsyncHandler).with_attrs(_: [slog::Attr]) -> slog::Handler {
    panic("asyncHandler: With unimplemented")
}

export function (&AsyncHandler).with_group(_: string) -> slog::Handler {
    panic("asyncHandler: WithGroup unimplemented")
}

// A disabledHandler's Enabled method always returns false.
struct DisabledHandler {}

export function (DisabledHandler).enabled(_: context::Context, _: slog::Level) -> boolean {
    return false
}

export function (DisabledHandler).handle(_: context::Context, _: slog::Record) -> Error {
    panic("should not be called")
}

export function (DisabledHandler).with_attrs(_: [slog::Attr]) -> slog::Handler {
    panic("disabledHandler: With unimplemented")
}

export function (DisabledHandler).with_group(_: string) -> slog::Handler {
    panic("disabledHandler: WithGroup unimplemented")
}
