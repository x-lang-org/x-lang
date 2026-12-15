// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/pprof/proto.x
module pprof

import bytes
import compress.gzip
import fmt
import internal.abi
import io
import runtime
import strconv
import strings
import time
import unsafe

//x:linkname lost_profile_event runtime/pprof.lostProfileEvent
// lost_profile_event is the function to which lost profiling
// events are attributed.
// (The name shows up in the pprof graphs.)
function lost_profile_event() {
    lost_profile_event()
}

// A profileBuilder writes a profile incrementally from a
// stream of profile samples delivered by the runtime.
struct ProfileBuilder {
    start: time::Time,
    end: time::Time,
    have_period: boolean,
    period: int64,
    m: ProfMap,
    w: io::Writer,
    zw: &gzip::Writer,
    pb: Protobuf,
    strings: [string],
    string_map: {string: integer},
    locs: {uintptr: LocInfo},
    funcs: {string: integer},
    mem: [MemMap],
    deck: PcDeck,
}

struct MemMap {
    start: uintptr,
    end: uintptr,
    offset: uint64,
    file: string,
    build_id: string,
    funcs: SymbolizeFlag,
    fake: boolean,
}

// SymbolizeFlag keeps track of symbolization result.
// 0                  : no symbol lookup was performed
// 1<<0 (lookupTried) : symbol lookup was performed
// 1<<1 (lookupFailed): symbol lookup was performed but failed
type SymbolizeFlag = uint8

const LOOKUP_TRIED: SymbolizeFlag = 1

const LOOKUP_FAILED: SymbolizeFlag = 2

// message Profile
const TAG_PROFILE_SAMPLE_TYPE = 1

const TAG_PROFILE_SAMPLE = 2

const TAG_PROFILE_MAPPING = 3

const TAG_PROFILE_LOCATION = 4

const TAG_PROFILE_FUNCTION = 5

const TAG_PROFILE_STRING_TABLE = 6

const TAG_PROFILE_DROP_FRAMES = 7

const TAG_PROFILE_KEEP_FRAMES = 8

const TAG_PROFILE_TIME_NANOS = 9

const TAG_PROFILE_DURATION_NANOS = 10

const TAG_PROFILE_PERIOD_TYPE = 11

const TAG_PROFILE_PERIOD = 12

const TAG_PROFILE_COMMENT = 13

const TAG_PROFILE_DEFAULT_SAMPLE_TYPE = 14

// message ValueType
const TAG_VALUE_TYPE_TYPE = 1

const TAG_VALUE_TYPE_UNIT = 2

// message Sample
const TAG_SAMPLE_LOCATION = 1

const TAG_SAMPLE_VALUE = 2

const TAG_SAMPLE_LABEL = 3

// message Label
const TAG_LABEL_KEY = 1

const TAG_LABEL_STR = 2

const TAG_LABEL_NUM = 3

// message Mapping
const TAG_MAPPING_ID = 1

const TAG_MAPPING_START = 2

const TAG_MAPPING_LIMIT = 3

const TAG_MAPPING_OFFSET = 4

const TAG_MAPPING_FILENAME = 5

const TAG_MAPPING_BUILD_ID = 6

const TAG_MAPPING_HAS_FUNCTIONS = 7

const TAG_MAPPING_HAS_FILENAMES = 8

const TAG_MAPPING_HAS_LINE_NUMBERS = 9

const TAG_MAPPING_HAS_INLINE_FRAMES = 10

// message Location
const TAG_LOCATION_ID = 1

const TAG_LOCATION_MAPPING_ID = 2

const TAG_LOCATION_ADDRESS = 3

const TAG_LOCATION_LINE = 4

// message Line
const TAG_LINE_FUNCTION_ID = 1

const TAG_LINE_LINE = 2

// message Function
const TAG_FUNCTION_ID = 1

const TAG_FUNCTION_NAME = 2

const TAG_FUNCTION_SYSTEM_NAME = 3

