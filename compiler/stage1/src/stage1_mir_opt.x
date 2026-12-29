// X stage1 self-hosting compiler: pure-X MIR optimizer (module stage1_mir_opt)
//
// Pipeline position: HIR -> MIR -> (release optimization passes) -> LIR -> XIR
// -> backend.  This module is pure and callable directly; whether it runs only
// in release builds is decided by the driver, not here.
//
// Public API (module-qualified calls use the `stage1_mir_opt.` prefix):
//   stage1_mir_opt_optimize_program(program: Stage1MirProgram)
//       -> Result<Stage1MirProgram, Stage1MirError>
//
// Errors are the existing `Stage1MirError` choice (format with
// `stage1_mir.error_text`):
//   - `verify_program(program)` is run first; an invalid input returns that
//     verification error and nothing is optimized;
//   - the optimized program is verified before it is returned; a verification
//     failure on the output returns that error (an internal invariant bug,
//     never expected for verified input).
// Input invalid => error; output invalid => error.  The input program is never
// mutated: a fresh `Stage1MirProgram` with fresh function value/parameter/block
// arrays is returned.  `mir_main`, function names and order, parameter lists,
// the value table (ids, kinds, order), return kinds, call callees and arities
// are preserved exactly.  Block labels and the relative order of remaining
// blocks are preserved; only blocks unreachable from the entry block are
// dropped (pass 5).  Value ids are never renumbered or compacted, so existing
// references stay valid.
//
// Passes (per function, deterministic; bounded fixed-point rounds of the
// rewrite pass below, unreachable block cleanup, DCE, jump threading and
// block merging):
//   1. Constant propagation + folding for int, bool and float values
//      (block-local, plus a simple cross-block rule: a value that is not a
//      parameter and has exactly one definition instruction in the whole
//      function, and that definition is `mi_const_int`/`mi_const_bool`/
//      `mi_const_float_bits`, is constant at every use by the MIR
//      must-defined rule, so it is seeded as a constant in every block).  Facts
//      are killed when the value is redefined in the block.
//      Folded: `mi_unary` not/neg/pos/bitnot; `mi_binary` int comparisons and
//      bitwise ops, checked int add/sub/mul, int div/rem with constant nonzero
//      divisor (INT64_MIN / -1 is never folded for div or rem), checked int
//      shl/shr (shift amount 0..63; shr only when the left operand is
//      non-negative to avoid implementation-defined negative right shift),
//      and bool `and`/`or`.  `mi_copy` from a known int/bool constant is
//      folded to the corresponding constant instruction; a float constant copy
//      folds to `mi_const_float_bits` with the exact 64-bit pattern.
//      Float constant folds (wave 6): unary float `neg` flips the sign bit
//      (`bits ^ 0x8000000000000000`, preserving -0.0 and NaN payloads) and
//      unary float `pos` returns the same bits; float comparisons (`eq`/`ne`/
//      `lt`/`le`/`gt`/`ge`) fold with ordered IEEE-754 semantics (NaN is false
//      for ==/</<=/>/>= and true for !=; signed zeros compare equal); integer
//      -> float folds with round-to-nearest-even (`as float`); float -> int
//      folds only when the guarded value is provably in range (-2^63 <= d <
//      2^63), so NaN/out-of-range constant conversions stay in place and their
//      runtime trap remains observable with the same message.  Float
//      arithmetic (+ - * /) is deliberately NOT folded here (the legacy MIR
//      golden tests `mir_float_smoke` and `mir_opt_smoke` pin live float
//      arithmetic as unfolded); the SSA optimizer performs that folding for
//      non-NaN constants.
//   1b. Safe algebraic simplification (applied after constant folding fails,
//      so trapping constant expressions are never rewritten):
//        int add x,0 / 0,x; sub x,0; mul x,1 / 1,x; mul x,0 / 0,x -> 0;
//        div x,1; rem x,1 -> 0; bitand x,-1 / -1,x; bitand x,0 / 0,x -> 0;
//        bitand x,x; bitor x,0 / 0,x; bitor x,-1 / -1,x -> -1; bitor x,x;
//        bitxor x,0 / 0,x; bitxor x,x -> 0; shl/shr x,0; unary pos int x;
//        same-operand int/char comparisons (eq/le/ge true, ne/lt/gt false;
//        never float because of NaN); bool absorbing constants on either side
//        (`and false` -> false, `or true` -> true), right-operand neutral
//        (`and x,true`, `or x,false` -> copy x) and idempotence (`x and x`,
//        `x or x` -> copy x).  Wave 6: unary float `pos` x -> copy x (exact
//        bit-preserving identity, safe for -0.0 and NaN payloads).  Float
//        arithmetic identities are not added (signed zero/NaN make them
//        unsafe).  Constant-left neutral bool forms and potentially trapping
//        identities such as `sub x,x` or `mul x,-1` are intentionally left
//        unchanged (existing mir_opt_smoke golden dumps pin them).  Identity
//        results are emitted as a constant or a `mi_copy` that goes through
//        the normal copy handler.
//   2. Copy propagation for `mi_copy` between same-kind scalar values
//      (the verifier already requires equal scalar kinds): within a block,
//      uses of the destination are rewritten to the copy source while neither
//      side is redefined; definitions invalidate aliases whose key or source
//      they overwrite.  Self-copies (`dst == src`, directly or after alias
//      resolution) are removed.  Block-local aliases are reset per block.
//      A restricted cross-block rule is seeded at block reset: if a
//      destination has exactly one definition (a copy), its source is a
//      non-parameter value, and that source's sole definition is not a copy,
//      both values are immutable after their dominating definitions, so uses
//      of the destination are rewritten to the source in every block.  Copies
//      of parameters and copy chains remain block-local (the existing
//      mir_opt_smoke cross_copy golden dump pins the parameter case).
//   3. Dead instruction elimination (DCE), iterated to a fixed point: removes
//      a pure, provably non-trapping instruction whose destination value is
//      not used by any remaining instruction or terminator in the function.
//      Removable: int/bool/float constants, same-kind scalar copies, bool
//      not, int bitnot, int/float pos, float neg, int bitwise/comparison ops,
//      float arithmetic/comparison, bool and/or, and int->float conversions.
//      Never removed: calls (all calls are kept even with an unused result,
//      since MIR has no effect annotations and an internal callee may
//      trap/panic), float->int conversions that may trap (out-of-range/NaN),
//      int neg, int add/sub/mul, int div/rem, int shl/shr (may trap),
//      trap/return terminators.  Wave 6: constant int->float conversions and
//      constant in-range float->int conversions are folded to constants
//      earlier, so an unused one becomes an unused constant and is removed;
//      a trapping constant float->int conversion stays as a conversion and is
//      kept (DCE itself does not consult constant operands for this op).
//      DCE does not consult constant operands: unused shl/shr with an in-range
//      constant amount stay in place (pinned by the existing shift_ops golden
//      dump); many trapping ops become pure copies or constants earlier
//      through pass 1/1b instead.
//   4. Constant branch simplification: `mi_jump_if_true`/`mi_jump_if_false`
//      whose condition is a known constant bool become an unconditional
//      `mi_jump` to the taken target (taken target or explicit fallthrough).
//      A conditional branch whose taken target and fallthrough are the same
//      label also becomes an unconditional jump regardless of the condition.
//   5. Unreachable block cleanup: blocks not reachable from the entry block
//      (block index 0) after branch simplification are removed.  This is
//      required for the MIR verifier: a block that loses all predecessors
//      would otherwise be checked with an empty must-defined entry set and
//      reject uses of parameters/values defined elsewhere.  Remaining blocks
//      keep their original relative order and labels; no remaining
//      terminator references a removed label; value ids and the value table
//      are unchanged.
//   6. Jump threading:
//        - conditional edges (`jump_if_true`/`jump_if_false` target and
//          fallthrough) are followed through chains of empty jump-only
//          blocks to the first non-trampoline target; if both edges end at
//          the same label the terminator becomes an unconditional jump;
//        - unconditional jumps are threaded only when the source block has
//          at least one instruction, so pure jump-only trampoline chains
//          keep their existing labels (pinned by mir_opt_smoke golden
//          dumps).  Chains that would cycle are left unchanged.
//      Unreachable trampolines are pruned afterwards.
//   7. Block merging: when A's terminator is an unconditional jump to B and
//      B has exactly one predecessor occurrence in the function (A's jump, so
//      no other block or duplicate branch edge targets B), B is not the entry
//      block (index 0), and A has at least one instruction, B's instructions
//      are appended to A, B's terminator replaces A's jump, B is removed, and
//      A keeps its label; remaining blocks keep their relative order.  No
//      other terminator can reference B's label.  Merging runs only once the
//      other passes reach a fixed point for the function (so intermediate
//      non-empty blocks that later become empty trampolines after folding or
//      pruning are not merged); the next fixed-point round then optimizes
//      across the merged boundary.  Empty trampolines are left intact, which
//      keeps the existing golden dumps unchanged.
//
// Integer semantics assumptions (matching stage1_opt.x and stage1_codegen.x):
//   - X integer arithmetic is checked int64: int add/sub/mul overflow, unary
//     neg of INT64_MIN, division by zero, INT64_MIN / -1, and shift amounts
//     outside 0..63 trap at runtime.  Folding therefore happens only when the
//     operation is provably non-trapping and yields the identical value;
//     trapping operations are left in place so runtime panics remain
//     observable.  `rem` INT64_MIN % -1 is not folded (conservative).
//   - Bool `and`/`or` fold when both operands are known constants (MIR binary
//     operations evaluate both operands before the instruction, so there is no
//     short-circuit difference).  Safe absorbing/right-neutral/idempotence
//     identities are applied as listed in pass 1b; constant-left neutral
//     forms and reassociation are not (strength reduction is pass 8).
//   - Float constants (wave 6) are tracked structurally (block-local and
//     single-definition global) and used only for exact, bit-preserving folds:
//     unary neg/pos, ordered comparisons, int->float (round-to-nearest-even)
//     and non-trapping float->int.  The runtime bitcasts
//     `_runtime_binary_f64_bits_from_double`/`_runtime_binary_f64_from_bits`
//     give the same IEEE-754 bit results as the evaluator.  Float arithmetic
//     (+ - * /) is not folded in this module (existing MIR golden tests pin
//     live float arithmetic as unfolded); float same-operand comparisons are
//     never folded because of NaN.  Trapping float->int conversions (NaN,
//     +/-inf, out-of-range) are never folded or removed, so their runtime
//     panic remains observable with the identical message.
//     Float copies are propagated (and copies of known float constants fold
//     to `mi_const_float_bits`).  Dead pure float instructions (including
//     int->float conversions and float arithmetic) may still be removed by
//     DCE; unknown/possibly-trapping float->int conversions are kept.
//   - Calls never invalidate tracked constants/aliases: MIR has no globals,
//     memory, aggregates or slot aliasing, and a call can only define its own
//     destination value, which is killed like any other definition.
//
// Safety / conservative limitations (prototype scope):
//   - Strength reduction (pass 8): non-constant int `x / d` and `x % d` with
//     constant d = +/-2^k (k in 1..62; -1 and INT64_MIN excluded) become
//     non-trapping shift/mask/add/sub sequences with fresh int temporaries
//     appended to the value table; non-constant int `x * 2` becomes `x + x`
//     (checked add traps exactly when checked mul by 2 overflows).  Checked
//     `x * 2^k` for k > 1 is not rewritten to `shl` because `shl` wraps on
//     overflow while checked `mul` traps.
//   - LICM (pass 9): natural loops are found from dominance back edges;
//     reducible loops whose header has exactly one outside predecessor
//     (preheader) that dominates the header are considered.  Pure,
//     provably non-trapping instructions (DCE predicate; copies and calls are
//     never hoisted) whose destination has exactly one definition in the
//     whole function (and is not a parameter) and whose operands are either
//     loop-invariant or already hoisted are moved to the end of the preheader
//     block.  Speculative execution on paths that skip the loop is safe
//     because hoisted instructions cannot trap or have side effects.  The
//     pass runs in bounded rounds (8) so hoisting chains converge.
//   - Small-function inlining (pass 10): `mi_call(dst, callee, args)` is
//     inlined when the callee is a single-block, value-returning function of
//     at most 6 instructions with no calls, at 1..4 call sites in the program.
//     The callee value table is cloned with fresh value ids appended to the
//     caller's table; arguments are copied into the cloned parameter values,
//     instructions are remapped by the value-id offset, and the callee return
//     value is copied into the call destination.  Trap and exception behavior
//     are preserved because the instruction sequence is executed unchanged at
//     the call site.  Recursive/multi-block/unit-returning callees are not
//     inlined.
//   - No constant return propagation; call sites are never retargeted or
//     changed in arity/argument kinds (except removal by inlining).
//   - No SSA/phi construction, no value renumbering, no liveness beyond
//     "destination used anywhere in the function" for DCE.  Unreachable blocks
//     are dropped; otherwise block labels and the relative order of kept
//     blocks are preserved, except that block merging (pass 7) removes a
//     single-predecessor successor after a non-empty predecessor and the
//     predecessor keeps its label.  No new labels are invented.
//   - Cross-block copy propagation is deliberately narrow (single-definition
//     immutable source, non-parameter): parameters and copy chains stay
//     block-local to preserve existing golden dumps.  Cross-block constants
//     remain limited to single-definition int/bool/float constant definitions.
//   - No aggregate/string/global folding (MIR has no aggregates or globals).
//     Char values are copied; char comparisons may be folded (including by
//     pass 1b same-operand rules) and char immediates stay `mi_const_int` on
//     char-typed destinations (dumped as `const_char`).
//   - Float arithmetic folding is intentionally absent in this legacy MIR
//     optimizer (golden-compatibility); the SSA optimizer folds finite/non-NaN
//     constant float arithmetic.  Float algebraic identities other than unary
//     `pos` are not applied (signed zero/NaN semantics).
//   - DCE does not consult known constant operands: an unused `shl`/`shr`
//     with a constant in-range shift amount is kept because the operator can
//     trap in general (and the existing shift_ops golden dump pins it).
//   - Blocks that become unreachable after branch simplification, jump
//     threading or pruning (and any previously unreachable blocks) are
//     removed; reachable blocks are optimized with the same rules.
//   - Fixed point: each function is optimized in rounds (rewrite pass,
//     unreachable block cleanup, DCE fixed point, jump threading, prune, and
//     block merging once the other passes are stable) until the function dump
//     no longer changes, bounded by `instruction count + block count + 16`
//     rounds.  A second round is useful because removing an unreachable block
//     can leave a value with a single constant definition, exposing new
//     cross-block constant propagation and branch simplification, and merging
//     can expose new block-local copy propagation.  Because the loop only
//     returns on a no-change round, optimizing an already-optimized
//     program yields the identical dump.

