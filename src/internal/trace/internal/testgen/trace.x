// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/internal/testgen/trace.go
module testgen

import bytes
import encoding.binary
import fmt
import os
import regexp
import strings
import time
import internal.trace
import internal.trace.raw
import internal.trace.tracev2
import internal.trace.version
import internal.txtar

export function main(ver: version::Version, f: (&Trace) -> unit) {
    let (mutable out, err) = os::create(os::args[1])
    if err != nil {
        panic(err.error())
    }
    defer out.close()
    let mutable trace = new_trace(ver)
    f(trace)
    {
        let (_, err) = out.write(trace.generate())
        if err != nil {
            panic(err.error())
        }
    }
}

// Trace represents an execution trace for testing.
// It does a little bit of work to ensure that the produced trace is valid,
// just for convenience. It mainly tracks batches and batch sizes (so they're
// trivially correct), tracks strings and stacks, and makes sure emitted string
// and stack batches are valid. That last part can be controlled by a few options.
// Otherwise, it performs no validation on the trace at all.
export struct Trace {
    ver: version::Version,
    names: {string: tracev2::EventType},
    specs: [tracev2::EventSpec],
    events: [raw::Event],
    gens: [&Generation],
    valid_timestamps: boolean,
    last_ts: Time,
    bad: boolean,
    bad_match: &regexp::Regexp,
}

// new_trace creates a new trace.
export function new_trace(ver: version::Version) -> &Trace {
    return &Trace { names: tracev2::event_names(ver.specs()), specs: ver.specs(), ver: ver, valid_timestamps: true }
}

// Trace.expect_failure writes down that the trace should be broken. The caller
// must provide a pattern matching the expected error produced by the parser.
export function (mutable t: &Trace).expect_failure(pattern: string) {
    t.bad = true
    t.bad_match = regexp::must_compile(pattern)
}

// Trace.expect_success writes down that the trace should successfully parse.
export function (mutable t: &Trace).expect_success() {
    t.bad = false
}

// Trace.raw_event emits an event into the trace. name must correspond to one
// of the names in Specs() result for the version that was passed to
// this trace.
export function (mutable t: &Trace).raw_event(typ: tracev2::EventType, data: [byte], args: [uint64]...) {
    t.events = t.events.appending(t.create_event(typ, data, args...))
}

// Trace.disable_timestamps makes the timestamps for all events generated after
// this call zero. Raw events are exempted from this because the caller
// has to pass their own timestamp into those events anyway.
export function (mutable t: &Trace).disable_timestamps() {
    t.valid_timestamps = false
}

// Trace.generation creates a new trace generation.
// This provides more structure than Event to allow for more easily
// creating complex traces that are mostly or completely correct.
export function (mutable t: &Trace).generation(gen: uint64) -> &Generation {
    let g = &Generation {
        trace: t,
        gen: gen,
        strings: ({string: uint64})::new(),
        stacks: ({Stack: uint64})::new(),
        sync_field: Sync { freq: 15625000 },
    }
    t.gens = t.gens.appending(g)
    return g
}

// Trace.generate creates a test file for the trace.
export function (t: &Trace).generate() -> [byte] {
    let mutable buf = bytes::Buffer {}
    let (mutable tw, err) = raw::new_text_writer(&buf, t.ver)
    if err != nil {
        panic(err.error())
    }
    for e in t.events {
        tw.write_event(e)
    }
    for g in t.gens {
        g.write_events_to(tw)
    }
    let mutable expect = "SUCCESS\n" as [byte]
    if t.bad {
        expect = fmt::sprintf("FAILURE %q\n", t.bad_match) as [byte]
    }
    return txtar::format(&txtar::Archive { files: [txtar::File { name: "expect", data: expect }, txtar::File { name: "trace", data: buf.bytes() }] })
}

function (t: &Trace).create_event(ev: tracev2::EventType, data: [byte], args: [uint64]...) -> raw::Event {
    let spec = t.specs[ev]
    if ev != tracev2::EV_STACK {
        {
            let arity = spec.args.length()
            if args.length() != arity {
                panic(fmt::sprintf("expected %d args for %s, got %d", arity, spec.name, args.length()))
            }
        }
    }
    return raw::Event { version: t.ver, ev: ev, args: args, data: data }
}

struct Stack {
    stk: [trace::StackFrame; 32],
    len: integer,
}

export let no_string = ""

export let no_stack: [trace::StackFrame] = []

// Generation represents a single generation in the trace.
export struct Generation {
    trace: &Trace,
    gen: uint64,
    batches: [&Batch],
    strings: {string: uint64},
    stacks: {Stack: uint64},
    sync_field: Sync,
    ignore_string_batch_size_limit: boolean,
    ignore_stack_batch_size_limit: boolean,
}