const TAG_FUNCTION_FILENAME = 4

const TAG_FUNCTION_START_LINE = 5

// ProfileBuilder.string_index adds s to the string table if not already present
// and returns the index of s in the string table.
function (mutable b: &ProfileBuilder).string_index(s: string) -> int64 {
    let (mutable id, ok) = b.string_map[s]
    if not ok {
        id = b.strings.length()
        b.strings = b.strings.appending(s)
        b.string_map[s] = id
    }
    return id as int64
}

function (mutable b: &ProfileBuilder).flush() {
    const DATA_FLUSH = 4096
    if b.pb.nest == 0 and b.pb.data.length() > DATA_FLUSH {
        b.zw.write(b.pb.data)
        b.pb.data = b.pb.data[..<0]
    }
}

// ProfileBuilder.pb_value_type encodes a ValueType message to b.pb.
function (mutable b: &ProfileBuilder).pb_value_type(tag: integer, typ: string, unit_val: string) {
    let start = b.pb.start_message()
    b.pb.int64(TAG_VALUE_TYPE_TYPE, b.string_index(typ))
    b.pb.int64(TAG_VALUE_TYPE_UNIT, b.string_index(unit_val))
    b.pb.end_message(tag, start)
}

// ProfileBuilder.pb_sample encodes a Sample message to b.pb.
function (mutable b: &ProfileBuilder).pb_sample(values: [int64], locs: [uint64], labels: () -> unit) {
    let start = b.pb.start_message()
    b.pb.int64s(TAG_SAMPLE_VALUE, values)
    b.pb.uint64s(TAG_SAMPLE_LOCATION, locs)
    if labels != nil {
        labels()
    }
    b.pb.end_message(TAG_PROFILE_SAMPLE, start)
    b.flush()
}

// ProfileBuilder.pb_label encodes a Label message to b.pb.
function (mutable b: &ProfileBuilder).pb_label(tag: integer, key: string, str: string, num: int64) {
    let start = b.pb.start_message()
    b.pb.int64_opt(TAG_LABEL_KEY, b.string_index(key))
    b.pb.int64_opt(TAG_LABEL_STR, b.string_index(str))
    b.pb.int64_opt(TAG_LABEL_NUM, num)
    b.pb.end_message(tag, start)
}

// ProfileBuilder.pb_line encodes a Line message to b.pb.
function (mutable b: &ProfileBuilder).pb_line(tag: integer, func_id: uint64, line: int64) {
    let start = b.pb.start_message()
    b.pb.uint64_opt(TAG_LINE_FUNCTION_ID, func_id)
    b.pb.int64_opt(TAG_LINE_LINE, line)
    b.pb.end_message(tag, start)
}

// ProfileBuilder.pb_mapping encodes a Mapping message to b.pb.
function (mutable b: &ProfileBuilder).pb_mapping(tag: integer, id: uint64, base: uint64, limit: uint64, offset: uint64, file: string, build_id: string, has_funcs: boolean) {
    let start = b.pb.start_message()
    b.pb.uint64_opt(TAG_MAPPING_ID, id)
    b.pb.uint64_opt(TAG_MAPPING_START, base)
    b.pb.uint64_opt(TAG_MAPPING_LIMIT, limit)
    b.pb.uint64_opt(TAG_MAPPING_OFFSET, offset)
    b.pb.int64_opt(TAG_MAPPING_FILENAME, b.string_index(file))
    b.pb.int64_opt(TAG_MAPPING_BUILD_ID, b.string_index(build_id))
    if has_funcs {
        b.pb.bool(TAG_MAPPING_HAS_FUNCTIONS, true)
    }
    b.pb.end_message(tag, start)
}

