// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/text_handler.go
module slog

import context
import encoding
import fmt
import io
import reflect
import strconv
import sync
import unicode
import unicode.utf8
import log.slog.internal.buffer

// TextHandler is a `Handler` that writes Records to an `io::Writer` as a
// sequence of key=value pairs separated by spaces and followed by a newline.
export struct TextHandler {
    common_handler: &CommonHandler,
}

function (self_recv: TextHandler).attr_sep() -> string {
    return self_recv.common_handler.attr_sep()
}

function (self_recv: TextHandler).clone() -> &CommonHandler {
    return self_recv.common_handler.clone()
}

function (self_recv: TextHandler).new_handle_state(buf: &buffer::Buffer, free_buf: boolean, sep: string) -> HandleState {
    return self_recv.common_handler.new_handle_state(buf, free_buf, sep)
}

// new_text_handler creates a `TextHandler` that writes to w,
// using the given options.
// If opts is nil, the default options are used.
export function new_text_handler(w: io::Writer, mutable opts: &HandlerOptions) -> &TextHandler {
    if opts == nil {
        opts = &HandlerOptions {}
    }
    return &TextHandler { common_handler: &CommonHandler { json: false, w: w, opts: *opts, mu: &sync::Mutex {} } }
}

// TextHandler.enabled reports whether the handler handles records at the given level.
// The handler ignores records whose level is lower.
export function (mutable h: &TextHandler).enabled(_: context::Context, level: Level) -> boolean {
    return h.common_handler.enabled(level)
}

// TextHandler.with_attrs returns a new `TextHandler` whose attributes consists
// of h's attributes followed by attrs.
export function (mutable h: &TextHandler).with_attrs(attrs: [Attr]) -> Handler {
    return &TextHandler { common_handler: h.common_handler.with_attrs(attrs) }
}

export function (mutable h: &TextHandler).with_group(name: string) -> Handler {
    return &TextHandler { common_handler: h.common_handler.with_group(name) }
}

// TextHandler.handle formats its argument `Record` as a single line of space-separated
// key=value items.
// If the Record's time is zero, the time is omitted.
// Otherwise, the key is "time"
// and the value is output in RFC3339 format with millisecond precision.
// The level's key is "level" and its value is the result of calling `Level.string`.
// If the AddSource option is set and source information is available,
// the key is "source" and the value is output as FILE:LINE.
// The message's key is "msg".
// To modify these or other attributes, or remove them from the output, use
// `HandlerOptions.replace_attr`.
// If a value implements `encoding::TextMarshaler`, the result of MarshalText is
// written. Otherwise, the result of `fmt::sprint` is written.
// Keys and values are quoted with `strconv::quote` if they contain Unicode space
// characters, non-printing characters, '"' or '='.
// Keys inside groups consist of components (keys or group names) separated by
// dots. No further escaping is performed.
// Thus there is no way to determine from the key "a.b.c" whether there
// are two groups "a" and "b" and a key "c", or a single group "a.b" and a key "c",
// or single group "a" and a key "b.c".
// If it is necessary to reconstruct the group structure of a key
// even in the presence of dots inside components, use
// `HandlerOptions.replace_attr` to encode that information in the key.
// Each call to Handle results in a single serialized call to
// io.Writer.Write.
export function (mutable h: &TextHandler).handle(_: context::Context, r: Record) -> Error {
    return h.common_handler.handle(r)
}

function append_text_value(mutable s: &HandleState, v: Value) -> Error {
    when v.kind() is {
        KIND_STRING => {
            s.append_string(v.str())
        }
        KIND_TIME => {
            s.append_time(v.time_inner())
        }
        KIND_ANY => {
            {
                let (ta, ok) = try_as<encoding::TextAppender>(v.any_field)
                if ok {
                    let mutable buf: [byte] = nil
                    let mutable err: Error = nil
                    (buf, err) = ta.append_text(buf)
                    if err != nil {
                        return err
                    }
                    s.append_string(buf as string)
                    return nil
                } else {
                    {
                        let (tm, ok) = try_as<encoding::TextMarshaler>(v.any_field)
                        if ok {
                            let (data, err) = tm.marshal_text()
                            if err != nil {
                                return err
                            }
                            s.append_string(data as string)
                            return nil
                        }
                    }
                }
            }
            {
                let (bs, ok) = byte_slice(v.any_field)
                if ok {
                    s.buf.write_string(strconv::quote(bs as string))
                    return nil
                }
            }
            s.append_string(fmt::sprintf("%+v", v.any()))
        }
        _ => {
            *s.buf = v.append(*s.buf)
        }
    }
    return nil
}

// byte_slice returns its argument as a [byte] if the argument's
// underlying type is [byte], along with a second return value of true.
// Otherwise it returns nil, false.
function byte_slice(a: any) -> ([byte], boolean) {
    {
        let (bs, ok) = try_as<[byte]>(a)
        if ok {
            return (bs, true)
        }
    }
    let t = reflect::type_of(a)
    if t != nil and t.kind() == reflect::SLICE and t.elem().kind() == reflect::UINT8 {
        return (reflect::value_of(a).bytes(), true)
    }
    return (nil, false)
}

function needs_quoting(s: string) -> boolean {
    if s.length() == 0 {
        return true
    }
    {
        let mutable i = 0
        while i < s.length() {
            let b = s[i]
            if b < utf8::RUNE_SELF {
                if b != '\\' and (b == ' ' or b == '=' or not safe_set[b]) {
                    return true
                }
                i += 1
                continue
            }
            let (r, size) = utf8::decode_rune_in_string(s[i..])
            if r == utf8::RUNE_ERROR or unicode::is_space(r) or not unicode::is_print(r) {
                return true
            }
            i += size
        }
    }
    return false
}
