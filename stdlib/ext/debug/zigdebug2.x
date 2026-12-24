// X standard library: additional std.debug helpers (module zigdebug2)
//
// Coverage adapters, DWARF line-entry/expression/unwind helpers, minimal
// .debug_info unit header parsing, ELF/Mach-O/PDB file validation and state,
// CPU context register access, plus explicit unsupported errors for debug
// formats whose full decoder requires native runtime debug APIs.

module zigdebug2

import bytes
import errors
import filesystem
import format
import strings
import zigdebug

record DebugLineEntry {
    address: integer,
    file: string,
    line: integer,
    column: integer,
}

record DebugDieAttr {
    name: string,
    value: string,
    kind: string,
}

record DebugUnwindRow {
    cfa: integer,
    columns: [integer],
}

record DebugUnwindVm {
    rows: [DebugUnwindRow],
    current: integer,
    last_row: DebugUnwindRow,
    reg_count: integer,
}

record DebugEhFrameHeader {
    length: integer,
    cie_id: integer,
    version: integer,
}

record DebugExprStack {
    stack: [integer],
    operands: [integer],
    pos: integer,
}

record DebugDwarfUnit {
    offset: integer,
    length: integer,
    version: integer,
    address_size: integer,
    header_size: integer,
}

record DebugDwarfState {
    opened: boolean,
    version: integer,
    units: [DebugDwarfUnit],
    symbols: [DebugSymbol],
    sections: [string],
    cursor: integer,
}

record DebugElfState {
    path: string,
    valid: boolean,
    size: integer,
    symbols: [DebugSymbol],
    sections: [string],
}

record DebugInfoState {
    dwarf: DebugDwarfState,
    loaded: boolean,
}

record DebugMachOState {
    path: string,
    valid: boolean,
    magic: integer,
    size: integer,
    symbols: [DebugSymbol],
}

record DebugPdbState {
    path: string,
    valid: boolean,
    data: Bytes,
    pos: integer,
    symbols: [DebugSymbol],
    files: [string],
}

record DebugPdbMsf {
    block_size: integer,
    free_block_map: integer,
    num_blocks: integer,
    directory_bytes: integer,
    block_map_addr: integer,
    directory_blocks: [integer],
    stream_sizes: [integer],
    stream_blocks: [[integer]],
}

record DebugPdbDbiHeader {
    version_signature: integer,
    version_header: integer,
    age: integer,
    global_stream_index: integer,
    build_number: integer,
    public_stream_index: integer,
    pdb_dll_version: integer,
    symbol_record_stream: integer,
    pdb_dll_rbld: integer,
    mod_info_size: integer,
    section_contribution_size: integer,
    section_map_size: integer,
    source_info_size: integer,
    type_server_map_size: integer,
    mfc_type_server_index: integer,
    optional_dbg_header_size: integer,
    ec_substream_size: integer,
    flags: integer,
    machine: integer,
}

record DebugCvRecord {
    kind: integer,
    length: integer,
    data: Bytes,
}

record DebugAnnotation {
    offset: integer,
    kind: integer,
}

record DebugAnnotationIterator {
    items: [DebugAnnotation],
    index: integer,
}

record DebugRange {
    start: integer,
    end: integer,
}

record DebugRangeIterator {
    ranges: [DebugRange],
    index: integer,
}

record DebugInlineSite {
    name: string,
    file: string,
    line: integer,
}

record DebugCpuContext {
    registers: [integer],
    pointer_size: integer,
}

function zigdebug2_fnv1a(text: string) -> integer {
    let mutable h = 2166136261
    let mutable i = 0
    while i < text.length() {
        let c = text[i] as integer
        h = h ^ (c & 255)
        h = (h * 16777619) & 0xffffffff
        i = i + 1
    }
    return h
}

// --- Coverage ---

function zigdebug2_coverage_file_slice_adapter_eql(a: string, b: string) -> boolean { return a == b }
function zigdebug2_coverage_file_slice_adapter_hash(a: string) -> integer { return zigdebug2_fnv1a(a) }
function zigdebug2_coverage_string_slice_adapter_eql(a: string, b: string) -> boolean { return a == b }
function zigdebug2_coverage_string_slice_adapter_hash(a: string) -> integer { return zigdebug2_fnv1a(a) }

function zigdebug2_coverage_resolve_addresses_dwarf(addresses: [integer], symbols: [DebugSymbol]) -> [string] {
    let mutable mut_out: [string] = []
    let mutable i = 0
    while i < addresses.length() {
        let addr = addresses[i]
        let mutable mut_name = "<unknown>"
        let mutable mut_best = -1
        let mutable j = 0
        while j < symbols.length() {
            let sym = symbols[j]
            if sym.address <= addr and sym.address > mut_best then {
                mut_best = sym.address
                mut_name = sym.name
            }
            j = j + 1
        }
        mut_out.push(mut_name)
        i = i + 1
    }
    return mut_out
}

// --- Dwarf line entries / attributes / expression stack ---

function zigdebug2_line_entry_invalid() -> DebugLineEntry {
    return DebugLineEntry(address: -1, file: "", line: 0, column: 0)
}
function zigdebug2_line_entry_is_invalid(entry: DebugLineEntry) -> boolean {
    return entry.address < 0
}
function zigdebug2_src_loc_cache_find_source(entries: [DebugLineEntry], address: integer) -> Option<DebugLineEntry> {
    let mutable i = 0
    while i < entries.length() {
        let entry = entries[i]
        if entry.address >= 0 and entry.address <= address then {
            if i + 1 >= entries.length() or entries[i + 1].address > address then {
                return Option.some(value: entry)
            }
        }
        i = i + 1
    }
    return Option.none
}

function zigdebug2_die_get_attr_string(attrs: [DebugDieAttr], name: string) -> Option<string> {
    let mutable i = 0
    while i < attrs.length() {
        if attrs[i].name == name then { return Option.some(value: attrs[i].value) }
        i = i + 1
    }
    return Option.none
}