// Generation.batch starts a new event batch in the trace data.
// This is convenience function for generating correct batches.
export function (mutable g: &Generation).batch(thread: trace::ThreadID, time: Time) -> &Batch {
    let mutable b = &Batch { gen: g, thread: thread }
    b.set_timestamp(time)
    g.batches = g.batches.appending(b)
    return b
}

// Generation.string registers a string with the trace.
// This is a convenience function for easily adding correct
// strings to traces.
export function (mutable g: &Generation).string(s: string) -> uint64 {
    if s.length() == 0 {
        return 0
    }
    {
        let (id, ok) = g.strings[s]
        if ok {
            return id
        }
    }
    let id = (g.strings.length() + 1) as uint64
    g.strings[s] = id
    return id
}

// Generation.stack registers a stack with the trace.
// This is a convenience function for easily adding correct
// stacks to traces.
export function (mutable g: &Generation).stack(stk: [trace::StackFrame]) -> uint64 {
    if stk.length() == 0 {
        return 0
    }
    if stk.length() > 32 {
        panic("stack too big for test")
    }
    let mutable stkc = Stack {}
    stkc.stk[..].copy_from(stk)
    stkc.len = stk.length()
    {
        let (id, ok) = g.stacks[stkc]
        if ok {
            return id
        }
    }
    let id = (g.stacks.length() + 1) as uint64
    g.stacks[stkc] = id
    return id
}

// Generation.sync configures the sync batch for the generation. For go1.25 and later,
// the time value is the timestamp of the EvClockSnapshot event. For earlier
// version, the time value is the timestamp of the batch containing a lone
// EvFrequency event.
export function (mutable g: &Generation).sync(freq: uint64, time: Time, mono: uint64, wall: time::Time) {
    if g.trace.ver < version::GO125 and (mono != 0 or not wall.is_zero()) {
        panic(fmt::sprintf("mono and wall args are not supported in go1.%d traces", g.trace.ver))
    }
    g.sync_field = Sync { freq: freq, time: time, mono: mono, walltime: wall }
}

struct Sync {
    freq: uint64,
    time: Time,
    mono: uint64,
    walltime: time::Time,
}

// Generation.write_events_to emits event batches in the generation to tw.
function (mutable g: &Generation).write_events_to(mutable tw: &raw::TextWriter) {
    if g.trace.ver >= version::GO125 {
        let mutable b = g.new_structural_batch()
        b.set_timestamp(g.sync_field.time - 1)
        b.raw_event(tracev2::EV_SYNC, nil)
        b.raw_event(tracev2::EV_FREQUENCY, nil, g.sync_field.freq)
        let sec = g.sync_field.walltime.unix() as uint64
        let nsec = g.sync_field.walltime.nanosecond() as uint64
        b.event("ClockSnapshot", g.sync_field.mono, sec, nsec)
        b.write_events_to(tw)
    }
    for b in g.batches {
        b.write_events_to(tw)
    }
    if g.trace.ver < version::GO125 {
        let mutable b = g.new_structural_batch()
        b.set_timestamp(g.sync_field.time)
        b.raw_event(tracev2::EV_FREQUENCY, nil, g.sync_field.freq)
        b.write_events_to(tw)
    }
    let mutable b = g.new_structural_batch()
    b.raw_event(tracev2::EV_STACKS, nil)
    for (stk, id) in g.stacks {
        let stk = stk.stk[..<stk.len]
        let mutable args: [uint64] = [id, stk.length() as uint64]
        for f in stk {
            args = args.appending_all([f.pc, g.string(f.func), g.string(f.file), f.line])
        }
        b.raw_event(tracev2::EV_STACK, nil, args...)
        if not g.ignore_stack_batch_size_limit and b.size > tracev2::MAX_BATCH_SIZE / 2 {
            b.write_events_to(tw)
            b = g.new_structural_batch()
        }
    }
    b.write_events_to(tw)
    b = g.new_structural_batch()
    b.raw_event(tracev2::EV_STRINGS, nil)
    for (s, id) in g.strings {
        b.raw_event(tracev2::EV_STRING, s as [byte], id)
        if not g.ignore_string_batch_size_limit and b.size > tracev2::MAX_BATCH_SIZE / 2 {
            b.write_events_to(tw)
            b = g.new_structural_batch()
        }
    }
    b.write_events_to(tw)
    if g.trace.ver >= version::GO126 {
        tw.write_event(raw::Event { version: g.trace.ver, ev: tracev2::EV_END_OF_GENERATION })
    }
}

