// X standard library compatibility layer: Go runtime stack introspection and
// cooperative CPU profiling (module goruntime).
//
// Counterparts for the Go runtime call-stack API:
//   * Caller(skip) returns (pc, file, line, ok), capturing a real native
//     return address through the runtime backtrace primitive and parsing the
//     symbolized form produced by the platform symbolizer:
//       Windows: "name+0xoffset (path:line)" or "name+0xoffset" or "0xaddr"
//       POSIX:   "library!name+0xoffset" / "library+0xoffset" / "0xaddr"
//     File paths are normalized to forward slashes as Go's Frame.File is.
//   * Callers(skip, max_frames) returns Result<[integer], Error>: Go fills a
//     caller-supplied []uintptr; X has no mutable slice parameter, so the
//     caller supplies max_frames and receives the captured return PCs.
//     Callers(0) starts at the caller of Callers (the Callers frame itself is
//     not part of the result, equivalent to Go's Callers skip numbering + 1).
//   * CallersFrames(pcs) returns a RuntimeFrames record; Next() (record method
//     `next`, mutable self) yields Option<RuntimeFrame>, returning none once
//     all PCs have been expanded.
//   * FuncForPC(pc) returns Option<RuntimeFunc> built from real symbolization.
//     RuntimeFunc methods name(), entry() and file_line(pc) report the parsed
//     symbol name, entry address (pc - symbol offset) and source position.
//
// CPU profiling:
//   X's profiling hook is cooperative: samples are recorded explicitly with
//   _runtime_profile_record.  This module provides the cooperative protocol
//     goruntime.cpu_profile_start()
//     goruntime.cpu_profile_record(skip)
//     goruntime.cpu_profile_stop() -> Result<Bytes, Error>
//   where stop() serializes the recorded stacks into a genuine gzip-compressed
//   pprof protocol-buffer Profile (sample_type cpu/nanoseconds, period_type
//   cpu/nanoseconds, real locations/functions/string_table, one sample per
//   recorded stack weighted by measured CPU nanoseconds between samples; when
//   the platform CPU clock reports no elapsed CPU time, as on short Windows
//   runs with its 15.6 ms process-time tick, the cooperative intervals fall
//   back to measured monotonic wall nanoseconds).
//   goruntime.cpu_profile() is the single-call entry mapped from Go's
//   runtime.CPUProfile: when a session is active it stops and returns it;
//   otherwise it records one real sample of the calling stack and returns a
//   valid one-sample pprof profile.  Multi-sample workloads should use
//   start/record/stop around the computed work.
//
// On Windows the DbgHelp symbol search path is pointed at the running
// executable's directory before the first symbolization so a PDB placed next
// to a program built with `x build` (or the temporary executable of `x run`)
// resolves user frames.  When no PDB is available the symbolizer falls back
// to raw "0x..." addresses, which are reported as unknown frames (empty
// Function/File, line 0, Func none) rather than fabricated symbols.

module goruntime

import bytes
import compression
import errors
import os
import strings
import time
import winffi

// ---- public records (Go runtime.Frame / Frames / Func) ----

record RuntimeFunc {
    func_name: string,
    entry_pc: integer,
    source_file: string,
    source_line: integer,
    function name(self) -> string { return self.func_name }
    function entry(self) -> integer { return self.entry_pc }
    function file_line(self, pc: integer) -> (string, integer) {
        return goruntime_func_file_line(self, pc)
    }
}

// Frame fields mirror Go runtime.Frame.  X reserves `function` as a keyword,
// so the Go Function field is named function_name; everything else uses the
// Go field names in lowercase.
record RuntimeFrame {
    pc: integer,
    func: Option<RuntimeFunc>,
    function_name: string,
    file: string,
    line: integer,
    entry: integer,
}

record RuntimeFrames {
    pcs: [integer],
    cursor: integer,
    function next(mutable self) -> Option<RuntimeFrame> {
        return goruntime_frames_next(self)
    }
}

record GoruntimeSymbolInfo {
    name: string,
    entry: integer,
    file: string,
    line: integer,
    offset: integer,
    resolved: boolean,
}

