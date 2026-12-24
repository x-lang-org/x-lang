// X stage1 self-hosting compiler: XIR types and textual dump (module stage1_xir)
//
// A from-scratch X port of compiler/lib/xir.ml: the slot-based middle-end
// instruction set, function/program metadata records, and the deterministic
// `dump_program` / `dump_function` / `string_of_instr` text emitted by
// `x xir` (used for stage0/stage1 diffing).
//
// String escaping matches OCaml's Printf.sprintf "%S" byte-for-byte:
//   \" \\ \n \t \r \b, printable ASCII 32..126 verbatim (single quote is not
//   escaped), and every other byte as a three-digit decimal escape \ddd.
// ConstString truncates the raw UTF-8 byte sequence to 40 bytes plus "..."
// before escaping, exactly like `String.sub s 0 40 ^ "..."` in xir.ml.
// Raw bytes are read through stdlib `bytes` so invalid UTF-8 bytes produced
// by `\xHH` escapes (for example `\xFF`) are preserved and escaped as \255
// instead of being re-encoded as UTF-8.
//
// Public API:
//   stage1_xir_typetest_text(ty) -> string
//   stage1_xir_string_literal_text(text) -> string
//   stage1_xir_instr_text(instr) -> string
//   stage1_xir_dump_function(func) -> string
//   stage1_xir_dump_program(program) -> string

module stage1_xir

import bytes
import errors
import stage1_ast

// ---------------------------------------------------------------- IR types

choice Stage1XirTypetest {
    tt_integer,
    tt_float,
    tt_boolean,
    tt_character,
    tt_string,
    tt_unit,
    tt_none,
    tt_list,
    tt_map,
    tt_record(id: integer),
    tt_choice(id: integer),
    tt_tuple,
    tt_any,
}

choice Stage1XirSliceStart {
    start_none,
    start_slot(slot: integer),
}

choice Stage1XirSliceStop {
    stop_none,
    stop_until(slot: integer),
    stop_through(slot: integer),
}

choice Stage1XirScalarKind {
    sk_unknown,
    sk_int,
    sk_float,
    sk_bool,
    sk_char,
}

// Payload records for instructions whose OCaml constructor carries more than
// one field.  Single-field constructors keep their field directly on the
// choice branch (see Stage1XirInstr below).

record Stage1XirConstInt {
    dst: integer,
    value: integer,
}

record Stage1XirConstFloatBits {
    dst: integer,
    bits: integer,
}

record Stage1XirConstBool {
    dst: integer,
    value: boolean,
}

record Stage1XirConstChar {
    dst: integer,
    value: integer,
}

record Stage1XirConstString {
    dst: integer,
    text: string,
}

record Stage1XirMove {
    dst: integer,
    src: integer,
}

record Stage1XirUnary {
    dst: integer,
    op: string,
    src: integer,
}

record Stage1XirBinary {
    dst: integer,
    op: string,
    left: integer,
    right: integer,
}

record Stage1XirMakeRange {
    dst: integer,
    start: integer,
    stop: integer,
    inclusive: boolean,
}

record Stage1XirIsType {
    dst: integer,
    src: integer,
    ty: Stage1XirTypetest,
}

record Stage1XirAsType {
    dst: integer,
    src: integer,
    ty: Stage1XirTypetest,
}

record Stage1XirToStringValue {
    dst: integer,
    src: integer,
}

record Stage1XirConcatString {
    dst: integer,
    left: integer,
    right: integer,
}

record Stage1XirMakeList {
    dst: integer,
    items: [integer],
}

record Stage1XirMapEntry {
    key: integer,
    value: integer,
}

record Stage1XirMakeMap {
    dst: integer,
    entries: [Stage1XirMapEntry],
}

record Stage1XirMakeTuple {
    dst: integer,
    items: [integer],
}

record Stage1XirIndexGet {
    dst: integer,
    obj: integer,
    index: integer,
}

record Stage1XirIndexSet {
    obj: integer,
    index: integer,
    value: integer,
}

record Stage1XirTypedIndexGet {
    dst: integer,
    obj: integer,
    index: integer,
}