module stage1_mir_opt

import maps
import stage1_mir

// ---------------------------------------------------------------- state

record Stage1MirOptState {
    nvals: integer,
    kinds: [Stage1MirKind],
    ckind: [integer],
    cint: [integer],
    cbool: [boolean],
    aliases: [integer],
    galias: [integer],
    gkind: [integer],
    gint: [integer],
    gbool: [boolean],
}

record Stage1MirOptInstrRewrite {
    instr: Stage1MirInstr,
    changed: boolean,
}

record Stage1MirOptCopyResult {
    instr: Option<Stage1MirInstr>,
    changed: boolean,
}

record Stage1MirOptTermRewrite {
    term: Stage1MirTerminator,
    changed: boolean,
}

// ---------------------------------------------------------------- list helpers

function stage1_mir_opt_int_list(count: integer, initial: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < count {
        out.push(initial)
        i += 1
    }
    return out
}

function stage1_mir_opt_bool_list(count: integer, initial: boolean) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < count {
        out.push(initial)
        i += 1
    }
    return out
}

function stage1_mir_opt_kinds_of(values: [Stage1MirValue]) -> [Stage1MirKind] {
    let n = values.length()
    let mutable kinds: [Stage1MirKind] = []
    let mutable i = 0
    while i < n {
        kinds.push(Stage1MirKind.mk_unknown)
        i += 1
    }
    i = 0
    while i < n {
        let v = values[i]
        if v.mv_id >= 0 and v.mv_id < n then {
            kinds[v.mv_id] = v.mv_kind
        }
        i += 1
    }
    return kinds
}

function stage1_mir_opt_copy_params(params: [Stage1MirParam]) -> [Stage1MirParam] {
    let mutable out: [Stage1MirParam] = []
    let mutable i = 0
    while i < params.length() {
        let p = params[i]
        out.push(Stage1MirParam(mp_value: p.mp_value, mp_name: p.mp_name))
        i += 1
    }
    return out
}

function stage1_mir_opt_copy_values(values: [Stage1MirValue]) -> [Stage1MirValue] {
    let mutable out: [Stage1MirValue] = []
    let mutable i = 0
    while i < values.length() {
        let v = values[i]
        out.push(Stage1MirValue(mv_id: v.mv_id, mv_kind: v.mv_kind))
        i += 1
    }
    return out
}

// ---------------------------------------------------------------- state helpers

function stage1_mir_opt_new_state(kinds: [Stage1MirKind], gkind: [integer], gint: [integer], gbool: [boolean], galias: [integer]) -> Stage1MirOptState {
    let n = kinds.length()
    return Stage1MirOptState(
        nvals: n,
        kinds: kinds,
        ckind: stage1_mir_opt_int_list(n, 0),
        cint: stage1_mir_opt_int_list(n, 0),
        cbool: stage1_mir_opt_bool_list(n, false),
        aliases: stage1_mir_opt_int_list(n, -1),
        galias: galias,
        gkind: gkind,
        gint: gint,
        gbool: gbool)
}

function stage1_mir_opt_reset(mutable st: Stage1MirOptState) {
    let mutable i = 0
    while i < st.nvals {
        st.ckind[i] = st.gkind[i]
        st.cint[i] = st.gint[i]
        st.cbool[i] = st.gbool[i]
        st.aliases[i] = st.galias[i]
        i += 1
    }
}

function stage1_mir_opt_resolve(st: Stage1MirOptState, v: integer) -> integer {
    let mutable cur = v
    let mutable steps = 0
    while cur >= 0 and cur < st.nvals and st.aliases[cur] >= 0 and steps < st.nvals + 1 {
        cur = st.aliases[cur]
        steps += 1
    }
    return cur
}

function stage1_mir_opt_kill_def(mutable st: Stage1MirOptState, d: integer) {
    if d < 0 or d >= st.nvals then {
        return
    }
    st.ckind[d] = 0
    st.aliases[d] = -1
    let mutable i = 0
    while i < st.nvals {
        if st.aliases[i] == d then {
            st.aliases[i] = -1
        }
        i += 1
    }
}

// ---------------------------------------------------------------- checked int64 arithmetic

function stage1_mir_opt_int64_min() -> integer {
    return -9223372036854775807 - 1
}

function stage1_mir_opt_checked_add(a: integer, b: integer) -> Option<integer> {
    let min = stage1_mir_opt_int64_min()
    let max = 9223372036854775807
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

function stage1_mir_opt_checked_sub(a: integer, b: integer) -> Option<integer> {
    let min = stage1_mir_opt_int64_min()
    let max = 9223372036854775807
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

function stage1_mir_opt_checked_mul(a: integer, b: integer) -> Option<integer> {
    let min = stage1_mir_opt_int64_min()
    let max = 9223372036854775807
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

function stage1_mir_opt_checked_neg(a: integer) -> Option<integer> {
    if a == stage1_mir_opt_int64_min() then {
        return Option.none
    }
    return Option.some(value: -a)
}

// ---------------------------------------------------------------- float helpers

// Raw IEEE-754 binary64 bit patterns <-> X float values, using the same exact
// runtime bitcasts as the evaluator.  Float unary neg/pos and comparisons are
// folded from constant bit patterns; float arithmetic folding is deliberately
// left to the SSA optimizer (the legacy MIR optimizer golden tests pin
// `mi_binary` float add as unfolded).
function stage1_mir_opt_float_from_bits(bits: integer) -> float {
    return _runtime_binary_f64_from_bits(bits) as float
}

function stage1_mir_opt_float_to_bits(value: float) -> integer {
    return _runtime_binary_f64_bits_from_double(value) as integer
}

function stage1_mir_opt_float_neg_bits(bits: integer) -> integer {
    return bits ^ stage1_mir_opt_int64_min()
}

function stage1_mir_opt_float_compare_bool(op: Stage1MirBinaryOp, a_bits: integer, b_bits: integer) -> Option<boolean> {
    let fa = stage1_mir_opt_float_from_bits(a_bits)
    let fb = stage1_mir_opt_float_from_bits(b_bits)
    when op is {
        Stage1MirBinaryOp.mb_eq => { return Option.some(value: fa == fb) }
        Stage1MirBinaryOp.mb_ne => { return Option.some(value: fa != fb) }
        Stage1MirBinaryOp.mb_lt => { return Option.some(value: fa < fb) }
        Stage1MirBinaryOp.mb_le => { return Option.some(value: fa <= fb) }
        Stage1MirBinaryOp.mb_gt => { return Option.some(value: fa > fb) }
        Stage1MirBinaryOp.mb_ge => { return Option.some(value: fa >= fb) }
        _ => { }
    }
    return Option.none
}

function stage1_mir_opt_float_to_int_value(bits: integer) -> Option<integer> {
    let d = stage1_mir_opt_float_from_bits(bits)
    let limit = 9223372036854775808.0
    if not (d >= -limit) then {
        return Option.none
    }
    if not (d < limit) then {
        return Option.none
    }
    return Option.some(value: d as integer)
}

// ---------------------------------------------------------------- folding

function stage1_mir_opt_fold_unary(st: Stage1MirOptState, dst: integer, op: Stage1MirUnaryOp, src: integer) -> Option<Stage1MirInstr> {
    let r = stage1_mir_opt_resolve(st, src)
    if r < 0 or r >= st.nvals or dst < 0 or dst >= st.nvals then {
        return Option.none
    }
    let ck = st.ckind[r]
    if ck == 0 then {
        return Option.none
    }
    let dkc = stage1_mir.kind_code(st.kinds[dst])
    when op is {
        Stage1MirUnaryOp.mu_not => {
            if ck == 2 and dkc == 2 then {
                return Option.some(value: Stage1MirInstr.mi_const_bool(dst: dst, value: not st.cbool[r]))
            }
        }
        Stage1MirUnaryOp.mu_neg => {
            if ck == 1 and dkc == 1 then {
                when stage1_mir_opt_checked_neg(st.cint[r]) is {
                    Option.some(value: nv) => {
                        return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: nv))
                    }
                    Option.none => { }
                }
            }
            if ck == 3 and dkc == 3 then {
                return Option.some(value: Stage1MirInstr.mi_const_float_bits(
                    dst: dst,
                    bits: stage1_mir_opt_float_neg_bits(st.cint[r])))
            }
        }
        Stage1MirUnaryOp.mu_pos => {
            if ck == 1 and dkc == 1 then {
                return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: st.cint[r]))
            }
            if ck == 3 and dkc == 3 then {
                return Option.some(value: Stage1MirInstr.mi_const_float_bits(dst: dst, bits: st.cint[r]))
            }
        }
        Stage1MirUnaryOp.mu_bitnot => {
            if ck == 1 and dkc == 1 then {
                return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: ~st.cint[r]))
            }
        }
    }
    return Option.none
}

function stage1_mir_opt_fold_binary(st: Stage1MirOptState, dst: integer, op: Stage1MirBinaryOp, left: integer, right: integer) -> Option<Stage1MirInstr> {
    let l = stage1_mir_opt_resolve(st, left)
    let r = stage1_mir_opt_resolve(st, right)
    if l < 0 or l >= st.nvals or r < 0 or r >= st.nvals or dst < 0 or dst >= st.nvals then {
        return Option.none
    }
    let lk = st.ckind[l]
    let rk = st.ckind[r]
    if lk == 0 or rk == 0 then {
        return Option.none
    }
    let dkc = stage1_mir.kind_code(st.kinds[dst])
    if lk == 1 and rk == 1 then {
        let a = st.cint[l]
        let b = st.cint[r]
        when op is {
            Stage1MirBinaryOp.mb_eq => {
                if dkc == 2 then {
                    return Option.some(value: Stage1MirInstr.mi_const_bool(dst: dst, value: a == b))
                }
            }
            Stage1MirBinaryOp.mb_ne => {
                if dkc == 2 then {
                    return Option.some(value: Stage1MirInstr.mi_const_bool(dst: dst, value: a != b))
                }
            }
            Stage1MirBinaryOp.mb_lt => {
                if dkc == 2 then {
                    return Option.some(value: Stage1MirInstr.mi_const_bool(dst: dst, value: a < b))
                }
            }
            Stage1MirBinaryOp.mb_le => {
                if dkc == 2 then {
                    return Option.some(value: Stage1MirInstr.mi_const_bool(dst: dst, value: a <= b))
                }
            }
            Stage1MirBinaryOp.mb_gt => {
                if dkc == 2 then {
                    return Option.some(value: Stage1MirInstr.mi_const_bool(dst: dst, value: a > b))
                }
            }
            Stage1MirBinaryOp.mb_ge => {
                if dkc == 2 then {
                    return Option.some(value: Stage1MirInstr.mi_const_bool(dst: dst, value: a >= b))
                }
            }
            Stage1MirBinaryOp.mb_add => {
                if dkc == 1 then {
                    when stage1_mir_opt_checked_add(a, b) is {
                        Option.some(value: v) => {
                            return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: v))
                        }
                        Option.none => { }
                    }
                }
            }
            Stage1MirBinaryOp.mb_sub => {
                if dkc == 1 then {
                    when stage1_mir_opt_checked_sub(a, b) is {
                        Option.some(value: v) => {
                            return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: v))
                        }
                        Option.none => { }
                    }
                }
            }
            Stage1MirBinaryOp.mb_mul => {
                if dkc == 1 then {
                    when stage1_mir_opt_checked_mul(a, b) is {
                        Option.some(value: v) => {
                            return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: v))
                        }
                        Option.none => { }
                    }
                }
            }
            Stage1MirBinaryOp.mb_div => {
                if dkc == 1 and b != 0 and not (a == stage1_mir_opt_int64_min() and b == -1) then {
                    return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: a / b))
                }
            }
            Stage1MirBinaryOp.mb_rem => {
                if dkc == 1 and b != 0 and not (a == stage1_mir_opt_int64_min() and b == -1) then {
                    return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: a % b))
                }
            }
            Stage1MirBinaryOp.mb_bitand => {
                if dkc == 1 then {
                    return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: a & b))
                }
            }
            Stage1MirBinaryOp.mb_bitor => {
                if dkc == 1 then {
                    return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: a | b))
                }
            }
            Stage1MirBinaryOp.mb_bitxor => {
                if dkc == 1 then {
                    return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: a ^ b))
                }
            }
            Stage1MirBinaryOp.mb_shl => {
                if dkc == 1 and b >= 0 and b < 64 then {
                    return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: a << b))
                }
            }
            Stage1MirBinaryOp.mb_shr => {
                // Arithmetic right shift of a negative value is
                // implementation-defined in C; only fold non-negative left
                // operands with an in-range shift amount.
                if dkc == 1 and b >= 0 and b < 64 and a >= 0 then {
                    return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: a >> b))
                }
            }
            _ => { }
        }
        return Option.none
    }
    if lk == 3 and rk == 3 then {
        // Ordered float comparisons of constant bit patterns (NaN is false
        // for ==/</<=/>/>= and true for !=; signed zeros compare equal).
        // Float arithmetic is intentionally NOT folded here (see header).
        let a = st.cint[l]
        let b = st.cint[r]
        if dkc == 2 then {
            when stage1_mir_opt_float_compare_bool(op, a, b) is {
                Option.some(value: c) => {
                    return Option.some(value: Stage1MirInstr.mi_const_bool(dst: dst, value: c))
                }
                Option.none => { }
            }
        }
        return Option.none
    }
    if lk == 2 and rk == 2 then {
        let ab = st.cbool[l]
        let bb = st.cbool[r]
        when op is {
            Stage1MirBinaryOp.mb_bool_and => {
                if dkc == 2 then {
                    return Option.some(value: Stage1MirInstr.mi_const_bool(dst: dst, value: ab and bb))
                }
            }
            Stage1MirBinaryOp.mb_bool_or => {
                if dkc == 2 then {
                    return Option.some(value: Stage1MirInstr.mi_const_bool(dst: dst, value: ab or bb))
                }
            }
            _ => { }
        }
        return Option.none
    }
    return Option.none
}

