// X stage1 self-hosting compiler: standalone scalar SSA layer over MIR
// (module stage1_mir_ssa)
//
// Pipeline position: HIR -> MIR -> [SSA over MIR] -> LIR -> XIR -> backend.
// MIR itself remains slot-style.  This module constructs, verifies, dumps and
// evaluates SSA; optimization lives in `stage1_mir_ssa_opt` and out-of-SSA
// lowering back to MIR lives in `stage1_mir_ssa_lower`.  The release path of
// `stage1_pipeline` runs from_mir -> stage1_mir_ssa_opt -> stage1_mir_ssa_lower
// for scalar programs within this module's supported subset.
//
// Model:
//   The input is a verified `Stage1MirProgram` (typed virtual-slot CFG from
//   stage1_mir).  Each scalar MIR slot may be redefined multiple times along
//   paths/loops.  This module constructs classic Cytron-style SSA for the
//   reachable scalar CFG:
//     - the input MIR is validated with `stage1_mir.verify_program` first;
//     - unreachable MIR blocks are dropped (never translated);
//     - a synthetic preheader block is inserted at SSA block index 0 with a
//       fresh label (`max_block_label + 1`) and an unconditional jump to the
//       original entry block.  Function parameters are SSA values defined in
//       the preheader.  This makes loops that branch back to the original
//       entry block expressible with ordinary phi nodes;
//     - dominators are computed over the reachable CFG (with the preheader),
//       dominance frontiers from the dominator sets, and phi nodes are placed
//       on the iterated dominance frontier of each slot's definition blocks;
//       placement is pruned by backward liveness (`live_in`), so a slot that
//       is assigned in a loop header before any use does not get a dead phi
//       with an undefined incoming value;
//     - variable renaming walks the dominator tree from the preheader,
//       maintaining per-slot SSA version stacks, rewriting operands to SSA
//       values, allocating a fresh SSA value for every MIR destination, and
//       filling phi incoming edges for each CFG edge;
//     - the produced SSA program is verified before it is returned.
//
// SSA types:
//   `Stage1MirSsaProgram` owns deterministic function records
//   (`Stage1MirSsaFunc`).  Each function has a dense SSA value table
//   (`Stage1MirSsaValue`: unique id, scalar kind, originating MIR slot),
//   parameters (`Stage1MirSsaParam` mapping names to SSA value ids), and
//   blocks (`Stage1MirSsaBlock`) containing phi nodes (`Stage1MirSsaPhi`, each
//   incoming entry is `(predecessor block label, SSA value id)`), SSA
//   instructions (`Stage1MirSsaInstr`) and a terminator
//   (`Stage1MirSsaTerm`).  Scalar kinds are int, bool, char and float bits;
//   unit/unknown value kinds are rejected with the typed
//   `ssa_unsupported_kind` error.  Unit return kinds are allowed (no value).
//   Each SSA value is defined exactly once (parameter, phi, or instruction
//   destination); instructions with no destination (`call` returning unit)
//   define nothing.
//
// Public API (module-qualified calls use the `stage1_mir_ssa.` prefix):
//   stage1_mir_ssa_from_mir(program: Stage1MirProgram)
//       -> Result<Stage1MirSsaProgram, Stage1MirSsaError>
//   stage1_mir_ssa_verify_program(prog: Stage1MirSsaProgram)
//       -> Result<unit, Stage1MirSsaError>
//   stage1_mir_ssa_verify_function(prog, func)
//       -> Result<unit, Stage1MirSsaError>
//   stage1_mir_ssa_dump_function(func) -> string
//   stage1_mir_ssa_dump_program(prog) -> string
//   stage1_mir_ssa_error_text(err) -> string
//   stage1_mir_ssa_eval(prog, name, args, max_steps = 1000000)
//       -> Result<integer, Stage1MirSsaError>
//   stage1_mir_ssa_eval_mir(prog, name, args, max_steps = 1000000)
//       -> Result<integer, Stage1MirSsaError>
//
// Verifier checks:
//   - unique function names; dense unique SSA value ids; supported scalar
//     kinds; at least one block; unique block labels; terminators present;
//     jump/branch targets exist;
//   - every declared SSA value has exactly one definition (parameter, phi, or
//     instruction destination);
//   - instruction/terminator/phi kinds match the MIR operator rules, and
//     internal calls match the callee SSA signature (arity, argument kinds,
//     result presence/kind);
//   - entry block (index 0) has no predecessors and no phi nodes; every block
//     is reachable from the entry; each phi has exactly one incoming entry per
//     distinct CFG predecessor label (no duplicates, unknowns or omissions);
//   - dominance: every instruction/terminator use is dominated by its
//     definition (or appears later in the same block); every phi incoming
//     value is defined by a block dominating the incoming predecessor edge;
//   - dominator tree validation: the computed dominance matrix must be
//     reflexive, entry-dominated, antisymmetric and transitive, satisfy the
//     CFG fixed-point equation dom[b][a] == (a == b or every predecessor p
//     of b dominates a), and agree exactly with the ancestor-or-self closure
//     of the unique immediate-dominator tree rooted at the entry block
//     (`verify_dom_tree`, called from `verify_func_body`);
//   - phi validation: every phi destination has a scalar value kind and a
//     non-empty incoming list, one entry per distinct CFG predecessor (no
//     duplicates, unknowns or omissions), matching incoming kinds, and every
//     incoming value is defined and dominates the predecessor edge.
//
// Evaluators (test/equivalence helpers):
//   The module contains two small deterministic interpreters:
//     - `stage1_mir_ssa_eval_mir` evaluates a verified slot-style MIR program;
//     - `stage1_mir_ssa_eval` evaluates the SSA program produced from it.
//   They share checked int64 arithmetic/trap semantics and support int, bool
//   (0/1), char (code point bits) and float (IEEE-754 binary64 bit patterns)
//   scalar values, internal calls, branches, loops, traps, phi nodes and a
//   step budget.  Unit/unknown value kinds are rejected by the evaluator with
//   typed errors.  Results are returned as integer bits; float results are
//   raw 64-bit IEEE-754 patterns and unit returns yield 0.  Integer arithmetic
//   follows the checked int64 assumptions of stage1_mir_opt (overflow,
//   division/remainder by zero, INT64_MIN / -1, unary neg overflow and shift
//   counts outside 0..63 trap); right shift uses X `>>` semantics.  Float
//   values use IEEE-754 double semantics: `const_float_bits` preserves the
//   exact bit pattern (including -0.0 and NaN payloads), unary +/- and binary
//   + - * / follow IEEE-754 (division by zero yields inf/NaN without trapping;
//   float unary neg flips the sign bit), comparisons are ordered (NaN is false
//   for ==, <, <=, >, >= and true for !=), int->float rounds to nearest-even,
//   and float->int truncates toward zero after the MIR guard -2^63 <= d < 2^63
//   (NaN/out-of-range values trap with `ssa_eval_trap`).  Float arithmetic
//   results that are NaN use X's canonical quiet NaN bit pattern.
//
// Limitations (prototype scope):
//   - This module only constructs, verifies, dumps and evaluates SSA; SSA
//     optimization lives in stage1_mir_ssa_opt and out-of-SSA lowering back to
//     slot-style MIR lives in stage1_mir_ssa_lower.
//   - Phi placement over distinct predecessor labels: a conditional terminator
//     whose target equals its fallthrough contributes one predecessor edge and
//     one phi incoming entry.
//   - Unreachable MIR blocks are dropped rather than translated.  The SSA
//     verifier rejects unreachable SSA blocks (a canonical SSA function has a
//     single entry, block index 0, that dominates all blocks).
//   - Phi nodes are minimal for liveness-pruned SSA, not necessarily minimal
//     for the operations (no algebraic pruning), and no copy/phi coalescing.
//   - Float values are fully supported by construction, verification and the
//     evaluator (see Evaluators above); NaN results produced by arithmetic or
//     conversions use X's canonical quiet NaN, while const_float_bits
//     preserves exact NaN payload bits when copied/returned unchanged.
//   - Call graph recursion is supported by construction/verification; the
//     evaluator has a call-depth and step limit.

module stage1_mir_ssa

import stage1_mir
import stage1_xir

// ---------------------------------------------------------------- types

choice Stage1MirSsaInstr {
    si_const_int(dst: integer, value: integer),
    si_const_bool(dst: integer, value: boolean),
    si_const_float_bits(dst: integer, bits: integer),
    si_copy(dst: integer, src: integer),
    si_unary(dst: integer, op: Stage1MirUnaryOp, src: integer),
    si_binary(dst: integer, op: Stage1MirBinaryOp, left: integer, right: integer),
    si_convert(dst: integer, src: integer, op: Stage1MirConvertOp),
    si_call(dst: Option<integer>, callee: string, args: [integer]),
}

choice Stage1MirSsaTerm {
    st_jump(target: integer),
    st_jump_if_true(cond: integer, target: integer, fallthrough: integer),
    st_jump_if_false(cond: integer, target: integer, fallthrough: integer),
    st_return(value: Option<integer>),
    st_trap(message: string),
}

record Stage1MirSsaPhiArg {
    spa_pred: integer,
    spa_value: integer,
}

record Stage1MirSsaPhi {
    sp_dst: integer,
    sp_incoming: [Stage1MirSsaPhiArg],
}

record Stage1MirSsaValue {
    sv_id: integer,
    sv_kind: Stage1MirKind,
    sv_slot: integer,
}

record Stage1MirSsaParam {
    ssp_value: integer,
    ssp_name: string,
}

record Stage1MirSsaBlock {
    sb_label: integer,
    sb_phis: [Stage1MirSsaPhi],
    sb_instrs: [Stage1MirSsaInstr],
    sb_term: Option<Stage1MirSsaTerm>,
}

record Stage1MirSsaFunc {
    sf_name: string,
    sf_params: [Stage1MirSsaParam],
    sf_values: [Stage1MirSsaValue],
    sf_blocks: [Stage1MirSsaBlock],
    sf_ret_kind: Stage1MirKind,
}

record Stage1MirSsaProgram {
    ssa_functions: [Stage1MirSsaFunc],
    ssa_main: string,
}

choice Stage1MirSsaError {
    ssa_invalid_mir(message: string),
    ssa_unsupported_kind(func: string, slot: integer, kind: Stage1MirKind),
    ssa_duplicate_function(name: string),
    ssa_duplicate_block(func: string, label: integer),
    ssa_no_blocks(func: string),
    ssa_unreachable_block(func: string, label: integer),
    ssa_entry_has_predecessor(func: string, block: integer),
    ssa_missing_terminator(func: string, block: integer),
    ssa_undefined_target(func: string, block: integer, target: integer),
    ssa_duplicate_value(func: string, value: integer),
    ssa_invalid_value(func: string, value: integer),
    ssa_multiple_def(func: string, value: integer),
    ssa_missing_def(func: string, value: integer),
    ssa_undefined_use(func: string, block: integer, value: integer),
    ssa_use_not_dominated(func: string, block: integer, value: integer),
    ssa_phi_in_entry(func: string, block: integer),
    ssa_phi_duplicate_pred(func: string, block: integer, pred: integer),
    ssa_phi_unknown_pred(func: string, block: integer, pred: integer),
    ssa_phi_missing_pred(func: string, block: integer, pred: integer),
    ssa_phi_use_not_dominated(func: string, block: integer, pred: integer, value: integer),
    ssa_invalid_param(func: string, value: integer),
    ssa_kind_mismatch(func: string, block: integer, what: string, expected: string, actual: string),
    ssa_return_kind_mismatch(func: string, block: integer, expected: string, actual: string),
    ssa_callee_not_found(func: string, block: integer, callee: string),
    ssa_callee_invalid(func: string, block: integer, callee: string),
    ssa_call_arity_mismatch(func: string, block: integer, callee: string, expected: integer, actual: integer),
    ssa_construction_failed(func: string, message: string),
    ssa_lower_failed(func: string, message: string),
    ssa_eval_unknown_function(name: string),
    ssa_eval_arity(func: string, callee: string, expected: integer, actual: integer),
    ssa_eval_failure(func: string, message: string),
    ssa_eval_trap(func: string, message: string),
    ssa_eval_limit(func: string),
    ssa_eval_unsupported(func: string, message: string),
}

// Internal analysis records.
record Stage1MirSsaLiveness {
    lv_up: [[boolean]],
    lv_defs: [[boolean]],
    lv_live_in: [[boolean]],
}

record Stage1MirSsaRenameState {
    rs_func: string,
    rs_nslots: integer,
    rs_slot_kinds: [Stage1MirKind],
    rs_block_labels: [integer],
    rs_mir_instrs: [[Stage1MirInstr]],
    rs_mir_terms: [Option<Stage1MirTerminator>],
    rs_succ_labels: [[integer]],
    rs_block_phi_indices: [[integer]],
    rs_phi_slots: [integer],
    rs_phi_dsts: [integer],
    rs_phi_preds: [[integer]],
    rs_phi_in_values: [[integer]],
    rs_dom_children: [[integer]],
    rs_stacks: [[integer]],
    rs_undo: [integer],
    rs_values: [Stage1MirSsaValue],
    rs_out_instrs: [[Stage1MirSsaInstr]],
    rs_out_terms: [Option<Stage1MirSsaTerm>],
}

record Stage1MirSsaEvalState {
    es_steps: integer,
    es_limit: integer,
    es_depth: integer,
}