function (g: &Generation).new_structural_batch() -> &Batch {
    let mutable b = &Batch { gen: g, thread: trace::NO_THREAD }
    b.set_timestamp(g.trace.last_ts + 1)
    return b
}

// Batch represents an event batch.
export struct Batch {
    gen: &Generation,
    thread: trace::ThreadID,
    timestamp: Time,
    size: uint64,
    events: [raw::Event],
}

// Batch.event emits an event into a batch. name must correspond to one
// of the names in Specs() result for the version that was passed to
// this trace. Callers must omit the timestamp delta.
export function (mutable b: &Batch).event(name: string, args: [any]...) {
    let (ev, ok) = b.gen.trace.names[name]
    if not ok {
        panic(fmt::sprintf("invalid or unknown event %s", name))
    }
    let mutable uint_args: [uint64] = nil
    let mutable arg_off = 0
    if b.gen.trace.specs[ev].is_timed_event {
        if b.gen.trace.valid_timestamps {
            uint_args = [1]
            b.gen.trace.last_ts += 1
        } else {
            uint_args = [0]
        }
        arg_off = 1
    }
    let spec = b.gen.trace.specs[ev]
    {
        let arity = spec.args.length() - arg_off
        if args.length() != arity {
            panic(fmt::sprintf("expected %d args for %s, got %d", arity, spec.name, args.length()))
        }
    }
    for (i, arg) in args {
        uint_args = uint_args.appending(b.uint_arg_for(arg, spec.args[i + arg_off]))
    }
    b.raw_event(ev, nil, uint_args...)
}

function (mutable b: &Batch).uint_arg_for(arg: any, arg_spec: string) -> uint64 {
    let components = strings::split_n(arg_spec, "_", 2)
    let mutable typ_str = components[0]
    if components.length() == 2 {
        typ_str = components[1]
    }
    let mutable u: uint64 = 0
    when typ_str is {
        "value" | "mono" | "sec" | "nsec" => {
            u = assert_as<uint64>(arg)
        }
        "stack" => {
            u = b.gen.stack(assert_as<[trace::StackFrame]>(arg))
        }
        "seq" => {
            u = assert_as<Seq>(arg) as uint64
        }
        "pstatus" => {
            u = assert_as<tracev2::ProcStatus>(arg) as uint64
        }
        "gstatus" => {
            u = assert_as<tracev2::GoStatus>(arg) as uint64
        }
        "g" => {
            u = assert_as<trace::GoID>(arg) as uint64
        }
        "m" => {
            u = assert_as<trace::ThreadID>(arg) as uint64
        }
        "p" => {
            u = assert_as<trace::ProcID>(arg) as uint64
        }
        "string" => {
            u = b.gen.string(assert_as<string>(arg))
        }
        "task" => {
            u = assert_as<trace::TaskID>(arg) as uint64
        }
        _ => {
            panic(fmt::sprintf("unsupported arg type %q for spec %q", typ_str, arg_spec))
        }
    }
    return u
}

// Batch.raw_event emits an event into a batch. name must correspond to one
// of the names in Specs() result for the version that was passed to
// this trace.
export function (mutable b: &Batch).raw_event(typ: tracev2::EventType, data: [byte], args: [uint64]...) {
    let ev = b.gen.trace.create_event(typ, data, args...)
    b.size += 1
    let buf: [byte; binary::MAX_VARINT_LEN64] = ([byte; 10])::zero()
    for arg in args {
        b.size += binary::put_uvarint(buf[..], arg) as uint64
    }
    if data.length() != 0 {
        b.size += binary::put_uvarint(buf[..], data.length() as uint64) as uint64
        b.size += data.length() as uint64
    }
    b.events = b.events.appending(ev)
}

// Batch.write_events_to emits events in the batch, including the batch header, to tw.
function (b: &Batch).write_events_to(mutable tw: &raw::TextWriter) {
    tw.write_event(raw::Event { version: b.gen.trace.ver, ev: tracev2::EV_EVENT_BATCH, args: [b.gen.gen, b.thread as uint64, b.timestamp as uint64, b.size] })
    for e in b.events {
        tw.write_event(e)
    }
}

// Batch.set_timestamp sets the timestamp for the batch.
function (mutable b: &Batch).set_timestamp(t: Time) {
    if b.gen.trace.valid_timestamps {
        b.timestamp = t
        b.gen.trace.last_ts = t
    }
}

// Seq represents a sequence counter.
export type Seq = uint64

// Time represents a low-level trace timestamp (which does not necessarily
// correspond to nanoseconds, like trace.Time does).
export type Time = uint64
