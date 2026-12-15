// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package tracev1 implements a parser for Go execution traces from versions
// 1.11–1.21.
//
// The package started as a copy of Go 1.19's internal/trace, but has been
// optimized to be faster while using less memory and fewer allocations. It has
// been further modified for the specific purpose of converting traces to the
// new 1.22+ format.

// X 0.0.1 — src/internal/trace/internal/tracev1/parser.x
module tracev1

import bytes
import cmp
import encoding.binary
import errors
import fmt
import internal.trace.version
import io
import math
import slices
import sort

// Timestamp represents a count of nanoseconds since the beginning of the trace.
// They can only be meaningfully compared with other timestamps from the same
// trace.
export type Timestamp = int64

// Event describes one event in the trace.
export struct Event {
    export ts: Timestamp,
    export g: uint64,
    export args: [uint64; 4],
    export stk_id: uint32,
    export p: int32,
    export type: EventType,
}

// Frame is a frame in stack traces.
export struct Frame {
    export pc: uint64,
    export fn: uint64,
    export file: uint64,
    export line: integer,
}

// Special P identifiers:
export const FAKE_P = 1000000

export const TIMER_P = 1000001

export const NETPOLL_P = 1000002

export const SYSCALL_P = 1000003

export const GCP = 1000004

export const PROFILE_P = 1000005

// Trace is the result of Parse.
export struct Trace {
    export version: version::Version,
    export events: Events,
    export stacks: {uint32: [uint64]},
    export p_cs: {uint64: Frame},
    export strings: {uint64: string},
    export inline_strings: [string],
}

// BatchOffset records the byte offset of, and number of events in, a batch. A
// batch is a sequence of events emitted by a P. Events within a single batch
// are sorted by time.
struct BatchOffset {
    offset: integer,
    num_events: integer,
}

struct Parser {
    ver: version::Version,
    data: [byte],
    off: integer,
    strings: {uint64: string},
    inline_strings: [string],
    inline_strings_mapping: {string: integer},
    batch_offsets: {int32: [BatchOffset]},
    stacks: {uint32: [uint64]},
    stacks_data: [uint64],
    ticks_per_sec: int64,
    pcs: {uint64: Frame},
    cpu_samples: [Event],
    timer_goids: {uint64: boolean},
    args: [uint64],
    last_ts: Timestamp,
    last_g: uint64,
    last_gs: {int32: uint64},
    last_p: int32,
}

function (mutable p: &Parser).discard(n: uint64) -> boolean {
    if n > math::MAX_INT {
        return false
    }
    {
        let noff = p.off + (n as integer)
        if noff < p.off or noff > p.data.length() {
            return false
        } else {
            p.off = noff
        }
    }
    return true
}

function new_parser(r: io::Reader, ver: version::Version) -> (&Parser, Error) {
    let mutable buf: [byte] = nil
    {
        let (seeker, ok) = try_as<io::Seeker>(r)
        if ok {
            let (cur, mutable err) = seeker.seek(0, io::SEEK_CURRENT)
            if err != nil {
                return (nil, err)
            }
            let (end, _re_0_1) = seeker.seek(0, io::SEEK_END)
            err = _re_0_1
            if err != nil {
                return (nil, err)
            }
            (_, err) = seeker.seek(cur, io::SEEK_START)
            if err != nil {
                return (nil, err)
            }
            buf = ([byte])::with_length(end - cur)
            (_, err) = io::read_full(r, buf)
            if err != nil {
                return (nil, err)
            }
        } else {
            let mutable err: Error = nil
            (buf, err) = io::read_all(r)
            if err != nil {
                return (nil, err)
            }
        }
    }
    return (&Parser { data: buf, ver: ver, timer_goids: ({uint64: boolean})::new() }, nil)
}

// parse parses Go execution traces from versions 1.11–1.21. The provided reader
// will be read to completion and the entire trace will be materialized in
// memory. That is, this function does not allow incremental parsing.
// The reader has to be positioned just after the trace header and vers needs to
// be the version of the trace. This can be achieved by using
// version.ReadHeader.
export function parse(r: io::Reader, vers: version::Version) -> (Trace, Error) {
    let (mutable p, err) = new_parser(r, vers)
    if err != nil {
        return (Trace {}, err)
    }
    return p.parse()
}

// Parser.parse parses, post-processes and verifies the trace.
function (mutable p: &Parser).parse() -> (Trace, Error) {
    defer function() {
        p.data = nil
    }()
    p.strings = ({uint64: string})::new()
    p.batch_offsets = ({int32: [BatchOffset]})::new()
    p.last_gs = ({int32: uint64})::new()
    p.stacks = ({uint32: [uint64]})::new()
    p.pcs = ({uint64: Frame})::new()
    p.inline_strings_mapping = ({string: integer})::new()
    {
        let err = p.collect_batches_and_cpu_samples()
        if err != nil {
            return (Trace {}, err)
        }
    }
    let (mutable events, err) = p.parse_event_batches()
    if err != nil {
        return (Trace {}, err)
    }
    if p.ticks_per_sec == 0 {
        return (Trace {}, errors::new("no EvFrequency event"))
    }
    if events.len() > 0 {
        let min_ts = events.ptr(0).ts
        let freq = 1e9 / (p.ticks_per_sec as float)
        {
            let mutable i = 0
            while i < events.len() {
                let mutable ev = events.ptr(i)
                ev.ts = (((ev.ts - min_ts) as float) * freq) as Timestamp
                if p.timer_goids[ev.g] and ev.type == EV_GO_UNBLOCK {
                    ev.p = TIMER_P
                }
                if ev.type == EV_GO_SYS_EXIT {
                    ev.p = SYSCALL_P
                }
                i += 1
            }
        }
    }
    {
        let err = p.post_process_trace(events)
        if err != nil {
            return (Trace {}, err)
        }
    }
    let res = Trace {
        version: p.ver,
        events: events,
        stacks: p.stacks,
        strings: p.strings,
        inline_strings: p.inline_strings,
        p_cs: p.pcs,
    }
    return (res, nil)
}

// RawEvent is a helper type used during parsing.
struct RawEvent {
    typ: EventType,
    args: [uint64],
    sargs: [string],
    batch_pid: int32,
    batch_offset: integer,
}

struct Proc {
    pid: int32,
    events: [Event],
    buf: [Event],
    done: boolean,
}