record Stage1XirTypedIndexSet {
    obj: integer,
    index: integer,
    value: integer,
}

record Stage1XirTypedStringGet {
    dst: integer,
    obj: integer,
    index: integer,
}

record Stage1XirTypedListLength {
    dst: integer,
    obj: integer,
}

record Stage1XirTypedBuilderClear {
    dst: integer,
    obj: integer,
}

record Stage1XirTypedBuilderAppendChar {
    dst: integer,
    obj: integer,
    value: integer,
}

record Stage1XirTypedBuilderToString {
    dst: integer,
    obj: integer,
}

record Stage1XirSliceGet {
    dst: integer,
    obj: integer,
    start: Stage1XirSliceStart,
    stop: Stage1XirSliceStop,
}

record Stage1XirFieldGet {
    dst: integer,
    obj: integer,
    index: integer,
}

record Stage1XirFieldSet {
    obj: integer,
    index: integer,
    value: integer,
}

record Stage1XirTypedFieldGet {
    dst: integer,
    obj: integer,
    name: string,
    record_id: integer,
    index: integer,
}

record Stage1XirTypedFieldSet {
    obj: integer,
    name: string,
    record_id: integer,
    index: integer,
    value: integer,
}

record Stage1XirMemberGet {
    dst: integer,
    obj: integer,
    name: string,
}

record Stage1XirMemberSet {
    obj: integer,
    name: string,
    value: integer,
}

record Stage1XirRecordNew {
    dst: integer,
    record_id: integer,
    fields: [integer],
}

record Stage1XirChoiceNew {
    dst: integer,
    choice_id: integer,
    variant_id: integer,
    fields: [integer],
}

record Stage1XirChoiceTest {
    dst: integer,
    src: integer,
    choice_id: integer,
    variant_id: integer,
}

record Stage1XirTupleGet {
    dst: integer,
    obj: integer,
    index: integer,
}

record Stage1XirCall {
    dst: integer,
    name: string,
    args: [integer],
}

record Stage1XirClosureArg {
    arg_name: Option<string>,
    slot: integer,
}

record Stage1XirCallClosure {
    dst: integer,
    fn: integer,
    args: [Stage1XirClosureArg],
}

record Stage1XirMakeClosure {
    dst: integer,
    name: string,
    captures: [integer],
}

record Stage1XirBoxNew {
    dst: integer,
    init: integer,
}

record Stage1XirBoxGet {
    dst: integer,
    box: integer,
}

record Stage1XirBoxSet {
    box: integer,
    value: integer,
}

record Stage1XirChannelSend {
    channel: integer,
    value: integer,
}

record Stage1XirChannelReceive {
    dst: integer,
    channel: integer,
}

record Stage1XirBuiltin {
    dst: integer,
    name: string,
    args: [integer],
}

record Stage1XirAsmOperand {
    operand: string,
    slot: integer,
}

record Stage1XirInlineAsm {
    dst: integer,
    template: string,
    outputs: [Stage1XirAsmOperand],
    inputs: [Stage1XirAsmOperand],
    clobbers: [string],
}

record Stage1XirMethodCall {
    dst: integer,
    receiver: integer,
    name: string,
    args: [integer],
}

record Stage1XirIterNew {
    dst: integer,
    src: integer,
}

record Stage1XirIterStep {
    dst: integer,
    iter: integer,
    key: integer,
    value: integer,
}

record Stage1XirGetGlobal {
    dst: integer,
    name: string,
}

record Stage1XirSetGlobal {
    name: string,
    src: integer,
}

record Stage1XirJumpIfFalse {
    src: integer,
    label: integer,
}

record Stage1XirJumpIfTrue {
    src: integer,
    label: integer,
}

