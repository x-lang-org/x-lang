// X stage1 self-hosting compiler: MIR -> LIR lowerer (module stage1_mir_lower)
//
// Pipeline position: HIR -> MIR -> LIR -> XIR -> backend.
//
// Lowers the typed scalar MIR subset into target-independent LIR virtual
// registers.  MIR values map one-to-one to LIR virtual registers (same ids),
// MIR blocks map to LIR blocks (same labels), and MIR conditional terminators
// become explicit two-way LIR branches so block layout order never changes
// semantics.
//
// Scope: integer/bool/char/float scalar MIR.  Unknown values, unit values,
// trap terminators, and non-internal calls are rejected with typed errors
// instead of being mistranslated.  Char values map to `rk_char` LIR virtual
// registers (constants, copies and comparisons); float values map to
// `rk_float` (64-bit IEEE-754 constants, copies, unary +/-/-,
// add/sub/mul/div, ordered comparisons and int<->float conversions).
// Integer `/`, `%`, `<<` and `>>` lower to the matching LIR ALU ops.  The
// generated LIR program is verified before it is returned.
//
// Public API:
//   stage1_mir_lower_to_lir(program) -> Result<Stage1LirProgram, Stage1MirLowerError>
//   stage1_mir_lower_error_text(err) -> string

module stage1_mir_lower

import stage1_lir
import stage1_mir

choice Stage1MirLowerErrorKind {
    ml_invalid_mir,
    ml_unsupported,
    ml_invalid_lir,
}

record Stage1MirLowerError {
    kind: Stage1MirLowerErrorKind,
    message: string,
}

function stage1_mir_lower_error_text(err: Stage1MirLowerError) -> string {
    when err.kind is {
        Stage1MirLowerErrorKind.ml_invalid_mir => {
            return "invalid MIR: " + err.message
        }
        Stage1MirLowerErrorKind.ml_unsupported => {
            return "unsupported MIR for LIR: " + err.message
        }
        Stage1MirLowerErrorKind.ml_invalid_lir => {
            return "lowered LIR failed verification: " + err.message
        }
    }
    return err.message
}

function stage1_mir_lower_fail(kind: Stage1MirLowerErrorKind, message: string) {
    throw Stage1MirLowerError(kind: kind, message: message)
}

function stage1_mir_lower_kind(kind: Stage1MirKind, what: string) -> Stage1LirRegKind {
    when kind is {
        Stage1MirKind.mk_int => { return Stage1LirRegKind.rk_i64 }
        Stage1MirKind.mk_bool => { return Stage1LirRegKind.rk_bool }
        Stage1MirKind.mk_float => { return Stage1LirRegKind.rk_float }
        Stage1MirKind.mk_char => { return Stage1LirRegKind.rk_char }
        _ => {
            stage1_mir_lower_fail(Stage1MirLowerErrorKind.ml_unsupported,
                what + " has non-scalar MIR kind " + stage1_mir.kind_text(kind))
        }
    }
    return Stage1LirRegKind.rk_i64
}

function stage1_mir_lower_cmp_width(kind: Stage1LirRegKind) -> Stage1LirWidth {
    when kind is {
        Stage1LirRegKind.rk_char => { return Stage1LirWidth.lw_char }
        Stage1LirRegKind.rk_float => { return Stage1LirWidth.lw_float }
        _ => { return Stage1LirWidth.lw_i64 }
    }
    return Stage1LirWidth.lw_i64
}

function stage1_mir_lower_arith_width(kind: Stage1LirRegKind) -> Stage1LirWidth {
    when kind is {
        Stage1LirRegKind.rk_float => { return Stage1LirWidth.lw_float }
        _ => { return Stage1LirWidth.lw_i64 }
    }
    return Stage1LirWidth.lw_i64
}