const EVENTS_BUCKET_SIZE = 524288

export struct Events {
    n: integer,
    buckets: [&[Event; EVENTS_BUCKET_SIZE]],
    off: integer,
}

// Events.grow grows the slice by one and returns a pointer to the new element, without
// overwriting it.
function (mutable l: &Events).grow() -> &Event {
    let (a, b) = l.index(l.n)
    if a >= l.buckets.length() {
        l.buckets = l.buckets.appending(&([Event; EVENTS_BUCKET_SIZE])::zero())
    }
    let ptr = &l.buckets[a][b]
    l.n += 1
    return ptr
}

// Events.append appends v to the slice and returns a pointer to the new element.
function (mutable l: &Events).append(v: Event) -> &Event {
    let mutable ptr = l.grow()
    *ptr = v
    return ptr
}

export function (mutable l: &Events).ptr(i: integer) -> &Event {
    let (a, b) = l.index(i + l.off)
    return &l.buckets[a][b]
}

function (l: &Events).index(i: integer) -> (integer, integer) {
    return (((i as uint) / EVENTS_BUCKET_SIZE) as integer, ((i as uint) % EVENTS_BUCKET_SIZE) as integer)
}

export function (l: &Events).len() -> integer {
    return l.n - l.off
}

export function (mutable l: &Events).less(i: integer, j: integer) -> boolean {
    return l.ptr(i).ts < l.ptr(j).ts
}

export function (mutable l: &Events).swap(i: integer, j: integer) {
    (*l.ptr(i), *l.ptr(j)) = (*l.ptr(j), *l.ptr(i))
}

export function (mutable l: &Events).pop() -> (&Event, boolean) {
    if l.off == l.n {
        return (nil, false)
    }
    let (a, b) = l.index(l.off)
    let ptr = &l.buckets[a][b]
    l.off += 1
    if b == EVENTS_BUCKET_SIZE - 1 or l.off == l.n {
        l.buckets[a] = nil
    }
    return (ptr, true)
}

export function (mutable l: &Events).peek() -> (&Event, boolean) {
    if l.off == l.n {
        return (nil, false)
    }
    let (a, b) = l.index(l.off)
    return (&l.buckets[a][b], true)
}

export function (mutable l: &Events).all() -> ((&Event) -> boolean) -> unit {
    return function(yield: (&Event) -> boolean) {
        {
            let mutable i = 0
            while i < l.len() {
                let (a, b) = l.index(i + l.off)
                let ptr = &l.buckets[a][b]
                if not yield(ptr) {
                    return
                }
                i += 1
            }
        }
    }
}

// Parser.parse_event_batches reads per-P event batches and merges them into a single, consistent
// stream. The high level idea is as follows. Events within an individual batch
// are in correct order, because they are emitted by a single P. So we need to
// produce a correct interleaving of the batches. To do this we take first
// unmerged event from each batch (frontier). Then choose subset that is "ready"
// to be merged, that is, events for which all dependencies are already merged.
// Then we choose event with the lowest timestamp from the subset, merge it and
// repeat. This approach ensures that we form a consistent stream even if
// timestamps are incorrect (condition observed on some machines).
function (mutable p: &Parser).parse_event_batches() -> (Events, Error) {
    slices::sort_func(p.cpu_samples, function(a: Event, b: Event) -> integer {
        return cmp::compare(a.ts, b.ts)
    })
    let mutable all_procs = ([Proc])::with_capacity(p.batch_offsets.length())
    for pid in p.batch_offsets.keys() {
        all_procs = all_procs.appending(Proc { pid: pid })
    }
    all_procs = all_procs.appending(Proc { pid: PROFILE_P, events: p.cpu_samples })
    let mutable events = Events {}
    let gs = ({uint64: GState})::new()
    let mutable frontier: OrderEventList = nil
    let mutable available_procs = ([&Proc])::with_length(all_procs.length())
    for i in 0..<all_procs.length() {
        available_procs[i] = &all_procs[i]
    }
    loop {
        label 'pid_loop:
        let mutable i = 0
        while i < available_procs.length() {
            let mutable proc = available_procs[i]
            while proc.events.length() == 0 {
                let (evs, err) = p.load_batch(proc.pid, proc.buf[..<0])
                proc.buf = evs[..<0]
                if err == io::eof {
                    proc.done = true
                    (available_procs[i], available_procs[available_procs.length() - 1]) = (available_procs[available_procs.length() - 1], available_procs[i])
                    available_procs = available_procs[..<available_procs.length() - 1]
                    i -= 1
                    i += 1
                    continue 'pid_loop
                } else if err != nil {
                    return (Events {}, err)
                } else {
                    proc.events = evs
                }
            }
            let ev = &proc.events[0]
            let (g, init, _) = state_transition(ev)
            if not transition_ready(g, gs[g], init) {
                i += 1
                continue
            }
            proc.events = proc.events[1..]
            (available_procs[i], available_procs[available_procs.length() - 1]) = (available_procs[available_procs.length() - 1], available_procs[i])
            available_procs = available_procs[..<available_procs.length() - 1]
            frontier.push(OrderEvent { ev: *ev, proc: proc })
            i -= 1
            i += 1
        }
        if frontier.length() == 0 {
            for i in 0..<all_procs.length() {
                if not all_procs[i].done {
                    return (Events {}, fmt::errorf("no consistent ordering of events possible"))
                }
            }
            break
        }
        let mutable f = frontier.pop()
        let (g, init, next) = state_transition(&f.ev)
        when f.ev.type is {
            EV_GO_START_LOCAL => {
                f.ev.type = EV_GO_START
            }
            EV_GO_UNBLOCK_LOCAL => {
                f.ev.type = EV_GO_UNBLOCK
            }
            EV_GO_SYS_EXIT_LOCAL => {
                f.ev.type = EV_GO_SYS_EXIT
            }
        }
        events.append(f.ev)
        {
            let err = transition(gs, g, init, next)
            if err != nil {
                return (Events {}, err)
            }
        }
        available_procs = available_procs.appending(f.proc)
    }
    if not sort::is_sorted(&events) {
        return (Events {}, err_time_order)
    }
    let mutable last_sys_block = ({uint64: Timestamp})::new()
    {
        let mutable i = 0
        while i < events.len() {
            let mutable ev = events.ptr(i)
            when ev.type is {
                EV_GO_SYS_BLOCK | EV_GO_IN_SYSCALL => {
                    last_sys_block[ev.g] = ev.ts
                }
                EV_GO_SYS_EXIT => {
                    let ts = ev.args[2] as Timestamp
                    if ts == 0 {
                        i += 1
                        continue
                    }
                    let block = last_sys_block[ev.g]
                    if block == 0 {
                        return (Events {}, fmt::errorf("stray syscall exit"))
                    }
                    if ts < block {
                        return (Events {}, err_time_order)
                    }
                    ev.ts = ts
                }
            }
            i += 1
        }
    }
    sort::stable(&events)
    return (events, nil)
}

