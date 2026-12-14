// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/handler.go
module slog

import context
import fmt
import io
import log.slog.internal.buffer
import reflect
import slices
import strconv
import sync
import time as time_pkg

// A Handler handles log records produced by a Logger.
// A typical handler may print log records to standard error,
// or write them to a file or database, or perhaps augment them
// with additional attributes and pass them on to another handler.
// Any of the Handler's methods may be called concurrently with itself
// or with other methods. It is the responsibility of the Handler to
// manage this concurrency.
// Users of the slog package should not invoke Handler methods directly.
// They should use the methods of `Logger` instead.
// Before implementing your own handler, consult https://go.dev/s/slog-handler-guide.
export interface Handler {
    function enabled(_: context::Context, _: Level) -> boolean
    function handle(_: context::Context, _: Record) -> Error
    function with_attrs(attrs: [Attr]) -> Handler
    function with_group(name: string) -> Handler
}

struct DefaultHandler {
    ch: &CommonHandler,
    output: (uintptr, [byte]) -> Error,
}

function new_default_handler(output: (uintptr, [byte]) -> Error) -> &DefaultHandler {
    return &DefaultHandler { ch: &CommonHandler { json: false }, output: output }
}

export function (&DefaultHandler).enabled(_: context::Context, l: Level) -> boolean {
    return l >= log_logger_level.level()
}

// Collect the level, attributes and message in a string and
// write it with the default log.Logger.
// Let the log.Logger handle time and file/line.
export function (mutable h: &DefaultHandler).handle(ctx: context::Context, r: Record) -> Error {
    let mutable buf = buffer::new()
    buf.write_string(r.level.string())
    buf.write_byte(' ')
    buf.write_string(r.message)
    let mutable state = h.ch.new_handle_state(buf, true, " ")
    defer state.free()
    state.append_non_built_ins(r)
    return h.output(r.pc, *buf)
}

export function (mutable h: &DefaultHandler).with_attrs(as: [Attr]) -> Handler {
    return &DefaultHandler { ch: h.ch.with_attrs(as), output: h.output }
}

export function (mutable h: &DefaultHandler).with_group(name: string) -> Handler {
    return &DefaultHandler { ch: h.ch.with_group(name), output: h.output }
}

// HandlerOptions are options for a `TextHandler` or `JSONHandler`.
// A zero HandlerOptions consists entirely of default values.
export struct HandlerOptions {
    export add_source: boolean,
    export level: Leveler,
    export replace_attr: ([string], Attr) -> Attr,
}

// TIME_KEY is the key used by the built-in handlers for the time
// when the log method is called. The associated Value is a `time_pkg::Time`.
export const TIME_KEY = "time"

// LEVEL_KEY is the key used by the built-in handlers for the level
// of the log call. The associated value is a `Level`.
export const LEVEL_KEY = "level"

// MESSAGE_KEY is the key used by the built-in handlers for the
// message of the log call. The associated value is a string.
export const MESSAGE_KEY = "msg"

// SOURCE_KEY is the key used by the built-in handlers for the source file
// and line of the log call. The associated value is a *`Source`.
export const SOURCE_KEY = "source"

struct CommonHandler {
    json: boolean,
    opts: HandlerOptions,
    preformatted_attrs: [byte],
    group_prefix: string,
    groups: [string],
    n_open_groups: integer,
    mu: &sync::Mutex,
    w: io::Writer,
}

function (h: &CommonHandler).clone() -> &CommonHandler {
    return &CommonHandler {
        json: h.json,
        opts: h.opts,
        preformatted_attrs: slices::clip(h.preformatted_attrs),
        group_prefix: h.group_prefix,
        groups: slices::clip(h.groups),
        n_open_groups: h.n_open_groups,
        w: h.w,
        mu: h.mu,
    }
}

// CommonHandler.enabled reports whether l is greater than or equal to the
// minimum level.
function (h: &CommonHandler).enabled(l: Level) -> boolean {
    let mutable min_level = LEVEL_INFO
    if h.opts.level != nil {
        min_level = h.opts.level.level()
    }
    return l >= min_level
}

