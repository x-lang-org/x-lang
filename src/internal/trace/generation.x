// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/generation.go
module trace

import bufio
import bytes
import cmp
import encoding.binary
import errors
import fmt
import io
import slices
import strings
import time
import internal.trace.tracev2
import internal.trace.version

// Generation contains all the trace data for a single
// trace generation. It is purely data: it does not
// track any parse state nor does it contain a cursor
// into the generation.
struct Generation {
    gen: uint64,
    batches: {ThreadID: [Batch]},
    batch_ms: [ThreadID],
    cpu_samples: [CpuSample],
    min_ts: Timestamp,
    ev_table: &EvTable,
}

function (self_recv: Generation).add_extra_string(s: string) -> ExtraStringID {
    return self_recv.ev_table.add_extra_string(s)
}

function (self_recv: Generation).get_extra_string(id: ExtraStringID) -> string {
    return self_recv.ev_table.get_extra_string(id)
}

// read_generation buffers and decodes the structural elements of a trace generation
// out of r.
function read_generation(r: &bufio::Reader, ver: version::Version) -> (&Generation, Error) {
    if ver < version::GO126 {
        return (nil, errors::new("internal error: readGeneration called for <1.26 trace"))
    }
    let mutable g = &Generation { ev_table: &EvTable { pcs: ({uint64: Frame})::new() }, batches: ({ThreadID: [Batch]})::new() }
    loop {
        let (mutable b, gen, err) = read_batch(r)
        if err == io::eof {
            if g.batches.length() != 0 {
                return (nil, errors::new("incomplete generation found; trace likely truncated"))
            }
            return (nil, nil)
        }
        if err != nil {
            return (nil, err)
        }
        if g.gen == 0 {
            g.gen = gen
        }
        if b.is_end_of_generation() {
            break
        }
        if gen == 0 {
            return (nil, fmt::errorf("invalid generation number %d", gen))
        }
        if gen != g.gen {
            return (nil, fmt::errorf("broken trace: missing end-of-generation event, or generations are interleaved"))
        }
        if g.min_ts == 0 or b.time < g.min_ts {
            g.min_ts = b.time
        }
        {
            let err = process_batch(g, b, ver)
            if err != nil {
                return (nil, err)
            }
        }
    }
    if g.ev_table.sync.freq == 0 {
        return (nil, fmt::errorf("no frequency event found"))
    }
    if not g.ev_table.sync.has_clock_snapshot {
        return (nil, fmt::errorf("no clock snapshot event found"))
    }
    g.ev_table.stacks.compactify()
    g.ev_table.strings.compactify()
    {
        let err = validate_stack_strings(&g.ev_table.stacks, &g.ev_table.strings, g.ev_table.pcs)
        if err != nil {
            return (nil, err)
        }
    }
    fix_up_cpu_samples(g.cpu_samples, g.ev_table.sync.freq)
    return (g, nil)
}

// SpilledBatch represents a batch that was read out for the next generation,
// while reading the previous one. It's passed on when parsing the next
// generation.
// Used only for trace versions < Go126.
struct SpilledBatch {
    gen: uint64,
    batch: &Batch,
}

function (self_recv: SpilledBatch).is_cpu_samples_batch() -> boolean {
    return self_recv.batch.is_cpu_samples_batch()
}

function (self_recv: SpilledBatch).is_end_of_generation() -> boolean {
    return self_recv.batch.is_end_of_generation()
}

function (self_recv: SpilledBatch).is_stacks_batch() -> boolean {
    return self_recv.batch.is_stacks_batch()
}

function (self_recv: SpilledBatch).is_strings_batch() -> boolean {
    return self_recv.batch.is_strings_batch()
}

function (self_recv: SpilledBatch).is_sync_batch(ver: version::Version) -> boolean {
    return self_recv.batch.is_sync_batch(ver)
}