choice Stage1XirInstr {
    i_label(label: integer),
    i_const_int(payload: Stage1XirConstInt),
    i_const_float_bits(payload: Stage1XirConstFloatBits),
    i_const_bool(payload: Stage1XirConstBool),
    i_const_char(payload: Stage1XirConstChar),
    i_const_string(payload: Stage1XirConstString),
    i_const_unit(dst: integer),
    i_const_none(dst: integer),
    i_move(payload: Stage1XirMove),
    i_unary(payload: Stage1XirUnary),
    i_binary(payload: Stage1XirBinary),
    i_make_range(payload: Stage1XirMakeRange),
    i_is_type(payload: Stage1XirIsType),
    i_as_type(payload: Stage1XirAsType),
    i_to_string_value(payload: Stage1XirToStringValue),
    i_concat_string(payload: Stage1XirConcatString),
    i_make_list(payload: Stage1XirMakeList),
    i_make_map(payload: Stage1XirMakeMap),
    i_make_tuple(payload: Stage1XirMakeTuple),
    i_index_get(payload: Stage1XirIndexGet),
    i_index_set(payload: Stage1XirIndexSet),
    i_typed_index_get(payload: Stage1XirTypedIndexGet),
    i_typed_index_set(payload: Stage1XirTypedIndexSet),
    i_typed_string_get(payload: Stage1XirTypedStringGet),
    i_typed_list_length(payload: Stage1XirTypedListLength),
    i_typed_builder_clear(payload: Stage1XirTypedBuilderClear),
    i_typed_builder_append_char(payload: Stage1XirTypedBuilderAppendChar),
    i_typed_builder_to_string(payload: Stage1XirTypedBuilderToString),
    i_slice_get(payload: Stage1XirSliceGet),
    i_field_get(payload: Stage1XirFieldGet),
    i_field_set(payload: Stage1XirFieldSet),
    i_typed_field_get(payload: Stage1XirTypedFieldGet),
    i_typed_field_set(payload: Stage1XirTypedFieldSet),
    i_member_get(payload: Stage1XirMemberGet),
    i_member_set(payload: Stage1XirMemberSet),
    i_record_new(payload: Stage1XirRecordNew),
    i_choice_new(payload: Stage1XirChoiceNew),
    i_choice_test(payload: Stage1XirChoiceTest),
    i_tuple_get(payload: Stage1XirTupleGet),
    i_call(payload: Stage1XirCall),
    i_call_closure(payload: Stage1XirCallClosure),
    i_make_closure(payload: Stage1XirMakeClosure),
    i_box_new(payload: Stage1XirBoxNew),
    i_box_get(payload: Stage1XirBoxGet),
    i_box_set(payload: Stage1XirBoxSet),
    i_channel_new(dst: integer),
    i_channel_send(payload: Stage1XirChannelSend),
    i_channel_receive(payload: Stage1XirChannelReceive),
    i_builtin(payload: Stage1XirBuiltin),
    i_inline_asm(payload: Stage1XirInlineAsm),
    i_method_call(payload: Stage1XirMethodCall),
    i_iter_new(payload: Stage1XirIterNew),
    i_iter_step(payload: Stage1XirIterStep),
    i_get_global(payload: Stage1XirGetGlobal),
    i_set_global(payload: Stage1XirSetGlobal),
    i_jump(label: integer),
    i_jump_if_false(payload: Stage1XirJumpIfFalse),
    i_jump_if_true(payload: Stage1XirJumpIfTrue),
    i_return(value: Option<integer>),
    i_throw(src: integer),
    i_set_throw(src: integer),
    i_clear_throw,
    i_get_thrown(dst: integer),
    i_jump_if_throw(label: integer),
    i_rethrow,
    i_fail(message: string),
    i_nop,
}

record Stage1XirFunc {
    xname: string,
    xparams: [integer],
    xnslots: integer,
    xbody: [Stage1XirInstr],
    xpos: Stage1AstPos,
    xslot_kinds: [Stage1XirScalarKind],
    xret_kind: Stage1XirScalarKind,
    xcapture_count: integer,
    xparam_names: [string],
    xnaked: boolean,
}

record Stage1XirRecordMeta {
    rm_name: string,
    rm_id: integer,
    rm_fields: [string],
}

record Stage1XirVariantMeta {
    vm_name: string,
    vm_id: integer,
    vm_fields: [string],
}

record Stage1XirChoiceMeta {
    cm_name: string,
    cm_id: integer,
    cm_variants: [Stage1XirVariantMeta],
}

