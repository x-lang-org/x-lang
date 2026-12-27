// X stage1 self-hosting compiler: typed CFG / SSA-style middle IR prototype
// (module stage1_mir)
//
// Pipeline position (frozen architecture: HIR -> MIR -> LIR -> XIR -> backend):
// this module is the first MIR prototype in stage1.  It is self-contained and
// deliberately smaller than XIR; a bootstrapping adapter translates a typed
// scalar subset of XIR into MIR so later passes can move lower's output from
// XIR towards MIR.
//
// Model ("typed virtual-slot CFG", slot-style with explicit SSA-friendly
// value metadata):
//   - A program (`Stage1MirProgram`) owns a deterministic list of functions and
//     a main symbol name.
//   - Each function (`Stage1MirFunc`) declares typed virtual values
//     (`Stage1MirValue`: unique value id + kind) and a list of basic blocks
//     (`Stage1MirBlock`: integer label, straight-line instruction list, optional
//     terminator).
//   - Values are typed virtual slots v0, v1, ...  Each value id has exactly one
//     declared kind (int, bool, float, char, unit, unknown) in the function's
//     value table.  Like XIR slots, a slot may be (re)defined by multiple
//     instructions along different paths (needed for loops without phi nodes);
//     params define their slots at function entry.  Every operand still has a
//     static concrete kind, and the verifier checks must-defined "defs before
//     uses" across the CFG.
//   - Blocks have at most one terminator, stored separately in `mb_term`
//     (Option).  The builder refuses to emit into or re-terminate a terminated
//     block; the verifier reports missing terminators and malformed targets.
//     Block 0 is the entry block.  A conditional terminator carries both its
//     taken target and its explicit fallthrough target.
//   - Every jump target is a block label; labels are unique within a function.
//   - Calls are internal only: the callee must be a function of the same MIR
//     program.  The verifier checks arity, argument kinds and result kind/presence
//     against the callee signature.
//
// Supported instruction subset:
//   const int / bool / float-bits, copy, unary (not, neg, pos, bitnot),
//   binary (add, sub, mul, div, rem, comparisons, bit ops, shifts, bool and/or),
//   int<->float conversions (`mi_convert`), internal call (with typed args and
//   optional typed result).  Float values use IEEE-754 double semantics:
//   `mi_const_float_bits` preserves the exact 64-bit pattern (including -0.0
//   and NaN payloads), unary `neg`/`pos` and binary `add`/`sub`/`mul`/`div`
//   require matching float operands and result, and float comparisons produce
//   bool with ordered semantics (NaN compares false for ==, <, <=, >, >= and
//   true for !=).  Float `rem`, bitwise ops, shifts, `and`/`or`, and `not`/
//   `bitnot` are rejected by the verifier, as are mixed float/non-float
//   operands.  `mi_convert` supports int->float (round-to-nearest-even) and
//   float->int (truncate toward zero; out-of-range/NaN traps at runtime in the
//   X backend, so the verifier accepts it but optimizers must not drop it as
//   dead code).  Char values support constants, same-kind copies and
//   (in)equality/ordering comparisons; no char arithmetic or bitwise
//   operations.  Because MIR has no separate char-constant instruction, a char
//   immediate is encoded as `mi_const_int` whose destination value has kind
//   `char` (dumped as `const_char`); XIR `const_int`/`const_char` destination
//   kinds are validated by the adapter so the two cannot be confused.
//
// Supported terminators:
//   jump, jump_if_true, jump_if_false, return (with optional value), trap/panic.
//
// Public API (module-qualified calls use the `stage1_mir.` prefix):
//   stage1_mir_new_program([main_name]) -> Stage1MirProgram
//   stage1_mir_new_func(mutable prog, name, param_names, param_kinds, ret_kind)
//       -> Result<Stage1MirFunc, Stage1MirError>
//   stage1_mir_new_value(mutable func, kind) -> integer
//   stage1_mir_append_block(mutable func, label) -> Result<integer, Stage1MirError>
//   stage1_mir_emit(mutable func, block_index, instr) -> Result<unit, Stage1MirError>
//   stage1_mir_terminate(mutable func, block_index, term) -> Result<unit, Stage1MirError>
//   stage1_mir_verify_function(prog, func) -> Result<unit, Stage1MirError>
//   stage1_mir_verify_program(prog) -> Result<unit, Stage1MirError>
//   stage1_mir_dump_function(func) -> string
//   stage1_mir_dump_program(prog) -> string
//   stage1_mir_from_xir_subset(prog: Stage1XirProgram)
//       -> Result<Stage1MirProgram, Stage1MirError>
//   stage1_mir_error_text(err) -> string
//
// Verifier checks:
//   - unique function names; unique value ids (dense 0..N-1) in each function;
//   - unique block labels; at least one block; every block has a terminator;
//   - every jump/branch target names an existing block;
//   - every referenced value id is declared; must-defined dataflow over the CFG
//     guarantees every use is defined on all paths (params count as defined at
//     entry);
//   - operand/result kinds match each instruction and terminator operator;
//   - internal calls match an existing callee signature in arity and kinds.
//
// Limitations (prototype scope):
//   - No aggregates (records/choices/lists/maps/tuples/strings/closures),
//     globals, memory, builtins, exceptions/throw state, channels, generators,
//     inline assembly, or method calls in MIR yet; these are rejected by the
//     XIR adapter with a typed error.
//   - No block parameters/phi nodes, no SSA construction; slot-style values keep
//     XIR slot numbers in the adapter and rely on must-defined dataflow.
//   - The XIR adapter translates integer/bool/float/char scalar functions plus
//     const int/bool/float-bits/char, move, unary, binary, `as` conversions
//     between int and float (same-kind int/float conversions become copies),
//     internal calls, jumps, labels, returns and `fail` (trap).  Other `as`
//     targets and conversions involving char/bool/unknown values return typed
//     errors.  XIR call-throw checks are
//     lowered under the no-throwing-instruction invariant: `jump_if_throw`
//     falls through and `rethrow` maps to a trap terminator (whose block is
//     normally unreachable and removed before LIR).  `const_string`, builtins
//     and aggregates return typed unsupported errors.  Dead straight-line XIR
//     instructions after an unconditional terminator and before the next label
//     are skipped (matching stage1_opt's unreachable-code elimination).
//   - sk_unknown XIR return kinds are mapped to MIR unit (XIR does not
//     distinguish void from aggregate return); aggregate returns are rejected.
//   - Dumping is deterministic for the given program/function list order.

module stage1_mir

import stage1_xir

// ---------------------------------------------------------------- types

choice Stage1MirKind {
    mk_int,
    mk_bool,
    mk_float,
    mk_char,
    mk_unit,
    mk_unknown,
}

choice Stage1MirUnaryOp {
    mu_not,
    mu_neg,
    mu_pos,
    mu_bitnot,
}

choice Stage1MirBinaryOp {
    mb_add,
    mb_sub,
    mb_mul,
    mb_div,
    mb_rem,
    mb_eq,
    mb_ne,
    mb_lt,
    mb_le,
    mb_gt,
    mb_ge,
    mb_bitand,
    mb_bitor,
    mb_bitxor,
    mb_shl,
    mb_shr,
    mb_bool_and,
    mb_bool_or,
}

choice Stage1MirConvertOp {
    mc_int_to_float,
    mc_float_to_int,
}

choice Stage1MirInstr {
    mi_const_int(dst: integer, value: integer),
    mi_const_bool(dst: integer, value: boolean),
    mi_const_float_bits(dst: integer, bits: integer),
    mi_copy(dst: integer, src: integer),
    mi_unary(dst: integer, op: Stage1MirUnaryOp, src: integer),
    mi_binary(dst: integer, op: Stage1MirBinaryOp, left: integer, right: integer),
    mi_convert(dst: integer, src: integer, op: Stage1MirConvertOp),
    mi_call(dst: Option<integer>, callee: string, args: [integer]),
}

choice Stage1MirTerminator {
    mt_jump(target: integer),
    mt_jump_if_true(cond: integer, target: integer, fallthrough: integer),
    mt_jump_if_false(cond: integer, target: integer, fallthrough: integer),
    mt_return(value: Option<integer>),
    mt_trap(message: string),
}

record Stage1MirValue {
    mv_id: integer,
    mv_kind: Stage1MirKind,
}

record Stage1MirParam {
    mp_value: integer,
    mp_name: string,
}

record Stage1MirBlock {
    mb_label: integer,
    mb_instrs: [Stage1MirInstr],
    mb_term: Option<Stage1MirTerminator>,
}

record Stage1MirFunc {
    mf_name: string,
    mf_params: [Stage1MirParam],
    mf_values: [Stage1MirValue],
    mf_blocks: [Stage1MirBlock],
    mf_ret_kind: Stage1MirKind,
}

record Stage1MirProgram {
    mir_functions: [Stage1MirFunc],
    mir_main: string,
}

choice Stage1MirError {
    duplicate_function(name: string),
    duplicate_label(func: string, label: integer),
    duplicate_value(func: string, value: integer),
    invalid_value(func: string, value: integer),
    invalid_param(func: string, value: integer),
    invalid_param_count(func: string, names: integer, kinds: integer),
    invalid_kind(func: string, kind: string),
    invalid_block_index(func: string, index: integer),
    block_already_terminated(func: string, block: integer),
    no_blocks(func: string),
    missing_terminator(func: string, block: integer),
    undefined_value(func: string, block: integer, value: integer),
    use_before_def(func: string, block: integer, value: integer),
    undefined_target(func: string, block: integer, target: integer),
    kind_mismatch(func: string, block: integer, what: string, expected: string, actual: string),
    return_kind_mismatch(func: string, block: integer, expected: string, actual: string),
    callee_not_found(func: string, block: integer, callee: string),
    callee_invalid(func: string, block: integer, callee: string),
    call_arity_mismatch(func: string, block: integer, callee: string, expected: integer, actual: integer),
    unsupported_xir_instruction(func: string, index: integer, instruction: string),
    unsupported_xir_op(func: string, index: integer, op: string),
    unsupported_xir_kind(func: string, slot: integer, kind: string),
    unknown_callee(func: string, index: integer, callee: string),
    malformed_xir(func: string, message: string),
}