// Parser.collect_batches_and_cpu_samples records the offsets of batches and parses CPU samples.
function (mutable p: &Parser).collect_batches_and_cpu_samples() -> Error {
    let mutable raw = RawEvent {}
    let mutable cur_p: int32 = 0
    {
        let mutable n = 0 as uint64
        loop {
            let err = p.read_raw_event(SKIP_ARGS | SKIP_STRINGS, &raw)
            if err == io::eof {
                break
            }
            if err != nil {
                return err
            }
            if raw.typ == EV_NONE {
                n += 1
                continue
            }
            if raw.typ == EV_BATCH {
                let bo = BatchOffset { offset: raw.batch_offset }
                p.batch_offsets[raw.batch_pid] = p.batch_offsets[raw.batch_pid].appending(bo)
                cur_p = raw.batch_pid
            }
            let mutable batches = p.batch_offsets[cur_p]
            if batches.length() == 0 {
                return fmt::errorf("read event %d with current P of %d, but P has no batches yet", raw.typ, cur_p)
            }
            batches[batches.length() - 1].num_events += 1
            if raw.typ == EV_CPU_SAMPLE {
                let mutable e = Event { type: raw.typ }
                let arg_offset = 1
                let narg = raw.arg_num()
                if raw.args.length() != narg {
                    return fmt::errorf("CPU sample has wrong number of arguments: want %d, got %d", narg, raw.args.length())
                }
                {
                    let mutable i = arg_offset
                    while i < narg {
                        if i == narg - 1 {
                            e.stk_id = raw.args[i] as uint32
                        } else {
                            e.args[i - arg_offset] = raw.args[i]
                        }
                        i += 1
                    }
                }
                e.ts = e.args[0] as Timestamp
                e.p = e.args[1] as int32
                e.g = e.args[2]
                e.args[0] = 0
                p.cpu_samples = p.cpu_samples.appending(e)
            }
            n += 1
        }
    }
    return nil
}

const SKIP_ARGS = 1

const SKIP_STRINGS = 2

function (mutable p: &Parser).read_byte() -> (byte, boolean) {
    if p.off < p.data.length() and p.off >= 0 {
        let b = p.data[p.off]
        p.off += 1
        return (b, true)
    } else {
        return (0, false)
    }
}

function (mutable p: &Parser).read_full(n: integer) -> ([byte], Error) {
    if p.off >= p.data.length() or p.off < 0 or p.off + n > p.data.length() {
        return (nil, io::err_unexpected_eof)
    }
    let buf = p.data[p.off..<p.off + n]
    p.off += n
    return (buf, nil)
}

// Parser.read_raw_event reads a raw event into ev. The slices in ev are only valid until
// the next call to readRawEvent, even when storing to a different location.
function (mutable p: &Parser).read_raw_event(flags: uint, mutable ev: &RawEvent) -> Error {
    // The number of arguments is encoded using two bits and can thus only
    // represent the values 0–3. The value 3 (on the wire) indicates that
    // arguments are prefixed by their byte length, to encode >=3 arguments.
    const INLINE_ARGS = 3
    let (b, ok) = p.read_byte()
    if not ok {
        return io::eof
    }
    let typ = ((b << 2) >> 2) as EventType
    let narg = (b >> 6) + 1
    if typ == EV_NONE or typ >= EV_COUNT or event_descriptions[typ].min_version > p.ver {
        return fmt::errorf("unknown event type %d", typ)
    }
    when typ is {
        EV_STRING => {
            if flags & SKIP_STRINGS != 0 {
                {
                    let (_, err) = p.read_val()
                    if err != nil {
                        return err_malformed_varint
                    }
                }
                let (ln, err) = p.read_val()
                if err != nil {
                    return err
                }
                if not p.discard(ln) {
                    return fmt::errorf("failed to read trace: %w", io::eof)
                }
            } else {
                let (id, mutable err) = p.read_val()
                if err != nil {
                    return err
                }
                if id == 0 {
                    return errors::new("string has invalid id 0")
                }
                if p.strings[id] != "" {
                    return fmt::errorf("string has duplicate id %d", id)
                }
                let mutable ln: uint64 = 0
                (ln, err) = p.read_val()
                if err != nil {
                    return err
                }
                if ln == 0 {
                    return errors::new("string has invalid length 0")
                }
                if ln > 1e6 {
                    return fmt::errorf("string has too large length %d", ln)
                }
                let (buf, _re_1_1) = p.read_full(ln as integer)
                err = _re_1_1
                if err != nil {
                    return fmt::errorf("failed to read trace: %w", err)
                }
                p.strings[id] = buf as string
            }
            ev.typ = EV_NONE
            return nil
        }
        EV_BATCH => {
            {
                let want = 2 as byte
                if narg != want {
                    return fmt::errorf("EvBatch has wrong number of arguments: got %d, want %d", narg, want)
                }
            }
            let off = p.off - 1
            let (pid, mutable err) = p.read_val()
            if err != nil {
                return err
            }
            if pid != math::MAX_UINT64 and pid > math::MAX_INT32 {
                return fmt::errorf("processor ID %d is larger than maximum of %d", pid, math::MAX_UINT as uint64)
            }
            let mutable pid32: int32 = 0
            if pid == math::MAX_UINT64 {
                pid32 = -1
            } else {
                pid32 = pid as int32
            }
            let (v, _re_2_1) = p.read_val()
            err = _re_2_1
            if err != nil {
                return err
            }
            *ev = RawEvent { typ: EV_BATCH, args: p.args[..<0], batch_pid: pid32, batch_offset: off }
            ev.args = ev.args.appending_all([pid, v])
            return nil
        }
        _ => {
            *ev = RawEvent { typ: typ, args: p.args[..<0] }
            if narg <= INLINE_ARGS {
                if flags & SKIP_ARGS == 0 {
                    {
                        let mutable i = 0
                        while i < narg as integer {
                            let (v, err) = p.read_val()
                            if err != nil {
                                return fmt::errorf("failed to read event %d argument: %w", typ, err)
                            }
                            ev.args = ev.args.appending(v)
                            i += 1
                        }
                    }
                } else {
                    {
                        let mutable i = 0
                        while i < narg as integer {
                            {
                                let (_, err) = p.read_val()
                                if err != nil {
                                    return fmt::errorf("failed to read event %d argument: %w", typ, err_malformed_varint)
                                }
                            }
                            i += 1
                        }
                    }
                }
            } else {
                let (v, err) = p.read_val()
                if err != nil {
                    return fmt::errorf("failed to read event %d argument: %w", typ, err)
                }
                {
                    let limit = 2048 as uint64
                    if v > limit {
                        return fmt::errorf("failed to read event %d argument: length-prefixed argument too big: %d bytes, limit is %d", typ, v, limit)
                    }
                }
                if flags & SKIP_ARGS == 0 or typ == EV_CPU_SAMPLE {
                    let (mutable buf, mutable err) = p.read_full(v as integer)
                    if err != nil {
                        return fmt::errorf("failed to read trace: %w", err)
                    }
                    while buf.length() > 0 {
                        let mutable v: uint64 = 0
                        (v, buf, err) = read_val_from(buf)
                        if err != nil {
                            return err
                        }
                        ev.args = ev.args.appending(v)
                    }
                } else {
                    if not p.discard(v) {
                        return fmt::errorf("failed to read trace: %w", io::eof)
                    }
                }
                if typ == EV_USER_LOG {
                    if flags & SKIP_ARGS == 0 {
                        let (s, err) = p.read_str()
                        if err != nil {
                            return err
                        }
                        ev.sargs = ev.sargs.appending(s)
                    } else {
                        let (v, err) = p.read_val()
                        if err != nil {
                            return err
                        }
                        if not p.discard(v) {
                            return io::eof
                        }
                    }
                }
            }
            p.args = ev.args[..<0]
            return nil
        }
    }
}

