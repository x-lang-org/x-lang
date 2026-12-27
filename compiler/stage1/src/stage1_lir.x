// X stage1 self-hosting compiler: target-independent LIR prototype
// (module stage1_lir)
//
// This module introduces a small, legalizable low-level IR between XIR and
// target backends (for example the pure-X x86_64 encoder in stage1_x64_asm).
// It is intentionally target-neutral: no machine register names, opcodes,
// calling conventions or instruction encodings appear here.  The only sibling
// IR dependency is `stage1_xir`, used by the subset adapter.
//
// Model
// -----
// A `Stage1LirProgram` holds an ordered list of functions plus the name of the
// program entry (`lir_main`, which must name a function).
//
// A `Stage1LirFunc` has:
//   - `lir_params`: ordered virtual-register ids receiving incoming arguments;
//   - `lir_vreg_count` and `lir_vreg_kinds`: virtual registers are dense ids
//     `0 .. lir_vreg_count - 1`; `lir_vreg_kinds[r]` gives `rk_i64`, `rk_bool`,
//     `rk_char` or `rk_float` for virtual register `r`;
//   - `lir_frame_slots`: number of target-neutral stack frame slots;
//   - `lir_gc_root_slots`: stack slot indices holding GC roots;
//   - `lir_body`: ordered basic blocks; the first block is the function entry.
//
// Each `Stage1LirBlock` has a unique integer label (`L<id>`), a list of
// virtual-register instructions and exactly one terminator when well formed
// (`block_terminator` is an `Option` so incomplete blocks can be constructed
// and rejected by verification).  Block layout order is significant:
// `lt_jump_if` jumps when the condition matches and otherwise falls through to
// the next block in layout order.  `lt_jump` is unconditional, `lt_branch` is
// a two-way conditional branch, and `lt_return` ends the function.
//
// Instructions:
//   const.i64 / const.bool / const.char / const.float_bits
//                             immediate definitions (`const.float_bits` keeps
//                             the exact 64-bit IEEE-754 double pattern)
//   mov.<kind>                register-to-register move
//   unary.<op>.<width>        not (bool), neg (i64 or float), bitnot (i64)
//   binary.<op>.<width>       add/sub/mul/div (i64 or float);
//                             rem/shl/shr (i64);
//                             and/or/xor (i64 or bool)
//   cmp.<op>.<width>          eq/ne/lt/le/gt/ge producing bool; width bool
//                             allows eq/ne only; float comparisons use ordered
//                             semantics (NaN is false except `ne`, which is
//                             true)
//   convert.<op>              int_to_float / float_to_int scalar conversions
//   load_param / store_param  explicit incoming parameter slot access
//   load_slot / store_slot    explicit stack frame slot access
//   call.internal / call.runtime
//                             internal function label or runtime symbol call
//
// Internal calls carry the callee's function name as a symbolic label/fixup
// placeholder; `stage1_lir_verify_program` requires it to name a function in
// the program.  Runtime calls carry a runtime symbol name (non-empty, no
// whitespace).  Branch targets are integer block labels resolved by a later
// backend to offsets/fixups.
//
// Verification
// ------------
// `stage1_lir_verify_function` checks:
//   - function metadata: non-negative vreg/frame counts, vreg kind table
//     length, unique parameter virtual registers, unique in-range GC root
//     slots;
//   - unique non-negative block labels, non-empty body, terminator presence,
//     valid jump/jump_if/branch targets, and a fallthrough block after a
//     conditional terminator;
//   - register indices and kinds, width/op compatibility, stack slot range,
//     parameter index range, call target shape;
//   - defined-before-use with a must-defined dataflow analysis over reachable
//     blocks (parameters are defined at entry; `load_param` and `load_slot`
//     define their destination; unreachable blocks are checked structurally
//     but skipped by the path-sensitive use analysis).
// `stage1_lir_verify_program` additionally checks unique function names,
// that `lir_main` names a function, and that every internal call target names
// a function in the program.  All failures return `Result.error` with a
// typed `Stage1LirError`.
//
// XIR subset bridge
// -----------------
// `stage1_lir_from_xir_subset(prog)` converts scalar integer/boolean/char/float
// functions from `Stage1XirProgram`:
//   - one LIR virtual register per XIR slot (slot `s` -> `v<s>`), with kinds
//     taken from `xslot_kinds` (`sk_int` -> `rk_i64`, `sk_bool` -> `rk_bool`,
//     `sk_char` -> `rk_char`, `sk_float` -> `rk_float`);
//   - `i_const_int`, `i_const_bool`, `i_const_char`, `i_const_float_bits`,
//     `i_move`, integer/boolean/float `i_unary` (`not`, `-`, `+`, `~`),
//     `i_binary` (`+`, `-`, `*`, `/`, `%`, `&`, `|`, `^`, `<<`, `>>`, `and`,
//     `or`, comparisons), `i_as_type` int<->float conversions (same-kind
//     int/float conversions become moves), `i_label`, `i_jump`,
//     `i_jump_if_false`, `i_jump_if_true`, `i_return`, `i_call` (internal
//     function name when it is declared in the program, otherwise runtime
//     symbol) and `i_nop` (ignored);
//   - flat XIR code is split into blocks at labels, after terminators, and at
//     synthetic entry labels when code starts without a label; missing
//     terminators at the end of a function are rejected.
// The adapter has no stack frame/GC-root information (`lir_frame_slots = 0`,
// `lir_gc_root_slots = []`), rejects functions with captures, rejects global
// initialization and global asm, ignores record/choice/global declaration
// metadata, and returns `lir_unsupported` for every other instruction, slot
// kind, unary/binary operator or malformed metadata.  The generated LIR is
// verified before it is returned.
//
// `stage1_lir_to_xir_subset(prog)` is the back-conversion for the verified
// scalar subset.  It emits a label for every block, maps LIR instructions back
// to the XIR forms above (including `const.float_bits` and
// `convert.int_to_float`/`convert.float_to_int` to `i_const_float_bits` and
// `i_as_type`), lowers two-way `lt_branch` to a conditional jump
// plus an unconditional jump to the false target, and fills empty program
// metadata.  It reports `lir_unsupported` for LIR features with no XIR scalar
// equivalent: stack or parameter slot operations, void calls (`dst = None`),
// and internal/runtime call-name ambiguity where a runtime symbol happens to
// match a function name.  Frame slot and GC root metadata
// and functions' original AST positions/names are not representable in XIR
// and are dropped.  A function whose XIR body did not start with a label will
// gain a label for its synthetic entry block on the round trip.

module stage1_lir

import stage1_xir

// ---------------------------------------------------------------- errors / types

choice Stage1LirErrorKind {
    lir_invalid_metadata,
    lir_invalid_register,
    lir_invalid_label,
    lir_invalid_frame,
    lir_undefined_use,
    lir_missing_terminator,
    lir_invalid_terminator,
    lir_unresolved_target,
    lir_unsupported,
    lir_invalid_xir,
}

record Stage1LirError {
    kind: Stage1LirErrorKind,
    message: string,
}

function stage1_lir_error(kind: Stage1LirErrorKind, message: string) -> Stage1LirError {
    return Stage1LirError(kind: kind, message: message)
}

choice Stage1LirRegKind {
    rk_i64,
    rk_bool,
    rk_char,
    rk_float,
}

choice Stage1LirWidth {
    lw_i64,
    lw_bool,
    lw_char,
    lw_float,
}

choice Stage1LirUnaryOp {
    lu_not,
    lu_neg,
    lu_bitnot,
}

choice Stage1LirAluOp {
    la_add,
    la_sub,
    la_mul,
    la_div,
    la_rem,
    la_and,
    la_or,
    la_xor,
    la_shl,
    la_shr,
}

choice Stage1LirCmpOp {
    lc_eq,
    lc_ne,
    lc_lt,
    lc_le,
    lc_gt,
    lc_ge,
}

choice Stage1LirConvertOp {
    lv_int_to_float,
    lv_float_to_int,
}

choice Stage1LirCallTarget {
    lcall_internal(name: string),
    lcall_runtime(symbol: string),
}

choice Stage1LirInstr {
    li_const_i64(dst: integer, value: integer),
    li_const_bool(dst: integer, value: boolean),
    li_const_char(dst: integer, value: integer),
    li_const_float_bits(dst: integer, bits: integer),
    li_mov(dst: integer, src: integer, kind: Stage1LirRegKind),
    li_unary(dst: integer, op: Stage1LirUnaryOp, width: Stage1LirWidth, src: integer),
    li_binary(dst: integer, op: Stage1LirAluOp, width: Stage1LirWidth, left: integer, right: integer),
    li_cmp(dst: integer, op: Stage1LirCmpOp, width: Stage1LirWidth, left: integer, right: integer),
    li_convert(dst: integer, src: integer, op: Stage1LirConvertOp),
    li_load_param(dst: integer, index: integer, kind: Stage1LirRegKind),
    li_store_param(index: integer, src: integer, kind: Stage1LirRegKind),
    li_load_slot(dst: integer, slot: integer, width: Stage1LirWidth),
    li_store_slot(slot: integer, src: integer, width: Stage1LirWidth),
    li_call(dst: Option<integer>, target: Stage1LirCallTarget, args: [integer]),
}

choice Stage1LirTerm {
    lt_jump(label: integer),
    lt_jump_if(cond: integer, label: integer, when_true: boolean),
    lt_branch(cond: integer, true_label: integer, false_label: integer),
    lt_return(value: Option<integer>),
}

record Stage1LirBlock {
    block_label: integer,
    block_instrs: [Stage1LirInstr],
    block_terminator: Option<Stage1LirTerm>,
}

record Stage1LirFunc {
    lir_name: string,
    lir_params: [integer],
    lir_vreg_count: integer,
    lir_vreg_kinds: [Stage1LirRegKind],
    lir_frame_slots: integer,
    lir_gc_root_slots: [integer],
    lir_body: [Stage1LirBlock],
}

record Stage1LirProgram {
    lir_functions: [Stage1LirFunc],
    lir_main: string,
}

// ---------------------------------------------------------------- text helpers

function stage1_lir_bool_text(value: boolean) -> string {
    if value then {
        return "true"
    }
    return "false"
}

function stage1_lir_reg_kind_text(kind: Stage1LirRegKind) -> string {
    when kind is {
        Stage1LirRegKind.rk_i64 => { return "i64" }
        Stage1LirRegKind.rk_bool => { return "bool" }
        Stage1LirRegKind.rk_char => { return "char" }
        Stage1LirRegKind.rk_float => { return "float" }
    }
    return "?"
}

function stage1_lir_width_text(width: Stage1LirWidth) -> string {
    when width is {
        Stage1LirWidth.lw_i64 => { return "i64" }
        Stage1LirWidth.lw_bool => { return "bool" }
        Stage1LirWidth.lw_char => { return "char" }
        Stage1LirWidth.lw_float => { return "float" }
    }
    return "?"
}

function stage1_lir_unary_op_text(op: Stage1LirUnaryOp) -> string {
    when op is {
        Stage1LirUnaryOp.lu_not => { return "not" }
        Stage1LirUnaryOp.lu_neg => { return "neg" }
        Stage1LirUnaryOp.lu_bitnot => { return "bitnot" }
    }
    return "?"
}