function stage1_mir_error_text(err: Stage1MirError) -> string {
    when err is {
        Stage1MirError.duplicate_function(name: value) => {
            return "duplicate function `" + value + "`"
        }
        Stage1MirError.duplicate_label(func: f, label: value) => {
            return "function `" + f + "` has duplicate block label " + string(value)
        }
        Stage1MirError.duplicate_value(func: f, value: value) => {
            return "function `" + f + "` has duplicate value id " + string(value)
        }
        Stage1MirError.invalid_value(func: f, value: value) => {
            return "function `" + f + "` value id " + string(value) + " is out of range"
        }
        Stage1MirError.invalid_param(func: f, value: value) => {
            return "function `" + f + "` parameter references out-of-range value v" + string(value)
        }
        Stage1MirError.invalid_param_count(func: f, names: n, kinds: k) => {
            return "function `" + f + "` parameter name count " + string(n) + " does not match kind count " + string(k)
        }
        Stage1MirError.invalid_kind(func: f, kind: k) => {
            return "function `" + f + "` has unsupported kind " + k
        }
        Stage1MirError.invalid_block_index(func: f, index: value) => {
            return "function `" + f + "` block index " + string(value) + " is out of range"
        }
        Stage1MirError.block_already_terminated(func: f, block: b) => {
            return "function `" + f + "` block " + string(b) + " is already terminated"
        }
        Stage1MirError.no_blocks(func: f) => {
            return "function `" + f + "` has no basic blocks"
        }
        Stage1MirError.missing_terminator(func: f, block: b) => {
            return "function `" + f + "` block " + string(b) + " has no terminator"
        }
        Stage1MirError.undefined_value(func: f, block: b, value: v) => {
            return "function `" + f + "` block " + string(b) + " references undefined value v" + string(v)
        }
        Stage1MirError.use_before_def(func: f, block: b, value: v) => {
            return "function `" + f + "` block " + string(b) + " uses value v" + string(v) + " before it is defined"
        }
        Stage1MirError.undefined_target(func: f, block: b, target: t) => {
            return "function `" + f + "` block " + string(b) + " jumps to undefined block label " + string(t)
        }
        Stage1MirError.kind_mismatch(func: f, block: b, what: what, expected: e, actual: a) => {
            return "function `" + f + "` block " + string(b) + ": " + what + ": expected " + e + ", got " + a
        }
        Stage1MirError.return_kind_mismatch(func: f, block: b, expected: e, actual: a) => {
            return "function `" + f + "` block " + string(b) + ": return kind mismatch: expected " + e + ", got " + a
        }
        Stage1MirError.callee_not_found(func: f, block: b, callee: c) => {
            return "function `" + f + "` block " + string(b) + ": call to unknown internal function `" + c + "`"
        }
        Stage1MirError.callee_invalid(func: f, block: b, callee: c) => {
            return "function `" + f + "` block " + string(b) + ": callee `" + c + "` has invalid value metadata"
        }
        Stage1MirError.call_arity_mismatch(func: f, block: b, callee: c, expected: e, actual: a) => {
            return "function `" + f + "` block " + string(b) + ": call to `" + c + "` expects " + string(e) + " arguments, got " + string(a)
        }
        Stage1MirError.unsupported_xir_instruction(func: f, index: i, instruction: text) => {
            return "function `" + f + "` XIR instruction " + string(i) + " is unsupported by the MIR subset: " + text
        }
        Stage1MirError.unsupported_xir_op(func: f, index: i, op: value) => {
            return "function `" + f + "` XIR instruction " + string(i) + " uses unsupported operator `" + value + "`"
        }
        Stage1MirError.unsupported_xir_kind(func: f, slot: s, kind: k) => {
            return "function `" + f + "` slot v" + string(s) + " has unsupported kind " + k
        }
        Stage1MirError.unknown_callee(func: f, index: i, callee: c) => {
            return "function `" + f + "` XIR instruction " + string(i) + " calls unknown function `" + c + "`"
        }
        Stage1MirError.malformed_xir(func: f, message: m) => {
            return "function `" + f + "` malformed XIR: " + m
        }
    }
    return "unknown MIR error"
}

// ---------------------------------------------------------------- kind / text helpers

function stage1_mir_kind_text(kind: Stage1MirKind) -> string {
    when kind is {
        Stage1MirKind.mk_int => { return "int" }
        Stage1MirKind.mk_bool => { return "bool" }
        Stage1MirKind.mk_float => { return "float" }
        Stage1MirKind.mk_char => { return "char" }
        Stage1MirKind.mk_unit => { return "unit" }
        Stage1MirKind.mk_unknown => { return "unknown" }
    }
    return "unknown"
}

function stage1_mir_kind_code(kind: Stage1MirKind) -> integer {
    when kind is {
        Stage1MirKind.mk_unknown => { return 0 }
        Stage1MirKind.mk_int => { return 1 }
        Stage1MirKind.mk_bool => { return 2 }
        Stage1MirKind.mk_float => { return 3 }
        Stage1MirKind.mk_char => { return 4 }
        Stage1MirKind.mk_unit => { return 5 }
    }
    return 0
}

function stage1_mir_kind_is_int(kind: Stage1MirKind) -> boolean {
    return stage1_mir_kind_code(kind) == 1
}

function stage1_mir_kind_is_bool(kind: Stage1MirKind) -> boolean {
    return stage1_mir_kind_code(kind) == 2
}

function stage1_mir_kind_is_char(kind: Stage1MirKind) -> boolean {
    return stage1_mir_kind_code(kind) == 4
}

function stage1_mir_kind_is_float(kind: Stage1MirKind) -> boolean {
    return stage1_mir_kind_code(kind) == 3
}

function stage1_mir_kind_is_unit(kind: Stage1MirKind) -> boolean {
    return stage1_mir_kind_code(kind) == 5
}

function stage1_mir_kind_is_value(kind: Stage1MirKind) -> boolean {
    let code = stage1_mir_kind_code(kind)
    return code >= 1 and code <= 4
}

function stage1_mir_kind_is_return(kind: Stage1MirKind) -> boolean {
    return stage1_mir_kind_is_value(kind) or stage1_mir_kind_is_unit(kind)
}

function stage1_mir_bool_text(value: boolean) -> string {
    if value then {
        return "true"
    }
    return "false"
}

function stage1_mir_unary_op_text(op: Stage1MirUnaryOp) -> string {
    when op is {
        Stage1MirUnaryOp.mu_not => { return "not" }
        Stage1MirUnaryOp.mu_neg => { return "neg" }
        Stage1MirUnaryOp.mu_pos => { return "pos" }
        Stage1MirUnaryOp.mu_bitnot => { return "bitnot" }
    }
    return "?"
}

function stage1_mir_binary_op_text(op: Stage1MirBinaryOp) -> string {
    when op is {
        Stage1MirBinaryOp.mb_add => { return "add" }
        Stage1MirBinaryOp.mb_sub => { return "sub" }
        Stage1MirBinaryOp.mb_mul => { return "mul" }
        Stage1MirBinaryOp.mb_div => { return "div" }
        Stage1MirBinaryOp.mb_rem => { return "rem" }
        Stage1MirBinaryOp.mb_eq => { return "eq" }
        Stage1MirBinaryOp.mb_ne => { return "ne" }
        Stage1MirBinaryOp.mb_lt => { return "lt" }
        Stage1MirBinaryOp.mb_le => { return "le" }
        Stage1MirBinaryOp.mb_gt => { return "gt" }
        Stage1MirBinaryOp.mb_ge => { return "ge" }
        Stage1MirBinaryOp.mb_bitand => { return "bitand" }
        Stage1MirBinaryOp.mb_bitor => { return "bitor" }
        Stage1MirBinaryOp.mb_bitxor => { return "bitxor" }
        Stage1MirBinaryOp.mb_shl => { return "shl" }
        Stage1MirBinaryOp.mb_shr => { return "shr" }
        Stage1MirBinaryOp.mb_bool_and => { return "bool_and" }
        Stage1MirBinaryOp.mb_bool_or => { return "bool_or" }
    }
    return "?"
}

function stage1_mir_convert_op_text(op: Stage1MirConvertOp) -> string {
    when op is {
        Stage1MirConvertOp.mc_int_to_float => { return "int_to_float" }
        Stage1MirConvertOp.mc_float_to_int => { return "float_to_int" }
    }
    return "?"
}

// ---------------------------------------------------------------- lookups

function stage1_mir_value_kind(func: Stage1MirFunc, value_id: integer) -> Option<Stage1MirKind> {
    let mutable i = 0
    while i < func.mf_values.length() {
        if func.mf_values[i].mv_id == value_id then {
            return Option.some(value: func.mf_values[i].mv_kind)
        }
        i += 1
    }
    return Option.none
}

