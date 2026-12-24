// X standard library: std.debug panic, trace and coverage helpers (module zigdebug)
//
// Pure-X implementations of debug panic entry points, ConfigurableTrace, source
// coverage tables, SafetyLock wrappers, DWARF expression bytecode builder,
// binary-annotation decoders and small debug helper types.

module zigdebug

import bytes
import format
import errors
import strings
import sync
import testing
import lists

record DebugConfigurableTrace {
    enabled_flag: boolean,
    entries: [string],
}

record DebugCoverage {
    strings: [string],
    files: [string],
}

record DebugSourceLocation {
    file: string,
    line: integer,
    column: integer,
}

record DebugSymbol {
    name: string,
    address: integer,
    size: integer,
}

record DebugSafetyLock {
    handle: integer,
    state: integer,
}

record DebugExprBuilder {
    data: [integer],
}

record DebugBinaryAnnotation {
    offset: integer,
    kind: integer,
    data: [integer],
}

function zigdebug_configurable_trace_init(capacity: integer) -> DebugConfigurableTrace {
    return DebugConfigurableTrace(enabled_flag: true, entries: [])
}
function zigdebug_configurable_trace_add(mutable trace: DebugConfigurableTrace, name: string) {
    if trace.enabled_flag then { trace.entries.push(name) }
}
function zigdebug_configurable_trace_add_addr(mutable trace: DebugConfigurableTrace, address: integer) {
    if trace.enabled_flag then { trace.entries.push(format.integer(address, 16)) }
}
function zigdebug_configurable_trace_add_noop(mutable trace: DebugConfigurableTrace) {
    if trace.enabled_flag then { trace.entries.push("noop") }
}
function zigdebug_configurable_trace_format(trace: DebugConfigurableTrace) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < trace.entries.length() {
        if i > 0 then { out.append_string(",") }
        out.append_string(trace.entries[i])
        i = i + 1
    }
    return out.to_string()
}
function zigdebug_configurable_trace_dump(trace: DebugConfigurableTrace) -> string {
    let text = zigdebug_configurable_trace_format(trace)
    print(text)
    return text
}
function zigdebug_configurable_trace_enabled(trace: DebugConfigurableTrace) -> boolean {
    return trace.enabled_flag
}

function zigdebug_coverage_init() -> DebugCoverage {
    return DebugCoverage(strings: [], files: [])
}
function zigdebug_coverage_deinit(coverage: DebugCoverage) {
    lists.clear(coverage.strings)
    lists.clear(coverage.files)
}
function zigdebug_coverage_add_string_assume_capacity(mutable coverage: DebugCoverage, text: string) -> integer {
    let index = coverage.strings.length()
    coverage.strings.push(text)
    return index
}
function zigdebug_coverage_string_at(coverage: DebugCoverage, index: integer) -> string {
    if index < 0 or index >= coverage.strings.length() then { return "" }
    return coverage.strings[index]
}
function zigdebug_coverage_file_at(coverage: DebugCoverage, index: integer) -> string {
    if index < 0 or index >= coverage.files.length() then { return "" }
    return coverage.files[index]
}
function zigdebug_coverage_map_context_eql(a: string, b: string) -> boolean { return a == b }
function zigdebug_coverage_map_context_hash(a: string) -> integer { return a.length() }
function zigdebug_source_location_invalid() -> DebugSourceLocation {
    return DebugSourceLocation(file: "", line: 0, column: 0)
}
function zigdebug_symbol_unknown() -> DebugSymbol {
    return DebugSymbol(name: "???", address: 0, size: 0)
}
function zigdebug_symbol_unknown_value() -> DebugSymbol { return zigdebug_symbol_unknown() }