//x:linkname all_frames runtime/pprof.allFrames
function all_frames(addr: uintptr) -> ([runtime::Frame], SymbolizeFlag) {
    let mutable frames = runtime::callers_frames([addr])
    let (mutable frame, mutable more) = frames.next()
    if frame.function == "runtime.goexit" {
        return (nil, 0)
    }
    let mutable symbolize_result = LOOKUP_TRIED
    if frame.pc == 0 or frame.function == "" or frame.file == "" or frame.line == 0 {
        symbolize_result |= LOOKUP_FAILED
    }
    if frame.pc == 0 {
        frame.pc = addr - 1
    }
    let mutable ret: [runtime::Frame] = [frame]
    while frame.function != "runtime.goexit" and more {
        (frame, more) = frames.next()
        ret = ret.appending(frame)
    }
    return (ret, symbolize_result)
}

struct LocInfo {
    id: uint64,
    pcs: [uintptr],
    first_pc_frames: [runtime::Frame],
    first_pc_symbolize_result: SymbolizeFlag,
}

//x:linkname new_profile_builder runtime/pprof.newProfileBuilder
// new_profile_builder returns a new profileBuilder.
// CPU profiling data obtained from the runtime can be added
// by calling b.addCPUData, and then the eventual profile
// can be obtained by calling b.finish.
function new_profile_builder(w: io::Writer) -> &ProfileBuilder {
    let (zw, _) = gzip::new_writer_level(w, gzip::BEST_SPEED)
    let mutable b = &ProfileBuilder {
        w: w,
        zw: zw,
        start: time::now(),
        strings: [""],
        string_map: { "": 0 },
        locs: ({uintptr: LocInfo})::new(),
        funcs: ({string: integer})::new(),
    }
    b.read_mapping()
    return b
}

// ProfileBuilder.add_cpu_data adds the CPU profiling data to the profile.
// The data must be a whole number of records, as delivered by the runtime.
// tags.length() must be equal to the number of records in data.
function (mutable b: &ProfileBuilder).add_cpu_data(mutable data: [uint64], mutable tags: [unsafe::Pointer]) -> Error {
    if not b.have_period {
        if data.length() < 3 {
            return fmt::errorf("truncated profile")
        }
        if data[0] != 3 or data[2] == 0 {
            return fmt::errorf("malformed profile")
        }
        b.period = 1e9 / (data[2] as int64)
        b.have_period = true
        data = data[3..]
        tags = tags[1..]
    }
    while data.length() > 0 {
        if data.length() < 3 or data[0] > data.length() as uint64 {
            return fmt::errorf("truncated profile")
        }
        if data[0] < 3 or (tags != nil and tags.length() < 1) {
            return fmt::errorf("malformed profile")
        }
        if tags.length() < 1 {
            return fmt::errorf("mismatched profile records and tags")
        }
        let mutable count = data[2]
        let mutable stk = data[3..<data[0]]
        data = data[data[0]..]
        let tag = tags[0]
        tags = tags[1..]
        if count == 0 and stk.length() == 1 {
            count = stk[0] as uint64
            stk = [(abi::func_pcabi_internal(lost_profile_event) + 1) as uint64]
        }
        b.m.lookup(stk, tag).count += count as int64
    }
    if tags.length() != 0 {
        return fmt::errorf("mismatched profile records and tags")
    }
    return nil
}