function stage1_mir_find_func(prog: Stage1MirProgram, name: string) -> Option<Stage1MirFunc> {
    let mutable i = 0
    while i < prog.mir_functions.length() {
        if prog.mir_functions[i].mf_name == name then {
            return Option.some(value: prog.mir_functions[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_mir_find_block_index(func: Stage1MirFunc, label: integer) -> Option<integer> {
    let mutable i = 0
    while i < func.mf_blocks.length() {
        if func.mf_blocks[i].mb_label == label then {
            return Option.some(value: i)
        }
        i += 1
    }
    return Option.none
}

function stage1_mir_bool_list(count: integer, initial: boolean) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < count {
        out.push(initial)
        i += 1
    }
    return out
}

function stage1_mir_copy_bools(items: [boolean]) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

// ---------------------------------------------------------------- builder helpers

function stage1_mir_new_program(main_name: string = "main") -> Stage1MirProgram {
    return Stage1MirProgram(mir_functions: [], mir_main: main_name)
}

function stage1_mir_new_func(mutable prog: Stage1MirProgram, name: string, param_names: [string], param_kinds: [Stage1MirKind], ret_kind: Stage1MirKind) -> Result<Stage1MirFunc, Stage1MirError> {
    if param_names.length() != param_kinds.length() then {
        return Result.error(problem: Stage1MirError.invalid_param_count(
            func: name,
            names: param_names.length(),
            kinds: param_kinds.length()))
    }
    when stage1_mir_find_func(prog, name) is {
        Option.some(value: _existing) => {
            return Result.error(problem: Stage1MirError.duplicate_function(name: name))
        }
        Option.none => { }
    }
    if not stage1_mir_kind_is_return(ret_kind) then {
        return Result.error(problem: Stage1MirError.invalid_kind(func: name, kind: stage1_mir_kind_text(ret_kind)))
    }
    let mutable values: [Stage1MirValue] = []
    let mutable params: [Stage1MirParam] = []
    let mutable i = 0
    while i < param_kinds.length() {
        let kind = param_kinds[i]
        if not stage1_mir_kind_is_value(kind) then {
            return Result.error(problem: Stage1MirError.invalid_kind(func: name, kind: stage1_mir_kind_text(kind)))
        }
        values.push(Stage1MirValue(mv_id: i, mv_kind: kind))
        params.push(Stage1MirParam(mp_value: i, mp_name: param_names[i]))
        i += 1
    }
    let func = Stage1MirFunc(
        mf_name: name,
        mf_params: params,
        mf_values: values,
        mf_blocks: [],
        mf_ret_kind: ret_kind)
    prog.mir_functions.push(func)
    return Result.ok(value: func)
}

function stage1_mir_new_value(mutable func: Stage1MirFunc, kind: Stage1MirKind) -> integer {
    let id = func.mf_values.length()
    func.mf_values.push(Stage1MirValue(mv_id: id, mv_kind: kind))
    return id
}

function stage1_mir_append_block(mutable func: Stage1MirFunc, label: integer) -> Result<integer, Stage1MirError> {
    when stage1_mir_find_block_index(func, label) is {
        Option.some(value: _existing) => {
            return Result.error(problem: Stage1MirError.duplicate_label(func: func.mf_name, label: label))
        }
        Option.none => { }
    }
    func.mf_blocks.push(Stage1MirBlock(mb_label: label, mb_instrs: [], mb_term: Option.none))
    return Result.ok(value: func.mf_blocks.length() - 1)
}

function stage1_mir_emit(mutable func: Stage1MirFunc, block_index: integer, instr: Stage1MirInstr) -> Result<unit, Stage1MirError> {
    if block_index < 0 or block_index >= func.mf_blocks.length() then {
        return Result.error(problem: Stage1MirError.invalid_block_index(func: func.mf_name, index: block_index))
    }
    when func.mf_blocks[block_index].mb_term is {
        Option.some(value: _term) => {
            return Result.error(problem: Stage1MirError.block_already_terminated(func: func.mf_name, block: block_index))
        }
        Option.none => { }
    }
    func.mf_blocks[block_index].mb_instrs.push(instr)
    return Result.ok(value: ())
}

function stage1_mir_terminate(mutable func: Stage1MirFunc, block_index: integer, term: Stage1MirTerminator) -> Result<unit, Stage1MirError> {
    if block_index < 0 or block_index >= func.mf_blocks.length() then {
        return Result.error(problem: Stage1MirError.invalid_block_index(func: func.mf_name, index: block_index))
    }
    when func.mf_blocks[block_index].mb_term is {
        Option.some(value: _term) => {
            return Result.error(problem: Stage1MirError.block_already_terminated(func: func.mf_name, block: block_index))
        }
        Option.none => { }
    }
    func.mf_blocks[block_index].mb_term = Option.some(value: term)
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- dump

function stage1_mir_slot_list_text(items: [integer]) -> string {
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

function stage1_mir_params_text(func: Stage1MirFunc) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < func.mf_params.length() {
        if i > 0 then {
            out.append(", ")
        }
        let p = func.mf_params[i]
        out.append("v")
        out.append(string(p.mp_value))
        if p.mp_name.length() > 0 then {
            out.append(":")
            out.append(p.mp_name)
        }
        when stage1_mir_value_kind(func, p.mp_value) is {
            Option.some(value: k) => {
                out.append(":")
                out.append(stage1_mir_kind_text(k))
            }
            Option.none => { out.append(":?") }
        }
        i += 1
    }
    return out.to_string()
}

function stage1_mir_values_text(func: Stage1MirFunc) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < func.mf_values.length() {
        if i > 0 then {
            out.append(", ")
        }
        let v = func.mf_values[i]
        out.append("v")
        out.append(string(v.mv_id))
        out.append(":")
        out.append(stage1_mir_kind_text(v.mv_kind))
        i += 1
    }
    return out.to_string()
}

function stage1_mir_instr_text(instr: Stage1MirInstr) -> string {
    when instr is {
        Stage1MirInstr.mi_const_int(dst: d, value: v) => {
            return "v" + string(d) + " = const_int " + string(v)
        }
        Stage1MirInstr.mi_const_bool(dst: d, value: v) => {
            return "v" + string(d) + " = const_bool " + stage1_mir_bool_text(v)
        }
        Stage1MirInstr.mi_const_float_bits(dst: d, bits: b) => {
            return "v" + string(d) + " = const_float_bits " + string(b)
        }
        Stage1MirInstr.mi_copy(dst: d, src: s) => {
            return "v" + string(d) + " = copy v" + string(s)
        }
        Stage1MirInstr.mi_unary(dst: d, op: op, src: s) => {
            return "v" + string(d) + " = unary " + stage1_mir_unary_op_text(op) + " v" + string(s)
        }
        Stage1MirInstr.mi_binary(dst: d, op: op, left: l, right: r) => {
            return "v" + string(d) + " = binary " + stage1_mir_binary_op_text(op) + " v" + string(l) + ", v" + string(r)
        }
        Stage1MirInstr.mi_convert(dst: d, src: s, op: op) => {
            return "v" + string(d) + " = convert " + stage1_mir_convert_op_text(op) + " v" + string(s)
        }
        Stage1MirInstr.mi_call(dst: dst, callee: callee, args: args) => {
            let mutable out = new_string_builder()
            when dst is {
                Option.some(value: d) => {
                    out.append("v")
                    out.append(string(d))
                    out.append(" = ")
                }
                Option.none => { }
            }
            out.append("call ")
            out.append(callee)
            out.append("(")
            out.append(stage1_mir_slot_list_text(args))
            out.append(")")
            return out.to_string()
        }
    }
    return "?"
}

function stage1_mir_instr_text_for_func(func: Stage1MirFunc, instr: Stage1MirInstr) -> string {
    when instr is {
        Stage1MirInstr.mi_const_int(dst: d, value: v) => {
            when stage1_mir_value_kind(func, d) is {
                Option.some(value: k) => {
                    if stage1_mir_kind_is_char(k) then {
                        return "v" + string(d) + " = const_char " + string(v)
                    }
                }
                Option.none => { }
            }
            return "v" + string(d) + " = const_int " + string(v)
        }
        _ => { }
    }
    return stage1_mir_instr_text(instr)
}

function stage1_mir_term_text(term: Stage1MirTerminator) -> string {
    when term is {
        Stage1MirTerminator.mt_jump(target: t) => {
            return "jump L" + string(t)
        }
        Stage1MirTerminator.mt_jump_if_true(cond: c, target: t, fallthrough: f) => {
            return "jump_if_true v" + string(c) + ", L" + string(t) + ", L" + string(f)
        }
        Stage1MirTerminator.mt_jump_if_false(cond: c, target: t, fallthrough: f) => {
            return "jump_if_false v" + string(c) + ", L" + string(t) + ", L" + string(f)
        }
        Stage1MirTerminator.mt_return(value: value) => {
            when value is {
                Option.some(value: s) => { return "return v" + string(s) }
                Option.none => { return "return" }
            }
        }
        Stage1MirTerminator.mt_trap(message: message) => {
            return "trap " + stage1_xir.string_literal_text(message)
        }
    }
    return "?"
}

function stage1_mir_dump_function(func: Stage1MirFunc) -> string {
    let mutable out = new_string_builder()
    out.append("function ")
    out.append(func.mf_name)
    out.append("(params=[")
    out.append(stage1_mir_params_text(func))
    out.append("], ret=")
    out.append(stage1_mir_kind_text(func.mf_ret_kind))
    out.append(", values=[")
    out.append(stage1_mir_values_text(func))
    out.append("]):\n")
    let mutable bi = 0
    while bi < func.mf_blocks.length() {
        let blk = func.mf_blocks[bi]
        out.append("  block L")
        out.append(string(blk.mb_label))
        out.append(":\n")
        let mutable ii = 0
        while ii < blk.mb_instrs.length() {
            out.append("    ")
            out.append(stage1_mir_instr_text_for_func(func, blk.mb_instrs[ii]))
            out.append("\n")
            ii += 1
        }
        out.append("    ")
        when blk.mb_term is {
            Option.some(value: term) => {
                out.append(stage1_mir_term_text(term))
            }
            Option.none => {
                out.append("unterminated")
            }
        }
        out.append("\n")
        bi += 1
    }
    return out.to_string()
}

function stage1_mir_dump_program(prog: Stage1MirProgram) -> string {
    let mutable out = new_string_builder()
    out.append("program main=")
    out.append(prog.mir_main)
    out.append(", functions=")
    out.append(string(prog.mir_functions.length()))
    out.append("\n")
    let mutable i = 0
    while i < prog.mir_functions.length() {
        out.append(stage1_mir_dump_function(prog.mir_functions[i]))
        i += 1
    }
    return out.to_string()
}

// ---------------------------------------------------------------- verifier helpers

function stage1_mir_instr_uses(instr: Stage1MirInstr) -> [integer] {
    let mutable out: [integer] = []
    when instr is {
        Stage1MirInstr.mi_const_int(dst: _d, value: _v) => { }
        Stage1MirInstr.mi_const_bool(dst: _d, value: _v) => { }
        Stage1MirInstr.mi_const_float_bits(dst: _d, bits: _b) => { }
        Stage1MirInstr.mi_copy(dst: _d, src: s) => {
            out.push(s)
        }
        Stage1MirInstr.mi_unary(dst: _d, op: _op, src: s) => {
            out.push(s)
        }
        Stage1MirInstr.mi_binary(dst: _d, op: _op, left: l, right: r) => {
            out.push(l)
            out.push(r)
        }
        Stage1MirInstr.mi_convert(dst: _d, src: s, op: _op) => {
            out.push(s)
        }
        Stage1MirInstr.mi_call(dst: _dst, callee: _c, args: args) => {
            let mutable i = 0
            while i < args.length() {
                out.push(args[i])
                i += 1
            }
        }
    }
    return out
}

function stage1_mir_instr_def(instr: Stage1MirInstr) -> Option<integer> {
    when instr is {
        Stage1MirInstr.mi_const_int(dst: d, value: _v) => { return Option.some(value: d) }
        Stage1MirInstr.mi_const_bool(dst: d, value: _v) => { return Option.some(value: d) }
        Stage1MirInstr.mi_const_float_bits(dst: d, bits: _b) => { return Option.some(value: d) }
        Stage1MirInstr.mi_copy(dst: d, src: _s) => { return Option.some(value: d) }
        Stage1MirInstr.mi_unary(dst: d, op: _op, src: _s) => { return Option.some(value: d) }
        Stage1MirInstr.mi_binary(dst: d, op: _op, left: _l, right: _r) => { return Option.some(value: d) }
        Stage1MirInstr.mi_convert(dst: d, src: _s, op: _op) => { return Option.some(value: d) }
        Stage1MirInstr.mi_call(dst: dst, callee: _c, args: _a) => { return dst }
    }
    return Option.none
}

function stage1_mir_term_uses(term: Stage1MirTerminator) -> [integer] {
    let mutable out: [integer] = []
    when term is {
        Stage1MirTerminator.mt_jump(target: _t) => { }
        Stage1MirTerminator.mt_jump_if_true(cond: c, target: _t, fallthrough: _f) => {
            out.push(c)
        }
        Stage1MirTerminator.mt_jump_if_false(cond: c, target: _t, fallthrough: _f) => {
            out.push(c)
        }
        Stage1MirTerminator.mt_return(value: value) => {
            when value is {
                Option.some(value: s) => { out.push(s) }
                Option.none => { }
            }
        }
        Stage1MirTerminator.mt_trap(message: _m) => { }
    }
    return out
}

function stage1_mir_term_targets(term: Stage1MirTerminator) -> [integer] {
    let mutable out: [integer] = []
    when term is {
        Stage1MirTerminator.mt_jump(target: t) => {
            out.push(t)
        }
        Stage1MirTerminator.mt_jump_if_true(cond: _c, target: t, fallthrough: f) => {
            out.push(t)
            out.push(f)
        }
        Stage1MirTerminator.mt_jump_if_false(cond: _c, target: t, fallthrough: f) => {
            out.push(t)
            out.push(f)
        }
        Stage1MirTerminator.mt_return(value: _v) => { }
        Stage1MirTerminator.mt_trap(message: _m) => { }
    }
    return out
}

// Result kind of a binary operator for concrete operand kinds, or none when
// the operator does not accept those operand kinds.
function stage1_mir_binary_result_kind(op: Stage1MirBinaryOp, left: Stage1MirKind, right: Stage1MirKind) -> Option<Stage1MirKind> {
    let lc = stage1_mir_kind_code(left)
    let rc = stage1_mir_kind_code(right)
    let both_int = lc == 1 and rc == 1
    let both_float = lc == 3 and rc == 3
    let both_bool = lc == 2 and rc == 2
    let both_char = lc == 4 and rc == 4
    when op is {
        Stage1MirBinaryOp.mb_add => {
            if both_int then { return Option.some(value: Stage1MirKind.mk_int) }
            if both_float then { return Option.some(value: Stage1MirKind.mk_float) }
            return Option.none
        }
        Stage1MirBinaryOp.mb_sub => {
            if both_int then { return Option.some(value: Stage1MirKind.mk_int) }
            if both_float then { return Option.some(value: Stage1MirKind.mk_float) }
            return Option.none
        }
        Stage1MirBinaryOp.mb_mul => {
            if both_int then { return Option.some(value: Stage1MirKind.mk_int) }
            if both_float then { return Option.some(value: Stage1MirKind.mk_float) }
            return Option.none
        }
        Stage1MirBinaryOp.mb_div => {
            if both_int then { return Option.some(value: Stage1MirKind.mk_int) }
            if both_float then { return Option.some(value: Stage1MirKind.mk_float) }
            return Option.none
        }
        Stage1MirBinaryOp.mb_rem => {
            if both_int then { return Option.some(value: Stage1MirKind.mk_int) }
            return Option.none
        }
        Stage1MirBinaryOp.mb_eq => {
            if both_int or both_float or both_char then { return Option.some(value: Stage1MirKind.mk_bool) }
            return Option.none
        }
        Stage1MirBinaryOp.mb_ne => {
            if both_int or both_float or both_char then { return Option.some(value: Stage1MirKind.mk_bool) }
            return Option.none
        }
        Stage1MirBinaryOp.mb_lt => {
            if both_int or both_float or both_char then { return Option.some(value: Stage1MirKind.mk_bool) }
            return Option.none
        }
        Stage1MirBinaryOp.mb_le => {
            if both_int or both_float or both_char then { return Option.some(value: Stage1MirKind.mk_bool) }
            return Option.none
        }
        Stage1MirBinaryOp.mb_gt => {
            if both_int or both_float or both_char then { return Option.some(value: Stage1MirKind.mk_bool) }
            return Option.none
        }
        Stage1MirBinaryOp.mb_ge => {
            if both_int or both_float or both_char then { return Option.some(value: Stage1MirKind.mk_bool) }
            return Option.none
        }
        Stage1MirBinaryOp.mb_bitand => {
            if both_int then { return Option.some(value: Stage1MirKind.mk_int) }
            return Option.none
        }
        Stage1MirBinaryOp.mb_bitor => {
            if both_int then { return Option.some(value: Stage1MirKind.mk_int) }
            return Option.none
        }
        Stage1MirBinaryOp.mb_bitxor => {
            if both_int then { return Option.some(value: Stage1MirKind.mk_int) }
            return Option.none
        }
        Stage1MirBinaryOp.mb_shl => {
            if both_int then { return Option.some(value: Stage1MirKind.mk_int) }
            return Option.none
        }
        Stage1MirBinaryOp.mb_shr => {
            if both_int then { return Option.some(value: Stage1MirKind.mk_int) }
            return Option.none
        }
        Stage1MirBinaryOp.mb_bool_and => {
            if both_bool then { return Option.some(value: Stage1MirKind.mk_bool) }
            return Option.none
        }
        Stage1MirBinaryOp.mb_bool_or => {
            if both_bool then { return Option.some(value: Stage1MirKind.mk_bool) }
            return Option.none
        }
    }
    return Option.none
}

function stage1_mir_check_instr_kinds(prog: Stage1MirProgram, func: Stage1MirFunc, kinds: [Stage1MirKind], block: integer, instr: Stage1MirInstr) -> Option<Stage1MirError> {
    let fname = func.mf_name
    when instr is {
        Stage1MirInstr.mi_const_int(dst: d, value: _v) => {
            let dk = kinds[d]
            if not stage1_mir_kind_is_int(dk) and not stage1_mir_kind_is_char(dk) then {
                return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "const_int destination", expected: "int or char", actual: stage1_mir_kind_text(dk)))
            }
        }
        Stage1MirInstr.mi_const_bool(dst: d, value: _v) => {
            let dk = kinds[d]
            if not stage1_mir_kind_is_bool(dk) then {
                return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "const_bool destination", expected: "bool", actual: stage1_mir_kind_text(dk)))
            }
        }
        Stage1MirInstr.mi_const_float_bits(dst: d, bits: _b) => {
            let dk = kinds[d]
            if not stage1_mir_kind_is_float(dk) then {
                return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "const_float_bits destination", expected: "float", actual: stage1_mir_kind_text(dk)))
            }
        }
        Stage1MirInstr.mi_copy(dst: d, src: s) => {
            let dk = kinds[d]
            let sk = kinds[s]
            if not stage1_mir_kind_is_value(dk) then {
                return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "copy destination", expected: "scalar value kind", actual: stage1_mir_kind_text(dk)))
            }
            if stage1_mir_kind_code(sk) != stage1_mir_kind_code(dk) then {
                return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "copy source", expected: stage1_mir_kind_text(dk), actual: stage1_mir_kind_text(sk)))
            }
        }
        Stage1MirInstr.mi_unary(dst: d, op: op, src: s) => {
            let dk = kinds[d]
            let sk = kinds[s]
            when op is {
                Stage1MirUnaryOp.mu_not => {
                    if not stage1_mir_kind_is_bool(sk) then {
                        return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "unary not operand", expected: "bool", actual: stage1_mir_kind_text(sk)))
                    }
                    if not stage1_mir_kind_is_bool(dk) then {
                        return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "unary not destination", expected: "bool", actual: stage1_mir_kind_text(dk)))
                    }
                }
                Stage1MirUnaryOp.mu_neg => {
                    if not stage1_mir_kind_is_int(sk) and not stage1_mir_kind_is_float(sk) then {
                        return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "unary neg operand", expected: "int or float", actual: stage1_mir_kind_text(sk)))
                    }
                    if stage1_mir_kind_code(dk) != stage1_mir_kind_code(sk) then {
                        return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "unary neg destination", expected: stage1_mir_kind_text(sk), actual: stage1_mir_kind_text(dk)))
                    }
                }
                Stage1MirUnaryOp.mu_pos => {
                    if not stage1_mir_kind_is_int(sk) and not stage1_mir_kind_is_float(sk) then {
                        return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "unary pos operand", expected: "int or float", actual: stage1_mir_kind_text(sk)))
                    }
                    if stage1_mir_kind_code(dk) != stage1_mir_kind_code(sk) then {
                        return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "unary pos destination", expected: stage1_mir_kind_text(sk), actual: stage1_mir_kind_text(dk)))
                    }
                }
                Stage1MirUnaryOp.mu_bitnot => {
                    if not stage1_mir_kind_is_int(sk) then {
                        return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "unary bitnot operand", expected: "int", actual: stage1_mir_kind_text(sk)))
                    }
                    if not stage1_mir_kind_is_int(dk) then {
                        return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "unary bitnot destination", expected: "int", actual: stage1_mir_kind_text(dk)))
                    }
                }
            }
        }
        Stage1MirInstr.mi_binary(dst: d, op: op, left: l, right: r) => {
            let dk = kinds[d]
            let lk = kinds[l]
            let rk = kinds[r]
            when stage1_mir_binary_result_kind(op, lk, rk) is {
                Option.some(value: expected) => {
                    if stage1_mir_kind_code(dk) != stage1_mir_kind_code(expected) then {
                        return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "binary " + stage1_mir_binary_op_text(op) + " destination", expected: stage1_mir_kind_text(expected), actual: stage1_mir_kind_text(dk)))
                    }
                }
                Option.none => {
                    return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "binary " + stage1_mir_binary_op_text(op) + " operands", expected: "matching operand kinds for operator", actual: stage1_mir_kind_text(lk) + " and " + stage1_mir_kind_text(rk)))
                }
            }
        }
        Stage1MirInstr.mi_convert(dst: d, src: s, op: op) => {
            let dk = kinds[d]
            let sk = kinds[s]
            when op is {
                Stage1MirConvertOp.mc_int_to_float => {
                    if not stage1_mir_kind_is_int(sk) then {
                        return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "convert int_to_float source", expected: "int", actual: stage1_mir_kind_text(sk)))
                    }
                    if not stage1_mir_kind_is_float(dk) then {
                        return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "convert int_to_float destination", expected: "float", actual: stage1_mir_kind_text(dk)))
                    }
                }
                Stage1MirConvertOp.mc_float_to_int => {
                    if not stage1_mir_kind_is_float(sk) then {
                        return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "convert float_to_int source", expected: "float", actual: stage1_mir_kind_text(sk)))
                    }
                    if not stage1_mir_kind_is_int(dk) then {
                        return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "convert float_to_int destination", expected: "int", actual: stage1_mir_kind_text(dk)))
                    }
                }
            }
        }
        Stage1MirInstr.mi_call(dst: dst, callee: callee, args: args) => {
            when stage1_mir_find_func(prog, callee) is {
                Option.some(value: target) => {
                    let expected_count = target.mf_params.length()
                    if args.length() != expected_count then {
                        return Option.some(value: Stage1MirError.call_arity_mismatch(func: fname, block: block, callee: callee, expected: expected_count, actual: args.length()))
                    }
                    let mutable ai = 0
                    while ai < args.length() {
                        let ak = kinds[args[ai]]
                        let pslot = target.mf_params[ai].mp_value
                        when stage1_mir_value_kind(target, pslot) is {
                            Option.some(value: pk) => {
                                if not stage1_mir_kind_is_value(pk) then {
                                    return Option.some(value: Stage1MirError.callee_invalid(func: fname, block: block, callee: callee))
                                }
                                if stage1_mir_kind_code(ak) != stage1_mir_kind_code(pk) then {
                                    return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "argument " + string(ai) + " to " + callee, expected: stage1_mir_kind_text(pk), actual: stage1_mir_kind_text(ak)))
                                }
                            }
                            Option.none => {
                                return Option.some(value: Stage1MirError.callee_invalid(func: fname, block: block, callee: callee))
                            }
                        }
                        ai += 1
                    }
                    let target_ret = target.mf_ret_kind
                    if stage1_mir_kind_is_unit(target_ret) then {
                        when dst is {
                            Option.some(value: d) => {
                                return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "call result for " + callee, expected: "unit (no destination)", actual: "v" + string(d)))
                            }
                            Option.none => { }
                        }
                    } else {
                        if not stage1_mir_kind_is_value(target_ret) then {
                            return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "return kind of callee " + callee, expected: "scalar value kind", actual: stage1_mir_kind_text(target_ret)))
                        }
                        when dst is {
                            Option.some(value: d) => {
                                let dk = kinds[d]
                                if stage1_mir_kind_code(dk) != stage1_mir_kind_code(target_ret) then {
                                    return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "call result for " + callee, expected: stage1_mir_kind_text(target_ret), actual: stage1_mir_kind_text(dk)))
                                }
                            }
                            Option.none => {
                                return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "call result for " + callee, expected: stage1_mir_kind_text(target_ret), actual: "none"))
                            }
                        }
                    }
                }
                Option.none => {
                    return Option.some(value: Stage1MirError.callee_not_found(func: fname, block: block, callee: callee))
                }
            }
        }
    }
    return Option.none
}