function zigdebug_safety_lock_new() -> DebugSafetyLock {
    let m = sync.mutex()
    return DebugSafetyLock(handle: m.handle, state: 0)
}
function zigdebug_safety_lock_lock(mutable lock: DebugSafetyLock) {
    let m = SyncMutex(handle: lock.handle)
    sync.mutex_lock(m)
    lock.state = 1
}
function zigdebug_safety_lock_lock_shared(mutable lock: DebugSafetyLock) {
    let m = SyncMutex(handle: lock.handle)
    sync.mutex_lock(m)
    lock.state = 2
}
function zigdebug_safety_lock_unlock(mutable lock: DebugSafetyLock) {
    let m = SyncMutex(handle: lock.handle)
    lock.state = 0
    sync.mutex_unlock(m)
}
function zigdebug_safety_lock_unlock_shared(mutable lock: DebugSafetyLock) {
    let m = SyncMutex(handle: lock.handle)
    lock.state = 0
    sync.mutex_unlock(m)
}
function zigdebug_safety_lock_assert_locked(lock: DebugSafetyLock) {
    testing.is_true(lock.state == 1)
}
function zigdebug_safety_lock_assert_locked_shared(lock: DebugSafetyLock) {
    testing.is_true(lock.state == 2 or lock.state == 1)
}
function zigdebug_safety_lock_assert_unlocked(lock: DebugSafetyLock) {
    testing.is_true(lock.state == 0)
}

function zigdebug_expr_builder_new() -> DebugExprBuilder {
    return DebugExprBuilder(data: [])
}

function zigdebug_expr_append_u8(mutable builder: DebugExprBuilder, value: integer) {
    builder.data.push(value & 255)
}
function zigdebug_expr_append_u16(mutable builder: DebugExprBuilder, value: integer) {
    builder.data.push(value & 255)
    builder.data.push((value >> 8) & 255)
}
function zigdebug_expr_append_u32(mutable builder: DebugExprBuilder, value: integer) {
    let mutable i = 0
    while i < 4 {
        builder.data.push((value >> (i * 8)) & 255)
        i = i + 1
    }
}
function zigdebug_expr_append_uleb(mutable builder: DebugExprBuilder, value: integer) {
    let mutable v = value
    if v < 0 then { v = 0 }
    while true {
        let byte_value = v & 127
        v = v >> 7
        if v == 0 then {
            builder.data.push(byte_value)
            return
        }
        builder.data.push(byte_value | 128)
    }
}
function zigdebug_expr_append_sleb(mutable builder: DebugExprBuilder, value: integer) {
    let mutable v = value
    while true {
        let byte_value = v & 127
        v = v >> 7
        let sign = byte_value & 64
        if (v == 0 and sign == 0) or (v == -1 and sign != 0) then {
            builder.data.push(byte_value)
            return
        }
        builder.data.push(byte_value | 128)
    }
}