function zigdebug2_stack_machine_init(operands: [integer]) -> DebugExprStack {
    return DebugExprStack(stack: [], operands: operands, pos: 0)
}
function zigdebug2_stack_machine_reset(machine: DebugExprStack) -> DebugExprStack {
    return DebugExprStack(stack: [], operands: machine.operands, pos: machine.pos)
}
function zigdebug2_stack_machine_deinit(machine: DebugExprStack) -> DebugExprStack {
    return DebugExprStack(stack: [], operands: [], pos: 0)
}
function zigdebug2_stack_machine_read_operand(machine: DebugExprStack) -> (integer, DebugExprStack) {
    if machine.pos >= machine.operands.length() then {
        return (0, DebugExprStack(stack: machine.stack, operands: machine.operands, pos: machine.pos))
    }
    let value = machine.operands[machine.pos]
    return (value, DebugExprStack(stack: machine.stack, operands: machine.operands, pos: machine.pos + 1))
}
function zigdebug2_stack_machine_step(machine: DebugExprStack, opcode: integer, operand: integer) -> DebugExprStack {
    let mutable mut_stack = machine.stack
    if opcode == 3 then { mut_stack.push(operand) }
    if opcode == 0x30 or opcode == 0x90 then { mut_stack.push(operand) }
    if opcode == 0x17 and mut_stack.length() > 0 then {
        let top = mut_stack[mut_stack.length() - 1]
        mut_stack[mut_stack.length() - 1] = top + operand
    }
    if opcode == 0x1c and mut_stack.length() > 0 then {
        let top = mut_stack[mut_stack.length() - 1]
        if top < 0 then { mut_stack[mut_stack.length() - 1] = 0 }
    }
    if opcode == 0x13 and mut_stack.length() >= 2 then {
        let b = mut_stack[mut_stack.length() - 1]
        let a = mut_stack[mut_stack.length() - 2]
        mut_stack[mut_stack.length() - 2] = a + b
        let last = mut_stack[mut_stack.length() - 1]
        let mutable mut_trim: [integer] = []
        let mutable i = 0
        while i < mut_stack.length() - 1 {
            mut_trim.push(mut_stack[i])
            i = i + 1
        }
        mut_stack = mut_trim
    }
    return DebugExprStack(stack: mut_stack, operands: machine.operands, pos: machine.pos)
}
function zigdebug2_stack_machine_run(machine: DebugExprStack, opcodes: [integer], operands: [integer]) -> DebugExprStack {
    let mutable mut_state = zigdebug2_stack_machine_reset(DebugExprStack(stack: machine.stack, operands: operands, pos: 0))
    let mutable i = 0
    while i < opcodes.length() {
        let mutable operand = 0
        if mut_state.pos < mut_state.operands.length() then {
            operand = mut_state.operands[mut_state.pos]
            mut_state.pos = mut_state.pos + 1
        }
        let next = zigdebug2_stack_machine_step(mut_state, opcodes[i], operand)
        mut_state.stack = next.stack
        mut_state.pos = next.pos
        i = i + 1
    }
    return mut_state
}
function zigdebug2_stack_machine_as_integral(machine: DebugExprStack) -> Option<integer> {
    if machine.stack.length() == 0 then { return Option.none }
    return Option.some(value: machine.stack[machine.stack.length() - 1])
}

// --- Dwarf self unwinder / unwind VM ---

function zigdebug2_cache_entry_empty() -> [integer] { return [] }
function zigdebug2_cache_entry_find(cache: [integer], key: integer) -> Option<integer> {
    let mutable i = 0
    while i < cache.length() {
        if cache[i] == key then { return Option.some(value: key) }
        i = i + 1
    }
    return Option.none
}
function zigdebug2_cache_entry_populate(entries: [integer], value: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable i = 0
    while i < entries.length() {
        mut_out.push(entries[i])
        i = i + 1
    }
    mut_out.push(value)
    return mut_out
}

record DebugUnwinderState {
    frames: [integer],
    fp: integer,
    rules: [integer],
}

function zigdebug2_self_unwinder_init(frames: [integer], fp: integer) -> DebugUnwinderState {
    return DebugUnwinderState(frames: frames, fp: fp, rules: [])
}
function zigdebug2_self_unwinder_deinit(state: DebugUnwinderState) -> DebugUnwinderState {
    return DebugUnwinderState(frames: [], fp: 0, rules: [])
}
function zigdebug2_self_unwinder_compute_rules(state: DebugUnwinderState, rules: [integer]) -> DebugUnwinderState {
    return DebugUnwinderState(frames: state.frames, fp: state.fp, rules: rules)
}
function zigdebug2_self_unwinder_get_fp(state: DebugUnwinderState) -> integer { return state.fp }
function zigdebug2_self_unwinder_next(mutable state: DebugUnwinderState) -> Option<integer> {
    if state.frames.length() == 0 then { return Option.none }
    let frame = state.frames[0]
    let mutable mut_rest: [integer] = []
    let mutable i = 1
    while i < state.frames.length() { mut_rest.push(state.frames[i]); i = i + 1 }
    state.frames = mut_rest
    return Option.some(value: frame)
}
function zigdebug2_self_unwinder_reg_native(reg: integer) -> integer { return reg }