// Parser.load_batch loads the next batch for pid and appends its contents to events.
function (mutable p: &Parser).load_batch(pid: int32, mutable events: [Event]) -> ([Event], Error) {
    let mutable offsets = p.batch_offsets[pid]
    if offsets.length() == 0 {
        return (nil, io::eof)
    }
    let n = offsets[0].num_events
    let offset = offsets[0].offset
    offsets = offsets[1..]
    p.batch_offsets[pid] = offsets
    p.off = offset
    if events.capacity() < n {
        events = ([Event])::with_capacity(n)
    }
    let mutable got_header = false
    let mutable raw = RawEvent {}
    let mutable ev = Event {}
    loop {
        let mutable err = p.read_raw_event(0, &raw)
        if err == io::eof {
            break
        }
        if err != nil {
            return (nil, err)
        }
        if raw.typ == EV_NONE or raw.typ == EV_CPU_SAMPLE {
            continue
        }
        if raw.typ == EV_BATCH {
            if got_header {
                break
            } else {
                got_header = true
            }
        }
        err = p.parse_event(&raw, &ev)
        if err != nil {
            return (nil, err)
        }
        if ev.type != EV_NONE {
            events = events.appending(ev)
        }
    }
    return (events, nil)
}

function (mutable p: &Parser).read_str() -> (string, Error) {
    let mutable err: Error = nil
    let (sz, _re_3_1) = p.read_val()
    err = _re_3_1
    if err != nil {
        return ("", err)
    }
    if sz == 0 {
        return ("", nil)
    }
    if sz > 1e6 {
        return ("", fmt::errorf("string is too large (len=%d)", sz))
    }
    let (buf, _re_4_1) = p.read_full(sz as integer)
    err = _re_4_1
    if err != nil {
        return ("", fmt::errorf("failed to read trace: %w", err))
    }
    return (buf as string, nil)
}