// ProfileBuilder.build completes and returns the constructed profile.
function (mutable b: &ProfileBuilder).build() -> Error {
    b.end = time::now()
    b.pb.int64_opt(TAG_PROFILE_TIME_NANOS, b.start.unix_nano())
    if b.have_period {
        b.pb_value_type(TAG_PROFILE_SAMPLE_TYPE, "samples", "count")
        b.pb_value_type(TAG_PROFILE_SAMPLE_TYPE, "cpu", "nanoseconds")
        b.pb.int64_opt(TAG_PROFILE_DURATION_NANOS, b.end.sub(b.start).nanoseconds())
        b.pb_value_type(TAG_PROFILE_PERIOD_TYPE, "cpu", "nanoseconds")
        b.pb.int64_opt(TAG_PROFILE_PERIOD, b.period)
    }
    let mutable values: [int64] = [0, 0]
    let mutable locs: [uint64] = nil
    {
        let mutable e_iter_0 = b.m.all
        while e_iter_0 != nil {
            let mutable e = e_iter_0
            values[0] = e.count
            values[1] = e.count * b.period
            let mutable labels: () -> unit = nil
            if e.tag != nil {
                labels = function() {
                    for lbl in (e.tag as &LabelMap).set.list {
                        b.pb_label(TAG_SAMPLE_LABEL, lbl.key, lbl.value, 0)
                    }
                }
            }
            locs = b.append_locs_for_stack(locs[..<0], e.stk)
            b.pb_sample(values, locs, labels)
            e_iter_0 = e_iter_0.next_all
        }
    }
    for (i, m) in b.mem {
        let has_functions = m.funcs == LOOKUP_TRIED
        b.pb_mapping(TAG_PROFILE_MAPPING, (i + 1) as uint64, m.start as uint64, m.end as uint64, m.offset, m.file, m.build_id, has_functions)
    }
    b.pb.strings(TAG_PROFILE_STRING_TABLE, b.strings)
    let (_, err) = b.zw.write(b.pb.data)
    if err != nil {
        return err
    }
    return b.zw.close()
}

// ProfileBuilder.append_locs_for_stack appends the location IDs for the given stack trace to the given
// location ID slice, locs. The addresses in the stack are return PCs or 1 + the PC of
// an inline marker as the runtime traceback function returns.
// It may return an empty slice even if locs is non-empty, for example if locs consists
// solely of runtime.goexit. We still count these empty stacks in profiles in order to
// get the right cumulative sample count.
// It may emit to b.pb, so there must be no message encoding in progress.
function (mutable b: &ProfileBuilder).append_locs_for_stack(mutable locs: [uint64], mutable stk: [uintptr]) -> [uint64] {
    b.deck.reset()
    let orig_stk = stk
    stk = runtime_expand_final_inline_frame(stk)
    while stk.length() > 0 {
        let addr = stk[0]
        {
            let (l, ok) = b.locs[addr]
            if ok {
                if b.deck.pcs.length() > 0 {
                    {
                        let added = b.deck.try_add(addr, l.first_pc_frames, l.first_pc_symbolize_result)
                        if added {
                            stk = stk[1..]
                            continue
                        }
                    }
                }
                {
                    let id = b.emit_location()
                    if id > 0 {
                        locs = locs.appending(id)
                    }
                }
                locs = locs.appending(l.id)
                if l.pcs.length() > stk.length() {
                    panic(fmt::sprintf("stack too short to match cached location; stk = %#x, l.pcs = %#x, original stk = %#x", stk, l.pcs, orig_stk))
                }
                stk = stk[l.pcs.length()..]
                continue
            }
        }
        let (frames, symbolize_result) = all_frames(addr)
        if frames.length() == 0 {
            {
                let id = b.emit_location()
                if id > 0 {
                    locs = locs.appending(id)
                }
            }
            stk = stk[1..]
            continue
        }
        {
            let added = b.deck.try_add(addr, frames, symbolize_result)
            if added {
                stk = stk[1..]
                continue
            }
        }
        {
            let id = b.emit_location()
            if id > 0 {
                locs = locs.appending(id)
            }
        }
        {
            let (l, ok) = b.locs[addr]
            if ok {
                locs = locs.appending(l.id)
                stk = stk[l.pcs.length()..]
            } else {
                b.deck.try_add(addr, frames, symbolize_result)
                stk = stk[1..]
            }
        }
    }
    {
        let id = b.emit_location()
        if id > 0 {
            locs = locs.appending(id)
        }
    }
    return locs
}