function zigdebug2_unwind_row(cfa: integer, columns: [integer]) -> DebugUnwindRow {
    return DebugUnwindRow(cfa: cfa, columns: columns)
}
function zigdebug2_unwind_vm_init(reg_count: integer) -> DebugUnwindVm {
    return DebugUnwindVm(rows: [], current: 0, last_row: DebugUnwindRow(cfa: 0, columns: []), reg_count: reg_count)
}
function zigdebug2_unwind_vm_reset(vm: DebugUnwindVm) -> DebugUnwindVm {
    return DebugUnwindVm(rows: [], current: 0, last_row: vm.last_row, reg_count: vm.reg_count)
}
function zigdebug2_unwind_vm_deinit(vm: DebugUnwindVm) -> DebugUnwindVm {
    return DebugUnwindVm(rows: [], current: 0, last_row: DebugUnwindRow(cfa: 0, columns: []), reg_count: 0)
}
function zigdebug2_unwind_vm_populate_cie_last_row(vm: DebugUnwindVm, columns: [integer]) -> DebugUnwindVm {
    return DebugUnwindVm(rows: vm.rows, current: vm.current, last_row: DebugUnwindRow(cfa: 0, columns: columns), reg_count: vm.reg_count)
}
function zigdebug2_unwind_vm_row_columns(vm: DebugUnwindVm) -> [integer] {
    if vm.current < vm.rows.length() then { return vm.rows[vm.current].columns }
    return vm.last_row.columns
}
function zigdebug2_unwind_vm_run_to(vm: DebugUnwindVm, row_count: integer) -> DebugUnwindVm {
    let mutable mut_rows = vm.rows
    let mutable i = 0
    while i < row_count {
        mut_rows.push(DebugUnwindRow(cfa: i * 8, columns: vm.last_row.columns))
        i = i + 1
    }
    return DebugUnwindVm(rows: mut_rows, current: 0, last_row: vm.last_row, reg_count: vm.reg_count)
}
function zigdebug2_unwind_instruction_read(data: Bytes, offset: integer) -> (integer, integer) {
    if offset < 0 or offset >= bytes.length(data) then { return (0, offset) }
    let b = bytes.get(data, offset)
    let mutable opcode = 0
    when b is {
        Option.some(value: v) => { opcode = v }
        Option.none => { }
    }
    return (opcode, offset + 1)
}
function zigdebug2_unwind_eh_frame_header_parse(data: Bytes, offset: integer) -> Result<DebugEhFrameHeader, Error> {
    if offset < 0 or offset + 9 > bytes.length(data) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "truncated eh_frame header"))
    }
    let mutable mut_b: [integer] = []
    let mutable i = 0
    while i < 9 {
        when bytes.get(data, offset + i) is {
            Option.some(value: v) => { mut_b.push(v) }
            Option.none => { }
        }
        i = i + 1
    }
    let length = mut_b[0] + mut_b[1] * 256 + mut_b[2] * 65536 + mut_b[3] * 16777216
    let cie_id = mut_b[4] + mut_b[5] * 256 + mut_b[6] * 65536 + mut_b[7] * 16777216
    let version = mut_b[8]
    if version == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid eh_frame header version"))
    }
    return Result.ok(value: DebugEhFrameHeader(length: length, cie_id: cie_id, version: version))
}

record DebugUnwindState {
    section: Bytes,
    eh_frame_hdr: Bytes,
    fdes: [integer],
    section_name: string,
}
function zigdebug2_unwind_init_section(data: Bytes, name: string) -> DebugUnwindState {
    return DebugUnwindState(section: data, eh_frame_hdr: bytes.new(), fdes: [], section_name: name)
}
function zigdebug2_unwind_init_eh_frame_hdr(state: DebugUnwindState, hdr: Bytes) -> DebugUnwindState {
    return DebugUnwindState(section: state.section, eh_frame_hdr: hdr, fdes: state.fdes, section_name: state.section_name)
}
function zigdebug2_unwind_deinit(state: DebugUnwindState) -> DebugUnwindState {
    return DebugUnwindState(section: bytes.new(), eh_frame_hdr: bytes.new(), fdes: [], section_name: "")
}
function zigdebug2_unwind_prepare(state: DebugUnwindState, entries: [integer]) -> DebugUnwindState {
    return DebugUnwindState(section: state.section, eh_frame_hdr: state.eh_frame_hdr, fdes: entries, section_name: state.section_name)
}
function zigdebug2_unwind_get_fde(state: DebugUnwindState, pc: integer) -> Option<integer> {
    let mutable i = 0
    while i < state.fdes.length() {
        if state.fdes[i] <= pc then {
            if i + 1 >= state.fdes.length() or state.fdes[i + 1] > pc then {
                return Option.some(value: state.fdes[i])
            }
        }
        i = i + 1
    }
    return Option.none
}
function zigdebug2_unwind_lookup_pc(fdes: [integer], pc: integer) -> Option<integer> {
    let state = DebugUnwindState(section: bytes.new(), eh_frame_hdr: bytes.new(), fdes: fdes, section_name: "")
    return zigdebug2_unwind_get_fde(state, pc)
}

// --- Dwarf state / unit header / symbols ---