// Constant-fold int<->float conversions from known constants.  int->float is
// total; float->int is folded only when the guarded value is in range, so
// NaN/out-of-range conversions stay in place and their runtime trap remains
// observable.
function stage1_mir_opt_fold_convert(st: Stage1MirOptState, dst: integer, src: integer, op: Stage1MirConvertOp) -> Option<Stage1MirInstr> {
    let r = stage1_mir_opt_resolve(st, src)
    if r < 0 or r >= st.nvals or dst < 0 or dst >= st.nvals then {
        return Option.none
    }
    let skc = stage1_mir.kind_code(st.kinds[r])
    let dkc = stage1_mir.kind_code(st.kinds[dst])
    let ck = st.ckind[r]
    when op is {
        Stage1MirConvertOp.mc_int_to_float => {
            if ck == 1 and skc == 1 and dkc == 3 then {
                let bits = stage1_mir_opt_float_to_bits(st.cint[r] as float)
                return Option.some(value: Stage1MirInstr.mi_const_float_bits(dst: dst, bits: bits))
            }
        }
        Stage1MirConvertOp.mc_float_to_int => {
            if ck == 3 and skc == 3 and dkc == 1 then {
                when stage1_mir_opt_float_to_int_value(st.cint[r]) is {
                    Option.some(value: v) => {
                        return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: v))
                    }
                    Option.none => { }
                }
            }
        }
    }
    return Option.none
}

// ---------------------------------------------------------------- algebraic simplification

// Algebraic identities are applied only after constant folding fails, so a
// trapping constant expression (overflow, divide by zero, INT64_MIN / -1,
// out-of-range shift) is never rewritten by a value identity.  Every rule
// below preserves both the result and the trap behavior of the original
// instruction:
//   - int add/sub/mul/bitwise/shift/pos identities are exact for checked
//     int64; identities that could hide a trap (sub x, x; mul x, -1; shl by a
//     nonzero constant whose value is not known) are intentionally absent;
//   - comparisons x op x are folded only for int and char operands (never
//     float, where NaN breaks x == x);
//   - bool neutral-element identities are applied with the constant on the
//     right operand only; the constant-left neutral forms are left untouched
//     (the existing mir_opt_smoke golden dumps pin them).  Absorbing constants
//     are handled on either side.
function stage1_mir_opt_simplify_unary(st: Stage1MirOptState, dst: integer, op: Stage1MirUnaryOp, src: integer) -> Option<Stage1MirInstr> {
    when stage1_mir_opt_fold_unary(st, dst, op, src) is {
        Option.some(value: folded) => {
            return Option.some(value: folded)
        }
        Option.none => { }
    }
    let r = stage1_mir_opt_resolve(st, src)
    if r < 0 or r >= st.nvals or dst < 0 or dst >= st.nvals then {
        return Option.none
    }
    let rkc = stage1_mir.kind_code(st.kinds[r])
    let dkc = stage1_mir.kind_code(st.kinds[dst])
    when op is {
        Stage1MirUnaryOp.mu_pos => {
            // Int and float unary plus are non-trapping bit-preserving
            // identities (float pos keeps -0.0 and NaN payload bits).
            if (rkc == 1 and dkc == 1) or (rkc == 3 and dkc == 3) then {
                return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: r))
            }
        }
        _ => { }
    }
    return Option.none
}

function stage1_mir_opt_simplify_binary(st: Stage1MirOptState, dst: integer, op: Stage1MirBinaryOp, left: integer, right: integer) -> Option<Stage1MirInstr> {
    when stage1_mir_opt_fold_binary(st, dst, op, left, right) is {
        Option.some(value: folded) => {
            return Option.some(value: folded)
        }
        Option.none => { }
    }
    let l = stage1_mir_opt_resolve(st, left)
    let r = stage1_mir_opt_resolve(st, right)
    if l < 0 or l >= st.nvals or r < 0 or r >= st.nvals or dst < 0 or dst >= st.nvals then {
        return Option.none
    }
    let lkc = stage1_mir.kind_code(st.kinds[l])
    let rkc = stage1_mir.kind_code(st.kinds[r])
    let dkc = stage1_mir.kind_code(st.kinds[dst])

    // x op x comparisons for int and char (never float: NaN).
    if l == r and dkc == 2 and (lkc == 1 or lkc == 4) and rkc == lkc then {
        when op is {
            Stage1MirBinaryOp.mb_eq => {
                return Option.some(value: Stage1MirInstr.mi_const_bool(dst: dst, value: true))
            }
            Stage1MirBinaryOp.mb_le => {
                return Option.some(value: Stage1MirInstr.mi_const_bool(dst: dst, value: true))
            }
            Stage1MirBinaryOp.mb_ge => {
                return Option.some(value: Stage1MirInstr.mi_const_bool(dst: dst, value: true))
            }
            Stage1MirBinaryOp.mb_ne => {
                return Option.some(value: Stage1MirInstr.mi_const_bool(dst: dst, value: false))
            }
            Stage1MirBinaryOp.mb_lt => {
                return Option.some(value: Stage1MirInstr.mi_const_bool(dst: dst, value: false))
            }
            Stage1MirBinaryOp.mb_gt => {
                return Option.some(value: Stage1MirInstr.mi_const_bool(dst: dst, value: false))
            }
            _ => { }
        }
    }

    if lkc == 1 and rkc == 1 and dkc == 1 then {
        let lconst = st.ckind[l] == 1
        let rconst = st.ckind[r] == 1
        let lv = st.cint[l]
        let rv = st.cint[r]
        when op is {
            Stage1MirBinaryOp.mb_add => {
                if rconst and rv == 0 then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: l))
                }
                if lconst and lv == 0 then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: r))
                }
            }
            Stage1MirBinaryOp.mb_sub => {
                if rconst and rv == 0 then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: l))
                }
            }
            Stage1MirBinaryOp.mb_mul => {
                if (lconst and lv == 0) or (rconst and rv == 0) then {
                    return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: 0))
                }
                if rconst and rv == 1 then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: l))
                }
                if lconst and lv == 1 then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: r))
                }
            }
            Stage1MirBinaryOp.mb_div => {
                if rconst and rv == 1 then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: l))
                }
            }
            Stage1MirBinaryOp.mb_rem => {
                if rconst and rv == 1 then {
                    return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: 0))
                }
            }
            Stage1MirBinaryOp.mb_bitand => {
                if (lconst and lv == 0) or (rconst and rv == 0) then {
                    return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: 0))
                }
                if rconst and rv == -1 then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: l))
                }
                if lconst and lv == -1 then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: r))
                }
                if l == r then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: l))
                }
            }
            Stage1MirBinaryOp.mb_bitor => {
                if (lconst and lv == -1) or (rconst and rv == -1) then {
                    return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: -1))
                }
                if rconst and rv == 0 then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: l))
                }
                if lconst and lv == 0 then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: r))
                }
                if l == r then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: l))
                }
            }
            Stage1MirBinaryOp.mb_bitxor => {
                if rconst and rv == 0 then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: l))
                }
                if lconst and lv == 0 then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: r))
                }
                if l == r then {
                    return Option.some(value: Stage1MirInstr.mi_const_int(dst: dst, value: 0))
                }
            }
            Stage1MirBinaryOp.mb_shl => {
                if rconst and rv == 0 then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: l))
                }
            }
            Stage1MirBinaryOp.mb_shr => {
                if rconst and rv == 0 then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: l))
                }
            }
            _ => { }
        }
    }

    if lkc == 2 and rkc == 2 and dkc == 2 then {
        let lconst = st.ckind[l] == 2
        let rconst = st.ckind[r] == 2
        let lb = st.cbool[l]
        let rb = st.cbool[r]
        when op is {
            Stage1MirBinaryOp.mb_bool_and => {
                if (lconst and not lb) or (rconst and not rb) then {
                    return Option.some(value: Stage1MirInstr.mi_const_bool(dst: dst, value: false))
                }
                if rconst and rb then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: l))
                }
                if l == r then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: l))
                }
            }
            Stage1MirBinaryOp.mb_bool_or => {
                if (lconst and lb) or (rconst and rb) then {
                    return Option.some(value: Stage1MirInstr.mi_const_bool(dst: dst, value: true))
                }
                if rconst and not rb then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: l))
                }
                if l == r then {
                    return Option.some(value: Stage1MirInstr.mi_copy(dst: dst, src: l))
                }
            }
            _ => { }
        }
    }
    return Option.none
}

function stage1_mir_opt_record_folded_const(mutable st: Stage1MirOptState, instr: Stage1MirInstr) {
    when instr is {
        Stage1MirInstr.mi_const_int(dst: d, value: v) => {
            if d >= 0 and d < st.nvals then {
                st.ckind[d] = 1
                st.cint[d] = v
            }
        }
        Stage1MirInstr.mi_const_bool(dst: d, value: b) => {
            if d >= 0 and d < st.nvals then {
                st.ckind[d] = 2
                st.cbool[d] = b
            }
        }
        Stage1MirInstr.mi_const_float_bits(dst: d, bits: b) => {
            if d >= 0 and d < st.nvals then {
                st.ckind[d] = 3
                st.cint[d] = b
            }
        }
        _ => { }
    }
}

// ---------------------------------------------------------------- instruction rewriting

function stage1_mir_opt_rewrite_instr(st: Stage1MirOptState, instr: Stage1MirInstr) -> Stage1MirOptInstrRewrite {
    when instr is {
        Stage1MirInstr.mi_copy(dst: d, src: s) => {
            let rs = stage1_mir_opt_resolve(st, s)
            return Stage1MirOptInstrRewrite(
                instr: Stage1MirInstr.mi_copy(dst: d, src: rs),
                changed: rs != s)
        }
        Stage1MirInstr.mi_unary(dst: d, op: op, src: s) => {
            let rs = stage1_mir_opt_resolve(st, s)
            return Stage1MirOptInstrRewrite(
                instr: Stage1MirInstr.mi_unary(dst: d, op: op, src: rs),
                changed: rs != s)
        }
        Stage1MirInstr.mi_binary(dst: d, op: op, left: l, right: r) => {
            let rl = stage1_mir_opt_resolve(st, l)
            let rr = stage1_mir_opt_resolve(st, r)
            return Stage1MirOptInstrRewrite(
                instr: Stage1MirInstr.mi_binary(dst: d, op: op, left: rl, right: rr),
                changed: rl != l or rr != r)
        }
        Stage1MirInstr.mi_convert(dst: d, src: s, op: op) => {
            let rs = stage1_mir_opt_resolve(st, s)
            return Stage1MirOptInstrRewrite(
                instr: Stage1MirInstr.mi_convert(dst: d, src: rs, op: op),
                changed: rs != s)
        }
        Stage1MirInstr.mi_call(dst: dst, callee: callee, args: args) => {
            let mutable out: [integer] = []
            let mutable changed = false
            let mutable i = 0
            while i < args.length() {
                let ra = stage1_mir_opt_resolve(st, args[i])
                if ra != args[i] then {
                    changed = true
                }
                out.push(ra)
                i += 1
            }
            return Stage1MirOptInstrRewrite(
                instr: Stage1MirInstr.mi_call(dst: dst, callee: callee, args: out),
                changed: changed)
        }
        _ => {
            return Stage1MirOptInstrRewrite(instr: instr, changed: false)
        }
    }
    return Stage1MirOptInstrRewrite(instr: instr, changed: false)
}