function stage1_mir_ssa_error_text(err: Stage1MirSsaError) -> string {
    when err is {
        Stage1MirSsaError.ssa_invalid_mir(message: message) => {
            return "invalid MIR input: " + message
        }
        Stage1MirSsaError.ssa_unsupported_kind(func: f, slot: slot, kind: kind) => {
            if slot < 0 then {
                return ("function `" + f + "` has unsupported kind " + stage1_mir.kind_text(kind) + " for SSA (only int, bool, char, float values and unit returns are supported)")
            }
            return ("function `" + f + "` slot v" + string(slot) + " has unsupported kind " + stage1_mir.kind_text(kind) + " for SSA (only int, bool, char, float are supported)")
        }
        Stage1MirSsaError.ssa_duplicate_function(name: name) => {
            return "duplicate function `" + name + "`"
        }
        Stage1MirSsaError.ssa_duplicate_block(func: f, label: label) => {
            return "function `" + f + "` has duplicate block label " + string(label)
        }
        Stage1MirSsaError.ssa_no_blocks(func: f) => {
            return "function `" + f + "` has no basic blocks"
        }
        Stage1MirSsaError.ssa_unreachable_block(func: f, label: label) => {
            return "function `" + f + "` block L" + string(label) + " is unreachable from the entry block"
        }
        Stage1MirSsaError.ssa_entry_has_predecessor(func: f, block: label) => {
            return "function `" + f + "` entry block L" + string(label) + " must not have predecessors"
        }
        Stage1MirSsaError.ssa_missing_terminator(func: f, block: label) => {
            return "function `" + f + "` block L" + string(label) + " has no terminator"
        }
        Stage1MirSsaError.ssa_undefined_target(func: f, block: label, target: target) => {
            return "function `" + f + "` block L" + string(label) + " jumps to undefined block label " + string(target)
        }
        Stage1MirSsaError.ssa_duplicate_value(func: f, value: value) => {
            return "function `" + f + "` has duplicate SSA value id " + string(value)
        }
        Stage1MirSsaError.ssa_invalid_value(func: f, value: value) => {
            return "function `" + f + "` SSA value id " + string(value) + " is out of range"
        }
        Stage1MirSsaError.ssa_multiple_def(func: f, value: value) => {
            return "function `" + f + "` SSA value v" + string(value) + " is defined more than once"
        }
        Stage1MirSsaError.ssa_missing_def(func: f, value: value) => {
            return "function `" + f + "` SSA value v" + string(value) + " has no definition"
        }
        Stage1MirSsaError.ssa_undefined_use(func: f, block: label, value: value) => {
            return "function `" + f + "` block L" + string(label) + " uses undefined SSA value v" + string(value)
        }
        Stage1MirSsaError.ssa_use_not_dominated(func: f, block: label, value: value) => {
            return ("function `" + f + "` block L" + string(label) + " uses SSA value v" + string(value) + " that does not dominate the use")
        }
        Stage1MirSsaError.ssa_phi_in_entry(func: f, block: label) => {
            return "function `" + f + "` entry block L" + string(label) + " must not contain phi nodes"
        }
        Stage1MirSsaError.ssa_phi_duplicate_pred(func: f, block: label, pred: pred) => {
            return ("function `" + f + "` block L" + string(label) + " phi lists predecessor L" + string(pred) + " more than once")
        }
        Stage1MirSsaError.ssa_phi_unknown_pred(func: f, block: label, pred: pred) => {
            return ("function `" + f + "` block L" + string(label) + " phi references non-predecessor L" + string(pred))
        }
        Stage1MirSsaError.ssa_phi_missing_pred(func: f, block: label, pred: pred) => {
            return ("function `" + f + "` block L" + string(label) + " phi is missing an incoming value from predecessor L" + string(pred))
        }
        Stage1MirSsaError.ssa_phi_use_not_dominated(func: f, block: label, pred: pred, value: value) => {
            return ("function `" + f + "` block L" + string(label) + " phi incoming from L" + string(pred) + " uses SSA value v" + string(value) + " that is not defined on that edge")
        }
        Stage1MirSsaError.ssa_invalid_param(func: f, value: value) => {
            return "function `" + f + "` parameter references out-of-range SSA value v" + string(value)
        }
        Stage1MirSsaError.ssa_kind_mismatch(func: f, block: label, what: what, expected: expected, actual: actual) => {
            return ("function `" + f + "` block L" + string(label) + ": " + what + ": expected " + expected + ", got " + actual)
        }
        Stage1MirSsaError.ssa_return_kind_mismatch(func: f, block: label, expected: expected, actual: actual) => {
            return ("function `" + f + "` block L" + string(label) + ": return kind mismatch: expected " + expected + ", got " + actual)
        }
        Stage1MirSsaError.ssa_callee_not_found(func: f, block: label, callee: callee) => {
            return ("function `" + f + "` block L" + string(label) + ": call to unknown internal function `" + callee + "`")
        }
        Stage1MirSsaError.ssa_callee_invalid(func: f, block: label, callee: callee) => {
            return ("function `" + f + "` block L" + string(label) + ": callee `" + callee + "` has invalid SSA value metadata")
        }
        Stage1MirSsaError.ssa_call_arity_mismatch(func: f, block: label, callee: callee, expected: expected, actual: actual) => {
            return ("function `" + f + "` block L" + string(label) + ": call to `" + callee + "` expects " + string(expected) + " arguments, got " + string(actual))
        }
        Stage1MirSsaError.ssa_construction_failed(func: f, message: message) => {
            return "function `" + f + "` SSA construction failed: " + message
        }
        Stage1MirSsaError.ssa_lower_failed(func: f, message: message) => {
            if f.length() == 0 then {
                return "SSA lowering failed: " + message
            }
            return "function `" + f + "` SSA lowering failed: " + message
        }
        Stage1MirSsaError.ssa_eval_unknown_function(name: name) => {
            return "evaluation failed: unknown function `" + name + "`"
        }
        Stage1MirSsaError.ssa_eval_arity(func: f, callee: callee, expected: expected, actual: actual) => {
            return ("function `" + f + "` evaluation call to `" + callee + "` expects " + string(expected) + " arguments, got " + string(actual))
        }
        Stage1MirSsaError.ssa_eval_failure(func: f, message: message) => {
            return "function `" + f + "` evaluation failed: " + message
        }
        Stage1MirSsaError.ssa_eval_trap(func: f, message: message) => {
            return "function `" + f + "` trapped during evaluation: " + message
        }
        Stage1MirSsaError.ssa_eval_limit(func: f) => {
            return "function `" + f + "` evaluation exceeded the step limit"
        }
        Stage1MirSsaError.ssa_eval_unsupported(func: f, message: message) => {
            return "function `" + f + "` evaluation unsupported: " + message
        }
    }
    return "unknown MIR SSA error"
}

// ---------------------------------------------------------------- basic helpers

function stage1_mir_ssa_int_list(count: integer, initial: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < count {
        out.push(initial)
        i += 1
    }
    return out
}

function stage1_mir_ssa_bool_list(count: integer, initial: boolean) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < count {
        out.push(initial)
        i += 1
    }
    return out
}