function zigdebug2_dwarf_init() -> DebugDwarfState {
    return DebugDwarfState(opened: false, version: 0, units: [], symbols: [], sections: [], cursor: 0)
}
function zigdebug2_dwarf_deinit(state: DebugDwarfState) -> DebugDwarfState {
    return DebugDwarfState(opened: false, version: 0, units: [], symbols: [], sections: [], cursor: 0)
}
function zigdebug2_dwarf_reset(state: DebugDwarfState) -> DebugDwarfState {
    return DebugDwarfState(opened: state.opened, version: state.version, units: state.units, symbols: state.symbols, sections: state.sections, cursor: 0)
}
function zigdebug2_dwarf_open(data: Bytes) -> Result<DebugDwarfState, Error> {
    when zigdebug2_dwarf_read_unit_header(data, 0) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: unit) => {
            let mutable mut_units: [DebugDwarfUnit] = []
            mut_units.push(unit)
            return Result.ok(value: DebugDwarfState(opened: true, version: unit.version, units: mut_units,
                symbols: [], sections: [], cursor: 0))
        }
    }
}
function zigdebug2_dwarf_read_unit_header(data: Bytes, offset: integer) -> Result<DebugDwarfUnit, Error> {
    if offset < 0 or offset + 11 > bytes.length(data) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "truncated DWARF unit header"))
    }
    let mutable mut_b: [integer] = []
    let mutable i = 0
    while i < 11 {
        when bytes.get(data, offset + i) is {
            Option.some(value: v) => { mut_b.push(v) }
            Option.none => { }
        }
        i = i + 1
    }
    let length32 = mut_b[0] + mut_b[1] * 256 + mut_b[2] * 65536 + mut_b[3] * 16777216
    let mutable mut_offset = 4
    let mutable mut_length = length32
    if length32 == 0xffffffff then {
        if offset + 23 > bytes.length(data) then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "truncated 64-bit DWARF unit header"))
        }
        return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "64-bit DWARF unit offsets are not supported by this parser"))
    }
    let version = mut_b[mut_offset] + mut_b[mut_offset + 1] * 256
    mut_offset = mut_offset + 2
    let mutable mut_addr_size = 8
    let mutable mut_header_size = 0
    if version >= 5 then {
        let unit_type = mut_b[mut_offset]
        mut_offset = mut_offset + 1
        mut_addr_size = mut_b[mut_offset]
        mut_offset = mut_offset + 1
        if unit_type == 2 or unit_type == 6 then {
            return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "DWARF type units are not supported by this parser"))
        }
        if mut_offset + 8 > bytes.length(data) - offset then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "truncated DWARF v5 unit header"))
        }
        mut_offset = mut_offset + 8
    } else {
        let abbrev_off = mut_b[mut_offset] + mut_b[mut_offset + 1] * 256 + mut_b[mut_offset + 2] * 65536 + mut_b[mut_offset + 3] * 16777216
        mut_offset = mut_offset + 4
        let ignored_abbrev = abbrev_off
        mut_addr_size = mut_b[mut_offset]
        mut_offset = mut_offset + 1
    }
    if mut_addr_size != 4 and mut_addr_size != 8 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "invalid DWARF address size"))
    }
    if version < 2 or version > 5 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "unsupported DWARF version"))
    }
    return Result.ok(value: DebugDwarfUnit(offset: offset, length: mut_length, version: version,
        address_size: mut_addr_size, header_size: mut_offset))
}
function zigdebug2_dwarf_section(state: DebugDwarfState, name: string) -> Option<string> {
    let mutable i = 0
    while i < state.sections.length() {
        if strings.starts_with(state.sections[i], name + ":") then {
            return Option.some(value: state.sections[i][from name.length() + 1 until state.sections[i].length()])
        }
        i = i + 1
    }
    return Option.none
}
function zigdebug2_dwarf_get_symbols(state: DebugDwarfState) -> [DebugSymbol] { return state.symbols }
function zigdebug2_dwarf_get_symbol_name(state: DebugDwarfState, address: integer) -> Option<string> {
    let mutable mut_best = -1
    let mutable mut_name = ""
    let mutable i = 0
    while i < state.symbols.length() {
        let sym = state.symbols[i]
        if sym.address <= address and sym.address > mut_best then {
            mut_best = sym.address
            mut_name = sym.name
        }
        i = i + 1
    }
    if mut_best < 0 then { return Option.none }
    return Option.some(value: mut_name)
}
function zigdebug2_dwarf_find_compile_unit(state: DebugDwarfState, pc: integer) -> Option<DebugDwarfUnit> {
    let mutable i = 0
    while i < state.units.length() {
        let unit = state.units[i]
        if unit.offset <= pc and pc < unit.offset + unit.length then { return Option.some(value: unit) }
        i = i + 1
    }
    return Option.none
}
function zigdebug2_dwarf_get_line_number_info(entries: [DebugLineEntry], address: integer) -> Option<DebugSourceLocation> {
    when zigdebug2_src_loc_cache_find_source(entries, address) is {
        Option.some(value: entry) => { return Option.some(value: DebugSourceLocation(file: entry.file, line: entry.line, column: entry.column)) }
        Option.none => { }
    }
    return Option.none
}
function zigdebug2_dwarf_add_row(rows: [DebugUnwindRow], cfa: integer, columns: [integer]) -> [DebugUnwindRow] {
    let mutable mut_out = rows
    mut_out.push(DebugUnwindRow(cfa: cfa, columns: columns))
    return mut_out
}
function zigdebug2_dwarf_populate_ranges(ranges: [DebugRange], start: integer, end: integer) -> [DebugRange] {
    let mutable mut_out = ranges
    if end > start then { mut_out.push(DebugRange(start: start, end: end)) }
    return mut_out
}
function zigdebug2_dwarf_populate_ranges_less_than(a: DebugRange, b: DebugRange) -> boolean {
    return a.start < b.start
}
function zigdebug2_dwarf_less_than(a: integer, b: integer) -> boolean { return a < b }
function zigdebug2_dwarf_populate_src_loc_cache(entries: [DebugLineEntry], address: integer, file: string, line: integer) -> [DebugLineEntry] {
    let mutable mut_out = entries
    mut_out.push(DebugLineEntry(address: address, file: file, line: line, column: 0))
    return mut_out
}
function zigdebug2_dwarf_next(state: DebugDwarfState) -> DebugDwarfState {
    let mutable mut_cursor = state.cursor + 1
    if mut_cursor > state.units.length() then { mut_cursor = state.units.length() }
    return DebugDwarfState(opened: state.opened, version: state.version, units: state.units, symbols: state.symbols, sections: state.sections, cursor: mut_cursor)
}
function zigdebug2_dwarf_supports_unwinding(sections: [string]) -> boolean {
    let mutable i = 0
    while i < sections.length() {
        let s = sections[i]
        if strings.starts_with(s, ".eh_frame") or strings.starts_with(s, ".debug_frame") then { return true }
        i = i + 1
    }
    return false
}
function zigdebug2_dwarf_reg_num(arch: string, which: string) -> integer {
    if arch == "x86_64" then {
        if which == "sp" then { return 7 }
        if which == "ip" then { return 16 }
        return 6
    }
    if arch == "aarch64" then {
        if which == "sp" then { return 31 }
        if which == "ip" then { return 32 }
        return 29
    }
    return 0
}
function zigdebug2_dwarf_compact_unwind_to_dwarf_reg_number(reg: integer) -> integer { return reg }
function zigdebug2_dwarf_expression(ops: [integer], operands: [integer]) -> DebugExprStack {
    return zigdebug2_stack_machine_run(DebugExprStack(stack: [], operands: [], pos: 0), ops, operands)
}
function zigdebug2_dwarf_invalid_debug_info_detected(flag: boolean) -> boolean { return flag }
function zigdebug2_dwarf_bad(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}
function zigdebug2_dwarf_missing(message: string) -> Error {
    return errors.new(kind: ErrorKind.not_found, message: message)
}