function stage1_mir_opt_process_copy(mutable st: Stage1MirOptState, d: integer, s: integer) -> Stage1MirOptCopyResult {
    if d == s then {
        return Stage1MirOptCopyResult(instr: Option.none, changed: true)
    }
    let rs = stage1_mir_opt_resolve(st, s)
    if d == rs then {
        // The source already aliases the destination: the copy is a no-op.
        return Stage1MirOptCopyResult(instr: Option.none, changed: true)
    }
    let mutable ck = 0
    let mutable cv = 0
    let mutable cb = false
    if rs >= 0 and rs < st.nvals then {
        ck = st.ckind[rs]
        cv = st.cint[rs]
        cb = st.cbool[rs]
    }
    stage1_mir_opt_kill_def(st, d)
    if ck == 1 then {
        if d >= 0 and d < st.nvals then {
            st.ckind[d] = 1
            st.cint[d] = cv
        }
        return Stage1MirOptCopyResult(
            instr: Option.some(value: Stage1MirInstr.mi_const_int(dst: d, value: cv)),
            changed: true)
    }
    if ck == 2 then {
        if d >= 0 and d < st.nvals then {
            st.ckind[d] = 2
            st.cbool[d] = cb
        }
        return Stage1MirOptCopyResult(
            instr: Option.some(value: Stage1MirInstr.mi_const_bool(dst: d, value: cb)),
            changed: true)
    }
    if ck == 3 then {
        if d >= 0 and d < st.nvals then {
            st.ckind[d] = 3
            st.cint[d] = cv
        }
        return Stage1MirOptCopyResult(
            instr: Option.some(value: Stage1MirInstr.mi_const_float_bits(dst: d, bits: cv)),
            changed: true)
    }
    if d >= 0 and d < st.nvals then {
        st.aliases[d] = rs
    }
    return Stage1MirOptCopyResult(
        instr: Option.some(value: Stage1MirInstr.mi_copy(dst: d, src: rs)),
        changed: rs != s)
}

function stage1_mir_opt_process_simplified(mutable st: Stage1MirOptState, d: integer, f: Stage1MirInstr) -> Stage1MirOptCopyResult {
    when f is {
        Stage1MirInstr.mi_copy(dst: cd, src: cs) => {
            // Route an identity result that is a copy through the normal copy
            // handler so constant folding and alias registration stay in sync.
            let cr = stage1_mir_opt_process_copy(st, cd, cs)
            return Stage1MirOptCopyResult(instr: cr.instr, changed: true)
        }
        _ => {
            stage1_mir_opt_kill_def(st, d)
            stage1_mir_opt_record_folded_const(st, f)
            return Stage1MirOptCopyResult(instr: Option.some(value: f), changed: true)
        }
    }
    return Stage1MirOptCopyResult(instr: Option.some(value: f), changed: true)
}

function stage1_mir_opt_process_plain(mutable st: Stage1MirOptState, rw: Stage1MirOptInstrRewrite) -> Stage1MirOptCopyResult {
    let instr = rw.instr
    when instr is {
        Stage1MirInstr.mi_const_int(dst: d, value: v) => {
            stage1_mir_opt_kill_def(st, d)
            if d >= 0 and d < st.nvals then {
                st.ckind[d] = 1
                st.cint[d] = v
            }
            return Stage1MirOptCopyResult(instr: Option.some(value: instr), changed: rw.changed)
        }
        Stage1MirInstr.mi_const_bool(dst: d, value: b) => {
            stage1_mir_opt_kill_def(st, d)
            if d >= 0 and d < st.nvals then {
                st.ckind[d] = 2
                st.cbool[d] = b
            }
            return Stage1MirOptCopyResult(instr: Option.some(value: instr), changed: rw.changed)
        }
        Stage1MirInstr.mi_const_float_bits(dst: d, bits: b) => {
            stage1_mir_opt_kill_def(st, d)
            if d >= 0 and d < st.nvals then {
                st.ckind[d] = 3
                st.cint[d] = b
            }
            return Stage1MirOptCopyResult(instr: Option.some(value: instr), changed: rw.changed)
        }
        Stage1MirInstr.mi_unary(dst: d, op: op, src: s) => {
            let simplified = stage1_mir_opt_simplify_unary(st, d, op, s)
            when simplified is {
                Option.some(value: f) => {
                    return stage1_mir_opt_process_simplified(st, d, f)
                }
                Option.none => {
                    stage1_mir_opt_kill_def(st, d)
                    return Stage1MirOptCopyResult(instr: Option.some(value: instr), changed: rw.changed)
                }
            }
            return Stage1MirOptCopyResult(instr: Option.some(value: instr), changed: rw.changed)
        }
        Stage1MirInstr.mi_binary(dst: d, op: op, left: l, right: r) => {
            let simplified = stage1_mir_opt_simplify_binary(st, d, op, l, r)
            when simplified is {
                Option.some(value: f) => {
                    return stage1_mir_opt_process_simplified(st, d, f)
                }
                Option.none => {
                    stage1_mir_opt_kill_def(st, d)
                    return Stage1MirOptCopyResult(instr: Option.some(value: instr), changed: rw.changed)
                }
            }
            return Stage1MirOptCopyResult(instr: Option.some(value: instr), changed: rw.changed)
        }
        Stage1MirInstr.mi_convert(dst: d, src: s, op: op) => {
            // Fold conversions only from known constants and only when the
            // result is exact and (for float->int) proven non-trapping.
            when stage1_mir_opt_fold_convert(st, d, s, op) is {
                Option.some(value: folded) => {
                    return stage1_mir_opt_process_simplified(st, d, folded)
                }
                Option.none => { }
            }
            stage1_mir_opt_kill_def(st, d)
            return Stage1MirOptCopyResult(instr: Option.some(value: instr), changed: rw.changed)
        }
        Stage1MirInstr.mi_call(dst: dst, callee: _callee, args: _args) => {
            when dst is {
                Option.some(value: d) => {
                    stage1_mir_opt_kill_def(st, d)
                }
                Option.none => { }
            }
            return Stage1MirOptCopyResult(instr: Option.some(value: instr), changed: rw.changed)
        }
        Stage1MirInstr.mi_copy(dst: _d, src: _s) => {
            return Stage1MirOptCopyResult(instr: Option.some(value: instr), changed: rw.changed)
        }
    }
    return Stage1MirOptCopyResult(instr: Option.some(value: instr), changed: rw.changed)
}

// ---------------------------------------------------------------- terminator rewriting

function stage1_mir_opt_rewrite_term(st: Stage1MirOptState, term: Stage1MirTerminator) -> Stage1MirOptTermRewrite {
    when term is {
        Stage1MirTerminator.mt_jump(target: _t) => {
            return Stage1MirOptTermRewrite(term: term, changed: false)
        }
        Stage1MirTerminator.mt_jump_if_true(cond: c, target: t, fallthrough: f) => {
            let rc = stage1_mir_opt_resolve(st, c)
            if rc >= 0 and rc < st.nvals then {
                if st.ckind[rc] == 2 then {
                    if st.cbool[rc] then {
                        return Stage1MirOptTermRewrite(
                            term: Stage1MirTerminator.mt_jump(target: t),
                            changed: true)
                    }
                    return Stage1MirOptTermRewrite(
                        term: Stage1MirTerminator.mt_jump(target: f),
                        changed: true)
                }
            }
            if t == f then {
                // Both edges of the branch target the same block: the
                // condition is irrelevant, so the edge is unconditional.
                return Stage1MirOptTermRewrite(
                    term: Stage1MirTerminator.mt_jump(target: t),
                    changed: true)
            }
            return Stage1MirOptTermRewrite(
                term: Stage1MirTerminator.mt_jump_if_true(cond: rc, target: t, fallthrough: f),
                changed: rc != c)
        }
        Stage1MirTerminator.mt_jump_if_false(cond: c, target: t, fallthrough: f) => {
            let rc = stage1_mir_opt_resolve(st, c)
            if rc >= 0 and rc < st.nvals then {
                if st.ckind[rc] == 2 then {
                    if st.cbool[rc] then {
                        return Stage1MirOptTermRewrite(
                            term: Stage1MirTerminator.mt_jump(target: f),
                            changed: true)
                    }
                    return Stage1MirOptTermRewrite(
                        term: Stage1MirTerminator.mt_jump(target: t),
                        changed: true)
                }
            }
            if t == f then {
                return Stage1MirOptTermRewrite(
                    term: Stage1MirTerminator.mt_jump(target: t),
                    changed: true)
            }
            return Stage1MirOptTermRewrite(
                term: Stage1MirTerminator.mt_jump_if_false(cond: rc, target: t, fallthrough: f),
                changed: rc != c)
        }
        Stage1MirTerminator.mt_return(value: value) => {
            when value is {
                Option.some(value: s) => {
                    let rs = stage1_mir_opt_resolve(st, s)
                    return Stage1MirOptTermRewrite(
                        term: Stage1MirTerminator.mt_return(value: Option.some(value: rs)),
                        changed: rs != s)
                }
                Option.none => {
                    return Stage1MirOptTermRewrite(term: term, changed: false)
                }
            }
        }
        Stage1MirTerminator.mt_trap(message: _m) => {
            return Stage1MirOptTermRewrite(term: term, changed: false)
        }
    }
    return Stage1MirOptTermRewrite(term: term, changed: false)
}

// ---------------------------------------------------------------- block rewriting

function stage1_mir_opt_block(func: Stage1MirFunc, block_index: integer, mutable st: Stage1MirOptState) -> Stage1MirBlock {
    stage1_mir_opt_reset(st)
    let blk = func.mf_blocks[block_index]
    let mutable out: [Stage1MirInstr] = []
    let mutable ii = 0
    while ii < blk.mb_instrs.length() {
        let orig = blk.mb_instrs[ii]
        when orig is {
            Stage1MirInstr.mi_copy(dst: d, src: s) => {
                let cr = stage1_mir_opt_process_copy(st, d, s)
                when cr.instr is {
                    Option.some(value: ni) => {
                        out.push(ni)
                    }
                    Option.none => { }
                }
            }
            _ => {
                let rw = stage1_mir_opt_rewrite_instr(st, orig)
                let pr = stage1_mir_opt_process_plain(st, rw)
                when pr.instr is {
                    Option.some(value: ni) => {
                        out.push(ni)
                    }
                    Option.none => { }
                }
            }
        }
        ii += 1
    }
    let mutable new_term: Option<Stage1MirTerminator> = Option.none
    when blk.mb_term is {
        Option.some(value: term) => {
            let tr = stage1_mir_opt_rewrite_term(st, term)
            new_term = Option.some(value: tr.term)
        }
        Option.none => { }
    }
    return Stage1MirBlock(mb_label: blk.mb_label, mb_instrs: out, mb_term: new_term)
}

// ---------------------------------------------------------------- dead instruction elimination

function stage1_mir_opt_can_remove_when_dead(instr: Stage1MirInstr, kinds: [Stage1MirKind]) -> boolean {
    when instr is {
        Stage1MirInstr.mi_const_int(dst: _d, value: _v) => {
            return true
        }
        Stage1MirInstr.mi_const_bool(dst: _d, value: _v) => {
            return true
        }
        Stage1MirInstr.mi_const_float_bits(dst: _d, bits: _b) => {
            return true
        }
        Stage1MirInstr.mi_copy(dst: _d, src: _s) => {
            // The verifier guarantees both sides have the same scalar kind;
            // MIR has no reference/aggregate slots, so a scalar copy cannot
            // trap or have side effects.
            return true
        }
        Stage1MirInstr.mi_call(dst: _dst, callee: _c, args: _a) => {
            // MIR has no effect annotations: keep every call, used or not.
            return false
        }
        Stage1MirInstr.mi_convert(dst: _d, src: s, op: op) => {
            // int -> float is pure and non-trapping; float -> int may panic on
            // out-of-range or NaN input in the X backend and must be kept.
            let skc = stage1_mir.kind_code(kinds[s])
            when op is {
                Stage1MirConvertOp.mc_int_to_float => {
                    return skc == 1
                }
                Stage1MirConvertOp.mc_float_to_int => {
                    return false
                }
            }
            return false
        }
        Stage1MirInstr.mi_unary(dst: _d, op: op, src: s) => {
            let kc = stage1_mir.kind_code(kinds[s])
            when op is {
                Stage1MirUnaryOp.mu_not => {
                    return kc == 2
                }
                Stage1MirUnaryOp.mu_pos => {
                    return kc == 1 or kc == 3
                }
                Stage1MirUnaryOp.mu_bitnot => {
                    return kc == 1
                }
                Stage1MirUnaryOp.mu_neg => {
                    // Float negation is non-trapping; int negation can trap on
                    // INT64_MIN, so only float neg may be removed when dead.
                    return kc == 3
                }
            }
            return false
        }
        Stage1MirInstr.mi_binary(dst: _d, op: op, left: l, right: r) => {
            let lc = stage1_mir.kind_code(kinds[l])
            let rc = stage1_mir.kind_code(kinds[r])
            if lc == 1 and rc == 1 then {
                when op is {
                    Stage1MirBinaryOp.mb_eq => { return true }
                    Stage1MirBinaryOp.mb_ne => { return true }
                    Stage1MirBinaryOp.mb_lt => { return true }
                    Stage1MirBinaryOp.mb_le => { return true }
                    Stage1MirBinaryOp.mb_gt => { return true }
                    Stage1MirBinaryOp.mb_ge => { return true }
                    Stage1MirBinaryOp.mb_bitand => { return true }
                    Stage1MirBinaryOp.mb_bitor => { return true }
                    Stage1MirBinaryOp.mb_bitxor => { return true }
                    _ => { return false }
                }
            }
            if lc == 3 and rc == 3 then {
                // Float arithmetic/comparison is IEEE and non-trapping in the
                // X backend; it is never folded, but dead results may go.
                when op is {
                    Stage1MirBinaryOp.mb_add => { return true }
                    Stage1MirBinaryOp.mb_sub => { return true }
                    Stage1MirBinaryOp.mb_mul => { return true }
                    Stage1MirBinaryOp.mb_div => { return true }
                    Stage1MirBinaryOp.mb_eq => { return true }
                    Stage1MirBinaryOp.mb_ne => { return true }
                    Stage1MirBinaryOp.mb_lt => { return true }
                    Stage1MirBinaryOp.mb_le => { return true }
                    Stage1MirBinaryOp.mb_gt => { return true }
                    Stage1MirBinaryOp.mb_ge => { return true }
                    _ => { return false }
                }
            }
            if lc == 2 and rc == 2 then {
                when op is {
                    Stage1MirBinaryOp.mb_bool_and => { return true }
                    Stage1MirBinaryOp.mb_bool_or => { return true }
                    _ => { return false }
                }
            }
            return false
        }
    }
    return false
}