record Stage1XirProgram {
    functions: [Stage1XirFunc],
    globals: [string],
    global_kinds: [Stage1XirScalarKind],
    init_slots: integer,
    init_body: [Stage1XirInstr],
    records: [Stage1XirRecordMeta],
    choices: [Stage1XirChoiceMeta],
    global_asm: [string],
    main_name: string,
}

// Error helper for callers that need to report malformed XIR/type metadata.
// xir.ml itself is total and never raises; this mirrors the stage1 convention
// of a small prefixed error record and throw helper.
record Stage1XirError {
    message: string,
}

function stage1_xir_raise_type(message: string) {
    throw Stage1XirError(message: message)
}

// ---------------------------------------------------------------- small helpers

function stage1_xir_slot_ref(slot: integer) -> string {
    return "t" + string(slot)
}

function stage1_xir_join_strings(items: [string], separator: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(separator)
        }
        out.append(items[i])
        i += 1
    }
    return out.to_string()
}

function stage1_xir_slot_list_text(items: [integer]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append("t")
        out.append(string(items[i]))
        i += 1
    }
    return out.to_string()
}

function stage1_xir_bool_text(value: boolean) -> string {
    if value then {
        return "true"
    }
    return "false"
}

function stage1_xir_hex_digit(value: integer) -> character {
    if value < 10 then {
        return (48 + value) as character
    }
    return (87 + value) as character
}

// Formats an integer as the unsigned 64-bit lowercase hexadecimal digits used
// by OCaml's Printf "%Lx" (for example -1 -> "ffffffffffffffff", 0 -> "0").
function stage1_xir_int64_hex_text(value: integer) -> string {
    let mutable out = new_string_builder()
    let mutable started = false
    let mutable shift = 60
    while shift >= 0 {
        let digit = (value >> shift) & 15
        if started or digit != 0 then {
            started = true
            out.append_char(stage1_xir_hex_digit(digit))
        }
        shift -= 4
    }
    if not started then {
        out.append_char('0')
    }
    return out.to_string()
}

// ---------------------------------------------------------------- string escaping

// Appends one raw byte using OCaml String.escaped / Printf "%S" rules.
function stage1_xir_append_escaped_byte(mutable out: StringBuilder, value: integer) {
    if value == 34 then {
        out.append("\\\"")
    } else if value == 92 then {
        out.append("\\\\")
    } else if value == 10 then {
        out.append("\\n")
    } else if value == 9 then {
        out.append("\\t")
    } else if value == 13 then {
        out.append("\\r")
    } else if value == 8 then {
        out.append("\\b")
    } else if value >= 32 and value <= 126 then {
        out.append_byte(value)
    } else {
        out.append("\\")
        out.append_char((48 + value / 100) as character)
        out.append_char((48 + (value / 10) % 10) as character)
        out.append_char((48 + value % 10) as character)
    }
}

// Quotes and escapes text like Printf.sprintf "%S".  When limit >= 0 and the
// raw byte length exceeds limit, only the first limit bytes are escaped and
// "..." is appended inside the quotes (matching xir.ml's ConstString
// truncation).  Bytes are read through stdlib `bytes` so raw bytes from
// `\xHH` escapes survive unchanged.
function stage1_xir_string_literal_limited(text: string, limit: integer) -> string {
    let data = bytes.from_string(text)
    let total = bytes.length(data)
    let mutable count = total
    if limit >= 0 and total > limit then {
        count = limit
    }
    let mutable out = new_string_builder()
    out.append_char('"')
    let mutable i = 0
    while i < count {
        when bytes.get(data, i) is {
            Option.some(value: byte_value) => {
                stage1_xir_append_escaped_byte(out, byte_value)
            }
            Option.none => { }
        }
        i += 1
    }
    if count < total then {
        out.append("...")
    }
    out.append_char('"')
    return out.to_string()
}

// Printf.sprintf "%S" equivalent for a complete string.
function stage1_xir_string_literal_text(text: string) -> string {
    return stage1_xir_string_literal_limited(text, -1)
}

// ConstString rendering: truncate to 40 raw bytes plus "..." before escaping.
function stage1_xir_const_string_text(text: string) -> string {
    return stage1_xir_string_literal_limited(text, 40)
}