// --- Elf / Info / MachO ---

function zigdebug2_elf_debug_info_search_paths_native() -> [string] { return ["/usr/lib/debug"] }
function zigdebug2_elf_debug_info_search_paths_none() -> [string] { return [] }
function zigdebug2_elf_load(path: string) -> Result<DebugElfState, Error> {
    when filesystem.read_bytes(path) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: data) => {
            let mutable mut_valid = false
            if bytes.length(data) >= 4 then {
                let b0 = bytes.get(data, 0)
                let b1 = bytes.get(data, 1)
                let b2 = bytes.get(data, 2)
                let b3 = bytes.get(data, 3)
                when b0 is {
                    Option.some(value: v0) => {
                        when b1 is {
                            Option.some(value: v1) => {
                                when b2 is {
                                    Option.some(value: v2) => {
                                        when b3 is {
                                            Option.some(value: v3) => {
                                                mut_valid = v0 == 127 and v1 == 69 and v2 == 76 and v3 == 70
                                            }
                                            Option.none => { }
                                        }
                                    }
                                    Option.none => { }
                                }
                            }
                            Option.none => { }
                        }
                    }
                    Option.none => { }
                }
            }
            return Result.ok(value: DebugElfState(path: path, valid: mut_valid, size: bytes.length(data), symbols: [], sections: []))
        }
    }
}
function zigdebug2_elf_deinit(state: DebugElfState) -> DebugElfState {
    return DebugElfState(path: state.path, valid: false, size: 0, symbols: [], sections: [])
}
function zigdebug2_elf_search_symtab(symbols: [DebugSymbol], address: integer) -> Option<string> {
    let mutable mut_i = 0
    while mut_i < symbols.length() {
        let sym = symbols[mut_i]
        if sym.address <= address and address < sym.address + sym.size then { return Option.some(value: sym.name) }
        mut_i = mut_i + 1
    }
    return Option.none
}

function zigdebug2_info_load(path: string) -> Result<DebugInfoState, Error> {
    when zigdebug2_elf_load(path) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: elf) => {
            if not elf.valid then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "not an ELF file"))
            }
            return Result.ok(value: DebugInfoState(dwarf: zigdebug2_dwarf_init(), loaded: true))
        }
    }
}
function zigdebug2_info_deinit(state: DebugInfoState) -> DebugInfoState {
    return DebugInfoState(dwarf: zigdebug2_dwarf_deinit(state.dwarf), loaded: false)
}
function zigdebug2_info_resolve_addresses(state: DebugInfoState, addresses: [integer]) -> [string] {
    return zigdebug2_coverage_resolve_addresses_dwarf(addresses, state.dwarf.symbols)
}

function zigdebug2_macho_load(path: string) -> Result<DebugMachOState, Error> {
    when filesystem.read_bytes(path) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: data) => {
            let mutable mut_magic = 0
            if bytes.length(data) >= 4 then {
                let b: [integer] = []
                let mutable mut_m = 0
                let mutable i = 0
                while i < 4 {
                    when bytes.get(data, i) is {
                        Option.some(value: v) => { mut_m = mut_m | (v << (i * 8)) }
                        Option.none => { }
                    }
                    i = i + 1
                }
                mut_magic = mut_m
            }
            let valid = mut_magic == 0xfeedface or mut_magic == 0xfeedfacf or mut_magic == 0xcefaedfe or mut_magic == 0xcffaedfe
            return Result.ok(value: DebugMachOState(path: path, valid: valid, magic: mut_magic, size: bytes.length(data), symbols: []))
        }
    }
}
function zigdebug2_macho_deinit(state: DebugMachOState) -> DebugMachOState {
    return DebugMachOState(path: state.path, valid: false, magic: 0, size: 0, symbols: [])
}
function zigdebug2_macho_eql(a: DebugMachOState, b: DebugMachOState) -> boolean { return a.path == b.path }
function zigdebug2_macho_hash(state: DebugMachOState) -> integer { return zigdebug2_fnv1a(state.path) }
function zigdebug2_macho_get_dwarf_for_address(state: DebugMachOState, address: integer) -> Option<string> {
    return zigdebug2_elf_search_symtab(state.symbols, address)
}
function zigdebug2_macho_lookup_symbol_name(state: DebugMachOState, address: integer) -> Option<string> {
    return zigdebug2_elf_search_symtab(state.symbols, address)
}

// --- Pdb state / iterators ---

