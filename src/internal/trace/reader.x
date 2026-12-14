// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/reader.go
module trace

import bufio
import errors
import fmt
import io
import slices
import strings
import internal.trace.internal.tracev1
import internal.trace.tracev2
import internal.trace.version

// Reader reads a byte stream, validates it, and produces trace events.
// Provided the trace is non-empty the Reader always produces a Sync
// event as the first event, and a Sync event as the last event.
// (There may also be any number of Sync events in the middle, too.)
export struct Reader {
    version: version::Version,
    r: &bufio::Reader,
    last_ts: Time,
    gen: &Generation,
    frontier: [&BatchCursor],
    cpu_samples: [CpuSample],
    order: Ordering,
    syncs: integer,
    read_gen_err: Error,
    done: boolean,
    spill: &SpilledBatch,
    spill_err: Error,
    spill_err_sync: boolean,
    v1_events: &TraceV1Converter,
}

// new_reader creates a new trace reader.
export function new_reader(r: io::Reader) -> (&Reader, Error) {
    let br = bufio::new_reader(r)
    let (v, err) = version::read_header(br)
    if err != nil {
        return (nil, err)
    }
    when v is {
        version::GO111 | version::GO119 | version::GO121 => {
            let (tr, err) = tracev1::parse(br, v)
            if err != nil {
                return (nil, err)
            }
            return (&Reader { v1_events: convert_v1_trace(tr) }, nil)
        }
        version::GO122 | version::GO123 | version::GO125 | version::GO126 => {
            return (&Reader { version: v, r: br, order: Ordering {
                trace_ver: v,
                m_states: ({ThreadID: &MState})::new(),
                p_states: ({ProcID: &PState})::new(),
                g_states: ({GoID: &GState})::new(),
                active_tasks: ({TaskID: TaskState})::new(),
            } }, nil)
        }
        _ => {
            return (nil, fmt::errorf("unknown or unsupported version go 1.%d", v))
        }
    }
}

// Reader.read_event reads a single event from the stream.
// If the stream has been exhausted, it returns an invalid event and io.EOF.
export function (mutable r: &Reader).read_event() -> (Event, Error) {
    let mutable e = Event {}
    let mutable err: Error = nil
    if r.done {
        return (Event {}, io::eof)
    }
    if r.v1_events != nil {
        if r.syncs == 0 {
            let (ev, ok) = r.v1_events.events.peek()
            if ok {
                r.syncs += 1
                return (sync_event(r.v1_events.evt, (ev.ts - 1) as Time, r.syncs), nil)
            }
        }
        let (ev, err) = r.v1_events.next()
        if err == io::eof {
            r.done = true
            r.syncs += 1
            return (sync_event(nil, r.v1_events.last_ts + 1, r.syncs), nil)
        } else if err != nil {
            return (Event {}, err)
        }
        return (ev, nil)
    }
    defer function() {
        if err != nil {
            return
        }
        {
            err = e.validate_table_i_ds()
            if err != nil {
                return
            }
        }
        if e.base.time <= r.last_ts {
            e.base.time = r.last_ts + 1
        }
        r.last_ts = e.base.time
    }()
    {
        let (ev, ok) = r.order.next()
        if ok {
            return (ev, nil)
        }
    }
    if r.frontier.length() == 0 and r.cpu_samples.length() == 0 {
        if r.version < version::GO126 {
            return r.next_gen_with_spill()
        }
        if r.read_gen_err != nil {
            return (Event {}, r.read_gen_err)
        }
        let (gen, err) = read_generation(r.r, r.version)
        if err != nil {
            r.read_gen_err = err
            r.gen = nil
            r.syncs += 1
            return (sync_event(nil, r.last_ts, r.syncs), nil)
        }
        return r.install_gen(gen)
    }
    let try_advance = function(i: integer) -> (boolean, Error) {
        let mutable bc = r.frontier[i]
        {
            let (ok, err) = r.order.advance(&bc.ev, r.gen.ev_table, bc.m, r.gen.gen)
            if not ok or err != nil {
                return (ok, err)
            }
        }
        let (ok, err) = bc.next_event(r.gen.batches[bc.m], r.gen.ev_table.sync.freq)
        if err != nil {
            return (false, err)
        }
        if ok {
            heap_update(r.frontier, i)
        } else {
            r.frontier = heap_remove(r.frontier, i)
        }
        return (true, nil)
    }
    if r.cpu_samples.length() != 0 {
        if r.frontier.length() == 0 or r.cpu_samples[0].time < r.frontier[0].ev.time {
            let e = r.cpu_samples[0].as_event(r.gen.ev_table)
            r.cpu_samples = r.cpu_samples[1..]
            return (e, nil)
        }
    }
    if r.frontier.length() == 0 {
        return (Event {}, fmt::errorf("broken trace: frontier is empty:\n[gen=%d]\n\n%s\n%s\n", r.gen.gen, dump_frontier(r.frontier), dump_ordering(&r.order)))
    }
    {
        let (mutable ok, mutable err) = try_advance(0)
        if err != nil {
            return (Event {}, err)
        } else if not ok {
            slices::sort_func(r.frontier, (&BatchCursor)::compare)
            let mutable success = false
            {
                let mutable i = 1
                while i < r.frontier.length() {
                    {
                        (ok, err) = try_advance(i)
                        if err != nil {
                            return (Event {}, err)
                        } else if ok {
                            success = true
                            break
                        }
                    }
                    i += 1
                }
            }
            if not success {
                return (Event {}, fmt::errorf("broken trace: failed to advance: frontier:\n[gen=%d]\n\n%s\n%s\n", r.gen.gen, dump_frontier(r.frontier), dump_ordering(&r.order)))
            }
        }
    }
    let (ev, ok) = r.order.next()
    if not ok {
        panic("invariant violation: advance successful, but queue is empty")
    }
    return (ev, nil)
}