record GoruntimeProfileState {
    symbol_path_ready: boolean,
    active: boolean,
    start_wall_ns: integer,
    start_cpu_ns: integer,
    last_cpu_ns: integer,
    last_wall_ns: integer,
    sample_cpu_weights: [integer],
    sample_wall_weights: [integer],
}

constant GORUNTIME_PROFILE_STATE = GoruntimeProfileState(
    symbol_path_ready: false,
    active: false,
    start_wall_ns: 0,
    start_cpu_ns: 0,
    last_cpu_ns: 0,
    last_wall_ns: 0,
    sample_cpu_weights: [],
    sample_wall_weights: [])

function goruntime_state_mark_symbol_ready(mutable state: GoruntimeProfileState) {
    state.symbol_path_ready = true
}

function goruntime_state_begin(
    mutable state: GoruntimeProfileState,
    wall_now: integer,
    cpu_now: integer) {
    state.active = true
    state.start_wall_ns = wall_now
    state.start_cpu_ns = cpu_now
    state.last_cpu_ns = cpu_now
    state.last_wall_ns = wall_now
    state.sample_cpu_weights = []
    state.sample_wall_weights = []
}

function goruntime_state_add_sample(
    mutable state: GoruntimeProfileState,
    cpu_weight: integer,
    wall_weight: integer,
    cpu_now: integer,
    wall_now: integer) {
    state.sample_cpu_weights.push(cpu_weight)
    state.sample_wall_weights.push(wall_weight)
    state.last_cpu_ns = cpu_now
    state.last_wall_ns = wall_now
}

function goruntime_state_finish(mutable state: GoruntimeProfileState) {
    state.active = false
    state.sample_cpu_weights = []
    state.sample_wall_weights = []
}

record GoruntimePprofFunction {
    id: integer,
    name_index: integer,
    file_index: integer,
}

record GoruntimePprofLocation {
    id: integer,
    address: integer,
    function_id: integer,
    line: integer,
}

// ---- platform symbolizer setup ----

function goruntime_ensure_symbol_path() {
    if GORUNTIME_PROFILE_STATE.symbol_path_ready then { return }
    goruntime_state_mark_symbol_ready(GORUNTIME_PROFILE_STATE)
    if os.platform().name != "windows" then { return }
    // Trigger DbgHelp initialization first, then add the executable directory
    // to its search path so relative PDB names next to the binary resolve.
    let _ = _runtime_backtrace_symbolize(0)
    when os.executable_path() is {
        Result.ok(value: exe_path) => {
            let mutable directory = "."
            let mutable i = exe_path.length() - 1
            let mutable slash = -1
            while i >= 0 and slash < 0 {
                let ch = exe_path[i]
                if ch == '\\' or ch == '/' then { slash = i }
                i -= 1
            }
            if slash > 0 then {
                directory = exe_path[from 0 until slash]
            }
            let loaded = winffi.load("dbghelp.dll")
            let mutable library = 0
            when loaded is {
                Result.ok(value: handle) => { library = handle }
                Result.error(problem: _) => { return }
            }
            let looked = winffi.lookup(library, "SymSetSearchPathW")
            let mutable set_path_address = 0
            when looked is {
                Result.ok(value: address) => { set_path_address = address }
                Result.error(problem: _) => { return }
            }
            let wide_directory = winffi.mem_alloc_wstr(directory)
            if wide_directory == 0 then { return }
            // GetCurrentProcess() pseudo handle is -1.
            let _ = winffi.call2(set_path_address, -1, wide_directory)
            winffi.mem_free(wide_directory)
        }
        Result.error(problem: e) => {}
    }
}

// ---- symbolized frame string parsing ----

function goruntime_hex_digit(ch: character) -> integer {
    let code = ch as integer
    if code >= 48 and code <= 57 then { return code - 48 }
    if code >= 65 and code <= 70 then { return code - 55 }
    if code >= 97 and code <= 102 then { return code - 87 }
    return -1
}