function stage1_mir_lower_value_kinds(func: Stage1MirFunc) -> [Stage1LirRegKind] {
    let mutable kinds: [Stage1LirRegKind] = []
    let mutable i = 0
    while i < func.mf_values.length() {
        let value = func.mf_values[i]
        if value.mv_id != i then {
            stage1_mir_lower_fail(Stage1MirLowerErrorKind.ml_invalid_mir,
                "function `" + func.mf_name + "` has non-dense value id " + string(value.mv_id))
        }
        kinds.push(stage1_mir_lower_kind(value.mv_kind,
            "value v" + string(value.mv_id) + " in function `" + func.mf_name + "`"))
        i += 1
    }
    return kinds
}

function stage1_mir_lower_instr(func: Stage1MirFunc, kinds: [Stage1LirRegKind], block: Stage1MirBlock, instr: Stage1MirInstr) -> Stage1LirInstr {
    let context = "function `" + func.mf_name + "` block L" + string(block.mb_label)
    when instr is {
        Stage1MirInstr.mi_const_int(dst: dst, value: value) => {
            if stage1_lir.reg_kind_equal(kinds[dst], Stage1LirRegKind.rk_char) then {
                return Stage1LirInstr.li_const_char(dst: dst, value: value)
            }
            return Stage1LirInstr.li_const_i64(dst: dst, value: value)
        }
        Stage1MirInstr.mi_const_bool(dst: dst, value: value) => {
            return Stage1LirInstr.li_const_bool(dst: dst, value: value)
        }
        Stage1MirInstr.mi_const_float_bits(dst: dst, bits: bits) => {
            return Stage1LirInstr.li_const_float_bits(dst: dst, bits: bits)
        }
        Stage1MirInstr.mi_copy(dst: dst, src: src) => {
            let kind = kinds[dst]
            let src_kind = kinds[src]
            if not stage1_lir.reg_kind_equal(kind, src_kind) then {
                stage1_mir_lower_fail(Stage1MirLowerErrorKind.ml_invalid_mir,
                    context + ": copy between different kinds")
            }
            return Stage1LirInstr.li_mov(dst: dst, src: src, kind: kind)
        }
        Stage1MirInstr.mi_unary(dst: dst, op: op, src: src) => {
            when op is {
                Stage1MirUnaryOp.mu_not => {
                    return Stage1LirInstr.li_unary(dst: dst, op: Stage1LirUnaryOp.lu_not,
                        width: Stage1LirWidth.lw_bool, src: src)
                }
                Stage1MirUnaryOp.mu_neg => {
                    return Stage1LirInstr.li_unary(dst: dst, op: Stage1LirUnaryOp.lu_neg,
                        width: stage1_mir_lower_arith_width(kinds[src]), src: src)
                }
                Stage1MirUnaryOp.mu_pos => {
                    return Stage1LirInstr.li_mov(dst: dst, src: src, kind: kinds[dst])
                }
                Stage1MirUnaryOp.mu_bitnot => {
                    return Stage1LirInstr.li_unary(dst: dst, op: Stage1LirUnaryOp.lu_bitnot,
                        width: Stage1LirWidth.lw_i64, src: src)
                }
            }
        }
        Stage1MirInstr.mi_binary(dst: dst, op: op, left: left, right: right) => {
            let arith_width = stage1_mir_lower_arith_width(kinds[left])
            when op is {
                Stage1MirBinaryOp.mb_add => {
                    return Stage1LirInstr.li_binary(dst: dst, op: Stage1LirAluOp.la_add,
                        width: arith_width, left: left, right: right)
                }
                Stage1MirBinaryOp.mb_sub => {
                    return Stage1LirInstr.li_binary(dst: dst, op: Stage1LirAluOp.la_sub,
                        width: arith_width, left: left, right: right)
                }
                Stage1MirBinaryOp.mb_mul => {
                    return Stage1LirInstr.li_binary(dst: dst, op: Stage1LirAluOp.la_mul,
                        width: arith_width, left: left, right: right)
                }
                Stage1MirBinaryOp.mb_div => {
                    return Stage1LirInstr.li_binary(dst: dst, op: Stage1LirAluOp.la_div,
                        width: arith_width, left: left, right: right)
                }
                Stage1MirBinaryOp.mb_rem => {
                    return Stage1LirInstr.li_binary(dst: dst, op: Stage1LirAluOp.la_rem,
                        width: Stage1LirWidth.lw_i64, left: left, right: right)
                }
                Stage1MirBinaryOp.mb_eq => {
                    return Stage1LirInstr.li_cmp(dst: dst, op: Stage1LirCmpOp.lc_eq,
                        width: stage1_mir_lower_cmp_width(kinds[left]), left: left, right: right)
                }
                Stage1MirBinaryOp.mb_ne => {
                    return Stage1LirInstr.li_cmp(dst: dst, op: Stage1LirCmpOp.lc_ne,
                        width: stage1_mir_lower_cmp_width(kinds[left]), left: left, right: right)
                }
                Stage1MirBinaryOp.mb_lt => {
                    return Stage1LirInstr.li_cmp(dst: dst, op: Stage1LirCmpOp.lc_lt,
                        width: stage1_mir_lower_cmp_width(kinds[left]), left: left, right: right)
                }
                Stage1MirBinaryOp.mb_le => {
                    return Stage1LirInstr.li_cmp(dst: dst, op: Stage1LirCmpOp.lc_le,
                        width: stage1_mir_lower_cmp_width(kinds[left]), left: left, right: right)
                }
                Stage1MirBinaryOp.mb_gt => {
                    return Stage1LirInstr.li_cmp(dst: dst, op: Stage1LirCmpOp.lc_gt,
                        width: stage1_mir_lower_cmp_width(kinds[left]), left: left, right: right)
                }
                Stage1MirBinaryOp.mb_ge => {
                    return Stage1LirInstr.li_cmp(dst: dst, op: Stage1LirCmpOp.lc_ge,
                        width: stage1_mir_lower_cmp_width(kinds[left]), left: left, right: right)
                }
                Stage1MirBinaryOp.mb_bitand => {
                    return Stage1LirInstr.li_binary(dst: dst, op: Stage1LirAluOp.la_and,
                        width: Stage1LirWidth.lw_i64, left: left, right: right)
                }
                Stage1MirBinaryOp.mb_bitor => {
                    return Stage1LirInstr.li_binary(dst: dst, op: Stage1LirAluOp.la_or,
                        width: Stage1LirWidth.lw_i64, left: left, right: right)
                }
                Stage1MirBinaryOp.mb_bitxor => {
                    return Stage1LirInstr.li_binary(dst: dst, op: Stage1LirAluOp.la_xor,
                        width: Stage1LirWidth.lw_i64, left: left, right: right)
                }
                Stage1MirBinaryOp.mb_shl => {
                    return Stage1LirInstr.li_binary(dst: dst, op: Stage1LirAluOp.la_shl,
                        width: Stage1LirWidth.lw_i64, left: left, right: right)
                }
                Stage1MirBinaryOp.mb_shr => {
                    return Stage1LirInstr.li_binary(dst: dst, op: Stage1LirAluOp.la_shr,
                        width: Stage1LirWidth.lw_i64, left: left, right: right)
                }
                Stage1MirBinaryOp.mb_bool_and => {
                    return Stage1LirInstr.li_binary(dst: dst, op: Stage1LirAluOp.la_and,
                        width: Stage1LirWidth.lw_bool, left: left, right: right)
                }
                Stage1MirBinaryOp.mb_bool_or => {
                    return Stage1LirInstr.li_binary(dst: dst, op: Stage1LirAluOp.la_or,
                        width: Stage1LirWidth.lw_bool, left: left, right: right)
                }
            }
        }
        Stage1MirInstr.mi_convert(dst: dst, src: src, op: op) => {
            when op is {
                Stage1MirConvertOp.mc_int_to_float => {
                    return Stage1LirInstr.li_convert(dst: dst, src: src,
                        op: Stage1LirConvertOp.lv_int_to_float)
                }
                Stage1MirConvertOp.mc_float_to_int => {
                    return Stage1LirInstr.li_convert(dst: dst, src: src,
                        op: Stage1LirConvertOp.lv_float_to_int)
                }
            }
        }
        Stage1MirInstr.mi_call(dst: dst, callee: callee, args: args) => {
            return Stage1LirInstr.li_call(dst: dst,
                target: Stage1LirCallTarget.lcall_internal(name: callee), args: args)
        }
    }
    stage1_mir_lower_fail(Stage1MirLowerErrorKind.ml_unsupported, context + ": unreachable instruction")
    return Stage1LirInstr.li_const_i64(dst: 0, value: 0)
}