// Reader.next_gen_with_spill reads the generation and calls nextGen while
// also handling any spilled batches.
function (mutable r: &Reader).next_gen_with_spill() -> (Event, Error) {
    if r.version >= version::GO126 {
        return (Event {}, errors::new("internal error: nextGenWithSpill called for Go 1.26+ trace"))
    }
    if r.spill_err != nil {
        if r.spill_err_sync {
            return (Event {}, r.spill_err)
        }
        r.spill_err_sync = true
        r.syncs += 1
        return (sync_event(nil, r.last_ts, r.syncs), nil)
    }
    if r.gen != nil and r.spill == nil {
        r.done = true
        r.syncs += 1
        return (sync_event(nil, r.last_ts, r.syncs), nil)
    }
    let mutable gen: &Generation = nil
    (gen, r.spill, r.spill_err) = read_generation_with_spill(r.r, r.spill, r.version)
    if gen == nil {
        r.gen = nil
        r.spill_err_sync = true
        r.syncs += 1
        return (sync_event(nil, r.last_ts, r.syncs), nil)
    }
    return r.install_gen(gen)
}

// Reader.install_gen installs the new generation into the Reader and returns
// a Sync event for the new generation.
function (mutable r: &Reader).install_gen(gen: &Generation) -> (Event, Error) {
    if gen == nil {
        r.gen = nil
        r.done = true
        r.syncs += 1
        return (sync_event(nil, r.last_ts, r.syncs), nil)
    }
    r.gen = gen
    r.cpu_samples = r.gen.cpu_samples
    for m in r.gen.batch_ms {
        let batches = r.gen.batches[m]
        let mutable bc = &BatchCursor { m: m }
        let (ok, err) = bc.next_event(batches, r.gen.ev_table.sync.freq)
        if err != nil {
            return (Event {}, err)
        }
        if not ok {
            continue
        }
        r.frontier = heap_insert(r.frontier, bc)
    }
    r.syncs += 1
    return (sync_event(r.gen.ev_table, r.gen.ev_table.sync.freq.mul(r.gen.min_ts), r.syncs), nil)
}

function dump_frontier(frontier: [&BatchCursor]) -> string {
    let mutable sb = strings::Builder {}
    for bc in frontier {
        let spec = tracev2::specs()[bc.ev.typ]
        fmt::fprintf(&sb, "M %d [%s time=%d", bc.m, spec.name, bc.ev.time)
        for (i, arg) in spec.args[1..] {
            fmt::fprintf(&sb, " %s=%d", arg, bc.ev.args[i])
        }
        fmt::fprintf(&sb, "]\n")
    }
    return sb.string()
}