// Parser.parse_event transforms raw events into events.
// It does analyze and verify per-event-type arguments.
function (mutable p: &Parser).parse_event(mutable raw: &RawEvent, mutable ev: &Event) -> Error {
    let desc = &event_descriptions[raw.typ]
    if desc.name == "" {
        return fmt::errorf("missing description for event type %d", raw.typ)
    }
    let narg = raw.arg_num()
    if raw.args.length() != narg {
        return fmt::errorf("%s has wrong number of arguments: want %d, got %d", desc.name, narg, raw.args.length())
    }
    when raw.typ is {
        EV_BATCH => {
            p.last_gs[p.last_p] = p.last_g
            if raw.args[0] != math::MAX_UINT64 and raw.args[0] > math::MAX_INT32 {
                return fmt::errorf("processor ID %d is larger than maximum of %d", raw.args[0], math::MAX_INT32 as uint64)
            }
            if raw.args[0] == math::MAX_UINT64 {
                p.last_p = -1
            } else {
                p.last_p = raw.args[0] as int32
            }
            p.last_g = p.last_gs[p.last_p]
            p.last_ts = raw.args[1] as Timestamp
        }
        EV_FREQUENCY => {
            p.ticks_per_sec = raw.args[0] as int64
            if p.ticks_per_sec <= 0 {
                return err_time_order
            }
        }
        EV_TIMER_GOROUTINE => {
            p.timer_goids[raw.args[0]] = true
        }
        EV_STACK => {
            if raw.args.length() < 2 {
                return fmt::errorf("EvStack has wrong number of arguments: want at least 2, got %d", raw.args.length())
            }
            let size = raw.args[1]
            if size > 1000 {
                return fmt::errorf("EvStack has bad number of frames: %d", size)
            }
            let want = 2 + 4 * size
            if raw.args.length() as uint64 != want {
                return fmt::errorf("EvStack has wrong number of arguments: want %d, got %d", want, raw.args.length())
            }
            let id = raw.args[0] as uint32
            if id != 0 and size > 0 {
                let mutable stk = p.allocate_stack(size)
                {
                    let mutable i = 0
                    while i < size as integer {
                        let pc = raw.args[2 + i * 4 + 0]
                        let fn = raw.args[2 + i * 4 + 1]
                        let file = raw.args[2 + i * 4 + 2]
                        let line = raw.args[2 + i * 4 + 3]
                        stk[i] = pc
                        {
                            let (_, ok) = p.pcs[pc]
                            if not ok {
                                p.pcs[pc] = Frame { pc: pc, fn: fn, file: file, line: line as integer }
                            }
                        }
                        i += 1
                    }
                }
                p.stacks[id] = stk
            }
        }
        EV_CPU_SAMPLE => {
        }
        _ => {
            *ev = Event { type: raw.typ, p: p.last_p, g: p.last_g }
            let mutable arg_offset: integer = 0
            ev.ts = p.last_ts + (raw.args[0] as Timestamp)
            arg_offset = 1
            p.last_ts = ev.ts
            {
                let mutable i = arg_offset
                while i < narg {
                    if i == narg - 1 and desc.stack {
                        ev.stk_id = raw.args[i] as uint32
                    } else {
                        ev.args[i - arg_offset] = raw.args[i]
                    }
                    i += 1
                }
            }
            when raw.typ is {
                EV_GO_START | EV_GO_START_LOCAL | EV_GO_START_LABEL => {
                    p.last_g = ev.args[0]
                    ev.g = p.last_g
                }
                EV_GO_END | EV_GO_STOP | EV_GO_SCHED | EV_GO_PREEMPT | EV_GO_SLEEP | EV_GO_BLOCK | EV_GO_BLOCK_SEND | EV_GO_BLOCK_RECV | EV_GO_BLOCK_SELECT | EV_GO_BLOCK_SYNC | EV_GO_BLOCK_COND | EV_GO_BLOCK_NET | EV_GO_SYS_BLOCK | EV_GO_BLOCK_GC => {
                    p.last_g = 0
                }
                EV_GO_SYS_EXIT | EV_GO_WAITING | EV_GO_IN_SYSCALL => {
                    ev.g = ev.args[0]
                }
                EV_USER_TASK_CREATE => {
                }
                EV_USER_REGION => {
                }
                EV_USER_LOG => {
                    {
                        let (id, ok) = p.inline_strings_mapping[raw.sargs[0]]
                        if ok {
                            ev.args[3] = id as uint64
                        } else {
                            let id = p.inline_strings.length()
                            p.inline_strings_mapping[raw.sargs[0]] = id
                            p.inline_strings = p.inline_strings.appending(raw.sargs[0])
                            ev.args[3] = id as uint64
                        }
                    }
                }
            }
            return nil
        }
    }
    ev.type = EV_NONE
    return nil
}

// err_time_order is returned by Parse when the trace contains
// time stamps that do not respect actual event ordering.
export let err_time_order = errors::new("time stamps out of order")