function stage1_mir_ssa_copy_bools(items: [boolean]) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function stage1_mir_ssa_copy_ints(items: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function stage1_mir_ssa_sorted_ints(items: [integer]) -> [integer] {
    let mutable out = stage1_mir_ssa_copy_ints(items)
    let n = out.length()
    let mutable i = 1
    while i < n {
        let key = out[i]
        let mutable mut_j = i - 1
        while mut_j >= 0 and out[mut_j] > key {
            out[mut_j + 1] = out[mut_j]
            mut_j -= 1
        }
        out[mut_j + 1] = key
        i += 1
    }
    return out
}

function stage1_mir_ssa_list_contains_ints(items: [integer], value: integer) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_mir_ssa_find_mir_block(func: Stage1MirFunc, label: integer) -> integer {
    let mutable i = 0
    while i < func.mf_blocks.length() {
        if func.mf_blocks[i].mb_label == label then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_mir_ssa_find_label_index(labels: [integer], label: integer) -> integer {
    let mutable i = 0
    while i < labels.length() {
        if labels[i] == label then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_mir_ssa_find_block_index(func: Stage1MirSsaFunc, label: integer) -> integer {
    let mutable i = 0
    while i < func.sf_blocks.length() {
        if func.sf_blocks[i].sb_label == label then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_mir_ssa_find_func(prog: Stage1MirSsaProgram, name: string) -> Option<Stage1MirSsaFunc> {
    let mutable i = 0
    while i < prog.ssa_functions.length() {
        if prog.ssa_functions[i].sf_name == name then {
            return Option.some(value: prog.ssa_functions[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_mir_ssa_value_kind_by_id(func: Stage1MirSsaFunc, value_id: integer) -> Option<Stage1MirKind> {
    let mutable found = false
    let mutable mut_kind = Stage1MirKind.mk_unknown
    let mutable i = 0
    while i < func.sf_values.length() {
        if func.sf_values[i].sv_id == value_id then {
            if found then {
                return Option.none
            }
            found = true
            mut_kind = func.sf_values[i].sv_kind
        }
        i += 1
    }
    if found then {
        return Option.some(value: mut_kind)
    }
    return Option.none
}

function stage1_mir_ssa_bool_choice_text(value: boolean) -> string {
    if value then {
        return "true"
    }
    return "false"
}

// ---------------------------------------------------------------- dump

function stage1_mir_ssa_slot_list_text(items: [integer]) -> string {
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

function stage1_mir_ssa_params_text(func: Stage1MirSsaFunc) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < func.sf_params.length() {
        if i > 0 then {
            out.append(", ")
        }
        let p = func.sf_params[i]
        out.append("v")
        out.append(string(p.ssp_value))
        if p.ssp_name.length() > 0 then {
            out.append(":")
            out.append(p.ssp_name)
        }
        when stage1_mir_ssa_value_kind_by_id(func, p.ssp_value) is {
            Option.some(value: k) => {
                out.append(":")
                out.append(stage1_mir.kind_text(k))
            }
            Option.none => {
                out.append(":?")
            }
        }
        i += 1
    }
    return out.to_string()
}

function stage1_mir_ssa_values_text(func: Stage1MirSsaFunc) -> string {
    let mutable mut_out = new_string_builder()
    let mutable i = 0
    while i < func.sf_values.length() {
        if i > 0 then {
            mut_out.append(", ")
        }
        let v = func.sf_values[i]
        mut_out.append("v")
        mut_out.append(string(v.sv_id))
        mut_out.append(":")
        mut_out.append(stage1_mir.kind_text(v.sv_kind))
        i += 1
    }
    return mut_out.to_string()
}

function stage1_mir_ssa_instr_text(instr: Stage1MirSsaInstr) -> string {
    when instr is {
        Stage1MirSsaInstr.si_const_int(dst: d, value: v) => {
            return "v" + string(d) + " = const_int " + string(v)
        }
        Stage1MirSsaInstr.si_const_bool(dst: d, value: v) => {
            return "v" + string(d) + " = const_bool " + stage1_mir_ssa_bool_choice_text(v)
        }
        Stage1MirSsaInstr.si_const_float_bits(dst: d, bits: b) => {
            return "v" + string(d) + " = const_float_bits " + string(b)
        }
        Stage1MirSsaInstr.si_copy(dst: d, src: s) => {
            return "v" + string(d) + " = copy v" + string(s)
        }
        Stage1MirSsaInstr.si_unary(dst: d, op: op, src: s) => {
            return "v" + string(d) + " = unary " + stage1_mir.unary_op_text(op) + " v" + string(s)
        }
        Stage1MirSsaInstr.si_binary(dst: d, op: op, left: l, right: r) => {
            return ("v" + string(d) + " = binary " + stage1_mir.binary_op_text(op) + " v" + string(l) + ", v" + string(r))
        }
        Stage1MirSsaInstr.si_convert(dst: d, src: s, op: op) => {
            return "v" + string(d) + " = convert " + stage1_mir.convert_op_text(op) + " v" + string(s)
        }
        Stage1MirSsaInstr.si_call(dst: dst, callee: callee, args: args) => {
            let mutable mut_out = new_string_builder()
            when dst is {
                Option.some(value: d) => {
                    mut_out.append("v")
                    mut_out.append(string(d))
                    mut_out.append(" = ")
                }
                Option.none => { }
            }
            mut_out.append("call ")
            mut_out.append(callee)
            mut_out.append("(")
            mut_out.append(stage1_mir_ssa_slot_list_text(args))
            mut_out.append(")")
            return mut_out.to_string()
        }
    }
    return "?"
}

function stage1_mir_ssa_instr_text_for_func(func: Stage1MirSsaFunc, instr: Stage1MirSsaInstr) -> string {
    when instr is {
        Stage1MirSsaInstr.si_const_int(dst: d, value: v) => {
            when stage1_mir_ssa_value_kind_by_id(func, d) is {
                Option.some(value: k) => {
                    if stage1_mir.kind_is_char(k) then {
                        return "v" + string(d) + " = const_char " + string(v)
                    }
                }
                Option.none => { }
            }
            return "v" + string(d) + " = const_int " + string(v)
        }
        _ => { }
    }
    return stage1_mir_ssa_instr_text(instr)
}

function stage1_mir_ssa_phi_text(phi: Stage1MirSsaPhi) -> string {
    let mutable mut_out = new_string_builder()
    mut_out.append("v")
    mut_out.append(string(phi.sp_dst))
    mut_out.append(" = phi")
    let mutable i = 0
    while i < phi.sp_incoming.length() {
        if i == 0 then {
            mut_out.append(" ")
        } else {
            mut_out.append(", ")
        }
        let arg = phi.sp_incoming[i]
        mut_out.append("L")
        mut_out.append(string(arg.spa_pred))
        mut_out.append(": v")
        mut_out.append(string(arg.spa_value))
        i += 1
    }
    return mut_out.to_string()
}

function stage1_mir_ssa_term_text(term: Stage1MirSsaTerm) -> string {
    when term is {
        Stage1MirSsaTerm.st_jump(target: t) => {
            return "jump L" + string(t)
        }
        Stage1MirSsaTerm.st_jump_if_true(cond: c, target: t, fallthrough: f) => {
            return "jump_if_true v" + string(c) + ", L" + string(t) + ", L" + string(f)
        }
        Stage1MirSsaTerm.st_jump_if_false(cond: c, target: t, fallthrough: f) => {
            return "jump_if_false v" + string(c) + ", L" + string(t) + ", L" + string(f)
        }
        Stage1MirSsaTerm.st_return(value: value) => {
            when value is {
                Option.some(value: s) => {
                    return "return v" + string(s)
                }
                Option.none => {
                    return "return"
                }
            }
        }
        Stage1MirSsaTerm.st_trap(message: message) => {
            return "trap " + stage1_xir.string_literal_text(message)
        }
    }
    return "?"
}

function stage1_mir_ssa_dump_function(func: Stage1MirSsaFunc) -> string {
    let mutable mut_out = new_string_builder()
    mut_out.append("function ")
    mut_out.append(func.sf_name)
    mut_out.append("(params=[")
    mut_out.append(stage1_mir_ssa_params_text(func))
    mut_out.append("], ret=")
    mut_out.append(stage1_mir.kind_text(func.sf_ret_kind))
    mut_out.append(", values=[")
    mut_out.append(stage1_mir_ssa_values_text(func))
    mut_out.append("]):\n")
    let mutable mut_bi = 0
    while mut_bi < func.sf_blocks.length() {
        let blk = func.sf_blocks[mut_bi]
        mut_out.append("  block L")
        mut_out.append(string(blk.sb_label))
        mut_out.append(":\n")
        let mutable mut_pi = 0
        while mut_pi < blk.sb_phis.length() {
            mut_out.append("    ")
            mut_out.append(stage1_mir_ssa_phi_text(blk.sb_phis[mut_pi]))
            mut_out.append("\n")
            mut_pi += 1
        }
        let mutable mut_ii = 0
        while mut_ii < blk.sb_instrs.length() {
            mut_out.append("    ")
            mut_out.append(stage1_mir_ssa_instr_text_for_func(func, blk.sb_instrs[mut_ii]))
            mut_out.append("\n")
            mut_ii += 1
        }
        mut_out.append("    ")
        when blk.sb_term is {
            Option.some(value: term) => {
                mut_out.append(stage1_mir_ssa_term_text(term))
            }
            Option.none => {
                mut_out.append("unterminated")
            }
        }
        mut_out.append("\n")
        mut_bi += 1
    }
    return mut_out.to_string()
}

function stage1_mir_ssa_dump_program(prog: Stage1MirSsaProgram) -> string {
    let mutable mut_out = new_string_builder()
    mut_out.append("ssa program main=")
    mut_out.append(prog.ssa_main)
    mut_out.append(", functions=")
    mut_out.append(string(prog.ssa_functions.length()))
    mut_out.append("\n")
    let mutable i = 0
    while i < prog.ssa_functions.length() {
        mut_out.append(stage1_mir_ssa_dump_function(prog.ssa_functions[i]))
        i += 1
    }
    return mut_out.to_string()
}

// ---------------------------------------------------------------- SSA IR helpers

function stage1_mir_ssa_instr_uses(instr: Stage1MirSsaInstr) -> [integer] {
    let mutable mut_out: [integer] = []
    when instr is {
        Stage1MirSsaInstr.si_const_int(dst: _d, value: _v) => { }
        Stage1MirSsaInstr.si_const_bool(dst: _d, value: _v) => { }
        Stage1MirSsaInstr.si_const_float_bits(dst: _d, bits: _b) => { }
        Stage1MirSsaInstr.si_copy(dst: _d, src: s) => {
            mut_out.push(s)
        }
        Stage1MirSsaInstr.si_unary(dst: _d, op: _op, src: s) => {
            mut_out.push(s)
        }
        Stage1MirSsaInstr.si_binary(dst: _d, op: _op, left: l, right: r) => {
            mut_out.push(l)
            mut_out.push(r)
        }
        Stage1MirSsaInstr.si_convert(dst: _d, src: s, op: _op) => {
            mut_out.push(s)
        }
        Stage1MirSsaInstr.si_call(dst: _dst, callee: _c, args: args) => {
            let mutable i = 0
            while i < args.length() {
                mut_out.push(args[i])
                i += 1
            }
        }
    }
    return mut_out
}

function stage1_mir_ssa_instr_def(instr: Stage1MirSsaInstr) -> Option<integer> {
    when instr is {
        Stage1MirSsaInstr.si_const_int(dst: d, value: _v) => {
            return Option.some(value: d)
        }
        Stage1MirSsaInstr.si_const_bool(dst: d, value: _v) => {
            return Option.some(value: d)
        }
        Stage1MirSsaInstr.si_const_float_bits(dst: d, bits: _b) => {
            return Option.some(value: d)
        }
        Stage1MirSsaInstr.si_copy(dst: d, src: _s) => {
            return Option.some(value: d)
        }
        Stage1MirSsaInstr.si_unary(dst: d, op: _op, src: _s) => {
            return Option.some(value: d)
        }
        Stage1MirSsaInstr.si_binary(dst: d, op: _op, left: _l, right: _r) => {
            return Option.some(value: d)
        }
        Stage1MirSsaInstr.si_convert(dst: d, src: _s, op: _op) => {
            return Option.some(value: d)
        }
        Stage1MirSsaInstr.si_call(dst: dst, callee: _c, args: _a) => {
            return dst
        }
    }
    return Option.none
}

function stage1_mir_ssa_term_uses(term: Stage1MirSsaTerm) -> [integer] {
    let mutable mut_out: [integer] = []
    when term is {
        Stage1MirSsaTerm.st_jump(target: _t) => { }
        Stage1MirSsaTerm.st_jump_if_true(cond: c, target: _t, fallthrough: _f) => {
            mut_out.push(c)
        }
        Stage1MirSsaTerm.st_jump_if_false(cond: c, target: _t, fallthrough: _f) => {
            mut_out.push(c)
        }
        Stage1MirSsaTerm.st_return(value: value) => {
            when value is {
                Option.some(value: s) => {
                    mut_out.push(s)
                }
                Option.none => { }
            }
        }
        Stage1MirSsaTerm.st_trap(message: _m) => { }
    }
    return mut_out
}

function stage1_mir_ssa_term_targets(term: Stage1MirSsaTerm) -> [integer] {
    let mutable mut_out: [integer] = []
    when term is {
        Stage1MirSsaTerm.st_jump(target: t) => {
            mut_out.push(t)
        }
        Stage1MirSsaTerm.st_jump_if_true(cond: _c, target: t, fallthrough: f) => {
            mut_out.push(t)
            mut_out.push(f)
        }
        Stage1MirSsaTerm.st_jump_if_false(cond: _c, target: t, fallthrough: f) => {
            mut_out.push(t)
            mut_out.push(f)
        }
        Stage1MirSsaTerm.st_return(value: _v) => { }
        Stage1MirSsaTerm.st_trap(message: _m) => { }
    }
    return mut_out
}

// ---------------------------------------------------------------- verifier

function stage1_mir_ssa_note_def(func_name: string, value: integer, block_index: integer, pos: integer, nvals: integer, mutable defined: [boolean], mutable def_block: [integer], mutable def_pos: [integer]) {
    if value < 0 or value >= nvals then {
        throw Stage1MirSsaError.ssa_invalid_value(func: func_name, value: value)
    }
    if defined[value] then {
        throw Stage1MirSsaError.ssa_multiple_def(func: func_name, value: value)
    }
    defined[value] = true
    def_block[value] = block_index
    def_pos[value] = pos
}

function stage1_mir_ssa_check_operand_range(func_name: string, blabel: integer, value: integer, nvals: integer) -> integer {
    if value < 0 or value >= nvals then {
        throw Stage1MirSsaError.ssa_undefined_use(func: func_name, block: blabel, value: value)
    }
    return value
}

function stage1_mir_ssa_check_instr(prog: Stage1MirSsaProgram, func: Stage1MirSsaFunc, blabel: integer, bi: integer, ii: integer, instr: Stage1MirSsaInstr, kinds: [Stage1MirKind], nvals: integer, mutable defined: [boolean], mutable def_block: [integer], mutable def_pos: [integer]) {
    let fname = func.sf_name
    when instr is {
        Stage1MirSsaInstr.si_const_int(dst: d, value: _v) => {
            if d < 0 or d >= nvals then {
                throw Stage1MirSsaError.ssa_invalid_value(func: fname, value: d)
            }
            let dk = kinds[d]
            if not stage1_mir.kind_is_int(dk) and not stage1_mir.kind_is_char(dk) then {
                throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "const_int destination", expected: "int or char", actual: stage1_mir.kind_text(dk))
            }
            stage1_mir_ssa_note_def(fname, d, bi, ii, nvals, defined, def_block, def_pos)
        }
        Stage1MirSsaInstr.si_const_bool(dst: d, value: _v) => {
            if d < 0 or d >= nvals then {
                throw Stage1MirSsaError.ssa_invalid_value(func: fname, value: d)
            }
            let dk = kinds[d]
            if not stage1_mir.kind_is_bool(dk) then {
                throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "const_bool destination", expected: "bool", actual: stage1_mir.kind_text(dk))
            }
            stage1_mir_ssa_note_def(fname, d, bi, ii, nvals, defined, def_block, def_pos)
        }
        Stage1MirSsaInstr.si_const_float_bits(dst: d, bits: _b) => {
            if d < 0 or d >= nvals then {
                throw Stage1MirSsaError.ssa_invalid_value(func: fname, value: d)
            }
            let dk = kinds[d]
            if not stage1_mir.kind_is_float(dk) then {
                throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "const_float_bits destination", expected: "float", actual: stage1_mir.kind_text(dk))
            }
            stage1_mir_ssa_note_def(fname, d, bi, ii, nvals, defined, def_block, def_pos)
        }
        Stage1MirSsaInstr.si_copy(dst: d, src: s) => {
            if d < 0 or d >= nvals then {
                throw Stage1MirSsaError.ssa_invalid_value(func: fname, value: d)
            }
            stage1_mir_ssa_check_operand_range(fname, blabel, s, nvals)
            let dk = kinds[d]
            let sk = kinds[s]
            if not stage1_mir.kind_is_value(dk) then {
                throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "copy destination", expected: "scalar value kind", actual: stage1_mir.kind_text(dk))
            }
            if stage1_mir.kind_code(sk) != stage1_mir.kind_code(dk) then {
                throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "copy source", expected: stage1_mir.kind_text(dk), actual: stage1_mir.kind_text(sk))
            }
            stage1_mir_ssa_note_def(fname, d, bi, ii, nvals, defined, def_block, def_pos)
        }
        Stage1MirSsaInstr.si_unary(dst: d, op: op, src: s) => {
            if d < 0 or d >= nvals then {
                throw Stage1MirSsaError.ssa_invalid_value(func: fname, value: d)
            }
            stage1_mir_ssa_check_operand_range(fname, blabel, s, nvals)
            let dk = kinds[d]
            let sk = kinds[s]
            when op is {
                Stage1MirUnaryOp.mu_not => {
                    if not stage1_mir.kind_is_bool(sk) then {
                        throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "unary not operand", expected: "bool", actual: stage1_mir.kind_text(sk))
                    }
                    if not stage1_mir.kind_is_bool(dk) then {
                        throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "unary not destination", expected: "bool", actual: stage1_mir.kind_text(dk))
                    }
                }
                Stage1MirUnaryOp.mu_neg => {
                    if not stage1_mir.kind_is_int(sk) and not stage1_mir.kind_is_float(sk) then {
                        throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "unary neg operand", expected: "int or float", actual: stage1_mir.kind_text(sk))
                    }
                    if stage1_mir.kind_code(dk) != stage1_mir.kind_code(sk) then {
                        throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "unary neg destination", expected: stage1_mir.kind_text(sk), actual: stage1_mir.kind_text(dk))
                    }
                }
                Stage1MirUnaryOp.mu_pos => {
                    if not stage1_mir.kind_is_int(sk) and not stage1_mir.kind_is_float(sk) then {
                        throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "unary pos operand", expected: "int or float", actual: stage1_mir.kind_text(sk))
                    }
                    if stage1_mir.kind_code(dk) != stage1_mir.kind_code(sk) then {
                        throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "unary pos destination", expected: stage1_mir.kind_text(sk), actual: stage1_mir.kind_text(dk))
                    }
                }
                Stage1MirUnaryOp.mu_bitnot => {
                    if not stage1_mir.kind_is_int(sk) then {
                        throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "unary bitnot operand", expected: "int", actual: stage1_mir.kind_text(sk))
                    }
                    if not stage1_mir.kind_is_int(dk) then {
                        throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "unary bitnot destination", expected: "int", actual: stage1_mir.kind_text(dk))
                    }
                }
            }
            stage1_mir_ssa_note_def(fname, d, bi, ii, nvals, defined, def_block, def_pos)
        }
        Stage1MirSsaInstr.si_binary(dst: d, op: op, left: l, right: r) => {
            if d < 0 or d >= nvals then {
                throw Stage1MirSsaError.ssa_invalid_value(func: fname, value: d)
            }
            stage1_mir_ssa_check_operand_range(fname, blabel, l, nvals)
            stage1_mir_ssa_check_operand_range(fname, blabel, r, nvals)
            let dk = kinds[d]
            let lk = kinds[l]
            let rk = kinds[r]
            when stage1_mir.binary_result_kind(op, lk, rk) is {
                Option.some(value: expected) => {
                    if stage1_mir.kind_code(dk) != stage1_mir.kind_code(expected) then {
                        throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "binary " + stage1_mir.binary_op_text(op) + " destination", expected: stage1_mir.kind_text(expected), actual: stage1_mir.kind_text(dk))
                    }
                }
                Option.none => {
                    throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "binary " + stage1_mir.binary_op_text(op) + " operands", expected: "matching operand kinds for operator", actual: stage1_mir.kind_text(lk) + " and " + stage1_mir.kind_text(rk))
                }
            }
            stage1_mir_ssa_note_def(fname, d, bi, ii, nvals, defined, def_block, def_pos)
        }
        Stage1MirSsaInstr.si_convert(dst: d, src: s, op: op) => {
            if d < 0 or d >= nvals then {
                throw Stage1MirSsaError.ssa_invalid_value(func: fname, value: d)
            }
            stage1_mir_ssa_check_operand_range(fname, blabel, s, nvals)
            let dk = kinds[d]
            let sk = kinds[s]
            when op is {
                Stage1MirConvertOp.mc_int_to_float => {
                    if not stage1_mir.kind_is_int(sk) then {
                        throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "convert int_to_float source", expected: "int", actual: stage1_mir.kind_text(sk))
                    }
                    if not stage1_mir.kind_is_float(dk) then {
                        throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "convert int_to_float destination", expected: "float", actual: stage1_mir.kind_text(dk))
                    }
                }
                Stage1MirConvertOp.mc_float_to_int => {
                    if not stage1_mir.kind_is_float(sk) then {
                        throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "convert float_to_int source", expected: "float", actual: stage1_mir.kind_text(sk))
                    }
                    if not stage1_mir.kind_is_int(dk) then {
                        throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "convert float_to_int destination", expected: "int", actual: stage1_mir.kind_text(dk))
                    }
                }
            }
            stage1_mir_ssa_note_def(fname, d, bi, ii, nvals, defined, def_block, def_pos)
        }
        Stage1MirSsaInstr.si_call(dst: dst, callee: callee, args: args) => {
            let mutable ai = 0
            while ai < args.length() {
                stage1_mir_ssa_check_operand_range(fname, blabel, args[ai], nvals)
                ai += 1
            }
            when stage1_mir_ssa_find_func(prog, callee) is {
                Option.some(value: target) => {
                    let expected_count = target.sf_params.length()
                    if args.length() != expected_count then {
                        throw Stage1MirSsaError.ssa_call_arity_mismatch(func: fname, block: blabel, callee: callee, expected: expected_count, actual: args.length())
                    }
                    let mutable mut_ai = 0
                    while mut_ai < args.length() {
                        let ak = kinds[args[mut_ai]]
                        let pslot = target.sf_params[mut_ai].ssp_value
                        when stage1_mir_ssa_value_kind_by_id(target, pslot) is {
                            Option.some(value: pk) => {
                                if not stage1_mir.kind_is_value(pk) then {
                                    throw Stage1MirSsaError.ssa_callee_invalid(func: fname, block: blabel, callee: callee)
                                }
                                if stage1_mir.kind_code(ak) != stage1_mir.kind_code(pk) then {
                                    throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "argument " + string(mut_ai) + " to " + callee, expected: stage1_mir.kind_text(pk), actual: stage1_mir.kind_text(ak))
                                }
                            }
                            Option.none => {
                                throw Stage1MirSsaError.ssa_callee_invalid(func: fname, block: blabel, callee: callee)
                            }
                        }
                        mut_ai += 1
                    }
                    let target_ret = target.sf_ret_kind
                    if stage1_mir.kind_is_unit(target_ret) then {
                        when dst is {
                            Option.some(value: d) => {
                                throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "call result for " + callee, expected: "unit (no destination)", actual: "v" + string(d))
                            }
                            Option.none => { }
                        }
                    } else {
                        if not stage1_mir.kind_is_value(target_ret) then {
                            throw Stage1MirSsaError.ssa_callee_invalid(func: fname, block: blabel, callee: callee)
                        }
                        when dst is {
                            Option.some(value: d) => {
                                if d < 0 or d >= nvals then {
                                    throw Stage1MirSsaError.ssa_invalid_value(func: fname, value: d)
                                }
                                let dk = kinds[d]
                                if stage1_mir.kind_code(dk) != stage1_mir.kind_code(target_ret) then {
                                    throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "call result for " + callee, expected: stage1_mir.kind_text(target_ret), actual: stage1_mir.kind_text(dk))
                                }
                                stage1_mir_ssa_note_def(fname, d, bi, ii, nvals, defined, def_block, def_pos)
                            }
                            Option.none => {
                                throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "call result for " + callee, expected: stage1_mir.kind_text(target_ret), actual: "none")
                            }
                        }
                    }
                }
                Option.none => {
                    throw Stage1MirSsaError.ssa_callee_not_found(func: fname, block: blabel, callee: callee)
                }
            }
        }
    }
}

function stage1_mir_ssa_check_term(func: Stage1MirSsaFunc, blabel: integer, term: Stage1MirSsaTerm, kinds: [Stage1MirKind], nvals: integer) {
    let fname = func.sf_name
    when term is {
        Stage1MirSsaTerm.st_jump(target: t) => {
            if stage1_mir_ssa_find_block_index(func, t) < 0 then {
                throw Stage1MirSsaError.ssa_undefined_target(func: fname, block: blabel, target: t)
            }
        }
        Stage1MirSsaTerm.st_jump_if_true(cond: c, target: t, fallthrough: f) => {
            stage1_mir_ssa_check_operand_range(fname, blabel, c, nvals)
            let ck = kinds[c]
            if not stage1_mir.kind_is_bool(ck) then {
                throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "jump_if_true condition", expected: "bool", actual: stage1_mir.kind_text(ck))
            }
            if stage1_mir_ssa_find_block_index(func, t) < 0 then {
                throw Stage1MirSsaError.ssa_undefined_target(func: fname, block: blabel, target: t)
            }
            if stage1_mir_ssa_find_block_index(func, f) < 0 then {
                throw Stage1MirSsaError.ssa_undefined_target(func: fname, block: blabel, target: f)
            }
        }
        Stage1MirSsaTerm.st_jump_if_false(cond: c, target: t, fallthrough: f) => {
            stage1_mir_ssa_check_operand_range(fname, blabel, c, nvals)
            let ck = kinds[c]
            if not stage1_mir.kind_is_bool(ck) then {
                throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "jump_if_false condition", expected: "bool", actual: stage1_mir.kind_text(ck))
            }
            if stage1_mir_ssa_find_block_index(func, t) < 0 then {
                throw Stage1MirSsaError.ssa_undefined_target(func: fname, block: blabel, target: t)
            }
            if stage1_mir_ssa_find_block_index(func, f) < 0 then {
                throw Stage1MirSsaError.ssa_undefined_target(func: fname, block: blabel, target: f)
            }
        }
        Stage1MirSsaTerm.st_return(value: value) => {
            let ret = func.sf_ret_kind
            when value is {
                Option.some(value: s) => {
                    stage1_mir_ssa_check_operand_range(fname, blabel, s, nvals)
                    let actual = kinds[s]
                    if stage1_mir.kind_is_unit(ret) then {
                        throw Stage1MirSsaError.ssa_return_kind_mismatch(func: fname, block: blabel, expected: "unit", actual: stage1_mir.kind_text(actual))
                    }
                    if stage1_mir.kind_code(actual) != stage1_mir.kind_code(ret) then {
                        throw Stage1MirSsaError.ssa_return_kind_mismatch(func: fname, block: blabel, expected: stage1_mir.kind_text(ret), actual: stage1_mir.kind_text(actual))
                    }
                }
                Option.none => {
                    if not stage1_mir.kind_is_unit(ret) then {
                        throw Stage1MirSsaError.ssa_return_kind_mismatch(func: fname, block: blabel, expected: stage1_mir.kind_text(ret), actual: "unit")
                    }
                }
            }
        }
        Stage1MirSsaTerm.st_trap(message: _m) => { }
    }
}

function stage1_mir_ssa_check_use(func: Stage1MirSsaFunc, block_index: integer, use_pos: integer, value: integer, nvals: integer, defined: [boolean], def_block: [integer], def_pos: [integer], dom: [[boolean]]) {
    let fname = func.sf_name
    let blabel = func.sf_blocks[block_index].sb_label
    if value < 0 or value >= nvals then {
        throw Stage1MirSsaError.ssa_undefined_use(func: fname, block: blabel, value: value)
    }
    if not defined[value] then {
        throw Stage1MirSsaError.ssa_missing_def(func: fname, value: value)
    }
    let db = def_block[value]
    let dp = def_pos[value]
    if db == block_index then {
        if not (dp < use_pos) then {
            throw Stage1MirSsaError.ssa_use_not_dominated(func: fname, block: blabel, value: value)
        }
    } else {
        if not dom[block_index][db] then {
            throw Stage1MirSsaError.ssa_use_not_dominated(func: fname, block: blabel, value: value)
        }
    }
}