function stage1_mir_check_term(func: Stage1MirFunc, kinds: [Stage1MirKind], block: integer, term: Stage1MirTerminator) -> Option<Stage1MirError> {
    let fname = func.mf_name
    when term is {
        Stage1MirTerminator.mt_jump(target: t) => {
            when stage1_mir_find_block_index(func, t) is {
                Option.some(value: _idx) => { }
                Option.none => {
                    return Option.some(value: Stage1MirError.undefined_target(func: fname, block: block, target: t))
                }
            }
        }
        Stage1MirTerminator.mt_jump_if_true(cond: c, target: t, fallthrough: f) => {
            let ck = kinds[c]
            if not stage1_mir_kind_is_bool(ck) then {
                return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "jump_if_true condition", expected: "bool", actual: stage1_mir_kind_text(ck)))
            }
            when stage1_mir_find_block_index(func, t) is {
                Option.some(value: _idx) => { }
                Option.none => {
                    return Option.some(value: Stage1MirError.undefined_target(func: fname, block: block, target: t))
                }
            }
            when stage1_mir_find_block_index(func, f) is {
                Option.some(value: _idx) => { }
                Option.none => {
                    return Option.some(value: Stage1MirError.undefined_target(func: fname, block: block, target: f))
                }
            }
        }
        Stage1MirTerminator.mt_jump_if_false(cond: c, target: t, fallthrough: f) => {
            let ck = kinds[c]
            if not stage1_mir_kind_is_bool(ck) then {
                return Option.some(value: Stage1MirError.kind_mismatch(func: fname, block: block, what: "jump_if_false condition", expected: "bool", actual: stage1_mir_kind_text(ck)))
            }
            when stage1_mir_find_block_index(func, t) is {
                Option.some(value: _idx) => { }
                Option.none => {
                    return Option.some(value: Stage1MirError.undefined_target(func: fname, block: block, target: t))
                }
            }
            when stage1_mir_find_block_index(func, f) is {
                Option.some(value: _idx) => { }
                Option.none => {
                    return Option.some(value: Stage1MirError.undefined_target(func: fname, block: block, target: f))
                }
            }
        }
        Stage1MirTerminator.mt_return(value: value) => {
            let ret = func.mf_ret_kind
            when value is {
                Option.some(value: s) => {
                    let actual = kinds[s]
                    if stage1_mir_kind_is_unit(ret) then {
                        return Option.some(value: Stage1MirError.return_kind_mismatch(func: fname, block: block, expected: "unit", actual: stage1_mir_kind_text(actual)))
                    }
                    if stage1_mir_kind_code(actual) != stage1_mir_kind_code(ret) then {
                        return Option.some(value: Stage1MirError.return_kind_mismatch(func: fname, block: block, expected: stage1_mir_kind_text(ret), actual: stage1_mir_kind_text(actual)))
                    }
                }
                Option.none => {
                    if not stage1_mir_kind_is_unit(ret) then {
                        return Option.some(value: Stage1MirError.return_kind_mismatch(func: fname, block: block, expected: stage1_mir_kind_text(ret), actual: "unit"))
                    }
                }
            }
        }
        Stage1MirTerminator.mt_trap(message: _m) => { }
    }
    return Option.none
}