// Parser.post_process_trace does inter-event verification and information restoration.
// The resulting trace is guaranteed to be consistent
// (for example, a P does not run two Gs at the same time, or a G is indeed
// blocked before an unblock event).
function (p: &Parser).post_process_trace(mutable events: Events) -> Error {
    const G_DEAD = 0
    const G_RUNNABLE = 1
    const G_RUNNING = 2
    const G_WAITING = 3
    struct Gdesc {
        state: integer,
        ev: &Event,
        ev_start: &Event,
        ev_create: &Event,
        ev_mark_assist: &Event,
    }
    struct Pdesc {
        running: boolean,
        g: uint64,
        ev_sweep: &Event,
    }
    let mutable gs = ({uint64: Gdesc})::new()
    let mutable ps = ({int32: Pdesc})::new()
    let mutable tasks = ({uint64: &Event})::new()
    let mutable active_regions = ({uint64: [&Event]})::new()
    gs[0] = Gdesc { state: G_RUNNING }
    let mutable ev_gc: &Event = nil
    let mutable ev_stw: &Event = nil
    let check_running = function(p: Pdesc, g: Gdesc, ev: &Event, allow_g0: boolean) -> Error {
        let name = event_descriptions[ev.type].name
        if g.state != G_RUNNING {
            return fmt::errorf("g %d is not running while %s (time %d)", ev.g, name, ev.ts)
        }
        if p.g != ev.g {
            return fmt::errorf("p %d is not running g %d while %s (time %d)", ev.p, ev.g, name, ev.ts)
        }
        if not allow_g0 and ev.g == 0 {
            return fmt::errorf("g 0 did %s (time %d)", name, ev.ts)
        }
        return nil
    }
    {
        let mutable ev_idx = 0
        while ev_idx < events.len() {
            let mutable ev = events.ptr(ev_idx)
            when ev.type is {
                EV_PROC_START => {
                    let mutable p = ps[ev.p]
                    if p.running {
                        return fmt::errorf("p %d is running before start (time %d)", ev.p, ev.ts)
                    }
                    p.running = true
                    ps[ev.p] = p
                }
                EV_PROC_STOP => {
                    let mutable p = ps[ev.p]
                    if not p.running {
                        return fmt::errorf("p %d is not running before stop (time %d)", ev.p, ev.ts)
                    }
                    if p.g != 0 {
                        return fmt::errorf("p %d is running a goroutine %d during stop (time %d)", ev.p, p.g, ev.ts)
                    }
                    p.running = false
                    ps[ev.p] = p
                }
                EV_GC_START => {
                    if ev_gc != nil {
                        return fmt::errorf("previous GC is not ended before a new one (time %d)", ev.ts)
                    }
                    ev_gc = ev
                    ev.p = GCP
                }
                EV_GC_DONE => {
                    if ev_gc == nil {
                        return fmt::errorf("bogus GC end (time %d)", ev.ts)
                    }
                    ev_gc = nil
                }
                EV_STW_START => {
                    let mutable evp = &ev_stw
                    if *evp != nil {
                        return fmt::errorf("previous STW is not ended before a new one (time %d)", ev.ts)
                    }
                    *evp = ev
                }
                EV_STW_DONE => {
                    let mutable evp = &ev_stw
                    if *evp == nil {
                        return fmt::errorf("bogus STW end (time %d)", ev.ts)
                    }
                    *evp = nil
                }
                EV_GC_SWEEP_START => {
                    let mutable p = ps[ev.p]
                    if p.ev_sweep != nil {
                        return fmt::errorf("previous sweeping is not ended before a new one (time %d)", ev.ts)
                    }
                    p.ev_sweep = ev
                    ps[ev.p] = p
                }
                EV_GC_MARK_ASSIST_START => {
                    let mutable g = gs[ev.g]
                    if g.ev_mark_assist != nil {
                        return fmt::errorf("previous mark assist is not ended before a new one (time %d)", ev.ts)
                    }
                    g.ev_mark_assist = ev
                    gs[ev.g] = g
                }
                EV_GC_MARK_ASSIST_DONE => {
                    let mutable g = gs[ev.g]
                    if g.ev_mark_assist != nil {
                        g.ev_mark_assist = nil
                    }
                    gs[ev.g] = g
                }
                EV_GC_SWEEP_DONE => {
                    let mutable p = ps[ev.p]
                    if p.ev_sweep == nil {
                        return fmt::errorf("bogus sweeping end (time %d)", ev.ts)
                    }
                    p.ev_sweep = nil
                    ps[ev.p] = p
                }
                EV_GO_WAITING => {
                    let mutable g = gs[ev.g]
                    if g.state != G_RUNNABLE {
                        return fmt::errorf("g %d is not runnable before EvGoWaiting (time %d)", ev.g, ev.ts)
                    }
                    g.state = G_WAITING
                    g.ev = ev
                    gs[ev.g] = g
                }
                EV_GO_IN_SYSCALL => {
                    let mutable g = gs[ev.g]
                    if g.state != G_RUNNABLE {
                        return fmt::errorf("g %d is not runnable before EvGoInSyscall (time %d)", ev.g, ev.ts)
                    }
                    g.state = G_WAITING
                    g.ev = ev
                    gs[ev.g] = g
                }
                EV_GO_CREATE => {
                    let g = gs[ev.g]
                    let p = ps[ev.p]
                    {
                        let err = check_running(p, g, ev, true)
                        if err != nil {
                            return err
                        }
                    }
                    {
                        let (_, ok) = gs[ev.args[0]]
                        if ok {
                            return fmt::errorf("g %d already exists (time %d)", ev.args[0], ev.ts)
                        }
                    }
                    gs[ev.args[0]] = Gdesc { state: G_RUNNABLE, ev: ev, ev_create: ev }
                }
                EV_GO_START | EV_GO_START_LABEL => {
                    let mutable g = gs[ev.g]
                    let mutable p = ps[ev.p]
                    if g.state != G_RUNNABLE {
                        return fmt::errorf("g %d is not runnable before start (time %d)", ev.g, ev.ts)
                    }
                    if p.g != 0 {
                        return fmt::errorf("p %d is already running g %d while start g %d (time %d)", ev.p, p.g, ev.g, ev.ts)
                    }
                    g.state = G_RUNNING
                    g.ev_start = ev
                    p.g = ev.g
                    if g.ev_create != nil {
                        ev.stk_id = g.ev_create.args[1] as uint32
                        g.ev_create = nil
                    }
                    if g.ev != nil {
                        g.ev = nil
                    }
                    gs[ev.g] = g
                    ps[ev.p] = p
                }
                EV_GO_END | EV_GO_STOP => {
                    let mutable g = gs[ev.g]
                    let mutable p = ps[ev.p]
                    {
                        let err = check_running(p, g, ev, false)
                        if err != nil {
                            return err
                        }
                    }
                    g.ev_start = nil
                    g.state = G_DEAD
                    p.g = 0
                    if ev.type == EV_GO_END {
                        active_regions.remove(ev.g)
                    }
                    gs[ev.g] = g
                    ps[ev.p] = p
                }
                EV_GO_SCHED | EV_GO_PREEMPT => {
                    let mutable g = gs[ev.g]
                    let mutable p = ps[ev.p]
                    {
                        let err = check_running(p, g, ev, false)
                        if err != nil {
                            return err
                        }
                    }
                    g.state = G_RUNNABLE
                    g.ev_start = nil
                    p.g = 0
                    g.ev = ev
                    gs[ev.g] = g
                    ps[ev.p] = p
                }
                EV_GO_UNBLOCK => {
                    let g = gs[ev.g]
                    let p = ps[ev.p]
                    if g.state != G_RUNNING {
                        return fmt::errorf("g %d is not running while unpark (time %d)", ev.g, ev.ts)
                    }
                    if ev.p != TIMER_P and p.g != ev.g {
                        return fmt::errorf("p %d is not running g %d while unpark (time %d)", ev.p, ev.g, ev.ts)
                    }
                    let mutable g1 = gs[ev.args[0]]
                    if g1.state != G_WAITING {
                        return fmt::errorf("g %d is not waiting before unpark (time %d)", ev.args[0], ev.ts)
                    }
                    if g1.ev != nil and g1.ev.type == EV_GO_BLOCK_NET {
                        ev.p = NETPOLL_P
                    }
                    g1.state = G_RUNNABLE
                    g1.ev = ev
                    gs[ev.args[0]] = g1
                }
                EV_GO_SYS_CALL => {
                    let mutable g = gs[ev.g]
                    let p = ps[ev.p]
                    {
                        let err = check_running(p, g, ev, false)
                        if err != nil {
                            return err
                        }
                    }
                    g.ev = ev
                    gs[ev.g] = g
                }
                EV_GO_SYS_BLOCK => {
                    let mutable g = gs[ev.g]
                    let mutable p = ps[ev.p]
                    {
                        let err = check_running(p, g, ev, false)
                        if err != nil {
                            return err
                        }
                    }
                    g.state = G_WAITING
                    g.ev_start = nil
                    p.g = 0
                    gs[ev.g] = g
                    ps[ev.p] = p
                }
                EV_GO_SYS_EXIT => {
                    let mutable g = gs[ev.g]
                    if g.state != G_WAITING {
                        return fmt::errorf("g %d is not waiting during syscall exit (time %d)", ev.g, ev.ts)
                    }
                    g.state = G_RUNNABLE
                    g.ev = ev
                    gs[ev.g] = g
                }
                EV_GO_SLEEP | EV_GO_BLOCK | EV_GO_BLOCK_SEND | EV_GO_BLOCK_RECV | EV_GO_BLOCK_SELECT | EV_GO_BLOCK_SYNC | EV_GO_BLOCK_COND | EV_GO_BLOCK_NET | EV_GO_BLOCK_GC => {
                    let mutable g = gs[ev.g]
                    let mutable p = ps[ev.p]
                    {
                        let err = check_running(p, g, ev, false)
                        if err != nil {
                            return err
                        }
                    }
                    g.state = G_WAITING
                    g.ev = ev
                    g.ev_start = nil
                    p.g = 0
                    gs[ev.g] = g
                    ps[ev.p] = p
                }
                EV_USER_TASK_CREATE => {
                    let taskid = ev.args[0]
                    {
                        let (prev_ev, ok) = tasks[taskid]
                        if ok {
                            return fmt::errorf("task id conflicts (id:%d), %q vs %q", taskid, ev, prev_ev)
                        }
                    }
                    tasks[ev.args[0]] = ev
                }
                EV_USER_TASK_END => {
                    let taskid = ev.args[0]
                    tasks.remove(taskid)
                }
                EV_USER_REGION => {
                    let mode = ev.args[1]
                    let regions = active_regions[ev.g]
                    if mode == 0 {
                        active_regions[ev.g] = regions.appending(ev)
                    } else if mode == 1 {
                        let n = regions.length()
                        if n > 0 {
                            let s = regions[n - 1]
                            if s.args[0] != ev.args[0] or s.args[2] != ev.args[2] {
                                return fmt::errorf("misuse of region in goroutine %d: span end %q when the inner-most active span start event is %q", ev.g, ev, s)
                            }
                            if n > 1 {
                                active_regions[ev.g] = regions[..<n - 1]
                            } else {
                                active_regions.remove(ev.g)
                            }
                        }
                    } else {
                        return fmt::errorf("invalid user region mode: %q", ev)
                    }
                }
            }
            if ev.stk_id != 0 and p.stacks[ev.stk_id].length() == 0 {
                ev.stk_id = 0
            }
            ev_idx += 1
        }
    }
    return nil
}

