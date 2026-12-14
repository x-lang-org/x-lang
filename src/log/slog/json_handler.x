// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/json_handler.go
module slog

import bytes
import context
import encoding.json
import errors
import fmt
import internal.goexperiment
import io
import log.slog.internal.buffer
import strconv
import sync
import time
import unicode.utf8

// JSONHandler is a `Handler` that writes Records to an `io::Writer` as
// line-delimited JSON objects.
export struct JSONHandler {
    common_handler: &CommonHandler,
}

function (self_recv: JSONHandler).attr_sep() -> string {
    return self_recv.common_handler.attr_sep()
}

function (self_recv: JSONHandler).clone() -> &CommonHandler {
    return self_recv.common_handler.clone()
}

function (self_recv: JSONHandler).new_handle_state(buf: &buffer::Buffer, free_buf: boolean, sep: string) -> HandleState {
    return self_recv.common_handler.new_handle_state(buf, free_buf, sep)
}

// new_json_handler creates a `JSONHandler` that writes to w,
// using the given options.
// If opts is nil, the default options are used.
export function new_json_handler(w: io::Writer, mutable opts: &HandlerOptions) -> &JSONHandler {
    if opts == nil {
        opts = &HandlerOptions {}
    }
    return &JSONHandler { common_handler: &CommonHandler { json: true, w: w, opts: *opts, mu: &sync::Mutex {} } }
}

// JSONHandler.enabled reports whether the handler handles records at the given level.
// The handler ignores records whose level is lower.
export function (mutable h: &JSONHandler).enabled(_: context::Context, level: Level) -> boolean {
    return h.common_handler.enabled(level)
}

// JSONHandler.with_attrs returns a new `JSONHandler` whose attributes consists
// of h's attributes followed by attrs.
export function (mutable h: &JSONHandler).with_attrs(attrs: [Attr]) -> Handler {
    return &JSONHandler { common_handler: h.common_handler.with_attrs(attrs) }
}

export function (mutable h: &JSONHandler).with_group(name: string) -> Handler {
    return &JSONHandler { common_handler: h.common_handler.with_group(name) }
}

// JSONHandler.handle formats its argument `Record` as a JSON object on a single line.
// If the Record's time is zero, the time is omitted.
// Otherwise, the key is "time"
// and the value is output as with json.Marshal.
// The level's key is "level" and its value is the result of calling `Level.string`.
// If the AddSource option is set and source information is available,
// the key is "source", and the value is a record of type `Source`.
// The message's key is "msg".
// To modify these or other attributes, or remove them from the output, use
// `HandlerOptions.replace_attr`.
// Values are formatted as with an [encoding/json.Encoder] with SetEscapeHTML(false),
// with two exceptions.
// First, an Attr whose Value is of type error is formatted as a string, by
// calling its Error method. Only errors in Attrs receive this special treatment,
// not errors embedded in structs, slices, maps or other data structures that
// are processed by the [encoding/json] package.
// Second, an encoding failure does not cause Handle to return an error.
// Instead, the error message is formatted as a string.
// Each call to Handle results in a single serialized call to io.Writer.Write.
export function (mutable h: &JSONHandler).handle(_: context::Context, r: Record) -> Error {
    return h.common_handler.handle(r)
}

// Adapted from time.Time.MarshalJSON to avoid allocation.
function append_json_time(mutable s: &HandleState, t: time::Time) {
    {
        let y = t.year()
        if y < 0 or y >= 10000 {
            s.append_error(errors::new("time.Time year outside of range [0,9999]"))
            return
        }
    }
    s.buf.write_byte('"')
    *s.buf = t.append_format(*s.buf, time::RFC3339_NANO)
    s.buf.write_byte('"')
}

function append_json_value(mutable s: &HandleState, v: Value) -> Error {
    when v.kind() is {
        KIND_STRING => {
            s.append_string(v.str())
        }
        KIND_INT64 => {
            *s.buf = strconv::append_int(*s.buf, v.int64(), 10)
        }
        KIND_UINT64 => {
            *s.buf = strconv::append_uint(*s.buf, v.uint64(), 10)
        }
        KIND_FLOAT64 => {
            {
                let err = append_json_marshal(s.buf, v.float64())
                if err != nil {
                    return err
                }
            }
        }
        KIND_BOOL => {
            *s.buf = strconv::append_bool(*s.buf, v.bool())
        }
        KIND_DURATION => {
            *s.buf = strconv::append_int(*s.buf, v.duration() as int64, 10)
        }
        KIND_TIME => {
            s.append_time(v.time())
        }
        KIND_ANY => {
            let a = v.any()
            let (_, jm) = try_as<json::Marshaler>(a)
            {
                let (err, ok) = try_as<Error>(a)
                if ok and not jm {
                    s.append_string(err.error())
                } else {
                    return append_json_marshal(s.buf, a)
                }
            }
        }
        _ => {
            panic(fmt::sprintf("bad kind: %s", v.kind()))
        }
    }
    return nil
}