function (mutable h: &CommonHandler).with_attrs(as: [Attr]) -> &CommonHandler {
    if count_empty_groups(as) == as.length() {
        return h
    }
    let mutable h2 = h.clone()
    let mutable state = h2.new_handle_state((&h2.preformatted_attrs) as &buffer::Buffer, false, "")
    defer state.free()
    state.prefix.write_string(h.group_prefix)
    {
        let pfa = h2.preformatted_attrs
        if pfa.length() > 0 {
            state.sep = h.attr_sep()
            if h2.json and pfa[pfa.length() - 1] == '{' {
                state.sep = ""
            }
        }
    }
    let pos = state.buf.len()
    state.open_groups()
    if not state.append_attrs(as) {
        state.buf.set_len(pos)
    } else {
        h2.group_prefix = state.prefix.string()
        h2.n_open_groups = h2.groups.length()
    }
    return h2
}

function (mutable h: &CommonHandler).with_group(name: string) -> &CommonHandler {
    let mutable h2 = h.clone()
    h2.groups = h2.groups.appending(name)
    return h2
}

// CommonHandler.handle is the internal implementation of Handler.Handle
// used by TextHandler and JSONHandler.
function (mutable h: &CommonHandler).handle(r: Record) -> Error {
    let mutable state = h.new_handle_state(buffer::new(), true, "")
    defer state.free()
    if h.json {
        state.buf.write_byte('{')
    }
    let state_groups = state.groups
    state.groups = nil
    let rep = h.opts.replace_attr
    if not r.time.is_zero() {
        let key = TIME_KEY
        let val = r.time.round(0)
        if rep == nil {
            state.append_key(key)
            state.append_time(val)
        } else {
            state.append_attr(time(key, val))
        }
    }
    let mutable key = LEVEL_KEY
    let val = r.level
    if rep == nil {
        state.append_key(key)
        state.append_string(val.string())
    } else {
        state.append_attr(any_val(key, val))
    }
    if h.opts.add_source {
        let mutable src = r.source()
        if src == nil {
            src = &Source {}
        }
        state.append_attr(any_val(SOURCE_KEY, src))
    }
    key = MESSAGE_KEY
    let msg = r.message
    if rep == nil {
        state.append_key(key)
        state.append_string(msg)
    } else {
        state.append_attr(string_val(key, msg))
    }
    state.groups = state_groups
    state.append_non_built_ins(r)
    state.buf.write_byte('\n')
    h.mu.lock()
    defer h.mu.unlock()
    let (_, err) = h.w.write(*state.buf)
    return err
}

function (mutable s: &HandleState).append_non_built_ins(r: Record) {
    {
        let pfa = s.h.preformatted_attrs
        if pfa.length() > 0 {
            s.buf.write_string(s.sep)
            s.buf.write(pfa)
            s.sep = s.h.attr_sep()
            if s.h.json and pfa[pfa.length() - 1] == '{' {
                s.sep = ""
            }
        }
    }
    let mutable n_open_groups = s.h.n_open_groups
    if r.num_attrs() > 0 {
        s.prefix.write_string(s.h.group_prefix)
        let pos = s.buf.len()
        s.open_groups()
        n_open_groups = s.h.groups.length()
        let mutable empty = true
        r.attrs(function(a: Attr) -> boolean {
            if s.append_attr(a) {
                empty = false
            }
            return true
        })
        if empty {
            s.buf.set_len(pos)
            n_open_groups = s.h.n_open_groups
        }
    }
    if s.h.json {
        for _ in 0..<s.h.groups[..<n_open_groups].length() {
            s.buf.write_byte('}')
        }
        s.buf.write_byte('}')
    }
}

// CommonHandler.attr_sep returns the separator between attributes.
function (h: &CommonHandler).attr_sep() -> string {
    if h.json {
        return ","
    }
    return " "
}