// Validates the dominator relation matrix computed over the CFG:
//   - reflexivity (every block dominates itself), entry dominance (block 0
//     dominates every reachable block, and only block 0 dominates block 0),
//     antisymmetry and transitivity of the strict dominance order;
//   - the dominator fixed-point equation: for b > 0, dom[b][a] holds iff a == b
//     or every CFG predecessor p of b satisfies dom[p][a];
//   - immediate-dominator existence/uniqueness through the dominator tree:
//     every non-root block has exactly one parent, parents strictly dominate
//     children, the tree rooted at 0 covers every block, and dom[b][a] equals
//     "a is an ancestor of b (or a == b)" in the tree.
// Throws ssa_construction_failed with a "dominance verification" message on
// any violation.  Called from verify_func_body after computing `dom`.
function stage1_mir_ssa_verify_dom_tree(dom: [[boolean]], preds: [[integer]], labels: [integer], func_name: string) {
    let n = dom.length()
    let mutable b = 0
    while b < n {
        if dom[b].length() != n then {
            throw Stage1MirSsaError.ssa_construction_failed(func: func_name, message: "dominance verification: dom row " + string(b) + " has wrong width")
        }
        if not dom[b][b] then {
            throw Stage1MirSsaError.ssa_construction_failed(func: func_name, message: "dominance verification: block L" + string(labels[b]) + " does not dominate itself")
        }
        if not dom[b][0] then {
            throw Stage1MirSsaError.ssa_construction_failed(func: func_name, message: "dominance verification: entry does not dominate block L" + string(labels[b]))
        }
        if b == 0 then {
            let mutable a = 0
            while a < n {
                if a != 0 and dom[0][a] then {
                    throw Stage1MirSsaError.ssa_construction_failed(func: func_name, message: "dominance verification: block L" + string(labels[a]) + " dominates the entry")
                }
                a += 1
            }
        } else {
            let mutable a = 0
            while a < n {
                let expected = (a == b) or (preds[b].length() > 0 and stage1_mir_ssa_dom_all_preds(dom, preds[b], a))
                if dom[b][a] != expected then {
                    throw Stage1MirSsaError.ssa_construction_failed(func: func_name, message: "dominance verification: dom[" + string(labels[b]) + "][" + string(labels[a]) + "] violates the fixed-point equation")
                }
                a += 1
            }
        }
        b += 1
    }
    // Antisymmetry and transitivity of the strict dominance order.
    b = 0
    while b < n {
        let mutable a = 0
        while a < n {
            if a != b and dom[b][a] and dom[a][b] then {
                throw Stage1MirSsaError.ssa_construction_failed(func: func_name, message: "dominance verification: blocks L" + string(labels[a]) + " and L" + string(labels[b]) + " dominate each other")
            }
            if dom[b][a] then {
                let mutable c = 0
                while c < n {
                    if dom[a][c] and not dom[b][c] then {
                        throw Stage1MirSsaError.ssa_construction_failed(func: func_name, message: "dominance verification: dominance is not transitive at L" + string(labels[b]) + "/L" + string(labels[a]) + "/L" + string(labels[c]))
                    }
                    c += 1
                }
            }
            a += 1
        }
        b += 1
    }
    // Immediate dominator tree: unique parent per non-root block.
    let children = stage1_mir_ssa_build_dom_children(dom, func_name)
    let mutable parent: [integer] = stage1_mir_ssa_int_list(n, -1)
    let mutable total_children = 0
    b = 0
    while b < n {
        let kids = children[b]
        let mutable ki = 0
        while ki < kids.length() {
            let c = kids[ki]
            if c < 0 or c >= n or c == b then {
                throw Stage1MirSsaError.ssa_construction_failed(func: func_name, message: "dominance verification: malformed dominator-tree child " + string(c) + " of block L" + string(labels[b]))
            }
            if parent[c] != -1 then {
                throw Stage1MirSsaError.ssa_construction_failed(func: func_name, message: "dominance verification: block L" + string(labels[c]) + " has multiple immediate dominators")
            }
            parent[c] = b
            total_children += 1
            ki += 1
        }
        b += 1
    }
    if total_children != n - 1 then {
        throw Stage1MirSsaError.ssa_construction_failed(func: func_name, message: "dominance verification: dominator tree has " + string(total_children) + " edges, expected " + string(n - 1))
    }
    b = 1
    while b < n {
        if parent[b] < 0 then {
            throw Stage1MirSsaError.ssa_construction_failed(func: func_name, message: "dominance verification: block L" + string(labels[b]) + " has no immediate dominator")
        }
        b += 1
    }
    // The dom matrix must equal the ancestor-or-self closure of the tree.
    b = 0
    while b < n {
        let mutable anc: [boolean] = stage1_mir_ssa_bool_list(n, false)
        let mutable cur = b
        let mutable hops = 0
        while cur != -1 and hops <= n {
            anc[cur] = true
            cur = parent[cur]
            hops += 1
        }
        if cur != -1 then {
            throw Stage1MirSsaError.ssa_construction_failed(func: func_name, message: "dominance verification: cycle in dominator tree at block L" + string(labels[b]))
        }
        let mutable a = 0
        while a < n {
            if dom[b][a] != anc[a] then {
                throw Stage1MirSsaError.ssa_construction_failed(func: func_name, message: "dominance verification: dom[" + string(labels[b]) + "][" + string(labels[a]) + "] disagrees with the dominator tree")
            }
            a += 1
        }
        b += 1
    }
}

function stage1_mir_ssa_dom_all_preds(dom: [[boolean]], p_list: [integer], a: integer) -> boolean {
    let mutable pi = 0
    while pi < p_list.length() {
        if not dom[p_list[pi]][a] then {
            return false
        }
        pi += 1
    }
    return true
}

function stage1_mir_ssa_verify_func_body(prog: Stage1MirSsaProgram, func: Stage1MirSsaFunc) {
    let fname = func.sf_name
    let nb = func.sf_blocks.length()
    if nb == 0 then {
        throw Stage1MirSsaError.ssa_no_blocks(func: fname)
    }
    let nvals = func.sf_values.length()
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
        let v = func.sf_values[i]
        if v.sv_id < 0 or v.sv_id >= nvals then {
            throw Stage1MirSsaError.ssa_invalid_value(func: fname, value: v.sv_id)
        }
        if seen[v.sv_id] then {
            throw Stage1MirSsaError.ssa_duplicate_value(func: fname, value: v.sv_id)
        }
        seen[v.sv_id] = true
        kinds[v.sv_id] = v.sv_kind
        if not stage1_mir.kind_is_value(v.sv_kind) then {
            throw Stage1MirSsaError.ssa_unsupported_kind(func: fname, slot: v.sv_id, kind: v.sv_kind)
        }
        i += 1
    }
    if not stage1_mir.kind_is_value(func.sf_ret_kind) and not stage1_mir.kind_is_unit(func.sf_ret_kind) then {
        throw Stage1MirSsaError.ssa_unsupported_kind(func: fname, slot: -1, kind: func.sf_ret_kind)
    }

    // Unique block labels.
    let mutable labels: [integer] = []
    i = 0
    while i < nb {
        let label = func.sf_blocks[i].sb_label
        if stage1_mir_ssa_find_label_index(labels, label) >= 0 then {
            throw Stage1MirSsaError.ssa_duplicate_block(func: fname, label: label)
        }
        labels.push(label)
        i += 1
    }

    let mutable defined = stage1_mir_ssa_bool_list(nvals, false)
    let mutable def_block = stage1_mir_ssa_int_list(nvals, -1)
    let mutable def_pos = stage1_mir_ssa_int_list(nvals, -1)

    // Parameters are defined at function entry (the preheader / entry block).
    i = 0
    while i < func.sf_params.length() {
        let p = func.sf_params[i]
        if p.ssp_value < 0 or p.ssp_value >= nvals then {
            throw Stage1MirSsaError.ssa_invalid_param(func: fname, value: p.ssp_value)
        }
        stage1_mir_ssa_note_def(fname, p.ssp_value, 0, -1, nvals, defined, def_block, def_pos)
        i += 1
    }

    // First pass: phis, instruction kinds/definitions, terminators.
    i = 0
    while i < nb {
        let blk = func.sf_blocks[i]
        let blabel = blk.sb_label
        if i == 0 and blk.sb_phis.length() > 0 then {
            throw Stage1MirSsaError.ssa_phi_in_entry(func: fname, block: blabel)
        }
        let mutable pi = 0
        while pi < blk.sb_phis.length() {
            let phi = blk.sb_phis[pi]
            if phi.sp_dst < 0 or phi.sp_dst >= nvals then {
                throw Stage1MirSsaError.ssa_invalid_value(func: fname, value: phi.sp_dst)
            }
            let dst_kind = kinds[phi.sp_dst]
            if not stage1_mir.kind_is_value(dst_kind) then {
                throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "phi destination", expected: "scalar value kind", actual: stage1_mir.kind_text(dst_kind))
            }
            if phi.sp_incoming.length() == 0 then {
                throw Stage1MirSsaError.ssa_construction_failed(func: fname, message: "dominance verification: phi v" + string(phi.sp_dst) + " in block L" + string(blabel) + " has no incoming entries")
            }
            stage1_mir_ssa_note_def(fname, phi.sp_dst, i, -1, nvals, defined, def_block, def_pos)
            let mutable ai = 0
            while ai < phi.sp_incoming.length() {
                let arg = phi.sp_incoming[ai]
                if arg.spa_value < 0 or arg.spa_value >= nvals then {
                    throw Stage1MirSsaError.ssa_undefined_use(func: fname, block: blabel, value: arg.spa_value)
                }
                let ak = kinds[arg.spa_value]
                if stage1_mir.kind_code(ak) != stage1_mir.kind_code(dst_kind) then {
                    throw Stage1MirSsaError.ssa_kind_mismatch(func: fname, block: blabel, what: "phi incoming from L" + string(arg.spa_pred), expected: stage1_mir.kind_text(dst_kind), actual: stage1_mir.kind_text(ak))
                }
                ai += 1
            }
            pi += 1
        }
        let mutable ii = 0
        while ii < blk.sb_instrs.length() {
            stage1_mir_ssa_check_instr(prog, func, blabel, i, ii, blk.sb_instrs[ii], kinds, nvals, defined, def_block, def_pos)
            ii += 1
        }
        when blk.sb_term is {
            Option.some(value: term) => {
                stage1_mir_ssa_check_term(func, blabel, term, kinds, nvals)
            }
            Option.none => {
                throw Stage1MirSsaError.ssa_missing_terminator(func: fname, block: blabel)
            }
        }
        i += 1
    }

    // Every declared SSA value must have exactly one definition.
    i = 0
    while i < nvals {
        if not defined[i] then {
            throw Stage1MirSsaError.ssa_missing_def(func: fname, value: i)
        }
        i += 1
    }

    // CFG predecessors and reachability.
    let mutable succs: [[integer]] = []
    i = 0
    while i < nb {
        succs.push([])
        i += 1
    }
    let mutable preds: [[integer]] = []
    let mutable pred_labels: [[integer]] = []
    i = 0
    while i < nb {
        preds.push([])
        pred_labels.push([])
        i += 1
    }
    i = 0
    while i < nb {
        let blabel = func.sf_blocks[i].sb_label
        when func.sf_blocks[i].sb_term is {
            Option.some(value: term) => {
                let targets = stage1_mir_ssa_term_targets(term)
                let mutable ti = 0
                while ti < targets.length() {
                    let t = targets[ti]
                    let t_bi = stage1_mir_ssa_find_block_index(func, t)
                    if t_bi < 0 then {
                        throw Stage1MirSsaError.ssa_undefined_target(func: fname, block: blabel, target: t)
                    }
                    let mutable mut_srow = succs[i]
                    if not stage1_mir_ssa_list_contains_ints(mut_srow, t_bi) then {
                        mut_srow.push(t_bi)
                        succs[i] = mut_srow
                        let mutable mut_prow = preds[t_bi]
                        mut_prow.push(i)
                        preds[t_bi] = mut_prow
                        let mutable mut_plrow = pred_labels[t_bi]
                        mut_plrow.push(blabel)
                        pred_labels[t_bi] = mut_plrow
                    }
                    ti += 1
                }
            }
            Option.none => { }
        }
        i += 1
    }

    // Reachability from entry block index 0.
    let mutable mut_reachable = stage1_mir_ssa_bool_list(nb, false)
    mut_reachable[0] = true
    let mutable work: [integer] = [0]
    while work.length() > 0 {
        let b = work[work.length() - 1]
        work.pop()
        let srow = succs[b]
        let mutable si = 0
        while si < srow.length() {
            let s = srow[si]
            if not mut_reachable[s] then {
                mut_reachable[s] = true
                work.push(s)
            }
            si += 1
        }
    }
    i = 0
    while i < nb {
        if not mut_reachable[i] then {
            throw Stage1MirSsaError.ssa_unreachable_block(func: fname, label: labels[i])
        }
        i += 1
    }

    // Entry block has no predecessors.
    if preds[0].length() > 0 then {
        throw Stage1MirSsaError.ssa_entry_has_predecessor(func: fname, block: labels[0])
    }

    // Phi predecessor lists match the CFG predecessors exactly.
    i = 0
    while i < nb {
        let blabel = func.sf_blocks[i].sb_label
        let mutable pi = 0
        while pi < func.sf_blocks[i].sb_phis.length() {
            let phi = func.sf_blocks[i].sb_phis[pi]
            let mutable seen_preds: [integer] = []
            let mutable ai = 0
            while ai < phi.sp_incoming.length() {
                let pred = phi.sp_incoming[ai].spa_pred
                if stage1_mir_ssa_list_contains_ints(seen_preds, pred) then {
                    throw Stage1MirSsaError.ssa_phi_duplicate_pred(func: fname, block: blabel, pred: pred)
                }
                seen_preds.push(pred)
                if not stage1_mir_ssa_list_contains_ints(pred_labels[i], pred) then {
                    throw Stage1MirSsaError.ssa_phi_unknown_pred(func: fname, block: blabel, pred: pred)
                }
                ai += 1
            }
            let mutable pi2 = 0
            while pi2 < pred_labels[i].length() {
                let pred = pred_labels[i][pi2]
                if not stage1_mir_ssa_list_contains_ints(seen_preds, pred) then {
                    throw Stage1MirSsaError.ssa_phi_missing_pred(func: fname, block: blabel, pred: pred)
                }
                pi2 += 1
            }
            pi += 1
        }
        i += 1
    }

    // Dominance.
    let dom = stage1_mir_ssa_dominators(preds)
    stage1_mir_ssa_verify_dom_tree(dom, preds, labels, fname)

    // Second pass: instruction/terminator uses dominated by definitions.
    i = 0
    while i < nb {
        let blk = func.sf_blocks[i]
        let blabel = blk.sb_label
        let mutable ii = 0
        while ii < blk.sb_instrs.length() {
            let uses = stage1_mir_ssa_instr_uses(blk.sb_instrs[ii])
            let mutable ui = 0
            while ui < uses.length() {
                stage1_mir_ssa_check_use(func, i, ii, uses[ui], nvals, defined, def_block, def_pos, dom)
                ui += 1
            }
            ii += 1
        }
        when blk.sb_term is {
            Option.some(value: term) => {
                let uses = stage1_mir_ssa_term_uses(term)
                let mutable ui = 0
                while ui < uses.length() {
                    stage1_mir_ssa_check_use(func, i, blk.sb_instrs.length(), uses[ui], nvals, defined, def_block, def_pos, dom)
                    ui += 1
                }
            }
            Option.none => { }
        }
        // Phi incoming values must be defined on the incoming edge: their
        // definition block must dominate the predecessor block (inclusive).
        let mutable pi = 0
        while pi < blk.sb_phis.length() {
            let phi = blk.sb_phis[pi]
            let mutable ai = 0
            while ai < phi.sp_incoming.length() {
                let arg = phi.sp_incoming[ai]
                let pred_bi = stage1_mir_ssa_find_label_index(labels, arg.spa_pred)
                if pred_bi < 0 then {
                    throw Stage1MirSsaError.ssa_phi_unknown_pred(func: fname, block: blabel, pred: arg.spa_pred)
                }
                if arg.spa_value < 0 or arg.spa_value >= nvals then {
                    throw Stage1MirSsaError.ssa_undefined_use(func: fname, block: blabel, value: arg.spa_value)
                }
                if not defined[arg.spa_value] then {
                    throw Stage1MirSsaError.ssa_missing_def(func: fname, value: arg.spa_value)
                }
                let db = def_block[arg.spa_value]
                if not dom[pred_bi][db] then {
                    throw Stage1MirSsaError.ssa_phi_use_not_dominated(func: fname, block: blabel, pred: arg.spa_pred, value: arg.spa_value)
                }
                if arg.spa_value == phi.sp_dst and pred_bi != i and not dom[pred_bi][i] then {
                    throw Stage1MirSsaError.ssa_phi_use_not_dominated(func: fname, block: blabel, pred: arg.spa_pred, value: arg.spa_value)
                }
                ai += 1
            }
            pi += 1
        }
        i += 1
    }
}