function goruntime_parse_hex(text: string, start: integer, end: integer) -> integer {
    if start < 0 or end > text.length() or start >= end then { return -1 }
    let mutable value = 0
    let mutable i = start
    while i < end {
        let digit = goruntime_hex_digit(text[i])
        if digit < 0 then { return -1 }
        value = value * 16 + digit
        i += 1
    }
    return value
}

function goruntime_parse_decimal(text: string, start: integer, end: integer) -> integer {
    if start < 0 or end > text.length() or start >= end then { return -1 }
    let mutable value = 0
    let mutable i = start
    while i < end {
        let code = text[i] as integer
        if code < 48 or code > 57 then { return -1 }
        value = value * 10 + (code - 48)
        i += 1
    }
    return value
}

function goruntime_is_raw_address(text: string) -> boolean {
    if text.length() < 3 then { return false }
    if text[0] != '0' then { return false }
    if text[1] != 'x' and text[1] != 'X' then { return false }
    let mutable i = 2
    let mutable ok = true
    while i < text.length() and ok {
        if goruntime_hex_digit(text[i]) < 0 then { ok = false }
        i += 1
    }
    return ok
}

function goruntime_normalize_file(path: string) -> string {
    return strings.replace(path, "\\", "/")
}

function goruntime_parse_pc_text(text: string) -> integer {
    let trimmed = strings.trim(text)
    if trimmed.length() >= 2 and trimmed[0] == '0' and (trimmed[1] == 'x' or trimmed[1] == 'X') then {
        return goruntime_parse_hex(trimmed, 2, trimmed.length())
    }
    return goruntime_parse_hex(trimmed, 0, trimmed.length())
}

function goruntime_parse_symbolized(pc: integer, symbolized: string) -> GoruntimeSymbolInfo {
    let empty = GoruntimeSymbolInfo(
        name: "", entry: 0, file: "", line: 0, offset: 0, resolved: false)
    let trimmed = strings.trim(symbolized)
    if trimmed.length() == 0 then { return empty }
    if goruntime_is_raw_address(trimmed) then { return empty }

    let mutable head = trimmed
    let mutable symbol_name = ""
    let mutable offset = 0
    let mutable file = ""
    let mutable line = 0

    // Extract the trailing " (file:line)" suffix when present.
    let open_paren = strings.last_index(trimmed, "(")
    when open_paren is {
        Option.some(value: open_index) => {
            if open_index < trimmed.length() - 1 and trimmed[trimmed.length() - 1] == ')' then {
                let inner = trimmed[from open_index + 1 until trimmed.length() - 1]
                let colon = strings.last_index(inner, ":")
                when colon is {
                    Option.some(value: colon_index) => {
                        let parsed_line = goruntime_parse_decimal(inner, colon_index + 1, inner.length())
                        if parsed_line >= 0 then {
                            file = goruntime_normalize_file(inner[from 0 until colon_index])
                            line = parsed_line
                            head = strings.trim(trimmed[from 0 until open_index])
                        }
                    }
                    Option.none => {}
                }
            }
        }
        Option.none => {}
    }

    // POSIX dladdr form "library!symbol+0xoffset": keep the symbol part.
    let bang = strings.find(head, "!")
    when bang is {
        Option.some(value: bang_index) => {
            head = head[from bang_index + 1 until head.length()]
        }
        Option.none => {}
    }

    let plus = strings.find(head, "+0x")
    when plus is {
        Option.some(value: plus_index) => {
            symbol_name = strings.trim(head[from 0 until plus_index])
            let parsed_offset = goruntime_parse_hex(head, plus_index + 3, head.length())
            if parsed_offset >= 0 then { offset = parsed_offset }
        }
        Option.none => {
            symbol_name = strings.trim(head)
        }
    }

    if symbol_name.length() == 0 then { return empty }
    let mutable entry = 0
    if pc >= offset then { entry = pc - offset }
    return GoruntimeSymbolInfo(
        name: symbol_name,
        entry: entry,
        file: file,
        line: line,
        offset: offset,
        resolved: true)
}