function stage1_mir_lower_term(func: Stage1MirFunc, kinds: [Stage1LirRegKind], block: Stage1MirBlock, term: Stage1MirTerminator) -> Stage1LirTerm {
    when term is {
        Stage1MirTerminator.mt_jump(target: target) => {
            return Stage1LirTerm.lt_jump(label: target)
        }
        Stage1MirTerminator.mt_jump_if_true(cond: cond, target: target, fallthrough: fallthrough) => {
            return Stage1LirTerm.lt_branch(cond: cond, true_label: target, false_label: fallthrough)
        }
        Stage1MirTerminator.mt_jump_if_false(cond: cond, target: target, fallthrough: fallthrough) => {
            return Stage1LirTerm.lt_branch(cond: cond, true_label: fallthrough, false_label: target)
        }
        Stage1MirTerminator.mt_return(value: value) => {
            return Stage1LirTerm.lt_return(value: value)
        }
        Stage1MirTerminator.mt_trap(message: message) => {
            stage1_mir_lower_fail(Stage1MirLowerErrorKind.ml_unsupported,
                "function `" + func.mf_name + "` block L" + string(block.mb_label)
                + ": trap terminator is not representable in LIR yet (" + message + ")")
        }
    }
    return Stage1LirTerm.lt_return(value: Option.none)
}