// ---------------------------------------------------------------- typetest / slice text

function stage1_xir_typetest_text(ty: Stage1XirTypetest) -> string {
    when ty is {
        Stage1XirTypetest.tt_integer => { return "integer" }
        Stage1XirTypetest.tt_float => { return "float" }
        Stage1XirTypetest.tt_boolean => { return "boolean" }
        Stage1XirTypetest.tt_character => { return "character" }
        Stage1XirTypetest.tt_string => { return "string" }
        Stage1XirTypetest.tt_unit => { return "unit" }
        Stage1XirTypetest.tt_none => { return "none" }
        Stage1XirTypetest.tt_list => { return "list" }
        Stage1XirTypetest.tt_map => { return "map" }
        Stage1XirTypetest.tt_record(id: record_id) => {
            return "record#" + string(record_id)
        }
        Stage1XirTypetest.tt_choice(id: choice_id) => {
            return "choice#" + string(choice_id)
        }
        Stage1XirTypetest.tt_tuple => { return "tuple" }
        Stage1XirTypetest.tt_any => { return "any" }
    }
    return "?"
}

function stage1_xir_slice_start_text(start_kind: Stage1XirSliceStart) -> string {
    when start_kind is {
        Stage1XirSliceStart.start_none => { return "" }
        Stage1XirSliceStart.start_slot(slot: slot) => {
            return "from t" + string(slot) + " "
        }
    }
    return ""
}

function stage1_xir_slice_stop_text(stop_kind: Stage1XirSliceStop) -> string {
    when stop_kind is {
        Stage1XirSliceStop.stop_none => { return "" }
        Stage1XirSliceStop.stop_until(slot: slot) => {
            return "until t" + string(slot)
        }
        Stage1XirSliceStop.stop_through(slot: slot) => {
            return "through t" + string(slot)
        }
    }
    return ""
}

// ---------------------------------------------------------------- payload list text

function stage1_xir_map_entries_text(entries: [Stage1XirMapEntry]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < entries.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append("t")
        out.append(string(entries[i].key))
        out.append(": t")
        out.append(string(entries[i].value))
        i += 1
    }
    return out.to_string()
}

function stage1_xir_closure_args_text(args: [Stage1XirClosureArg]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < args.length() {
        if i > 0 then {
            out.append(", ")
        }
        when args[i].arg_name is {
            Option.some(value: name) => {
                out.append(name)
                out.append(": ")
            }
            Option.none => { }
        }
        out.append("t")
        out.append(string(args[i].slot))
        i += 1
    }
    return out.to_string()
}

function stage1_xir_asm_operands_text(operands: [Stage1XirAsmOperand]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < operands.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append(operands[i].operand)
        out.append(" t")
        out.append(string(operands[i].slot))
        i += 1
    }
    return out.to_string()
}

// ---------------------------------------------------------------- instruction text