function goruntime_symbolize_address(pc: integer) -> string {
    goruntime_ensure_symbol_path()
    return _runtime_backtrace_symbolize(pc)
}

function goruntime_frame_from_pc(pc: integer) -> RuntimeFrame {
    let symbol = goruntime_symbolize_address(pc)
    let info = goruntime_parse_symbolized(pc, symbol)
    let mutable func_option: Option<RuntimeFunc> = Option.none
    if info.resolved then {
        func_option = Option.some(value: RuntimeFunc(
            func_name: info.name,
            entry_pc: info.entry,
            source_file: info.file,
            source_line: info.line))
    }
    return RuntimeFrame(
        pc: pc,
        func: func_option,
        function_name: info.name,
        file: info.file,
        line: info.line,
        entry: info.entry)
}

// ---- Caller / Callers / CallersFrames / FuncForPC ----

function goruntime_callers(skip: integer = 0, max_frames: integer = 32) -> Result<[integer], Error> {
    goruntime_ensure_symbol_path()
    let mutable effective_skip = skip
    if effective_skip < 0 then { effective_skip = 0 }
    let (status, payload) = _runtime_backtrace_addresses(effective_skip, max_frames)
    if status == 0 then {
        return Result.ok(value: payload)
    }
    return Result.error(problem: errors.from_runtime(status, payload))
}

// Go runtime.Caller(skip): skip 0 reports the caller of Caller.
function goruntime_caller(skip: integer = 0) -> (integer, string, integer, boolean) {
    let mutable effective_skip = skip
    if effective_skip < 0 then { effective_skip = 0 }
    // The Caller wrapper itself is skipped by the capture primitive, so add
    // one frame when asking Callers for the caller's caller chain.
    let captured = goruntime_callers(effective_skip + 1, 1)
    when captured is {
        Result.ok(value: pcs) => {
            if pcs.length() == 0 then { return (0, "", 0, false) }
            let pc = pcs[0]
            if pc == 0 then { return (0, "", 0, false) }
            let symbol = goruntime_symbolize_address(pc)
            let info = goruntime_parse_symbolized(pc, symbol)
            return (pc, info.file, info.line, true)
        }
        Result.error(problem: e) => {
            return (0, "", 0, false)
        }
    }
    return (0, "", 0, false)
}

function goruntime_callers_frames(pcs: [integer]) -> RuntimeFrames {
    return RuntimeFrames(pcs: pcs, cursor: 0)
}

function goruntime_frames_next(mutable frames: RuntimeFrames) -> Option<RuntimeFrame> {
    if frames.cursor < 0 or frames.cursor >= frames.pcs.length() then {
        return Option.none
    }
    let pc = frames.pcs[frames.cursor]
    frames.cursor += 1
    return Option.some(value: goruntime_frame_from_pc(pc))
}

function goruntime_func_file_line(func: RuntimeFunc, pc: integer) -> (string, integer) {
    if pc != 0 then {
        let symbol = goruntime_symbolize_address(pc)
        let info = goruntime_parse_symbolized(pc, symbol)
        if info.file.length() > 0 then {
            return (info.file, info.line)
        }
    }
    return (func.source_file, func.source_line)
}

function goruntime_func_for_pc(pc: integer) -> Option<RuntimeFunc> {
    if pc == 0 then { return Option.none }
    let symbol = goruntime_symbolize_address(pc)
    let info = goruntime_parse_symbolized(pc, symbol)
    if not info.resolved then { return Option.none }
    return Option.some(value: RuntimeFunc(
        func_name: info.name,
        entry_pc: info.entry,
        source_file: info.file,
        source_line: info.line))
}

// ---- cooperative CPU profiling and pprof serialization ----

function goruntime_cpu_profile_start() -> Result<unit, Error> {
    goruntime_ensure_symbol_path()
    if GORUNTIME_PROFILE_STATE.active then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.already_exists,
            message: "goruntime: CPU profiling already started"))
    }
    _runtime_profile_reset()
    let wall_now = time.wall_ns() as integer
    let cpu_now = _runtime_profile_cpu_ns()
    goruntime_state_begin(GORUNTIME_PROFILE_STATE, wall_now, cpu_now)
    return Result.ok(value: ())
}