// HandleState holds state for a single call to commonHandler.handle.
// The initial value of sep determines whether to emit a separator
// before the next key, after which it stays true.
struct HandleState {
    h: &CommonHandler,
    buf: &buffer::Buffer,
    free_buf: boolean,
    sep: string,
    prefix: &buffer::Buffer,
    groups: &[string],
}

let mutable group_pool = sync::Pool { new: function() -> any {
    let mutable s = ([string])::with_capacity(10)
    return &s
} }

function (h: &CommonHandler).new_handle_state(buf: &buffer::Buffer, free_buf: boolean, sep: string) -> HandleState {
    let mutable s = HandleState { h: h, buf: buf, free_buf: free_buf, sep: sep, prefix: buffer::new() }
    if h.opts.replace_attr != nil {
        s.groups = assert_as<&[string]>(group_pool.get())
        *s.groups = (*s.groups).extend(h.groups[..<h.n_open_groups])
    }
    return s
}

function (mutable s: &HandleState).free() {
    if s.free_buf {
        s.buf.free()
    }
    {
        let mutable gs = s.groups
        if gs != nil {
            *gs = (*gs)[..<0]
            group_pool.put(gs)
        }
    }
    s.prefix.free()
}

function (mutable s: &HandleState).open_groups() {
    for n in s.h.groups[s.h.n_open_groups..] {
        s.open_group(n)
    }
}

// Separator for group names and keys.
const KEY_COMPONENT_SEP = '.'

// HandleState.open_group starts a new group of attributes
// with the given name.
function (mutable s: &HandleState).open_group(name: string) {
    if s.h.json {
        s.append_key(name)
        s.buf.write_byte('{')
        s.sep = ""
    } else {
        s.prefix.write_string(name)
        s.prefix.write_byte(KEY_COMPONENT_SEP)
    }
    if s.groups != nil {
        *s.groups = (*s.groups).appending(name)
    }
}

// HandleState.close_group ends the group with the given name.
function (mutable s: &HandleState).close_group(name: string) {
    if s.h.json {
        s.buf.write_byte('}')
    } else {
        *s.prefix = (*s.prefix)[..<(*s.prefix).length() - name.length() - 1]
    }
    s.sep = s.h.attr_sep()
    if s.groups != nil {
        *s.groups = (*s.groups)[..<(*s.groups).length() - 1]
    }
}

// HandleState.append_attrs appends the slice of Attrs.
// It reports whether something was appended.
function (mutable s: &HandleState).append_attrs(as: [Attr]) -> boolean {
    let mutable non_empty = false
    for a in as {
        if s.append_attr(a) {
            non_empty = true
        }
    }
    return non_empty
}

// HandleState.append_attr appends the Attr's key and value.
// It handles replacement and checking for an empty key.
// It reports whether something was appended.
function (mutable s: &HandleState).append_attr(mutable a: Attr) -> boolean {
    a.value = a.value.resolve()
    {
        let rep = s.h.opts.replace_attr
        if rep != nil and a.value.kind() != KIND_GROUP {
            let mutable gs: [string] = nil
            if s.groups != nil {
                gs = *s.groups
            }
            a = rep(gs, a)
            a.value = a.value.resolve()
        }
    }
    if a.is_empty() {
        return false
    }
    {
        let v = a.value
        if v.kind() == KIND_ANY {
            {
                let (mutable src, ok) = try_as<&Source>(v.any())
                if ok {
                    if src.is_empty() {
                        return false
                    }
                    if s.h.json {
                        a.value = src.group()
                    } else {
                        a.value = string_value(fmt::sprintf("%s:%d", src.file, src.line))
                    }
                }
            }
        }
    }
    if a.value.kind() == KIND_GROUP {
        let attrs = a.value.group()
        if attrs.length() > 0 {
            let pos = s.buf.len()
            if a.key != "" {
                s.open_group(a.key)
            }
            if not s.append_attrs(attrs) {
                s.buf.set_len(pos)
                return false
            }
            if a.key != "" {
                s.close_group(a.key)
            }
        }
    } else {
        s.append_key(a.key)
        s.append_value(a.value)
    }
    return true
}