// ---------------------------------------------------------------- verifier

function stage1_mir_verify_function(prog: Stage1MirProgram, func: Stage1MirFunc) -> Result<unit, Stage1MirError> {
    let fname = func.mf_name
    let nvals = func.mf_values.length()

    if not stage1_mir_kind_is_return(func.mf_ret_kind) then {
        return Result.error(problem: Stage1MirError.invalid_kind(func: fname, kind: stage1_mir_kind_text(func.mf_ret_kind)))
    }

    // Dense, unique value ids 0..N-1 and a kind array indexed by value id.
    let mutable kinds: [Stage1MirKind] = []
    let mutable seen: [boolean] = []
    let mutable i = 0
    while i < nvals {
        kinds.push(Stage1MirKind.mk_unknown)
        seen.push(false)
        i += 1
    }
    i = 0
    while i < nvals {
        let v = func.mf_values[i]
        if v.mv_id < 0 or v.mv_id >= nvals then {
            return Result.error(problem: Stage1MirError.invalid_value(func: fname, value: v.mv_id))
        }
        if seen[v.mv_id] then {
            return Result.error(problem: Stage1MirError.duplicate_value(func: fname, value: v.mv_id))
        }
        seen[v.mv_id] = true
        kinds[v.mv_id] = v.mv_kind
        i += 1
    }

    // Parameters define their slots at entry.
    let mutable entry_defined = stage1_mir_bool_list(nvals, false)
    i = 0
    while i < func.mf_params.length() {
        let p = func.mf_params[i]
        if p.mp_value < 0 or p.mp_value >= nvals then {
            return Result.error(problem: Stage1MirError.invalid_param(func: fname, value: p.mp_value))
        }
        if entry_defined[p.mp_value] then {
            return Result.error(problem: Stage1MirError.duplicate_value(func: fname, value: p.mp_value))
        }
        let pk = kinds[p.mp_value]
        if not stage1_mir_kind_is_value(pk) then {
            return Result.error(problem: Stage1MirError.kind_mismatch(func: fname, block: 0, what: "parameter " + p.mp_name, expected: "scalar value kind", actual: stage1_mir_kind_text(pk)))
        }
        entry_defined[p.mp_value] = true
        i += 1
    }

    let nb = func.mf_blocks.length()
    if nb == 0 then {
        return Result.error(problem: Stage1MirError.no_blocks(func: fname))
    }

    // Unique block labels.
    i = 0
    while i < nb {
        let label_i = func.mf_blocks[i].mb_label
        let mutable j = i + 1
        while j < nb {
            if func.mf_blocks[j].mb_label == label_i then {
                return Result.error(problem: Stage1MirError.duplicate_label(func: fname, label: label_i))
            }
            j += 1
        }
        i += 1
    }

    // First pass: validate terminators/targets and instruction operands/kinds,
    // collecting per-block definition sets for the must-defined analysis.
    let mutable def_sets: [[boolean]] = []
    i = 0
    while i < nb {
        let blk = func.mf_blocks[i]
        let mutable defs = stage1_mir_bool_list(nvals, false)
        let mutable ii = 0
        while ii < blk.mb_instrs.length() {
            let instr = blk.mb_instrs[ii]
            let uses = stage1_mir_instr_uses(instr)
            let mutable ui = 0
            while ui < uses.length() {
                let u = uses[ui]
                if u < 0 or u >= nvals then {
                    return Result.error(problem: Stage1MirError.undefined_value(func: fname, block: i, value: u))
                }
                ui += 1
            }
            when stage1_mir_instr_def(instr) is {
                Option.some(value: d) => {
                    if d < 0 or d >= nvals then {
                        return Result.error(problem: Stage1MirError.undefined_value(func: fname, block: i, value: d))
                    }
                    defs[d] = true
                }
                Option.none => { }
            }
            when stage1_mir_check_instr_kinds(prog, func, kinds, i, instr) is {
                Option.some(value: problem) => {
                    return Result.error(problem: problem)
                }
                Option.none => { }
            }
            ii += 1
        }
        when blk.mb_term is {
            Option.some(value: term) => {
                let term_uses = stage1_mir_term_uses(term)
                let mutable ui = 0
                while ui < term_uses.length() {
                    let u = term_uses[ui]
                    if u < 0 or u >= nvals then {
                        return Result.error(problem: Stage1MirError.undefined_value(func: fname, block: i, value: u))
                    }
                    ui += 1
                }
                when stage1_mir_check_term(func, kinds, i, term) is {
                    Option.some(value: problem) => {
                        return Result.error(problem: problem)
                    }
                    Option.none => { }
                }
            }
            Option.none => {
                return Result.error(problem: Stage1MirError.missing_terminator(func: fname, block: i))
            }
        }
        def_sets.push(defs)
        i += 1
    }

    // Predecessor lists from terminators.
    let mutable preds: [[integer]] = []
    i = 0
    while i < nb {
        preds.push([])
        i += 1
    }
    i = 0
    while i < nb {
        when func.mf_blocks[i].mb_term is {
            Option.some(value: term) => {
                let targets = stage1_mir_term_targets(term)
                let mutable ti = 0
                while ti < targets.length() {
                    when stage1_mir_find_block_index(func, targets[ti]) is {
                        Option.some(value: target_index) => {
                            preds[target_index].push(i)
                        }
                        Option.none => { }
                    }
                    ti += 1
                }
            }
            Option.none => { }
        }
        i += 1
    }

    // Must-defined dataflow: in[entry] = params; in[B] = intersection of
    // predecessors' out sets, where out[P] = in[P] union defs[P].  The greatest
    // fixed point starts non-entry in sets at "all defined".
    let mutable in_sets: [[boolean]] = []
    i = 0
    while i < nb {
        in_sets.push(stage1_mir_bool_list(nvals, true))
        i += 1
    }
    let mutable changed = true
    let mutable iter = 0
    let max_iter = nb * 2 + 4
    while changed and iter < max_iter {
        changed = false
        let mutable b = 0
        while b < nb {
            let mutable next_in = stage1_mir_bool_list(nvals, false)
            if b == 0 then {
                next_in = stage1_mir_copy_bools(entry_defined)
            } else if preds[b].length() == 0 then {
                next_in = stage1_mir_bool_list(nvals, false)
            } else {
                let first_pred = preds[b][0]
                let mutable v = 0
                while v < nvals {
                    next_in[v] = in_sets[first_pred][v] or def_sets[first_pred][v]
                    v += 1
                }
                let mutable pi = 1
                while pi < preds[b].length() {
                    let pred = preds[b][pi]
                    v = 0
                    while v < nvals {
                        let pred_out = in_sets[pred][v] or def_sets[pred][v]
                        next_in[v] = next_in[v] and pred_out
                        v += 1
                    }
                    pi += 1
                }
            }
            let mutable same = true
            let mutable v = 0
            while v < nvals {
                if next_in[v] != in_sets[b][v] then {
                    same = false
                }
                v += 1
            }
            if not same then {
                in_sets[b] = next_in
                changed = true
            }
            b += 1
        }
        iter += 1
    }

    // Second pass: defs before uses in block order, starting from must-defined
    // entry sets.
    i = 0
    while i < nb {
        let blk = func.mf_blocks[i]
        let mutable defined = stage1_mir_copy_bools(in_sets[i])
        let mutable ii = 0
        while ii < blk.mb_instrs.length() {
            let instr = blk.mb_instrs[ii]
            let uses = stage1_mir_instr_uses(instr)
            let mutable ui = 0
            while ui < uses.length() {
                let u = uses[ui]
                if not defined[u] then {
                    return Result.error(problem: Stage1MirError.use_before_def(func: fname, block: i, value: u))
                }
                ui += 1
            }
            when stage1_mir_instr_def(instr) is {
                Option.some(value: d) => {
                    defined[d] = true
                }
                Option.none => { }
            }
            ii += 1
        }
        when blk.mb_term is {
            Option.some(value: term) => {
                let uses = stage1_mir_term_uses(term)
                let mutable ui = 0
                while ui < uses.length() {
                    let u = uses[ui]
                    if not defined[u] then {
                        return Result.error(problem: Stage1MirError.use_before_def(func: fname, block: i, value: u))
                    }
                    ui += 1
                }
            }
            Option.none => { }
        }
        i += 1
    }

    return Result.ok(value: ())
}

