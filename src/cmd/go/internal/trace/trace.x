// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/trace/trace.go
module trace

import context
import encoding.json
import errors
import internal.trace.traceviewer.format
import os
import strings
import sync.atomic
import time

const PHASE_DURATION_BEGIN = "B"

const PHASE_DURATION_END = "E"

const PHASE_FLOW_START = "s"

const PHASE_FLOW_END = "f"

const BIND_ENCLOSING_SLICE = "e"

let mutable trace_started = atomic::Bool {}

function get_trace_context(ctx: context::Context) -> (TraceContext, boolean) {
    if not trace_started.load() {
        return (TraceContext {}, false)
    }
    let v = ctx.value(TraceKey {})
    if v == nil {
        return (TraceContext {}, false)
    }
    return (assert_as<TraceContext>(v), true)
}

// start_span starts a trace event with the given name. The Span ends when its Done method is called.
export function start_span(mutable ctx: context::Context, name: string) -> (context::Context, &Span) {
    let (mutable tc, ok) = get_trace_context(ctx)
    if not ok {
        return (ctx, nil)
    }
    let child_span = &Span { t: tc.t, name: name, tid: tc.tid, start: time::now() }
    tc.t.write_event(&format::Event {
        name: child_span.name,
        time: (child_span.start.unix_nano() as float) / (time::MICROSECOND as float),
        tid: child_span.tid,
        phase: PHASE_DURATION_BEGIN,
    })
    ctx = context::with_value(ctx, TraceKey {}, TraceContext { t: tc.t, tid: tc.tid })
    return (ctx, child_span)
}

// start_goroutine associates the context with a new Thread ID. The Chrome trace viewer associates each
// trace event with a thread, and doesn't expect events with the same thread id to happen at the
// same time.
export function start_goroutine(ctx: context::Context) -> context::Context {
    let (mutable tc, ok) = get_trace_context(ctx)
    if not ok {
        return ctx
    }
    return context::with_value(ctx, TraceKey {}, TraceContext { t: tc.t, tid: tc.t.get_next_tid() })
}

// flow marks a flow indicating that the 'to' span depends on the 'from' span.
// Flow should be called while the 'to' span is in progress.
export function flow(ctx: context::Context, from: &Span, to: &Span) {
    let (mutable tc, ok) = get_trace_context(ctx)
    if not ok or from == nil or to == nil {
        return
    }
    let id = tc.t.get_next_flow_id()
    tc.t.write_event(&format::Event {
        name: from.name + " -> " + to.name,
        category: "flow",
        id: id,
        time: (from.end.unix_nano() as float) / (time::MICROSECOND as float),
        phase: PHASE_FLOW_START,
        tid: from.tid,
    })
    tc.t.write_event(&format::Event {
        name: from.name + " -> " + to.name,
        category: "flow",
        id: id,
        time: (to.start.unix_nano() as float) / (time::MICROSECOND as float),
        phase: PHASE_FLOW_END,
        tid: to.tid,
        bind_point: BIND_ENCLOSING_SLICE,
    })
}

export struct Span {
    t: &Tracer,
    name: string,
    tid: uint64,
    start: time::Time,
    end: time::Time,
}

export function (mutable s: &Span).done() {
    if s == nil {
        return
    }
    s.end = time::now()
    s.t.write_event(&format::Event {
        name: s.name,
        time: (s.end.unix_nano() as float) / (time::MICROSECOND as float),
        tid: s.tid,
        phase: PHASE_DURATION_END,
    })
}

struct Tracer {
    file: Channel<TraceFile>,
    next_tid: atomic::Uint64,
    next_flow_id: atomic::Uint64,
}

function (t: &Tracer).write_event(ev: &format::Event) -> Error {
    let mutable f = t.file.receive()
    defer function() {
        t.file.send(f)
    }()
    let mutable err: Error = nil
    if f.entries == 0 {
        (_, err) = f.sb.write_string("[\n")
    } else {
        (_, err) = f.sb.write_string(",")
    }
    f.entries += 1
    if err != nil {
        return nil
    }
    {
        let err = f.enc.encode(ev)
        if err != nil {
            return err
        }
    }
    (_, err) = f.f.write_string(f.sb.string())
    f.sb.reset()
    return err
}

export function (t: &Tracer).close() -> Error {
    let mutable f = t.file.receive()
    defer function() {
        t.file.send(f)
    }()
    let (_, mutable first_err) = f.f.write_string("]")
    {
        let err = f.f.close()
        if first_err == nil {
            first_err = err
        }
    }
    return first_err
}

function (mutable t: &Tracer).get_next_tid() -> uint64 {
    return t.next_tid.add(1)
}

function (mutable t: &Tracer).get_next_flow_id() -> uint64 {
    return t.next_flow_id.add(1)
}

// TraceKey is the context key for tracing information. It is unexported to prevent collisions with context keys defined in
// other packages.
struct TraceKey {}

struct TraceContext {
    t: &Tracer,
    tid: uint64,
}

// start starts a trace which writes to the given file.
export function start(mutable ctx: context::Context, file: string) -> (context::Context, () -> Error, Error) {
    trace_started.store(true)
    if file == "" {
        return (nil, nil, errors::new("no trace file supplied"))
    }
    let (f, err) = os::create(file)
    if err != nil {
        return (nil, nil, err)
    }
    let t = &Tracer { file: Channel<TraceFile>::new(1) }
    let sb = &strings::Builder {}
    t.file.send(TraceFile { f: f, sb: sb, enc: json::new_encoder(sb) })
    ctx = context::with_value(ctx, TraceKey {}, TraceContext { t: t })
    return (ctx, t.close, nil)
}

struct TraceFile {
    f: &os::File,
    sb: &strings::Builder,
    enc: &json::Encoder,
    entries: int64,
}