let err_malformed_varint = errors::new("malformatted base-128 varint")

// Parser.read_val reads unsigned base-128 value from r.
function (mutable p: &Parser).read_val() -> (uint64, Error) {
    let (v, n) = binary::uvarint(p.data[p.off..])
    if n <= 0 {
        return (0, err_malformed_varint)
    }
    p.off += n
    return (v, nil)
}

function read_val_from(buf: [byte]) -> (uint64, [byte], Error) {
    let mutable v: uint64 = 0
    let (_re_5_0, n) = binary::uvarint(buf)
    v = _re_5_0
    if n <= 0 {
        return (0, nil, err_malformed_varint)
    }
    return (v, buf[n..], nil)
}

export function (ev: &Event).string() -> string {
    let desc = &event_descriptions[ev.type]
    let mutable w = &bytes::Buffer {}
    fmt::fprintf(w, "%d %s p=%d g=%d stk=%d", ev.ts, desc.name, ev.p, ev.g, ev.stk_id)
    for (i, a) in desc.args {
        fmt::fprintf(w, " %s=%d", a, ev.args[i])
    }
    return w.string()
}

// RawEvent.arg_num returns total number of args for the event accounting for timestamps,
// sequence numbers and differences between trace format versions.
function (raw: &RawEvent).arg_num() -> integer {
    let desc = &event_descriptions[raw.typ]
    if raw.typ == EV_STACK {
        return raw.args.length()
    }
    let mutable narg = desc.args.length()
    if desc.stack {
        narg += 1
    }
    when raw.typ is {
        EV_BATCH | EV_FREQUENCY | EV_TIMER_GOROUTINE => {
            return narg
        }
    }
    narg += 1
    return narg
}

export type EventType = uint8

export const EV_NONE: EventType = 0

export const EV_BATCH: EventType = 1

export const EV_FREQUENCY: EventType = 2

export const EV_STACK: EventType = 3

export const EV_GOMAXPROCS: EventType = 4

export const EV_PROC_START: EventType = 5

export const EV_PROC_STOP: EventType = 6

export const EV_GC_START: EventType = 7

export const EV_GC_DONE: EventType = 8

export const EV_STW_START: EventType = 9

export const EV_STW_DONE: EventType = 10

export const EV_GC_SWEEP_START: EventType = 11

export const EV_GC_SWEEP_DONE: EventType = 12

export const EV_GO_CREATE: EventType = 13

export const EV_GO_START: EventType = 14

export const EV_GO_END: EventType = 15

export const EV_GO_STOP: EventType = 16

export const EV_GO_SCHED: EventType = 17

export const EV_GO_PREEMPT: EventType = 18

export const EV_GO_SLEEP: EventType = 19

export const EV_GO_BLOCK: EventType = 20

export const EV_GO_UNBLOCK: EventType = 21

export const EV_GO_BLOCK_SEND: EventType = 22

export const EV_GO_BLOCK_RECV: EventType = 23

export const EV_GO_BLOCK_SELECT: EventType = 24

export const EV_GO_BLOCK_SYNC: EventType = 25

export const EV_GO_BLOCK_COND: EventType = 26

export const EV_GO_BLOCK_NET: EventType = 27

export const EV_GO_SYS_CALL: EventType = 28

export const EV_GO_SYS_EXIT: EventType = 29

export const EV_GO_SYS_BLOCK: EventType = 30

export const EV_GO_WAITING: EventType = 31

export const EV_GO_IN_SYSCALL: EventType = 32

export const EV_HEAP_ALLOC: EventType = 33

export const EV_HEAP_GOAL: EventType = 34

export const EV_TIMER_GOROUTINE: EventType = 35

export const EV_FUTILE_WAKEUP: EventType = 36

export const EV_STRING: EventType = 37

export const EV_GO_START_LOCAL: EventType = 38

export const EV_GO_UNBLOCK_LOCAL: EventType = 39

export const EV_GO_SYS_EXIT_LOCAL: EventType = 40

export const EV_GO_START_LABEL: EventType = 41

export const EV_GO_BLOCK_GC: EventType = 42

export const EV_GC_MARK_ASSIST_START: EventType = 43

export const EV_GC_MARK_ASSIST_DONE: EventType = 44

export const EV_USER_TASK_CREATE: EventType = 45

export const EV_USER_TASK_END: EventType = 46

export const EV_USER_REGION: EventType = 47

export const EV_USER_LOG: EventType = 48

export const EV_CPU_SAMPLE: EventType = 49