function stage1_lir_alu_op_text(op: Stage1LirAluOp) -> string {
    when op is {
        Stage1LirAluOp.la_add => { return "add" }
        Stage1LirAluOp.la_sub => { return "sub" }
        Stage1LirAluOp.la_mul => { return "mul" }
        Stage1LirAluOp.la_div => { return "div" }
        Stage1LirAluOp.la_rem => { return "rem" }
        Stage1LirAluOp.la_and => { return "and" }
        Stage1LirAluOp.la_or => { return "or" }
        Stage1LirAluOp.la_xor => { return "xor" }
        Stage1LirAluOp.la_shl => { return "shl" }
        Stage1LirAluOp.la_shr => { return "shr" }
    }
    return "?"
}

function stage1_lir_cmp_op_text(op: Stage1LirCmpOp) -> string {
    when op is {
        Stage1LirCmpOp.lc_eq => { return "eq" }
        Stage1LirCmpOp.lc_ne => { return "ne" }
        Stage1LirCmpOp.lc_lt => { return "lt" }
        Stage1LirCmpOp.lc_le => { return "le" }
        Stage1LirCmpOp.lc_gt => { return "gt" }
        Stage1LirCmpOp.lc_ge => { return "ge" }
    }
    return "?"
}

function stage1_lir_convert_op_text(op: Stage1LirConvertOp) -> string {
    when op is {
        Stage1LirConvertOp.lv_int_to_float => { return "int_to_float" }
        Stage1LirConvertOp.lv_float_to_int => { return "float_to_int" }
    }
    return "?"
}

function stage1_lir_slot_list_text(items: [integer]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append("v")
        out.append(string(items[i]))
        i += 1
    }
    return out.to_string()
}

function stage1_lir_int_list_text(items: [integer]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append(string(items[i]))
        i += 1
    }
    return out.to_string()
}

function stage1_lir_kind_list_text(items: [Stage1LirRegKind]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append(stage1_lir_reg_kind_text(items[i]))
        i += 1
    }
    return out.to_string()
}

function stage1_lir_call_target_text(target: Stage1LirCallTarget) -> string {
    when target is {
        Stage1LirCallTarget.lcall_internal(name: name) => { return "call.internal " + name }
        Stage1LirCallTarget.lcall_runtime(symbol: symbol) => { return "call.runtime " + symbol }
    }
    return "call.?"
}

function stage1_lir_call_text(target: Stage1LirCallTarget, args: [integer]) -> string {
    return stage1_lir_call_target_text(target) + "(" + stage1_lir_slot_list_text(args) + ")"
}

function stage1_lir_instr_text(instr: Stage1LirInstr) -> string {
    when instr is {
        Stage1LirInstr.li_const_i64(dst: dst, value: value) => {
            return "v" + string(dst) + " = const.i64 " + string(value)
        }
        Stage1LirInstr.li_const_bool(dst: dst, value: value) => {
            return "v" + string(dst) + " = const.bool " + stage1_lir_bool_text(value)
        }
        Stage1LirInstr.li_const_char(dst: dst, value: value) => {
            return "v" + string(dst) + " = const.char " + string(value)
        }
        Stage1LirInstr.li_const_float_bits(dst: dst, bits: bits) => {
            return "v" + string(dst) + " = const.float_bits 0x" + stage1_xir.int64_hex_text(bits)
        }
        Stage1LirInstr.li_mov(dst: dst, src: src, kind: kind) => {
            return "v" + string(dst) + " = mov." + stage1_lir_reg_kind_text(kind) + " v" + string(src)
        }
        Stage1LirInstr.li_unary(dst: dst, op: op, width: width, src: src) => {
            return ("v" + string(dst) + " = " + stage1_lir_unary_op_text(op)
                + "." + stage1_lir_width_text(width) + " v" + string(src))
        }
        Stage1LirInstr.li_binary(dst: dst, op: op, width: width, left: left, right: right) => {
            return ("v" + string(dst) + " = " + stage1_lir_alu_op_text(op)
                + "." + stage1_lir_width_text(width) + " v" + string(left) + ", v" + string(right))
        }
        Stage1LirInstr.li_cmp(dst: dst, op: op, width: width, left: left, right: right) => {
            return ("v" + string(dst) + " = cmp." + stage1_lir_cmp_op_text(op)
                + "." + stage1_lir_width_text(width) + " v" + string(left) + ", v" + string(right))
        }
        Stage1LirInstr.li_convert(dst: dst, src: src, op: op) => {
            return ("v" + string(dst) + " = convert." + stage1_lir_convert_op_text(op)
                + " v" + string(src))
        }
        Stage1LirInstr.li_load_param(dst: dst, index: index, kind: kind) => {
            return ("v" + string(dst) + " = load_param." + stage1_lir_reg_kind_text(kind)
                + " param[" + string(index) + "]")
        }
        Stage1LirInstr.li_store_param(index: index, src: src, kind: kind) => {
            return ("store_param." + stage1_lir_reg_kind_text(kind)
                + " param[" + string(index) + "] = v" + string(src))
        }
        Stage1LirInstr.li_load_slot(dst: dst, slot: slot, width: width) => {
            return ("v" + string(dst) + " = load_slot." + stage1_lir_width_text(width)
                + " slot[" + string(slot) + "]")
        }
        Stage1LirInstr.li_store_slot(slot: slot, src: src, width: width) => {
            return ("store_slot." + stage1_lir_width_text(width)
                + " slot[" + string(slot) + "] = v" + string(src))
        }
        Stage1LirInstr.li_call(dst: dst, target: target, args: args) => {
            let call_text = stage1_lir_call_text(target, args)
            when dst is {
                Option.some(value: reg) => {
                    return "v" + string(reg) + " = " + call_text
                }
                Option.none => {
                    return call_text
                }
            }
        }
    }
    return "?"
}

function stage1_lir_term_text(term: Stage1LirTerm) -> string {
    when term is {
        Stage1LirTerm.lt_jump(label: label) => {
            return "jump L" + string(label)
        }
        Stage1LirTerm.lt_jump_if(cond: cond, label: label, when_true: when_true) => {
            return ("jump_if." + stage1_lir_bool_text(when_true) + " v" + string(cond)
                + " -> L" + string(label))
        }
        Stage1LirTerm.lt_branch(cond: cond, true_label: true_label, false_label: false_label) => {
            return ("branch v" + string(cond) + " ? L" + string(true_label)
                + " : L" + string(false_label))
        }
        Stage1LirTerm.lt_return(value: value) => {
            when value is {
                Option.some(value: reg) => { return "return v" + string(reg) }
                Option.none => { return "return" }
            }
        }
    }
    return "?"
}

// ---------------------------------------------------------------- dumps

function stage1_lir_block_text(block: Stage1LirBlock) -> string {
    let mutable out = new_string_builder()
    out.append("  L")
    out.append(string(block.block_label))
    out.append(":\n")
    let mutable i = 0
    while i < block.block_instrs.length() {
        out.append("    ")
        out.append(stage1_lir_instr_text(block.block_instrs[i]))
        out.append("\n")
        i += 1
    }
    when block.block_terminator is {
        Option.some(value: term) => {
            out.append("    ")
            out.append(stage1_lir_term_text(term))
            out.append("\n")
        }
        Option.none => {
            out.append("    <missing terminator>\n")
        }
    }
    return out.to_string()
}

function stage1_lir_dump_function(func: Stage1LirFunc) -> string {
    let mutable out = new_string_builder()
    out.append("function ")
    out.append(func.lir_name)
    out.append("(params=[")
    out.append(stage1_lir_slot_list_text(func.lir_params))
    out.append("], vregs=")
    out.append(string(func.lir_vreg_count))
    out.append(", kinds=[")
    out.append(stage1_lir_kind_list_text(func.lir_vreg_kinds))
    out.append("], frame=")
    out.append(string(func.lir_frame_slots))
    out.append(", gc_roots=[")
    out.append(stage1_lir_int_list_text(func.lir_gc_root_slots))
    out.append("]):\n")
    let mutable i = 0
    while i < func.lir_body.length() {
        out.append(stage1_lir_block_text(func.lir_body[i]))
        i += 1
    }
    return out.to_string()
}

function stage1_lir_dump_program(program: Stage1LirProgram) -> string {
    let mutable out = new_string_builder()
    out.append("lir program main=")
    out.append(program.lir_main)
    out.append("\n")
    let mutable i = 0
    while i < program.lir_functions.length() {
        out.append(stage1_lir_dump_function(program.lir_functions[i]))
        i += 1
    }
    return out.to_string()
}

// ---------------------------------------------------------------- verification helpers

function stage1_lir_reg_kind_equal(a: Stage1LirRegKind, b: Stage1LirRegKind) -> boolean {
    return stage1_lir_reg_kind_text(a) == stage1_lir_reg_kind_text(b)
}

function stage1_lir_width_kind(width: Stage1LirWidth) -> Stage1LirRegKind {
    when width is {
        Stage1LirWidth.lw_i64 => { return Stage1LirRegKind.rk_i64 }
        Stage1LirWidth.lw_bool => { return Stage1LirRegKind.rk_bool }
        Stage1LirWidth.lw_char => { return Stage1LirRegKind.rk_char }
        Stage1LirWidth.lw_float => { return Stage1LirRegKind.rk_float }
    }
    return Stage1LirRegKind.rk_i64
}

function stage1_lir_width_is_i64(width: Stage1LirWidth) -> boolean {
    when width is {
        Stage1LirWidth.lw_i64 => { return true }
        _ => { return false }
    }
    return false
}

function stage1_lir_width_is_bool(width: Stage1LirWidth) -> boolean {
    when width is {
        Stage1LirWidth.lw_bool => { return true }
        _ => { return false }
    }
    return false
}

function stage1_lir_width_is_char(width: Stage1LirWidth) -> boolean {
    when width is {
        Stage1LirWidth.lw_char => { return true }
        _ => { return false }
    }
    return false
}

function stage1_lir_width_is_float(width: Stage1LirWidth) -> boolean {
    when width is {
        Stage1LirWidth.lw_float => { return true }
        _ => { return false }
    }
    return false
}

function stage1_lir_instr_context(func_name: string, block_label: integer, instr_index: integer) -> string {
    return ("function `" + func_name + "` block L" + string(block_label)
        + " instruction #" + string(instr_index))
}

function stage1_lir_term_context(func_name: string, block_label: integer) -> string {
    return "function `" + func_name + "` block L" + string(block_label) + " terminator"
}

function stage1_lir_require_reg(func: Stage1LirFunc, reg: integer, context: string, what: string) -> Result<unit, Stage1LirError> {
    if reg < 0 or reg >= func.lir_vreg_count then {
        return Result.error(problem: stage1_lir_error(
            kind: Stage1LirErrorKind.lir_invalid_register,
            message: context + ": " + what + " uses virtual register v" + string(reg)
                + " out of range [0, " + string(func.lir_vreg_count) + ")"))
    }
    return Result.ok(value: ())
}