function stage1_xir_instr_text(instr: Stage1XirInstr) -> string {
    when instr is {
        Stage1XirInstr.i_label(label: label) => {
            return "L" + string(label) + ":"
        }
        Stage1XirInstr.i_const_int(payload: p) => {
            return "  t" + string(p.dst) + " = int " + string(p.value)
        }
        Stage1XirInstr.i_const_float_bits(payload: p) => {
            return "  t" + string(p.dst) + " = float 0x" + stage1_xir_int64_hex_text(p.bits)
        }
        Stage1XirInstr.i_const_bool(payload: p) => {
            return "  t" + string(p.dst) + " = " + stage1_xir_bool_text(p.value)
        }
        Stage1XirInstr.i_const_char(payload: p) => {
            return "  t" + string(p.dst) + " = char " + string(p.value)
        }
        Stage1XirInstr.i_const_string(payload: p) => {
            return "  t" + string(p.dst) + " = string " + stage1_xir_const_string_text(p.text)
        }
        Stage1XirInstr.i_const_unit(dst: dst) => {
            return "  t" + string(dst) + " = ()"
        }
        Stage1XirInstr.i_const_none(dst: dst) => {
            return "  t" + string(dst) + " = none"
        }
        Stage1XirInstr.i_move(payload: p) => {
            return "  t" + string(p.dst) + " = t" + string(p.src)
        }
        Stage1XirInstr.i_unary(payload: p) => {
            return "  t" + string(p.dst) + " = " + p.op + " t" + string(p.src)
        }
        Stage1XirInstr.i_binary(payload: p) => {
            return "  t" + string(p.dst) + " = t" + string(p.left) + " " + p.op + " t" + string(p.right)
        }
        Stage1XirInstr.i_make_range(payload: p) => {
            let mutable kind = "until"
            if p.inclusive then {
                kind = "through"
            }
            return "  t" + string(p.dst) + " = range t" + string(p.start) + " " + kind + " t" + string(p.stop)
        }
        Stage1XirInstr.i_is_type(payload: p) => {
            return "  t" + string(p.dst) + " = t" + string(p.src) + " is " + stage1_xir_typetest_text(p.ty)
        }
        Stage1XirInstr.i_as_type(payload: p) => {
            return "  t" + string(p.dst) + " = t" + string(p.src) + " as " + stage1_xir_typetest_text(p.ty)
        }
        Stage1XirInstr.i_to_string_value(payload: p) => {
            return "  t" + string(p.dst) + " = string(t" + string(p.src) + ")"
        }
        Stage1XirInstr.i_concat_string(payload: p) => {
            return "  t" + string(p.dst) + " = concat t" + string(p.left) + " t" + string(p.right)
        }
        Stage1XirInstr.i_make_list(payload: p) => {
            return "  t" + string(p.dst) + " = [" + stage1_xir_slot_list_text(p.items) + "]"
        }
        Stage1XirInstr.i_make_map(payload: p) => {
            return "  t" + string(p.dst) + " = {{" + stage1_xir_map_entries_text(p.entries) + "}}"
        }
        Stage1XirInstr.i_make_tuple(payload: p) => {
            return "  t" + string(p.dst) + " = (" + stage1_xir_slot_list_text(p.items) + ")"
        }
        Stage1XirInstr.i_index_get(payload: p) => {
            return "  t" + string(p.dst) + " = t" + string(p.obj) + "[t" + string(p.index) + "]"
        }
        Stage1XirInstr.i_index_set(payload: p) => {
            return "  t" + string(p.obj) + "[t" + string(p.index) + "] = t" + string(p.value)
        }
        Stage1XirInstr.i_typed_index_get(payload: p) => {
            return "  t" + string(p.dst) + " = list[t" + string(p.obj) + "] t" + string(p.index)
        }
        Stage1XirInstr.i_typed_index_set(payload: p) => {
            return "  list[t" + string(p.obj) + "][t" + string(p.index) + "] = t" + string(p.value)
        }
        Stage1XirInstr.i_typed_string_get(payload: p) => {
            return "  t" + string(p.dst) + " = string[t" + string(p.obj) + "] t" + string(p.index)
        }
        Stage1XirInstr.i_typed_list_length(payload: p) => {
            return "  t" + string(p.dst) + " = list_length t" + string(p.obj)
        }
        Stage1XirInstr.i_typed_builder_clear(payload: p) => {
            return "  t" + string(p.dst) + " = builder_clear t" + string(p.obj)
        }
        Stage1XirInstr.i_typed_builder_append_char(payload: p) => {
            return "  t" + string(p.dst) + " = builder_append_char t" + string(p.obj) + " t" + string(p.value)
        }
        Stage1XirInstr.i_typed_builder_to_string(payload: p) => {
            return "  t" + string(p.dst) + " = builder_to_string t" + string(p.obj)
        }
        Stage1XirInstr.i_slice_get(payload: p) => {
            let start_text = stage1_xir_slice_start_text(p.start)
            let stop_text = stage1_xir_slice_stop_text(p.stop)
            return "  t" + string(p.dst) + " = t" + string(p.obj) + "[" + start_text + stop_text + "]"
        }
        Stage1XirInstr.i_field_get(payload: p) => {
            return "  t" + string(p.dst) + " = field(t" + string(p.obj) + ", " + string(p.index) + ")"
        }
        Stage1XirInstr.i_field_set(payload: p) => {
            return "  field(t" + string(p.obj) + ", " + string(p.index) + ") = t" + string(p.value)
        }
        Stage1XirInstr.i_typed_field_get(payload: p) => {
            return "  t" + string(p.dst) + " = typed_field(t" + string(p.obj) + ", " + p.name + ", record#" + string(p.record_id) + ", " + string(p.index) + ")"
        }
        Stage1XirInstr.i_typed_field_set(payload: p) => {
            return "  typed_field(t" + string(p.obj) + ", " + p.name + ", record#" + string(p.record_id) + ", " + string(p.index) + ") = t" + string(p.value)
        }
        Stage1XirInstr.i_member_get(payload: p) => {
            return "  t" + string(p.dst) + " = t" + string(p.obj) + "." + p.name
        }
        Stage1XirInstr.i_member_set(payload: p) => {
            return "  t" + string(p.obj) + "." + p.name + " = t" + string(p.value)
        }
        Stage1XirInstr.i_record_new(payload: p) => {
            return "  t" + string(p.dst) + " = record#" + string(p.record_id) + "(" + stage1_xir_slot_list_text(p.fields) + ")"
        }
        Stage1XirInstr.i_choice_new(payload: p) => {
            return "  t" + string(p.dst) + " = choice#" + string(p.choice_id) + "." + string(p.variant_id) + "(" + stage1_xir_slot_list_text(p.fields) + ")"
        }
        Stage1XirInstr.i_choice_test(payload: p) => {
            return "  t" + string(p.dst) + " = choice?#" + string(p.choice_id) + "." + string(p.variant_id) + "(t" + string(p.src) + ")"
        }
        Stage1XirInstr.i_tuple_get(payload: p) => {
            return "  t" + string(p.dst) + " = t" + string(p.obj) + "." + string(p.index)
        }
        Stage1XirInstr.i_call(payload: p) => {
            return "  t" + string(p.dst) + " = call " + p.name + "(" + stage1_xir_slot_list_text(p.args) + ")"
        }
        Stage1XirInstr.i_call_closure(payload: p) => {
            return "  t" + string(p.dst) + " = call_closure t" + string(p.fn) + "(" + stage1_xir_closure_args_text(p.args) + ")"
        }
        Stage1XirInstr.i_make_closure(payload: p) => {
            return "  t" + string(p.dst) + " = closure " + p.name + "[" + stage1_xir_slot_list_text(p.captures) + "]"
        }
        Stage1XirInstr.i_box_new(payload: p) => {
            return "  t" + string(p.dst) + " = box(t" + string(p.init) + ")"
        }
        Stage1XirInstr.i_box_get(payload: p) => {
            return "  t" + string(p.dst) + " = box_get(t" + string(p.box) + ")"
        }
        Stage1XirInstr.i_box_set(payload: p) => {
            return "  box_set(t" + string(p.box) + ", t" + string(p.value) + ")"
        }
        Stage1XirInstr.i_channel_new(dst: dst) => {
            return "  t" + string(dst) + " = channel_new()"
        }
        Stage1XirInstr.i_channel_send(payload: p) => {
            return "  channel_send(t" + string(p.channel) + ", t" + string(p.value) + ")"
        }
        Stage1XirInstr.i_channel_receive(payload: p) => {
            return "  t" + string(p.dst) + " = channel_receive(t" + string(p.channel) + ")"
        }
        Stage1XirInstr.i_builtin(payload: p) => {
            return "  t" + string(p.dst) + " = builtin " + p.name + "(" + stage1_xir_slot_list_text(p.args) + ")"
        }
        Stage1XirInstr.i_inline_asm(payload: p) => {
            return "  t" + string(p.dst) + " = asm " + stage1_xir_string_literal_text(p.template) + " outs[" + stage1_xir_asm_operands_text(p.outputs) + "] ins[" + stage1_xir_asm_operands_text(p.inputs) + "] clobbers[" + stage1_xir_join_strings(p.clobbers, ", ") + "]"
        }
        Stage1XirInstr.i_method_call(payload: p) => {
            return "  t" + string(p.dst) + " = t" + string(p.receiver) + "." + p.name + "(" + stage1_xir_slot_list_text(p.args) + ")"
        }
        Stage1XirInstr.i_iter_new(payload: p) => {
            return "  t" + string(p.dst) + " = iterator(t" + string(p.src) + ")"
        }
        Stage1XirInstr.i_iter_step(payload: p) => {
            return "  t" + string(p.dst) + " = iterate t" + string(p.iter) + " -> t" + string(p.key) + ", t" + string(p.value)
        }
        Stage1XirInstr.i_get_global(payload: p) => {
            return "  t" + string(p.dst) + " = global " + p.name
        }
        Stage1XirInstr.i_set_global(payload: p) => {
            return "  global " + p.name + " = t" + string(p.src)
        }
        Stage1XirInstr.i_jump(label: label) => {
            return "  jump L" + string(label)
        }
        Stage1XirInstr.i_jump_if_false(payload: p) => {
            return "  if not t" + string(p.src) + " jump L" + string(p.label)
        }
        Stage1XirInstr.i_jump_if_true(payload: p) => {
            return "  if t" + string(p.src) + " jump L" + string(p.label)
        }
        Stage1XirInstr.i_return(value: value) => {
            when value is {
                Option.some(value: slot) => {
                    return "  return t" + string(slot)
                }
                Option.none => {
                    return "  return"
                }
            }
        }
        Stage1XirInstr.i_throw(src: src) => {
            return "  throw t" + string(src)
        }
        Stage1XirInstr.i_set_throw(src: src) => {
            return "  set_throw t" + string(src)
        }
        Stage1XirInstr.i_clear_throw => {
            return "  clear_throw"
        }
        Stage1XirInstr.i_get_thrown(dst: dst) => {
            return "  t" + string(dst) + " = get_thrown"
        }
        Stage1XirInstr.i_jump_if_throw(label: label) => {
            return "  if throw jump L" + string(label)
        }
        Stage1XirInstr.i_rethrow => {
            return "  rethrow"
        }
        Stage1XirInstr.i_fail(message: message) => {
            return "  fail " + stage1_xir_string_literal_text(message)
        }
        Stage1XirInstr.i_nop => {
            return "  nop"
        }
    }
    return "?"
}