function stage1_mir_ssa_verify_function(prog: Stage1MirSsaProgram, func: Stage1MirSsaFunc) -> Result<unit, Stage1MirSsaError> {
    try {
        stage1_mir_ssa_verify_func_body(prog, func)
        return Result.ok(value: ())
    } catch e: Stage1MirSsaError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1MirSsaError.ssa_construction_failed(func: func.sf_name, message: "unreachable verifier path"))
}

function stage1_mir_ssa_verify_program(prog: Stage1MirSsaProgram) -> Result<unit, Stage1MirSsaError> {
    let n = prog.ssa_functions.length()
    let mutable i = 0
    while i < n {
        let name_i = prog.ssa_functions[i].sf_name
        let mutable mut_j = i + 1
        while mut_j < n {
            if prog.ssa_functions[mut_j].sf_name == name_i then {
                return Result.error(problem: Stage1MirSsaError.ssa_duplicate_function(name: name_i))
            }
            mut_j += 1
        }
        i += 1
    }
    i = 0
    while i < n {
        when stage1_mir_ssa_verify_function(prog, prog.ssa_functions[i]) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
        i += 1
    }
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- dominators / frontiers

// dom[b][a] is true iff block a dominates block b.  Block 0 is the root.
function stage1_mir_ssa_dominators(preds: [[integer]]) -> [[boolean]] {
    let n = preds.length()
    let mutable dom: [[boolean]] = []
    let mutable b = 0
    while b < n {
        if b == 0 then {
            let mutable mut_root = stage1_mir_ssa_bool_list(n, false)
            mut_root[0] = true
            dom.push(mut_root)
        } else {
            dom.push(stage1_mir_ssa_bool_list(n, true))
        }
        b += 1
    }
    let mutable changed = true
    let mutable iter = 0
    let max_iter = n * n + n + 32
    while changed and iter < max_iter {
        changed = false
        b = 1
        while b < n {
            let mutable mut_row = stage1_mir_ssa_bool_list(n, true)
            let p_list = preds[b]
            if p_list.length() == 0 then {
                mut_row = stage1_mir_ssa_bool_list(n, false)
            } else {
                let first = p_list[0]
                let first_row = dom[first]
                let mutable j = 0
                while j < n {
                    mut_row[j] = first_row[j]
                    j += 1
                }
                let mutable pi = 1
                while pi < p_list.length() {
                    let prow = dom[p_list[pi]]
                    j = 0
                    while j < n {
                        mut_row[j] = mut_row[j] and prow[j]
                        j += 1
                    }
                    pi += 1
                }
                mut_row[b] = true
            }
            let old_row = dom[b]
            let mutable mut_same = true
            let mutable mut_j = 0
            while mut_j < n {
                if mut_row[mut_j] != old_row[mut_j] then {
                    mut_same = false
                }
                mut_j += 1
            }
            if not mut_same then {
                dom[b] = mut_row
                changed = true
            }
            b += 1
        }
        iter += 1
    }
    return dom
}

// y is in DF[x] iff x dominates some predecessor of y and x does not strictly
// dominate y (x == y counts as not strictly dominating).
function stage1_mir_ssa_dominance_frontiers(dom: [[boolean]], preds: [[integer]]) -> [[boolean]] {
    let n = dom.length()
    let mutable mut_df: [[boolean]] = []
    let mutable x = 0
    while x < n {
        let mutable mut_row = stage1_mir_ssa_bool_list(n, false)
        let mutable y = 0
        while y < n {
            let p_list = preds[y]
            if p_list.length() > 0 then {
                let mutable mut_pred_dominated = false
                let mutable pi = 0
                while pi < p_list.length() {
                    if dom[p_list[pi]][x] then {
                        mut_pred_dominated = true
                    }
                    pi += 1
                }
                if mut_pred_dominated and (x == y or not dom[y][x]) then {
                    mut_row[y] = true
                }
            }
            y += 1
        }
        mut_df.push(mut_row)
        x += 1
    }
    return mut_df
}

function stage1_mir_ssa_build_dom_children(dom: [[boolean]], func_name: string) -> [[integer]] {
    let n = dom.length()
    let mutable mut_children: [[integer]] = []
    let mutable i = 0
    while i < n {
        mut_children.push([])
        i += 1
    }
    let mutable b = 1
    while b < n {
        let mutable candidate = -1
        let mutable d = 0
        while d < n {
            if d != b and dom[b][d] then {
                let mutable mut_dominated_by_all = true
                let mutable mut_c = 0
                while mut_c < n {
                    if mut_c != b and mut_c != d and dom[b][mut_c] then {
                        if not dom[d][mut_c] then {
                            mut_dominated_by_all = false
                        }
                    }
                    mut_c += 1
                }
                if mut_dominated_by_all then {
                    candidate = d
                }
            }
            d += 1
        }
        if candidate < 0 then {
            throw Stage1MirSsaError.ssa_construction_failed(func: func_name, message: "internal: block at index " + string(b) + " has no immediate dominator")
        }
        let mutable mut_kids = mut_children[candidate]
        mut_kids.push(b)
        mut_children[candidate] = mut_kids
        b += 1
    }
    return mut_children
}

// ---------------------------------------------------------------- liveness

function stage1_mir_ssa_compute_liveness(func: Stage1MirFunc, ssa_orig: [integer], succ_indices: [[integer]], nvals: integer) -> Stage1MirSsaLiveness {
    let n = ssa_orig.length()
    let mutable mut_up: [[boolean]] = []
    let mutable mut_defs: [[boolean]] = []
    let mutable bi = 0
    while bi < n {
        mut_up.push(stage1_mir_ssa_bool_list(nvals, false))
        mut_defs.push(stage1_mir_ssa_bool_list(nvals, false))
        bi += 1
    }
    bi = 0
    while bi < n {
        let oi = ssa_orig[bi]
        if oi >= 0 then {
            let blk = func.mf_blocks[oi]
            let mutable mut_defined = stage1_mir_ssa_bool_list(nvals, false)
            let mutable mut_up_row = mut_up[bi]
            let mutable mut_def_row = mut_defs[bi]
            let mutable ii = 0
            while ii < blk.mb_instrs.length() {
                let instr = blk.mb_instrs[ii]
                let uses = stage1_mir.instr_uses(instr)
                let mutable mut_ui = 0
                while mut_ui < uses.length() {
                    let u = uses[mut_ui]
                    if not mut_defined[u] and not mut_up_row[u] then {
                        mut_up_row[u] = true
                    }
                    mut_ui += 1
                }
                when stage1_mir.instr_def(instr) is {
                    Option.some(value: d) => {
                        mut_defined[d] = true
                        mut_def_row[d] = true
                    }
                    Option.none => { }
                }
                ii += 1
            }
            when blk.mb_term is {
                Option.some(value: term) => {
                    let tuses = stage1_mir.term_uses(term)
                    let mutable mut_ti = 0
                    while mut_ti < tuses.length() {
                        let u = tuses[mut_ti]
                        if not mut_defined[u] and not mut_up_row[u] then {
                            mut_up_row[u] = true
                        }
                        mut_ti += 1
                    }
                }
                Option.none => { }
            }
            mut_up[bi] = mut_up_row
            mut_defs[bi] = mut_def_row
        }
        bi += 1
    }

    let mutable mut_live_in: [[boolean]] = []
    bi = 0
    while bi < n {
        mut_live_in.push(stage1_mir_ssa_bool_list(nvals, false))
        bi += 1
    }
    let mutable mut_changed = true
    let mutable mut_iter = 0
    let max_iter = n * (nvals + 1) + n + 32
    while mut_changed and mut_iter < max_iter {
        mut_changed = false
        let mutable mut_b = n - 1
        while mut_b >= 0 {
            let mutable mut_out_row = stage1_mir_ssa_bool_list(nvals, false)
            let succs = succ_indices[mut_b]
            let mutable mut_si = 0
            while mut_si < succs.length() {
                let live_s = mut_live_in[succs[mut_si]]
                let mutable mut_v = 0
                while mut_v < nvals {
                    if live_s[mut_v] then {
                        mut_out_row[mut_v] = true
                    }
                    mut_v += 1
                }
                mut_si += 1
            }
            let up_row = mut_up[mut_b]
            let def_row = mut_defs[mut_b]
            let old_row = mut_live_in[mut_b]
            let mutable mut_new_row = stage1_mir_ssa_bool_list(nvals, false)
            let mutable mut_same = true
            let mutable mut_v2 = 0
            while mut_v2 < nvals {
                let val = up_row[mut_v2] or (mut_out_row[mut_v2] and not def_row[mut_v2])
                mut_new_row[mut_v2] = val
                if val != old_row[mut_v2] then {
                    mut_same = false
                }
                mut_v2 += 1
            }
            if not mut_same then {
                mut_live_in[mut_b] = mut_new_row
                mut_changed = true
            }
            mut_b -= 1
        }
        mut_iter += 1
    }
    return Stage1MirSsaLiveness(lv_up: mut_up, lv_defs: mut_defs, lv_live_in: mut_live_in)
}

// ---------------------------------------------------------------- SSA construction

function stage1_mir_ssa_slot_kinds(func: Stage1MirFunc) -> [Stage1MirKind] {
    let fname = func.mf_name
    let nvals = func.mf_values.length()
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
            throw Stage1MirSsaError.ssa_invalid_value(func: fname, value: v.mv_id)
        }
        if seen[v.mv_id] then {
            throw Stage1MirSsaError.ssa_duplicate_value(func: fname, value: v.mv_id)
        }
        seen[v.mv_id] = true
        if not stage1_mir.kind_is_value(v.mv_kind) then {
            throw Stage1MirSsaError.ssa_unsupported_kind(func: fname, slot: v.mv_id, kind: v.mv_kind)
        }
        kinds[v.mv_id] = v.mv_kind
        i += 1
    }
    return kinds
}

function stage1_mir_ssa_reachable_indices(func: Stage1MirFunc) -> [boolean] {
    let nb = func.mf_blocks.length()
    let mutable mut_reachable = stage1_mir_ssa_bool_list(nb, false)
    if nb == 0 then {
        return mut_reachable
    }
    mut_reachable[0] = true
    let mutable work: [integer] = [0]
    while work.length() > 0 {
        let idx = work[work.length() - 1]
        work.pop()
        when func.mf_blocks[idx].mb_term is {
            Option.some(value: term) => {
                let targets = stage1_mir.term_targets(term)
                let mutable ti = 0
                while ti < targets.length() {
                    let target_index = stage1_mir_ssa_find_mir_block(func, targets[ti])
                    if target_index >= 0 and not mut_reachable[target_index] then {
                        mut_reachable[target_index] = true
                        work.push(target_index)
                    }
                    ti += 1
                }
            }
            Option.none => { }
        }
    }
    return mut_reachable
}

function stage1_mir_ssa_preheader_label(func: Stage1MirFunc) -> integer {
    let mutable mut_max_label = 0
    let mutable mut_have = false
    let mutable i = 0
    while i < func.mf_blocks.length() {
        let label = func.mf_blocks[i].mb_label
        if not mut_have or label > mut_max_label then {
            mut_max_label = label
            mut_have = true
        }
        i += 1
    }
    if mut_max_label == 9223372036854775807 then {
        throw Stage1MirSsaError.ssa_construction_failed(func: func.mf_name, message: "block label space exhausted; cannot allocate a preheader label")
    }
    return mut_max_label + 1
}

function stage1_mir_ssa_stack_top(st: Stage1MirSsaRenameState, slot: integer, block_label: integer) -> integer {
    if slot < 0 or slot >= st.rs_nslots then {
        throw Stage1MirSsaError.ssa_construction_failed(func: st.rs_func, message: "internal: slot v" + string(slot) + " is out of range")
    }
    let stack = st.rs_stacks[slot]
    if stack.length() == 0 then {
        throw Stage1MirSsaError.ssa_construction_failed(func: st.rs_func, message: "no reaching definition for slot v" + string(slot) + " in block L" + string(block_label))
    }
    return stack[stack.length() - 1]
}

function stage1_mir_ssa_define_slot(mutable st: Stage1MirSsaRenameState, slot: integer) -> integer {
    if slot < 0 or slot >= st.rs_nslots then {
        throw Stage1MirSsaError.ssa_construction_failed(func: st.rs_func, message: "internal: slot v" + string(slot) + " is out of range")
    }
    let id = st.rs_values.length()
    st.rs_values.push(Stage1MirSsaValue(sv_id: id, sv_kind: st.rs_slot_kinds[slot], sv_slot: slot))
    let mutable mut_stack = st.rs_stacks[slot]
    mut_stack.push(id)
    st.rs_stacks[slot] = mut_stack
    st.rs_undo.push(slot)
    return id
}

function stage1_mir_ssa_rename_instr(mutable st: Stage1MirSsaRenameState, bi: integer, instr: Stage1MirInstr) -> Stage1MirSsaInstr {
    let blabel = st.rs_block_labels[bi]
    when instr is {
        Stage1MirInstr.mi_const_int(dst: d, value: v) => {
            let nd = stage1_mir_ssa_define_slot(st, d)
            return Stage1MirSsaInstr.si_const_int(dst: nd, value: v)
        }
        Stage1MirInstr.mi_const_bool(dst: d, value: v) => {
            let nd = stage1_mir_ssa_define_slot(st, d)
            return Stage1MirSsaInstr.si_const_bool(dst: nd, value: v)
        }
        Stage1MirInstr.mi_const_float_bits(dst: d, bits: b) => {
            let nd = stage1_mir_ssa_define_slot(st, d)
            return Stage1MirSsaInstr.si_const_float_bits(dst: nd, bits: b)
        }
        Stage1MirInstr.mi_copy(dst: d, src: s) => {
            let ns = stage1_mir_ssa_stack_top(st, s, blabel)
            let nd = stage1_mir_ssa_define_slot(st, d)
            return Stage1MirSsaInstr.si_copy(dst: nd, src: ns)
        }
        Stage1MirInstr.mi_unary(dst: d, op: op, src: s) => {
            let ns = stage1_mir_ssa_stack_top(st, s, blabel)
            let nd = stage1_mir_ssa_define_slot(st, d)
            return Stage1MirSsaInstr.si_unary(dst: nd, op: op, src: ns)
        }
        Stage1MirInstr.mi_binary(dst: d, op: op, left: l, right: r) => {
            let nl = stage1_mir_ssa_stack_top(st, l, blabel)
            let nr = stage1_mir_ssa_stack_top(st, r, blabel)
            let nd = stage1_mir_ssa_define_slot(st, d)
            return Stage1MirSsaInstr.si_binary(dst: nd, op: op, left: nl, right: nr)
        }
        Stage1MirInstr.mi_convert(dst: d, src: s, op: op) => {
            let ns = stage1_mir_ssa_stack_top(st, s, blabel)
            let nd = stage1_mir_ssa_define_slot(st, d)
            return Stage1MirSsaInstr.si_convert(dst: nd, src: ns, op: op)
        }
        Stage1MirInstr.mi_call(dst: dst, callee: callee, args: args) => {
            let mutable mut_nargs: [integer] = []
            let mutable mut_ai = 0
            while mut_ai < args.length() {
                mut_nargs.push(stage1_mir_ssa_stack_top(st, args[mut_ai], blabel))
                mut_ai += 1
            }
            when dst is {
                Option.some(value: d) => {
                    let nd = stage1_mir_ssa_define_slot(st, d)
                    return Stage1MirSsaInstr.si_call(dst: Option.some(value: nd), callee: callee, args: mut_nargs)
                }
                Option.none => {
                    return Stage1MirSsaInstr.si_call(dst: Option.none, callee: callee, args: mut_nargs)
                }
            }
        }
    }
    throw Stage1MirSsaError.ssa_construction_failed(func: st.rs_func, message: "internal: unreachable instruction during renaming")
    return Stage1MirSsaInstr.si_const_int(dst: 0, value: 0)
}