// read_generation_with_spill buffers and decodes the structural elements of a trace generation
// out of r. spill is the first batch of the new generation (already buffered and
// parsed from reading the last generation). Returns the generation and the first
// batch read of the next generation, if any.
// If gen is non-nil, it is valid and must be processed before handling the returned
// error.
function read_generation_with_spill(r: &bufio::Reader, mutable spill: &SpilledBatch, ver: version::Version) -> (&Generation, &SpilledBatch, Error) {
    if ver >= version::GO126 {
        return (nil, nil, errors::new("internal error: readGenerationWithSpill called for Go 1.26+ trace"))
    }
    let mutable g = &Generation { ev_table: &EvTable { pcs: ({uint64: Frame})::new() }, batches: ({ThreadID: [Batch]})::new() }
    if spill != nil {
        g.gen = spill.gen
        g.min_ts = spill.batch.time
        {
            let err = process_batch(g, *spill.batch, ver)
            if err != nil {
                return (nil, nil, err)
            }
        }
        spill = nil
    }
    let mutable spill_err: Error = nil
    loop {
        let (mutable b, gen, err) = read_batch(r)
        if err == io::eof {
            break
        }
        if err != nil {
            if g.gen != 0 {
                spill_err = err
                break
            }
            return (nil, nil, err)
        }
        if gen == 0 {
            return (nil, nil, fmt::errorf("invalid generation number %d", gen))
        }
        if g.gen == 0 {
            g.gen = gen
        }
        if gen == g.gen + 1 {
            spill = &SpilledBatch { gen: gen, batch: &b }
            break
        }
        if gen != g.gen {
            return (nil, nil, fmt::errorf("generations out of order"))
        }
        if g.min_ts == 0 or b.time < g.min_ts {
            g.min_ts = b.time
        }
        {
            let err = process_batch(g, b, ver)
            if err != nil {
                return (nil, nil, err)
            }
        }
    }
    if g.ev_table.sync.freq == 0 {
        return (nil, nil, fmt::errorf("no frequency event found"))
    }
    if ver >= version::GO125 and not g.ev_table.sync.has_clock_snapshot {
        return (nil, nil, fmt::errorf("no clock snapshot event found"))
    }
    g.ev_table.stacks.compactify()
    g.ev_table.strings.compactify()
    {
        let err = validate_stack_strings(&g.ev_table.stacks, &g.ev_table.strings, g.ev_table.pcs)
        if err != nil {
            return (nil, nil, err)
        }
    }
    fix_up_cpu_samples(g.cpu_samples, g.ev_table.sync.freq)
    return (g, spill, spill_err)
}

// process_batch adds the batch to the generation.
function process_batch(mutable g: &Generation, mutable b: Batch, ver: version::Version) -> Error {
    when {
        b.is_strings_batch() => {
            {
                let err = add_strings(&g.ev_table.strings, b)
                if err != nil {
                    return err
                }
            }
        }
        b.is_stacks_batch() => {
            {
                let err = add_stacks(&g.ev_table.stacks, g.ev_table.pcs, b)
                if err != nil {
                    return err
                }
            }
        }
        b.is_cpu_samples_batch() => {
            let (samples, err) = add_cpu_samples(g.cpu_samples, b)
            if err != nil {
                return err
            }
            g.cpu_samples = samples
        }
        b.is_sync_batch(ver) => {
            {
                let err = set_sync_batch(&g.ev_table.sync, b, ver)
                if err != nil {
                    return err
                }
            }
        }
        b.exp != tracev2::NO_EXPERIMENT => {
            if g.ev_table.exp_batches == nil {
                g.ev_table.exp_batches = ({tracev2::Experiment: [ExperimentalBatch]})::new()
            }
            {
                let err = add_experimental_batch(g.ev_table.exp_batches, b)
                if err != nil {
                    return err
                }
            }
        }
        b.is_end_of_generation() => {
            return errors::new("internal error: unexpectedly processing EndOfGeneration; broken trace?")
        }
        _ => {
            {
                let (_, ok) = g.batches[b.m]
                if not ok {
                    g.batch_ms = g.batch_ms.appending(b.m)
                }
            }
            g.batches[b.m] = g.batches[b.m].appending(b)
        }
    }
    return nil
}

// validate_stack_strings makes sure all the string references in
// the stack table are present in the string table.
function validate_stack_strings(mutable stacks: &DataTable<StackID, Stack_inner>, mutable strings: &DataTable<StringID, string>, frames: {uint64: Frame}) -> Error {
    let mutable err: Error = nil
    stacks.for_each(function(id: StackID, stk: Stack_inner) -> boolean {
        for pc in stk.pcs {
            let (frame, mutable ok) = frames[pc]
            if not ok {
                err = fmt::errorf("found unknown pc %x for stack %d", pc, id)
                return false
            }
            (_, ok) = strings.get(frame.func_id)
            if not ok {
                err = fmt::errorf("found invalid func string ID %d for stack %d", frame.func_id, id)
                return false
            }
            (_, ok) = strings.get(frame.file_id)
            if not ok {
                err = fmt::errorf("found invalid file string ID %d for stack %d", frame.file_id, id)
                return false
            }
        }
        return true
    })
    return err
}