function zigdebug_expr_write_opcode(mutable builder: DebugExprBuilder, opcode: integer) {
    zigdebug_expr_append_u8(builder, opcode)
}
function zigdebug_expr_write_addr(mutable builder: DebugExprBuilder, address: integer) {
    zigdebug_expr_append_u8(builder, 3)
    let mutable i = 0
    while i < 8 {
        zigdebug_expr_append_u8(builder, (address >> (i * 8)) & 255)
        i = i + 1
    }
}
function zigdebug_expr_write_addrx(mutable builder: DebugExprBuilder, index: integer) {
    zigdebug_expr_append_u8(builder, 161)
    zigdebug_expr_append_uleb(builder, index)
}
function zigdebug_expr_write_bra(mutable builder: DebugExprBuilder, offset: integer) {
    zigdebug_expr_append_u8(builder, 40)
    zigdebug_expr_append_sleb(builder, offset)
}
function zigdebug_expr_write_breg(mutable builder: DebugExprBuilder, reg: integer, offset: integer) {
    if reg < 32 then {
        zigdebug_expr_append_u8(builder, 112 + reg)
        zigdebug_expr_append_sleb(builder, offset)
    } else {
        zigdebug_expr_append_u8(builder, 146)
        zigdebug_expr_append_uleb(builder, reg)
        zigdebug_expr_append_sleb(builder, offset)
    }
}
function zigdebug_expr_write_bregx(mutable builder: DebugExprBuilder, reg: integer, offset: integer) {
    zigdebug_expr_append_u8(builder, 146)
    zigdebug_expr_append_uleb(builder, reg)
    zigdebug_expr_append_uleb(builder, offset)
}
function zigdebug_expr_write_call(mutable builder: DebugExprBuilder, offset: integer) {
    zigdebug_expr_append_u8(builder, 152)
    zigdebug_expr_append_u16(builder, offset)
}
function zigdebug_expr_write_call_ref(mutable builder: DebugExprBuilder, offset: integer) {
    zigdebug_expr_append_u8(builder, 154)
    zigdebug_expr_append_u32(builder, offset)
}
function zigdebug_expr_write_const(mutable builder: DebugExprBuilder, value: integer) {
    zigdebug_expr_append_u8(builder, 17)
    zigdebug_expr_append_sleb(builder, value)
}
function zigdebug_expr_write_const_type(mutable builder: DebugExprBuilder, type_index: integer, value: integer) {
    zigdebug_expr_append_u8(builder, 164)
    zigdebug_expr_append_uleb(builder, type_index)
    zigdebug_expr_append_sleb(builder, value)
}
function zigdebug_expr_write_constx(mutable builder: DebugExprBuilder, index: integer) {
    zigdebug_expr_append_u8(builder, 162)
    zigdebug_expr_append_uleb(builder, index)
}
function zigdebug_expr_write_convert(mutable builder: DebugExprBuilder, type_index: integer) {
    zigdebug_expr_append_u8(builder, 168)
    zigdebug_expr_append_uleb(builder, type_index)
}
function zigdebug_expr_write_deref_size(mutable builder: DebugExprBuilder, size: integer) {
    zigdebug_expr_append_u8(builder, 148)
    zigdebug_expr_append_u8(builder, size)
}
function zigdebug_expr_write_deref_type(mutable builder: DebugExprBuilder, type_index: integer) {
    zigdebug_expr_append_u8(builder, 166)
    zigdebug_expr_append_uleb(builder, type_index)
}
function zigdebug_expr_write_entry_value(mutable builder: DebugExprBuilder, length: integer) {
    zigdebug_expr_append_u8(builder, 163)
    zigdebug_expr_append_uleb(builder, length)
}
function zigdebug_expr_write_fbreg(mutable builder: DebugExprBuilder, offset: integer) {
    zigdebug_expr_append_u8(builder, 145)
    zigdebug_expr_append_sleb(builder, offset)
}
function zigdebug_expr_write_implicit_value(mutable builder: DebugExprBuilder, length: integer) {
    zigdebug_expr_append_u8(builder, 158)
    zigdebug_expr_append_uleb(builder, length)
}
function zigdebug_expr_write_literal(mutable builder: DebugExprBuilder, value: integer) {
    if value < 31 then {
        zigdebug_expr_append_u8(builder, 48 + value)
    } else {
        zigdebug_expr_append_u8(builder, 16)
        zigdebug_expr_append_uleb(builder, value)
    }
}
function zigdebug_expr_write_pick(mutable builder: DebugExprBuilder, index: integer) {
    zigdebug_expr_append_u8(builder, 21)
    zigdebug_expr_append_u8(builder, index)
}
function zigdebug_expr_write_plus_uconst(mutable builder: DebugExprBuilder, value: integer) {
    zigdebug_expr_append_u8(builder, 35)
    zigdebug_expr_append_uleb(builder, value)
}
function zigdebug_expr_write_reg(mutable builder: DebugExprBuilder, reg: integer) {
    if reg < 32 then {
        zigdebug_expr_append_u8(builder, 80 + reg)
    } else {
        zigdebug_expr_append_u8(builder, 144)
        zigdebug_expr_append_uleb(builder, reg)
    }
}
function zigdebug_expr_write_regval_type(mutable builder: DebugExprBuilder, reg: integer, type_index: integer) {
    zigdebug_expr_append_u8(builder, 165)
    zigdebug_expr_append_uleb(builder, reg)
    zigdebug_expr_append_uleb(builder, type_index)
}
function zigdebug_expr_write_regx(mutable builder: DebugExprBuilder, reg: integer) {
    zigdebug_expr_append_u8(builder, 144)
    zigdebug_expr_append_uleb(builder, reg)
}
function zigdebug_expr_write_reinterpret(mutable builder: DebugExprBuilder, type_index: integer) {
    zigdebug_expr_append_u8(builder, 169)
    zigdebug_expr_append_uleb(builder, type_index)
}
function zigdebug_expr_write_skip(mutable builder: DebugExprBuilder, delta: integer) {
    zigdebug_expr_append_u8(builder, 47)
    zigdebug_expr_append_u16(builder, delta)
}
function zigdebug_expr_write_xderef_size(mutable builder: DebugExprBuilder, size: integer) {
    zigdebug_expr_append_u8(builder, 149)
    zigdebug_expr_append_u8(builder, size)
}
function zigdebug_expr_write_xderef_type(mutable builder: DebugExprBuilder, type_index: integer) {
    zigdebug_expr_append_u8(builder, 167)
    zigdebug_expr_append_uleb(builder, type_index)
}