function stage1_mir_lower_find_block(func: Stage1MirFunc, label: integer) -> integer {
    let mutable i = 0
    while i < func.mf_blocks.length() {
        if func.mf_blocks[i].mb_label == label then {
            return i
        }
        i += 1
    }
    return -1
}

// Marks blocks reachable from the entry block (block 0).  Unreachable blocks
// (for example the dead `rethrow` block after an ignored throw check) are
// omitted from LIR; reachable traps are still rejected by lower_term.
function stage1_mir_lower_reachable(func: Stage1MirFunc) -> [boolean] {
    let mutable reachable: [boolean] = []
    let mutable i = 0
    while i < func.mf_blocks.length() {
        reachable.push(false)
        i += 1
    }
    if func.mf_blocks.length() == 0 then {
        return reachable
    }
    reachable[0] = true
    let mutable stack: [integer] = [0]
    while stack.length() > 0 {
        let bi = stack[stack.length() - 1]
        stack.pop()
        when func.mf_blocks[bi].mb_term is {
            Option.some(value: term) => {
                let mutable labels: [integer] = []
                when term is {
                    Stage1MirTerminator.mt_jump(target: target) => {
                        labels.push(target)
                    }
                    Stage1MirTerminator.mt_jump_if_true(cond: _cond, target: target, fallthrough: fallthrough) => {
                        labels.push(target)
                        labels.push(fallthrough)
                    }
                    Stage1MirTerminator.mt_jump_if_false(cond: _cond, target: target, fallthrough: fallthrough) => {
                        labels.push(target)
                        labels.push(fallthrough)
                    }
                    Stage1MirTerminator.mt_return(value: _value) => { }
                    Stage1MirTerminator.mt_trap(message: _message) => { }
                }
                let mutable li = 0
                while li < labels.length() {
                    let idx = stage1_mir_lower_find_block(func, labels[li])
                    if idx >= 0 and not reachable[idx] then {
                        reachable[idx] = true
                        stack.push(idx)
                    }
                    li += 1
                }
            }
            Option.none => { }
        }
    }
    return reachable
}