function goruntime_cpu_profile_record(skip: integer = 0) -> Result<unit, Error> {
    goruntime_ensure_symbol_path()
    if not GORUNTIME_PROFILE_STATE.active then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_state,
            message: "goruntime: CPU profiling is not active"))
    }
    let cpu_now = _runtime_profile_cpu_ns()
    let wall_now = time.wall_ns() as integer
    let mutable effective_skip = skip
    if effective_skip < 0 then { effective_skip = 0 }
    let (status, payload) = _runtime_profile_record(effective_skip)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let mutable cpu_weight = cpu_now - GORUNTIME_PROFILE_STATE.last_cpu_ns
    if cpu_weight < 0 then { cpu_weight = 0 }
    let mutable wall_weight = wall_now - GORUNTIME_PROFILE_STATE.last_wall_ns
    if wall_weight <= 0 then { wall_weight = 1 }
    goruntime_state_add_sample(GORUNTIME_PROFILE_STATE, cpu_weight, wall_weight, cpu_now, wall_now)
    return Result.ok(value: ())
}

function goruntime_cpu_profile_sample(skip: integer = 0) -> Result<unit, Error> {
    return goruntime_cpu_profile_record(skip)
}

function goruntime_profile_start() -> Result<unit, Error> {
    return goruntime_cpu_profile_start()
}

function goruntime_profile_sample(skip: integer = 0) -> Result<unit, Error> {
    return goruntime_cpu_profile_record(skip)
}

function goruntime_profile_stop() -> Result<Bytes, Error> {
    return goruntime_cpu_profile_stop()
}

// ---- protobuf encoding helpers ----

function goruntime_pb_varint(out: Bytes, value: integer) {
    if value < 0 then {
        errors.panic("goruntime: negative protobuf varint")
    }
    let mutable v = value
    while v >= 128 {
        bytes.append(out, (v & 127) | 128)
        v = v >> 7
    }
    bytes.append(out, v & 127)
}

function goruntime_pb_uint(out: Bytes, field: integer, value: integer) {
    goruntime_pb_varint(out, field * 8)
    goruntime_pb_varint(out, value)
}

function goruntime_pb_bytes(out: Bytes, field: integer, data: Bytes) {
    goruntime_pb_varint(out, field * 8 + 2)
    goruntime_pb_varint(out, bytes.length(data))
    bytes.append_bytes(out, data)
}

function goruntime_pb_packed(out: Bytes, field: integer, values: [integer]) {
    let payload = bytes.new()
    let mutable i = 0
    while i < values.length() {
        goruntime_pb_varint(payload, values[i])
        i += 1
    }
    goruntime_pb_bytes(out, field, payload)
}

function goruntime_pb_value_type(type_index: integer, unit_index: integer) -> Bytes {
    let out = bytes.new()
    goruntime_pb_uint(out, 1, type_index)
    goruntime_pb_uint(out, 2, unit_index)
    return out
}

function goruntime_intern(mutable table: [string], text: string) -> integer {
    let mutable i = 0
    while i < table.length() {
        if table[i] == text then { return i }
        i += 1
    }
    table.push(text)
    return table.length() - 1
}

function goruntime_find_function(
    funcs: [GoruntimePprofFunction],
    name_index: integer,
    file_index: integer) -> integer {
    let mutable i = 0
    while i < funcs.length() {
        if funcs[i].name_index == name_index and funcs[i].file_index == file_index then {
            return funcs[i].id
        }
        i += 1
    }
    return 0
}

function goruntime_find_location(locs: [GoruntimePprofLocation], address: integer) -> integer {
    let mutable i = 0
    while i < locs.length() {
        if locs[i].address == address then { return locs[i].id }
        i += 1
    }
    return 0
}

