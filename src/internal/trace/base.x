// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file contains data types that all implementations of the trace format
// parser need to provide to the rest of the package.

// Translated from go1.27.5 src/internal/trace/base.go
module trace

import fmt
import math
import strings
import internal.trace.tracev2
import internal.trace.version

// TimedEventArgs is an array that is able to hold the arguments for any
// timed event.
type TimedEventArgs = [uint64; tracev2::MAX_TIMED_EVENT_ARGS - 1]

// BaseEvent is the basic unprocessed event. This serves as a common
// fundamental data structure across.
struct BaseEvent {
    typ: tracev2::EventType,
    time: Time,
    args: TimedEventArgs,
}

// BaseEvent.extra returns a slice representing extra available space in args
// that the parser can use to pass data up into Event.
function (e: &BaseEvent).extra(v: version::Version) -> [uint64] {
    when v is {
        version::GO122 => {
            return e.args[tracev2::specs()[e.typ].args.length() - 1..]
        }
    }
    panic(fmt::sprintf("unsupported version: go 1.%d", v))
}

// EvTable contains the per-generation data necessary to
// interpret an individual event.
struct EvTable {
    sync: Sync_inner,
    strings: DataTable<StringID, string>,
    stacks: DataTable<StackID, Stack_inner>,
    pcs: {uint64: Frame},
    extra_strings: [string],
    extra_string_i_ds: {string: ExtraStringID},
    next_extra: ExtraStringID,
    exp_batches: {tracev2::Experiment: [ExperimentalBatch]},
}

// EvTable.add_extra_string adds an extra string to the evTable and returns
// a unique ID for the string in the table.
function (mutable t: &EvTable).add_extra_string(s: string) -> ExtraStringID {
    if s == "" {
        return 0
    }
    if t.extra_string_i_ds == nil {
        t.extra_string_i_ds = ({string: ExtraStringID})::new()
    }
    {
        let (id, ok) = t.extra_string_i_ds[s]
        if ok {
            return id
        }
    }
    t.next_extra += 1
    let id = t.next_extra
    t.extra_strings = t.extra_strings.appending(s)
    t.extra_string_i_ds[s] = id
    return id
}

// EvTable.get_extra_string returns the extra string for the provided ID.
// The ID must have been produced by addExtraString for this evTable.
function (t: &EvTable).get_extra_string(id: ExtraStringID) -> string {
    if id == 0 {
        return ""
    }
    return t.extra_strings[id - 1]
}

// DataTable is a mapping from EIs to Es.
struct DataTable<EI: uint64, E> {
    present: [uint8],
    dense: [E],
    sparse: {EI: E},
}

// DataTable.insert tries to add a mapping from id to s.
// Returns an error if a mapping for id already exists, regardless
// of whether or not s is the same in content. This should be used
// for validation during parsing.
function (mutable d: &DataTable<EI, E>).insert(id: EI, data: E) -> Error {
    if d.sparse == nil {
        d.sparse = ({EI: E})::new()
    }
    {
        let (existing, ok) = d.get(id)
        if ok {
            return fmt::errorf("multiple %Ts with the same ID: id=%d, new=%v, existing=%v", data, id, data, existing)
        }
    }
    d.sparse[id] = data
    return nil
}

// DataTable.append adds a new element to the data table and returns its ID.
function (mutable d: &DataTable<EI, E>).append(data: E) -> EI {
    if d.sparse == nil {
        d.sparse = ({EI: E})::new()
    }
    let id = (d.sparse.length() as EI) + 1
    d.sparse[id] = data
    return id
}

// DataTable.compactify attempts to compact sparse into dense.
// This is intended to be called only once after insertions are done.
function (mutable d: &DataTable<EI, E>).compactify() {
    if d.sparse == nil or d.dense.length() != 0 {
        return
    }
    let mutable max_id = 0 as EI
    let mutable min_id = ~(0 as EI)
    for id in d.sparse.keys() {
        if id > max_id {
            max_id = id
        }
        if id < min_id {
            min_id = id
        }
    }
    if max_id >= math::MAX_INT {
        return
    }
    if (max_id - min_id) as integer > max(d.sparse.length(), 2 * d.sparse.length()) {
        return
    }
    if min_id as integer > d.sparse.length() {
        return
    }
    let size = (max_id as integer) + 1
    d.present = ([uint8])::with_length((size + 7) / 8)
    d.dense = ([E])::with_length(size)
    for (id, data) in d.sparse {
        d.dense[id] = data
        d.present[id / 8] |= (1 as uint8) << (id % 8)
    }
    d.sparse = nil
}

// DataTable.get returns the E for id or false if it doesn't
// exist. This should be used for validation during parsing.
function (d: &DataTable<EI, E>).get(id: EI) -> (E, boolean) {
    if id == 0 {
        return (*(&E::zero()), true)
    }
    if id as uint64 < d.dense.length() as uint64 {
        if d.present[id / 8] & ((1 as uint8) << (id % 8)) != 0 {
            return (d.dense[id], true)
        }
    } else if d.sparse != nil {
        {
            let (data, ok) = d.sparse[id]
            if ok {
                return (data, true)
            }
        }
    }
    return (*(&E::zero()), false)
}

// DataTable.for_each iterates over all ID/value pairs in the data table.
function (d: &DataTable<EI, E>).for_each(yield: (EI, E) -> boolean) -> boolean {
    for (id, value) in d.dense {
        if d.present[id / 8] & ((1 as uint8) << (id % 8)) == 0 {
            continue
        }
        if not yield(id as EI, value) {
            return false
        }
    }
    if d.sparse == nil {
        return true
    }
    for (id, value) in d.sparse {
        if not yield(id, value) {
            return false
        }
    }
    return true
}

// DataTable.must_get returns the E for id or panics if it fails.
// This should only be used if id has already been validated.
function (mutable d: &DataTable<EI, E>).must_get(id: EI) -> E {
    let (data, ok) = d.get(id)
    if not ok {
        panic(fmt::sprintf("expected id %d in %T table", id, data))
    }
    return data
}

// Frequency is nanoseconds per timestamp unit.
type Frequency = float

// Frequency.mul multiplies an unprocessed to produce a time in nanoseconds.
function (f: Frequency).mul(t: Timestamp) -> Time {
    return ((t as float) * (f as float)) as Time
}

// StringID is an index into the string table for a generation.
type StringID = uint64

// ExtraStringID is an index into the extra string table for a generation.
type ExtraStringID = uint64

// StackID is an index into the stack table for a generation.
type StackID = uint64

// CpuSample represents a CPU profiling sample captured by the trace.
struct CpuSample {
    export sched_ctx: SchedCtx,
    time: Time,
    stack: StackID,
}

// CpuSample.as_event produces a complete Event from a cpuSample. It needs
// the evTable from the generation that created it.
// We don't just store it as an Event in generation to minimize
// the amount of pointer data floating around.
function (s: CpuSample).as_event(table: &EvTable) -> Event {
    let mutable e = Event { table: table, ctx: s.sched_ctx, base: BaseEvent { typ: tracev2::EV_CPU_SAMPLE, time: s.time } }
    e.base.args[0] = s.stack as uint64
    return e
}

// Stack_inner represents a task stack sample.
struct Stack_inner {
    pcs: [uint64],
}

export function (s: Stack_inner).string() -> string {
    let mutable sb = strings::Builder {}
    for frame in s.pcs {
        fmt::fprintf(&sb, "\t%#v\n", frame)
    }
    return sb.string()
}

// Frame represents a single stack frame.
struct Frame {
    pc: uint64,
    func_id: StringID,
    file_id: StringID,
    line: uint64,
}