function stage1_mir_ssa_rename_term(st: Stage1MirSsaRenameState, bi: integer, term: Stage1MirTerminator) -> Stage1MirSsaTerm {
    let blabel = st.rs_block_labels[bi]
    when term is {
        Stage1MirTerminator.mt_jump(target: t) => {
            return Stage1MirSsaTerm.st_jump(target: t)
        }
        Stage1MirTerminator.mt_jump_if_true(cond: c, target: t, fallthrough: f) => {
            let nc = stage1_mir_ssa_stack_top(st, c, blabel)
            return Stage1MirSsaTerm.st_jump_if_true(cond: nc, target: t, fallthrough: f)
        }
        Stage1MirTerminator.mt_jump_if_false(cond: c, target: t, fallthrough: f) => {
            let nc = stage1_mir_ssa_stack_top(st, c, blabel)
            return Stage1MirSsaTerm.st_jump_if_false(cond: nc, target: t, fallthrough: f)
        }
        Stage1MirTerminator.mt_return(value: value) => {
            when value is {
                Option.some(value: s) => {
                    let ns = stage1_mir_ssa_stack_top(st, s, blabel)
                    return Stage1MirSsaTerm.st_return(value: Option.some(value: ns))
                }
                Option.none => {
                    return Stage1MirSsaTerm.st_return(value: Option.none)
                }
            }
        }
        Stage1MirTerminator.mt_trap(message: message) => {
            return Stage1MirSsaTerm.st_trap(message: message)
        }
    }
    throw Stage1MirSsaError.ssa_construction_failed(func: st.rs_func, message: "internal: unreachable terminator during renaming")
    return Stage1MirSsaTerm.st_trap(message: "")
}

function stage1_mir_ssa_rename_block(mutable st: Stage1MirSsaRenameState, bi: integer) {
    let mark = st.rs_undo.length()
    let blabel = st.rs_block_labels[bi]

    // Phi definitions and renamed instructions.
    let phi_indices = st.rs_block_phi_indices[bi]
    let mutable pi = 0
    while pi < phi_indices.length() {
        let g = phi_indices[pi]
        let slot = st.rs_phi_slots[g]
        let dst = st.rs_phi_dsts[g]
        let mutable mut_stack = st.rs_stacks[slot]
        mut_stack.push(dst)
        st.rs_stacks[slot] = mut_stack
        st.rs_undo.push(slot)
        pi += 1
    }

    let instrs = st.rs_mir_instrs[bi]
    let mutable ii = 0
    while ii < instrs.length() {
        let rinstr = stage1_mir_ssa_rename_instr(st, bi, instrs[ii])
        let mutable mut_out = st.rs_out_instrs[bi]
        mut_out.push(rinstr)
        st.rs_out_instrs[bi] = mut_out
        ii += 1
    }

    let mutable mut_term_out: Option<Stage1MirSsaTerm> = Option.none
    when st.rs_mir_terms[bi] is {
        Option.some(value: term) => {
            mut_term_out = Option.some(value: stage1_mir_ssa_rename_term(st, bi, term))
        }
        Option.none => {
            throw Stage1MirSsaError.ssa_construction_failed(func: st.rs_func, message: "block L" + string(blabel) + " has no terminator")
        }
    }
    st.rs_out_terms[bi] = mut_term_out

    // Fill phi incoming entries for each outgoing edge.
    let succs = st.rs_succ_labels[bi]
    let mutable si = 0
    while si < succs.length() {
        let target_bi = stage1_mir_ssa_find_label_index(st.rs_block_labels, succs[si])
        if target_bi < 0 then {
            throw Stage1MirSsaError.ssa_construction_failed(func: st.rs_func, message: "internal: missing SSA target block L" + string(succs[si]))
        }
        let target_phis = st.rs_block_phi_indices[target_bi]
        let mutable qi = 0
        while qi < target_phis.length() {
            let g = target_phis[qi]
            let slot = st.rs_phi_slots[g]
            let preds = st.rs_phi_preds[g]
            let mutable ai = -1
            let mutable k = 0
            while k < preds.length() {
                if preds[k] == blabel then {
                    ai = k
                }
                k += 1
            }
            if ai < 0 then {
                throw Stage1MirSsaError.ssa_construction_failed(func: st.rs_func, message: "internal: phi v" + string(st.rs_phi_dsts[g]) + " in block L" + string(succs[si]) + " has no incoming slot for predecessor L" + string(blabel))
            }
            let top = stage1_mir_ssa_stack_top(st, slot, blabel)
            let mutable mut_row = st.rs_phi_in_values[g]
            mut_row[ai] = top
            st.rs_phi_in_values[g] = mut_row
            qi += 1
        }
        si += 1
    }

    // Recurse into dominator-tree children.
    let children = st.rs_dom_children[bi]
    let mutable ci = 0
    while ci < children.length() {
        stage1_mir_ssa_rename_block(st, children[ci])
        ci += 1
    }

    // Restore per-slot version stacks.
    while st.rs_undo.length() > mark {
        let slot = st.rs_undo[st.rs_undo.length() - 1]
        st.rs_undo.pop()
        let mutable mut_stack = st.rs_stacks[slot]
        mut_stack.pop()
        st.rs_stacks[slot] = mut_stack
    }
}

function stage1_mir_ssa_convert_func(func: Stage1MirFunc) -> Stage1MirSsaFunc {
    let fname = func.mf_name
    let slot_kinds = stage1_mir_ssa_slot_kinds(func)
    if not stage1_mir.kind_is_value(func.mf_ret_kind) and not stage1_mir.kind_is_unit(func.mf_ret_kind) then {
        throw Stage1MirSsaError.ssa_unsupported_kind(func: fname, slot: -1, kind: func.mf_ret_kind)
    }
    let nvals = slot_kinds.length()
    let nb_orig = func.mf_blocks.length()
    let reachable = stage1_mir_ssa_reachable_indices(func)
    let preheader_label = stage1_mir_ssa_preheader_label(func)

    let mutable mut_orig_to_ssa = stage1_mir_ssa_int_list(nb_orig, -1)
    let mutable mut_labels: [integer] = []
    let mutable mut_orig_indices: [integer] = []
    mut_labels.push(preheader_label)
    mut_orig_indices.push(-1)
    let mutable oi = 0
    while oi < nb_orig {
        if reachable[oi] then {
            mut_orig_to_ssa[oi] = mut_labels.length()
            mut_labels.push(func.mf_blocks[oi].mb_label)
            mut_orig_indices.push(oi)
        }
        oi += 1
    }
    let n = mut_labels.length()

    // Per-SSA-block MIR instruction/terminator payloads (preheader jumps to
    // the original entry block).
    let mutable mut_mir_instrs: [[Stage1MirInstr]] = []
    let mutable mut_mir_terms: [Option<Stage1MirTerminator>] = []
    mut_mir_instrs.push([])
    mut_mir_terms.push(Option.some(value: Stage1MirTerminator.mt_jump(target: func.mf_blocks[0].mb_label)))
    let mutable mut_bi = 1
    while mut_bi < n {
        let blk = func.mf_blocks[mut_orig_indices[mut_bi]]
        let mutable mut_copied: [Stage1MirInstr] = []
        let mutable ii = 0
        while ii < blk.mb_instrs.length() {
            mut_copied.push(blk.mb_instrs[ii])
            ii += 1
        }
        mut_mir_instrs.push(mut_copied)
        mut_mir_terms.push(blk.mb_term)
        mut_bi += 1
    }

    // Successor labels (deduplicated per block, source terminator order).
    let mutable mut_succ_labels: [[integer]] = []
    let mutable mut_pre_succ: [integer] = []
    mut_pre_succ.push(func.mf_blocks[0].mb_label)
    mut_succ_labels.push(mut_pre_succ)
    mut_bi = 1
    while mut_bi < n {
        let oi2 = mut_orig_indices[mut_bi]
        let blk = func.mf_blocks[oi2]
        let mutable mut_s_labels: [integer] = []
        when blk.mb_term is {
            Option.some(value: term) => {
                let targets = stage1_mir.term_targets(term)
                let mutable ti = 0
                while ti < targets.length() {
                    let t = targets[ti]
                    if not stage1_mir_ssa_list_contains_ints(mut_s_labels, t) then {
                        let t_orig = stage1_mir_ssa_find_mir_block(func, t)
                        if t_orig < 0 or mut_orig_to_ssa[t_orig] < 0 then {
                            throw Stage1MirSsaError.ssa_construction_failed(func: fname, message: "reachable block L" + string(blk.mb_label) + " targets unreachable block L" + string(t))
                        }
                        mut_s_labels.push(t)
                    }
                    ti += 1
                }
            }
            Option.none => { }
        }
        mut_succ_labels.push(mut_s_labels)
        mut_bi += 1
    }

    // Predecessor block indices and predecessor labels.
    let mutable mut_preds: [[integer]] = []
    let mutable mut_pred_labels: [[integer]] = []
    mut_bi = 0
    while mut_bi < n {
        mut_preds.push([])
        mut_pred_labels.push([])
        mut_bi += 1
    }
    mut_bi = 0
    while mut_bi < n {
        let s_labels = mut_succ_labels[mut_bi]
        let mutable si = 0
        while si < s_labels.length() {
            let target_bi = stage1_mir_ssa_find_label_index(mut_labels, s_labels[si])
            if target_bi < 0 then {
                throw Stage1MirSsaError.ssa_construction_failed(func: fname, message: "internal: missing SSA block for label L" + string(s_labels[si]))
            }
            let mutable mut_prow = mut_preds[target_bi]
            mut_prow.push(mut_bi)
            mut_preds[target_bi] = mut_prow
            let mutable mut_plrow = mut_pred_labels[target_bi]
            mut_plrow.push(mut_labels[mut_bi])
            mut_pred_labels[target_bi] = mut_plrow
            si += 1
        }
        mut_bi += 1
    }
    if mut_preds[0].length() > 0 then {
        throw Stage1MirSsaError.ssa_construction_failed(func: fname, message: "internal: synthetic preheader block has predecessors")
    }

    let mutable mut_succ_indices: [[integer]] = []
    mut_bi = 0
    while mut_bi < n {
        let s_labels = mut_succ_labels[mut_bi]
        let mutable mut_row: [integer] = []
        let mutable si = 0
        while si < s_labels.length() {
            let idx = stage1_mir_ssa_find_label_index(mut_labels, s_labels[si])
            if idx < 0 then {
                throw Stage1MirSsaError.ssa_construction_failed(func: fname, message: "internal: missing successor block L" + string(s_labels[si]))
            }
            mut_row.push(idx)
            si += 1
        }
        mut_succ_indices.push(mut_row)
        mut_bi += 1
    }

    let dom = stage1_mir_ssa_dominators(mut_preds)
    let df = stage1_mir_ssa_dominance_frontiers(dom, mut_preds)
    let lv = stage1_mir_ssa_compute_liveness(func, mut_orig_indices, mut_succ_indices, nvals)

    // Definition blocks per slot, plus params at the preheader.
    let mutable mut_def_blocks: [[boolean]] = []
    mut_bi = 0
    while mut_bi < n {
        mut_def_blocks.push(stage1_mir_ssa_copy_bools(lv.lv_defs[mut_bi]))
        mut_bi += 1
    }
    let mutable mut_pi = 0
    while mut_pi < func.mf_params.length() {
        let pslot = func.mf_params[mut_pi].mp_value
        if pslot < 0 or pslot >= nvals then {
            throw Stage1MirSsaError.ssa_invalid_param(func: fname, value: pslot)
        }
        let mutable mut_drow = mut_def_blocks[0]
        mut_drow[pslot] = true
        mut_def_blocks[0] = mut_drow
        mut_pi += 1
    }

    // Pruned Cytron phi placement (iterated dominance frontiers restricted to
    // live-in blocks).
    let mutable mut_has_phi: [[boolean]] = []
    mut_bi = 0
    while mut_bi < n {
        mut_has_phi.push(stage1_mir_ssa_bool_list(nvals, false))
        mut_bi += 1
    }
    let mutable mut_slot = 0
    while mut_slot < nvals {
        let mutable work: [integer] = []
        let mutable mut_in_work = stage1_mir_ssa_bool_list(n, false)
        mut_bi = 0
        while mut_bi < n {
            let drow = mut_def_blocks[mut_bi]
            if drow[mut_slot] then {
                mut_in_work[mut_bi] = true
                work.push(mut_bi)
            }
            mut_bi += 1
        }
        let mutable wi = 0
        while wi < work.length() {
            let b = work[wi]
            wi += 1
            let df_row = df[b]
            let mutable y = 0
            while y < n {
                if df_row[y] then {
                    let live_row = lv.lv_live_in[y]
                    if live_row[mut_slot] then {
                        let mutable phi_row = mut_has_phi[y]
                        if not phi_row[mut_slot] then {
                            phi_row[mut_slot] = true
                            mut_has_phi[y] = phi_row
                            if not mut_in_work[y] then {
                                mut_in_work[y] = true
                                work.push(y)
                            }
                        }
                    }
                }
                y += 1
            }
        }
        mut_slot += 1
    }

    // Allocate SSA values: params, phis (block order, then slot order).
    let mutable mut_values: [Stage1MirSsaValue] = []
    let mutable mut_params_out: [Stage1MirSsaParam] = []
    mut_pi = 0
    while mut_pi < func.mf_params.length() {
        let p = func.mf_params[mut_pi]
        let id = mut_values.length()
        mut_values.push(Stage1MirSsaValue(sv_id: id, sv_kind: slot_kinds[p.mp_value], sv_slot: p.mp_value))
        mut_params_out.push(Stage1MirSsaParam(ssp_value: id, ssp_name: p.mp_name))
        mut_pi += 1
    }

    let mutable mut_phi_slots: [integer] = []
    let mutable mut_phi_dsts: [integer] = []
    let mutable mut_phi_preds: [[integer]] = []
    let mutable mut_phi_in_values: [[integer]] = []
    let mutable mut_block_phi_indices: [[integer]] = []
    mut_bi = 0
    while mut_bi < n {
        mut_block_phi_indices.push([])
        mut_bi += 1
    }
    mut_bi = 0
    while mut_bi < n {
        let sorted_preds = stage1_mir_ssa_sorted_ints(mut_pred_labels[mut_bi])
        mut_slot = 0
        while mut_slot < nvals {
            let phi_row = mut_has_phi[mut_bi]
            if phi_row[mut_slot] then {
                if mut_bi == 0 then {
                    throw Stage1MirSsaError.ssa_construction_failed(func: fname, message: "internal: phi placed in synthetic preheader for slot v" + string(mut_slot))
                }
                let dst = mut_values.length()
                mut_values.push(Stage1MirSsaValue(sv_id: dst, sv_kind: slot_kinds[mut_slot], sv_slot: mut_slot))
                let g = mut_phi_slots.length()
                mut_phi_slots.push(mut_slot)
                mut_phi_dsts.push(dst)
                mut_phi_preds.push(stage1_mir_ssa_copy_ints(sorted_preds))
                mut_phi_in_values.push(stage1_mir_ssa_int_list(sorted_preds.length(), -1))
                let mutable mut_indices = mut_block_phi_indices[mut_bi]
                mut_indices.push(g)
                mut_block_phi_indices[mut_bi] = mut_indices
            }
            mut_slot += 1
        }
        mut_bi += 1
    }

    let dom_children = stage1_mir_ssa_build_dom_children(dom, fname)

    let mutable mut_out_instrs: [[Stage1MirSsaInstr]] = []
    let mutable mut_out_terms: [Option<Stage1MirSsaTerm>] = []
    mut_bi = 0
    while mut_bi < n {
        mut_out_instrs.push([])
        mut_out_terms.push(Option.none)
        mut_bi += 1
    }

    let mutable mut_stacks: [[integer]] = []
    mut_slot = 0
    while mut_slot < nvals {
        mut_stacks.push([])
        mut_slot += 1
    }
    let mutable mut_undo: [integer] = []
    // Function parameters are the initial versions in the preheader.
    mut_pi = 0
    while mut_pi < mut_params_out.length() {
        let pval = mut_params_out[mut_pi].ssp_value
        let pslot = mut_values[pval].sv_slot
        let mutable mut_stack = mut_stacks[pslot]
        mut_stack.push(pval)
        mut_stacks[pslot] = mut_stack
        mut_undo.push(pslot)
        mut_pi += 1
    }

    let mutable mut_st = Stage1MirSsaRenameState(
        rs_func: fname,
        rs_nslots: nvals,
        rs_slot_kinds: slot_kinds,
        rs_block_labels: mut_labels,
        rs_mir_instrs: mut_mir_instrs,
        rs_mir_terms: mut_mir_terms,
        rs_succ_labels: mut_succ_labels,
        rs_block_phi_indices: mut_block_phi_indices,
        rs_phi_slots: mut_phi_slots,
        rs_phi_dsts: mut_phi_dsts,
        rs_phi_preds: mut_phi_preds,
        rs_phi_in_values: mut_phi_in_values,
        rs_dom_children: dom_children,
        rs_stacks: mut_stacks,
        rs_undo: mut_undo,
        rs_values: mut_values,
        rs_out_instrs: mut_out_instrs,
        rs_out_terms: mut_out_terms)
    stage1_mir_ssa_rename_block(mut_st, 0)

    // Materialize blocks and phi incoming lists.
    let mutable mut_blocks_out: [Stage1MirSsaBlock] = []
    mut_bi = 0
    while mut_bi < n {
        let mutable mut_phis_out: [Stage1MirSsaPhi] = []
        let phi_indices = mut_st.rs_block_phi_indices[mut_bi]
        let mutable mut_qi = 0
        while mut_qi < phi_indices.length() {
            let g = phi_indices[mut_qi]
            let preds_g = mut_st.rs_phi_preds[g]
            let in_g = mut_st.rs_phi_in_values[g]
            let mutable mut_incoming: [Stage1MirSsaPhiArg] = []
            let mutable ai = 0
            while ai < preds_g.length() {
                let v = in_g[ai]
                if v < 0 then {
                    throw Stage1MirSsaError.ssa_construction_failed(func: fname, message: "internal: missing incoming value for phi v" + string(mut_st.rs_phi_dsts[g]) + " from L" + string(preds_g[ai]))
                }
                mut_incoming.push(Stage1MirSsaPhiArg(spa_pred: preds_g[ai], spa_value: v))
                ai += 1
            }
            mut_phis_out.push(Stage1MirSsaPhi(sp_dst: mut_st.rs_phi_dsts[g], sp_incoming: mut_incoming))
            mut_qi += 1
        }
        mut_blocks_out.push(Stage1MirSsaBlock(
            sb_label: mut_st.rs_block_labels[mut_bi],
            sb_phis: mut_phis_out,
            sb_instrs: mut_st.rs_out_instrs[mut_bi],
            sb_term: mut_st.rs_out_terms[mut_bi]))
        mut_bi += 1
    }
    return Stage1MirSsaFunc(
        sf_name: fname,
        sf_params: mut_params_out,
        sf_values: mut_st.rs_values,
        sf_blocks: mut_blocks_out,
        sf_ret_kind: func.mf_ret_kind)
}