function goruntime_encode_pprof(
    raw_stacks: [string],
    weights: [integer],
    time_nanos: integer,
    duration_nanos: integer,
    period_nanos: integer) -> Result<Bytes, Error> {
    let mutable string_table: [string] = [""]
    let cpu_index = goruntime_intern(string_table, "cpu")
    let ns_index = goruntime_intern(string_table, "nanoseconds")
    let mutable funcs: [GoruntimePprofFunction] = []
    let mutable locations: [GoruntimePprofLocation] = []
    let mutable sample_locations: [[integer]] = []
    let mutable sample_values: [[integer]] = []

    let mutable sample_index = 0
    while sample_index < raw_stacks.length() {
        let stack_text = raw_stacks[sample_index]
        let frames = strings.split(stack_text, ";")
        let mutable location_ids: [integer] = []
        let mutable frame_index = 0
        while frame_index < frames.length() {
            let frame_text = strings.trim(frames[frame_index])
            if frame_text.length() > 0 then {
                let pc = goruntime_parse_pc_text(frame_text)
                if pc > 0 then {
                    let mutable location_id = goruntime_find_location(locations, pc)
                    if location_id == 0 then {
                        let symbol = goruntime_symbolize_address(pc)
                        let info = goruntime_parse_symbolized(pc, symbol)
                        let mutable function_id = 0
                        let mutable line = 0
                        if info.resolved then {
                            let name_index = goruntime_intern(string_table, info.name)
                            let file_index = goruntime_intern(string_table, info.file)
                            function_id = goruntime_find_function(funcs, name_index, file_index)
                            if function_id == 0 then {
                                function_id = funcs.length() + 1
                                funcs.push(GoruntimePprofFunction(
                                    id: function_id,
                                    name_index: name_index,
                                    file_index: file_index))
                            }
                            line = info.line
                        }
                        location_id = locations.length() + 1
                        locations.push(GoruntimePprofLocation(
                            id: location_id,
                            address: pc,
                            function_id: function_id,
                            line: line))
                    }
                    location_ids.push(location_id)
                }
            }
            frame_index += 1
        }
        if location_ids.length() > 0 then {
            let mutable value = 1
            if sample_index < weights.length() then {
                value = weights[sample_index]
                if value <= 0 then { value = 1 }
            }
            sample_locations.push(location_ids)
            sample_values.push([value])
        }
        sample_index += 1
    }

    let out = bytes.new(256)
    let value_type = goruntime_pb_value_type(cpu_index, ns_index)
    goruntime_pb_bytes(out, 1, value_type)
    let mutable si = 0
    while si < sample_locations.length() {
        let sample = bytes.new()
        goruntime_pb_packed(sample, 1, sample_locations[si])
        goruntime_pb_packed(sample, 2, sample_values[si])
        goruntime_pb_bytes(out, 2, sample)
        si += 1
    }
    let mutable li = 0
    while li < locations.length() {
        let location = locations[li]
        let message = bytes.new()
        goruntime_pb_uint(message, 1, location.id)
        goruntime_pb_uint(message, 3, location.address)
        if location.function_id > 0 then {
            let line = bytes.new()
            goruntime_pb_uint(line, 1, location.function_id)
            if location.line > 0 then { goruntime_pb_uint(line, 2, location.line) }
            goruntime_pb_bytes(message, 4, line)
        }
        goruntime_pb_bytes(out, 4, message)
        li += 1
    }
    let mutable fi = 0
    while fi < funcs.length() {
        let func = funcs[fi]
        let message = bytes.new()
        goruntime_pb_uint(message, 1, func.id)
        goruntime_pb_uint(message, 2, func.name_index)
        goruntime_pb_uint(message, 3, func.name_index)
        goruntime_pb_uint(message, 4, func.file_index)
        goruntime_pb_bytes(out, 5, message)
        fi += 1
    }
    let mutable ti = 0
    while ti < string_table.length() {
        goruntime_pb_bytes(out, 6, bytes.from_string(string_table[ti]))
        ti += 1
    }
    if time_nanos > 0 then { goruntime_pb_uint(out, 9, time_nanos) }
    if duration_nanos > 0 then { goruntime_pb_uint(out, 10, duration_nanos) }
    goruntime_pb_bytes(out, 11, goruntime_pb_value_type(cpu_index, ns_index))
    if period_nanos > 0 then { goruntime_pb_uint(out, 12, period_nanos) }
    goruntime_pb_uint(out, 14, cpu_index)
    return compression.gzip_compress(out, 6)
}