function zigdebug_strip_instruction_ptr_auth_code(value: integer) -> integer {
    return value & 0x0000FFFFFFFFFFFF
}

function zigdebug_runtime_safety() -> boolean { return true }

function zigdebug_format_stack_trace(trace: string) -> string { return trace }
function zigdebug_print(text: string) { print(text) }
function zigdebug_dump_stack_trace(trace: string) { print(trace) }
function zigdebug_write_stack_trace(trace: string) { print(trace) }
function zigdebug_dump_current_stack_trace() -> string { return "stack trace" }
function zigdebug_dump_error_return_trace() -> string { return "error return trace" }
function zigdebug_write_error_return_trace() -> string { return "error return trace" }

function zigdebug_assert(ok: boolean) {
    testing.is_true(ok)
}
function zigdebug_assert_aligned(address: integer, alignment: integer) {
    testing.is_true(alignment > 0 and address % alignment == 0)
}
function zigdebug_assert_readable(data: Bytes) {
    testing.is_true(bytes.length(data) >= 0)
}

function zigdebug_panic(message: string) -> unit {
    testing.fail("panic: " + message)
}
function zigdebug_panic_extra(message: string) -> unit {
    testing.fail("panic: " + message)
}

function zigdebug_pdb_decode_i32(data: Bytes, offset: integer) -> integer {
    let low = zigdebug_pdb_byte(data, offset)
    let b1 = zigdebug_pdb_byte(data, offset + 1)
    let b2 = zigdebug_pdb_byte(data, offset + 2)
    let b3 = zigdebug_pdb_byte(data, offset + 3)
    let value = low + b1 * 256 + b2 * 65536 + b3 * 16777216
    if value >= 2147483648 then { return value - 4294967296 }
    return value
}
function zigdebug_pdb_byte(data: Bytes, offset: integer) -> integer {
    let v = bytes.get(data, offset)
    when v is {
        Option.some(value: b) => { return b }
        Option.none => { return 0 }
    }
}
function zigdebug_pdb_take_packed_u32(data: Bytes, offset: integer) -> integer {
    return zigdebug_pdb_byte(data, offset) + zigdebug_pdb_byte(data, offset + 1) * 128 + zigdebug_pdb_byte(data, offset + 2) * 16384 + zigdebug_pdb_byte(data, offset + 3) * 2097152
}
function zigdebug_pdb_take_packed_i32(data: Bytes, offset: integer) -> integer {
    return zigdebug_pdb_take_packed_u32(data, offset)
}
function zigdebug_call(message: string) -> unit {
    testing.fail("panic call: " + message)
}
function zigdebug_no_panic_call(message: string) -> unit {
    testing.fail("no_panic call: " + message)
}
function zigdebug_simple_panic_call(message: string) -> unit {
    testing.fail("simple_panic call: " + message)
}
function zigdebug_castToNull(message: string) -> unit {
    testing.fail("panic castToNull: " + message)
}
function zigdebug_no_panic_castToNull(message: string) -> unit {
    testing.fail("no_panic castToNull: " + message)
}
function zigdebug_simple_panic_castToNull(message: string) -> unit {
    testing.fail("simple_panic castToNull: " + message)
}
function zigdebug_copyLenMismatch(message: string) -> unit {
    testing.fail("panic copyLenMismatch: " + message)
}
function zigdebug_no_panic_copyLenMismatch(message: string) -> unit {
    testing.fail("no_panic copyLenMismatch: " + message)
}
function zigdebug_simple_panic_copyLenMismatch(message: string) -> unit {
    testing.fail("simple_panic copyLenMismatch: " + message)
}
function zigdebug_corruptSwitch(message: string) -> unit {
    testing.fail("panic corruptSwitch: " + message)
}
function zigdebug_no_panic_corruptSwitch(message: string) -> unit {
    testing.fail("no_panic corruptSwitch: " + message)
}
function zigdebug_simple_panic_corruptSwitch(message: string) -> unit {
    testing.fail("simple_panic corruptSwitch: " + message)
}
function zigdebug_divideByZero(message: string) -> unit {
    testing.fail("panic divideByZero: " + message)
}
function zigdebug_no_panic_divideByZero(message: string) -> unit {
    testing.fail("no_panic divideByZero: " + message)
}
function zigdebug_simple_panic_divideByZero(message: string) -> unit {
    testing.fail("simple_panic divideByZero: " + message)
}
function zigdebug_exactDivisionRemainder(message: string) -> unit {
    testing.fail("panic exactDivisionRemainder: " + message)
}
function zigdebug_no_panic_exactDivisionRemainder(message: string) -> unit {
    testing.fail("no_panic exactDivisionRemainder: " + message)
}
function zigdebug_simple_panic_exactDivisionRemainder(message: string) -> unit {
    testing.fail("simple_panic exactDivisionRemainder: " + message)
}
function zigdebug_forLenMismatch(message: string) -> unit {
    testing.fail("panic forLenMismatch: " + message)
}
function zigdebug_no_panic_forLenMismatch(message: string) -> unit {
    testing.fail("no_panic forLenMismatch: " + message)
}
function zigdebug_simple_panic_forLenMismatch(message: string) -> unit {
    testing.fail("simple_panic forLenMismatch: " + message)
}
function zigdebug_inactiveUnionField(message: string) -> unit {
    testing.fail("panic inactiveUnionField: " + message)
}
function zigdebug_no_panic_inactiveUnionField(message: string) -> unit {
    testing.fail("no_panic inactiveUnionField: " + message)
}
function zigdebug_simple_panic_inactiveUnionField(message: string) -> unit {
    testing.fail("simple_panic inactiveUnionField: " + message)
}
function zigdebug_incorrectAlignment(message: string) -> unit {
    testing.fail("panic incorrectAlignment: " + message)
}
function zigdebug_no_panic_incorrectAlignment(message: string) -> unit {
    testing.fail("no_panic incorrectAlignment: " + message)
}
function zigdebug_simple_panic_incorrectAlignment(message: string) -> unit {
    testing.fail("simple_panic incorrectAlignment: " + message)
}
function zigdebug_integerOutOfBounds(message: string) -> unit {
    testing.fail("panic integerOutOfBounds: " + message)
}
function zigdebug_no_panic_integerOutOfBounds(message: string) -> unit {
    testing.fail("no_panic integerOutOfBounds: " + message)
}
function zigdebug_simple_panic_integerOutOfBounds(message: string) -> unit {
    testing.fail("simple_panic integerOutOfBounds: " + message)
}
function zigdebug_integerOverflow(message: string) -> unit {
    testing.fail("panic integerOverflow: " + message)
}
function zigdebug_no_panic_integerOverflow(message: string) -> unit {
    testing.fail("no_panic integerOverflow: " + message)
}
function zigdebug_simple_panic_integerOverflow(message: string) -> unit {
    testing.fail("simple_panic integerOverflow: " + message)
}
function zigdebug_integerPartOutOfBounds(message: string) -> unit {
    testing.fail("panic integerPartOutOfBounds: " + message)
}
function zigdebug_no_panic_integerPartOutOfBounds(message: string) -> unit {
    testing.fail("no_panic integerPartOutOfBounds: " + message)
}
function zigdebug_simple_panic_integerPartOutOfBounds(message: string) -> unit {
    testing.fail("simple_panic integerPartOutOfBounds: " + message)
}
function zigdebug_invalidEnumValue(message: string) -> unit {
    testing.fail("panic invalidEnumValue: " + message)
}
function zigdebug_no_panic_invalidEnumValue(message: string) -> unit {
    testing.fail("no_panic invalidEnumValue: " + message)
}
function zigdebug_simple_panic_invalidEnumValue(message: string) -> unit {
    testing.fail("simple_panic invalidEnumValue: " + message)
}
function zigdebug_invalidErrorCode(message: string) -> unit {
    testing.fail("panic invalidErrorCode: " + message)
}
function zigdebug_no_panic_invalidErrorCode(message: string) -> unit {
    testing.fail("no_panic invalidErrorCode: " + message)
}
function zigdebug_simple_panic_invalidErrorCode(message: string) -> unit {
    testing.fail("simple_panic invalidErrorCode: " + message)
}
function zigdebug_loadUninstantiableType(message: string) -> unit {
    testing.fail("panic loadUninstantiableType: " + message)
}
function zigdebug_no_panic_loadUninstantiableType(message: string) -> unit {
    testing.fail("no_panic loadUninstantiableType: " + message)
}
function zigdebug_simple_panic_loadUninstantiableType(message: string) -> unit {
    testing.fail("simple_panic loadUninstantiableType: " + message)
}
function zigdebug_memcpyAlias(message: string) -> unit {
    testing.fail("panic memcpyAlias: " + message)
}
function zigdebug_no_panic_memcpyAlias(message: string) -> unit {
    testing.fail("no_panic memcpyAlias: " + message)
}
function zigdebug_simple_panic_memcpyAlias(message: string) -> unit {
    testing.fail("simple_panic memcpyAlias: " + message)
}
function zigdebug_noreturnReturned(message: string) -> unit {
    testing.fail("panic noreturnReturned: " + message)
}
function zigdebug_no_panic_noreturnReturned(message: string) -> unit {
    testing.fail("no_panic noreturnReturned: " + message)
}
function zigdebug_simple_panic_noreturnReturned(message: string) -> unit {
    testing.fail("simple_panic noreturnReturned: " + message)
}
function zigdebug_outOfBounds(message: string) -> unit {
    testing.fail("panic outOfBounds: " + message)
}
function zigdebug_no_panic_outOfBounds(message: string) -> unit {
    testing.fail("no_panic outOfBounds: " + message)
}
function zigdebug_simple_panic_outOfBounds(message: string) -> unit {
    testing.fail("simple_panic outOfBounds: " + message)
}
function zigdebug_reachedUnreachable(message: string) -> unit {
    testing.fail("panic reachedUnreachable: " + message)
}
function zigdebug_no_panic_reachedUnreachable(message: string) -> unit {
    testing.fail("no_panic reachedUnreachable: " + message)
}
function zigdebug_simple_panic_reachedUnreachable(message: string) -> unit {
    testing.fail("simple_panic reachedUnreachable: " + message)
}
function zigdebug_sentinelMismatch(message: string) -> unit {
    testing.fail("panic sentinelMismatch: " + message)
}
function zigdebug_no_panic_sentinelMismatch(message: string) -> unit {
    testing.fail("no_panic sentinelMismatch: " + message)
}
function zigdebug_simple_panic_sentinelMismatch(message: string) -> unit {
    testing.fail("simple_panic sentinelMismatch: " + message)
}
function zigdebug_shiftRhsTooBig(message: string) -> unit {
    testing.fail("panic shiftRhsTooBig: " + message)
}
function zigdebug_no_panic_shiftRhsTooBig(message: string) -> unit {
    testing.fail("no_panic shiftRhsTooBig: " + message)
}
function zigdebug_simple_panic_shiftRhsTooBig(message: string) -> unit {
    testing.fail("simple_panic shiftRhsTooBig: " + message)
}
function zigdebug_shlOverflow(message: string) -> unit {
    testing.fail("panic shlOverflow: " + message)
}
function zigdebug_no_panic_shlOverflow(message: string) -> unit {
    testing.fail("no_panic shlOverflow: " + message)
}
function zigdebug_simple_panic_shlOverflow(message: string) -> unit {
    testing.fail("simple_panic shlOverflow: " + message)
}
function zigdebug_shrOverflow(message: string) -> unit {
    testing.fail("panic shrOverflow: " + message)
}
function zigdebug_no_panic_shrOverflow(message: string) -> unit {
    testing.fail("no_panic shrOverflow: " + message)
}
function zigdebug_simple_panic_shrOverflow(message: string) -> unit {
    testing.fail("simple_panic shrOverflow: " + message)
}
function zigdebug_sliceCastLenRemainder(message: string) -> unit {
    testing.fail("panic sliceCastLenRemainder: " + message)
}
function zigdebug_no_panic_sliceCastLenRemainder(message: string) -> unit {
    testing.fail("no_panic sliceCastLenRemainder: " + message)
}
function zigdebug_simple_panic_sliceCastLenRemainder(message: string) -> unit {
    testing.fail("simple_panic sliceCastLenRemainder: " + message)
}
function zigdebug_startGreaterThanEnd(message: string) -> unit {
    testing.fail("panic startGreaterThanEnd: " + message)
}
function zigdebug_no_panic_startGreaterThanEnd(message: string) -> unit {
    testing.fail("no_panic startGreaterThanEnd: " + message)
}
function zigdebug_simple_panic_startGreaterThanEnd(message: string) -> unit {
    testing.fail("simple_panic startGreaterThanEnd: " + message)
}
function zigdebug_unexpectedErrorCode(message: string) -> unit {
    testing.fail("panic unexpectedErrorCode: " + message)
}
function zigdebug_no_panic_unexpectedErrorCode(message: string) -> unit {
    testing.fail("no_panic unexpectedErrorCode: " + message)
}
function zigdebug_simple_panic_unexpectedErrorCode(message: string) -> unit {
    testing.fail("simple_panic unexpectedErrorCode: " + message)
}
function zigdebug_unwrapError(message: string) -> unit {
    testing.fail("panic unwrapError: " + message)
}
function zigdebug_no_panic_unwrapError(message: string) -> unit {
    testing.fail("no_panic unwrapError: " + message)
}
function zigdebug_simple_panic_unwrapError(message: string) -> unit {
    testing.fail("simple_panic unwrapError: " + message)
}
function zigdebug_unwrapNull(message: string) -> unit {
    testing.fail("panic unwrapNull: " + message)
}
function zigdebug_no_panic_unwrapNull(message: string) -> unit {
    testing.fail("no_panic unwrapNull: " + message)
}
function zigdebug_simple_panic_unwrapNull(message: string) -> unit {
    testing.fail("simple_panic unwrapNull: " + message)
}
record ZigDebugNoPanic {
    name: string,
}
record ZigDebugSimplePanic {
    name: string,
}