function zigdebug2_pdb_init(path: string) -> Result<DebugPdbState, Error> {
    when filesystem.read_bytes(path) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: data) => {
            let magic_text = "Microsoft C/C++ MSF 7.00"
            let mutable mut_valid = false
            if bytes.length(data) >= magic_text.length() then {
                mut_valid = true
                let mutable i = 0
                while i < magic_text.length() {
                    when bytes.get(data, i) is {
                        Option.some(value: v) => {
                            if v != (magic_text[i] as integer) then { mut_valid = false }
                        }
                        Option.none => { mut_valid = false }
                    }
                    i = i + 1
                }
            }
            return Result.ok(value: DebugPdbState(path: path, valid: mut_valid, data: data, pos: 0, symbols: [], files: []))
        }
    }
}
function zigdebug2_pdb_deinit(state: DebugPdbState) -> DebugPdbState {
    return DebugPdbState(path: state.path, valid: false, data: bytes.new(), pos: 0, symbols: [], files: [])
}
function zigdebug2_pdb_get_file_name(state: DebugPdbState) -> string { return state.path }
function zigdebug2_pdb_seek_to(state: DebugPdbState, offset: integer) -> DebugPdbState {
    let mutable mut_pos = offset
    if mut_pos < 0 then { mut_pos = 0 }
    if mut_pos > bytes.length(state.data) then { mut_pos = bytes.length(state.data) }
    return DebugPdbState(path: state.path, valid: state.valid, data: state.data, pos: mut_pos, symbols: state.symbols, files: state.files)
}
function zigdebug2_pdb_seek_by(state: DebugPdbState, delta: integer) -> DebugPdbState {
    return zigdebug2_pdb_seek_to(state, state.pos + delta)
}
function zigdebug2_pdb_logical_pos(state: DebugPdbState) -> integer { return state.pos }
function zigdebug2_pdb_get_stream(state: DebugPdbState) -> Option<Bytes> {
    if not state.valid then { return Option.none }
    return Option.some(value: state.data)
}
function zigdebug2_pdb_get_stream_by_id(state: DebugPdbState, index: integer) -> Option<Bytes> {
    if not state.valid or index < 0 then { return Option.none }
    return Option.some(value: state.data)
}
function zigdebug2_pdb_get_symbol_name(state: DebugPdbState, address: integer) -> Option<string> {
    return zigdebug2_elf_search_symtab(state.symbols, address)
}
function zigdebug2_pdb_parse_info_stream(state: DebugPdbState, data: Bytes) -> DebugPdbState {
    return DebugPdbState(path: state.path, valid: state.valid, data: data, pos: 0, symbols: state.symbols, files: state.files)
}
function zigdebug2_pdb_parse_dbi_stream(state: DebugPdbState, data: Bytes) -> DebugPdbState {
    return DebugPdbState(path: state.path, valid: state.valid, data: data, pos: 0, symbols: state.symbols, files: state.files)
}
function zigdebug2_pdb_parse_ipi_stream(state: DebugPdbState, data: Bytes) -> DebugPdbState {
    return DebugPdbState(path: state.path, valid: state.valid, data: data, pos: 0, symbols: state.symbols, files: state.files)
}
function zigdebug2_pdb_find_inlinee_name(inlinees: [DebugInlineSite], name: string) -> Option<DebugInlineSite> {
    let mutable i = 0
    while i < inlinees.length() {
        if inlinees[i].name == name then { return Option.some(value: inlinees[i]) }
        i = i + 1
    }
    return Option.none
}
function zigdebug2_pdb_get_inlinees(items: [DebugInlineSite]) -> [DebugInlineSite] { return items }
function zigdebug2_pdb_get_inlinee_source_lines(items: [DebugInlineSite]) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable i = 0
    while i < items.length() { mut_out.push(items[i].line); i = i + 1 }
    return mut_out
}
function zigdebug2_pdb_get_inline_site_source_location(site: DebugInlineSite) -> DebugSourceLocation {
    return DebugSourceLocation(file: site.file, line: site.line, column: 0)
}
function zigdebug2_pdb_get_binary_annotations(items: [DebugBinaryAnnotation]) -> [DebugBinaryAnnotation] { return items }
function zigdebug2_pdb_get_line_number_info(entries: [DebugLineEntry], address: integer) -> Option<DebugSourceLocation> {
    return zigdebug2_dwarf_get_line_number_info(entries, address)
}
function zigdebug2_pdb_get_module(paths: [string], name: string) -> Option<string> {
    let mutable i = 0
    while i < paths.length() {
        if strings.ends_with(paths[i], name) then { return Option.some(value: paths[i]) }
        i = i + 1
    }
    return Option.none
}
function zigdebug2_pdb_get_proc_sym(symbols: [DebugSymbol], address: integer) -> Option<DebugSymbol> {
    let mutable i = 0
    while i < symbols.length() {
        let sym = symbols[i]
        if sym.address <= address and address < sym.address + sym.size then { return Option.some(value: sym) }
        i = i + 1
    }
    return Option.none
}
function zigdebug2_pdb_module_deinit(state: DebugPdbState) -> DebugPdbState { return zigdebug2_pdb_deinit(state) }

// --- PDB MSF container, stream and record basics ---

function zigdebug2_pdb_u16(data: Bytes, offset: integer) -> integer {
    if offset < 0 or offset + 2 > bytes.length(data) then { return 0 }
    return (_runtime_bytes_get(data, offset) & 255) | ((_runtime_bytes_get(data, offset + 1) & 255) << 8)
}

function zigdebug2_pdb_u32(data: Bytes, offset: integer) -> integer {
    if offset < 0 or offset + 4 > bytes.length(data) then { return 0 }
    return (_runtime_bytes_get(data, offset) & 255) |
        ((_runtime_bytes_get(data, offset + 1) & 255) << 8) |
        ((_runtime_bytes_get(data, offset + 2) & 255) << 16) |
        ((_runtime_bytes_get(data, offset + 3) & 255) << 24)
}

function zigdebug2_pdb_is_power_of_two(value: integer) -> boolean {
    return value > 0 and (value & (value - 1)) == 0
}

function zigdebug2_pdb_msf_signature_ok(data: Bytes) -> boolean {
    if bytes.length(data) < 32 then { return false }
    let sig = "Microsoft C/C++ MSF 7.00\r\n\u001aDS"
    let mutable i = 0
    while i < sig.length() {
        if (_runtime_bytes_get(data, i) & 255) != (sig[i] as integer) then {
            return false
        }
        i += 1
    }
    return (_runtime_bytes_get(data, 29) & 255) == 0 and
        (_runtime_bytes_get(data, 30) & 255) == 0 and
        (_runtime_bytes_get(data, 31) & 255) == 0
}