function stage1_mir_opt_mark_uses(blocks: [Stage1MirBlock], nvals: integer) -> [boolean] {
    let mutable used = stage1_mir_opt_bool_list(nvals, false)
    let mutable bi = 0
    while bi < blocks.length() {
        let blk = blocks[bi]
        let mutable ii = 0
        while ii < blk.mb_instrs.length() {
            let uses = stage1_mir.instr_uses(blk.mb_instrs[ii])
            let mutable ui = 0
            while ui < uses.length() {
                let u = uses[ui]
                if u >= 0 and u < nvals then {
                    used[u] = true
                }
                ui += 1
            }
            ii += 1
        }
        when blk.mb_term is {
            Option.some(value: term) => {
                let uses = stage1_mir.term_uses(term)
                let mutable ui = 0
                while ui < uses.length() {
                    let u = uses[ui]
                    if u >= 0 and u < nvals then {
                        used[u] = true
                    }
                    ui += 1
                }
            }
            Option.none => { }
        }
        bi += 1
    }
    return used
}

function stage1_mir_opt_dce(func: Stage1MirFunc, kinds: [Stage1MirKind]) -> Stage1MirFunc {
    let nvals = func.mf_values.length()
    let mutable blocks: [Stage1MirBlock] = []
    let mutable bi = 0
    while bi < func.mf_blocks.length() {
        blocks.push(func.mf_blocks[bi])
        bi += 1
    }
    let mutable changed = true
    while changed {
        changed = false
        let used = stage1_mir_opt_mark_uses(blocks, nvals)
        let mutable next_blocks: [Stage1MirBlock] = []
        let mutable b = 0
        while b < blocks.length() {
            let blk = blocks[b]
            let mutable kept: [Stage1MirInstr] = []
            let mutable ii = 0
            while ii < blk.mb_instrs.length() {
                let instr = blk.mb_instrs[ii]
                let mutable remove = false
                when stage1_mir.instr_def(instr) is {
                    Option.some(value: d) => {
                        if d >= 0 and d < nvals and not used[d] then {
                            if stage1_mir_opt_can_remove_when_dead(instr, kinds) then {
                                remove = true
                            }
                        }
                    }
                    Option.none => { }
                }
                if remove then {
                    changed = true
                } else {
                    kept.push(instr)
                }
                ii += 1
            }
            next_blocks.push(Stage1MirBlock(mb_label: blk.mb_label, mb_instrs: kept, mb_term: blk.mb_term))
            b += 1
        }
        blocks = next_blocks
    }
    return Stage1MirFunc(
        mf_name: func.mf_name,
        mf_params: func.mf_params,
        mf_values: func.mf_values,
        mf_blocks: blocks,
        mf_ret_kind: func.mf_ret_kind)
}

// ---------------------------------------------------------------- unreachable block cleanup

// Remove blocks not reachable from the entry block (block index 0).  The
// verifier treats a block with no predecessors as having an empty must-defined
// entry set, so a block made unreachable by constant branch simplification
// would otherwise reject uses of parameters/values defined elsewhere.  Kept
// blocks retain their original relative order and labels; every jump target
// of a kept block is reachable by construction, so no kept terminator refers
// to a removed label.
function stage1_mir_opt_prune_unreachable(blocks: [Stage1MirBlock]) -> [Stage1MirBlock] {
    let n = blocks.length()
    if n == 0 then {
        return blocks
    }
    let mutable reachable = stage1_mir_opt_bool_list(n, false)
    let mutable stack: [integer] = []
    reachable[0] = true
    stack.push(0)
    while stack.length() > 0 {
        let idx = stack[stack.length() - 1]
        stack.pop()
        when blocks[idx].mb_term is {
            Option.some(value: term) => {
                let targets = stage1_mir.term_targets(term)
                let mutable ti = 0
                while ti < targets.length() {
                    let t = targets[ti]
                    let mutable found = -1
                    let mutable bi = 0
                    while bi < n {
                        if blocks[bi].mb_label == t then {
                            found = bi
                        }
                        bi += 1
                    }
                    if found >= 0 and not reachable[found] then {
                        reachable[found] = true
                        stack.push(found)
                    }
                    ti += 1
                }
            }
            Option.none => { }
        }
    }
    let mutable out: [Stage1MirBlock] = []
    let mutable i = 0
    while i < n {
        if reachable[i] then {
            out.push(blocks[i])
        }
        i += 1
    }
    return out
}

// ---------------------------------------------------------------- jump threading and block merging