// PcDeck is a helper to detect a sequence of inlined functions from
// a stack trace returned by the runtime.
// The stack traces returned by runtime's trackback functions are fully
// expanded (at least for Go functions) and include the fake pcs representing
// inlined functions. The profile proto expects the inlined functions to be
// encoded in one Location message.
// https://github.com/google/pprof/blob/5e965273ee43930341d897407202dd5e10e952cb/proto/profile.proto#L177-L184
// Runtime does not directly expose whether a frame is for an inlined function
// and looking up debug info is not ideal, so we use a heuristic to filter
// the fake pcs and restore the inlined and entry functions. Inlined functions
// have the following properties:
// Frame's Func is nil (note: also true for non-Go functions), and
// Frame's Entry matches its entry function frame's Entry (note: could also be true for recursive calls and non-Go functions), and
// Frame's Name does not match its entry function frame's name (note: inlined functions cannot be directly recursive).
// As reading and processing the pcs in a stack trace one by one (from leaf to the root),
// we use pcDeck to temporarily hold the observed pcs and their expanded frames
// until we observe the entry function frame.
struct PcDeck {
    pcs: [uintptr],
    frames: [runtime::Frame],
    symbolize_result: SymbolizeFlag,
    first_pc_frames: integer,
    first_pc_symbolize_result: SymbolizeFlag,
}

function (mutable d: &PcDeck).reset() {
    d.pcs = d.pcs[..<0]
    d.frames = d.frames[..<0]
    d.symbolize_result = 0
    d.first_pc_frames = 0
    d.first_pc_symbolize_result = 0
}

// PcDeck.try_add tries to add the pc and Frames expanded from it (most likely one,
// since the stack trace is already fully expanded) and the symbolizeResult
// to the deck. If it fails the caller needs to flush the deck and retry.
function (mutable d: &PcDeck).try_add(pc: uintptr, frames: [runtime::Frame], symbolize_result: SymbolizeFlag) -> boolean {
    {
        let existing = d.frames.length()
        if existing > 0 {
            let mutable new_frame = frames[0]
            let mutable last = d.frames[existing - 1]
            if last.func != nil {
                return false
            }
            if last.entry == 0 or new_frame.entry == 0 {
                return false
            }
            if last.entry != new_frame.entry {
                return false
            }
            if runtime_frame_symbol_name(&last) == runtime_frame_symbol_name(&new_frame) {
                return false
            }
        }
    }
    d.pcs = d.pcs.appending(pc)
    d.frames = d.frames.extend(frames)
    d.symbolize_result |= symbolize_result
    if d.pcs.length() == 1 {
        d.first_pc_frames = d.frames.length()
        d.first_pc_symbolize_result = symbolize_result
    }
    return true
}