// ---------------------------------------------------------------- dumps

function stage1_xir_dump_function(func: Stage1XirFunc) -> string {
    let mutable out = new_string_builder()
    out.append("function ")
    out.append(func.xname)
    out.append("(slots=")
    out.append(string(func.xnslots))
    out.append(", params=[")
    out.append(stage1_xir_slot_list_text(func.xparams))
    out.append("]):\n")
    let mutable i = 0
    while i < func.xbody.length() {
        out.append(stage1_xir_instr_text(func.xbody[i]))
        out.append("\n")
        i += 1
    }
    return out.to_string()
}

function stage1_xir_dump_program(program: Stage1XirProgram) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < program.records.length() {
        let record_meta = program.records[i]
        out.append("record ")
        out.append(record_meta.rm_name)
        out.append(" #")
        out.append(string(record_meta.rm_id))
        out.append("\n")
        i += 1
    }
    i = 0
    while i < program.choices.length() {
        let choice_meta = program.choices[i]
        out.append("choice ")
        out.append(choice_meta.cm_name)
        out.append(" #")
        out.append(string(choice_meta.cm_id))
        out.append("\n")
        let mutable j = 0
        while j < choice_meta.cm_variants.length() {
            let variant_meta = choice_meta.cm_variants[j]
            out.append("  variant ")
            out.append(variant_meta.vm_name)
            out.append(" #")
            out.append(string(variant_meta.vm_id))
            out.append("\n")
            j += 1
        }
        i += 1
    }
    out.append("constant initialization:\n")
    i = 0
    while i < program.init_body.length() {
        out.append(stage1_xir_instr_text(program.init_body[i]))
        out.append("\n")
        i += 1
    }
    i = 0
    while i < program.functions.length() {
        out.append(stage1_xir_dump_function(program.functions[i]))
        i += 1
    }
    return out.to_string()
}