struct JsonEncoder {
    buf: &bytes::Buffer,
    json: &json::Encoder,
}

let mutable json_encoder_pool = &sync::Pool { new: function() -> any {
    let mutable enc = &JsonEncoder { buf: &bytes::Buffer {} }
    enc.json = json::new_encoder(enc.buf)
    enc.json.set_escape_html(false)
    return enc
} }

function append_json_marshal(mutable buf: &buffer::Buffer, v: any) -> Error {
    let mutable j = assert_as<&JsonEncoder>(json_encoder_pool.get())
    defer function() {
        // To reduce peak allocation, return only smaller buffers to the pool.
        const MAX_BUFFER_SIZE = 16 << 10
        if j.buf.cap() > MAX_BUFFER_SIZE {
            return
        }
        j.buf.reset()
        json_encoder_pool.put(j)
    }()
    {
        let err = j.json.encode(v)
        if err != nil {
            return err
        }
    }
    let bs = j.buf.bytes()
    buf.write(bs[..<bs.length() - 1])
    return nil
}

// append_escaped_json_string escapes s for JSON and appends it to buf.
// It does not surround the string in quotation marks.
// Modified from encoding/json/encode.go:encodeState.string,
// with escapeHTML set to false.
function append_escaped_json_string(mutable buf: [byte], s: string) -> [byte] {
    let char = function(b: byte) {
        buf = buf.appending(b)
    }
    let str = function(s: string) {
        buf = buf.extend(s)
    }
    let mutable start = 0
    {
        let mutable i = 0
        while i < s.length() {
            {
                let b = s[i]
                if b < utf8::RUNE_SELF {
                    if safe_set[b] {
                        i += 1
                        continue
                    }
                    if start < i {
                        str(s[start..<i])
                    }
                    char('\\')
                    when b is {
                        '\\' | '"' => {
                            char(b)
                        }
                        '\n' => {
                            char('n')
                        }
                        '\r' => {
                            char('r')
                        }
                        '\t' => {
                            char('t')
                        }
                        _ => {
                            str("u00")
                            char(HEX[b >> 4])
                            char(HEX[b & 0xF])
                        }
                    }
                    i += 1
                    start = i
                    continue
                }
            }
            let (c, size) = utf8::decode_rune_in_string(s[i..])
            if c == utf8::RUNE_ERROR and size == 1 {
                if start < i {
                    str(s[start..<i])
                }
                if goexperiment::JSO_NV2 {
                    str("\ufffd")
                } else {
                    str("\\ufffd")
                }
                i += size
                start = i
                continue
            }
            if c == '\u2028' or c == '\u2029' {
                if start < i {
                    str(s[start..<i])
                }
                str("\\u202")
                char(HEX[c & 0xF])
                i += size
                start = i
                continue
            }
            i += size
        }
    }
    if start < s.length() {
        str(s[start..])
    }
    return buf
}

const HEX = "0123456789abcdef"

// Copied from encoding/json/tables.go.
// safeSet holds the value true if the ASCII character with the given array
// position can be represented inside a JSON string without any further
// escaping.
// All values are true except for the ASCII control characters (0-31), the
// double quote ("), and the backslash character ("\").
let safe_set: [boolean; 128] = [
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, true, true, false, true, true, true, true, true,
    true, true, true, true, true, true, true, true, true, true, true, true, true, true, true,
    true, true, true, true, true, true, true, true, true, true, true, true, true, true, true,
    true, true, true, true, true, true, true, true, true, true, true, true, true, true, true,
    true, true, true, true, true, true, true, false, true, true, true, true, true, true, true,
    true, true, true, true, true, true, true, true, true, true, true, true, true, true, true,
    true, true, true, true, true, true, true, true, true, true, true, true, true
]