export const EV_COUNT: EventType = 50

export let mutable event_descriptions = ([struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] }; 256]) { struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "None",
    min_version: 5,
    stack: false,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "Batch",
    min_version: 5,
    stack: false,
    args: ["p", "ticks"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "Frequency",
    min_version: 5,
    stack: false,
    args: ["freq"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "Stack",
    min_version: 5,
    stack: false,
    args: ["id", "siz"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "Gomaxprocs",
    min_version: 5,
    stack: true,
    args: ["procs"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "ProcStart",
    min_version: 5,
    stack: false,
    args: ["thread"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "ProcStop",
    min_version: 5,
    stack: false,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GCStart",
    min_version: 5,
    stack: true,
    args: ["seq"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GCDone",
    min_version: 5,
    stack: false,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GCSTWStart",
    min_version: 5,
    stack: false,
    args: ["kindid"],
    s_args: ["kind"],
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GCSTWDone",
    min_version: 5,
    stack: false,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GCSweepStart",
    min_version: 5,
    stack: true,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GCSweepDone",
    min_version: 5,
    stack: false,
    args: ["swept", "reclaimed"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoCreate",
    min_version: 5,
    stack: true,
    args: ["g", "stack"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoStart",
    min_version: 5,
    stack: false,
    args: ["g", "seq"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoEnd",
    min_version: 5,
    stack: false,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoStop",
    min_version: 5,
    stack: true,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoSched",
    min_version: 5,
    stack: true,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoPreempt",
    min_version: 5,
    stack: true,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoSleep",
    min_version: 5,
    stack: true,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoBlock",
    min_version: 5,
    stack: true,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoUnblock",
    min_version: 5,
    stack: true,
    args: ["g", "seq"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoBlockSend",
    min_version: 5,
    stack: true,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoBlockRecv",
    min_version: 5,
    stack: true,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoBlockSelect",
    min_version: 5,
    stack: true,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoBlockSync",
    min_version: 5,
    stack: true,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoBlockCond",
    min_version: 5,
    stack: true,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoBlockNet",
    min_version: 5,
    stack: true,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoSysCall",
    min_version: 5,
    stack: true,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoSysExit",
    min_version: 5,
    stack: false,
    args: ["g", "seq", "ts"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoSysBlock",
    min_version: 5,
    stack: false,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoWaiting",
    min_version: 5,
    stack: false,
    args: ["g"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoInSyscall",
    min_version: 5,
    stack: false,
    args: ["g"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "HeapAlloc",
    min_version: 5,
    stack: false,
    args: ["mem"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "HeapGoal",
    min_version: 5,
    stack: false,
    args: ["mem"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "TimerGoroutine",
    min_version: 5,
    stack: false,
    args: ["g"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "FutileWakeup",
    min_version: 5,
    stack: false,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "String",
    min_version: 7,
    stack: false,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoStartLocal",
    min_version: 7,
    stack: false,
    args: ["g"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoUnblockLocal",
    min_version: 7,
    stack: true,
    args: ["g"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoSysExitLocal",
    min_version: 7,
    stack: false,
    args: ["g", "ts"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoStartLabel",
    min_version: 8,
    stack: false,
    args: ["g", "seq", "labelid"],
    s_args: ["label"],
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GoBlockGC",
    min_version: 8,
    stack: true,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GCMarkAssistStart",
    min_version: 9,
    stack: true,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "GCMarkAssistDone",
    min_version: 9,
    stack: false,
    args: ([string])::with_length(0),
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "UserTaskCreate",
    min_version: 11,
    stack: true,
    args: ["taskid", "pid", "typeid"],
    s_args: ["name"],
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "UserTaskEnd",
    min_version: 11,
    stack: true,
    args: ["taskid"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "UserRegion",
    min_version: 11,
    stack: true,
    args: ["taskid", "mode", "typeid"],
    s_args: ["name"],
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "UserLog",
    min_version: 11,
    stack: true,
    args: ["id", "keyid"],
    s_args: ["category", "message"],
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {
    name: "CPUSample",
    min_version: 19,
    stack: true,
    args: ["ts", "p", "g"],
    s_args: nil,
}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {}, struct { export name: string, min_version: version::Version, export stack: boolean, export args: [string], export s_args: [string] } {} }

// gcassert:inline
function (mutable p: &Parser).allocate_stack(size: uint64) -> [uint64] {
    if size == 0 {
        return nil
    }
    let mutable out = p.stacks_data
    if out.length() as uint64 < size {
        out = ([uint64])::with_length(1024 * 128)
    }
    p.stacks_data = out[size..]
    return out[..<size].clip()
}

export function (tr: &Trace).stw_reason(kind_id: uint64) -> STWReason {
    if tr.version < 21 {
        if kind_id == 0 or kind_id == 1 {
            return (kind_id + 1) as STWReason
        } else {
            return STW_UNKNOWN
        }
    } else if tr.version == 21 {
        if kind_id < NUM_STW_REASONS {
            return kind_id as STWReason
        } else {
            return STW_UNKNOWN
        }
    } else {
        return STW_UNKNOWN
    }
}

export type STWReason = integer

export const STW_UNKNOWN: STWReason = 0

export const STWGC_MARK_TERMINATION: STWReason = 1

export const STWGC_SWEEP_TERMINATION: STWReason = 2

export const STW_WRITE_HEAP_DUMP: STWReason = 3

export const STW_GOROUTINE_PROFILE: STWReason = 4

export const STW_GOROUTINE_PROFILE_CLEANUP: STWReason = 5

export const STW_ALL_GOROUTINES_STACK_TRACE: STWReason = 6

export const STW_READ_MEM_STATS: STWReason = 7

export const STW_ALL_THREADS_SYSCALL: STWReason = 8

export const STWGOMAXPROCS: STWReason = 9

export const STW_START_TRACE: STWReason = 10

export const STW_STOP_TRACE: STWReason = 11

export const STW_COUNT_PAGES_IN_USE: STWReason = 12

export const STW_READ_METRICS_SLOW: STWReason = 13

export const STW_READ_MEM_STATS_SLOW: STWReason = 14

export const STW_PAGE_CACHE_PAGES_LEAKED: STWReason = 15

export const STW_RESET_DEBUG_LOG: STWReason = 16

export const NUM_STW_REASONS = 17