function stage1_mir_lower_func(func: Stage1MirFunc) -> Stage1LirFunc {
    let kinds = stage1_mir_lower_value_kinds(func)
    let mutable params: [integer] = []
    let mutable pi = 0
    while pi < func.mf_params.length() {
        params.push(func.mf_params[pi].mp_value)
        pi += 1
    }
    when func.mf_ret_kind is {
        Stage1MirKind.mk_int => { }
        Stage1MirKind.mk_bool => { }
        Stage1MirKind.mk_float => { }
        Stage1MirKind.mk_char => { }
        Stage1MirKind.mk_unit => { }
        _ => {
            stage1_mir_lower_fail(Stage1MirLowerErrorKind.ml_unsupported,
                "function `" + func.mf_name + "` has non-scalar return kind "
                + stage1_mir.kind_text(func.mf_ret_kind))
        }
    }
    let reachable = stage1_mir_lower_reachable(func)
    let mutable blocks: [Stage1LirBlock] = []
    let mutable bi = 0
    while bi < func.mf_blocks.length() {
        if reachable[bi] then {
            let block = func.mf_blocks[bi]
            let mutable instrs: [Stage1LirInstr] = []
            let mutable ii = 0
            while ii < block.mb_instrs.length() {
                instrs.push(stage1_mir_lower_instr(func, kinds, block, block.mb_instrs[ii]))
                ii += 1
            }
            let mutable term_opt: Option<Stage1LirTerm> = Option.none
            when block.mb_term is {
                Option.some(value: term) => {
                    term_opt = Option.some(value: stage1_mir_lower_term(func, kinds, block, term))
                }
                Option.none => {
                    stage1_mir_lower_fail(Stage1MirLowerErrorKind.ml_invalid_mir,
                        "function `" + func.mf_name + "` block L" + string(block.mb_label) + " has no terminator")
                }
            }
            blocks.push(Stage1LirBlock(
                block_label: block.mb_label,
                block_instrs: instrs,
                block_terminator: term_opt))
        }
        bi += 1
    }
    let empty_gc: [integer] = []
    return Stage1LirFunc(
        lir_name: func.mf_name,
        lir_params: params,
        lir_vreg_count: func.mf_values.length(),
        lir_vreg_kinds: kinds,
        lir_frame_slots: 0,
        lir_gc_root_slots: empty_gc,
        lir_body: blocks)
}

function stage1_mir_lower_to_lir(program: Stage1MirProgram) -> Result<Stage1LirProgram, Stage1MirLowerError> {
    when stage1_mir.verify_program(program) is {
        Result.error(problem: e) => {
            return Result.error(problem: Stage1MirLowerError(
                kind: Stage1MirLowerErrorKind.ml_invalid_mir,
                message: stage1_mir.error_text(e)))
        }
        Result.ok(value: _) => { }
    }
    try {
        let mutable functions: [Stage1LirFunc] = []
        let mutable i = 0
        while i < program.mir_functions.length() {
            functions.push(stage1_mir_lower_func(program.mir_functions[i]))
            i += 1
        }
        let lowered = Stage1LirProgram(lir_functions: functions, lir_main: program.mir_main)
        when stage1_lir.verify_program(lowered) is {
            Result.error(problem: e) => {
                return Result.error(problem: Stage1MirLowerError(
                    kind: Stage1MirLowerErrorKind.ml_invalid_lir,
                    message: e.message))
            }
            Result.ok(value: _) => { }
        }
        return Result.ok(value: lowered)
    } catch e: Stage1MirLowerError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1MirLowerError(
        kind: Stage1MirLowerErrorKind.ml_unsupported,
        message: "unreachable"))
}