function (mutable s: &HandleState).append_error(err: Error) {
    s.append_string(fmt::sprintf("!ERROR:%v", err))
}

function (mutable s: &HandleState).append_key(key: string) {
    s.buf.write_string(s.sep)
    if s.prefix != nil and (*s.prefix).length() > 0 {
        s.append_two_strings((*s.prefix) as string, key)
    } else {
        s.append_string(key)
    }
    if s.h.json {
        s.buf.write_byte(':')
    } else {
        s.buf.write_byte('=')
    }
    s.sep = s.h.attr_sep()
}

// HandleState.append_two_strings implements appendString(prefix + key), but faster.
function (mutable s: &HandleState).append_two_strings(x: string, y: string) {
    let mutable buf = *s.buf
    when {
        s.h.json => {
            buf.write_byte('"')
            buf = append_escaped_json_string(buf, x)
            buf = append_escaped_json_string(buf, y)
            buf.write_byte('"')
        }
        not needs_quoting(x) and not needs_quoting(y) => {
            buf.write_string(x)
            buf.write_string(y)
        }
        _ => {
            buf = strconv::append_quote(buf, x + y)
        }
    }
    *s.buf = buf
}

function (mutable s: &HandleState).append_string(str: string) {
    if s.h.json {
        s.buf.write_byte('"')
        *s.buf = append_escaped_json_string(*s.buf, str)
        s.buf.write_byte('"')
    } else {
        if needs_quoting(str) {
            *s.buf = strconv::append_quote(*s.buf, str)
        } else {
            s.buf.write_string(str)
        }
    }
}

function (mutable s: &HandleState).append_value(v: Value) {
    defer function() {
        {
            let r = recover()
            if r != nil {
                {
                    let v = reflect::value_of(v.any_field)
                    if v.kind() == reflect::POINTER and v.is_nil() {
                        s.append_string("<nil>")
                        return
                    }
                }
                s.append_string(fmt::sprintf("!PANIC: %v", r))
            }
        }
    }()
    let mutable err: Error = nil
    if s.h.json {
        err = append_json_value(s, v)
    } else {
        err = append_text_value(s, v)
    }
    if err != nil {
        s.append_error(err)
    }
}

function (mutable s: &HandleState).append_time(t: time_pkg::Time) {
    if s.h.json {
        append_json_time(s, t)
    } else {
        *s.buf = append_rfc3339_millis(*s.buf, t)
    }
}

function append_rfc3339_millis(mutable b: [byte], mutable t: time_pkg::Time) -> [byte] {
    // Format according to time.RFC3339Nano since it is highly optimized,
    // but truncate it to use millisecond resolution.
    // Unfortunately, that format trims trailing 0s, so add 1/10 millisecond
    // to guarantee that there are exactly 4 digits after the period.
    const PREFIX_LEN = "2006-01-02T15:04:05.000".length()
    let n = b.length()
    t = t.truncate(time_pkg::MILLISECOND).add(time_pkg::MILLISECOND / 10)
    b = t.append_format(b, time_pkg::RFC3339_NANO)
    b = b[..<n + PREFIX_LEN].extend(b[n + PREFIX_LEN + 1..])
    return b
}

// discard_handler discards all log output.
// DiscardHandler.Enabled returns false for all Levels.
export let discard_handler: Handler = DiscardHandler {}

struct DiscardHandler {}

export function (dh: DiscardHandler).enabled(_: context::Context, _: Level) -> boolean {
    return false
}

export function (dh: DiscardHandler).handle(_: context::Context, _: Record) -> Error {
    return nil
}

export function (dh: DiscardHandler).with_attrs(attrs: [Attr]) -> Handler {
    return dh
}

export function (dh: DiscardHandler).with_group(name: string) -> Handler {
    return dh
}