function stage1_mir_opt_find_block_label(blocks: [Stage1MirBlock], label: integer) -> integer {
    let mutable i = 0
    while i < blocks.length() {
        if blocks[i].mb_label == label then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_mir_opt_int_list_has(items: [integer], value: integer) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

// Follow a chain of empty jump-only trampoline blocks starting at `start` and
// return the first label whose block is not an empty unconditional jump.  If
// the chain would cycle (or is too long), return `start` unchanged so that the
// pass never oscillates on loop-shaped empty blocks.
function stage1_mir_opt_thread_target(blocks: [Stage1MirBlock], start: integer) -> integer {
    let n = blocks.length()
    let mutable cur = start
    let mutable seen: [integer] = []
    seen.push(start)
    let mutable steps = 0
    while steps < n + 1 {
        let idx = stage1_mir_opt_find_block_label(blocks, cur)
        if idx < 0 then {
            return start
        }
        let blk = blocks[idx]
        if blk.mb_instrs.length() != 0 then {
            return cur
        }
        when blk.mb_term is {
            Option.some(value: term) => {
                when term is {
                    Stage1MirTerminator.mt_jump(target: next) => {
                        if stage1_mir_opt_int_list_has(seen, next) then {
                            return start
                        }
                        seen.push(next)
                        cur = next
                        steps += 1
                    }
                    _ => {
                        return cur
                    }
                }
            }
            Option.none => {
                return cur
            }
        }
    }
    return start
}

// Thread conditional branch edges past empty jump-only blocks (and collapse a
// conditional whose two edges become identical into an unconditional jump).
// Unconditional jumps are threaded only when the source block has real
// instructions: jump-only trampoline chains are preserved so that the
// existing mir_opt_smoke golden dumps keep their block structure; those
// trampolines are instead merged when their predecessor has instructions (see
// stage1_mir_opt_merge_blocks).
function stage1_mir_opt_thread_jumps(blocks: [Stage1MirBlock]) -> [Stage1MirBlock] {
    let mutable out: [Stage1MirBlock] = []
    let mutable bi = 0
    while bi < blocks.length() {
        let blk = blocks[bi]
        let mutable new_term = blk.mb_term
        when blk.mb_term is {
            Option.some(value: term) => {
                when term is {
                    Stage1MirTerminator.mt_jump(target: t) => {
                        if blk.mb_instrs.length() > 0 then {
                            let nt = stage1_mir_opt_thread_target(blocks, t)
                            if nt != t then {
                                new_term = Option.some(value: Stage1MirTerminator.mt_jump(target: nt))
                            }
                        }
                    }
                    Stage1MirTerminator.mt_jump_if_true(cond: c, target: t, fallthrough: f) => {
                        let nt = stage1_mir_opt_thread_target(blocks, t)
                        let nf = stage1_mir_opt_thread_target(blocks, f)
                        if nt == nf then {
                            new_term = Option.some(value: Stage1MirTerminator.mt_jump(target: nt))
                        } else if nt != t or nf != f then {
                            new_term = Option.some(value: Stage1MirTerminator.mt_jump_if_true(cond: c, target: nt, fallthrough: nf))
                        }
                    }
                    Stage1MirTerminator.mt_jump_if_false(cond: c, target: t, fallthrough: f) => {
                        let nt = stage1_mir_opt_thread_target(blocks, t)
                        let nf = stage1_mir_opt_thread_target(blocks, f)
                        if nt == nf then {
                            new_term = Option.some(value: Stage1MirTerminator.mt_jump(target: nt))
                        } else if nt != t or nf != f then {
                            new_term = Option.some(value: Stage1MirTerminator.mt_jump_if_false(cond: c, target: nt, fallthrough: nf))
                        }
                    }
                    _ => { }
                }
            }
            Option.none => { }
        }
        out.push(Stage1MirBlock(mb_label: blk.mb_label, mb_instrs: blk.mb_instrs, mb_term: new_term))
        bi += 1
    }
    return out
}

function stage1_mir_opt_target_occurrences(blocks: [Stage1MirBlock], label: integer) -> integer {
    let mutable total = 0
    let mutable bi = 0
    while bi < blocks.length() {
        when blocks[bi].mb_term is {
            Option.some(value: term) => {
                let targets = stage1_mir.term_targets(term)
                let mutable ti = 0
                while ti < targets.length() {
                    if targets[ti] == label then {
                        total += 1
                    }
                    ti += 1
                }
            }
            Option.none => { }
        }
        bi += 1
    }
    return total
}

// Merge block B into block A when A's terminator is an unconditional jump to
// B and B has exactly one predecessor occurrence (A's jump, and no branch
// edge to B from anywhere else).  A keeps its label, its instructions followed
// by B's instructions, and B's terminator; B is removed and the relative order
// of all remaining blocks is preserved.  Since A's jump was the only reference
// to B's label, no other terminator needs retargeting.  A must have at least
// one instruction and B must not be the entry block (index 0): this keeps
// empty trampoline chains and the entry label intact (matching the golden
// mir_opt_smoke dumps) while still merging real predecessors with their
// single-predecessor successors.
function stage1_mir_opt_merge_once(blocks: [Stage1MirBlock]) -> [Stage1MirBlock] {
    let n = blocks.length()
    if n <= 1 then {
        return blocks
    }
    let mutable a = 0
    while a < n {
        let abl = blocks[a]
        if abl.mb_instrs.length() > 0 then {
            when abl.mb_term is {
                Option.some(value: term) => {
                    when term is {
                        Stage1MirTerminator.mt_jump(target: b_label) => {
                            let b = stage1_mir_opt_find_block_label(blocks, b_label)
                            if b >= 0 and b != a and b != 0 then {
                                when blocks[b].mb_term is {
                                    Option.some(value: b_term) => {
                                        if stage1_mir_opt_target_occurrences(blocks, b_label) == 1 then {
                                            let mutable instrs: [Stage1MirInstr] = []
                                            let mutable ii = 0
                                            while ii < abl.mb_instrs.length() {
                                                instrs.push(abl.mb_instrs[ii])
                                                ii += 1
                                            }
                                            ii = 0
                                            while ii < blocks[b].mb_instrs.length() {
                                                instrs.push(blocks[b].mb_instrs[ii])
                                                ii += 1
                                            }
                                            let merged = Stage1MirBlock(
                                                mb_label: abl.mb_label,
                                                mb_instrs: instrs,
                                                mb_term: Option.some(value: b_term))
                                            let mutable out: [Stage1MirBlock] = []
                                            let mutable i = 0
                                            while i < n {
                                                if i == a then {
                                                    out.push(merged)
                                                } else if i == b then {
                                                    // Removed: its body and terminator now live in A.
                                                } else {
                                                    out.push(blocks[i])
                                                }
                                                i += 1
                                            }
                                            return out
                                        }
                                    }
                                    Option.none => { }
                                }
                            }
                        }
                        _ => { }
                    }
                }
                Option.none => { }
            }
        }
        a += 1
    }
    return blocks
}

function stage1_mir_opt_merge_blocks(blocks: [Stage1MirBlock]) -> [Stage1MirBlock] {
    let mutable cur = blocks
    let mutable changed = true
    while changed {
        changed = false
        let next = stage1_mir_opt_merge_once(cur)
        if next.length() != cur.length() then {
            changed = true
            cur = next
        }
    }
    return cur
}

// ---------------------------------------------------------------- strength reduction

function stage1_mir_opt_is_pow2(d: integer) -> boolean {
    if d < 2 then {
        return false
    }
    return (d & (d - 1)) == 0
}

function stage1_mir_opt_pow2_log2(d: integer) -> integer {
    let mutable k = 0
    let mutable v = d
    while v > 1 {
        v = v >> 1
        k += 1
    }
    return k
}

function stage1_mir_opt_new_int_value(mutable values: [Stage1MirValue]) -> integer {
    let id = values.length()
    values.push(Stage1MirValue(mv_id: id, mv_kind: Stage1MirKind.mk_int))
    return id
}

// x / d with d = 2^k (k in 1..62) as arithmetic shifts.  bias = (x >> 63) &
// (d - 1) rounds negative non-multiples toward zero; x + bias cannot overflow
// (x >= 0 adds 0, x < 0 adds at most 2^62 - 1 and stays <= 2^62 - 2), so the
// checked add never traps.  Negative divisors compute q = x / d and negate
// (|q| <= 2^62, so the neg cannot trap).
function stage1_mir_opt_expand_div_pow2(mutable values: [Stage1MirValue], dst: integer, x: integer, d: integer, k: integer, negative: boolean) -> [Stage1MirInstr] {
    let mutable out: [Stage1MirInstr] = []
    let c63 = stage1_mir_opt_new_int_value(values)
    let t_sign = stage1_mir_opt_new_int_value(values)
    let c_mask = stage1_mir_opt_new_int_value(values)
    let t_bias = stage1_mir_opt_new_int_value(values)
    let t_sum = stage1_mir_opt_new_int_value(values)
    let c_k = stage1_mir_opt_new_int_value(values)
    out.push(Stage1MirInstr.mi_const_int(dst: c63, value: 63))
    out.push(Stage1MirInstr.mi_binary(dst: t_sign, op: Stage1MirBinaryOp.mb_shr, left: x, right: c63))
    out.push(Stage1MirInstr.mi_const_int(dst: c_mask, value: d - 1))
    out.push(Stage1MirInstr.mi_binary(dst: t_bias, op: Stage1MirBinaryOp.mb_bitand, left: t_sign, right: c_mask))
    out.push(Stage1MirInstr.mi_binary(dst: t_sum, op: Stage1MirBinaryOp.mb_add, left: x, right: t_bias))
    out.push(Stage1MirInstr.mi_const_int(dst: c_k, value: k))
    if negative then {
        let t_q = stage1_mir_opt_new_int_value(values)
        out.push(Stage1MirInstr.mi_binary(dst: t_q, op: Stage1MirBinaryOp.mb_shr, left: t_sum, right: c_k))
        out.push(Stage1MirInstr.mi_unary(dst: dst, op: Stage1MirUnaryOp.mu_neg, src: t_q))
    } else {
        out.push(Stage1MirInstr.mi_binary(dst: dst, op: Stage1MirBinaryOp.mb_shr, left: t_sum, right: c_k))
    }
    return out
}

// x % d with |d| = 2^k: bias = (x >> 63) & (d - 1);
// r = ((x + bias) & (d - 1)) - bias.  Both the checked add and the checked
// sub are provably overflow-free for all int64 x.
function stage1_mir_opt_expand_rem_pow2(mutable values: [Stage1MirValue], dst: integer, x: integer, d: integer) -> [Stage1MirInstr] {
    let mutable out: [Stage1MirInstr] = []
    let c63 = stage1_mir_opt_new_int_value(values)
    let t_sign = stage1_mir_opt_new_int_value(values)
    let c_mask = stage1_mir_opt_new_int_value(values)
    let t_bias = stage1_mir_opt_new_int_value(values)
    let t_sum = stage1_mir_opt_new_int_value(values)
    let t_low = stage1_mir_opt_new_int_value(values)
    out.push(Stage1MirInstr.mi_const_int(dst: c63, value: 63))
    out.push(Stage1MirInstr.mi_binary(dst: t_sign, op: Stage1MirBinaryOp.mb_shr, left: x, right: c63))
    out.push(Stage1MirInstr.mi_const_int(dst: c_mask, value: d - 1))
    out.push(Stage1MirInstr.mi_binary(dst: t_bias, op: Stage1MirBinaryOp.mb_bitand, left: t_sign, right: c_mask))
    out.push(Stage1MirInstr.mi_binary(dst: t_sum, op: Stage1MirBinaryOp.mb_add, left: x, right: t_bias))
    out.push(Stage1MirInstr.mi_binary(dst: t_low, op: Stage1MirBinaryOp.mb_bitand, left: t_sum, right: c_mask))
    out.push(Stage1MirInstr.mi_binary(dst: dst, op: Stage1MirBinaryOp.mb_sub, left: t_low, right: t_bias))
    return out
}

// Strength reduction pass over a MIR function:
//   - non-constant int `x / d` and `x % d` for d = +/-2^k (k in 1..62;
//     -1 and INT64_MIN excluded) become non-trapping shift/mask/add/sub
//     sequences with fresh int temporaries appended to the value table;
//   - non-constant int `x * 2` becomes `x + x` (checked add traps exactly when
//     checked mul by 2 overflows, so trap behavior is preserved).
// Checked `x * 2^k` for k > 1 is deliberately NOT rewritten to `shl`: shl
// wraps on overflow while checked mul traps.
function stage1_mir_opt_strength_reduce_func(func: Stage1MirFunc) -> Stage1MirFunc {
    let nvals = func.mf_values.length()
    let mutable values = stage1_mir_opt_copy_values(func.mf_values)
    let kinds = stage1_mir_opt_kinds_of(values)
    let mutable is_param = stage1_mir_opt_bool_list(nvals, false)
    let mutable def_counts = stage1_mir_opt_int_list(nvals, 0)
    let mutable pi = 0
    while pi < func.mf_params.length() {
        let pv = func.mf_params[pi].mp_value
        if pv >= 0 and pv < nvals then {
            is_param[pv] = true
            def_counts[pv] += 1
        }
        pi += 1
    }
    let mutable bi = 0
    while bi < func.mf_blocks.length() {
        let blk = func.mf_blocks[bi]
        let mutable ii = 0
        while ii < blk.mb_instrs.length() {
            when stage1_mir.instr_def(blk.mb_instrs[ii]) is {
                Option.some(value: d) => {
                    if d >= 0 and d < nvals then {
                        def_counts[d] += 1
                    }
                }
                Option.none => { }
            }
            ii += 1
        }
        bi += 1
    }
    let mutable ghas = stage1_mir_opt_bool_list(nvals, false)
    let mutable gconst = stage1_mir_opt_int_list(nvals, 0)
    bi = 0
    while bi < func.mf_blocks.length() {
        let blk = func.mf_blocks[bi]
        let mutable ii = 0
        while ii < blk.mb_instrs.length() {
            when blk.mb_instrs[ii] is {
                Stage1MirInstr.mi_const_int(dst: d, value: v) => {
                    if d >= 0 and d < nvals and def_counts[d] == 1 then {
                        ghas[d] = true
                        gconst[d] = v
                    }
                }
                _ => { }
            }
            ii += 1
        }
        bi += 1
    }
    let mutable changed = false
    let mutable new_blocks: [Stage1MirBlock] = []
    bi = 0
    while bi < func.mf_blocks.length() {
        let blk = func.mf_blocks[bi]
        let mutable local_const: {integer: integer} = {}
        let mutable out: [Stage1MirInstr] = []
        let mutable ii = 0
        while ii < blk.mb_instrs.length() {
            let instr = blk.mb_instrs[ii]
            let mutable handled = false
            let mutable is_const = false
            when instr is {
                Stage1MirInstr.mi_const_int(dst: d, value: v) => {
                    maps.set(local_const, d, v)
                    is_const = true
                }
                _ => { }
            }
            if not is_const then {
                when instr is {
                    Stage1MirInstr.mi_binary(dst: d, op: op, left: l, right: r) => {
                        let kd = stage1_mir.kind_code(kinds[d])
                        let kl = stage1_mir.kind_code(kinds[l])
                        let kr = stage1_mir.kind_code(kinds[r])
                        if kd == 1 and kl == 1 and kr == 1 then {
                            let lknown = maps.contains_key(local_const, l) or ghas[l]
                            let mutable rknown = false
                            let mutable rv = 0
                            when maps.get(local_const, r) is {
                                Option.some(value: cv) => { rknown = true; rv = cv }
                                Option.none => {
                                    if ghas[r] then {
                                        rknown = true
                                        rv = gconst[r]
                                    }
                                }
                            }
                            if not lknown and rknown then {
                                when op is {
                                    Stage1MirBinaryOp.mb_div => {
                                        if rv >= 2 and stage1_mir_opt_is_pow2(rv) then {
                                            let k = stage1_mir_opt_pow2_log2(rv)
                                            let seq = stage1_mir_opt_expand_div_pow2(values, d, l, rv, k, false)
                                            let mutable si = 0
                                            while si < seq.length() {
                                                out.push(seq[si])
                                                si += 1
                                            }
                                            handled = true
                                            changed = true
                                        } else if rv <= -2 then {
                                            if rv != stage1_mir_opt_int64_min() then {
                                                let ad = -rv
                                                if stage1_mir_opt_is_pow2(ad) then {
                                                    let k = stage1_mir_opt_pow2_log2(ad)
                                                    let seq = stage1_mir_opt_expand_div_pow2(values, d, l, ad, k, true)
                                                    let mutable si = 0
                                                    while si < seq.length() {
                                                        out.push(seq[si])
                                                        si += 1
                                                    }
                                                    handled = true
                                                    changed = true
                                                }
                                            }
                                        }
                                    }
                                    Stage1MirBinaryOp.mb_rem => {
                                        if rv >= 2 and stage1_mir_opt_is_pow2(rv) then {
                                            let seq = stage1_mir_opt_expand_rem_pow2(values, d, l, rv)
                                            let mutable si = 0
                                            while si < seq.length() {
                                                out.push(seq[si])
                                                si += 1
                                            }
                                            handled = true
                                            changed = true
                                        } else if rv <= -2 then {
                                            if rv != stage1_mir_opt_int64_min() then {
                                                let ad = -rv
                                                if stage1_mir_opt_is_pow2(ad) then {
                                                    let seq = stage1_mir_opt_expand_rem_pow2(values, d, l, ad)
                                                    let mutable si = 0
                                                    while si < seq.length() {
                                                        out.push(seq[si])
                                                        si += 1
                                                    }
                                                    handled = true
                                                    changed = true
                                                }
                                            }
                                        }
                                    }
                                    Stage1MirBinaryOp.mb_mul => {
                                        if rv == 2 then {
                                            out.push(Stage1MirInstr.mi_binary(dst: d, op: Stage1MirBinaryOp.mb_add, left: l, right: l))
                                            handled = true
                                            changed = true
                                        }
                                    }
                                    _ => { }
                                }
                            }
                        }
                    }
                    _ => { }
                }
                if not handled then {
                    out.push(instr)
                }
                when stage1_mir.instr_def(instr) is {
                    Option.some(value: d) => { maps.remove(local_const, d) }
                    Option.none => { }
                }
            } else {
                out.push(instr)
            }
            ii += 1
        }
        new_blocks.push(Stage1MirBlock(mb_label: blk.mb_label, mb_instrs: out, mb_term: blk.mb_term))
        bi += 1
    }
    if not changed then {
        return func
    }
    return Stage1MirFunc(
        mf_name: func.mf_name,
        mf_params: func.mf_params,
        mf_values: values,
        mf_blocks: new_blocks,
        mf_ret_kind: func.mf_ret_kind)
}

// ---------------------------------------------------------------- loop-invariant code motion

record Stage1MirOptLoop {
    ml_header: integer,
    ml_blocks: [boolean],
    ml_size: integer,
}

function stage1_mir_opt_licm_dominators(preds: [[integer]]) -> [[boolean]] {
    let n = preds.length()
    let mutable dom: [[boolean]] = []
    let mutable b = 0
    while b < n {
        if b == 0 then {
            let mutable row = stage1_mir_opt_bool_list(n, false)
            row[0] = true
            dom.push(row)
        } else {
            dom.push(stage1_mir_opt_bool_list(n, true))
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
            let mutable row = stage1_mir_opt_bool_list(n, true)
            let p_list = preds[b]
            if p_list.length() == 0 then {
                row = stage1_mir_opt_bool_list(n, false)
            } else {
                let first_row = dom[p_list[0]]
                let mutable j = 0
                while j < n {
                    row[j] = first_row[j]
                    j += 1
                }
                let mutable pi = 1
                while pi < p_list.length() {
                    let prow = dom[p_list[pi]]
                    j = 0
                    while j < n {
                        row[j] = row[j] and prow[j]
                        j += 1
                    }
                    pi += 1
                }
                row[b] = true
            }
            let old_row = dom[b]
            let mutable same = true
            let mutable j2 = 0
            while j2 < n {
                if row[j2] != old_row[j2] then {
                    same = false
                }
                j2 += 1
            }
            if not same then {
                dom[b] = row
                changed = true
            }
            b += 1
        }
        iter += 1
    }
    return dom
}

// Hoists pure, provably non-trapping instructions (DCE predicate; never
// copies or calls) whose destination has exactly one definition in the whole
// function (and is not a parameter), whose operands are either loop-invariant
// (no definition in the loop) or defined by instructions already hoisted in
// this pass, into the unique outside predecessor (preheader) of the loop
// header.  Requires the loop to be reducible (every loop block dominated by
// the header) and the header to have exactly one outside predecessor that
// dominates it.  Speculative execution on paths through the preheader that
// skip the loop is safe because hoisted instructions cannot trap or have side
// effects.  The MIR must-defined rule guarantees every use of a single-def
// value is dominated by that definition, so hoisting the definition to the
// preheader (which dominates the header and every loop block) keeps every use
// valid.  Runs to a bounded fixed point (8 rounds).
function stage1_mir_opt_licm_func(func: Stage1MirFunc) -> Stage1MirFunc {
    let n = func.mf_blocks.length()
    if n < 2 then {
        return func
    }
    let nvals = func.mf_values.length()
    let kinds = stage1_mir_opt_kinds_of(func.mf_values)
    let mutable label_index: {integer: integer} = {}
    let mutable bi = 0
    while bi < n {
        maps.set(label_index, func.mf_blocks[bi].mb_label, bi)
        bi += 1
    }
    let mutable succs: [[integer]] = []
    let mutable preds: [[integer]] = []
    bi = 0
    while bi < n {
        succs.push([])
        preds.push([])
        bi += 1
    }
    bi = 0
    while bi < n {
        when func.mf_blocks[bi].mb_term is {
            Option.some(value: term) => {
                let targets = stage1_mir.term_targets(term)
                let mutable ti = 0
                while ti < targets.length() {
                    when maps.get(label_index, targets[ti]) is {
                        Option.some(value: t) => {
                            let mutable srow = succs[bi]
                            if not stage1_mir_opt_int_list_has(srow, t) then {
                                srow.push(t)
                                succs[bi] = srow
                                let mutable prow = preds[t]
                                prow.push(bi)
                                preds[t] = prow
                            }
                        }
                        Option.none => { }
                    }
                    ti += 1
                }
            }
            Option.none => { }
        }
        bi += 1
    }
    let dom = stage1_mir_opt_licm_dominators(preds)
    let mutable loops: [Stage1MirOptLoop] = []
    let mutable u = 0
    while u < n {
        let srow = succs[u]
        let mutable si = 0
        while si < srow.length() {
            let h = srow[si]
            if dom[u][h] then {
                let mutable in_loop = stage1_mir_opt_bool_list(n, false)
                in_loop[h] = true
                let mutable stack: [integer] = []
                if not in_loop[u] then {
                    in_loop[u] = true
                    stack.push(u)
                }
                while stack.length() > 0 {
                    let b = stack[stack.length() - 1]
                    stack.pop()
                    let prow = preds[b]
                    let mutable pi = 0
                    while pi < prow.length() {
                        let p = prow[pi]
                        if not in_loop[p] then {
                            in_loop[p] = true
                            stack.push(p)
                        }
                        pi += 1
                    }
                }
                let mutable found = -1
                let mutable li = 0
                while li < loops.length() {
                    if loops[li].ml_header == h then {
                        found = li
                    }
                    li += 1
                }
                if found >= 0 then {
                    let old = loops[found].ml_blocks
                    let mutable merged = stage1_mir_opt_bool_list(n, false)
                    let mutable size = 0
                    let mutable k = 0
                    while k < n {
                        if old[k] or in_loop[k] then {
                            merged[k] = true
                            size += 1
                        }
                        k += 1
                    }
                    loops[found] = Stage1MirOptLoop(ml_header: h, ml_blocks: merged, ml_size: size)
                } else {
                    let mutable size = 0
                    let mutable k = 0
                    while k < n {
                        if in_loop[k] then {
                            size += 1
                        }
                        k += 1
                    }
                    loops.push(Stage1MirOptLoop(ml_header: h, ml_blocks: in_loop, ml_size: size))
                }
            }
            si += 1
        }
        u += 1
    }
    if loops.length() == 0 then {
        return func
    }
    let mutable a = 1
    while a < loops.length() {
        let cur = loops[a]
        let mutable b = a - 1
        while b >= 0 and (loops[b].ml_size > cur.ml_size or (loops[b].ml_size == cur.ml_size and loops[b].ml_header > cur.ml_header)) {
            loops[b + 1] = loops[b]
            b -= 1
        }
        loops[b + 1] = cur
        a += 1
    }
    let mutable is_param = stage1_mir_opt_bool_list(nvals, false)
    let mutable total_defs = stage1_mir_opt_int_list(nvals, 0)
    let mutable pi = 0
    while pi < func.mf_params.length() {
        let pv = func.mf_params[pi].mp_value
        if pv >= 0 and pv < nvals then {
            is_param[pv] = true
            total_defs[pv] += 1
        }
        pi += 1
    }
    bi = 0
    while bi < n {
        let blk = func.mf_blocks[bi]
        let mutable ii = 0
        while ii < blk.mb_instrs.length() {
            when stage1_mir.instr_def(blk.mb_instrs[ii]) is {
                Option.some(value: d) => {
                    if d >= 0 and d < nvals then {
                        total_defs[d] += 1
                    }
                }
                Option.none => { }
            }
            ii += 1
        }
        bi += 1
    }
    let mutable blocks: [Stage1MirBlock] = []
    bi = 0
    while bi < n {
        blocks.push(func.mf_blocks[bi])
        bi += 1
    }
    let mutable any_changed = false
    let mutable round = 0
    let mutable keep = true
    while keep and round < 8 {
        round += 1
        let mutable changed_this = false
        let mutable li = 0
        while li < loops.length() {
            let lp = loops[li]
            let h = lp.ml_header
            let mutable reducible = true
            let mutable k = 0
            while k < n {
                if lp.ml_blocks[k] and not dom[k][h] then {
                    reducible = false
                }
                k += 1
            }
            let mutable outside_count = 0
            let mutable preheader = -1
            let prow = preds[h]
            let mutable pi2 = 0
            while pi2 < prow.length() {
                let p = prow[pi2]
                if not lp.ml_blocks[p] then {
                    outside_count += 1
                    preheader = p
                }
                pi2 += 1
            }
            if reducible and outside_count == 1 and preheader >= 0 and dom[h][preheader] then {
                let mutable loop_defs = stage1_mir_opt_int_list(nvals, 0)
                k = 0
                while k < n {
                    if lp.ml_blocks[k] then {
                        let blk = blocks[k]
                        let mutable ii = 0
                        while ii < blk.mb_instrs.length() {
                            when stage1_mir.instr_def(blk.mb_instrs[ii]) is {
                                Option.some(value: d) => {
                                    if d >= 0 and d < nvals then {
                                        loop_defs[d] += 1
                                    }
                                }
                                Option.none => { }
                            }
                            ii += 1
                        }
                    }
                    k += 1
                }
                let mutable hoisted: [Stage1MirInstr] = []
                let mutable hoisted_vals = stage1_mir_opt_bool_list(nvals, false)
                k = 0
                while k < n {
                    if lp.ml_blocks[k] then {
                        let blk = blocks[k]
                        let mutable kept: [Stage1MirInstr] = []
                        let mutable ii = 0
                        while ii < blk.mb_instrs.length() {
                            let instr = blk.mb_instrs[ii]
                            let mutable ok = false
                            when instr is {
                                Stage1MirInstr.mi_copy(dst: _d, src: _s) => { ok = false }
                                Stage1MirInstr.mi_call(dst: _dst, callee: _c, args: _a) => { ok = false }
                                _ => {
                                    if stage1_mir_opt_can_remove_when_dead(instr, kinds) then {
                                        ok = true
                                    }
                                }
                            }
                            if ok then {
                                when stage1_mir.instr_def(instr) is {
                                    Option.some(value: d) => {
                                        if d < 0 or d >= nvals or is_param[d] or total_defs[d] != 1 or loop_defs[d] != 1 then {
                                            ok = false
                                        } else {
                                            let uses = stage1_mir.instr_uses(instr)
                                            let mutable ui = 0
                                            while ui < uses.length() {
                                                let uval = uses[ui]
                                                if uval < 0 or uval >= nvals then {
                                                    ok = false
                                                } else if loop_defs[uval] > 0 and not hoisted_vals[uval] then {
                                                    ok = false
                                                }
                                                ui += 1
                                            }
                                        }
                                    }
                                    Option.none => { ok = false }
                                }
                            }
                            if ok then {
                                when stage1_mir.instr_def(instr) is {
                                    Option.some(value: d) => {
                                        hoisted_vals[d] = true
                                        loop_defs[d] = 0
                                    }
                                    Option.none => { }
                                }
                                hoisted.push(instr)
                                changed_this = true
                            } else {
                                kept.push(instr)
                            }
                            ii += 1
                        }
                        blocks[k] = Stage1MirBlock(mb_label: blk.mb_label, mb_instrs: kept, mb_term: blk.mb_term)
                    }
                    k += 1
                }
                if hoisted.length() > 0 then {
                    let pblk = blocks[preheader]
                    let mutable p_instrs: [Stage1MirInstr] = []
                    let mutable pi3 = 0
                    while pi3 < pblk.mb_instrs.length() {
                        p_instrs.push(pblk.mb_instrs[pi3])
                        pi3 += 1
                    }
                    let mutable hi = 0
                    while hi < hoisted.length() {
                        p_instrs.push(hoisted[hi])
                        hi += 1
                    }
                    blocks[preheader] = Stage1MirBlock(mb_label: pblk.mb_label, mb_instrs: p_instrs, mb_term: pblk.mb_term)
                    any_changed = true
                }
            }
            li += 1
        }
        if not changed_this then {
            keep = false
        }
    }
    if not any_changed then {
        return func
    }
    return Stage1MirFunc(
        mf_name: func.mf_name,
        mf_params: func.mf_params,
        mf_values: func.mf_values,
        mf_blocks: blocks,
        mf_ret_kind: func.mf_ret_kind)
}

// ---------------------------------------------------------------- small-function inlining

record Stage1MirOptInlineFunc {
    ifn_func: Stage1MirFunc,
    ifn_inlined: integer,
}

record Stage1MirOptInlinePass {
    ip_program: Stage1MirProgram,
    ip_inlined: integer,
}

function stage1_mir_opt_inline_max_instrs() -> integer {
    return 6
}

function stage1_mir_opt_inline_max_call_sites() -> integer {
    return 4
}

function stage1_mir_opt_total_call_sites(prog: Stage1MirProgram) -> integer {
    let mutable count = 0
    let mutable fi = 0
    while fi < prog.mir_functions.length() {
        let f = prog.mir_functions[fi]
        let mutable bi = 0
        while bi < f.mf_blocks.length() {
            let blk = f.mf_blocks[bi]
            let mutable ii = 0
            while ii < blk.mb_instrs.length() {
                when blk.mb_instrs[ii] is {
                    Stage1MirInstr.mi_call(dst: _d, callee: _c, args: _a) => { count += 1 }
                    _ => { }
                }
                ii += 1
            }
            bi += 1
        }
        fi += 1
    }
    return count
}

function stage1_mir_opt_call_site_counts(prog: Stage1MirProgram) -> {string: integer} {
    let mutable counts: {string: integer} = {}
    let mutable fi = 0
    while fi < prog.mir_functions.length() {
        let f = prog.mir_functions[fi]
        let mutable bi = 0
        while bi < f.mf_blocks.length() {
            let blk = f.mf_blocks[bi]
            let mutable ii = 0
            while ii < blk.mb_instrs.length() {
                when blk.mb_instrs[ii] is {
                    Stage1MirInstr.mi_call(dst: _d, callee: c, args: _a) => {
                        let mutable n = 0
                        when maps.get(counts, c) is {
                            Option.some(value: existing) => { n = existing }
                            Option.none => { }
                        }
                        maps.set(counts, c, n + 1)
                    }
                    _ => { }
                }
                ii += 1
            }
            bi += 1
        }
        fi += 1
    }
    return counts
}

function stage1_mir_opt_call_count(counts: {string: integer}, name: string) -> integer {
    when maps.get(counts, name) is {
        Option.some(value: n) => { return n }
        Option.none => { }
    }
    return 0
}

function stage1_mir_opt_callee_eligible(callee: Stage1MirFunc, call_sites: integer) -> boolean {
    if call_sites < 1 or call_sites > stage1_mir_opt_inline_max_call_sites() then {
        return false
    }
    if callee.mf_blocks.length() != 1 then {
        return false
    }
    if not stage1_mir.kind_is_value(callee.mf_ret_kind) then {
        return false
    }
    let blk = callee.mf_blocks[0]
    if blk.mb_instrs.length() > stage1_mir_opt_inline_max_instrs() then {
        return false
    }
    let mutable ret_ok = false
    when blk.mb_term is {
        Option.some(value: term) => {
            when term is {
                Stage1MirTerminator.mt_return(value: rv) => {
                    when rv is {
                        Option.some(value: _v) => { ret_ok = true }
                        Option.none => { }
                    }
                }
                _ => { }
            }
        }
        Option.none => { }
    }
    if not ret_ok then {
        return false
    }
    let mutable ii = 0
    while ii < blk.mb_instrs.length() {
        when blk.mb_instrs[ii] is {
            Stage1MirInstr.mi_call(dst: _d, callee: _c, args: _a) => { return false }
            _ => { }
        }
        ii += 1
    }
    return true
}

function stage1_mir_opt_map_instr(instr: Stage1MirInstr, base: integer) -> Stage1MirInstr {
    when instr is {
        Stage1MirInstr.mi_const_int(dst: d, value: v) => {
            return Stage1MirInstr.mi_const_int(dst: base + d, value: v)
        }
        Stage1MirInstr.mi_const_bool(dst: d, value: v) => {
            return Stage1MirInstr.mi_const_bool(dst: base + d, value: v)
        }
        Stage1MirInstr.mi_const_float_bits(dst: d, bits: b) => {
            return Stage1MirInstr.mi_const_float_bits(dst: base + d, bits: b)
        }
        Stage1MirInstr.mi_copy(dst: d, src: s) => {
            return Stage1MirInstr.mi_copy(dst: base + d, src: base + s)
        }
        Stage1MirInstr.mi_unary(dst: d, op: op, src: s) => {
            return Stage1MirInstr.mi_unary(dst: base + d, op: op, src: base + s)
        }
        Stage1MirInstr.mi_binary(dst: d, op: op, left: l, right: r) => {
            return Stage1MirInstr.mi_binary(dst: base + d, op: op, left: base + l, right: base + r)
        }
        Stage1MirInstr.mi_convert(dst: d, src: s, op: op) => {
            return Stage1MirInstr.mi_convert(dst: base + d, src: base + s, op: op)
        }
        Stage1MirInstr.mi_call(dst: _dst, callee: _c, args: _a) => {
            return instr
        }
    }
    return instr
}

function stage1_mir_opt_find_callee(callees: [Stage1MirFunc], name: string) -> Option<Stage1MirFunc> {
    let mutable i = 0
    while i < callees.length() {
        if callees[i].mf_name == name then {
            return Option.some(value: callees[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_mir_opt_inline_func(func: Stage1MirFunc, callees: [Stage1MirFunc], counts: {string: integer}) -> Stage1MirOptInlineFunc {
    let mutable values = stage1_mir_opt_copy_values(func.mf_values)
    let mutable inlined = 0
    let mutable new_blocks: [Stage1MirBlock] = []
    let mutable bi = 0
    while bi < func.mf_blocks.length() {
        let blk = func.mf_blocks[bi]
        let mutable new_instrs: [Stage1MirInstr] = []
        let mutable ii = 0
        while ii < blk.mb_instrs.length() {
            let instr = blk.mb_instrs[ii]
            let mutable handled = false
            when instr is {
                Stage1MirInstr.mi_call(dst: dst, callee: callee_name, args: args) => {
                    let mutable dst_ok = false
                    let mutable dst_id = 0
                    when dst is {
                        Option.some(value: d) => { dst_ok = true; dst_id = d }
                        Option.none => { }
                    }
                    if dst_ok then {
                        when stage1_mir_opt_find_callee(callees, callee_name) is {
                            Option.some(value: callee) => {
                                let cs = stage1_mir_opt_call_count(counts, callee_name)
                                if stage1_mir_opt_callee_eligible(callee, cs) and args.length() == callee.mf_params.length() then {
                                    let callee_nvals = callee.mf_values.length()
                                    let base = values.length()
                                    let mutable callee_kinds: [Stage1MirKind] = []
                                    let mutable ki = 0
                                    while ki < callee_nvals {
                                        callee_kinds.push(Stage1MirKind.mk_unknown)
                                        ki += 1
                                    }
                                    ki = 0
                                    while ki < callee_nvals {
                                        let v = callee.mf_values[ki]
                                        if v.mv_id >= 0 and v.mv_id < callee_nvals then {
                                            callee_kinds[v.mv_id] = v.mv_kind
                                        }
                                        ki += 1
                                    }
                                    ki = 0
                                    while ki < callee_nvals {
                                        values.push(Stage1MirValue(mv_id: base + ki, mv_kind: callee_kinds[ki]))
                                        ki += 1
                                    }
                                    let mutable pi = 0
                                    while pi < callee.mf_params.length() {
                                        let pv = callee.mf_params[pi].mp_value
                                        new_instrs.push(Stage1MirInstr.mi_copy(dst: base + pv, src: args[pi]))
                                        pi += 1
                                    }
                                    let cblk = callee.mf_blocks[0]
                                    let mutable ci = 0
                                    while ci < cblk.mb_instrs.length() {
                                        new_instrs.push(stage1_mir_opt_map_instr(cblk.mb_instrs[ci], base))
                                        ci += 1
                                    }
                                    let mutable ret_val = -1
                                    when cblk.mb_term is {
                                        Option.some(value: term) => {
                                            when term is {
                                                Stage1MirTerminator.mt_return(value: rv) => {
                                                    when rv is {
                                                        Option.some(value: v) => { ret_val = v }
                                                        Option.none => { }
                                                    }
                                                }
                                                _ => { }
                                            }
                                        }
                                        Option.none => { }
                                    }
                                    if ret_val >= 0 then {
                                        new_instrs.push(Stage1MirInstr.mi_copy(dst: dst_id, src: base + ret_val))
                                        inlined += 1
                                        handled = true
                                    }
                                }
                            }
                            Option.none => { }
                        }
                    }
                }
                _ => { }
            }
            if not handled then {
                new_instrs.push(instr)
            }
            ii += 1
        }
        new_blocks.push(Stage1MirBlock(mb_label: blk.mb_label, mb_instrs: new_instrs, mb_term: blk.mb_term))
        bi += 1
    }
    let out = Stage1MirFunc(
        mf_name: func.mf_name,
        mf_params: func.mf_params,
        mf_values: values,
        mf_blocks: new_blocks,
        mf_ret_kind: func.mf_ret_kind)
    return Stage1MirOptInlineFunc(ifn_func: out, ifn_inlined: inlined)
}

function stage1_mir_opt_inline_program_once(prog: Stage1MirProgram) -> Stage1MirOptInlinePass {
    let counts = stage1_mir_opt_call_site_counts(prog)
    let mutable new_funcs: [Stage1MirFunc] = []
    let mutable total = 0
    let mutable fi = 0
    while fi < prog.mir_functions.length() {
        let r = stage1_mir_opt_inline_func(prog.mir_functions[fi], prog.mir_functions, counts)
        new_funcs.push(r.ifn_func)
        total += r.ifn_inlined
        fi += 1
    }
    return Stage1MirOptInlinePass(
        ip_program: Stage1MirProgram(mir_functions: new_funcs, mir_main: prog.mir_main),
        ip_inlined: total)
}

// ---------------------------------------------------------------- program optimization

function stage1_mir_opt_round_limit(func: Stage1MirFunc) -> integer {
    let mutable count = func.mf_blocks.length() + 16
    let mutable bi = 0
    while bi < func.mf_blocks.length() {
        count += func.mf_blocks[bi].mb_instrs.length()
        bi += 1
    }
    return count
}

function stage1_mir_opt_function_round(func: Stage1MirFunc) -> Stage1MirFunc {
    let values = stage1_mir_opt_copy_values(func.mf_values)
    let params = stage1_mir_opt_copy_params(func.mf_params)
    let nvals = values.length()
    let kinds = stage1_mir_opt_kinds_of(values)

    // Values with exactly one definition instruction (not counting parameter
    // entry definitions) that define an int/bool constant are invariant at
    // every use: the MIR verifier's must-defined analysis guarantees every use
    // is dominated by that single definition.
    let mutable is_param = stage1_mir_opt_bool_list(nvals, false)
    let mutable def_counts = stage1_mir_opt_int_list(nvals, 0)
    let mutable pi = 0
    while pi < params.length() {
        let pv = params[pi].mp_value
        if pv >= 0 and pv < nvals then {
            is_param[pv] = true
            def_counts[pv] += 1
        }
        pi += 1
    }
    // For a value whose sole definition is a copy, remember its copy source.
    // Values with any other sole definition keep -1.
    let mutable copy_src = stage1_mir_opt_int_list(nvals, -1)
    let mutable bi = 0
    while bi < func.mf_blocks.length() {
        let blk = func.mf_blocks[bi]
        let mutable ii = 0
        while ii < blk.mb_instrs.length() {
            let instr = blk.mb_instrs[ii]
            when stage1_mir.instr_def(instr) is {
                Option.some(value: d) => {
                    if d >= 0 and d < nvals then {
                        def_counts[d] += 1
                        when instr is {
                            Stage1MirInstr.mi_copy(dst: cd, src: cs) => {
                                if cd == d and copy_src[d] < 0 then {
                                    copy_src[d] = cs
                                }
                            }
                            _ => { }
                        }
                    }
                }
                Option.none => { }
            }
            ii += 1
        }
        bi += 1
    }
    let mutable gkind = stage1_mir_opt_int_list(nvals, 0)
    let mutable gint = stage1_mir_opt_int_list(nvals, 0)
    let mutable gbool = stage1_mir_opt_bool_list(nvals, false)
    bi = 0
    while bi < func.mf_blocks.length() {
        let blk = func.mf_blocks[bi]
        let mutable ii = 0
        while ii < blk.mb_instrs.length() {
            when blk.mb_instrs[ii] is {
                Stage1MirInstr.mi_const_int(dst: d, value: v) => {
                    if d >= 0 and d < nvals and def_counts[d] == 1 then {
                        gkind[d] = 1
                        gint[d] = v
                    }
                }
                Stage1MirInstr.mi_const_bool(dst: d, value: b) => {
                    if d >= 0 and d < nvals and def_counts[d] == 1 then {
                        gkind[d] = 2
                        gbool[d] = b
                    }
                }
                Stage1MirInstr.mi_const_float_bits(dst: d, bits: b) => {
                    if d >= 0 and d < nvals and def_counts[d] == 1 then {
                        gkind[d] = 3
                        gint[d] = b
                    }
                }
                _ => { }
            }
            ii += 1
        }
        bi += 1
    }

    // Cross-block copy propagation, restricted to a sound dominance-safe
    // case: the destination has exactly one definition, that definition is a
    // copy, and the copy source is a non-parameter value whose own single
    // definition is not itself a copy.  Both values are therefore immutable
    // after their dominating definitions, so every use of the destination can
    // be rewritten to the source.  Copies of parameters and copy chains stay
    // block-local (the existing mir_opt_smoke cross_copy golden dump pins the
    // parameter case).
    let mutable galias = stage1_mir_opt_int_list(nvals, -1)
    let mutable gi = 0
    while gi < nvals {
        if not is_param[gi] and def_counts[gi] == 1 then {
            let s = copy_src[gi]
            if s >= 0 and s < nvals and s != gi and not is_param[s] and def_counts[s] == 1 and copy_src[s] < 0 then {
                galias[gi] = s
            }
        }
        gi += 1
    }

    let mutable st = stage1_mir_opt_new_state(kinds, gkind, gint, gbool, galias)
    let mutable new_blocks: [Stage1MirBlock] = []
    bi = 0
    while bi < func.mf_blocks.length() {
        new_blocks.push(stage1_mir_opt_block(func, bi, st))
        bi += 1
    }
    let pruned = stage1_mir_opt_prune_unreachable(new_blocks)
    let mid = Stage1MirFunc(
        mf_name: func.mf_name,
        mf_params: params,
        mf_values: values,
        mf_blocks: pruned,
        mf_ret_kind: func.mf_ret_kind)
    let dced = stage1_mir_opt_dce(mid, kinds)
    let threaded = stage1_mir_opt_thread_jumps(dced.mf_blocks)
    let pruned2 = stage1_mir_opt_prune_unreachable(threaded)
    let base_func = Stage1MirFunc(
        mf_name: func.mf_name,
        mf_params: params,
        mf_values: values,
        mf_blocks: pruned2,
        mf_ret_kind: func.mf_ret_kind)
    // Run block merging only once the other passes have reached a fixed
    // point for this function.  This keeps golden jump-only chains stable
    // (a block that is still non-empty in an intermediate round may become an
    // empty trampoline after later folding/pruning) and lets the next round
    // optimize across the newly merged boundary.
    let mutable final_blocks = pruned2
    if stage1_mir.dump_function(base_func) == stage1_mir.dump_function(func) then {
        final_blocks = stage1_mir_opt_merge_blocks(pruned2)
    }
    return Stage1MirFunc(
        mf_name: func.mf_name,
        mf_params: params,
        mf_values: values,
        mf_blocks: final_blocks,
        mf_ret_kind: func.mf_ret_kind)
}

function stage1_mir_opt_function(func: Stage1MirFunc) -> Stage1MirFunc {
    let reduced = stage1_mir_opt_strength_reduce_func(func)
    let max_rounds = stage1_mir_opt_round_limit(reduced)
    let mutable cur = reduced
    let mutable rounds = 0
    let mutable done = false
    while not done and rounds < max_rounds {
        let r1 = stage1_mir_opt_function_round(cur)
        let r2 = stage1_mir_opt_licm_func(r1)
        rounds += 1
        if stage1_mir.dump_function(r2) == stage1_mir.dump_function(cur) then {
            done = true
        }
        cur = r2
    }
    return cur
}

function stage1_mir_opt_optimize_program(program: Stage1MirProgram) -> Result<Stage1MirProgram, Stage1MirError> {
    when stage1_mir.verify_program(program) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    let max_iters = stage1_mir_opt_total_call_sites(program) + 4
    let mutable cur = program
    let mutable it = 0
    let mutable done = false
    while not done and it < max_iters {
        it += 1
        let pass = stage1_mir_opt_inline_program_once(cur)
        let mutable funcs: [Stage1MirFunc] = []
        let mutable changed_opt = false
        let mutable i = 0
        while i < pass.ip_program.mir_functions.length() {
            let f = pass.ip_program.mir_functions[i]
            let nf = stage1_mir_opt_function(f)
            if stage1_mir.dump_function(nf) != stage1_mir.dump_function(f) then {
                changed_opt = true
            }
            funcs.push(nf)
            i += 1
        }
        cur = Stage1MirProgram(mir_functions: funcs, mir_main: pass.ip_program.mir_main)
        if pass.ip_inlined == 0 and not changed_opt then {
            done = true
        }
    }
    when stage1_mir.verify_program(cur) is {
        Result.ok(value: _) => {
            return Result.ok(value: cur)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: Stage1MirError.malformed_xir(func: "", message: "optimizer output failed verification"))
}