function stage1_mir_ssa_from_mir(program: Stage1MirProgram) -> Result<Stage1MirSsaProgram, Stage1MirSsaError> {
    when stage1_mir.verify_program(program) is {
        Result.error(problem: e) => {
            return Result.error(problem: Stage1MirSsaError.ssa_invalid_mir(message: stage1_mir.error_text(e)))
        }
        Result.ok(value: _) => { }
    }
    try {
        let mutable mut_funcs: [Stage1MirSsaFunc] = []
        let mutable i = 0
        while i < program.mir_functions.length() {
            mut_funcs.push(stage1_mir_ssa_convert_func(program.mir_functions[i]))
            i += 1
        }
        let out = Stage1MirSsaProgram(ssa_functions: mut_funcs, ssa_main: program.mir_main)
        when stage1_mir_ssa_verify_program(out) is {
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
            Result.ok(value: _) => { }
        }
        return Result.ok(value: out)
    } catch e: Stage1MirSsaError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1MirSsaError.ssa_construction_failed(func: "", message: "unreachable"))
}

// ---------------------------------------------------------------- evaluator helpers

function stage1_mir_ssa_int64_min() -> integer {
    return -9223372036854775807 - 1
}

function stage1_mir_ssa_int64_max() -> integer {
    return 9223372036854775807
}

function stage1_mir_ssa_checked_add(a: integer, b: integer) -> Option<integer> {
    let min = stage1_mir_ssa_int64_min()
    let max = stage1_mir_ssa_int64_max()
    if b > 0 then {
        if a > max - b then {
            return Option.none
        }
    } else if b < 0 then {
        if a < min - b then {
            return Option.none
        }
    }
    return Option.some(value: a + b)
}

function stage1_mir_ssa_checked_sub(a: integer, b: integer) -> Option<integer> {
    let min = stage1_mir_ssa_int64_min()
    let max = stage1_mir_ssa_int64_max()
    if b > 0 then {
        if a < min + b then {
            return Option.none
        }
    } else if b < 0 then {
        if a > max + b then {
            return Option.none
        }
    }
    return Option.some(value: a - b)
}

function stage1_mir_ssa_checked_mul(a: integer, b: integer) -> Option<integer> {
    let min = stage1_mir_ssa_int64_min()
    let max = stage1_mir_ssa_int64_max()
    if a == 0 or b == 0 then {
        return Option.some(value: 0)
    }
    if b == 1 then {
        return Option.some(value: a)
    }
    if a == 1 then {
        return Option.some(value: b)
    }
    if b == -1 then {
        if a == min then {
            return Option.none
        }
        return Option.some(value: -a)
    }
    if a == -1 then {
        if b == min then {
            return Option.none
        }
        return Option.some(value: -b)
    }
    if b > 0 then {
        if a > max / b or a < min / b then {
            return Option.none
        }
    } else {
        if a > min / b or a < max / b then {
            return Option.none
        }
    }
    return Option.some(value: a * b)
}

function stage1_mir_ssa_eval_tick(mutable st: Stage1MirSsaEvalState, func: string) {
    st.es_steps += 1
    if st.es_steps > st.es_limit then {
        throw Stage1MirSsaError.ssa_eval_limit(func: func)
    }
}

function stage1_mir_ssa_eval_unary(func: string, op: Stage1MirUnaryOp, x: integer) -> integer {
    when op is {
        Stage1MirUnaryOp.mu_not => {
            if x == 0 then {
                return 1
            }
            return 0
        }
        Stage1MirUnaryOp.mu_neg => {
            if x == stage1_mir_ssa_int64_min() then {
                throw Stage1MirSsaError.ssa_eval_trap(func: func, message: "integer negation overflow")
            }
            return -x
        }
        Stage1MirUnaryOp.mu_pos => {
            return x
        }
        Stage1MirUnaryOp.mu_bitnot => {
            return ~x
        }
    }
    throw Stage1MirSsaError.ssa_eval_failure(func: func, message: "unknown unary operator")
    return 0
}

function stage1_mir_ssa_eval_binary(func: string, op: Stage1MirBinaryOp, a: integer, b: integer) -> integer {
    when op is {
        Stage1MirBinaryOp.mb_add => {
            when stage1_mir_ssa_checked_add(a, b) is {
                Option.some(value: v) => { return v }
                Option.none => { }
            }
            throw Stage1MirSsaError.ssa_eval_trap(func: func, message: "integer addition overflow")
            return 0
        }
        Stage1MirBinaryOp.mb_sub => {
            when stage1_mir_ssa_checked_sub(a, b) is {
                Option.some(value: v) => { return v }
                Option.none => { }
            }
            throw Stage1MirSsaError.ssa_eval_trap(func: func, message: "integer subtraction overflow")
            return 0
        }
        Stage1MirBinaryOp.mb_mul => {
            when stage1_mir_ssa_checked_mul(a, b) is {
                Option.some(value: v) => { return v }
                Option.none => { }
            }
            throw Stage1MirSsaError.ssa_eval_trap(func: func, message: "integer multiplication overflow")
            return 0
        }
        Stage1MirBinaryOp.mb_div => {
            if b == 0 then {
                throw Stage1MirSsaError.ssa_eval_trap(func: func, message: "division by zero")
            }
            if a == stage1_mir_ssa_int64_min() and b == -1 then {
                throw Stage1MirSsaError.ssa_eval_trap(func: func, message: "integer division overflow")
            }
            return a / b
        }
        Stage1MirBinaryOp.mb_rem => {
            if b == 0 then {
                throw Stage1MirSsaError.ssa_eval_trap(func: func, message: "remainder by zero")
            }
            if a == stage1_mir_ssa_int64_min() and b == -1 then {
                throw Stage1MirSsaError.ssa_eval_trap(func: func, message: "integer remainder overflow")
            }
            return a % b
        }
        Stage1MirBinaryOp.mb_eq => {
            if a == b then {
                return 1
            }
            return 0
        }
        Stage1MirBinaryOp.mb_ne => {
            if a != b then {
                return 1
            }
            return 0
        }
        Stage1MirBinaryOp.mb_lt => {
            if a < b then {
                return 1
            }
            return 0
        }
        Stage1MirBinaryOp.mb_le => {
            if a <= b then {
                return 1
            }
            return 0
        }
        Stage1MirBinaryOp.mb_gt => {
            if a > b then {
                return 1
            }
            return 0
        }
        Stage1MirBinaryOp.mb_ge => {
            if a >= b then {
                return 1
            }
            return 0
        }
        Stage1MirBinaryOp.mb_bitand => {
            return a & b
        }
        Stage1MirBinaryOp.mb_bitor => {
            return a | b
        }
        Stage1MirBinaryOp.mb_bitxor => {
            return a ^ b
        }
        Stage1MirBinaryOp.mb_shl => {
            if b < 0 or b >= 64 then {
                throw Stage1MirSsaError.ssa_eval_trap(func: func, message: "shift count out of range")
            }
            return a << b
        }
        Stage1MirBinaryOp.mb_shr => {
            if b < 0 or b >= 64 then {
                throw Stage1MirSsaError.ssa_eval_trap(func: func, message: "shift count out of range")
            }
            return a >> b
        }
        Stage1MirBinaryOp.mb_bool_and => {
            if a != 0 and b != 0 then {
                return 1
            }
            return 0
        }
        Stage1MirBinaryOp.mb_bool_or => {
            if a != 0 or b != 0 then {
                return 1
            }
            return 0
        }
    }
    throw Stage1MirSsaError.ssa_eval_failure(func: func, message: "unknown binary operator")
    return 0
}

// ---------------------------------------------------------------- float evaluator helpers

// Raw 64-bit IEEE-754 double bit patterns <-> X float values.  The runtime
// helpers are exact bitcasts; NaN inputs are canonicalized to X's quiet NaN
// when materialized as a float value (matching X runtime semantics).
function stage1_mir_ssa_float_from_bits(bits: integer) -> float {
    return _runtime_binary_f64_from_bits(bits) as float
}

function stage1_mir_ssa_float_to_bits(value: float) -> integer {
    return _runtime_binary_f64_bits_from_double(value) as integer
}

function stage1_mir_ssa_eval_unary_float(func: string, op: Stage1MirUnaryOp, x: integer) -> integer {
    when op is {
        Stage1MirUnaryOp.mu_neg => {
            // IEEE-754 negation flips the sign bit and preserves -0.0 and
            // NaN payloads (matching the native/LLVM backends' fneg).
            return x ^ stage1_mir_ssa_int64_min()
        }
        Stage1MirUnaryOp.mu_pos => {
            return x
        }
        _ => { }
    }
    throw Stage1MirSsaError.ssa_eval_unsupported(func: func, message: "unary operator `" + stage1_mir.unary_op_text(op) + "` is not supported for float operands")
    return 0
}

function stage1_mir_ssa_eval_binary_float(func: string, op: Stage1MirBinaryOp, a: integer, b: integer) -> integer {
    let fa = stage1_mir_ssa_float_from_bits(a)
    let fb = stage1_mir_ssa_float_from_bits(b)
    when op is {
        Stage1MirBinaryOp.mb_add => { return stage1_mir_ssa_float_to_bits(fa + fb) }
        Stage1MirBinaryOp.mb_sub => { return stage1_mir_ssa_float_to_bits(fa - fb) }
        Stage1MirBinaryOp.mb_mul => { return stage1_mir_ssa_float_to_bits(fa * fb) }
        Stage1MirBinaryOp.mb_div => { return stage1_mir_ssa_float_to_bits(fa / fb) }
        Stage1MirBinaryOp.mb_eq => {
            if fa == fb then {
                return 1
            }
            return 0
        }
        Stage1MirBinaryOp.mb_ne => {
            if fa != fb then {
                return 1
            }
            return 0
        }
        Stage1MirBinaryOp.mb_lt => {
            if fa < fb then {
                return 1
            }
            return 0
        }
        Stage1MirBinaryOp.mb_le => {
            if fa <= fb then {
                return 1
            }
            return 0
        }
        Stage1MirBinaryOp.mb_gt => {
            if fa > fb then {
                return 1
            }
            return 0
        }
        Stage1MirBinaryOp.mb_ge => {
            if fa >= fb then {
                return 1
            }
            return 0
        }
        _ => { }
    }
    throw Stage1MirSsaError.ssa_eval_unsupported(func: func, message: "binary operator `" + stage1_mir.binary_op_text(op) + "` is not supported for float operands")
    return 0
}

function stage1_mir_ssa_eval_int_to_float(x: integer) -> integer {
    return stage1_mir_ssa_float_to_bits(x as float)
}

function stage1_mir_ssa_eval_float_to_int(func: string, bits: integer) -> integer {
    let d = stage1_mir_ssa_float_from_bits(bits)
    // MIR/X guard: -2^63 <= d < 2^63; NaN fails the first ordered comparison.
    let limit = 9223372036854775808.0
    if not (d >= -limit) then {
        throw Stage1MirSsaError.ssa_eval_trap(func: func, message: "float cannot be converted to integer: out of range")
    }
    if not (d < limit) then {
        throw Stage1MirSsaError.ssa_eval_trap(func: func, message: "float cannot be converted to integer: out of range")
    }
    return d as integer
}

function stage1_mir_ssa_eval_unary_kind(func: string, kind: Stage1MirKind, op: Stage1MirUnaryOp, x: integer) -> integer {
    if stage1_mir.kind_is_float(kind) then {
        return stage1_mir_ssa_eval_unary_float(func, op, x)
    }
    return stage1_mir_ssa_eval_unary(func, op, x)
}

function stage1_mir_ssa_eval_binary_kind(func: string, kind: Stage1MirKind, op: Stage1MirBinaryOp, a: integer, b: integer) -> integer {
    if stage1_mir.kind_is_float(kind) then {
        return stage1_mir_ssa_eval_binary_float(func, op, a, b)
    }
    return stage1_mir_ssa_eval_binary(func, op, a, b)
}

function stage1_mir_ssa_eval_mir_kind_of(func: Stage1MirFunc, name: string, value_id: integer) -> Stage1MirKind {
    if value_id >= 0 and value_id < func.mf_values.length() then {
        if func.mf_values[value_id].mv_id == value_id then {
            return func.mf_values[value_id].mv_kind
        }
    }
    when stage1_mir.value_kind(func, value_id) is {
        Option.some(value: k) => { return k }
        Option.none => { }
    }
    throw Stage1MirSsaError.ssa_eval_failure(func: name, message: "value v" + string(value_id) + " has no declared kind")
    return Stage1MirKind.mk_unknown
}

function stage1_mir_ssa_eval_ssa_kind_of(func: Stage1MirSsaFunc, name: string, value_id: integer) -> Stage1MirKind {
    if value_id >= 0 and value_id < func.sf_values.length() then {
        if func.sf_values[value_id].sv_id == value_id then {
            return func.sf_values[value_id].sv_kind
        }
    }
    when stage1_mir_ssa_value_kind_by_id(func, value_id) is {
        Option.some(value: k) => { return k }
        Option.none => { }
    }
    throw Stage1MirSsaError.ssa_eval_failure(func: name, message: "SSA value v" + string(value_id) + " has no declared kind")
    return Stage1MirKind.mk_unknown
}

function stage1_mir_ssa_require_mir_block_index(func: Stage1MirFunc, name: string, label: integer) -> integer {
    let idx = stage1_mir_ssa_find_mir_block(func, label)
    if idx < 0 then {
        throw Stage1MirSsaError.ssa_eval_failure(func: name, message: "undefined block label " + string(label))
    }
    return idx
}