function stage1_lir_require_reg_kind(func: Stage1LirFunc, reg: integer, expected: Stage1LirRegKind, context: string, what: string) -> Result<unit, Stage1LirError> {
    let actual = func.lir_vreg_kinds[reg]
    if not stage1_lir_reg_kind_equal(actual, expected) then {
        return Result.error(problem: stage1_lir_error(
            kind: Stage1LirErrorKind.lir_invalid_register,
            message: context + ": " + what + " expects v" + string(reg) + " to have kind "
                + stage1_lir_reg_kind_text(expected) + ", found "
                + stage1_lir_reg_kind_text(actual)))
    }
    return Result.ok(value: ())
}

function stage1_lir_check_reg_kind(func: Stage1LirFunc, reg: integer, expected: Stage1LirRegKind, context: string, what: string) -> Result<unit, Stage1LirError> {
    when stage1_lir_require_reg(func, reg, context, what) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return stage1_lir_require_reg_kind(func, reg, expected, context, what)
}

function stage1_lir_symbol_valid(text: string) -> boolean {
    if text.length() == 0 then {
        return false
    }
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        if code <= 32 or code == 127 then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_lir_label_exists(blocks: [Stage1LirBlock], label: integer) -> boolean {
    let mutable i = 0
    while i < blocks.length() {
        if blocks[i].block_label == label then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_lir_label_index(blocks: [Stage1LirBlock], label: integer) -> integer {
    let mutable i = 0
    while i < blocks.length() {
        if blocks[i].block_label == label then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_lir_validate_instr(func: Stage1LirFunc, block_label: integer, index: integer, instr: Stage1LirInstr) -> Result<unit, Stage1LirError> {
    let context = stage1_lir_instr_context(func.lir_name, block_label, index)
    let i64_kind = Stage1LirRegKind.rk_i64
    let bool_kind = Stage1LirRegKind.rk_bool
    when instr is {
        Stage1LirInstr.li_const_i64(dst: dst, value: _value) => {
            when stage1_lir_check_reg_kind(func, dst, i64_kind, context, "const.i64 destination") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Stage1LirInstr.li_const_bool(dst: dst, value: _value) => {
            when stage1_lir_check_reg_kind(func, dst, bool_kind, context, "const.bool destination") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Stage1LirInstr.li_const_char(dst: dst, value: _value) => {
            when stage1_lir_check_reg_kind(func, dst, Stage1LirRegKind.rk_char, context, "const.char destination") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Stage1LirInstr.li_const_float_bits(dst: dst, bits: _bits) => {
            when stage1_lir_check_reg_kind(func, dst, Stage1LirRegKind.rk_float, context, "const.float_bits destination") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Stage1LirInstr.li_mov(dst: dst, src: src, kind: kind) => {
            when stage1_lir_check_reg_kind(func, dst, kind, context, "mov destination") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            when stage1_lir_check_reg_kind(func, src, kind, context, "mov source") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Stage1LirInstr.li_unary(dst: dst, op: op, width: width, src: src) => {
            let expected = stage1_lir_width_kind(width)
            let mutable width_ok = true
            when op is {
                Stage1LirUnaryOp.lu_not => {
                    if not stage1_lir_width_is_bool(width) then {
                        width_ok = false
                    }
                }
                Stage1LirUnaryOp.lu_neg => {
                    if not stage1_lir_width_is_i64(width) and not stage1_lir_width_is_float(width) then {
                        width_ok = false
                    }
                }
                Stage1LirUnaryOp.lu_bitnot => {
                    if not stage1_lir_width_is_i64(width) then {
                        width_ok = false
                    }
                }
            }
            if not width_ok then {
                return Result.error(problem: stage1_lir_error(
                    kind: Stage1LirErrorKind.lir_invalid_register,
                    message: context + ": unary " + stage1_lir_unary_op_text(op)
                        + " is not valid for width " + stage1_lir_width_text(width)))
            }
            when stage1_lir_check_reg_kind(func, dst, expected, context, "unary destination") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            when stage1_lir_check_reg_kind(func, src, expected, context, "unary source") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Stage1LirInstr.li_binary(dst: dst, op: op, width: width, left: left, right: right) => {
            let expected = stage1_lir_width_kind(width)
            let mutable op_width_ok = true
            when op is {
                Stage1LirAluOp.la_add => {
                    if not stage1_lir_width_is_i64(width) and not stage1_lir_width_is_float(width) then { op_width_ok = false }
                }
                Stage1LirAluOp.la_sub => {
                    if not stage1_lir_width_is_i64(width) and not stage1_lir_width_is_float(width) then { op_width_ok = false }
                }
                Stage1LirAluOp.la_mul => {
                    if not stage1_lir_width_is_i64(width) and not stage1_lir_width_is_float(width) then { op_width_ok = false }
                }
                Stage1LirAluOp.la_div => {
                    if not stage1_lir_width_is_i64(width) and not stage1_lir_width_is_float(width) then { op_width_ok = false }
                }
                Stage1LirAluOp.la_rem => {
                    if not stage1_lir_width_is_i64(width) then { op_width_ok = false }
                }
                Stage1LirAluOp.la_shl => {
                    if not stage1_lir_width_is_i64(width) then { op_width_ok = false }
                }
                Stage1LirAluOp.la_shr => {
                    if not stage1_lir_width_is_i64(width) then { op_width_ok = false }
                }
                Stage1LirAluOp.la_and => {
                    if not stage1_lir_width_is_i64(width) and not stage1_lir_width_is_bool(width) then { op_width_ok = false }
                }
                Stage1LirAluOp.la_or => {
                    if not stage1_lir_width_is_i64(width) and not stage1_lir_width_is_bool(width) then { op_width_ok = false }
                }
                Stage1LirAluOp.la_xor => {
                    if not stage1_lir_width_is_i64(width) and not stage1_lir_width_is_bool(width) then { op_width_ok = false }
                }
            }
            if not op_width_ok then {
                return Result.error(problem: stage1_lir_error(
                    kind: Stage1LirErrorKind.lir_invalid_register,
                    message: context + ": binary " + stage1_lir_alu_op_text(op)
                        + " is not valid for width " + stage1_lir_width_text(width)))
            }
            when stage1_lir_check_reg_kind(func, dst, expected, context, "binary destination") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            when stage1_lir_check_reg_kind(func, left, expected, context, "binary left operand") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            when stage1_lir_check_reg_kind(func, right, expected, context, "binary right operand") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Stage1LirInstr.li_cmp(dst: dst, op: op, width: width, left: left, right: right) => {
            let expected = stage1_lir_width_kind(width)
            let mutable op_ok = true
            if stage1_lir_width_is_bool(width) then {
                when op is {
                    Stage1LirCmpOp.lc_eq => { }
                    Stage1LirCmpOp.lc_ne => { }
                    _ => { op_ok = false }
                }
            }
            if not op_ok then {
                return Result.error(problem: stage1_lir_error(
                    kind: Stage1LirErrorKind.lir_invalid_register,
                    message: context + ": comparison " + stage1_lir_cmp_op_text(op)
                        + " is not valid for width bool"))
            }
            when stage1_lir_check_reg_kind(func, left, expected, context, "cmp left operand") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            when stage1_lir_check_reg_kind(func, right, expected, context, "cmp right operand") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            when stage1_lir_check_reg_kind(func, dst, bool_kind, context, "cmp destination") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Stage1LirInstr.li_convert(dst: dst, src: src, op: op) => {
            when op is {
                Stage1LirConvertOp.lv_int_to_float => {
                    when stage1_lir_check_reg_kind(func, src, i64_kind, context, "convert.int_to_float source") is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                    when stage1_lir_check_reg_kind(func, dst, Stage1LirRegKind.rk_float, context, "convert.int_to_float destination") is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
                Stage1LirConvertOp.lv_float_to_int => {
                    when stage1_lir_check_reg_kind(func, src, Stage1LirRegKind.rk_float, context, "convert.float_to_int source") is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                    when stage1_lir_check_reg_kind(func, dst, i64_kind, context, "convert.float_to_int destination") is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
            }
        }
        Stage1LirInstr.li_load_param(dst: dst, index: index, kind: kind) => {
            when stage1_lir_check_reg_kind(func, dst, kind, context, "load_param destination") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            if index < 0 or index >= func.lir_params.length() then {
                return Result.error(problem: stage1_lir_error(
                    kind: Stage1LirErrorKind.lir_invalid_register,
                    message: context + ": load_param index " + string(index)
                        + " is out of range [0, " + string(func.lir_params.length()) + ")"))
            }
        }
        Stage1LirInstr.li_store_param(index: index, src: src, kind: kind) => {
            when stage1_lir_check_reg_kind(func, src, kind, context, "store_param source") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            if index < 0 or index >= func.lir_params.length() then {
                return Result.error(problem: stage1_lir_error(
                    kind: Stage1LirErrorKind.lir_invalid_register,
                    message: context + ": store_param index " + string(index)
                        + " is out of range [0, " + string(func.lir_params.length()) + ")"))
            }
        }
        Stage1LirInstr.li_load_slot(dst: dst, slot: slot, width: width) => {
            let expected = stage1_lir_width_kind(width)
            when stage1_lir_check_reg_kind(func, dst, expected, context, "load_slot destination") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            if slot < 0 or slot >= func.lir_frame_slots then {
                return Result.error(problem: stage1_lir_error(
                    kind: Stage1LirErrorKind.lir_invalid_frame,
                    message: context + ": load_slot slot " + string(slot)
                        + " is out of range [0, " + string(func.lir_frame_slots) + ")"))
            }
        }
        Stage1LirInstr.li_store_slot(slot: slot, src: src, width: width) => {
            let expected = stage1_lir_width_kind(width)
            when stage1_lir_check_reg_kind(func, src, expected, context, "store_slot source") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            if slot < 0 or slot >= func.lir_frame_slots then {
                return Result.error(problem: stage1_lir_error(
                    kind: Stage1LirErrorKind.lir_invalid_frame,
                    message: context + ": store_slot slot " + string(slot)
                        + " is out of range [0, " + string(func.lir_frame_slots) + ")"))
            }
        }
        Stage1LirInstr.li_call(dst: dst, target: target, args: args) => {
            let mutable target_name = ""
            when target is {
                Stage1LirCallTarget.lcall_internal(name: name) => { target_name = name }
                Stage1LirCallTarget.lcall_runtime(symbol: symbol) => { target_name = symbol }
            }
            if not stage1_lir_symbol_valid(target_name) then {
                return Result.error(problem: stage1_lir_error(
                    kind: Stage1LirErrorKind.lir_invalid_metadata,
                    message: context + ": call target must be a non-empty symbol without whitespace"))
            }
            let mutable ai = 0
            while ai < args.length() {
                when stage1_lir_require_reg(func, args[ai], context, "call argument #" + string(ai)) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                ai += 1
            }
            when dst is {
                Option.some(value: reg) => {
                    when stage1_lir_require_reg(func, reg, context, "call destination") is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
                Option.none => { }
            }
        }
    }
    return Result.ok(value: ())
}

function stage1_lir_validate_term(func: Stage1LirFunc, block_index: integer, block: Stage1LirBlock, term: Stage1LirTerm) -> Result<unit, Stage1LirError> {
    let context = stage1_lir_term_context(func.lir_name, block.block_label)
    when term is {
        Stage1LirTerm.lt_jump(label: label) => {
            if not stage1_lir_label_exists(func.lir_body, label) then {
                return Result.error(problem: stage1_lir_error(
                    kind: Stage1LirErrorKind.lir_invalid_label,
                    message: context + ": jump target L" + string(label) + " does not name a block"))
            }
        }
        Stage1LirTerm.lt_jump_if(cond: cond, label: label, when_true: _when_true) => {
            when stage1_lir_check_reg_kind(func, cond, Stage1LirRegKind.rk_bool, context, "jump_if condition") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            if not stage1_lir_label_exists(func.lir_body, label) then {
                return Result.error(problem: stage1_lir_error(
                    kind: Stage1LirErrorKind.lir_invalid_label,
                    message: context + ": jump_if target L" + string(label) + " does not name a block"))
            }
            if block_index + 1 >= func.lir_body.length() then {
                return Result.error(problem: stage1_lir_error(
                    kind: Stage1LirErrorKind.lir_invalid_terminator,
                    message: context + ": jump_if in the last block has no fallthrough block"))
            }
        }
        Stage1LirTerm.lt_branch(cond: cond, true_label: true_label, false_label: false_label) => {
            when stage1_lir_check_reg_kind(func, cond, Stage1LirRegKind.rk_bool, context, "branch condition") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            if not stage1_lir_label_exists(func.lir_body, true_label) then {
                return Result.error(problem: stage1_lir_error(
                    kind: Stage1LirErrorKind.lir_invalid_label,
                    message: context + ": branch true target L" + string(true_label) + " does not name a block"))
            }
            if not stage1_lir_label_exists(func.lir_body, false_label) then {
                return Result.error(problem: stage1_lir_error(
                    kind: Stage1LirErrorKind.lir_invalid_label,
                    message: context + ": branch false target L" + string(false_label) + " does not name a block"))
            }
        }
        Stage1LirTerm.lt_return(value: value) => {
            when value is {
                Option.some(value: reg) => {
                    when stage1_lir_require_reg(func, reg, context, "return value") is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
                Option.none => { }
            }
        }
    }
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- defined-before-use dataflow

function stage1_lir_instr_dst(instr: Stage1LirInstr) -> Option<integer> {
    when instr is {
        Stage1LirInstr.li_const_i64(dst: dst, value: _value) => { return Option.some(value: dst) }
        Stage1LirInstr.li_const_bool(dst: dst, value: _value) => { return Option.some(value: dst) }
        Stage1LirInstr.li_const_char(dst: dst, value: _value) => { return Option.some(value: dst) }
        Stage1LirInstr.li_const_float_bits(dst: dst, bits: _bits) => { return Option.some(value: dst) }
        Stage1LirInstr.li_mov(dst: dst, src: _src, kind: _kind) => { return Option.some(value: dst) }
        Stage1LirInstr.li_unary(dst: dst, op: _op, width: _width, src: _src) => { return Option.some(value: dst) }
        Stage1LirInstr.li_binary(dst: dst, op: _op, width: _width, left: _left, right: _right) => { return Option.some(value: dst) }
        Stage1LirInstr.li_cmp(dst: dst, op: _op, width: _width, left: _left, right: _right) => { return Option.some(value: dst) }
        Stage1LirInstr.li_convert(dst: dst, src: _src, op: _op) => { return Option.some(value: dst) }
        Stage1LirInstr.li_load_param(dst: dst, index: _index, kind: _kind) => { return Option.some(value: dst) }
        Stage1LirInstr.li_store_param(index: _index, src: _src, kind: _kind) => { return Option.none }
        Stage1LirInstr.li_load_slot(dst: dst, slot: _slot, width: _width) => { return Option.some(value: dst) }
        Stage1LirInstr.li_store_slot(slot: _slot, src: _src, width: _width) => { return Option.none }
        Stage1LirInstr.li_call(dst: dst, target: _target, args: _args) => { return dst }
    }
    return Option.none
}

function stage1_lir_mark_def(mutable local: [boolean], instr: Stage1LirInstr) {
    when stage1_lir_instr_dst(instr) is {
        Option.some(value: dst) => { local[dst] = true }
        Option.none => { }
    }
}

function stage1_lir_check_use(local: [boolean], context: string, reg: integer, what: string) -> Result<unit, Stage1LirError> {
    let mutable defined = false
    if reg >= 0 and reg < local.length() then {
        defined = local[reg]
    }
    if not defined then {
        return Result.error(problem: stage1_lir_error(
            kind: Stage1LirErrorKind.lir_undefined_use,
            message: context + ": " + what + " uses v" + string(reg)
                + " before it is defined on all paths"))
    }
    return Result.ok(value: ())
}

function stage1_lir_check_instr_uses(mutable local: [boolean], func: Stage1LirFunc, block_label: integer, instr_index: integer, instr: Stage1LirInstr) -> Result<unit, Stage1LirError> {
    let context = stage1_lir_instr_context(func.lir_name, block_label, instr_index)
    when instr is {
        Stage1LirInstr.li_const_i64(dst: _dst, value: _value) => { }
        Stage1LirInstr.li_const_bool(dst: _dst, value: _value) => { }
        Stage1LirInstr.li_const_char(dst: _dst, value: _value) => { }
        Stage1LirInstr.li_const_float_bits(dst: _dst, bits: _bits) => { }
        Stage1LirInstr.li_mov(dst: _dst, src: src, kind: _kind) => {
            when stage1_lir_check_use(local, context, src, "mov source") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Stage1LirInstr.li_unary(dst: _dst, op: _op, width: _width, src: src) => {
            when stage1_lir_check_use(local, context, src, "unary source") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Stage1LirInstr.li_binary(dst: _dst, op: _op, width: _width, left: left, right: right) => {
            when stage1_lir_check_use(local, context, left, "binary left operand") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            when stage1_lir_check_use(local, context, right, "binary right operand") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Stage1LirInstr.li_cmp(dst: _dst, op: _op, width: _width, left: left, right: right) => {
            when stage1_lir_check_use(local, context, left, "cmp left operand") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            when stage1_lir_check_use(local, context, right, "cmp right operand") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Stage1LirInstr.li_convert(dst: _dst, src: src, op: _op) => {
            when stage1_lir_check_use(local, context, src, "convert source") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Stage1LirInstr.li_load_param(dst: _dst, index: _index, kind: _kind) => { }
        Stage1LirInstr.li_store_param(index: _index, src: src, kind: _kind) => {
            when stage1_lir_check_use(local, context, src, "store_param source") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Stage1LirInstr.li_load_slot(dst: _dst, slot: _slot, width: _width) => { }
        Stage1LirInstr.li_store_slot(slot: _slot, src: src, width: _width) => {
            when stage1_lir_check_use(local, context, src, "store_slot source") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Stage1LirInstr.li_call(dst: _dst, target: _target, args: args) => {
            let mutable ai = 0
            while ai < args.length() {
                when stage1_lir_check_use(local, context, args[ai], "call argument #" + string(ai)) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                ai += 1
            }
        }
    }
    stage1_lir_mark_def(local, instr)
    return Result.ok(value: ())
}

function stage1_lir_check_term_uses(local: [boolean], func: Stage1LirFunc, block_label: integer, term: Stage1LirTerm) -> Result<unit, Stage1LirError> {
    let context = stage1_lir_term_context(func.lir_name, block_label)
    when term is {
        Stage1LirTerm.lt_jump(label: _label) => { }
        Stage1LirTerm.lt_jump_if(cond: cond, label: _label, when_true: _when_true) => {
            when stage1_lir_check_use(local, context, cond, "jump_if condition") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Stage1LirTerm.lt_branch(cond: cond, true_label: _true_label, false_label: _false_label) => {
            when stage1_lir_check_use(local, context, cond, "branch condition") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Stage1LirTerm.lt_return(value: value) => {
            when value is {
                Option.some(value: reg) => {
                    when stage1_lir_check_use(local, context, reg, "return value") is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
                Option.none => { }
            }
        }
    }
    return Result.ok(value: ())
}

function stage1_lir_block_successor_indices(blocks: [Stage1LirBlock], block_index: integer) -> [integer] {
    let mutable out: [integer] = []
    let block = blocks[block_index]
    when block.block_terminator is {
        Option.some(value: term) => {
            when term is {
                Stage1LirTerm.lt_jump(label: label) => {
                    let target = stage1_lir_label_index(blocks, label)
                    if target >= 0 then {
                        out.push(target)
                    }
                }
                Stage1LirTerm.lt_jump_if(cond: _cond, label: label, when_true: _when_true) => {
                    let target = stage1_lir_label_index(blocks, label)
                    if target >= 0 then {
                        out.push(target)
                    }
                    if block_index + 1 < blocks.length() then {
                        out.push(block_index + 1)
                    }
                }
                Stage1LirTerm.lt_branch(cond: _cond, true_label: true_label, false_label: false_label) => {
                    let true_target = stage1_lir_label_index(blocks, true_label)
                    if true_target >= 0 then {
                        out.push(true_target)
                    }
                    let false_target = stage1_lir_label_index(blocks, false_label)
                    if false_target >= 0 then {
                        out.push(false_target)
                    }
                }
                Stage1LirTerm.lt_return(value: _value) => { }
            }
        }
        Option.none => { }
    }
    return out
}

function stage1_lir_successor_contains(succs: [integer], index: integer) -> boolean {
    let mutable i = 0
    while i < succs.length() {
        if succs[i] == index then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_lir_verify_dataflow(func: Stage1LirFunc) -> Result<unit, Stage1LirError> {
    let blocks = func.lir_body
    let nblocks = blocks.length()
    let nv = func.lir_vreg_count
    let mutable reachable: [boolean] = []
    let mutable bi = 0
    while bi < nblocks {
        reachable.push(false)
        bi += 1
    }
    let mutable stack: [integer] = []
    stack.push(0)
    reachable[0] = true
    while stack.length() > 0 {
        let current = stack[stack.length() - 1]
        stack.pop()
        let succs = stage1_lir_block_successor_indices(blocks, current)
        let mutable si = 0
        while si < succs.length() {
            let next = succs[si]
            if not reachable[next] then {
                reachable[next] = true
                stack.push(next)
            }
            si += 1
        }
    }
    let total = nblocks * nv
    let mutable in_state: [boolean] = []
    let mutable out_state: [boolean] = []
    let mutable i = 0
    while i < total {
        in_state.push(true)
        out_state.push(true)
        i += 1
    }
    // Entry block starts with only the parameters defined.
    i = 0
    while i < nv {
        in_state[i] = false
        out_state[i] = false
        i += 1
    }
    i = 0
    while i < func.lir_params.length() {
        let reg = func.lir_params[i]
        if reg >= 0 and reg < nv then {
            in_state[reg] = true
            out_state[reg] = true
        }
        i += 1
    }
    let mutable changed = true
    while changed {
        changed = false
        let mutable b = 0
        while b < nblocks {
            let mutable local: [boolean] = []
            let mutable v = 0
            while v < nv {
                local.push(in_state[b * nv + v])
                v += 1
            }
            let mutable ii = 0
            while ii < blocks[b].block_instrs.length() {
                stage1_lir_mark_def(local, blocks[b].block_instrs[ii])
                ii += 1
            }
            v = 0
            while v < nv {
                out_state[b * nv + v] = local[v]
                v += 1
            }
            b += 1
        }
        b = 1
        while b < nblocks {
            if reachable[b] then {
                let mutable candidate: [boolean] = []
                let mutable v = 0
                while v < nv {
                    candidate.push(true)
                    v += 1
                }
                let mutable any_pred = false
                let mutable p = 0
                while p < nblocks {
                    if reachable[p] then {
                        let succs = stage1_lir_block_successor_indices(blocks, p)
                        if stage1_lir_successor_contains(succs, b) then {
                            any_pred = true
                            v = 0
                            while v < nv {
                                if not out_state[p * nv + v] then {
                                    candidate[v] = false
                                }
                                v += 1
                            }
                        }
                    }
                    p += 1
                }
                if any_pred then {
                    v = 0
                    while v < nv {
                        let idx = b * nv + v
                        if in_state[idx] != candidate[v] then {
                            in_state[idx] = candidate[v]
                            changed = true
                        }
                        v += 1
                    }
                }
            }
            b += 1
        }
    }
    // Final pass: check uses with the converged must-defined sets.
    let mutable b = 0
    while b < nblocks {
        if reachable[b] then {
            let mutable local: [boolean] = []
            let mutable v = 0
            while v < nv {
                local.push(in_state[b * nv + v])
                v += 1
            }
            let block = blocks[b]
            let mutable ii = 0
            while ii < block.block_instrs.length() {
                when stage1_lir_check_instr_uses(local, func, block.block_label, ii, block.block_instrs[ii]) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                ii += 1
            }
            when block.block_terminator is {
                Option.some(value: term) => {
                    when stage1_lir_check_term_uses(local, func, block.block_label, term) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
                Option.none => { }
            }
        }
        b += 1
    }
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- verify

function stage1_lir_verify_function(func: Stage1LirFunc) -> Result<unit, Stage1LirError> {
    if func.lir_name.length() == 0 then {
        return Result.error(problem: stage1_lir_error(
            kind: Stage1LirErrorKind.lir_invalid_metadata,
            message: "function name must not be empty"))
    }
    if func.lir_vreg_count < 0 then {
        return Result.error(problem: stage1_lir_error(
            kind: Stage1LirErrorKind.lir_invalid_metadata,
            message: "function `" + func.lir_name + "`: virtual register count must not be negative"))
    }
    if func.lir_vreg_kinds.length() != func.lir_vreg_count then {
        return Result.error(problem: stage1_lir_error(
            kind: Stage1LirErrorKind.lir_invalid_metadata,
            message: "function `" + func.lir_name + "`: virtual register kind table has "
                + string(func.lir_vreg_kinds.length()) + " entries, expected "
                + string(func.lir_vreg_count)))
    }
    if func.lir_frame_slots < 0 then {
        return Result.error(problem: stage1_lir_error(
            kind: Stage1LirErrorKind.lir_invalid_frame,
            message: "function `" + func.lir_name + "`: frame slot count must not be negative"))
    }
    // Parameters: valid and unique virtual registers.
    let mutable param_seen: [boolean] = []
    let mutable pi = 0
    while pi < func.lir_vreg_count {
        param_seen.push(false)
        pi += 1
    }
    pi = 0
    while pi < func.lir_params.length() {
        let reg = func.lir_params[pi]
        if reg < 0 or reg >= func.lir_vreg_count then {
            return Result.error(problem: stage1_lir_error(
                kind: Stage1LirErrorKind.lir_invalid_register,
                message: "function `" + func.lir_name + "`: parameter #" + string(pi)
                    + " uses virtual register v" + string(reg) + " out of range [0, "
                    + string(func.lir_vreg_count) + ")"))
        }
        if param_seen[reg] then {
            return Result.error(problem: stage1_lir_error(
                kind: Stage1LirErrorKind.lir_invalid_register,
                message: "function `" + func.lir_name + "`: duplicate parameter virtual register v"
                    + string(reg)))
        }
        param_seen[reg] = true
        pi += 1
    }
    // GC root slots: valid, unique stack slot indices.
    let mutable root_seen: [boolean] = []
    pi = 0
    while pi < func.lir_frame_slots {
        root_seen.push(false)
        pi += 1
    }
    let mutable ri = 0
    while ri < func.lir_gc_root_slots.length() {
        let slot = func.lir_gc_root_slots[ri]
        if slot < 0 or slot >= func.lir_frame_slots then {
            return Result.error(problem: stage1_lir_error(
                kind: Stage1LirErrorKind.lir_invalid_frame,
                message: "function `" + func.lir_name + "`: GC root slot " + string(slot)
                    + " is out of range [0, " + string(func.lir_frame_slots) + ")"))
        }
        if root_seen[slot] then {
            return Result.error(problem: stage1_lir_error(
                kind: Stage1LirErrorKind.lir_invalid_frame,
                message: "function `" + func.lir_name + "`: duplicate GC root slot " + string(slot)))
        }
        root_seen[slot] = true
        ri += 1
    }
    if func.lir_body.length() == 0 then {
        return Result.error(problem: stage1_lir_error(
            kind: Stage1LirErrorKind.lir_invalid_metadata,
            message: "function `" + func.lir_name + "` has no basic blocks"))
    }
    // Block labels: non-negative and unique.
    let mutable seen_labels: [integer] = []
    let mutable bi = 0
    while bi < func.lir_body.length() {
        let block = func.lir_body[bi]
        if block.block_label < 0 then {
            return Result.error(problem: stage1_lir_error(
                kind: Stage1LirErrorKind.lir_invalid_label,
                message: "function `" + func.lir_name + "`: block label L" + string(block.block_label)
                    + " must not be negative"))
        }
        let mutable li = 0
        while li < seen_labels.length() {
            if seen_labels[li] == block.block_label then {
                return Result.error(problem: stage1_lir_error(
                    kind: Stage1LirErrorKind.lir_invalid_label,
                    message: "function `" + func.lir_name + "`: duplicate block label L"
                        + string(block.block_label)))
            }
            li += 1
        }
        seen_labels.push(block.block_label)
        bi += 1
    }
    // Structural check of instructions and terminators.
    bi = 0
    while bi < func.lir_body.length() {
        let block = func.lir_body[bi]
        let mutable ii = 0
        while ii < block.block_instrs.length() {
            when stage1_lir_validate_instr(func, block.block_label, ii, block.block_instrs[ii]) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            ii += 1
        }
        when block.block_terminator is {
            Option.some(value: term) => {
                when stage1_lir_validate_term(func, bi, block, term) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            Option.none => {
                return Result.error(problem: stage1_lir_error(
                    kind: Stage1LirErrorKind.lir_missing_terminator,
                    message: "function `" + func.lir_name + "` block L"
                        + string(block.block_label) + " is missing a terminator"))
            }
        }
        bi += 1
    }
    return stage1_lir_verify_dataflow(func)
}

function stage1_lir_name_in(names: [string], name: string) -> boolean {
    let mutable i = 0
    while i < names.length() {
        if names[i] == name then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_lir_program_has_function(program: Stage1LirProgram, name: string) -> boolean {
    let mutable i = 0
    while i < program.lir_functions.length() {
        if program.lir_functions[i].lir_name == name then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_lir_verify_program(program: Stage1LirProgram) -> Result<unit, Stage1LirError> {
    let mutable names: [string] = []
    let mutable i = 0
    while i < program.lir_functions.length() {
        let name = program.lir_functions[i].lir_name
        if stage1_lir_name_in(names, name) then {
            return Result.error(problem: stage1_lir_error(
                kind: Stage1LirErrorKind.lir_invalid_metadata,
                message: "duplicate function name `" + name + "`"))
        }
        names.push(name)
        i += 1
    }
    if program.lir_main.length() == 0 then {
        return Result.error(problem: stage1_lir_error(
            kind: Stage1LirErrorKind.lir_invalid_metadata,
            message: "program main name must not be empty"))
    }
    if not stage1_lir_name_in(names, program.lir_main) then {
        return Result.error(problem: stage1_lir_error(
            kind: Stage1LirErrorKind.lir_unresolved_target,
            message: "program main `" + program.lir_main + "` does not name a function"))
    }
    i = 0
    while i < program.lir_functions.length() {
        when stage1_lir_verify_function(program.lir_functions[i]) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        i += 1
    }
    // Internal call targets must resolve to a function label in the program.
    i = 0
    while i < program.lir_functions.length() {
        let func = program.lir_functions[i]
        let mutable bi = 0
        while bi < func.lir_body.length() {
            let block = func.lir_body[bi]
            let mutable ii = 0
            while ii < block.block_instrs.length() {
                when block.block_instrs[ii] is {
                    Stage1LirInstr.li_call(dst: _dst, target: target, args: _args) => {
                        when target is {
                            Stage1LirCallTarget.lcall_internal(name: name) => {
                                if not stage1_lir_name_in(names, name) then {
                                    return Result.error(problem: stage1_lir_error(
                                        kind: Stage1LirErrorKind.lir_unresolved_target,
                                        message: stage1_lir_instr_context(func.lir_name, block.block_label, ii)
                                            + ": internal call target `" + name + "` does not name a function"))
                                }
                            }
                            Stage1LirCallTarget.lcall_runtime(symbol: _symbol) => { }
                        }
                    }
                    _ => { }
                }
                ii += 1
            }
            bi += 1
        }
        i += 1
    }
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- XIR -> LIR subset adapter

function stage1_lir_xir_slot_kind(kinds: [Stage1LirRegKind], slot: integer, func_name: string, instruction_index: integer) -> Result<Stage1LirRegKind, Stage1LirError> {
    if slot < 0 or slot >= kinds.length() then {
        return Result.error(problem: stage1_lir_error(
            kind: Stage1LirErrorKind.lir_invalid_xir,
            message: "function `" + func_name + "` instruction #" + string(instruction_index)
                + ": references out-of-range XIR slot t" + string(slot)))
    }
    return Result.ok(value: kinds[slot])
}

function stage1_lir_xir_kinds(func: Stage1XirFunc) -> Result<[Stage1LirRegKind], Stage1LirError> {
    if func.xnslots < 0 then {
        return Result.error(problem: stage1_lir_error(
            kind: Stage1LirErrorKind.lir_invalid_xir,
            message: "function `" + func.xname + "`: XIR slot count must not be negative"))
    }
    if func.xslot_kinds.length() != func.xnslots then {
        return Result.error(problem: stage1_lir_error(
            kind: Stage1LirErrorKind.lir_invalid_xir,
            message: "function `" + func.xname + "`: XIR slot kind table has "
                + string(func.xslot_kinds.length()) + " entries, expected " + string(func.xnslots)))
    }
    let mutable kinds: [Stage1LirRegKind] = []
    let mutable i = 0
    while i < func.xnslots {
        when func.xslot_kinds[i] is {
            Stage1XirScalarKind.sk_int => { kinds.push(Stage1LirRegKind.rk_i64) }
            Stage1XirScalarKind.sk_bool => { kinds.push(Stage1LirRegKind.rk_bool) }
            Stage1XirScalarKind.sk_char => { kinds.push(Stage1LirRegKind.rk_char) }
            Stage1XirScalarKind.sk_float => { kinds.push(Stage1LirRegKind.rk_float) }
            _ => {
                return Result.error(problem: stage1_lir_error(
                    kind: Stage1LirErrorKind.lir_unsupported,
                    message: "function `" + func.xname + "` slot t" + string(i)
                        + ": unsupported XIR scalar kind for LIR subset (only integer/boolean/char/float supported)"))
            }
        }
        i += 1
    }
    return Result.ok(value: kinds)
}

function stage1_lir_xir_unary_op(op: string, dst_kind: Stage1LirRegKind) -> Result<Option<Stage1LirUnaryOp>, Stage1LirError> {
    // Returns None for unary `+` (implemented as a move) and Some(op) otherwise.
    if op == "not" then { return Result.ok(value: Option.some(value: Stage1LirUnaryOp.lu_not)) }
    if op == "-" then { return Result.ok(value: Option.some(value: Stage1LirUnaryOp.lu_neg)) }
    if op == "~" then { return Result.ok(value: Option.some(value: Stage1LirUnaryOp.lu_bitnot)) }
    if op == "+" then { return Result.ok(value: Option.none) }
    return Result.error(problem: stage1_lir_error(
        kind: Stage1LirErrorKind.lir_unsupported,
        message: "unsupported XIR unary operator `" + op + "`"))
}

function stage1_lir_map_xir_instr(func_name: string, index: integer, instr: Stage1XirInstr, kinds: [Stage1LirRegKind], function_names: [string]) -> Result<Option<Stage1LirInstr>, Stage1LirError> {
    when instr is {
        Stage1XirInstr.i_const_int(payload: p) => {
            return Result.ok(value: Option.some(value: Stage1LirInstr.li_const_i64(dst: p.dst, value: p.value)))
        }
        Stage1XirInstr.i_const_bool(payload: p) => {
            return Result.ok(value: Option.some(value: Stage1LirInstr.li_const_bool(dst: p.dst, value: p.value)))
        }
        Stage1XirInstr.i_const_char(payload: p) => {
            return Result.ok(value: Option.some(value: Stage1LirInstr.li_const_char(dst: p.dst, value: p.value)))
        }
        Stage1XirInstr.i_const_float_bits(payload: p) => {
            return Result.ok(value: Option.some(value: Stage1LirInstr.li_const_float_bits(dst: p.dst, bits: p.bits)))
        }
        Stage1XirInstr.i_move(payload: p) => {
            let mutable kind = Stage1LirRegKind.rk_i64
            when stage1_lir_xir_slot_kind(kinds, p.dst, func_name, index) is {
                Result.ok(value: k) => { kind = k }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            return Result.ok(value: Option.some(value: Stage1LirInstr.li_mov(dst: p.dst, src: p.src, kind: kind)))
        }
        Stage1XirInstr.i_unary(payload: p) => {
            let mutable dst_kind = Stage1LirRegKind.rk_i64
            when stage1_lir_xir_slot_kind(kinds, p.dst, func_name, index) is {
                Result.ok(value: k) => { dst_kind = k }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            when stage1_lir_xir_unary_op(p.op, dst_kind) is {
                Result.ok(value: mapped) => {
                    when mapped is {
                        Option.some(value: op) => {
                            let mutable width = Stage1LirWidth.lw_i64
                            if stage1_lir_reg_kind_equal(dst_kind, Stage1LirRegKind.rk_bool) then {
                                width = Stage1LirWidth.lw_bool
                            }
                            if stage1_lir_reg_kind_equal(dst_kind, Stage1LirRegKind.rk_char) then {
                                width = Stage1LirWidth.lw_char
                            }
                            if stage1_lir_reg_kind_equal(dst_kind, Stage1LirRegKind.rk_float) then {
                                width = Stage1LirWidth.lw_float
                            }
                            return Result.ok(value: Option.some(value: Stage1LirInstr.li_unary(
                                dst: p.dst, op: op, width: width, src: p.src)))
                        }
                        Option.none => {
                            // Unary `+` is the identity on scalar values.
                            return Result.ok(value: Option.some(value: Stage1LirInstr.li_mov(
                                dst: p.dst, src: p.src, kind: dst_kind)))
                        }
                    }
                }
                Result.error(problem: e) => {
                    return Result.error(problem: Stage1LirError(
                        kind: e.kind,
                        message: "function `" + func_name + "` instruction #" + string(index) + ": " + e.message))
                }
            }
        }
        Stage1XirInstr.i_binary(payload: p) => {
            let op = p.op
            let mutable kind = Stage1LirRegKind.rk_i64
            when stage1_lir_xir_slot_kind(kinds, p.left, func_name, index) is {
                Result.ok(value: k) => { kind = k }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let mutable width = Stage1LirWidth.lw_i64
            if stage1_lir_reg_kind_equal(kind, Stage1LirRegKind.rk_bool) then {
                width = Stage1LirWidth.lw_bool
            }
            if stage1_lir_reg_kind_equal(kind, Stage1LirRegKind.rk_char) then {
                width = Stage1LirWidth.lw_char
            }
            let mutable is_float_kind = false
            if stage1_lir_reg_kind_equal(kind, Stage1LirRegKind.rk_float) then {
                width = Stage1LirWidth.lw_float
                is_float_kind = true
            }
            let mutable arith_width = Stage1LirWidth.lw_i64
            if is_float_kind then {
                arith_width = Stage1LirWidth.lw_float
            }
            let mutable alu_op = Stage1LirAluOp.la_add
            let mutable is_alu = false
            if op == "+" then {
                alu_op = Stage1LirAluOp.la_add
                is_alu = true
                width = arith_width
            } else if op == "-" then {
                alu_op = Stage1LirAluOp.la_sub
                is_alu = true
                width = arith_width
            } else if op == "*" then {
                alu_op = Stage1LirAluOp.la_mul
                is_alu = true
                width = arith_width
            } else if op == "/" then {
                alu_op = Stage1LirAluOp.la_div
                is_alu = true
                width = arith_width
            } else if op == "%" then {
                alu_op = Stage1LirAluOp.la_rem
                is_alu = true
                if is_float_kind then {
                    width = Stage1LirWidth.lw_float
                } else {
                    width = Stage1LirWidth.lw_i64
                }
            } else if op == "<<" then {
                alu_op = Stage1LirAluOp.la_shl
                is_alu = true
                if is_float_kind then {
                    width = Stage1LirWidth.lw_float
                } else {
                    width = Stage1LirWidth.lw_i64
                }
            } else if op == ">>" then {
                alu_op = Stage1LirAluOp.la_shr
                is_alu = true
                if is_float_kind then {
                    width = Stage1LirWidth.lw_float
                } else {
                    width = Stage1LirWidth.lw_i64
                }
            } else if op == "&" then {
                alu_op = Stage1LirAluOp.la_and
                is_alu = true
            } else if op == "|" then {
                alu_op = Stage1LirAluOp.la_or
                is_alu = true
            } else if op == "^" then {
                alu_op = Stage1LirAluOp.la_xor
                is_alu = true
            } else if op == "and" then {
                alu_op = Stage1LirAluOp.la_and
                is_alu = true
                width = Stage1LirWidth.lw_bool
            } else if op == "or" then {
                alu_op = Stage1LirAluOp.la_or
                is_alu = true
                width = Stage1LirWidth.lw_bool
            }
            if is_alu then {
                return Result.ok(value: Option.some(value: Stage1LirInstr.li_binary(
                    dst: p.dst, op: alu_op, width: width, left: p.left, right: p.right)))
            }
            let mutable cmp_op = Stage1LirCmpOp.lc_eq
            let mutable is_cmp = false
            if op == "==" then {
                cmp_op = Stage1LirCmpOp.lc_eq
                is_cmp = true
            } else if op == "!=" then {
                cmp_op = Stage1LirCmpOp.lc_ne
                is_cmp = true
            } else if op == "<" then {
                cmp_op = Stage1LirCmpOp.lc_lt
                is_cmp = true
            } else if op == "<=" then {
                cmp_op = Stage1LirCmpOp.lc_le
                is_cmp = true
            } else if op == ">" then {
                cmp_op = Stage1LirCmpOp.lc_gt
                is_cmp = true
            } else if op == ">=" then {
                cmp_op = Stage1LirCmpOp.lc_ge
                is_cmp = true
            }
            if is_cmp then {
                return Result.ok(value: Option.some(value: Stage1LirInstr.li_cmp(
                    dst: p.dst, op: cmp_op, width: width, left: p.left, right: p.right)))
            }
            return Result.error(problem: stage1_lir_error(
                kind: Stage1LirErrorKind.lir_unsupported,
                message: "function `" + func_name + "` instruction #" + string(index)
                    + ": unsupported XIR binary operator `" + op + "`"))
        }
        Stage1XirInstr.i_as_type(payload: p) => {
            let mutable src_kind = Stage1LirRegKind.rk_i64
            when stage1_lir_xir_slot_kind(kinds, p.src, func_name, index) is {
                Result.ok(value: k) => { src_kind = k }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let mutable dst_kind = Stage1LirRegKind.rk_i64
            when stage1_lir_xir_slot_kind(kinds, p.dst, func_name, index) is {
                Result.ok(value: k) => { dst_kind = k }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            when p.ty is {
                Stage1XirTypetest.tt_float => {
                    if not stage1_lir_reg_kind_equal(dst_kind, Stage1LirRegKind.rk_float) then {
                        return Result.error(problem: stage1_lir_error(
                            kind: Stage1LirErrorKind.lir_unsupported,
                            message: "function `" + func_name + "` instruction #" + string(index)
                                + ": as float requires a float destination slot, found "
                                + stage1_lir_reg_kind_text(dst_kind)))
                    }
                    if stage1_lir_reg_kind_equal(src_kind, Stage1LirRegKind.rk_float) then {
                        return Result.ok(value: Option.some(value: Stage1LirInstr.li_mov(
                            dst: p.dst, src: p.src, kind: Stage1LirRegKind.rk_float)))
                    }
                    if stage1_lir_reg_kind_equal(src_kind, Stage1LirRegKind.rk_i64) then {
                        return Result.ok(value: Option.some(value: Stage1LirInstr.li_convert(
                            dst: p.dst, src: p.src, op: Stage1LirConvertOp.lv_int_to_float)))
                    }
                    return Result.error(problem: stage1_lir_error(
                        kind: Stage1LirErrorKind.lir_unsupported,
                        message: "function `" + func_name + "` instruction #" + string(index)
                            + ": as float requires an integer or float source slot, found "
                            + stage1_lir_reg_kind_text(src_kind)))
                }
                Stage1XirTypetest.tt_integer => {
                    if not stage1_lir_reg_kind_equal(dst_kind, Stage1LirRegKind.rk_i64) then {
                        return Result.error(problem: stage1_lir_error(
                            kind: Stage1LirErrorKind.lir_unsupported,
                            message: "function `" + func_name + "` instruction #" + string(index)
                                + ": as integer requires an integer destination slot, found "
                                + stage1_lir_reg_kind_text(dst_kind)))
                    }
                    if stage1_lir_reg_kind_equal(src_kind, Stage1LirRegKind.rk_i64) then {
                        return Result.ok(value: Option.some(value: Stage1LirInstr.li_mov(
                            dst: p.dst, src: p.src, kind: Stage1LirRegKind.rk_i64)))
                    }
                    if stage1_lir_reg_kind_equal(src_kind, Stage1LirRegKind.rk_float) then {
                        return Result.ok(value: Option.some(value: Stage1LirInstr.li_convert(
                            dst: p.dst, src: p.src, op: Stage1LirConvertOp.lv_float_to_int)))
                    }
                    return Result.error(problem: stage1_lir_error(
                        kind: Stage1LirErrorKind.lir_unsupported,
                        message: "function `" + func_name + "` instruction #" + string(index)
                            + ": as integer requires an integer or float source slot, found "
                            + stage1_lir_reg_kind_text(src_kind)))
                }
                _ => {
                    return Result.error(problem: stage1_lir_error(
                        kind: Stage1LirErrorKind.lir_unsupported,
                        message: "function `" + func_name + "` instruction #" + string(index)
                            + ": unsupported XIR as_type target `" + stage1_xir.typetest_text(p.ty) + "`"))
                }
            }
        }
        Stage1XirInstr.i_call(payload: p) => {
            let mutable target = Stage1LirCallTarget.lcall_runtime(symbol: p.name)
            if stage1_lir_name_in(function_names, p.name) then {
                target = Stage1LirCallTarget.lcall_internal(name: p.name)
            }
            return Result.ok(value: Option.some(value: Stage1LirInstr.li_call(
                dst: Option.some(value: p.dst), target: target, args: p.args)))
        }
        Stage1XirInstr.i_nop => {
            return Result.ok(value: Option.none)
        }
        _ => {
            return Result.error(problem: stage1_lir_error(
                kind: Stage1LirErrorKind.lir_unsupported,
                message: "function `" + func_name + "` instruction #" + string(index)
                    + ": unsupported XIR instruction for the LIR scalar subset"))
        }
    }
    return Result.error(problem: stage1_lir_error(
        kind: Stage1LirErrorKind.lir_unsupported,
        message: "function `" + func_name + "` instruction #" + string(index)
            + ": unsupported XIR instruction for the LIR scalar subset"))
}

function stage1_lir_xir_terminator(instr: Stage1XirInstr) -> Option<Stage1LirTerm> {
    when instr is {
        Stage1XirInstr.i_jump(label: label) => {
            return Option.some(value: Stage1LirTerm.lt_jump(label: label))
        }
        Stage1XirInstr.i_jump_if_false(payload: p) => {
            return Option.some(value: Stage1LirTerm.lt_jump_if(
                cond: p.src, label: p.label, when_true: false))
        }
        Stage1XirInstr.i_jump_if_true(payload: p) => {
            return Option.some(value: Stage1LirTerm.lt_jump_if(
                cond: p.src, label: p.label, when_true: true))
        }
        Stage1XirInstr.i_return(value: value) => {
            return Option.some(value: Stage1LirTerm.lt_return(value: value))
        }
        _ => {
            return Option.none
        }
    }
    return Option.none
}

function stage1_lir_from_xir_func(func: Stage1XirFunc, function_names: [string]) -> Result<Stage1LirFunc, Stage1LirError> {
    if func.xcapture_count > 0 then {
        return Result.error(problem: stage1_lir_error(
            kind: Stage1LirErrorKind.lir_unsupported,
            message: "function `" + func.xname + "`: closure captures are not supported by the LIR subset"))
    }
    let mutable kinds: [Stage1LirRegKind] = []
    when stage1_lir_xir_kinds(func) is {
        Result.ok(value: value) => { kinds = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    // Determine the next synthetic block label (after the largest XIR label).
    let mutable max_label = -1
    let mutable scan_i = 0
    while scan_i < func.xbody.length() {
        when func.xbody[scan_i] is {
            Stage1XirInstr.i_label(label: label) => {
                if label < 0 then {
                    return Result.error(problem: stage1_lir_error(
                        kind: Stage1LirErrorKind.lir_invalid_xir,
                        message: "function `" + func.xname + "` instruction #" + string(scan_i)
                            + ": XIR label L" + string(label) + " must not be negative"))
                }
                if label > max_label then {
                    max_label = label
                }
            }
            _ => { }
        }
        scan_i += 1
    }
    let mutable next_synthetic = max_label + 1
    let mutable blocks: [Stage1LirBlock] = []
    let mutable current_label = 0
    let mutable current_instrs: [Stage1LirInstr] = []
    let mutable current_term: Option<Stage1LirTerm> = Option.none
    let mutable have_current = false
    let mutable i = 0
    while i < func.xbody.length() {
        let instr = func.xbody[i]
        when instr is {
            Stage1XirInstr.i_label(label: label) => {
                if have_current then {
                    let mutable term_value = current_term
                    when term_value is {
                        Option.none => {
                            term_value = Option.some(value: Stage1LirTerm.lt_jump(label: label))
                        }
                        Option.some(value: _existing) => { }
                    }
                    blocks.push(Stage1LirBlock(
                        block_label: current_label,
                        block_instrs: current_instrs,
                        block_terminator: term_value))
                    current_instrs = []
                    current_term = Option.none
                }
                current_label = label
                have_current = true
            }
            _ => {
                when stage1_lir_xir_terminator(instr) is {
                    Option.some(value: term) => {
                        if not have_current then {
                            current_label = next_synthetic
                            next_synthetic += 1
                            have_current = true
                            current_instrs = []
                            current_term = Option.none
                        }
                        blocks.push(Stage1LirBlock(
                            block_label: current_label,
                            block_instrs: current_instrs,
                            block_terminator: Option.some(value: term)))
                        current_instrs = []
                        current_term = Option.none
                        have_current = false
                    }
                    Option.none => {
                        if not have_current then {
                            current_label = next_synthetic
                            next_synthetic += 1
                            have_current = true
                            current_instrs = []
                            current_term = Option.none
                        }
                        when stage1_lir_map_xir_instr(func.xname, i, instr, kinds, function_names) is {
                            Result.ok(value: mapped) => {
                                when mapped is {
                                    Option.some(value: lir_instr) => {
                                        current_instrs.push(lir_instr)
                                    }
                                    Option.none => { }
                                }
                            }
                            Result.error(problem: e) => { return Result.error(problem: e) }
                        }
                    }
                }
            }
        }
        i += 1
    }
    if have_current then {
        if blocks.length() == 0 and current_instrs.length() == 0 then {
            return Result.error(problem: stage1_lir_error(
                kind: Stage1LirErrorKind.lir_invalid_xir,
                message: "function `" + func.xname + "`: XIR body has no instructions before its end"))
        }
        let mutable term_value = current_term
        when term_value is {
            Option.none => {
                return Result.error(problem: stage1_lir_error(
                    kind: Stage1LirErrorKind.lir_invalid_xir,
                    message: "function `" + func.xname + "`: XIR body ends without a terminator"))
            }
            Option.some(value: _existing) => { }
        }
        blocks.push(Stage1LirBlock(
            block_label: current_label,
            block_instrs: current_instrs,
            block_terminator: term_value))
    }
    if blocks.length() == 0 then {
        return Result.error(problem: stage1_lir_error(
            kind: Stage1LirErrorKind.lir_invalid_xir,
            message: "function `" + func.xname + "` has an empty XIR body"))
    }
    return Result.ok(value: Stage1LirFunc(
        lir_name: func.xname,
        lir_params: func.xparams,
        lir_vreg_count: func.xnslots,
        lir_vreg_kinds: kinds,
        lir_frame_slots: 0,
        lir_gc_root_slots: [],
        lir_body: blocks))
}

function stage1_lir_from_xir_subset(prog: Stage1XirProgram) -> Result<Stage1LirProgram, Stage1LirError> {
    if prog.init_body.length() > 0 then {
        return Result.error(problem: stage1_lir_error(
            kind: Stage1LirErrorKind.lir_unsupported,
            message: "global initialization is not supported by the LIR scalar subset"))
    }
    if prog.global_asm.length() > 0 then {
        return Result.error(problem: stage1_lir_error(
            kind: Stage1LirErrorKind.lir_unsupported,
            message: "global asm is not supported by the LIR scalar subset"))
    }
    let mutable function_names: [string] = []
    let mutable fi = 0
    while fi < prog.functions.length() {
        let name = prog.functions[fi].xname
        if name.length() == 0 then {
            return Result.error(problem: stage1_lir_error(
                kind: Stage1LirErrorKind.lir_invalid_xir,
                message: "XIR function #" + string(fi) + " has an empty name"))
        }
        if stage1_lir_name_in(function_names, name) then {
            return Result.error(problem: stage1_lir_error(
                kind: Stage1LirErrorKind.lir_invalid_xir,
                message: "duplicate XIR function name `" + name + "`"))
        }
        function_names.push(name)
        fi += 1
    }
    let mutable lir_funcs: [Stage1LirFunc] = []
    fi = 0
    while fi < prog.functions.length() {
        when stage1_lir_from_xir_func(prog.functions[fi], function_names) is {
            Result.ok(value: lir_func) => { lir_funcs.push(lir_func) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        fi += 1
    }
    let program = Stage1LirProgram(lir_functions: lir_funcs, lir_main: prog.main_name)
    when stage1_lir_verify_program(program) is {
        Result.ok(value: _) => { return Result.ok(value: program) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_lir_error(
        kind: Stage1LirErrorKind.lir_invalid_metadata,
        message: "unreachable"))
}

// ---------------------------------------------------------------- LIR -> XIR subset back-conversion

function stage1_lir_to_xir_kind(kind: Stage1LirRegKind) -> Stage1XirScalarKind {
    when kind is {
        Stage1LirRegKind.rk_i64 => { return Stage1XirScalarKind.sk_int }
        Stage1LirRegKind.rk_bool => { return Stage1XirScalarKind.sk_bool }
        Stage1LirRegKind.rk_char => { return Stage1XirScalarKind.sk_char }
        Stage1LirRegKind.rk_float => { return Stage1XirScalarKind.sk_float }
    }
    return Stage1XirScalarKind.sk_unknown
}

function stage1_lir_to_xir_ret_kind(func: Stage1LirFunc) -> Stage1XirScalarKind {
    let mutable bi = 0
    while bi < func.lir_body.length() {
        when func.lir_body[bi].block_terminator is {
            Option.some(value: term) => {
                when term is {
                    Stage1LirTerm.lt_return(value: value) => {
                        when value is {
                            Option.some(value: reg) => {
                                if reg >= 0 and reg < func.lir_vreg_kinds.length() then {
                                    return stage1_lir_to_xir_kind(func.lir_vreg_kinds[reg])
                                }
                            }
                            Option.none => { }
                        }
                    }
                    _ => { }
                }
            }
            Option.none => { }
        }
        bi += 1
    }
    return Stage1XirScalarKind.sk_unknown
}

function stage1_lir_instr_to_xir(func_name: string, block_label: integer, instr_index: integer, instr: Stage1LirInstr, function_names: [string]) -> Result<Stage1XirInstr, Stage1LirError> {
    let context = stage1_lir_instr_context(func_name, block_label, instr_index)
    when instr is {
        Stage1LirInstr.li_const_i64(dst: dst, value: value) => {
            return Result.ok(value: Stage1XirInstr.i_const_int(
                payload: Stage1XirConstInt(dst: dst, value: value)))
        }
        Stage1LirInstr.li_const_bool(dst: dst, value: value) => {
            return Result.ok(value: Stage1XirInstr.i_const_bool(
                payload: Stage1XirConstBool(dst: dst, value: value)))
        }
        Stage1LirInstr.li_const_char(dst: dst, value: value) => {
            return Result.ok(value: Stage1XirInstr.i_const_char(
                payload: Stage1XirConstChar(dst: dst, value: value)))
        }
        Stage1LirInstr.li_const_float_bits(dst: dst, bits: bits) => {
            return Result.ok(value: Stage1XirInstr.i_const_float_bits(
                payload: Stage1XirConstFloatBits(dst: dst, bits: bits)))
        }
        Stage1LirInstr.li_mov(dst: dst, src: src, kind: _kind) => {
            return Result.ok(value: Stage1XirInstr.i_move(
                payload: Stage1XirMove(dst: dst, src: src)))
        }
        Stage1LirInstr.li_unary(dst: dst, op: op, width: _width, src: src) => {
            let mutable op_text = "not"
            when op is {
                Stage1LirUnaryOp.lu_not => { op_text = "not" }
                Stage1LirUnaryOp.lu_neg => { op_text = "-" }
                Stage1LirUnaryOp.lu_bitnot => { op_text = "~" }
            }
            return Result.ok(value: Stage1XirInstr.i_unary(
                payload: Stage1XirUnary(dst: dst, op: op_text, src: src)))
        }
        Stage1LirInstr.li_binary(dst: dst, op: op, width: width, left: left, right: right) => {
            let mutable op_text = "+"
            when op is {
                Stage1LirAluOp.la_add => { op_text = "+" }
                Stage1LirAluOp.la_sub => { op_text = "-" }
                Stage1LirAluOp.la_mul => { op_text = "*" }
                Stage1LirAluOp.la_div => { op_text = "/" }
                Stage1LirAluOp.la_rem => { op_text = "%" }
                Stage1LirAluOp.la_shl => { op_text = "<<" }
                Stage1LirAluOp.la_shr => { op_text = ">>" }
                Stage1LirAluOp.la_and => {
                    if stage1_lir_width_is_bool(width) then {
                        op_text = "and"
                    } else {
                        op_text = "&"
                    }
                }
                Stage1LirAluOp.la_or => {
                    if stage1_lir_width_is_bool(width) then {
                        op_text = "or"
                    } else {
                        op_text = "|"
                    }
                }
                Stage1LirAluOp.la_xor => { op_text = "^" }
            }
            return Result.ok(value: Stage1XirInstr.i_binary(
                payload: Stage1XirBinary(dst: dst, op: op_text, left: left, right: right)))
        }
        Stage1LirInstr.li_cmp(dst: dst, op: op, width: _width, left: left, right: right) => {
            let mutable op_text = "=="
            when op is {
                Stage1LirCmpOp.lc_eq => { op_text = "==" }
                Stage1LirCmpOp.lc_ne => { op_text = "!=" }
                Stage1LirCmpOp.lc_lt => { op_text = "<" }
                Stage1LirCmpOp.lc_le => { op_text = "<=" }
                Stage1LirCmpOp.lc_gt => { op_text = ">" }
                Stage1LirCmpOp.lc_ge => { op_text = ">=" }
            }
            return Result.ok(value: Stage1XirInstr.i_binary(
                payload: Stage1XirBinary(dst: dst, op: op_text, left: left, right: right)))
        }
        Stage1LirInstr.li_convert(dst: dst, src: src, op: op) => {
            when op is {
                Stage1LirConvertOp.lv_int_to_float => {
                    return Result.ok(value: Stage1XirInstr.i_as_type(
                        payload: Stage1XirAsType(dst: dst, src: src, ty: Stage1XirTypetest.tt_float)))
                }
                Stage1LirConvertOp.lv_float_to_int => {
                    return Result.ok(value: Stage1XirInstr.i_as_type(
                        payload: Stage1XirAsType(dst: dst, src: src, ty: Stage1XirTypetest.tt_integer)))
                }
            }
        }
        Stage1LirInstr.li_load_param(dst: _dst, index: _index, kind: _kind) => {
            return Result.error(problem: stage1_lir_error(
                kind: Stage1LirErrorKind.lir_unsupported,
                message: context + ": load_param has no XIR scalar subset equivalent"))
        }
        Stage1LirInstr.li_store_param(index: _index, src: _src, kind: _kind) => {
            return Result.error(problem: stage1_lir_error(
                kind: Stage1LirErrorKind.lir_unsupported,
                message: context + ": store_param has no XIR scalar subset equivalent"))
        }
        Stage1LirInstr.li_load_slot(dst: _dst, slot: _slot, width: _width) => {
            return Result.error(problem: stage1_lir_error(
                kind: Stage1LirErrorKind.lir_unsupported,
                message: context + ": load_slot has no XIR scalar subset equivalent"))
        }
        Stage1LirInstr.li_store_slot(slot: _slot, src: _src, width: _width) => {
            return Result.error(problem: stage1_lir_error(
                kind: Stage1LirErrorKind.lir_unsupported,
                message: context + ": store_slot has no XIR scalar subset equivalent"))
        }
        Stage1LirInstr.li_call(dst: dst, target: target, args: args) => {
            let mutable dst_slot = 0
            when dst is {
                Option.some(value: reg) => { dst_slot = reg }
                Option.none => {
                    return Result.error(problem: stage1_lir_error(
                        kind: Stage1LirErrorKind.lir_unsupported,
                        message: context + ": void call has no XIR scalar subset equivalent"))
                }
            }
            let mutable name = ""
            when target is {
                Stage1LirCallTarget.lcall_internal(name: internal_name) => {
                    name = internal_name
                }
                Stage1LirCallTarget.lcall_runtime(symbol: symbol) => {
                    // XIR encodes internal and runtime calls by name; a runtime
                    // symbol colliding with a function name would be misread as
                    // internal on the round trip.
                    if stage1_lir_name_in(function_names, symbol) then {
                        return Result.error(problem: stage1_lir_error(
                            kind: Stage1LirErrorKind.lir_unsupported,
                            message: context + ": runtime symbol `" + symbol
                                + "` collides with an internal function name"))
                    }
                    name = symbol
                }
            }
            return Result.ok(value: Stage1XirInstr.i_call(
                payload: Stage1XirCall(dst: dst_slot, name: name, args: args)))
        }
    }
    return Result.error(problem: stage1_lir_error(
        kind: Stage1LirErrorKind.lir_unsupported,
        message: context + ": unsupported LIR instruction"))
}

function stage1_lir_term_to_xir(func_name: string, block_label: integer, term: Stage1LirTerm) -> Result<Stage1XirInstr, Stage1LirError> {
    let context = stage1_lir_term_context(func_name, block_label)
    when term is {
        Stage1LirTerm.lt_jump(label: label) => {
            return Result.ok(value: Stage1XirInstr.i_jump(label: label))
        }
        Stage1LirTerm.lt_jump_if(cond: cond, label: label, when_true: when_true) => {
            if when_true then {
                return Result.ok(value: Stage1XirInstr.i_jump_if_true(
                    payload: Stage1XirJumpIfTrue(src: cond, label: label)))
            }
            return Result.ok(value: Stage1XirInstr.i_jump_if_false(
                payload: Stage1XirJumpIfFalse(src: cond, label: label)))
        }
        Stage1LirTerm.lt_branch(cond: _cond, true_label: _true_label, false_label: _false_label) => {
            return Result.error(problem: stage1_lir_error(
                kind: Stage1LirErrorKind.lir_unsupported,
                message: context + ": two-way branch has no direct XIR scalar subset equivalent"))
        }
        Stage1LirTerm.lt_return(value: value) => {
            return Result.ok(value: Stage1XirInstr.i_return(value: value))
        }
    }
    return Result.error(problem: stage1_lir_error(
        kind: Stage1LirErrorKind.lir_unsupported,
        message: context + ": unsupported LIR terminator"))
}

function stage1_lir_func_to_xir(func: Stage1LirFunc, function_names: [string]) -> Result<Stage1XirFunc, Stage1LirError> {
    let mutable body: [Stage1XirInstr] = []
    let mutable bi = 0
    while bi < func.lir_body.length() {
        let block = func.lir_body[bi]
        body.push(Stage1XirInstr.i_label(label: block.block_label))
        let mutable ii = 0
        while ii < block.block_instrs.length() {
            when stage1_lir_instr_to_xir(func.lir_name, block.block_label, ii, block.block_instrs[ii], function_names) is {
                Result.ok(value: xinstr) => { body.push(xinstr) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            ii += 1
        }
        when block.block_terminator is {
            Option.some(value: term) => {
                when term is {
                    Stage1LirTerm.lt_branch(cond: cond, true_label: true_label, false_label: false_label) => {
                        // XIR has conditional jump with fallthrough; lower the
                        // two-way branch to a conditional jump plus an
                        // unconditional jump to the false target.
                        body.push(Stage1XirInstr.i_jump_if_true(
                            payload: Stage1XirJumpIfTrue(src: cond, label: true_label)))
                        body.push(Stage1XirInstr.i_jump(label: false_label))
                    }
                    _ => {
                        when stage1_lir_term_to_xir(func.lir_name, block.block_label, term) is {
                            Result.ok(value: xinstr) => { body.push(xinstr) }
                            Result.error(problem: e) => { return Result.error(problem: e) }
                        }
                    }
                }
            }
            Option.none => {
                return Result.error(problem: stage1_lir_error(
                    kind: Stage1LirErrorKind.lir_missing_terminator,
                    message: stage1_lir_term_context(func.lir_name, block.block_label)
                        + ": missing terminator"))
            }
        }
        bi += 1
    }
    let mutable xkinds: [Stage1XirScalarKind] = []
    let mutable ki = 0
    while ki < func.lir_vreg_kinds.length() {
        xkinds.push(stage1_lir_to_xir_kind(func.lir_vreg_kinds[ki]))
        ki += 1
    }
    return Result.ok(value: Stage1XirFunc(
        xname: func.lir_name,
        xparams: func.lir_params,
        xnslots: func.lir_vreg_count,
        xbody: body,
        xpos: Stage1AstPos(line: 1, column: 1),
        xslot_kinds: xkinds,
        xret_kind: stage1_lir_to_xir_ret_kind(func),
        xcapture_count: 0,
        xparam_names: [],
        xnaked: false))
}

function stage1_lir_to_xir_subset(prog: Stage1LirProgram) -> Result<Stage1XirProgram, Stage1LirError> {
    when stage1_lir_verify_program(prog) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable names: [string] = []
    let mutable i = 0
    while i < prog.lir_functions.length() {
        names.push(prog.lir_functions[i].lir_name)
        i += 1
    }
    let mutable xfuncs: [Stage1XirFunc] = []
    i = 0
    while i < prog.lir_functions.length() {
        when stage1_lir_func_to_xir(prog.lir_functions[i], names) is {
            Result.ok(value: xfunc) => { xfuncs.push(xfunc) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        i += 1
    }
    return Result.ok(value: Stage1XirProgram(
        functions: xfuncs,
        globals: [],
        global_kinds: [],
        init_slots: 0,
        init_body: [],
        records: [],
        choices: [],
        global_asm: [],
        main_name: prog.lir_main))
}