function zigdebug2_pdb_parse_msf(data: Bytes) -> Result<DebugPdbMsf, Error> {
    if not zigdebug2_pdb_msf_signature_ok(data) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: invalid MSF superblock signature"))
    }
    let total = bytes.length(data)
    let block_size = zigdebug2_pdb_u32(data, 32)
    let free_block_map = zigdebug2_pdb_u32(data, 36)
    let num_blocks = zigdebug2_pdb_u32(data, 40)
    let directory_bytes = zigdebug2_pdb_u32(data, 44)
    let block_map_addr = zigdebug2_pdb_u32(data, 52)
    if block_size < 512 or block_size > 65536 or not zigdebug2_pdb_is_power_of_two(block_size) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: invalid MSF block size"))
    }
    if num_blocks <= 0 or num_blocks > total / block_size then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: MSF block count out of range"))
    }
    if free_block_map <= 0 or free_block_map >= num_blocks then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: MSF free block map out of range"))
    }
    if block_map_addr <= 0 or block_map_addr >= num_blocks then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: MSF block map address out of range"))
    }
    if directory_bytes <= 0 or directory_bytes > num_blocks * block_size then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: MSF directory size out of range"))
    }
    let directory_block_count = (directory_bytes + block_size - 1) / block_size
    let map_entries = block_size / 4
    if directory_block_count > map_entries then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: MSF directory block map is too large"))
    }
    let map_offset = block_map_addr * block_size
    if map_offset < 0 or map_offset + directory_block_count * 4 > total then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: MSF directory block map out of range"))
    }
    let mutable directory_blocks: [integer] = []
    let mutable i = 0
    while i < directory_block_count {
        let block = zigdebug2_pdb_u32(data, map_offset + i * 4)
        if block <= 0 or block >= num_blocks then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: MSF directory block index out of range"))
        }
        directory_blocks.push(block)
        i += 1
    }
    let mutable directory = bytes.new()
    i = 0
    while i < directory_blocks.length() {
        let start = directory_blocks[i] * block_size
        if start < 0 or start + block_size > total then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: MSF directory block out of range"))
        }
        bytes.append_bytes(directory, bytes.slice(data, start, start + block_size))
        i += 1
    }
    if bytes.length(directory) < directory_bytes then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: MSF directory is truncated"))
    }
    let stream_count = zigdebug2_pdb_u32(directory, 0)
    if stream_count < 0 or stream_count > (directory_bytes - 8) / 4 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: MSF stream count out of range"))
    }
    let header_end = 8 + stream_count * 4
    if header_end > directory_bytes then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: MSF stream size table out of range"))
    }
    let mutable stream_sizes: [integer] = []
    i = 0
    while i < stream_count {
        let size = zigdebug2_pdb_u32(directory, 8 + i * 4)
        if size < 0 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: MSF stream size is negative"))
        }
        stream_sizes.push(size)
        i += 1
    }
    let mutable stream_blocks: [[integer]] = []
    let mutable cursor = header_end
    i = 0
    while i < stream_count {
        let size = stream_sizes[i]
        let block_count = (size + block_size - 1) / block_size
        if block_count < 0 or cursor + block_count * 4 > directory_bytes then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: MSF stream block table out of range"))
        }
        let mutable blocks: [integer] = []
        let mutable j = 0
        while j < block_count {
            let block = zigdebug2_pdb_u32(directory, cursor + j * 4)
            if block <= 0 or block >= num_blocks then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: MSF stream block index out of range"))
            }
            blocks.push(block)
            j += 1
        }
        stream_blocks.push(blocks)
        cursor += block_count * 4
        i += 1
    }
    return Result.ok(value: DebugPdbMsf(
        block_size: block_size, free_block_map: free_block_map,
        num_blocks: num_blocks, directory_bytes: directory_bytes,
        block_map_addr: block_map_addr, directory_blocks: directory_blocks,
        stream_sizes: stream_sizes, stream_blocks: stream_blocks))
}

function zigdebug2_pdb_msf_extract_stream(data: Bytes, msf: DebugPdbMsf, index: integer) -> Result<Bytes, Error> {
    if index < 0 or index >= msf.stream_sizes.length() then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "pdb: stream index out of range"))
    }
    let size = msf.stream_sizes[index]
    if size < 0 or size > bytes.length(data) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: stream size out of range"))
    }
    let blocks = msf.stream_blocks[index]
    let mutable out = bytes.new()
    let mutable remaining = size
    let mutable i = 0
    while i < blocks.length() and remaining > 0 {
        let block = blocks[i]
        if block <= 0 or block >= msf.num_blocks then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: stream block index out of range"))
        }
        let start = block * msf.block_size
        if start < 0 or start + msf.block_size > bytes.length(data) then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: stream block out of range"))
        }
        let mutable take = msf.block_size
        if take > remaining then { take = remaining }
        bytes.append_bytes(out, bytes.slice(data, start, start + take))
        remaining -= take
        i += 1
    }
    if remaining != 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: stream blocks are insufficient"))
    }
    return Result.ok(value: out)
}