function stage1_mir_ssa_require_ssa_block_index(func: Stage1MirSsaFunc, name: string, label: integer) -> integer {
    let idx = stage1_mir_ssa_find_block_index(func, label)
    if idx < 0 then {
        throw Stage1MirSsaError.ssa_eval_failure(func: name, message: "undefined block label " + string(label))
    }
    return idx
}

function stage1_mir_ssa_eval_bind_phis(func: Stage1MirSsaFunc, block_index: integer, pred_label: integer, func_name: string, mutable env: [integer], mutable st: Stage1MirSsaEvalState) {
    let blk = func.sf_blocks[block_index]
    let nphis = blk.sb_phis.length()
    if nphis == 0 then {
        return
    }
    let mutable mut_pending: [integer] = []
    let mutable pi = 0
    while pi < nphis {
        stage1_mir_ssa_eval_tick(st, func_name)
        let phi = blk.sb_phis[pi]
        let mutable mut_found = false
        let mutable mut_val = 0
        let mutable ai = 0
        while ai < phi.sp_incoming.length() {
            if phi.sp_incoming[ai].spa_pred == pred_label then {
                mut_found = true
                mut_val = env[phi.sp_incoming[ai].spa_value]
            }
            ai += 1
        }
        if not mut_found then {
            throw Stage1MirSsaError.ssa_eval_failure(func: func_name, message: "phi v" + string(phi.sp_dst) + " in block L" + string(blk.sb_label) + " has no incoming value from predecessor L" + string(pred_label))
        }
        mut_pending.push(mut_val)
        pi += 1
    }
    // Simultaneous assignment: all incoming values were read from the
    // pre-edge environment before any phi destination is overwritten.
    pi = 0
    while pi < nphis {
        env[blk.sb_phis[pi].sp_dst] = mut_pending[pi]
        pi += 1
    }
}

function stage1_mir_ssa_eval_mir_func(prog: Stage1MirProgram, name: string, args: [integer], mutable st: Stage1MirSsaEvalState) -> integer {
    when stage1_mir.find_func(prog, name) is {
        Option.some(value: func) => {
            let nparams = func.mf_params.length()
            if args.length() != nparams then {
                throw Stage1MirSsaError.ssa_eval_arity(func: name, callee: name, expected: nparams, actual: args.length())
            }
            st.es_depth += 1
            if st.es_depth > 256 then {
                throw Stage1MirSsaError.ssa_eval_failure(func: name, message: "call depth limit exceeded")
            }
            let nvals = func.mf_values.length()
            let mutable vi = 0
            while vi < nvals {
                let k = func.mf_values[vi].mv_kind
                if not stage1_mir.kind_is_int(k) and not stage1_mir.kind_is_bool(k) and not stage1_mir.kind_is_char(k) and not stage1_mir.kind_is_float(k) then {
                    throw Stage1MirSsaError.ssa_eval_unsupported(func: name, message: "value v" + string(func.mf_values[vi].mv_id) + " has kind " + stage1_mir.kind_text(k) + "; evaluator supports int, bool, char and float only")
                }
                vi += 1
            }
            let ret = func.mf_ret_kind
            if not stage1_mir.kind_is_int(ret) and not stage1_mir.kind_is_bool(ret) and not stage1_mir.kind_is_char(ret) and not stage1_mir.kind_is_float(ret) and not stage1_mir.kind_is_unit(ret) then {
                throw Stage1MirSsaError.ssa_eval_unsupported(func: name, message: "return kind " + stage1_mir.kind_text(ret) + " is not supported by the evaluator")
            }
            let mutable mut_env = stage1_mir_ssa_int_list(nvals, 0)
            let mutable pi = 0
            while pi < nparams {
                mut_env[func.mf_params[pi].mp_value] = args[pi]
                pi += 1
            }
            let mutable mut_result = 0
            let mutable mut_cur = 0
            let mutable mut_running = true
            while mut_running {
                let blk = func.mf_blocks[mut_cur]
                let mutable ii = 0
                while ii < blk.mb_instrs.length() {
                    stage1_mir_ssa_eval_tick(st, name)
                    let instr = blk.mb_instrs[ii]
                    when instr is {
                        Stage1MirInstr.mi_const_int(dst: d, value: v) => {
                            mut_env[d] = v
                        }
                        Stage1MirInstr.mi_const_bool(dst: d, value: v) => {
                            if v then {
                                mut_env[d] = 1
                            } else {
                                mut_env[d] = 0
                            }
                        }
                        Stage1MirInstr.mi_const_float_bits(dst: d, bits: b) => {
                            mut_env[d] = b
                        }
                        Stage1MirInstr.mi_copy(dst: d, src: s) => {
                            mut_env[d] = mut_env[s]
                        }
                        Stage1MirInstr.mi_unary(dst: d, op: op, src: s) => {
                            let sk = stage1_mir_ssa_eval_mir_kind_of(func, name, s)
                            mut_env[d] = stage1_mir_ssa_eval_unary_kind(name, sk, op, mut_env[s])
                        }
                        Stage1MirInstr.mi_binary(dst: d, op: op, left: l, right: r) => {
                            let lk = stage1_mir_ssa_eval_mir_kind_of(func, name, l)
                            mut_env[d] = stage1_mir_ssa_eval_binary_kind(name, lk, op, mut_env[l], mut_env[r])
                        }
                        Stage1MirInstr.mi_convert(dst: d, src: s, op: op) => {
                            when op is {
                                Stage1MirConvertOp.mc_int_to_float => {
                                    mut_env[d] = stage1_mir_ssa_eval_int_to_float(mut_env[s])
                                }
                                Stage1MirConvertOp.mc_float_to_int => {
                                    mut_env[d] = stage1_mir_ssa_eval_float_to_int(name, mut_env[s])
                                }
                            }
                        }
                        Stage1MirInstr.mi_call(dst: dst, callee: callee, args: call_args) => {
                            let mutable mut_vals: [integer] = []
                            let mutable ai = 0
                            while ai < call_args.length() {
                                mut_vals.push(mut_env[call_args[ai]])
                                ai += 1
                            }
                            let cv = stage1_mir_ssa_eval_mir_func(prog, callee, mut_vals, st)
                            when dst is {
                                Option.some(value: d) => {
                                    mut_env[d] = cv
                                }
                                Option.none => { }
                            }
                        }
                    }
                    ii += 1
                }
                stage1_mir_ssa_eval_tick(st, name)
                when blk.mb_term is {
                    Option.some(value: term) => {
                        when term is {
                            Stage1MirTerminator.mt_jump(target: t) => {
                                mut_cur = stage1_mir_ssa_require_mir_block_index(func, name, t)
                            }
                            Stage1MirTerminator.mt_jump_if_true(cond: c, target: t, fallthrough: f) => {
                                if mut_env[c] != 0 then {
                                    mut_cur = stage1_mir_ssa_require_mir_block_index(func, name, t)
                                } else {
                                    mut_cur = stage1_mir_ssa_require_mir_block_index(func, name, f)
                                }
                            }
                            Stage1MirTerminator.mt_jump_if_false(cond: c, target: t, fallthrough: f) => {
                                if mut_env[c] == 0 then {
                                    mut_cur = stage1_mir_ssa_require_mir_block_index(func, name, t)
                                } else {
                                    mut_cur = stage1_mir_ssa_require_mir_block_index(func, name, f)
                                }
                            }
                            Stage1MirTerminator.mt_return(value: value) => {
                                when value is {
                                    Option.some(value: s) => {
                                        mut_result = mut_env[s]
                                    }
                                    Option.none => {
                                        mut_result = 0
                                    }
                                }
                                mut_running = false
                            }
                            Stage1MirTerminator.mt_trap(message: message) => {
                                throw Stage1MirSsaError.ssa_eval_trap(func: name, message: message)
                            }
                        }
                    }
                    Option.none => {
                        throw Stage1MirSsaError.ssa_eval_failure(func: name, message: "block L" + string(blk.mb_label) + " has no terminator")
                    }
                }
            }
            st.es_depth -= 1
            return mut_result
        }
        Option.none => {
            throw Stage1MirSsaError.ssa_eval_unknown_function(name: name)
        }
    }
    return 0
}

function stage1_mir_ssa_eval_ssa_func(prog: Stage1MirSsaProgram, name: string, args: [integer], mutable st: Stage1MirSsaEvalState) -> integer {
    when stage1_mir_ssa_find_func(prog, name) is {
        Option.some(value: func) => {
            let nparams = func.sf_params.length()
            if args.length() != nparams then {
                throw Stage1MirSsaError.ssa_eval_arity(func: name, callee: name, expected: nparams, actual: args.length())
            }
            st.es_depth += 1
            if st.es_depth > 256 then {
                throw Stage1MirSsaError.ssa_eval_failure(func: name, message: "call depth limit exceeded")
            }
            let nvals = func.sf_values.length()
            let mutable vi = 0
            while vi < nvals {
                let k = func.sf_values[vi].sv_kind
                if not stage1_mir.kind_is_int(k) and not stage1_mir.kind_is_bool(k) and not stage1_mir.kind_is_char(k) and not stage1_mir.kind_is_float(k) then {
                    throw Stage1MirSsaError.ssa_eval_unsupported(func: name, message: "SSA value v" + string(func.sf_values[vi].sv_id) + " has kind " + stage1_mir.kind_text(k) + "; evaluator supports int, bool, char and float only")
                }
                vi += 1
            }
            let ret = func.sf_ret_kind
            if not stage1_mir.kind_is_int(ret) and not stage1_mir.kind_is_bool(ret) and not stage1_mir.kind_is_char(ret) and not stage1_mir.kind_is_float(ret) and not stage1_mir.kind_is_unit(ret) then {
                throw Stage1MirSsaError.ssa_eval_unsupported(func: name, message: "return kind " + stage1_mir.kind_text(ret) + " is not supported by the evaluator")
            }
            let mutable mut_env = stage1_mir_ssa_int_list(nvals, 0)
            let mutable pi = 0
            while pi < nparams {
                mut_env[func.sf_params[pi].ssp_value] = args[pi]
                pi += 1
            }
            let mutable mut_result = 0
            let mutable mut_cur = 0
            let mutable mut_running = true
            while mut_running {
                let blk = func.sf_blocks[mut_cur]
                let mutable ii = 0
                while ii < blk.sb_instrs.length() {
                    stage1_mir_ssa_eval_tick(st, name)
                    let instr = blk.sb_instrs[ii]
                    when instr is {
                        Stage1MirSsaInstr.si_const_int(dst: d, value: v) => {
                            mut_env[d] = v
                        }
                        Stage1MirSsaInstr.si_const_bool(dst: d, value: v) => {
                            if v then {
                                mut_env[d] = 1
                            } else {
                                mut_env[d] = 0
                            }
                        }
                        Stage1MirSsaInstr.si_const_float_bits(dst: d, bits: b) => {
                            mut_env[d] = b
                        }
                        Stage1MirSsaInstr.si_copy(dst: d, src: s) => {
                            mut_env[d] = mut_env[s]
                        }
                        Stage1MirSsaInstr.si_unary(dst: d, op: op, src: s) => {
                            let sk = stage1_mir_ssa_eval_ssa_kind_of(func, name, s)
                            mut_env[d] = stage1_mir_ssa_eval_unary_kind(name, sk, op, mut_env[s])
                        }
                        Stage1MirSsaInstr.si_binary(dst: d, op: op, left: l, right: r) => {
                            let lk = stage1_mir_ssa_eval_ssa_kind_of(func, name, l)
                            mut_env[d] = stage1_mir_ssa_eval_binary_kind(name, lk, op, mut_env[l], mut_env[r])
                        }
                        Stage1MirSsaInstr.si_convert(dst: d, src: s, op: op) => {
                            when op is {
                                Stage1MirConvertOp.mc_int_to_float => {
                                    mut_env[d] = stage1_mir_ssa_eval_int_to_float(mut_env[s])
                                }
                                Stage1MirConvertOp.mc_float_to_int => {
                                    mut_env[d] = stage1_mir_ssa_eval_float_to_int(name, mut_env[s])
                                }
                            }
                        }
                        Stage1MirSsaInstr.si_call(dst: dst, callee: callee, args: call_args) => {
                            let mutable mut_vals: [integer] = []
                            let mutable ai = 0
                            while ai < call_args.length() {
                                mut_vals.push(mut_env[call_args[ai]])
                                ai += 1
                            }
                            let cv = stage1_mir_ssa_eval_ssa_func(prog, callee, mut_vals, st)
                            when dst is {
                                Option.some(value: d) => {
                                    mut_env[d] = cv
                                }
                                Option.none => { }
                            }
                        }
                    }
                    ii += 1
                }
                stage1_mir_ssa_eval_tick(st, name)
                let cur_label = blk.sb_label
                when blk.sb_term is {
                    Option.some(value: term) => {
                        when term is {
                            Stage1MirSsaTerm.st_jump(target: t) => {
                                let next_bi = stage1_mir_ssa_require_ssa_block_index(func, name, t)
                                stage1_mir_ssa_eval_bind_phis(func, next_bi, cur_label, name, mut_env, st)
                                mut_cur = next_bi
                            }
                            Stage1MirSsaTerm.st_jump_if_true(cond: c, target: t, fallthrough: f) => {
                                let mutable mut_target_label = f
                                if mut_env[c] != 0 then {
                                    mut_target_label = t
                                }
                                let next_bi = stage1_mir_ssa_require_ssa_block_index(func, name, mut_target_label)
                                stage1_mir_ssa_eval_bind_phis(func, next_bi, cur_label, name, mut_env, st)
                                mut_cur = next_bi
                            }
                            Stage1MirSsaTerm.st_jump_if_false(cond: c, target: t, fallthrough: f) => {
                                let mutable mut_target_label = f
                                if mut_env[c] == 0 then {
                                    mut_target_label = t
                                }
                                let next_bi = stage1_mir_ssa_require_ssa_block_index(func, name, mut_target_label)
                                stage1_mir_ssa_eval_bind_phis(func, next_bi, cur_label, name, mut_env, st)
                                mut_cur = next_bi
                            }
                            Stage1MirSsaTerm.st_return(value: value) => {
                                when value is {
                                    Option.some(value: s) => {
                                        mut_result = mut_env[s]
                                    }
                                    Option.none => {
                                        mut_result = 0
                                    }
                                }
                                mut_running = false
                            }
                            Stage1MirSsaTerm.st_trap(message: message) => {
                                throw Stage1MirSsaError.ssa_eval_trap(func: name, message: message)
                            }
                        }
                    }
                    Option.none => {
                        throw Stage1MirSsaError.ssa_eval_failure(func: name, message: "block L" + string(blk.sb_label) + " has no terminator")
                    }
                }
            }
            st.es_depth -= 1
            return mut_result
        }
        Option.none => {
            throw Stage1MirSsaError.ssa_eval_unknown_function(name: name)
        }
    }
    return 0
}

function stage1_mir_ssa_eval(prog: Stage1MirSsaProgram, name: string, args: [integer], max_steps: integer = 1000000) -> Result<integer, Stage1MirSsaError> {
    when stage1_mir_ssa_verify_program(prog) is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: _) => { }
    }
    if max_steps <= 0 then {
        return Result.error(problem: Stage1MirSsaError.ssa_eval_limit(func: name))
    }
    let mutable mut_state = Stage1MirSsaEvalState(es_steps: 0, es_limit: max_steps, es_depth: 0)
    try {
        let value = stage1_mir_ssa_eval_ssa_func(prog, name, args, mut_state)
        return Result.ok(value: value)
    } catch e: Stage1MirSsaError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1MirSsaError.ssa_eval_failure(func: name, message: "unreachable"))
}

function stage1_mir_ssa_eval_mir(prog: Stage1MirProgram, name: string, args: [integer], max_steps: integer = 1000000) -> Result<integer, Stage1MirSsaError> {
    when stage1_mir.verify_program(prog) is {
        Result.error(problem: e) => {
            return Result.error(problem: Stage1MirSsaError.ssa_invalid_mir(message: stage1_mir.error_text(e)))
        }
        Result.ok(value: _) => { }
    }
    if max_steps <= 0 then {
        return Result.error(problem: Stage1MirSsaError.ssa_eval_limit(func: name))
    }
    let mutable mut_state = Stage1MirSsaEvalState(es_steps: 0, es_limit: max_steps, es_depth: 0)
    try {
        let value = stage1_mir_ssa_eval_mir_func(prog, name, args, mut_state)
        return Result.ok(value: value)
    } catch e: Stage1MirSsaError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1MirSsaError.ssa_eval_failure(func: name, message: "unreachable"))
}