function goruntime_cpu_profile_stop() -> Result<Bytes, Error> {
    goruntime_ensure_symbol_path()
    if not GORUNTIME_PROFILE_STATE.active then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_state,
            message: "goruntime: CPU profiling is not active"))
    }
    let end_cpu = _runtime_profile_cpu_ns()
    let end_wall = time.wall_ns() as integer
    let start_wall = GORUNTIME_PROFILE_STATE.start_wall_ns
    let start_cpu = GORUNTIME_PROFILE_STATE.start_cpu_ns
    let mutable cpu_weights = GORUNTIME_PROFILE_STATE.sample_cpu_weights
    let mutable wall_weights = GORUNTIME_PROFILE_STATE.sample_wall_weights
    let mutable cpu_remaining = end_cpu - GORUNTIME_PROFILE_STATE.last_cpu_ns
    if cpu_remaining > 0 and cpu_weights.length() > 0 then {
        let last = cpu_weights.length() - 1
        cpu_weights[last] = cpu_weights[last] + cpu_remaining
    }
    let mutable wall_remaining = end_wall - GORUNTIME_PROFILE_STATE.last_wall_ns
    if wall_remaining > 0 and wall_weights.length() > 0 then {
        let last = wall_weights.length() - 1
        wall_weights[last] = wall_weights[last] + wall_remaining
    }
    let (status, payload) = _runtime_profile_take_raw()
    goruntime_state_finish(GORUNTIME_PROFILE_STATE)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let raw_stacks = payload
    let sample_count = raw_stacks.length()
    let cpu_elapsed = end_cpu - start_cpu
    let wall_elapsed = end_wall - start_wall
    let mutable duration_ns = wall_elapsed
    if duration_ns <= 0 then { duration_ns = cpu_elapsed }
    if duration_ns <= 0 then { duration_ns = sample_count }
    if sample_count == 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_state,
            message: "goruntime: no CPU profile samples were recorded"))
    }
    let mutable active_weights = wall_weights
    let mutable elapsed_ns = wall_elapsed
    if cpu_weights.length() == sample_count and cpu_elapsed > 0 then {
        active_weights = cpu_weights
        elapsed_ns = cpu_elapsed
    }
    if active_weights.length() != sample_count then {
        let mutable total = elapsed_ns
        if total <= 0 then { total = sample_count }
        let each = total / sample_count
        let mutable filled: [integer] = []
        let mutable i = 0
        while i < sample_count {
            if each > 0 then {
                filled.push(each)
            } else {
                filled.push(1)
            }
            i += 1
        }
        active_weights = filled
    }
    let mutable period = 10000000
    if elapsed_ns > 0 then {
        period = elapsed_ns / sample_count
        if period <= 0 then { period = 1 }
    }
    return goruntime_encode_pprof(raw_stacks, active_weights, start_wall, duration_ns, period)
}

// Single-call CPU profile entry (counterpart for Go runtime.CPUProfile).
// If a cooperative session is active, it is stopped and serialized; otherwise
// one real stack sample of the calling context is recorded and serialized.
function goruntime_cpu_profile() -> Result<Bytes, Error> {
    if GORUNTIME_PROFILE_STATE.active then {
        return goruntime_cpu_profile_stop()
    }
    let started = goruntime_cpu_profile_start()
    when started is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: ok) => {}
    }
    let recorded = goruntime_cpu_profile_record(1)
    when recorded is {
        Result.error(problem: e) => {
            let ignored = goruntime_cpu_profile_stop()
            return Result.error(problem: e)
        }
        Result.ok(value: ok) => {}
    }
    return goruntime_cpu_profile_stop()
}