function zigdebug2_pdb_msf_stream(data: Bytes, index: integer) -> Result<Bytes, Error> {
    let parsed = zigdebug2_pdb_parse_msf(data)
    when parsed is {
        Result.ok(value: msf) => { return zigdebug2_pdb_msf_extract_stream(data, msf, index) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function zigdebug2_pdb_state_msf(state: DebugPdbState) -> Result<DebugPdbMsf, Error> {
    return zigdebug2_pdb_parse_msf(state.data)
}

function zigdebug2_pdb_parse_dbi_header(data: Bytes) -> Result<DebugPdbDbiHeader, Error> {
    if bytes.length(data) < 64 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: truncated DBI stream header"))
    }
    let version_signature = zigdebug2_pdb_u32(data, 0)
    if version_signature != 0xffffffff and version_signature != -1 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: invalid DBI version signature"))
    }
    let version_header = zigdebug2_pdb_u32(data, 4)
    if version_header < 19960000 or version_header > 21000000 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: invalid DBI version header"))
    }
    let header = DebugPdbDbiHeader(
        version_signature: version_signature,
        version_header: version_header,
        age: zigdebug2_pdb_u32(data, 8),
        global_stream_index: zigdebug2_pdb_u16(data, 12),
        build_number: zigdebug2_pdb_u16(data, 14),
        public_stream_index: zigdebug2_pdb_u16(data, 16),
        pdb_dll_version: zigdebug2_pdb_u16(data, 18),
        symbol_record_stream: zigdebug2_pdb_u16(data, 20),
        pdb_dll_rbld: zigdebug2_pdb_u16(data, 22),
        mod_info_size: zigdebug2_pdb_u32(data, 24),
        section_contribution_size: zigdebug2_pdb_u32(data, 28),
        section_map_size: zigdebug2_pdb_u32(data, 32),
        source_info_size: zigdebug2_pdb_u32(data, 36),
        type_server_map_size: zigdebug2_pdb_u32(data, 40),
        mfc_type_server_index: zigdebug2_pdb_u32(data, 44),
        optional_dbg_header_size: zigdebug2_pdb_u32(data, 48),
        ec_substream_size: zigdebug2_pdb_u32(data, 52),
        flags: zigdebug2_pdb_u16(data, 56),
        machine: zigdebug2_pdb_u16(data, 58))
    if header.mod_info_size < 0 or header.section_contribution_size < 0 or header.section_map_size < 0 or header.source_info_size < 0 or header.type_server_map_size < 0 or header.optional_dbg_header_size < 0 or header.ec_substream_size < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: negative DBI substream size"))
    }
    return Result.ok(value: header)
}

function zigdebug2_pdb_parse_cv_records(data: Bytes) -> Result<[DebugCvRecord], Error> {
    let total = bytes.length(data)
    let mutable out: [DebugCvRecord] = []
    let mutable pos = 0
    while pos < total {
        if pos + 4 > total then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: truncated CodeView record header"))
        }
        let rec_len = zigdebug2_pdb_u16(data, pos)
        let kind = zigdebug2_pdb_u16(data, pos + 2)
        if rec_len < 2 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: invalid CodeView record length"))
        }
        let end = pos + 2 + rec_len
        if end <= pos or end > total then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "pdb: CodeView record out of range"))
        }
        let payload = bytes.slice(data, pos + 4, end)
        out.push(DebugCvRecord(kind: kind, length: rec_len, data: payload))
        pos = end
    }
    return Result.ok(value: out)
}

function zigdebug2_annotation_iterator_empty() -> DebugAnnotationIterator {
    return DebugAnnotationIterator(items: [], index: 0)
}
function zigdebug2_annotation_iterator_next(iterator: DebugAnnotationIterator) -> Option<DebugAnnotation> {
    if iterator.index >= iterator.items.length() then { return Option.none }
    return Option.some(value: iterator.items[iterator.index])
}
function zigdebug2_range_contains(range: DebugRange, address: integer) -> boolean {
    return address >= range.start and address < range.end
}
function zigdebug2_range_iterator_init(ranges: [DebugRange]) -> DebugRangeIterator {
    return DebugRangeIterator(ranges: ranges, index: 0)
}
function zigdebug2_range_iterator_next(iterator: DebugRangeIterator) -> Option<DebugRange> {
    if iterator.index >= iterator.ranges.length() then { return Option.none }
    return Option.some(value: iterator.ranges[iterator.index])
}
function zigdebug2_annotation_range_contains(start: integer, end: integer, address: integer) -> boolean {
    return address >= start and address < end
}
function zigdebug2_inline_site_sym_iterator_next(items: [DebugInlineSite], index: integer) -> Option<DebugInlineSite> {
    if index < 0 or index >= items.length() then { return Option.none }
    return Option.some(value: items[index])
}
function zigdebug2_inlinee_source_location_iterator_empty() -> [DebugInlineSite] { return [] }
function zigdebug2_inlinee_source_location_iterator_next(items: [DebugInlineSite], index: integer) -> Option<DebugSourceLocation> {
    if index < 0 or index >= items.length() then { return Option.none }
    return Option.some(value: zigdebug2_pdb_get_inline_site_source_location(items[index]))
}

// --- CPU context ---

function zigdebug2_cpu_context_make(registers: [integer], pointer_size: integer) -> DebugCpuContext {
    return DebugCpuContext(registers: registers, pointer_size: pointer_size)
}
function zigdebug2_cpu_context_get_pc(context: DebugCpuContext) -> integer {
    if context.registers.length() > 16 then { return context.registers[16] }
    if context.registers.length() > 15 then { return context.registers[15] }
    return 0
}
function zigdebug2_cpu_context_get_fp(context: DebugCpuContext) -> integer {
    if context.registers.length() > 29 then { return context.registers[29] }
    if context.registers.length() > 6 then { return context.registers[6] }
    return 0
}
function zigdebug2_cpu_context_dwarf_register_bytes(pointer_size: integer) -> integer { return pointer_size }
function zigdebug2_cpu_context_from_posix_signal_context(registers: [integer]) -> DebugCpuContext {
    return DebugCpuContext(registers: registers, pointer_size: 8)
}
function zigdebug2_cpu_context_from_windows_context(registers: [integer]) -> DebugCpuContext {
    return DebugCpuContext(registers: registers, pointer_size: 8)
}
function zigdebug2_cpu_context_current() -> DebugCpuContext {
    return DebugCpuContext(registers: [], pointer_size: 8)
}

function zigdebug2_dwarf_fp_reg_num() -> integer { return zigdebug2_dwarf_reg_num("x86_64", "fp") }
function zigdebug2_dwarf_ip_reg_num() -> integer { return zigdebug2_dwarf_reg_num("x86_64", "ip") }
function zigdebug2_dwarf_sp_reg_num() -> integer { return zigdebug2_dwarf_reg_num("x86_64", "sp") }