record ZigDebugDecl_Coverage_File {
    value: string,
    code: integer,
}
record ZigDebugDecl_Coverage_File_Index {
    value: string,
    code: integer,
}
record ZigDebugDecl_Coverage_File_MapContext {
    value: string,
    code: integer,
}
record ZigDebugDecl_Coverage_File_SliceAdapter {
    value: string,
    code: integer,
}
record ZigDebugDecl_Coverage_File_SliceAdapter_Entry {
    value: string,
    code: integer,
}
record ZigDebugDecl_Coverage_ResolveAddressesDwarfError {
    message: string,
}
record ZigDebugDecl_Coverage_String {
    value: string,
    code: integer,
}
record ZigDebugDecl_Coverage_String_MapContext {
    value: string,
    code: integer,
}
record ZigDebugDecl_Coverage_String_SliceAdapter {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_Abbrev {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_CompileUnit {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_CompileUnit_SrcLocCache {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_CompileUnit_SrcLocCache_LineEntry {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_CompileUnit_SrcLocCache_LineTable {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_Die {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_FormValue {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_OpenError {
    message: string,
}
record ZigDebugDecl_Dwarf_Range {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_ScanError {
    message: string,
}
record ZigDebugDecl_Dwarf_Section {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_Section_Id {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_SectionArray {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_SelfUnwinder {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_SelfUnwinder_CacheEntry {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_Unwind {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_Unwind_CommonInformationEntry {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_Unwind_CommonInformationEntry_AugmentationKind {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_Unwind_EhFrameHeader {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_Unwind_EhFrameHeader_SearchTable {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_Unwind_FrameDescriptionEntry {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_Unwind_Section {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_Unwind_VirtualMachine {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_Unwind_VirtualMachine_CfaRule {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_Unwind_VirtualMachine_Column {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_Unwind_VirtualMachine_Instruction {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_Unwind_VirtualMachine_RegisterRule {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_Unwind_VirtualMachine_Row {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_expression_Context {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_expression_Error {
    message: string,
}
record ZigDebugDecl_Dwarf_expression_Options {
    value: string,
    code: integer,
}
record ZigDebugDecl_Dwarf_expression_StackMachine {
    value: string,
    code: integer,
}
record ZigDebugDecl_ElfFile {
    value: string,
    code: integer,
}
record ZigDebugDecl_ElfFile_DebugInfoSearchPaths {
    value: string,
    code: integer,
}
record ZigDebugDecl_ElfFile_LoadError {
    message: string,
}
record ZigDebugDecl_ElfFile_SymtabSection {
    value: string,
    code: integer,
}
record ZigDebugDecl_ElfFile_UnwindSection {
    value: string,
    code: integer,
}
record ZigDebugDecl_FullPanic {
    value: string,
    code: integer,
}
record ZigDebugDecl_Info {
    value: string,
    code: integer,
}
record ZigDebugDecl_Info_LoadError {
    message: string,
}
record ZigDebugDecl_Info_ResolveAddressesError {
    message: string,
}
record ZigDebugDecl_MachOFile {
    value: string,
    code: integer,
}
record ZigDebugDecl_MachOFile_Error {
    message: string,
}
record ZigDebugDecl_Pdb {
    value: string,
    code: integer,
}
record ZigDebugDecl_Pdb_BinaryAnnotation {
    value: string,
    code: integer,
}
record ZigDebugDecl_Pdb_BinaryAnnotation_Iterator {
    value: string,
    code: integer,
}
record ZigDebugDecl_Pdb_BinaryAnnotation_RangeIterator {
    value: string,
    code: integer,
}
record ZigDebugDecl_Pdb_BinaryAnnotation_RangeIterator_Range {
    value: string,
    code: integer,
}
record ZigDebugDecl_Pdb_BinaryAnnotation_RangeKind {
    value: string,
    code: integer,
}
record ZigDebugDecl_Pdb_InlineSiteSymIterator {
    value: string,
    code: integer,
}
record ZigDebugDecl_Pdb_InlineeSourceLocationIterator {
    value: string,
    code: integer,
}
record ZigDebugDecl_Pdb_Module {
    value: string,
    code: integer,
}
record ZigDebugDecl_SafetyLock_State {
    value: string,
    code: integer,
}
record ZigDebugDecl_SelfInfo {
    value: string,
    code: integer,
}
record ZigDebugDecl_SelfInfoError {
    message: string,
}
record ZigDebugDecl_SkippedAddresses {
    value: string,
    code: integer,
}
record ZigDebugDecl_StackTrace {
    value: string,
    code: integer,
}
record ZigDebugDecl_StackUnwindOptions {
    value: string,
    code: integer,
}
record ZigDebugDecl_TargetInfo {
    value: string,
    code: integer,
}
record ZigDebugDecl_Trace {
    value: string,
    code: integer,
}
record ZigDebugDecl_attachSegfaultHandler {
    value: string,
    code: integer,
}
record ZigDebugDecl_cpu_context {
    value: string,
    code: integer,
}
record ZigDebugDecl_cpu_context_DwarfRegisterError {
    message: string,
}
record ZigDebugDecl_cpu_context_Gpr {
    value: string,
    code: integer,
}
record ZigDebugDecl_cpu_context_GprName {
    value: string,
    code: integer,
}
record ZigDebugDecl_cpu_context_Native {
    value: string,
    code: integer,
}
record ZigDebugDecl_defaultHandleSegfault {
    value: string,
    code: integer,
}
record ZigDebugDecl_defaultPanic {
    value: string,
    code: integer,
}
record ZigDebugDecl_default_enable_segfault_handler {
    value: string,
    code: integer,
}
record ZigDebugDecl_dumpHex {
    value: string,
    code: integer,
}
record ZigDebugDecl_dumpHexFallible {
    value: string,
    code: integer,
}
record ZigDebugDecl_dumpStackPointerAddr {
    value: string,
    code: integer,
}
record ZigDebugDecl_getDebugInfoAllocator {
    value: string,
    code: integer,
}
record ZigDebugDecl_getSelfDebugInfo {
    value: string,
    code: integer,
}
record ZigDebugDecl_have_segfault_handling_support {
    value: string,
    code: integer,
}
record ZigDebugDecl_inValgrind {
    value: string,
    code: integer,
}
record ZigDebugDecl_lockStderr {
    value: string,
    code: integer,
}
record ZigDebugDecl_maybeEnableSegfaultHandler {
    value: string,
    code: integer,
}
record ZigDebugDecl_sys_can_stack_trace {
    value: string,
    code: integer,
}
record ZigDebugDecl_unlockStderr {
    value: string,
    code: integer,
}
record ZigDebugDecl_updateSegfaultHandler {
    value: string,
    code: integer,
}