// ProfileBuilder.emit_location emits the new location and function information recorded in the deck
// and returns the location ID encoded in the profile protobuf.
// It emits to b.pb, so there must be no message encoding in progress.
// It resets the deck.
function (mutable b: &ProfileBuilder).emit_location() -> uint64 {
    if b.deck.pcs.length() == 0 {
        return 0
    }
    defer b.deck.reset()
    let addr = b.deck.pcs[0]
    let first_frame = b.deck.frames[0]
    // We can't write out functions while in the middle of the
    // Location message, so record new functions we encounter and
    // write them out after the Location.
    struct NewFunc {
        id: uint64,
        name: string,
        file: string,
        start_line: int64,
    }
    let mutable new_funcs = ([NewFunc])::with_capacity(8)
    let id = (b.locs.length() as uint64) + 1
    b.locs[addr] = LocInfo {
        id: id,
        pcs: ([uintptr])::with_length(0).extend(b.deck.pcs),
        first_pc_symbolize_result: b.deck.first_pc_symbolize_result,
        first_pc_frames: ([runtime::Frame])::with_length(0).extend(b.deck.frames[..<b.deck.first_pc_frames]),
    }
    let start = b.pb.start_message()
    b.pb.uint64_opt(TAG_LOCATION_ID, id)
    b.pb.uint64_opt(TAG_LOCATION_ADDRESS, first_frame.pc as uint64)
    for frame in b.deck.frames {
        let func_name = runtime_frame_symbol_name(&frame)
        let mutable func_id = b.funcs[func_name] as uint64
        if func_id == 0 {
            func_id = (b.funcs.length() as uint64) + 1
            b.funcs[func_name] = func_id as integer
            new_funcs = new_funcs.appending(NewFunc { id: func_id, name: func_name, file: frame.file, start_line: runtime_frame_start_line(&frame) as int64 })
        }
        b.pb_line(TAG_LOCATION_LINE, func_id, frame.line as int64)
    }
    for i in 0..<b.mem.length() {
        if (b.mem[i].start <= addr and addr < b.mem[i].end) or b.mem[i].fake {
            b.pb.uint64_opt(TAG_LOCATION_MAPPING_ID, (i + 1) as uint64)
            let mutable m = b.mem[i]
            m.funcs |= b.deck.symbolize_result
            b.mem[i] = m
            break
        }
    }
    b.pb.end_message(TAG_PROFILE_LOCATION, start)
    for fn in new_funcs {
        let start = b.pb.start_message()
        b.pb.uint64_opt(TAG_FUNCTION_ID, fn.id)
        b.pb.int64_opt(TAG_FUNCTION_NAME, b.string_index(fn.name))
        b.pb.int64_opt(TAG_FUNCTION_SYSTEM_NAME, b.string_index(fn.name))
        b.pb.int64_opt(TAG_FUNCTION_FILENAME, b.string_index(fn.file))
        b.pb.int64_opt(TAG_FUNCTION_START_LINE, fn.start_line)
        b.pb.end_message(TAG_PROFILE_FUNCTION, start)
    }
    b.flush()
    return id
}

let space = " " as [byte]

let newline = "\n" as [byte]

//x:linkname parse_proc_self_maps runtime/pprof.parseProcSelfMaps
function parse_proc_self_maps(mutable data: [byte], add_mapping: (uint64, uint64, uint64, string, string) -> unit) {
    let mutable line: [byte] = nil
    let next = function() -> [byte] {
        let mutable f: [byte] = nil
        (f, line, _) = bytes::cut(line, space)
        line = bytes::trim_left(line, " ")
        return f
    }
    while data.length() > 0 {
        (line, data, _) = bytes::cut(data, newline)
        let addr = next()
        let (lo_str, hi_str, ok) = strings::cut(addr as string, "-")
        if not ok {
            continue
        }
        let (lo, mutable err) = strconv::parse_uint(lo_str, 16, 64)
        if err != nil {
            continue
        }
        let (hi, _re_1_1) = strconv::parse_uint(hi_str, 16, 64)
        err = _re_1_1
        if err != nil {
            continue
        }
        let perm = next()
        if perm.length() < 4 or perm[2] != 'x' {
            continue
        }
        let (offset, _re_2_1) = strconv::parse_uint(next() as string, 16, 64)
        err = _re_2_1
        if err != nil {
            continue
        }
        next()
        let inode = next()
        if line == nil {
            continue
        }
        let mutable file = line as string
        let deleted_str = " (deleted)"
        let deleted_len = deleted_str.length()
        if file.length() >= deleted_len and file[file.length() - deleted_len..] == deleted_str {
            file = file[..<file.length() - deleted_len]
        }
        if inode.length() == 1 and inode[0] == '0' and file == "" {
            continue
        }
        let (build_id, _) = elf_build_id(file)
        add_mapping(lo, hi, offset, file, build_id)
    }
}

function (mutable b: &ProfileBuilder).add_mapping(lo: uint64, hi: uint64, offset: uint64, file: string, build_id: string) {
    b.add_mapping_entry(lo, hi, offset, file, build_id, false)
}

function (mutable b: &ProfileBuilder).add_mapping_entry(lo: uint64, hi: uint64, offset: uint64, file: string, build_id: string, fake: boolean) {
    b.mem = b.mem.appending(MemMap { start: lo as uintptr, end: hi as uintptr, offset: offset, file: file, build_id: build_id, fake: fake })
}