// add_strings takes a batch whose first byte is an EvStrings event
// (indicating that the batch contains only strings) and adds each
// string contained therein to the provided strings map.
function add_strings(mutable string_table: &DataTable<StringID, string>, mutable b: Batch) -> Error {
    if not b.is_strings_batch() {
        return fmt::errorf("internal error: addStrings called on non-string batch")
    }
    let mutable r = bytes::new_reader(b.data)
    let (hdr, err) = r.read_byte()
    if err != nil or hdr as tracev2::EventType != tracev2::EV_STRINGS {
        return fmt::errorf("missing strings batch header")
    }
    let mutable sb = strings::Builder {}
    while r.len() != 0 {
        let (ev, mutable err) = r.read_byte()
        if err != nil {
            return err
        }
        if ev as tracev2::EventType != tracev2::EV_STRING {
            return fmt::errorf("expected string event, got %d", ev)
        }
        let mutable id: uint64 = 0
        (id, err) = binary::read_uvarint(r)
        if err != nil {
            return err
        }
        let mutable len: uint64 = 0
        (len, err) = binary::read_uvarint(r)
        if err != nil {
            return err
        }
        if len > tracev2::MAX_EVENT_TRAILER_DATA_SIZE {
            return fmt::errorf("invalid string size %d, maximum is %d", len, tracev2::MAX_EVENT_TRAILER_DATA_SIZE)
        }
        let mutable n: int64 = 0
        (n, err) = io::copy_n(&sb, r, len as int64)
        if n != len as int64 {
            return fmt::errorf("failed to read full string: read %d but wanted %d", n, len)
        }
        if err != nil {
            return fmt::errorf("copying string data: %w", err)
        }
        let s = sb.string()
        sb.reset()
        {
            let err = string_table.insert(id as StringID, s)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

// add_stacks takes a batch whose first byte is an EvStacks event
// (indicating that the batch contains only stacks) and adds each
// string contained therein to the provided stacks map.
function add_stacks(mutable stack_table: &DataTable<StackID, Stack_inner>, mutable pcs: {uint64: Frame}, mutable b: Batch) -> Error {
    if not b.is_stacks_batch() {
        return fmt::errorf("internal error: addStacks called on non-stacks batch")
    }
    let mutable r = bytes::new_reader(b.data)
    let (hdr, err) = r.read_byte()
    if err != nil or hdr as tracev2::EventType != tracev2::EV_STACKS {
        return fmt::errorf("missing stacks batch header")
    }
    while r.len() != 0 {
        let (ev, mutable err) = r.read_byte()
        if err != nil {
            return err
        }
        if ev as tracev2::EventType != tracev2::EV_STACK {
            return fmt::errorf("expected stack event, got %d", ev)
        }
        let mutable id: uint64 = 0
        (id, err) = binary::read_uvarint(r)
        if err != nil {
            return err
        }
        let mutable n_frames: uint64 = 0
        (n_frames, err) = binary::read_uvarint(r)
        if err != nil {
            return err
        }
        if n_frames > tracev2::MAX_FRAMES_PER_STACK {
            return fmt::errorf("invalid stack size %d, maximum is %d", n_frames, tracev2::MAX_FRAMES_PER_STACK)
        }
        let mutable frames = ([uint64])::with_capacity(n_frames)
        {
            let mutable i = 0 as uint64
            while i < n_frames {
                let (pc, mutable err) = binary::read_uvarint(r)
                if err != nil {
                    return fmt::errorf("reading frame %d's PC for stack %d: %w", i + 1, id, err)
                }
                let mutable func_id: uint64 = 0
                (func_id, err) = binary::read_uvarint(r)
                if err != nil {
                    return fmt::errorf("reading frame %d's funcID for stack %d: %w", i + 1, id, err)
                }
                let mutable file_id: uint64 = 0
                (file_id, err) = binary::read_uvarint(r)
                if err != nil {
                    return fmt::errorf("reading frame %d's fileID for stack %d: %w", i + 1, id, err)
                }
                let mutable line: uint64 = 0
                (line, err) = binary::read_uvarint(r)
                if err != nil {
                    return fmt::errorf("reading frame %d's line for stack %d: %w", i + 1, id, err)
                }
                frames = frames.appending(pc)
                {
                    let (_, ok) = pcs[pc]
                    if not ok {
                        pcs[pc] = Frame { pc: pc, func_id: func_id as StringID, file_id: file_id as StringID, line: line }
                    }
                }
                i += 1
            }
        }
        {
            let err = stack_table.insert(id as StackID, Stack_inner { pcs: frames })
            if err != nil {
                return err
            }
        }
    }
    return nil
}

// add_cpu_samples takes a batch whose first byte is an EvCPUSamples event
// (indicating that the batch contains only CPU samples) and adds each
// sample contained therein to the provided samples list.
function add_cpu_samples(mutable samples: [CpuSample], mutable b: Batch) -> ([CpuSample], Error) {
    if not b.is_cpu_samples_batch() {
        return (nil, fmt::errorf("internal error: addCPUSamples called on non-CPU-sample batch"))
    }
    let mutable r = bytes::new_reader(b.data)
    let (hdr, err) = r.read_byte()
    if err != nil or hdr as tracev2::EventType != tracev2::EV_CPU_SAMPLES {
        return (nil, fmt::errorf("missing CPU samples batch header"))
    }
    while r.len() != 0 {
        let (ev, mutable err) = r.read_byte()
        if err != nil {
            return (nil, err)
        }
        if ev as tracev2::EventType != tracev2::EV_CPU_SAMPLE {
            return (nil, fmt::errorf("expected CPU sample event, got %d", ev))
        }
        let mutable ts: uint64 = 0
        (ts, err) = binary::read_uvarint(r)
        if err != nil {
            return (nil, err)
        }
        let mutable m: uint64 = 0
        (m, err) = binary::read_uvarint(r)
        if err != nil {
            return (nil, err)
        }
        let mid = m as ThreadID
        let mutable p: uint64 = 0
        (p, err) = binary::read_uvarint(r)
        if err != nil {
            return (nil, err)
        }
        let pid = p as ProcID
        let mutable g: uint64 = 0
        (g, err) = binary::read_uvarint(r)
        if err != nil {
            return (nil, err)
        }
        let mutable goid = g as GoID
        if g == 0 {
            goid = NO_GOROUTINE
        }
        let mutable s: uint64 = 0
        (s, err) = binary::read_uvarint(r)
        if err != nil {
            return (nil, err)
        }
        samples = samples.appending(CpuSample { sched_ctx: SchedCtx { m: mid, p: pid, g: goid }, time: ts as Time, stack: s as StackID })
    }
    return (samples, nil)
}

// Sync_inner holds the per-generation sync data.
struct Sync_inner {
    freq: Frequency,
    has_clock_snapshot: boolean,
    snap_time: Timestamp,
    snap_mono: uint64,
    snap_wall: time::Time,
}

function set_sync_batch(mutable s: &Sync_inner, mutable b: Batch, ver: version::Version) -> Error {
    if not b.is_sync_batch(ver) {
        return fmt::errorf("internal error: setSyncBatch called on non-sync batch")
    }
    let mutable r = bytes::new_reader(b.data)
    if ver >= version::GO125 {
        let (hdr, err) = r.read_byte()
        if err != nil or hdr as tracev2::EventType != tracev2::EV_SYNC {
            return fmt::errorf("missing sync batch header")
        }
    }
    let mutable last_ts = b.time
    while r.len() != 0 {
        let (ev, err) = r.read_byte()
        if err != nil {
            return err
        }
        let et = ev as tracev2::EventType
        when {
            et == tracev2::EV_FREQUENCY => {
                if s.freq != 0 {
                    return fmt::errorf("found multiple frequency events")
                }
                let (f, err) = binary::read_uvarint(r)
                if err != nil {
                    return err
                }
                s.freq = (1.0 / ((f as float) / 1e9)) as Frequency
            }
            et == tracev2::EV_CLOCK_SNAPSHOT and ver >= version::GO125 => {
                if s.has_clock_snapshot {
                    return fmt::errorf("found multiple clock snapshot events")
                }
                s.has_clock_snapshot = true
                let (tdiff, mutable err) = binary::read_uvarint(r)
                if err != nil {
                    return err
                }
                last_ts += tdiff as Timestamp
                s.snap_time = last_ts
                let mutable mono: uint64 = 0
                (mono, err) = binary::read_uvarint(r)
                if err != nil {
                    return err
                }
                s.snap_mono = mono
                let mutable sec: uint64 = 0
                (sec, err) = binary::read_uvarint(r)
                if err != nil {
                    return err
                }
                let mutable nsec: uint64 = 0
                (nsec, err) = binary::read_uvarint(r)
                if err != nil {
                    return err
                }
                s.snap_wall = time::unix(sec as int64, nsec as int64)
            }
            _ => {
                return fmt::errorf("expected frequency or clock snapshot event, got %d", ev)
            }
        }
    }
    return nil
}

// add_experimental_batch takes an experimental batch and adds it to the list of experimental
// batches for the experiment its a part of.
function add_experimental_batch(mutable exp_batches: {tracev2::Experiment: [ExperimentalBatch]}, b: Batch) -> Error {
    if b.exp == tracev2::NO_EXPERIMENT {
        return fmt::errorf("internal error: addExperimentalBatch called on non-experimental batch")
    }
    exp_batches[b.exp] = exp_batches[b.exp].appending(ExperimentalBatch { thread: b.m, data: b.data })
    return nil
}

function fix_up_cpu_samples(mutable samples: [CpuSample], freq: Frequency) {
    for i in 0..<samples.length() {
        let mutable s = &samples[i]
        s.time = freq.mul(s.time as Timestamp)
    }
    slices::sort_func(samples, function(a: CpuSample, b: CpuSample) -> integer {
        return cmp::compare(a.time, b.time)
    })
}