function stage1_mir_verify_program(prog: Stage1MirProgram) -> Result<unit, Stage1MirError> {
    let n = prog.mir_functions.length()
    let mutable i = 0
    while i < n {
        let name_i = prog.mir_functions[i].mf_name
        let mutable j = i + 1
        while j < n {
            if prog.mir_functions[j].mf_name == name_i then {
                return Result.error(problem: Stage1MirError.duplicate_function(name: name_i))
            }
            j += 1
        }
        i += 1
    }
    i = 0
    while i < n {
        when stage1_mir_verify_function(prog, prog.mir_functions[i]) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
        i += 1
    }
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- XIR subset adapter

function stage1_mir_xir_kind(kind: Stage1XirScalarKind) -> Stage1MirKind {
    when kind is {
        Stage1XirScalarKind.sk_int => { return Stage1MirKind.mk_int }
        Stage1XirScalarKind.sk_bool => { return Stage1MirKind.mk_bool }
        Stage1XirScalarKind.sk_float => { return Stage1MirKind.mk_float }
        Stage1XirScalarKind.sk_char => { return Stage1MirKind.mk_char }
        Stage1XirScalarKind.sk_unknown => { return Stage1MirKind.mk_unknown }
    }
    return Stage1MirKind.mk_unknown
}

function stage1_mir_xir_ret_kind(kind: Stage1XirScalarKind) -> Stage1MirKind {
    when kind is {
        Stage1XirScalarKind.sk_unknown => { return Stage1MirKind.mk_unit }
        Stage1XirScalarKind.sk_int => { return Stage1MirKind.mk_int }
        Stage1XirScalarKind.sk_bool => { return Stage1MirKind.mk_bool }
        Stage1XirScalarKind.sk_float => { return Stage1MirKind.mk_float }
        Stage1XirScalarKind.sk_char => { return Stage1MirKind.mk_char }
    }
    return Stage1MirKind.mk_unit
}

function stage1_mir_xir_label_of(instr: Stage1XirInstr) -> Option<integer> {
    when instr is {
        Stage1XirInstr.i_label(label: label) => { return Option.some(value: label) }
        _ => { }
    }
    return Option.none
}

function stage1_mir_xir_unary_op(op: string) -> Option<Stage1MirUnaryOp> {
    if op == "not" then { return Option.some(value: Stage1MirUnaryOp.mu_not) }
    if op == "-" then { return Option.some(value: Stage1MirUnaryOp.mu_neg) }
    if op == "+" then { return Option.some(value: Stage1MirUnaryOp.mu_pos) }
    if op == "~" then { return Option.some(value: Stage1MirUnaryOp.mu_bitnot) }
    return Option.none
}

function stage1_mir_xir_binary_op(op: string) -> Option<Stage1MirBinaryOp> {
    if op == "+" then { return Option.some(value: Stage1MirBinaryOp.mb_add) }
    if op == "-" then { return Option.some(value: Stage1MirBinaryOp.mb_sub) }
    if op == "*" then { return Option.some(value: Stage1MirBinaryOp.mb_mul) }
    if op == "/" then { return Option.some(value: Stage1MirBinaryOp.mb_div) }
    if op == "%" then { return Option.some(value: Stage1MirBinaryOp.mb_rem) }
    if op == "==" then { return Option.some(value: Stage1MirBinaryOp.mb_eq) }
    if op == "!=" then { return Option.some(value: Stage1MirBinaryOp.mb_ne) }
    if op == "<" then { return Option.some(value: Stage1MirBinaryOp.mb_lt) }
    if op == "<=" then { return Option.some(value: Stage1MirBinaryOp.mb_le) }
    if op == ">" then { return Option.some(value: Stage1MirBinaryOp.mb_gt) }
    if op == ">=" then { return Option.some(value: Stage1MirBinaryOp.mb_ge) }
    if op == "&" then { return Option.some(value: Stage1MirBinaryOp.mb_bitand) }
    if op == "|" then { return Option.some(value: Stage1MirBinaryOp.mb_bitor) }
    if op == "^" then { return Option.some(value: Stage1MirBinaryOp.mb_bitxor) }
    if op == "<<" then { return Option.some(value: Stage1MirBinaryOp.mb_shl) }
    if op == ">>" then { return Option.some(value: Stage1MirBinaryOp.mb_shr) }
    if op == "and" then { return Option.some(value: Stage1MirBinaryOp.mb_bool_and) }
    if op == "or" then { return Option.some(value: Stage1MirBinaryOp.mb_bool_or) }
    return Option.none
}

function stage1_mir_find_xir_func(prog: Stage1XirProgram, name: string) -> Option<Stage1XirFunc> {
    let mutable i = 0
    while i < prog.functions.length() {
        if prog.functions[i].xname == name then {
            return Option.some(value: prog.functions[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_mir_start_block(mutable blocks: [Stage1MirBlock], label: integer) -> integer {
    blocks.push(Stage1MirBlock(mb_label: label, mb_instrs: [], mb_term: Option.none))
    return blocks.length() - 1
}

function stage1_mir_translate_xir_func(prog: Stage1XirProgram, xfunc: Stage1XirFunc) -> Result<Stage1MirFunc, Stage1MirError> {
    let fname = xfunc.xname
    let nslots = xfunc.xnslots
    if nslots < 0 then {
        return Result.error(problem: Stage1MirError.malformed_xir(func: fname, message: "negative slot count " + string(nslots)))
    }
    if xfunc.xslot_kinds.length() != nslots then {
        return Result.error(problem: Stage1MirError.malformed_xir(func: fname, message: "slot kind table length " + string(xfunc.xslot_kinds.length()) + " does not match slot count " + string(nslots)))
    }

    let mutable values: [Stage1MirValue] = []
    let mutable si = 0
    while si < nslots {
        values.push(Stage1MirValue(mv_id: si, mv_kind: stage1_mir_xir_kind(xfunc.xslot_kinds[si])))
        si += 1
    }

    let mutable params: [Stage1MirParam] = []
    let mutable pi = 0
    while pi < xfunc.xparams.length() {
        let pslot = xfunc.xparams[pi]
        if pslot < 0 or pslot >= nslots then {
            return Result.error(problem: Stage1MirError.malformed_xir(func: fname, message: "parameter slot " + string(pslot) + " is out of range"))
        }
        let mutable duplicated = false
        let mutable qi = 0
        while qi < params.length() {
            if params[qi].mp_value == pslot then {
                duplicated = true
            }
            qi += 1
        }
        if duplicated then {
            return Result.error(problem: Stage1MirError.duplicate_value(func: fname, value: pslot))
        }
        let pk = values[pslot].mv_kind
        if not stage1_mir_kind_is_value(pk) then {
            return Result.error(problem: Stage1MirError.unsupported_xir_kind(func: fname, slot: pslot, kind: stage1_mir_kind_text(pk)))
        }
        let mutable pname = ""
        if pi < xfunc.xparam_names.length() then {
            pname = xfunc.xparam_names[pi]
        }
        params.push(Stage1MirParam(mp_value: pslot, mp_name: pname))
        pi += 1
    }

    let body = xfunc.xbody

    // Pre-scan labels: reject duplicates and find a synthetic-label base.
    let mutable max_label = -1
    let mutable li = 0
    while li < body.length() {
        when stage1_mir_xir_label_of(body[li]) is {
            Option.some(value: label) => {
                let mutable lj = 0
                while lj < li {
                    when stage1_mir_xir_label_of(body[lj]) is {
                        Option.some(value: prev) => {
                            if prev == label then {
                                return Result.error(problem: Stage1MirError.duplicate_label(func: fname, label: label))
                            }
                        }
                        Option.none => { }
                    }
                    lj += 1
                }
                if label > max_label then {
                    max_label = label
                }
            }
            Option.none => { }
        }
        li += 1
    }

    let mutable blocks: [Stage1MirBlock] = []
    let mutable next_label = max_label + 1
    let mutable cur: Option<integer> = Option.none
    let mutable i = 0
    while i < body.length() {
        let instr = body[i]
        when stage1_mir_xir_label_of(instr) is {
            Option.some(value: label) => {
                when cur is {
                    Option.some(value: ci) => {
                        when blocks[ci].mb_term is {
                            Option.none => {
                                blocks[ci].mb_term = Option.some(value: Stage1MirTerminator.mt_jump(target: label))
                            }
                            Option.some(value: _term) => { }
                        }
                    }
                    Option.none => { }
                }
                let index = stage1_mir_start_block(blocks, label)
                cur = Option.some(value: index)
            }
            Option.none => {
                let mutable ci = -1
                when cur is {
                    Option.some(value: existing) => { ci = existing }
                    Option.none => {
                        ci = stage1_mir_start_block(blocks, next_label)
                        next_label += 1
                        cur = Option.some(value: ci)
                    }
                }
                let mutable terminated = false
                when blocks[ci].mb_term is {
                    Option.some(value: _term) => { terminated = true }
                    Option.none => { }
                }
                if not terminated then {
                    when instr is {
                        Stage1XirInstr.i_nop => { }
                        Stage1XirInstr.i_const_int(payload: p) => {
                            if p.dst >= 0 and p.dst < nslots and stage1_mir_kind_is_char(values[p.dst].mv_kind) then {
                                return Result.error(problem: Stage1MirError.kind_mismatch(func: fname, block: 0, what: "const_int destination", expected: "int", actual: "char"))
                            }
                            blocks[ci].mb_instrs.push(Stage1MirInstr.mi_const_int(dst: p.dst, value: p.value))
                        }
                        Stage1XirInstr.i_const_bool(payload: p) => {
                            blocks[ci].mb_instrs.push(Stage1MirInstr.mi_const_bool(dst: p.dst, value: p.value))
                        }
                        Stage1XirInstr.i_const_char(payload: p) => {
                            if p.dst < 0 or p.dst >= nslots then {
                                return Result.error(problem: Stage1MirError.malformed_xir(func: fname, message: "const_char destination slot t" + string(p.dst) + " is out of range"))
                            }
                            if not stage1_mir_kind_is_char(values[p.dst].mv_kind) then {
                                return Result.error(problem: Stage1MirError.kind_mismatch(func: fname, block: 0, what: "const_char destination", expected: "char", actual: stage1_mir_kind_text(values[p.dst].mv_kind)))
                            }
                            blocks[ci].mb_instrs.push(Stage1MirInstr.mi_const_int(dst: p.dst, value: p.value))
                        }
                        Stage1XirInstr.i_const_float_bits(payload: p) => {
                            blocks[ci].mb_instrs.push(Stage1MirInstr.mi_const_float_bits(dst: p.dst, bits: p.bits))
                        }
                        Stage1XirInstr.i_move(payload: p) => {
                            blocks[ci].mb_instrs.push(Stage1MirInstr.mi_copy(dst: p.dst, src: p.src))
                        }
                        Stage1XirInstr.i_unary(payload: p) => {
                            when stage1_mir_xir_unary_op(p.op) is {
                                Option.some(value: op) => {
                                    blocks[ci].mb_instrs.push(Stage1MirInstr.mi_unary(dst: p.dst, op: op, src: p.src))
                                }
                                Option.none => {
                                    return Result.error(problem: Stage1MirError.unsupported_xir_op(func: fname, index: i, op: p.op))
                                }
                            }
                        }
                        Stage1XirInstr.i_binary(payload: p) => {
                            when stage1_mir_xir_binary_op(p.op) is {
                                Option.some(value: op) => {
                                    blocks[ci].mb_instrs.push(Stage1MirInstr.mi_binary(dst: p.dst, op: op, left: p.left, right: p.right))
                                }
                                Option.none => {
                                    return Result.error(problem: Stage1MirError.unsupported_xir_op(func: fname, index: i, op: p.op))
                                }
                            }
                        }
                        Stage1XirInstr.i_as_type(payload: p) => {
                            if p.dst < 0 or p.dst >= nslots then {
                                return Result.error(problem: Stage1MirError.malformed_xir(func: fname, message: "as_type destination slot t" + string(p.dst) + " is out of range"))
                            }
                            if p.src < 0 or p.src >= nslots then {
                                return Result.error(problem: Stage1MirError.malformed_xir(func: fname, message: "as_type source slot t" + string(p.src) + " is out of range"))
                            }
                            let sk = values[p.src].mv_kind
                            let dk = values[p.dst].mv_kind
                            when p.ty is {
                                Stage1XirTypetest.tt_float => {
                                    if not stage1_mir_kind_is_float(dk) then {
                                        return Result.error(problem: Stage1MirError.kind_mismatch(func: fname, block: 0, what: "as_type destination", expected: "float", actual: stage1_mir_kind_text(dk)))
                                    }
                                    if stage1_mir_kind_is_float(sk) then {
                                        blocks[ci].mb_instrs.push(Stage1MirInstr.mi_copy(dst: p.dst, src: p.src))
                                    } else if stage1_mir_kind_is_int(sk) then {
                                        blocks[ci].mb_instrs.push(Stage1MirInstr.mi_convert(dst: p.dst, src: p.src, op: Stage1MirConvertOp.mc_int_to_float))
                                    } else {
                                        return Result.error(problem: Stage1MirError.kind_mismatch(func: fname, block: 0, what: "as_type source", expected: "int or float", actual: stage1_mir_kind_text(sk)))
                                    }
                                }
                                Stage1XirTypetest.tt_integer => {
                                    if not stage1_mir_kind_is_int(dk) then {
                                        return Result.error(problem: Stage1MirError.kind_mismatch(func: fname, block: 0, what: "as_type destination", expected: "int", actual: stage1_mir_kind_text(dk)))
                                    }
                                    if stage1_mir_kind_is_int(sk) then {
                                        blocks[ci].mb_instrs.push(Stage1MirInstr.mi_copy(dst: p.dst, src: p.src))
                                    } else if stage1_mir_kind_is_float(sk) then {
                                        blocks[ci].mb_instrs.push(Stage1MirInstr.mi_convert(dst: p.dst, src: p.src, op: Stage1MirConvertOp.mc_float_to_int))
                                    } else {
                                        return Result.error(problem: Stage1MirError.kind_mismatch(func: fname, block: 0, what: "as_type source", expected: "int or float", actual: stage1_mir_kind_text(sk)))
                                    }
                                }
                                _ => {
                                    return Result.error(problem: Stage1MirError.unsupported_xir_op(func: fname, index: i, op: "as " + stage1_xir.typetest_text(p.ty)))
                                }
                            }
                        }
                        Stage1XirInstr.i_call(payload: p) => {
                            when stage1_mir_find_xir_func(prog, p.name) is {
                                Option.some(value: callee) => {
                                    let callee_ret = stage1_mir_xir_ret_kind(callee.xret_kind)
                                    if stage1_mir_kind_is_unit(callee_ret) then {
                                        blocks[ci].mb_instrs.push(Stage1MirInstr.mi_call(dst: Option.none, callee: p.name, args: p.args))
                                    } else {
                                        blocks[ci].mb_instrs.push(Stage1MirInstr.mi_call(dst: Option.some(value: p.dst), callee: p.name, args: p.args))
                                    }
                                }
                                Option.none => {
                                    return Result.error(problem: Stage1MirError.unknown_callee(func: fname, index: i, callee: p.name))
                                }
                            }
                        }
                        Stage1XirInstr.i_jump(label: target) => {
                            blocks[ci].mb_term = Option.some(value: Stage1MirTerminator.mt_jump(target: target))
                        }
                        Stage1XirInstr.i_jump_if_false(payload: p) => {
                            if i + 1 >= body.length() then {
                                return Result.error(problem: Stage1MirError.malformed_xir(func: fname, message: "conditional jump at index " + string(i) + " has no fallthrough instruction"))
                            }
                            let mutable fallthrough_label = next_label
                            let mutable synthesize = false
                            when stage1_mir_xir_label_of(body[i + 1]) is {
                                Option.some(value: next_lbl) => {
                                    fallthrough_label = next_lbl
                                    synthesize = false
                                }
                                Option.none => {
                                    fallthrough_label = next_label
                                    next_label += 1
                                    synthesize = true
                                }
                            }
                            blocks[ci].mb_term = Option.some(value: Stage1MirTerminator.mt_jump_if_false(cond: p.src, target: p.label, fallthrough: fallthrough_label))
                            if synthesize then {
                                let fallthrough_index = stage1_mir_start_block(blocks, fallthrough_label)
                                cur = Option.some(value: fallthrough_index)
                            }
                        }
                        Stage1XirInstr.i_jump_if_true(payload: p) => {
                            if i + 1 >= body.length() then {
                                return Result.error(problem: Stage1MirError.malformed_xir(func: fname, message: "conditional jump at index " + string(i) + " has no fallthrough instruction"))
                            }
                            let mutable fallthrough_label = next_label
                            let mutable synthesize = false
                            when stage1_mir_xir_label_of(body[i + 1]) is {
                                Option.some(value: next_lbl) => {
                                    fallthrough_label = next_lbl
                                    synthesize = false
                                }
                                Option.none => {
                                    fallthrough_label = next_label
                                    next_label += 1
                                    synthesize = true
                                }
                            }
                            blocks[ci].mb_term = Option.some(value: Stage1MirTerminator.mt_jump_if_true(cond: p.src, target: p.label, fallthrough: fallthrough_label))
                            if synthesize then {
                                let fallthrough_index = stage1_mir_start_block(blocks, fallthrough_label)
                                cur = Option.some(value: fallthrough_index)
                            }
                        }
                        Stage1XirInstr.i_return(value: value) => {
                            blocks[ci].mb_term = Option.some(value: Stage1MirTerminator.mt_return(value: value))
                        }
                        Stage1XirInstr.i_fail(message: message) => {
                            blocks[ci].mb_term = Option.some(value: Stage1MirTerminator.mt_trap(message: message))
                        }
                        Stage1XirInstr.i_jump_if_throw(label: _label) => {
                            // Accepted scalar MIR programs contain no
                            // throw-producing instruction, so the throw flag is
                            // statically clear; the throw-check falls through.
                        }
                        Stage1XirInstr.i_rethrow => {
                            blocks[ci].mb_term = Option.some(value: Stage1MirTerminator.mt_trap(message: "rethrow"))
                        }
                        _ => {
                            return Result.error(problem: Stage1MirError.unsupported_xir_instruction(func: fname, index: i, instruction: stage1_xir.instr_text(instr)))
                        }
                    }
                }
            }
        }
        i += 1
    }

    if blocks.length() == 0 then {
        return Result.error(problem: Stage1MirError.malformed_xir(func: fname, message: "function body produced no basic blocks"))
    }
    let last_index = blocks.length() - 1
    when blocks[last_index].mb_term is {
        Option.none => {
            return Result.error(problem: Stage1MirError.malformed_xir(func: fname, message: "block L" + string(blocks[last_index].mb_label) + " has no terminator at end of function"))
        }
        Option.some(value: _term) => { }
    }

    let ret_kind = stage1_mir_xir_ret_kind(xfunc.xret_kind)
    return Result.ok(value: Stage1MirFunc(
        mf_name: fname,
        mf_params: params,
        mf_values: values,
        mf_blocks: blocks,
        mf_ret_kind: ret_kind))
}

function stage1_mir_from_xir_subset(prog: Stage1XirProgram) -> Result<Stage1MirProgram, Stage1MirError> {
    let mutable funcs: [Stage1MirFunc] = []
    let mutable i = 0
    while i < prog.functions.length() {
        when stage1_mir_translate_xir_func(prog, prog.functions[i]) is {
            Result.ok(value: func) => {
                funcs.push(func)
            }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
        i += 1
    }
    let mir = Stage1MirProgram(mir_functions: funcs, mir_main: prog.main_name)
    when stage1_mir_verify_program(mir) is {
        Result.ok(value: _) => {
            return Result.ok(value: mir)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: Stage1MirError.malformed_xir(func: "", message: "unreachable"))
}
