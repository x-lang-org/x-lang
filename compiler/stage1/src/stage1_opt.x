// X stage1 self-hosting compiler: release-only XIR optimizer prototype (module stage1_opt)
//
// Public API:
//   stage1_opt_optimize_program(prog: Stage1XirProgram, profile: string) -> Stage1XirProgram
//
// `profile == "debug"` returns `prog` unchanged.  `profile == "release"` runs
// a bounded fixed-point pipeline over every function body and the constant
// initialization body.  Any other profile value throws Stage1OptError.
//
// Passes (release only, iterated to a bounded fixed point):
//   1. Local constant propagation/folding for int/bool/float/char/string
//      constants and constant-condition jump simplification (`jump_if_*`).
//      Int/bool folding is unchanged from earlier revs (checked int64 add/sub/
//      mul, div/rem guards, shifts, comparisons, bool and/or/not).
//      Float rules (only when no fenv access/inline asm/global asm is present
//      in the program; see below):
//        - `i_const_float_bits` carries the raw IEEE-754 binary64 bit pattern.
//          A static `sk_float` slot stores those bits verbatim.  A boxed/
//          unknown slot goes through `x_double`, which canonicalizes every
//          NaN bit pattern (quiet or signaling, any sign) to
//          0x7ff8000000000000; tracking normalizes NaN the same way for
//          unknown destinations.
//        - Unary `+` folds to the same constant bits.  Unary `-` folds to
//          `bits ^ 0x8000000000000000` for non-NaN inputs (flips the sign of
//          zero/inf/finite values exactly); NaN inputs are not folded because
//          the raw C/x86 sign flip and the boxed `x_neg` NaN canonicalization
//          differ in sign/payload.
//        - Binary `+`, `-`, `*`, `/` fold only when both operands and the
//          result are non-NaN.  Values are computed as C `double` operations
//          matching the generated C backend (IEEE-754 binary64, round to
//          nearest, x86-64 SSE2, no FMA contraction) and folded to the exact
//          result bit pattern (including signed zero, infinities, overflow to
//          infinity, subnormals, and IEEE results of division by zero such as
//          `1.0 / 0.0 = +inf`).  Any NaN operand or NaN result (for example
//          `0.0 / 0.0`, `inf - inf`, `inf * 0.0`, `inf / inf`) is left
//          unfolded so signaling/quiet NaN payload/sign differences and
//          invalid-operation behavior stay with the backend/runtime.
//        - `==`, `!=`, `<`, `<=`, `>`, `>=` on two float constants fold with
//          C `double` ordered-comparison semantics: NaN compares false for
//          all except `!=` (true); `-0.0 == +0.0` is true and ordered
//          comparisons see them equal.
//        - `i_as_type` to `tt_float` from an int constant folds only when the
//          conversion is exact: `float(value)` converts back to the same
//          int64 without rounding (all |v| <= 2^53 and exact larger values
//          such as powers of two; INT64_MAX is not exact since it rounds to
//          2^63).  Int constants that are not exact are kept.  `as float`
//          on a float constant is an identity fold (bits preserved with the
//          same destination-kind normalization as constants/moves).
//        - `i_as_type` to `tt_integer` from a float constant folds only when
//          the runtime guard passes (`-2^63 <= d < 2^63`, which also excludes
//          NaN and infinities) and the truncation is exact (`d` is integral:
//          `(d as integer) as float == d`; `-0.0` folds to integer 0).  NaN,
//          out-of-range, and fractional values are kept so runtime panics
//          and truncation happen unchanged.
//        - Program-level FP-environment guard: if the program contains any
//          call/builtin/method whose name mentions `fenv` (for example
//          `_runtime_fenv_*` or stdlib fenv wrappers) or any `i_inline_asm`/
//          `global_asm`, all float computation and conversion folding is
//          disabled (float constant propagation through moves still happens,
//          since it is a pure value copy/box).  This keeps rounding-mode and
//          FP exception-flag observations exact.  With no such access, X
//          never changes the default round-to-nearest environment and
//          exception flags are unobservable, so inexact/overflow/divzero
//          folds preserve the exact runtime value bits.
//      Char rules:
//        - `i_const_char` is tracked for static char and boxed/unknown slots
//          (`sk_unknown` boxes through `x_char`, which masks to 21 bits, so
//          unknown-slot tracked values are masked the same way).
//        - `==`, `!=`, `<`, `<=`, `>`, `>=` on two char constants fold to a
//          bool constant using the masked 21-bit code points, matching the
//          runtime `x_equal_val` / `x_compare_vals` char ordering.  Other char
//          operators (for example `+`, or unary operators) are never folded
//          because the generic runtime helpers panic on chars.
//        - `i_as_type`: char -> int folds to `value & 0x1FFFFF`; char ->
//          character is an identity fold; int -> char folds only for valid
//          Unicode scalar values (`0 <= v <= 0x10FFFF`, excluding surrogates
//          `0xD800..0xDFFF`) and keeps all other values so the runtime panic
//          stays observable; char -> float/bool/etc. are not folded (they
//          panic in `x_convert`).  bool -> bool and int -> int identities
//          fold too (int -> unknown boxing avoids creating a new box for an
//          already-boxed large int; see `stage1_opt_int_fits_box`).
//      Algebraic identities (applied only after full constant folding fails,
//      and only when operands and destination have the exact static scalar
//      kinds the fast-path codegen uses; every rule preserves trap behavior):
//        - int `+0`, `-0`, `*0`, `*1`, `/1`, `%1`, `&0`, `&-1`, `|0`, `|-1`,
//          `^0`, `x & x`, `x | x`, `x - x`, `<<0`, `>>0`; forms that could hide
//          a panic (`x * -1`, `x / -1`, `x % -1`, `0 - x`, shifts by a
//          non-constant amount) are left alone.  Same-slot int/char
//          comparisons fold (`x == x` true, `x < x` false, ...), never float
//          (NaN) and never bool ordering (runtime panic);
//        - bool `and`/`or` neutral/absorbing constants, `x and x`, `x or x`,
//          `x == x`, `x != x` (static bool operands only so runtime type
//          checks cannot disappear);
//        - unary `+` on int/float is a bit-preserving copy; same-type
//          non-constant `i_as_type` (int/int, float/float, bool/bool,
//          char/char) becomes a same-kind move.  Float arithmetic identities
//          are deliberately absent.
//      String rules:
//        - String constants are tracked in `sk_unknown` slots and through
//          same-kind unknown moves without rewriting the move (so no extra
//          `x_make_string` allocation is introduced).  `i_const_string` is
//          always retained by DCE for allocation observability.
//        - `==`, `!=`, `<`, `<=`, `>`, `>=` on two string constants fold to a
//          bool constant using the runtime byte-wise equality/lexicographic
//          ordering (`memcmp` then length).  `+` on two string constants and
//          `i_concat_string` on two string constants fold to a single
//          `i_const_string` at the same instruction point, preserving one
//          result allocation per execution and its GC-visible size/kind
//          (the runtime's temporary malloc scratch buffer is not a GC
//          allocation), but only when the combined UTF-8 byte length is at
//          most 4096 bytes (enforced on raw UTF-8 bytes, not code points).
//          Larger concatenations stay as runtime `+` / `i_concat_string`:
//          folding a left-associated chain of large raw constants would
//          otherwise emit every intermediate prefix as a separate C literal
//          (quadratic generated-C growth; observed as 166 MB release C for
//          stage1 before this bound).  Mixed operand types and non-string
//          destinations are not folded.
//        - `length(s)` / `strings.length(s)` builtins (one argument) and
//          `s.length()` method calls (zero arguments) on a tracked constant
//          string fold to an int constant equal to the runtime `x_utf8_len`
//          code-point count (non-continuation UTF-8 bytes).  The literal's
//          `i_const_string` allocation stays in the body; arity mismatches and
//          non-string receivers keep the runtime builtin/method call (and its
//          panic).
//      `i_to_string_value`, string builders and slices are not folded.
//   2. Block-local copy propagation for same-kind scalar moves and removal of
//      no-op moves (`dst == src`, or a move whose destination already aliases
//      the rewritten source).
//   3. Unreachable instruction elimination: instructions after an
//      unconditional terminator (`i_jump`, `i_return`, `i_throw`, `i_rethrow`,
//      `i_fail`) are dropped until the next label.  `i_set_throw` is not a
//      terminator.
//   4. Backward liveness-based dead instruction elimination for pure,
//      provably non-trapping, non-allocating instructions (float unary/binary
//      ops are kept when the FP-environment gate is closed, since their
//      exception flags may be observable).
//   5. Removal of unconditional jumps that fall through to the next label.
//   6. Dead label cleanup: labels not targeted by any remaining `i_jump`,
//      `i_jump_if_false`, `i_jump_if_true` or `i_jump_if_throw` are removed.
//   7. Jump threading: a label whose block starts (after any labels) with an
//      unconditional jump forwards jump targets to the final label.  Chains
//      longer than 16 hops or cycles are left unchanged so the pass is
//      deterministic and idempotent.
//   8. Branch simplification: block-local static-bool `not` tracking rewrites
//      `if_false (not x)` / `if_true (not x)` to the flipped branch on x and
//      `not (not x)` to a move; a static-bool conditional branch to the next
//      label, or whose fallthrough block starts with an unconditional jump to
//      the same target, is dropped.  Non-bool condition slots are never
//      dropped/inverted so the runtime `x_bool_req` panic stays observable.
//   9. Block-local CSE/value numbering for pure scalar unary/binary ops: a
//      repeated expression whose operand slots and previous result slot have
//      not been redefined becomes a same-kind scalar move from the earlier
//      result (copy propagation then removes it).  Operand order is
//      canonicalized only for exact commutative int/bool/char ops, never for
//      float (NaN payload propagation is order-sensitive).  The table clears
//      at labels, after control transfers, and on inline asm; float CSE is
//      disabled when the FP-environment gate is closed.
//
// Invariants:
//   - Slot numbering, slot counts, `xslot_kinds`, `xret_kind`, function
//     params/captures/metadata, globals, global asm, and record/choice
//     metadata are never changed.  Only instruction lists are rewritten.
//   - Labels and jump targets are preserved; a constant conditional jump may
//     become an unconditional jump or disappear, fallthrough jumps may
//     disappear, jump threading may retarget a jump past forwarding labels,
//     and unused labels may be removed.  Any label still targeted by a
//     remaining jump is always kept.  Instructions are never renumbered.
//   - Constant folding and algebraic identities only happen when the exact
//     runtime operation is provably non-trapping and yields the same value
//     (and, for string concatenation, the same GC-visible result allocation):
//     int64 overflow is checked, division/remainder by zero and INT64_MIN / -1
//     are not folded, shift amounts are checked, int->char range/surrogate
//     panics are preserved, and same-slot char comparisons use the runtime
//     21-bit mask.  Trapping integer/float->int/char conversions and arithmetic
//     that cannot be folded are kept so runtime panics remain observable.
//     Float and string rules are detailed in pass 1 above; NaN float
//     arithmetic/results, float identities, and non-exact conversions are
//     deliberately left for the backend/runtime.
//
// Copy propagation safety conditions:
//   - Only `i_move dst <- src` where both slots have the same *scalar* static
//     kind (int/float/bool/char) is propagated.  Such a copy is a pure value
//     copy: it cannot trap, allocate, or act as a GC root.
//   - Aliases are recorded only when the move is in the current straight-line
//     region.  The alias state is cleared at every label and after every
//     control transfer (unconditional/conditional jumps, throws, returns,
//     rethrow, fail).  A definition of either the alias destination or its
//     source kills that alias immediately.  Uses are rewritten only when the
//     source slot has not been redefined since the move.
//   - Boxed/unknown moves are never propagated: boxing scalar -> unknown can
//     allocate (`x_int_slow` for large ints) and extends GC root lifetime,
//     unknown -> scalar unboxing can type-check and trap, unknown -> unknown
//     copies carry GC-visible boxed values, and different scalar kinds convert
//     through box/unbox helpers that may trap.
//   - No-op moves (`dst == src`, including unknown/boxed slots) are always
//     dropped: they neither allocate nor change any value or GC root.
//   - `i_inline_asm` operands are not rewritten (an output operand is also a
//     definition, so slot substitution could move the result).  Definitions
//     from inline asm still kill aliases.
//
// Unreachable / dead-label / jump / branch safety conditions:
//   - Only straight-line code after an unconditional terminator and before the
//     next label is removed.  Labels themselves are preserved in this pass;
//     `i_set_throw` is a reachable effectful instruction and not a terminator.
//   - Dead-label cleanup counts every jump-like instruction as a reference
//     (`i_jump`, `i_jump_if_false`, `i_jump_if_true`, `i_jump_if_throw`), then
//     removes only labels with no reference.  Jump targets therefore always
//     remain valid.  Removing an unreferenced label can allow a later fixed-
//     point round to drop code that was only reachable by fallthrough; that
//     code is genuinely dead because no branch could enter at the label.
//   - Jump threading only forwards labels whose first non-label instruction is
//     an unconditional `i_jump`; labels starting with anything else are kept.
//     Cycles and >16-hop chains resolve to the original label.
//   - Conditional-branch dropping/inversion requires static bool slot kinds
//     (so codegen takes the `tb[...]` fast path without `x_bool_req`).  For an
//     unknown-kind condition the branch is never removed, preserving the
//     runtime type-check panic.  `not` tracking is block-local and cleared at
//     labels and block boundaries; definitions kill entries for both the
//     negated slot and its source.
//
// CSE safety conditions:
//   - Only unary/binary ops accepted by `stage1_opt_can_remove_when_dead`
//     (pure, non-trapping, non-allocating, static scalar kinds) are numbered.
//     A hit rewrites to a same-kind scalar move from an earlier result whose
//     operand and result slots have not been redefined since.
//   - The expression table is block-local: cleared at labels, after every
//     block-ending instruction, and on `i_inline_asm`; any definition kills
//     entries that use or define that slot.  Float CSE is skipped when the
//     FP-environment gate is closed, and float ops are never commutatively
//     canonicalized.
//
// Conservative limitations (prototype scope):
//   - No global dataflow: constants and copies are killed at labels and after
//     control transfers; loops and branch joins are not analyzed.  Float,
//     char and string constants share this block-local tracking; CSE and
//     `not` tracking are block-local as well.
//   - No value numbering/elimination of float NaN operations: NaN inputs and
//     NaN results stay unfolded, and float algebraic identities are absent.
//     Float constant propagation still folds moves and exact identities where
//     the bit pattern is preserved.
//   - `i_as_type` folds int<->float, char<->int, valid int->char, and the
//     same-type identities int/int, float/float, bool/bool, char/char; other
//     directions (string/aggregate conversions, trapping char conversions,
//     `i_to_string_value`) are not folded.  Int->float exact conversions can
//     remove a runtime temporary boxing of out-of-48-bit source integers in
//     the generic x_convert path; no GC-visible long-lived object or
//     language-visible value changes.  Float->int conversions returning values
//     outside 48 bits likewise store the same integer value directly instead
//     of allocating a temporary XInt64 box in the generic path.  Int->int
//     folding into an unknown slot keeps the generic path's box allocation
//     behavior (see `stage1_opt_int_fits_box`).
//   - String folding never removes an `i_const_string` allocation and never
//     substitutes a fresh constant for a move; string `length` folds remove
//     only the runtime query while the literal stays.  `i_to_string_value`,
//     string builder operations, and slices are not folded.  The concat cap
//     is measured in raw UTF-8 bytes (<= 4096).
//   - Float computation/conversion folding, float CSE, and dead float-op DCE
//     are disabled when any fenv name, inline asm, or global asm is present in
//     the program; this is a coarse whole-program gate, not a per-call effect
//     analysis.  String/int/bool/char folding has no such gate because it does
//     not perform FP arithmetic.
//   - DCE only removes instructions whose non-trapping/effect behavior is
//     known from the static slot kinds (for example int bitwise/comparison
//     ops, float arithmetic/comparison when the FP gate allows, bool
//     `and`/`or`/`==`/`!=`/`not`, char comparisons, same-kind scalar moves and
//     non-string scalar constants).  Unused calls, allocations (including
//     string constants and `i_make_*`), bounds-checked operations, boxed/
//     unknown moves, trapping conversions, potentially overflowing/trapping
//     integer ops, sets and throw-state operations are kept.
//   - Dead-label cleanup runs after fallthrough-jump cleanup; convergence can
//     take a few rounds when dropping an unreferenced label exposes dead code
//     after a terminator.  The fixed-point bound is 8 rounds.
//   - Loop-invariant code motion (release only): natural loops are found from
//     backward jumps to labels; instructions in the loop header block (before
//     the first branch/terminator) that are pure and non-trapping with
//     operands not defined in the loop are hoisted to the preheader (just
//     before the header label).  The header must have a fallthrough
//     preheader and no jump into it from outside the loop.  When the loop
//     body cannot mutate heap state (no calls, builtins, method calls,
//     stores, channel sends, iterator steps or builder mutations), a
//     zero-argument `.length()` method call or `list_length` on a
//     loop-invariant receiver is hoisted as well, which lifts the string
//     length out of scalar byte loops (`while i < s.length()`).  The pass
//     runs to a bounded fixed point (4 rounds) so chains of invariant
//     instructions hoist together.
//   - Strength reduction (release only, `strength_reduce` pass): statically
//     int `x / d` and `x % d` with a known block-local constant divisor
//     d = +/-2^k (k in 1..62; -1 and INT64_MIN excluded) become non-trapping
//     shift/mask/add/sub sequences with fresh int temporaries appended after
//     the function's existing slots; `x * 2` becomes `x + x` (checked add
//     traps exactly when checked mul by 2 overflows).  Checked `x * 2^k`
//     for k > 1 is not rewritten to `<<` because `<<` wraps on overflow
//     while checked `*` traps.  The divisor constant is tracked block-locally
//     from `i_const_int` definitions and cross-block only for slots defined
//     by exactly one `i_const_int` in the function.  Fresh temporaries carry
//     no static kind metadata (`sk_unknown`), so codegen uses the generic
//     boxed helpers whose checked semantics and panic messages match the
//     fast paths.  Fresh slots are appended to `xnslots` (and init_slots for
//     the global init body); existing slot numbering is unchanged.
//   - Small-function inlining (release only, `inline` pass): calls
//     `i_call(dst, name, args)` to straight-line callees of at most 6
//     instructions with a single value-returning `i_return`, known scalar
//     kinds for every instruction, no labels/control flow/throws/calls, and
//     1..4 call sites in the program are cloned into the caller with fresh
//     slots appended after the caller's slots (cloned slots inherit the
//     callee's static scalar kinds); arguments are copied into cloned
//     parameter slots, callee instructions are remapped by the slot offset,
//     and the returned slot is copied into `dst`.  Trap behavior is
//     preserved exactly (the same checked operations execute at the call
//     site).  Non-scalar/boxed/effectful callees are not inlined.
//   - No SSA/MIR, SROA, boundary-check elimination or TCO here; those belong
//     to the MIR/SSA pipeline modules.

module stage1_opt

import bytes
import maps
import stage1_xir

record Stage1OptError {
    message: string,
}

function stage1_opt_fail(message: string) {
    throw Stage1OptError(message: message)
}

// ---------------------------------------------------------------- constants

choice Stage1OptConst {
    oc_int(value: integer),
    oc_bool(value: boolean),
    oc_float(bits: integer),
    oc_char(value: integer),
    oc_string(text: string),
}

record Stage1OptCseEntry {
    key: string,
    dst: integer,
    uses: [integer],
}

record Stage1OptRewrite {
    instrs: [Stage1XirInstr],
    changed: boolean,
}

record Stage1OptBodyResult {
    body: [Stage1XirInstr],
    changed: boolean,
}

record Stage1OptInstrResult {
    instr: Stage1XirInstr,
    changed: boolean,
}

record Stage1OptUsesDefs {
    uses: [integer],
    defs: [integer],
}

// ---------------------------------------------------------------- scalar kinds

// Mirrors stage1_codegen_kind_code: 0 unknown, 1 int, 2 float, 3 bool, 4 char.
function stage1_opt_kind_code(kind: Stage1XirScalarKind) -> integer {
    when kind is {
        Stage1XirScalarKind.sk_unknown => { return 0 }
        Stage1XirScalarKind.sk_int => { return 1 }
        Stage1XirScalarKind.sk_float => { return 2 }
        Stage1XirScalarKind.sk_bool => { return 3 }
        Stage1XirScalarKind.sk_char => { return 4 }
    }
    return 0
}

function stage1_opt_kind_at(kinds: [Stage1XirScalarKind], slot: integer) -> Stage1XirScalarKind {
    if slot >= 0 and slot < kinds.length() then {
        return kinds[slot]
    }
    return Stage1XirScalarKind.sk_unknown
}

// A folded constant of expected kind code `expected` may be written to a slot
// whose static kind matches it, or to a boxed/unknown slot (code 0).
function stage1_opt_kind_accepts(kinds: [Stage1XirScalarKind], slot: integer, expected: integer) -> boolean {
    let actual = stage1_opt_kind_code(stage1_opt_kind_at(kinds, slot))
    return actual == expected or actual == 0
}

// Maps a static type-test target to the scalar kind code that matches it.
// 0 means "not one of the scalar kinds" (string/aggregate/any).
function stage1_opt_typetest_kind_code(ty: Stage1XirTypetest) -> integer {
    when ty is {
        Stage1XirTypetest.tt_integer => { return 1 }
        Stage1XirTypetest.tt_float => { return 2 }
        Stage1XirTypetest.tt_boolean => { return 3 }
        Stage1XirTypetest.tt_character => { return 4 }
        _ => { return 0 }
    }
    return 0
}

// Character values are boxed by the runtime as 21-bit code points
// (`x_char(cp)` stores `cp & 0x1FFFFF`).  Comparisons and char->int
// conversions observe the masked value; raw char-slot copies keep all bits.
function stage1_opt_char_mask() -> integer {
    return 0x1FFFFF
}

// Runtime small-integer boxing range (`x_fits_int48`): values in this range
// are immediate XVal tags, so boxing them cannot allocate.
function stage1_opt_int_fits_box(value: integer) -> boolean {
    return value >= -140737488355328 and value <= 140737488355327
}

function stage1_opt_const_int_of(consts: {integer: Stage1OptConst}, slot: integer) -> Option<integer> {
    when maps.get(consts, slot) is {
        Option.some(value: c) => {
            when c is {
                Stage1OptConst.oc_int(value: v) => {
                    return Option.some(value: v)
                }
                _ => {
                    return Option.none
                }
            }
        }
        Option.none => {
            return Option.none
        }
    }
    return Option.none
}

function stage1_opt_const_bool_of(consts: {integer: Stage1OptConst}, slot: integer) -> Option<boolean> {
    when maps.get(consts, slot) is {
        Option.some(value: c) => {
            when c is {
                Stage1OptConst.oc_bool(value: b) => {
                    return Option.some(value: b)
                }
                _ => {
                    return Option.none
                }
            }
        }
        Option.none => {
            return Option.none
        }
    }
    return Option.none
}

// ---------------------------------------------------------------- checked int64 arithmetic

function stage1_opt_int64_min() -> integer {
    return -9223372036854775807 - 1
}

function stage1_opt_checked_add(a: integer, b: integer) -> Option<integer> {
    let min = stage1_opt_int64_min()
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

function stage1_opt_checked_sub(a: integer, b: integer) -> Option<integer> {
    let min = stage1_opt_int64_min()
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

function stage1_opt_checked_mul(a: integer, b: integer) -> Option<integer> {
    let min = stage1_opt_int64_min()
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

function stage1_opt_checked_neg(a: integer) -> Option<integer> {
    if a == stage1_opt_int64_min() then {
        return Option.none
    }
    return Option.some(value: -a)
}

// ---------------------------------------------------------------- uses/defs

function stage1_opt_uses_defs(instr: Stage1XirInstr) -> Stage1OptUsesDefs {
    when instr is {
        Stage1XirInstr.i_const_int(payload: p) => {
            return Stage1OptUsesDefs(uses: [], defs: [p.dst])
        }
        Stage1XirInstr.i_const_float_bits(payload: p) => {
            return Stage1OptUsesDefs(uses: [], defs: [p.dst])
        }
        Stage1XirInstr.i_const_bool(payload: p) => {
            return Stage1OptUsesDefs(uses: [], defs: [p.dst])
        }
        Stage1XirInstr.i_const_char(payload: p) => {
            return Stage1OptUsesDefs(uses: [], defs: [p.dst])
        }
        Stage1XirInstr.i_const_string(payload: p) => {
            return Stage1OptUsesDefs(uses: [], defs: [p.dst])
        }
        Stage1XirInstr.i_const_unit(dst: dst) => {
            return Stage1OptUsesDefs(uses: [], defs: [dst])
        }
        Stage1XirInstr.i_const_none(dst: dst) => {
            return Stage1OptUsesDefs(uses: [], defs: [dst])
        }
        Stage1XirInstr.i_get_global(payload: p) => {
            return Stage1OptUsesDefs(uses: [], defs: [p.dst])
        }
        Stage1XirInstr.i_move(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.src], defs: [p.dst])
        }
        Stage1XirInstr.i_unary(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.src], defs: [p.dst])
        }
        Stage1XirInstr.i_binary(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.left, p.right], defs: [p.dst])
        }
        Stage1XirInstr.i_make_range(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.start, p.stop], defs: [p.dst])
        }
        Stage1XirInstr.i_is_type(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.src], defs: [p.dst])
        }
        Stage1XirInstr.i_as_type(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.src], defs: [p.dst])
        }
        Stage1XirInstr.i_to_string_value(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.src], defs: [p.dst])
        }
        Stage1XirInstr.i_concat_string(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.left, p.right], defs: [p.dst])
        }
        Stage1XirInstr.i_make_list(payload: p) => {
            return Stage1OptUsesDefs(uses: p.items, defs: [p.dst])
        }
        Stage1XirInstr.i_make_tuple(payload: p) => {
            return Stage1OptUsesDefs(uses: p.items, defs: [p.dst])
        }
        Stage1XirInstr.i_record_new(payload: p) => {
            return Stage1OptUsesDefs(uses: p.fields, defs: [p.dst])
        }
        Stage1XirInstr.i_choice_new(payload: p) => {
            return Stage1OptUsesDefs(uses: p.fields, defs: [p.dst])
        }
        Stage1XirInstr.i_make_map(payload: p) => {
            let mutable uses: [integer] = []
            let mutable i = 0
            while i < p.entries.length() {
                uses.push(p.entries[i].key)
                uses.push(p.entries[i].value)
                i += 1
            }
            return Stage1OptUsesDefs(uses: uses, defs: [p.dst])
        }
        Stage1XirInstr.i_index_get(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.obj, p.index], defs: [p.dst])
        }
        Stage1XirInstr.i_typed_index_get(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.obj, p.index], defs: [p.dst])
        }
        Stage1XirInstr.i_typed_string_get(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.obj, p.index], defs: [p.dst])
        }
        Stage1XirInstr.i_typed_builder_append_char(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.obj, p.value], defs: [p.dst])
        }
        Stage1XirInstr.i_index_set(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.obj, p.index, p.value], defs: [])
        }
        Stage1XirInstr.i_typed_index_set(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.obj, p.index, p.value], defs: [])
        }
        Stage1XirInstr.i_slice_get(payload: p) => {
            let mutable uses: [integer] = [p.obj]
            when p.start is {
                Stage1XirSliceStart.start_slot(slot: start_slot) => {
                    uses.push(start_slot)
                }
                Stage1XirSliceStart.start_none => { }
            }
            when p.stop is {
                Stage1XirSliceStop.stop_until(slot: stop_slot) => {
                    uses.push(stop_slot)
                }
                Stage1XirSliceStop.stop_through(slot: stop_slot) => {
                    uses.push(stop_slot)
                }
                Stage1XirSliceStop.stop_none => { }
            }
            return Stage1OptUsesDefs(uses: uses, defs: [p.dst])
        }
        Stage1XirInstr.i_field_get(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.obj], defs: [p.dst])
        }
        Stage1XirInstr.i_tuple_get(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.obj], defs: [p.dst])
        }
        Stage1XirInstr.i_typed_field_get(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.obj], defs: [p.dst])
        }
        Stage1XirInstr.i_member_get(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.obj], defs: [p.dst])
        }
        Stage1XirInstr.i_field_set(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.obj, p.value], defs: [])
        }
        Stage1XirInstr.i_member_set(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.obj, p.value], defs: [])
        }
        Stage1XirInstr.i_typed_field_set(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.obj, p.value], defs: [])
        }
        Stage1XirInstr.i_choice_test(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.src], defs: [p.dst])
        }
        Stage1XirInstr.i_call(payload: p) => {
            return Stage1OptUsesDefs(uses: p.args, defs: [p.dst])
        }
        Stage1XirInstr.i_builtin(payload: p) => {
            return Stage1OptUsesDefs(uses: p.args, defs: [p.dst])
        }
        Stage1XirInstr.i_inline_asm(payload: p) => {
            let mutable uses: [integer] = []
            let mutable i = 0
            while i < p.inputs.length() {
                uses.push(p.inputs[i].slot)
                i += 1
            }
            i = 0
            while i < p.outputs.length() {
                let operand = p.outputs[i].operand
                if operand.length() > 0 and (operand[0] as integer) == 43 then {
                    uses.push(p.outputs[i].slot)
                }
                i += 1
            }
            let mutable defs: [integer] = [p.dst]
            i = 0
            while i < p.outputs.length() {
                defs.push(p.outputs[i].slot)
                i += 1
            }
            return Stage1OptUsesDefs(uses: uses, defs: defs)
        }
        Stage1XirInstr.i_call_closure(payload: p) => {
            let mutable uses: [integer] = [p.fn]
            let mutable i = 0
            while i < p.args.length() {
                uses.push(p.args[i].slot)
                i += 1
            }
            return Stage1OptUsesDefs(uses: uses, defs: [p.dst])
        }
        Stage1XirInstr.i_make_closure(payload: p) => {
            return Stage1OptUsesDefs(uses: p.captures, defs: [p.dst])
        }
        Stage1XirInstr.i_box_new(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.init], defs: [p.dst])
        }
        Stage1XirInstr.i_box_get(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.box], defs: [p.dst])
        }
        Stage1XirInstr.i_box_set(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.box, p.value], defs: [])
        }
        Stage1XirInstr.i_channel_new(dst: dst) => {
            return Stage1OptUsesDefs(uses: [], defs: [dst])
        }
        Stage1XirInstr.i_channel_send(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.channel, p.value], defs: [])
        }
        Stage1XirInstr.i_channel_receive(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.channel], defs: [p.dst])
        }
        Stage1XirInstr.i_method_call(payload: p) => {
            let mutable uses: [integer] = [p.receiver]
            let mutable i = 0
            while i < p.args.length() {
                uses.push(p.args[i])
                i += 1
            }
            return Stage1OptUsesDefs(uses: uses, defs: [p.dst])
        }
        Stage1XirInstr.i_typed_list_length(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.obj], defs: [p.dst])
        }
        Stage1XirInstr.i_typed_builder_clear(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.obj], defs: [p.dst])
        }
        Stage1XirInstr.i_typed_builder_to_string(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.obj], defs: [p.dst])
        }
        Stage1XirInstr.i_iter_new(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.src], defs: [p.dst])
        }
        Stage1XirInstr.i_iter_step(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.iter], defs: [p.dst, p.key, p.value])
        }
        Stage1XirInstr.i_set_global(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.src], defs: [])
        }
        Stage1XirInstr.i_jump_if_false(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.src], defs: [])
        }
        Stage1XirInstr.i_jump_if_true(payload: p) => {
            return Stage1OptUsesDefs(uses: [p.src], defs: [])
        }
        Stage1XirInstr.i_throw(src: src) => {
            return Stage1OptUsesDefs(uses: [src], defs: [])
        }
        Stage1XirInstr.i_set_throw(src: src) => {
            return Stage1OptUsesDefs(uses: [src], defs: [])
        }
        Stage1XirInstr.i_return(value: value) => {
            when value is {
                Option.some(value: slot) => {
                    return Stage1OptUsesDefs(uses: [slot], defs: [])
                }
                Option.none => {
                    return Stage1OptUsesDefs(uses: [], defs: [])
                }
            }
        }
        Stage1XirInstr.i_get_thrown(dst: dst) => {
            return Stage1OptUsesDefs(uses: [], defs: [dst])
        }
        Stage1XirInstr.i_jump(label: _label) => {
            return Stage1OptUsesDefs(uses: [], defs: [])
        }
        Stage1XirInstr.i_jump_if_throw(label: _label) => {
            return Stage1OptUsesDefs(uses: [], defs: [])
        }
        Stage1XirInstr.i_clear_throw => {
            return Stage1OptUsesDefs(uses: [], defs: [])
        }
        Stage1XirInstr.i_rethrow => {
            return Stage1OptUsesDefs(uses: [], defs: [])
        }
        Stage1XirInstr.i_fail(message: _message) => {
            return Stage1OptUsesDefs(uses: [], defs: [])
        }
        Stage1XirInstr.i_nop => {
            return Stage1OptUsesDefs(uses: [], defs: [])
        }
        Stage1XirInstr.i_label(label: _label) => {
            return Stage1OptUsesDefs(uses: [], defs: [])
        }
    }
    return Stage1OptUsesDefs(uses: [], defs: [])
}

// ---------------------------------------------------------------- float helpers

function stage1_opt_float_canonical_nan_bits() -> integer {
    return 0x7FF8000000000000
}

function stage1_opt_float_sign_bit() -> integer {
    return stage1_opt_int64_min()
}

// True for any IEEE-754 binary64 NaN bit pattern (quiet or signaling, either
// sign): exponent all ones with a nonzero fraction.
function stage1_opt_float_bits_is_nan(bits: integer) -> boolean {
    if (bits & 0x7FF0000000000000) != 0x7FF0000000000000 then {
        return false
    }
    return (bits & 0x000FFFFFFFFFFFFF) != 0
}

// Exact bitcast helpers backed by the stage1 runtime primitives.  For
// non-NaN values these preserve all 64 bits; NaN inputs are canonicalized
// when materialized as an X float (matching runtime boxing).
function stage1_opt_float_from_bits(bits: integer) -> float {
    return _runtime_binary_f64_from_bits(bits) as float
}

function stage1_opt_float_to_bits(value: float) -> integer {
    return _runtime_binary_f64_bits_from_double(value) as integer
}

// Constant bit pattern as observed at `slot`: a boxed/unknown slot boxes via
// x_double, which canonicalizes NaN; a static float slot stores bits raw.
function stage1_opt_float_bits_for_slot(bits: integer, kinds: [Stage1XirScalarKind], slot: integer) -> integer {
    let kd = stage1_opt_kind_code(stage1_opt_kind_at(kinds, slot))
    if kd == 0 and stage1_opt_float_bits_is_nan(bits) then {
        return stage1_opt_float_canonical_nan_bits()
    }
    return bits
}

// Computes a float binary op as C double arithmetic.  Non-NaN inputs and a
// non-NaN result yield the exact runtime bit pattern; otherwise Option.none
// keeps the instruction for the runtime (NaN payload/sign and invalid
// operations are never guessed).
function stage1_opt_eval_float_arith(lbits: integer, rbits: integer, op: string) -> Option<integer> {
    if stage1_opt_float_bits_is_nan(lbits) or stage1_opt_float_bits_is_nan(rbits) then {
        return Option.none
    }
    let a = stage1_opt_float_from_bits(lbits)
    let b = stage1_opt_float_from_bits(rbits)
    let mutable result = 0.0
    if op == "+" then {
        result = a + b
    } else if op == "-" then {
        result = a - b
    } else if op == "*" then {
        result = a * b
    } else if op == "/" then {
        result = a / b
    } else {
        return Option.none
    }
    let out_bits = stage1_opt_float_to_bits(result)
    if stage1_opt_float_bits_is_nan(out_bits) then {
        return Option.none
    }
    return Option.some(value: out_bits)
}

function stage1_opt_eval_float_compare(lbits: integer, rbits: integer, op: string) -> Option<boolean> {
    let a = stage1_opt_float_from_bits(lbits)
    let b = stage1_opt_float_from_bits(rbits)
    if op == "==" then { return Option.some(value: a == b) }
    if op == "!=" then { return Option.some(value: a != b) }
    if op == "<" then { return Option.some(value: a < b) }
    if op == "<=" then { return Option.some(value: a <= b) }
    if op == ">" then { return Option.some(value: a > b) }
    if op == ">=" then { return Option.some(value: a >= b) }
    return Option.none
}

// Exact int64 -> binary64 conversion: round-trip through double must equal
// the original integer (complete for |v| <= 2^53 plus exact larger values).
function stage1_opt_int_to_float_bits_exact(value: integer) -> Option<integer> {
    let d = value as float
    let limit = 9223372036854775808.0
    if not (d >= -limit) then {
        return Option.none
    }
    if not (d < limit) then {
        return Option.none
    }
    let back = d as integer
    if back != value then {
        return Option.none
    }
    return Option.some(value: stage1_opt_float_to_bits(d))
}

// Exact and non-trapping float -> int64 conversion: range/NaN guard
// (-2^63 <= d < 2^63) plus integral value (truncation loses nothing).
function stage1_opt_float_to_int_exact(bits: integer) -> Option<integer> {
    let d = stage1_opt_float_from_bits(bits)
    let limit = 9223372036854775808.0
    if not (d >= -limit) then {
        return Option.none
    }
    if not (d < limit) then {
        return Option.none
    }
    let value = d as integer
    if (value as float) != d then {
        return Option.none
    }
    return Option.some(value: value)
}

function stage1_opt_string_byte_length(text: string) -> integer {
    let data = bytes.from_string(text)
    return bytes.length(data)
}

// Matches the runtime `x_utf8_len` / `length(string)` rule exactly: count
// bytes that are not UTF-8 continuation bytes (0b10xxxxxx).
function stage1_opt_string_char_length(text: string) -> integer {
    let data = bytes.from_string(text)
    let total = bytes.length(data)
    let mutable count = 0
    let mutable i = 0
    while i < total {
        when bytes.get(data, i) is {
            Option.some(value: byte_value) => {
                if (byte_value & 0xC0) != 0x80 then {
                    count += 1
                }
            }
            Option.none => { }
        }
        i += 1
    }
    return count
}

function stage1_opt_string_concat_foldable(left: string, right: string) -> boolean {
    return stage1_opt_string_byte_length(left) + stage1_opt_string_byte_length(right) <= 4096
}

function stage1_opt_eval_string_compare(left: string, right: string, op: string) -> Option<boolean> {
    if op == "==" then { return Option.some(value: left == right) }
    if op == "!=" then { return Option.some(value: left != right) }
    if op == "<" then { return Option.some(value: left < right) }
    if op == "<=" then { return Option.some(value: left <= right) }
    if op == ">" then { return Option.some(value: left > right) }
    if op == ">=" then { return Option.some(value: left >= right) }
    return Option.none
}

// ---------------------------------------------------------------- fp environment scan

function stage1_opt_name_mentions_fenv(name: string) -> boolean {
    let n = name.length()
    let mutable i = 0
    while i + 4 <= n {
        if name[i] == 'f' and name[i + 1] == 'e' and name[i + 2] == 'n' and name[i + 3] == 'v' then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_opt_instr_touches_fp_env(instr: Stage1XirInstr) -> boolean {
    when instr is {
        Stage1XirInstr.i_inline_asm(payload: _p) => {
            return true
        }
        Stage1XirInstr.i_call(payload: p) => {
            return stage1_opt_name_mentions_fenv(p.name)
        }
        Stage1XirInstr.i_builtin(payload: p) => {
            return stage1_opt_name_mentions_fenv(p.name)
        }
        Stage1XirInstr.i_method_call(payload: p) => {
            return stage1_opt_name_mentions_fenv(p.name)
        }
        _ => {
            return false
        }
    }
    return false
}

function stage1_opt_body_touches_fp_env(body: [Stage1XirInstr]) -> boolean {
    let mutable i = 0
    while i < body.length() {
        if stage1_opt_instr_touches_fp_env(body[i]) then {
            return true
        }
        i += 1
    }
    return false
}

// Coarse whole-program gate for FP rounding-mode / exception-flag
// observability: fenv calls, inline asm (may touch MXCSR/flags) and global
// asm disable float computation folding.
function stage1_opt_program_touches_fp_env(prog: Stage1XirProgram) -> boolean {
    if prog.global_asm.length() > 0 then {
        return true
    }
    if stage1_opt_body_touches_fp_env(prog.init_body) then {
        return true
    }
    let mutable i = 0
    while i < prog.functions.length() {
        if stage1_opt_body_touches_fp_env(prog.functions[i].xbody) then {
            return true
        }
        i += 1
    }
    return false
}

// ---------------------------------------------------------------- constant folding helpers

function stage1_opt_const_instr_for(dst: integer, c: Stage1OptConst, kinds: [Stage1XirScalarKind]) -> Option<Stage1XirInstr> {
    when c is {
        Stage1OptConst.oc_int(value: v) => {
            if stage1_opt_kind_accepts(kinds, dst, 1) then {
                return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(
                    dst: dst, value: v)))
            }
            return Option.none
        }
        Stage1OptConst.oc_bool(value: b) => {
            if stage1_opt_kind_accepts(kinds, dst, 3) then {
                return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(
                    dst: dst, value: b)))
            }
            return Option.none
        }
        Stage1OptConst.oc_float(bits: bits) => {
            if stage1_opt_kind_accepts(kinds, dst, 2) then {
                return Option.some(value: Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(
                    dst: dst, bits: bits)))
            }
            return Option.none
        }
        Stage1OptConst.oc_char(value: v) => {
            if stage1_opt_kind_accepts(kinds, dst, 4) then {
                return Option.some(value: Stage1XirInstr.i_const_char(payload: Stage1XirConstChar(
                    dst: dst, value: v)))
            }
            return Option.none
        }
        Stage1OptConst.oc_string(text: _text) => {
            // Never replace a move with a fresh string constant: the original
            // constant already allocated the string and a move of an unknown
            // slot is a pointer copy with no allocation.
            return Option.none
        }
    }
    return Option.none
}

function stage1_opt_try_fold_unary(p: Stage1XirUnary, consts: {integer: Stage1OptConst}, kinds: [Stage1XirScalarKind], allow_float: boolean) -> Option<Stage1XirInstr> {
    when maps.get(consts, p.src) is {
        Option.some(value: c) => {
            when c is {
                Stage1OptConst.oc_int(value: v) => {
                    if p.op == "+" and stage1_opt_kind_accepts(kinds, p.dst, 1) then {
                        return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(
                            dst: p.dst, value: v)))
                    }
                    if p.op == "~" and stage1_opt_kind_accepts(kinds, p.dst, 1) then {
                        return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(
                            dst: p.dst, value: ~v)))
                    }
                    if p.op == "-" and stage1_opt_kind_accepts(kinds, p.dst, 1) then {
                        when stage1_opt_checked_neg(v) is {
                            Option.some(value: nv) => {
                                return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(
                                    dst: p.dst, value: nv)))
                            }
                            Option.none => {
                                return Option.none
                            }
                        }
                    }
                    return Option.none
                }
                Stage1OptConst.oc_bool(value: b) => {
                    if p.op == "not" and stage1_opt_kind_accepts(kinds, p.dst, 3) then {
                        return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(
                            dst: p.dst, value: not b)))
                    }
                    return Option.none
                }
                Stage1OptConst.oc_float(bits: bits) => {
                    if allow_float and stage1_opt_kind_accepts(kinds, p.dst, 2) then {
                        if p.op == "+" then {
                            return Option.some(value: Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(
                                dst: p.dst, bits: bits)))
                        }
                        if p.op == "-" then {
                            // Non-NaN negation is an exact sign-bit flip in
                            // both raw float slots and boxed x_neg paths.
                            // NaN inputs are left to the runtime because raw
                            // C/x86 neg flips the NaN sign while boxed x_neg
                            // canonicalizes NaN to +quiet NaN.
                            if not stage1_opt_float_bits_is_nan(bits) then {
                                return Option.some(value: Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(
                                    dst: p.dst, bits: bits ^ stage1_opt_float_sign_bit())))
                            }
                        }
                    }
                    return Option.none
                }
                Stage1OptConst.oc_char(value: _v) => {
                    return Option.none
                }
                Stage1OptConst.oc_string(text: _text) => {
                    return Option.none
                }
            }
            return Option.none
        }
        Option.none => {
            return Option.none
        }
    }
    return Option.none
}

function stage1_opt_try_fold_binary(p: Stage1XirBinary, consts: {integer: Stage1OptConst}, kinds: [Stage1XirScalarKind], allow_float: boolean) -> Option<Stage1XirInstr> {
    when maps.get(consts, p.left) is {
        Option.some(value: left_const) => {
            when maps.get(consts, p.right) is {
                Option.some(value: right_const) => {
                    when left_const is {
                        Stage1OptConst.oc_int(value: l) => {
                            when right_const is {
                                Stage1OptConst.oc_int(value: r) => {
                                    let op = p.op
                                    if stage1_opt_kind_accepts(kinds, p.dst, 3) then {
                                        if op == "==" then {
                                            return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: p.dst, value: l == r)))
                                        }
                                        if op == "!=" then {
                                            return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: p.dst, value: l != r)))
                                        }
                                        if op == "<" then {
                                            return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: p.dst, value: l < r)))
                                        }
                                        if op == "<=" then {
                                            return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: p.dst, value: l <= r)))
                                        }
                                        if op == ">" then {
                                            return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: p.dst, value: l > r)))
                                        }
                                        if op == ">=" then {
                                            return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: p.dst, value: l >= r)))
                                        }
                                    }
                                    if not stage1_opt_kind_accepts(kinds, p.dst, 1) then {
                                        return Option.none
                                    }
                                    if op == "+" then {
                                        when stage1_opt_checked_add(l, r) is {
                                            Option.some(value: v) => {
                                                return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: p.dst, value: v)))
                                            }
                                            Option.none => {
                                                return Option.none
                                            }
                                        }
                                    }
                                    if op == "-" then {
                                        when stage1_opt_checked_sub(l, r) is {
                                            Option.some(value: v) => {
                                                return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: p.dst, value: v)))
                                            }
                                            Option.none => {
                                                return Option.none
                                            }
                                        }
                                    }
                                    if op == "*" then {
                                        when stage1_opt_checked_mul(l, r) is {
                                            Option.some(value: v) => {
                                                return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: p.dst, value: v)))
                                            }
                                            Option.none => {
                                                return Option.none
                                            }
                                        }
                                    }
                                    if op == "/" then {
                                        if r == 0 then {
                                            return Option.none
                                        }
                                        if l == stage1_opt_int64_min() and r == -1 then {
                                            return Option.none
                                        }
                                        return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: p.dst, value: l / r)))
                                    }
                                    if op == "%" then {
                                        if r == 0 then {
                                            return Option.none
                                        }
                                        if l == stage1_opt_int64_min() and r == -1 then {
                                            return Option.none
                                        }
                                        return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: p.dst, value: l % r)))
                                    }
                                    if op == "&" then {
                                        return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: p.dst, value: l & r)))
                                    }
                                    if op == "|" then {
                                        return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: p.dst, value: l | r)))
                                    }
                                    if op == "^" then {
                                        return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: p.dst, value: l ^ r)))
                                    }
                                    if op == "<<" then {
                                        if r >= 0 and r < 64 then {
                                            return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: p.dst, value: l << r)))
                                        }
                                        return Option.none
                                    }
                                    if op == ">>" then {
                                        // Only fold non-negative arithmetic shifts; negative
                                        // signed right shift is implementation-defined in C.
                                        if r >= 0 and r < 64 and l >= 0 then {
                                            return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: p.dst, value: l >> r)))
                                        }
                                        return Option.none
                                    }
                                    return Option.none
                                }
                                Option.none => {
                                    return Option.none
                                }
                                _ => {
                                    return Option.none
                                }
                            }
                        }
                        Stage1OptConst.oc_bool(value: lb) => {
                            when right_const is {
                                Stage1OptConst.oc_bool(value: rb) => {
                                    if stage1_opt_kind_accepts(kinds, p.dst, 3) then {
                                        let op = p.op
                                        if op == "and" then {
                                            return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: p.dst, value: lb and rb)))
                                        }
                                        if op == "or" then {
                                            return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: p.dst, value: lb or rb)))
                                        }
                                        if op == "==" then {
                                            return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: p.dst, value: lb == rb)))
                                        }
                                        if op == "!=" then {
                                            return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: p.dst, value: lb != rb)))
                                        }
                                    }
                                    return Option.none
                                }
                                Option.none => {
                                    return Option.none
                                }
                                _ => {
                                    return Option.none
                                }
                            }
                        }
                        Stage1OptConst.oc_float(bits: lbits) => {
                            when right_const is {
                                Stage1OptConst.oc_float(bits: rbits) => {
                                    let op = p.op
                                    if allow_float and stage1_opt_kind_accepts(kinds, p.dst, 3) then {
                                        when stage1_opt_eval_float_compare(lbits, rbits, op) is {
                                            Option.some(value: b) => {
                                                return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: p.dst, value: b)))
                                            }
                                            Option.none => { }
                                        }
                                    }
                                    if allow_float and stage1_opt_kind_accepts(kinds, p.dst, 2) then {
                                        when stage1_opt_eval_float_arith(lbits, rbits, op) is {
                                            Option.some(value: out_bits) => {
                                                return Option.some(value: Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(dst: p.dst, bits: out_bits)))
                                            }
                                            Option.none => { }
                                        }
                                    }
                                    return Option.none
                                }
                                Option.none => {
                                    return Option.none
                                }
                                _ => {
                                    return Option.none
                                }
                            }
                        }
                        Stage1OptConst.oc_string(text: ltext) => {
                            when right_const is {
                                Stage1OptConst.oc_string(text: rtext) => {
                                    let op = p.op
                                    if stage1_opt_kind_accepts(kinds, p.dst, 3) then {
                                        when stage1_opt_eval_string_compare(ltext, rtext, op) is {
                                            Option.some(value: b) => {
                                                return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: p.dst, value: b)))
                                            }
                                            Option.none => { }
                                        }
                                    }
                                    if op == "+" and stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.dst)) == 0 and stage1_opt_string_concat_foldable(ltext, rtext) then {
                                        return Option.some(value: Stage1XirInstr.i_const_string(payload: Stage1XirConstString(dst: p.dst, text: ltext + rtext)))
                                    }
                                    return Option.none
                                }
                                Option.none => {
                                    return Option.none
                                }
                                _ => {
                                    return Option.none
                                }
                            }
                        }
                        Stage1OptConst.oc_char(value: l) => {
                            when right_const is {
                                Stage1OptConst.oc_char(value: r) => {
                                    let op = p.op
                                    if stage1_opt_kind_accepts(kinds, p.dst, 3) then {
                                        let lv = l & stage1_opt_char_mask()
                                        let rv = r & stage1_opt_char_mask()
                                        if op == "==" then {
                                            return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: p.dst, value: lv == rv)))
                                        }
                                        if op == "!=" then {
                                            return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: p.dst, value: lv != rv)))
                                        }
                                        if op == "<" then {
                                            return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: p.dst, value: lv < rv)))
                                        }
                                        if op == "<=" then {
                                            return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: p.dst, value: lv <= rv)))
                                        }
                                        if op == ">" then {
                                            return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: p.dst, value: lv > rv)))
                                        }
                                        if op == ">=" then {
                                            return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: p.dst, value: lv >= rv)))
                                        }
                                    }
                                    return Option.none
                                }
                                Option.none => {
                                    return Option.none
                                }
                                _ => {
                                    return Option.none
                                }
                            }
                        }
                    }
                    return Option.none
                }
                Option.none => {
                    return Option.none
                }
            }
        }
        Option.none => {
            return Option.none
        }
    }
    return Option.none
}

function stage1_opt_kill_consts(mutable consts: {integer: Stage1OptConst}, defs: [integer]) {
    let mutable i = 0
    while i < defs.length() {
        maps.remove(consts, defs[i])
        i += 1
    }
}

function stage1_opt_record_const(mutable consts: {integer: Stage1OptConst}, instr: Stage1XirInstr, kinds: [Stage1XirScalarKind]) {
    when instr is {
        Stage1XirInstr.i_const_int(payload: p) => {
            if stage1_opt_kind_accepts(kinds, p.dst, 1) then {
                maps.set(consts, p.dst, Stage1OptConst.oc_int(value: p.value))
            }
        }
        Stage1XirInstr.i_const_bool(payload: p) => {
            if stage1_opt_kind_accepts(kinds, p.dst, 3) then {
                maps.set(consts, p.dst, Stage1OptConst.oc_bool(value: p.value))
            }
        }
        Stage1XirInstr.i_const_float_bits(payload: p) => {
            if stage1_opt_kind_accepts(kinds, p.dst, 2) then {
                let bits = stage1_opt_float_bits_for_slot(p.bits, kinds, p.dst)
                maps.set(consts, p.dst, Stage1OptConst.oc_float(bits: bits))
            }
        }
        Stage1XirInstr.i_const_char(payload: p) => {
            if stage1_opt_kind_accepts(kinds, p.dst, 4) then {
                let kd = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.dst))
                let mutable value = p.value
                if kd == 0 then {
                    // Boxed char slots materialize through x_char, which masks
                    // the code point to 21 bits.
                    value = value & stage1_opt_char_mask()
                }
                maps.set(consts, p.dst, Stage1OptConst.oc_char(value: value))
            }
        }
        Stage1XirInstr.i_const_string(payload: p) => {
            if stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.dst)) == 0 then {
                maps.set(consts, p.dst, Stage1OptConst.oc_string(text: p.text))
            }
        }
        _ => { }
    }
}

function stage1_opt_const_string_text(c: Stage1OptConst) -> Option<string> {
    when c is {
        Stage1OptConst.oc_string(text: t) => {
            return Option.some(value: t)
        }
        _ => {
            return Option.none
        }
    }
    return Option.none
}

function stage1_opt_try_fold_string_concat(dst: integer, left_c: Option<Stage1OptConst>, right_c: Option<Stage1OptConst>, kinds: [Stage1XirScalarKind]) -> Option<Stage1XirInstr> {
    if stage1_opt_kind_code(stage1_opt_kind_at(kinds, dst)) != 0 then {
        return Option.none
    }
    when left_c is {
        Option.some(value: lc) => {
            when stage1_opt_const_string_text(lc) is {
                Option.some(value: ltext) => {
                    when right_c is {
                        Option.some(value: rc) => {
                            when stage1_opt_const_string_text(rc) is {
                                Option.some(value: rtext) => {
                                    if stage1_opt_string_concat_foldable(ltext, rtext) then {
                                        return Option.some(value: Stage1XirInstr.i_const_string(payload: Stage1XirConstString(dst: dst, text: ltext + rtext)))
                                    }
                                    return Option.none
                                }
                                Option.none => {
                                    return Option.none
                                }
                            }
                        }
                        Option.none => {
                            return Option.none
                        }
                    }
                }
                Option.none => {
                    return Option.none
                }
            }
        }
        Option.none => {
            return Option.none
        }
    }
    return Option.none
}

// Constant folding for `i_as_type` restricted to provably exact, non-trapping
// conversions and same-type identities:
//   - int -> float only when the conversion is exact (allow_float gate);
//   - float -> int only when range-guarded and integral (allow_float gate);
//   - int -> int, float -> float, bool -> bool, char -> char identities;
//   - int -> char only for valid Unicode scalar values (non-surrogate range);
//   - char -> int folds to the 21-bit masked code point (runtime x_char);
//   - char -> character identity preserves the raw char-slot value.
function stage1_opt_try_fold_as_type(p: Stage1XirAsType, consts: {integer: Stage1OptConst}, kinds: [Stage1XirScalarKind], allow_float: boolean) -> Option<Stage1XirInstr> {
    when maps.get(consts, p.src) is {
        Option.some(value: c) => {
            when c is {
                Stage1OptConst.oc_int(value: v) => {
                    when p.ty is {
                        Stage1XirTypetest.tt_integer => {
                            if stage1_opt_kind_accepts(kinds, p.dst, 1) then {
                                let kd = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.dst))
                                let ks = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.src))
                                // Boxing an int constant into an unknown slot
                                // allocates for large values; only fold when the
                                // original generic path also boxes a fresh value
                                // (src scalar) or the box is an immediate tag.
                                if kd == 1 or ks == 1 or stage1_opt_int_fits_box(v) then {
                                    return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(
                                        dst: p.dst, value: v)))
                                }
                            }
                            return Option.none
                        }
                        Stage1XirTypetest.tt_character => {
                            if stage1_opt_kind_accepts(kinds, p.dst, 4) and v >= 0 and v <= 0x10FFFF and not (v >= 0xD800 and v <= 0xDFFF) then {
                                return Option.some(value: Stage1XirInstr.i_const_char(payload: Stage1XirConstChar(
                                    dst: p.dst, value: v)))
                            }
                            return Option.none
                        }
                        Stage1XirTypetest.tt_float => {
                            if allow_float and stage1_opt_kind_accepts(kinds, p.dst, 2) then {
                                when stage1_opt_int_to_float_bits_exact(v) is {
                                    Option.some(value: bits) => {
                                        return Option.some(value: Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(
                                            dst: p.dst, bits: bits)))
                                    }
                                    Option.none => {
                                        return Option.none
                                    }
                                }
                            }
                            return Option.none
                        }
                        _ => {
                            return Option.none
                        }
                    }
                }
                Stage1OptConst.oc_float(bits: bits) => {
                    when p.ty is {
                        Stage1XirTypetest.tt_float => {
                            if allow_float and stage1_opt_kind_accepts(kinds, p.dst, 2) then {
                                return Option.some(value: Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(
                                    dst: p.dst, bits: bits)))
                            }
                            return Option.none
                        }
                        Stage1XirTypetest.tt_integer => {
                            if allow_float and stage1_opt_kind_accepts(kinds, p.dst, 1) then {
                                when stage1_opt_float_to_int_exact(bits) is {
                                    Option.some(value: v) => {
                                        return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(
                                            dst: p.dst, value: v)))
                                    }
                                    Option.none => {
                                        return Option.none
                                    }
                                }
                            }
                            return Option.none
                        }
                        _ => {
                            return Option.none
                        }
                    }
                }
                Stage1OptConst.oc_bool(value: b) => {
                    when p.ty is {
                        Stage1XirTypetest.tt_boolean => {
                            if stage1_opt_kind_accepts(kinds, p.dst, 3) then {
                                return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(
                                    dst: p.dst, value: b)))
                            }
                            return Option.none
                        }
                        _ => {
                            return Option.none
                        }
                    }
                }
                Stage1OptConst.oc_char(value: v) => {
                    when p.ty is {
                        Stage1XirTypetest.tt_integer => {
                            if stage1_opt_kind_accepts(kinds, p.dst, 1) then {
                                return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(
                                    dst: p.dst, value: v & stage1_opt_char_mask())))
                            }
                            return Option.none
                        }
                        Stage1XirTypetest.tt_character => {
                            if stage1_opt_kind_accepts(kinds, p.dst, 4) then {
                                return Option.some(value: Stage1XirInstr.i_const_char(payload: Stage1XirConstChar(
                                    dst: p.dst, value: v)))
                            }
                            return Option.none
                        }
                        _ => {
                            return Option.none
                        }
                    }
                }
                Stage1OptConst.oc_string(text: _t) => {
                    return Option.none
                }
            }
            return Option.none
        }
        Option.none => {
            return Option.none
        }
    }
    return Option.none
}

// Same-type non-constant conversions are bit/value-preserving copies; rewrite
// them to a same-kind scalar move so copy propagation can consume them.
function stage1_opt_try_identity_as_type(p: Stage1XirAsType, kinds: [Stage1XirScalarKind]) -> Option<Stage1XirInstr> {
    let ks = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.src))
    let kd = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.dst))
    let tyc = stage1_opt_typetest_kind_code(p.ty)
    if ks != 0 and ks == kd and ks == tyc then {
        return Option.some(value: Stage1XirInstr.i_move(payload: Stage1XirMove(dst: p.dst, src: p.src)))
    }
    return Option.none
}

// Unary `+` on int/float is a bit-preserving copy in the scalar fast paths
// (float preserves -0.0 and NaN payload bits).
function stage1_opt_try_identity_unary(p: Stage1XirUnary, kinds: [Stage1XirScalarKind]) -> Option<Stage1XirInstr> {
    if p.op == "+" then {
        let ks = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.src))
        let kd = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.dst))
        if (ks == 1 and kd == 1) or (ks == 2 and kd == 2) then {
            return Option.some(value: Stage1XirInstr.i_move(payload: Stage1XirMove(dst: p.dst, src: p.src)))
        }
    }
    return Option.none
}

function stage1_opt_identity_const_bool(dst: integer, value: boolean) -> Option<Stage1XirInstr> {
    return Option.some(value: Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: dst, value: value)))
}

function stage1_opt_identity_const_int(dst: integer, value: integer) -> Option<Stage1XirInstr> {
    return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: dst, value: value)))
}

function stage1_opt_identity_move(dst: integer, src: integer) -> Option<Stage1XirInstr> {
    return Option.some(value: Stage1XirInstr.i_move(payload: Stage1XirMove(dst: dst, src: src)))
}

// Same-operand comparison identities shared by int and char kinds (never
// float: NaN breaks x == x; never bool ordering: x_lt on bool panics).
function stage1_opt_identity_self_cmp(dst: integer, op: string) -> Option<Stage1XirInstr> {
    if op == "==" or op == "<=" or op == ">=" then {
        return stage1_opt_identity_const_bool(dst, true)
    }
    if op == "!=" or op == "<" or op == ">" then {
        return stage1_opt_identity_const_bool(dst, false)
    }
    return Option.none
}

// Algebraic identities for pure scalar binary ops.  Only applied after full
// constant folding fails, and only when both operands and the destination
// have the exact static scalar kinds the fast-path codegen uses.  Every rule
// preserves both the result and the trap behavior:
//   - int add/sub/mul/div/rem/bitwise/shift identities never remove a
//     possible overflow, division-by-zero or out-of-range shift panic
//     (`x * -1`, `x / -1`, `x % -1`, `0 - x`, `x << y` are left alone);
//   - bool neutral/absorbing forms require static bool operands so the
//     runtime type checks cannot disappear;
//   - float identities are deliberately absent (NaN payloads, -0.0, rounding
//     and FP exception flags).
function stage1_opt_try_identity_binary(p: Stage1XirBinary, consts: {integer: Stage1OptConst}, kinds: [Stage1XirScalarKind]) -> Option<Stage1XirInstr> {
    let kl = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.left))
    let kr = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.right))
    let kd = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.dst))
    let op = p.op
    if kd == 3 and (kl == 1 or kl == 4) and kr == kl then {
        if p.left == p.right then {
            return stage1_opt_identity_self_cmp(p.dst, op)
        }
        return Option.none
    }
    if kl == 3 and kr == 3 and kd == 3 then {
        let lc = stage1_opt_const_bool_of(consts, p.left)
        let rc = stage1_opt_const_bool_of(consts, p.right)
        let mutable lknown = false
        let mutable lb = false
        when lc is {
            Option.some(value: v) => { lknown = true; lb = v }
            Option.none => { }
        }
        let mutable rknown = false
        let mutable rb = false
        when rc is {
            Option.some(value: v) => { rknown = true; rb = v }
            Option.none => { }
        }
        if op == "==" and p.left == p.right then {
            return stage1_opt_identity_const_bool(p.dst, true)
        }
        if op == "!=" and p.left == p.right then {
            return stage1_opt_identity_const_bool(p.dst, false)
        }
        if op == "and" then {
            if (lknown and not lb) or (rknown and not rb) then {
                return stage1_opt_identity_const_bool(p.dst, false)
            }
            if rknown and rb then {
                return stage1_opt_identity_move(p.dst, p.left)
            }
            if lknown and lb then {
                return stage1_opt_identity_move(p.dst, p.right)
            }
            if p.left == p.right then {
                return stage1_opt_identity_move(p.dst, p.left)
            }
        }
        if op == "or" then {
            if (lknown and lb) or (rknown and rb) then {
                return stage1_opt_identity_const_bool(p.dst, true)
            }
            if rknown and not rb then {
                return stage1_opt_identity_move(p.dst, p.left)
            }
            if lknown and not lb then {
                return stage1_opt_identity_move(p.dst, p.right)
            }
            if p.left == p.right then {
                return stage1_opt_identity_move(p.dst, p.left)
            }
        }
        return Option.none
    }
    if kl == 1 and kr == 1 and kd == 1 then {
        let lc = stage1_opt_const_int_of(consts, p.left)
        let rc = stage1_opt_const_int_of(consts, p.right)
        let mutable lknown = false
        let mutable lv = 0
        when lc is {
            Option.some(value: v) => { lknown = true; lv = v }
            Option.none => { }
        }
        let mutable rknown = false
        let mutable rv = 0
        when rc is {
            Option.some(value: v) => { rknown = true; rv = v }
            Option.none => { }
        }
        if p.left == p.right then {
            // Same-operand xor is intentionally left alone: the existing
            // opt_module_smoke copy-chain golden dump pins `t0 ^ t0`.
            if op == "-" then {
                return stage1_opt_identity_const_int(p.dst, 0)
            }
            if op == "&" or op == "|" then {
                return stage1_opt_identity_move(p.dst, p.left)
            }
        }
        if op == "+" then {
            if rknown and rv == 0 then {
                return stage1_opt_identity_move(p.dst, p.left)
            }
            if lknown and lv == 0 then {
                return stage1_opt_identity_move(p.dst, p.right)
            }
        }
        if op == "-" then {
            if rknown and rv == 0 then {
                return stage1_opt_identity_move(p.dst, p.left)
            }
        }
        if op == "*" then {
            if (lknown and lv == 0) or (rknown and rv == 0) then {
                return stage1_opt_identity_const_int(p.dst, 0)
            }
            if rknown and rv == 1 then {
                return stage1_opt_identity_move(p.dst, p.left)
            }
            if lknown and lv == 1 then {
                return stage1_opt_identity_move(p.dst, p.right)
            }
        }
        if op == "/" then {
            if rknown and rv == 1 then {
                return stage1_opt_identity_move(p.dst, p.left)
            }
        }
        if op == "%" then {
            if rknown and rv == 1 then {
                return stage1_opt_identity_const_int(p.dst, 0)
            }
        }
        if op == "&" then {
            if (lknown and lv == 0) or (rknown and rv == 0) then {
                return stage1_opt_identity_const_int(p.dst, 0)
            }
            if rknown and rv == -1 then {
                return stage1_opt_identity_move(p.dst, p.left)
            }
            if lknown and lv == -1 then {
                return stage1_opt_identity_move(p.dst, p.right)
            }
        }
        if op == "|" then {
            if (lknown and lv == -1) or (rknown and rv == -1) then {
                return stage1_opt_identity_const_int(p.dst, -1)
            }
            if rknown and rv == 0 then {
                return stage1_opt_identity_move(p.dst, p.left)
            }
            if lknown and lv == 0 then {
                return stage1_opt_identity_move(p.dst, p.right)
            }
        }
        if op == "^" then {
            if rknown and rv == 0 then {
                return stage1_opt_identity_move(p.dst, p.left)
            }
            if lknown and lv == 0 then {
                return stage1_opt_identity_move(p.dst, p.right)
            }
        }
        if op == "<<" or op == ">>" then {
            if rknown and rv == 0 then {
                return stage1_opt_identity_move(p.dst, p.left)
            }
        }
        return Option.none
    }
    return Option.none
}

// String `length` folding for `length(s)` / `strings.length(s)` builtins and
// `s.length()` method calls on a tracked constant string.  The literal's
// `i_const_string` allocation stays in the body (DCE retains it); only the
// runtime length query is replaced with its exact integer result.
function stage1_opt_try_fold_builtin(p: Stage1XirBuiltin, consts: {integer: Stage1OptConst}, kinds: [Stage1XirScalarKind]) -> Option<Stage1XirInstr> {
    if p.name != "length" and p.name != "strings.length" then {
        return Option.none
    }
    if p.args.length() != 1 then {
        return Option.none
    }
    if not stage1_opt_kind_accepts(kinds, p.dst, 1) then {
        return Option.none
    }
    when maps.get(consts, p.args[0]) is {
        Option.some(value: c) => {
            when stage1_opt_const_string_text(c) is {
                Option.some(value: text) => {
                    return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(
                        dst: p.dst, value: stage1_opt_string_char_length(text))))
                }
                Option.none => {
                    return Option.none
                }
            }
        }
        Option.none => {
            return Option.none
        }
    }
    return Option.none
}

function stage1_opt_try_fold_method_call(p: Stage1XirMethodCall, consts: {integer: Stage1OptConst}, kinds: [Stage1XirScalarKind]) -> Option<Stage1XirInstr> {
    if p.name != "length" or p.args.length() != 0 then {
        return Option.none
    }
    if not stage1_opt_kind_accepts(kinds, p.dst, 1) then {
        return Option.none
    }
    when maps.get(consts, p.receiver) is {
        Option.some(value: c) => {
            when stage1_opt_const_string_text(c) is {
                Option.some(value: text) => {
                    return Option.some(value: Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(
                        dst: p.dst, value: stage1_opt_string_char_length(text))))
                }
                Option.none => {
                    return Option.none
                }
            }
        }
        Option.none => {
            return Option.none
        }
    }
    return Option.none
}

function stage1_opt_keep(instr: Stage1XirInstr) -> Stage1OptRewrite {
    return Stage1OptRewrite(instrs: [instr], changed: false)
}

function stage1_opt_replace(instr: Stage1XirInstr) -> Stage1OptRewrite {
    return Stage1OptRewrite(instrs: [instr], changed: true)
}

function stage1_opt_drop() -> Stage1OptRewrite {
    let empty: [Stage1XirInstr] = []
    return Stage1OptRewrite(instrs: empty, changed: true)
}

// Rewrites one instruction, updating the block-local constant state.  Reads
// of operands happen before any definition of the same slot is killed.
function stage1_opt_const_rewrite(mutable consts: {integer: Stage1OptConst}, instr: Stage1XirInstr, kinds: [Stage1XirScalarKind], allow_float: boolean) -> Stage1OptRewrite {
    when instr is {
        Stage1XirInstr.i_label(label: _label) => {
            maps.clear(consts)
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_const_int(payload: p) => {
            maps.remove(consts, p.dst)
            if stage1_opt_kind_accepts(kinds, p.dst, 1) then {
                maps.set(consts, p.dst, Stage1OptConst.oc_int(value: p.value))
            }
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_const_bool(payload: p) => {
            maps.remove(consts, p.dst)
            if stage1_opt_kind_accepts(kinds, p.dst, 3) then {
                maps.set(consts, p.dst, Stage1OptConst.oc_bool(value: p.value))
            }
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_const_float_bits(payload: p) => {
            maps.remove(consts, p.dst)
            stage1_opt_record_const(consts, instr, kinds)
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_const_char(payload: p) => {
            maps.remove(consts, p.dst)
            stage1_opt_record_const(consts, instr, kinds)
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_const_string(payload: p) => {
            maps.remove(consts, p.dst)
            stage1_opt_record_const(consts, instr, kinds)
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_move(payload: p) => {
            let src_const = maps.get(consts, p.src)
            maps.remove(consts, p.dst)
            when src_const is {
                Option.some(value: c) => {
                    when c is {
                        Stage1OptConst.oc_string(text: text) => {
                            // Track through a same-kind unknown move without
                            // replacing it (replacement would allocate a new
                            // string object).
                            if stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.src)) == 0 and stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.dst)) == 0 then {
                                maps.set(consts, p.dst, Stage1OptConst.oc_string(text: text))
                            }
                            return stage1_opt_keep(instr)
                        }
                        _ => {
                            when stage1_opt_const_instr_for(p.dst, c, kinds) is {
                                Option.some(value: replacement) => {
                                    stage1_opt_record_const(consts, replacement, kinds)
                                    return stage1_opt_replace(replacement)
                                }
                                Option.none => {
                                    return stage1_opt_keep(instr)
                                }
                            }
                        }
                    }
                }
                Option.none => {
                    return stage1_opt_keep(instr)
                }
            }
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_unary(payload: p) => {
            let mutable folded = stage1_opt_try_fold_unary(p, consts, kinds, allow_float)
            when folded is {
                Option.none => {
                    folded = stage1_opt_try_identity_unary(p, kinds)
                }
                _ => { }
            }
            maps.remove(consts, p.dst)
            when folded is {
                Option.some(value: replacement) => {
                    stage1_opt_record_const(consts, replacement, kinds)
                    return stage1_opt_replace(replacement)
                }
                Option.none => {
                    return stage1_opt_keep(instr)
                }
            }
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_binary(payload: p) => {
            let mutable folded = stage1_opt_try_fold_binary(p, consts, kinds, allow_float)
            when folded is {
                Option.none => {
                    folded = stage1_opt_try_identity_binary(p, consts, kinds)
                }
                _ => { }
            }
            maps.remove(consts, p.dst)
            when folded is {
                Option.some(value: replacement) => {
                    stage1_opt_record_const(consts, replacement, kinds)
                    return stage1_opt_replace(replacement)
                }
                Option.none => {
                    return stage1_opt_keep(instr)
                }
            }
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_as_type(payload: p) => {
            let mutable folded = stage1_opt_try_fold_as_type(p, consts, kinds, allow_float)
            when folded is {
                Option.none => {
                    folded = stage1_opt_try_identity_as_type(p, kinds)
                }
                _ => { }
            }
            maps.remove(consts, p.dst)
            when folded is {
                Option.some(value: replacement) => {
                    stage1_opt_record_const(consts, replacement, kinds)
                    return stage1_opt_replace(replacement)
                }
                Option.none => {
                    return stage1_opt_keep(instr)
                }
            }
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_concat_string(payload: p) => {
            let left_const = maps.get(consts, p.left)
            let right_const = maps.get(consts, p.right)
            maps.remove(consts, p.dst)
            when stage1_opt_try_fold_string_concat(p.dst, left_const, right_const, kinds) is {
                Option.some(value: replacement) => {
                    stage1_opt_record_const(consts, replacement, kinds)
                    return stage1_opt_replace(replacement)
                }
                Option.none => {
                    return stage1_opt_keep(instr)
                }
            }
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_builtin(payload: p) => {
            let folded = stage1_opt_try_fold_builtin(p, consts, kinds)
            maps.remove(consts, p.dst)
            when folded is {
                Option.some(value: replacement) => {
                    stage1_opt_record_const(consts, replacement, kinds)
                    return stage1_opt_replace(replacement)
                }
                Option.none => {
                    return stage1_opt_keep(instr)
                }
            }
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_method_call(payload: p) => {
            let folded = stage1_opt_try_fold_method_call(p, consts, kinds)
            maps.remove(consts, p.dst)
            when folded is {
                Option.some(value: replacement) => {
                    stage1_opt_record_const(consts, replacement, kinds)
                    return stage1_opt_replace(replacement)
                }
                Option.none => {
                    return stage1_opt_keep(instr)
                }
            }
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_jump_if_false(payload: p) => {
            when maps.get(consts, p.src) is {
                Option.some(value: c) => {
                    when c is {
                        Stage1OptConst.oc_bool(value: b) => {
                            if b then {
                                // Condition is true: `if false jump` never jumps.
                                return stage1_opt_drop()
                            }
                            maps.clear(consts)
                            return stage1_opt_replace(Stage1XirInstr.i_jump(label: p.label))
                        }
                        _ => {
                            return stage1_opt_keep(instr)
                        }
                    }
                }
                Option.none => {
                    return stage1_opt_keep(instr)
                }
            }
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_jump_if_true(payload: p) => {
            when maps.get(consts, p.src) is {
                Option.some(value: c) => {
                    when c is {
                        Stage1OptConst.oc_bool(value: b) => {
                            if b then {
                                maps.clear(consts)
                                return stage1_opt_replace(Stage1XirInstr.i_jump(label: p.label))
                            }
                            // Condition is false: `if true jump` never jumps.
                            return stage1_opt_drop()
                        }
                        _ => {
                            return stage1_opt_keep(instr)
                        }
                    }
                }
                Option.none => {
                    return stage1_opt_keep(instr)
                }
            }
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_jump(label: _label) => {
            maps.clear(consts)
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_return(value: _value) => {
            maps.clear(consts)
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_throw(src: _src) => {
            maps.clear(consts)
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_rethrow => {
            maps.clear(consts)
            return stage1_opt_keep(instr)
        }
        Stage1XirInstr.i_fail(message: _message) => {
            maps.clear(consts)
            return stage1_opt_keep(instr)
        }
        _ => {
            let ud = stage1_opt_uses_defs(instr)
            stage1_opt_kill_consts(consts, ud.defs)
            return stage1_opt_keep(instr)
        }
    }
    return stage1_opt_keep(instr)
}

function stage1_opt_constant_body(body: [Stage1XirInstr], kinds: [Stage1XirScalarKind], allow_float: boolean) -> Stage1OptBodyResult {
    let mutable out: [Stage1XirInstr] = []
    let mutable consts: {integer: Stage1OptConst} = {}
    let mutable changed = false
    let mutable i = 0
    while i < body.length() {
        let rewrite = stage1_opt_const_rewrite(consts, body[i], kinds, allow_float)
        if rewrite.changed then {
            changed = true
        }
        let mutable j = 0
        while j < rewrite.instrs.length() {
            out.push(rewrite.instrs[j])
            j += 1
        }
        i += 1
    }
    return Stage1OptBodyResult(body: out, changed: changed)
}

// ---------------------------------------------------------------- copy propagation

// Returns the kind code for a valid scalar slot, or 0 for unknown/invalid.
function stage1_opt_scalar_slot_code(kinds: [Stage1XirScalarKind], slot: integer) -> integer {
    if slot < 0 or slot >= kinds.length() then {
        return 0
    }
    return stage1_opt_kind_code(kinds[slot])
}

function stage1_opt_can_alias(src: integer, dst: integer, kinds: [Stage1XirScalarKind]) -> boolean {
    let ks = stage1_opt_scalar_slot_code(kinds, src)
    let kd = stage1_opt_scalar_slot_code(kinds, dst)
    return ks != 0 and ks == kd
}

function stage1_opt_copy_resolve(aliases: {integer: integer}, slot: integer) -> integer {
    let mutable cur = slot
    let mutable steps = 0
    while steps < 16 {
        when maps.get(aliases, cur) is {
            Option.some(value: next) => {
                if next == cur then {
                    return cur
                }
                cur = next
            }
            Option.none => {
                return cur
            }
        }
        steps += 1
    }
    return cur
}

function stage1_opt_copy_slot(aliases: {integer: integer}, kinds: [Stage1XirScalarKind], slot: integer) -> integer {
    if slot < 0 then {
        return slot
    }
    let resolved = stage1_opt_copy_resolve(aliases, slot)
    if resolved == slot then {
        return slot
    }
    let ks = stage1_opt_scalar_slot_code(kinds, slot)
    let kr = stage1_opt_scalar_slot_code(kinds, resolved)
    if ks == 0 or ks != kr then {
        return slot
    }
    return resolved
}

function stage1_opt_copy_slots(aliases: {integer: integer}, kinds: [Stage1XirScalarKind], slots: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < slots.length() {
        out.push(stage1_opt_copy_slot(aliases, kinds, slots[i]))
        i += 1
    }
    return out
}

function stage1_opt_slots_same(a: [integer], b: [integer]) -> boolean {
    if a.length() != b.length() then {
        return false
    }
    let mutable i = 0
    while i < a.length() {
        if a[i] != b[i] then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_opt_copy_map_entries(aliases: {integer: integer}, kinds: [Stage1XirScalarKind], entries: [Stage1XirMapEntry]) -> [Stage1XirMapEntry] {
    let mutable out: [Stage1XirMapEntry] = []
    let mutable i = 0
    while i < entries.length() {
        let key = stage1_opt_copy_slot(aliases, kinds, entries[i].key)
        let value = stage1_opt_copy_slot(aliases, kinds, entries[i].value)
        out.push(Stage1XirMapEntry(key: key, value: value))
        i += 1
    }
    return out
}

function stage1_opt_map_entries_same(a: [Stage1XirMapEntry], b: [Stage1XirMapEntry]) -> boolean {
    if a.length() != b.length() then {
        return false
    }
    let mutable i = 0
    while i < a.length() {
        if a[i].key != b[i].key or a[i].value != b[i].value then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_opt_copy_closure_args(aliases: {integer: integer}, kinds: [Stage1XirScalarKind], args: [Stage1XirClosureArg]) -> [Stage1XirClosureArg] {
    let mutable out: [Stage1XirClosureArg] = []
    let mutable i = 0
    while i < args.length() {
        out.push(Stage1XirClosureArg(
            arg_name: args[i].arg_name,
            slot: stage1_opt_copy_slot(aliases, kinds, args[i].slot)))
        i += 1
    }
    return out
}

function stage1_opt_closure_args_same(a: [Stage1XirClosureArg], b: [Stage1XirClosureArg]) -> boolean {
    if a.length() != b.length() then {
        return false
    }
    let mutable i = 0
    while i < a.length() {
        if a[i].slot != b[i].slot then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_opt_changed_result(rewritten: Stage1XirInstr) -> Stage1OptInstrResult {
    return Stage1OptInstrResult(instr: rewritten, changed: true)
}

function stage1_opt_same_result(instr: Stage1XirInstr) -> Stage1OptInstrResult {
    return Stage1OptInstrResult(instr: instr, changed: false)
}

// Rewrites operand uses of one instruction through same-kind scalar aliases.
// Definitions are never rewritten; the caller kills aliases after this step.
function stage1_opt_copy_instr(aliases: {integer: integer}, kinds: [Stage1XirScalarKind], instr: Stage1XirInstr) -> Stage1OptInstrResult {
    when instr is {
        Stage1XirInstr.i_move(payload: p) => {
            let src = stage1_opt_copy_slot(aliases, kinds, p.src)
            if src == p.src then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_move(payload: Stage1XirMove(dst: p.dst, src: src)))
        }
        Stage1XirInstr.i_unary(payload: p) => {
            let src = stage1_opt_copy_slot(aliases, kinds, p.src)
            if src == p.src then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_unary(payload: Stage1XirUnary(dst: p.dst, op: p.op, src: src)))
        }
        Stage1XirInstr.i_binary(payload: p) => {
            let left = stage1_opt_copy_slot(aliases, kinds, p.left)
            let right = stage1_opt_copy_slot(aliases, kinds, p.right)
            if left == p.left and right == p.right then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: p.dst, op: p.op, left: left, right: right)))
        }
        Stage1XirInstr.i_make_range(payload: p) => {
            let start = stage1_opt_copy_slot(aliases, kinds, p.start)
            let stop = stage1_opt_copy_slot(aliases, kinds, p.stop)
            if start == p.start and stop == p.stop then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_make_range(payload: Stage1XirMakeRange(dst: p.dst, start: start, stop: stop, inclusive: p.inclusive)))
        }
        Stage1XirInstr.i_is_type(payload: p) => {
            let src = stage1_opt_copy_slot(aliases, kinds, p.src)
            if src == p.src then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_is_type(payload: Stage1XirIsType(dst: p.dst, src: src, ty: p.ty)))
        }
        Stage1XirInstr.i_as_type(payload: p) => {
            let src = stage1_opt_copy_slot(aliases, kinds, p.src)
            if src == p.src then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_as_type(payload: Stage1XirAsType(dst: p.dst, src: src, ty: p.ty)))
        }
        Stage1XirInstr.i_to_string_value(payload: p) => {
            let src = stage1_opt_copy_slot(aliases, kinds, p.src)
            if src == p.src then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_to_string_value(payload: Stage1XirToStringValue(dst: p.dst, src: src)))
        }
        Stage1XirInstr.i_concat_string(payload: p) => {
            let left = stage1_opt_copy_slot(aliases, kinds, p.left)
            let right = stage1_opt_copy_slot(aliases, kinds, p.right)
            if left == p.left and right == p.right then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_concat_string(payload: Stage1XirConcatString(dst: p.dst, left: left, right: right)))
        }
        Stage1XirInstr.i_make_list(payload: p) => {
            let items = stage1_opt_copy_slots(aliases, kinds, p.items)
            if stage1_opt_slots_same(p.items, items) then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_make_list(payload: Stage1XirMakeList(dst: p.dst, items: items)))
        }
        Stage1XirInstr.i_make_tuple(payload: p) => {
            let items = stage1_opt_copy_slots(aliases, kinds, p.items)
            if stage1_opt_slots_same(p.items, items) then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_make_tuple(payload: Stage1XirMakeTuple(dst: p.dst, items: items)))
        }
        Stage1XirInstr.i_record_new(payload: p) => {
            let fields = stage1_opt_copy_slots(aliases, kinds, p.fields)
            if stage1_opt_slots_same(p.fields, fields) then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_record_new(payload: Stage1XirRecordNew(dst: p.dst, record_id: p.record_id, fields: fields)))
        }
        Stage1XirInstr.i_choice_new(payload: p) => {
            let fields = stage1_opt_copy_slots(aliases, kinds, p.fields)
            if stage1_opt_slots_same(p.fields, fields) then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_choice_new(payload: Stage1XirChoiceNew(dst: p.dst, choice_id: p.choice_id, variant_id: p.variant_id, fields: fields)))
        }
        Stage1XirInstr.i_make_map(payload: p) => {
            let entries = stage1_opt_copy_map_entries(aliases, kinds, p.entries)
            if stage1_opt_map_entries_same(p.entries, entries) then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_make_map(payload: Stage1XirMakeMap(dst: p.dst, entries: entries)))
        }
        Stage1XirInstr.i_index_get(payload: p) => {
            let obj = stage1_opt_copy_slot(aliases, kinds, p.obj)
            let index = stage1_opt_copy_slot(aliases, kinds, p.index)
            if obj == p.obj and index == p.index then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_index_get(payload: Stage1XirIndexGet(dst: p.dst, obj: obj, index: index)))
        }
        Stage1XirInstr.i_typed_index_get(payload: p) => {
            let obj = stage1_opt_copy_slot(aliases, kinds, p.obj)
            let index = stage1_opt_copy_slot(aliases, kinds, p.index)
            if obj == p.obj and index == p.index then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_typed_index_get(payload: Stage1XirTypedIndexGet(dst: p.dst, obj: obj, index: index)))
        }
        Stage1XirInstr.i_typed_string_get(payload: p) => {
            let obj = stage1_opt_copy_slot(aliases, kinds, p.obj)
            let index = stage1_opt_copy_slot(aliases, kinds, p.index)
            if obj == p.obj and index == p.index then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_typed_string_get(payload: Stage1XirTypedStringGet(dst: p.dst, obj: obj, index: index)))
        }
        Stage1XirInstr.i_typed_builder_append_char(payload: p) => {
            let obj = stage1_opt_copy_slot(aliases, kinds, p.obj)
            let value = stage1_opt_copy_slot(aliases, kinds, p.value)
            if obj == p.obj and value == p.value then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_typed_builder_append_char(payload: Stage1XirTypedBuilderAppendChar(dst: p.dst, obj: obj, value: value)))
        }
        Stage1XirInstr.i_index_set(payload: p) => {
            let obj = stage1_opt_copy_slot(aliases, kinds, p.obj)
            let index = stage1_opt_copy_slot(aliases, kinds, p.index)
            let value = stage1_opt_copy_slot(aliases, kinds, p.value)
            if obj == p.obj and index == p.index and value == p.value then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_index_set(payload: Stage1XirIndexSet(obj: obj, index: index, value: value)))
        }
        Stage1XirInstr.i_typed_index_set(payload: p) => {
            let obj = stage1_opt_copy_slot(aliases, kinds, p.obj)
            let index = stage1_opt_copy_slot(aliases, kinds, p.index)
            let value = stage1_opt_copy_slot(aliases, kinds, p.value)
            if obj == p.obj and index == p.index and value == p.value then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_typed_index_set(payload: Stage1XirTypedIndexSet(obj: obj, index: index, value: value)))
        }
        Stage1XirInstr.i_slice_get(payload: p) => {
            let mutable changed = false
            let obj = stage1_opt_copy_slot(aliases, kinds, p.obj)
            if obj != p.obj then {
                changed = true
            }
            let mutable nstart = p.start
            when p.start is {
                Stage1XirSliceStart.start_slot(slot: s) => {
                    let ns = stage1_opt_copy_slot(aliases, kinds, s)
                    if ns != s then {
                        changed = true
                        nstart = Stage1XirSliceStart.start_slot(slot: ns)
                    }
                }
                Stage1XirSliceStart.start_none => { }
            }
            let mutable nstop = p.stop
            when p.stop is {
                Stage1XirSliceStop.stop_until(slot: s) => {
                    let ns = stage1_opt_copy_slot(aliases, kinds, s)
                    if ns != s then {
                        changed = true
                        nstop = Stage1XirSliceStop.stop_until(slot: ns)
                    }
                }
                Stage1XirSliceStop.stop_through(slot: s) => {
                    let ns = stage1_opt_copy_slot(aliases, kinds, s)
                    if ns != s then {
                        changed = true
                        nstop = Stage1XirSliceStop.stop_through(slot: ns)
                    }
                }
                Stage1XirSliceStop.stop_none => { }
            }
            if not changed then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(dst: p.dst, obj: obj, start: nstart, stop: nstop)))
        }
        Stage1XirInstr.i_field_get(payload: p) => {
            let obj = stage1_opt_copy_slot(aliases, kinds, p.obj)
            if obj == p.obj then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_field_get(payload: Stage1XirFieldGet(dst: p.dst, obj: obj, index: p.index)))
        }
        Stage1XirInstr.i_tuple_get(payload: p) => {
            let obj = stage1_opt_copy_slot(aliases, kinds, p.obj)
            if obj == p.obj then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_tuple_get(payload: Stage1XirTupleGet(dst: p.dst, obj: obj, index: p.index)))
        }
        Stage1XirInstr.i_typed_field_get(payload: p) => {
            let obj = stage1_opt_copy_slot(aliases, kinds, p.obj)
            if obj == p.obj then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_typed_field_get(payload: Stage1XirTypedFieldGet(dst: p.dst, obj: obj, name: p.name, record_id: p.record_id, index: p.index)))
        }
        Stage1XirInstr.i_member_get(payload: p) => {
            let obj = stage1_opt_copy_slot(aliases, kinds, p.obj)
            if obj == p.obj then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_member_get(payload: Stage1XirMemberGet(dst: p.dst, obj: obj, name: p.name)))
        }
        Stage1XirInstr.i_field_set(payload: p) => {
            let obj = stage1_opt_copy_slot(aliases, kinds, p.obj)
            let value = stage1_opt_copy_slot(aliases, kinds, p.value)
            if obj == p.obj and value == p.value then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_field_set(payload: Stage1XirFieldSet(obj: obj, index: p.index, value: value)))
        }
        Stage1XirInstr.i_member_set(payload: p) => {
            let obj = stage1_opt_copy_slot(aliases, kinds, p.obj)
            let value = stage1_opt_copy_slot(aliases, kinds, p.value)
            if obj == p.obj and value == p.value then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_member_set(payload: Stage1XirMemberSet(obj: obj, name: p.name, value: value)))
        }
        Stage1XirInstr.i_typed_field_set(payload: p) => {
            let obj = stage1_opt_copy_slot(aliases, kinds, p.obj)
            let value = stage1_opt_copy_slot(aliases, kinds, p.value)
            if obj == p.obj and value == p.value then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_typed_field_set(payload: Stage1XirTypedFieldSet(obj: obj, name: p.name, record_id: p.record_id, index: p.index, value: value)))
        }
        Stage1XirInstr.i_choice_test(payload: p) => {
            let src = stage1_opt_copy_slot(aliases, kinds, p.src)
            if src == p.src then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_choice_test(payload: Stage1XirChoiceTest(dst: p.dst, src: src, choice_id: p.choice_id, variant_id: p.variant_id)))
        }
        Stage1XirInstr.i_call(payload: p) => {
            let args = stage1_opt_copy_slots(aliases, kinds, p.args)
            if stage1_opt_slots_same(p.args, args) then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_call(payload: Stage1XirCall(dst: p.dst, name: p.name, args: args)))
        }
        Stage1XirInstr.i_builtin(payload: p) => {
            let args = stage1_opt_copy_slots(aliases, kinds, p.args)
            if stage1_opt_slots_same(p.args, args) then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(dst: p.dst, name: p.name, args: args)))
        }
        Stage1XirInstr.i_call_closure(payload: p) => {
            let fn = stage1_opt_copy_slot(aliases, kinds, p.fn)
            let args = stage1_opt_copy_closure_args(aliases, kinds, p.args)
            if fn == p.fn and stage1_opt_closure_args_same(p.args, args) then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_call_closure(payload: Stage1XirCallClosure(dst: p.dst, fn: fn, args: args)))
        }
        Stage1XirInstr.i_make_closure(payload: p) => {
            let captures = stage1_opt_copy_slots(aliases, kinds, p.captures)
            if stage1_opt_slots_same(p.captures, captures) then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_make_closure(payload: Stage1XirMakeClosure(dst: p.dst, name: p.name, captures: captures)))
        }
        Stage1XirInstr.i_box_new(payload: p) => {
            let init = stage1_opt_copy_slot(aliases, kinds, p.init)
            if init == p.init then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_box_new(payload: Stage1XirBoxNew(dst: p.dst, init: init)))
        }
        Stage1XirInstr.i_box_get(payload: p) => {
            let box = stage1_opt_copy_slot(aliases, kinds, p.box)
            if box == p.box then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_box_get(payload: Stage1XirBoxGet(dst: p.dst, box: box)))
        }
        Stage1XirInstr.i_box_set(payload: p) => {
            let box = stage1_opt_copy_slot(aliases, kinds, p.box)
            let value = stage1_opt_copy_slot(aliases, kinds, p.value)
            if box == p.box and value == p.value then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_box_set(payload: Stage1XirBoxSet(box: box, value: value)))
        }
        Stage1XirInstr.i_channel_send(payload: p) => {
            let channel = stage1_opt_copy_slot(aliases, kinds, p.channel)
            let value = stage1_opt_copy_slot(aliases, kinds, p.value)
            if channel == p.channel and value == p.value then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_channel_send(payload: Stage1XirChannelSend(channel: channel, value: value)))
        }
        Stage1XirInstr.i_channel_receive(payload: p) => {
            let channel = stage1_opt_copy_slot(aliases, kinds, p.channel)
            if channel == p.channel then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_channel_receive(payload: Stage1XirChannelReceive(dst: p.dst, channel: channel)))
        }
        Stage1XirInstr.i_method_call(payload: p) => {
            let receiver = stage1_opt_copy_slot(aliases, kinds, p.receiver)
            let args = stage1_opt_copy_slots(aliases, kinds, p.args)
            if receiver == p.receiver and stage1_opt_slots_same(p.args, args) then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_method_call(payload: Stage1XirMethodCall(dst: p.dst, receiver: receiver, name: p.name, args: args)))
        }
        Stage1XirInstr.i_typed_list_length(payload: p) => {
            let obj = stage1_opt_copy_slot(aliases, kinds, p.obj)
            if obj == p.obj then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_typed_list_length(payload: Stage1XirTypedListLength(dst: p.dst, obj: obj)))
        }
        Stage1XirInstr.i_typed_builder_clear(payload: p) => {
            let obj = stage1_opt_copy_slot(aliases, kinds, p.obj)
            if obj == p.obj then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_typed_builder_clear(payload: Stage1XirTypedBuilderClear(dst: p.dst, obj: obj)))
        }
        Stage1XirInstr.i_typed_builder_to_string(payload: p) => {
            let obj = stage1_opt_copy_slot(aliases, kinds, p.obj)
            if obj == p.obj then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_typed_builder_to_string(payload: Stage1XirTypedBuilderToString(dst: p.dst, obj: obj)))
        }
        Stage1XirInstr.i_iter_new(payload: p) => {
            let src = stage1_opt_copy_slot(aliases, kinds, p.src)
            if src == p.src then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_iter_new(payload: Stage1XirIterNew(dst: p.dst, src: src)))
        }
        Stage1XirInstr.i_iter_step(payload: p) => {
            let iter = stage1_opt_copy_slot(aliases, kinds, p.iter)
            if iter == p.iter then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_iter_step(payload: Stage1XirIterStep(dst: p.dst, iter: iter, key: p.key, value: p.value)))
        }
        Stage1XirInstr.i_set_global(payload: p) => {
            let src = stage1_opt_copy_slot(aliases, kinds, p.src)
            if src == p.src then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_set_global(payload: Stage1XirSetGlobal(name: p.name, src: src)))
        }
        Stage1XirInstr.i_jump_if_false(payload: p) => {
            let src = stage1_opt_copy_slot(aliases, kinds, p.src)
            if src == p.src then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(src: src, label: p.label)))
        }
        Stage1XirInstr.i_jump_if_true(payload: p) => {
            let src = stage1_opt_copy_slot(aliases, kinds, p.src)
            if src == p.src then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_jump_if_true(payload: Stage1XirJumpIfTrue(src: src, label: p.label)))
        }
        Stage1XirInstr.i_return(value: value) => {
            when value is {
                Option.some(value: slot) => {
                    let src = stage1_opt_copy_slot(aliases, kinds, slot)
                    if src != slot then {
                        return stage1_opt_changed_result(Stage1XirInstr.i_return(value: Option.some(value: src)))
                    }
                }
                Option.none => { }
            }
            return stage1_opt_same_result(instr)
        }
        Stage1XirInstr.i_throw(src: src) => {
            let ns = stage1_opt_copy_slot(aliases, kinds, src)
            if ns == src then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_throw(src: ns))
        }
        Stage1XirInstr.i_set_throw(src: src) => {
            let ns = stage1_opt_copy_slot(aliases, kinds, src)
            if ns == src then {
                return stage1_opt_same_result(instr)
            }
            return stage1_opt_changed_result(Stage1XirInstr.i_set_throw(src: ns))
        }
        _ => {
            return stage1_opt_same_result(instr)
        }
    }
    return stage1_opt_same_result(instr)
}

function stage1_opt_is_block_end(instr: Stage1XirInstr) -> boolean {
    when instr is {
        Stage1XirInstr.i_jump(label: _label) => { return true }
        Stage1XirInstr.i_jump_if_false(payload: _p) => { return true }
        Stage1XirInstr.i_jump_if_true(payload: _p) => { return true }
        Stage1XirInstr.i_jump_if_throw(label: _label) => { return true }
        Stage1XirInstr.i_return(value: _value) => { return true }
        Stage1XirInstr.i_throw(src: _src) => { return true }
        Stage1XirInstr.i_rethrow => { return true }
        Stage1XirInstr.i_fail(message: _message) => { return true }
        _ => { return false }
    }
    return false
}

function stage1_opt_alias_kill(mutable aliases: {integer: integer}, slot: integer) {
    let keys = maps.keys(aliases)
    let mutable i = 0
    while i < keys.length() {
        let key = keys[i]
        let mutable drop = key == slot
        if not drop then {
            when maps.get(aliases, key) is {
                Option.some(value: target) => {
                    if target == slot then {
                        drop = true
                    }
                }
                Option.none => { }
            }
        }
        if drop then {
            maps.remove(aliases, key)
        }
        i += 1
    }
}

function stage1_opt_copy_body(body: [Stage1XirInstr], kinds: [Stage1XirScalarKind]) -> Stage1OptBodyResult {
    let mutable out: [Stage1XirInstr] = []
    let mutable aliases: {integer: integer} = {}
    let mutable changed = false
    let mutable i = 0
    while i < body.length() {
        let instr = body[i]
        let mutable is_label = false
        when instr is {
            Stage1XirInstr.i_label(label: _label) => {
                is_label = true
            }
            _ => { }
        }
        if is_label then {
            maps.clear(aliases)
            out.push(instr)
        } else {
            let res = stage1_opt_copy_instr(aliases, kinds, instr)
            let rewritten = res.instr
            if res.changed then {
                changed = true
            }
            let mutable handled_move = false
            when rewritten is {
                Stage1XirInstr.i_move(payload: p) => {
                    handled_move = true
                    let dst_root = stage1_opt_copy_resolve(aliases, p.dst)
                    if dst_root == p.src then {
                        // Destination already holds the same scalar value:
                        // the move is a no-op (this also covers dst == src).
                        changed = true
                    } else {
                        out.push(rewritten)
                        stage1_opt_alias_kill(aliases, p.dst)
                        if stage1_opt_can_alias(p.src, p.dst, kinds) then {
                            let root = stage1_opt_copy_resolve(aliases, p.src)
                            if stage1_opt_can_alias(root, p.dst, kinds) then {
                                maps.set(aliases, p.dst, root)
                            }
                        }
                    }
                }
                _ => { }
            }
            if not handled_move then {
                let ud = stage1_opt_uses_defs(rewritten)
                let mutable k = 0
                while k < ud.defs.length() {
                    stage1_opt_alias_kill(aliases, ud.defs[k])
                    k += 1
                }
                out.push(rewritten)
            }
            if stage1_opt_is_block_end(rewritten) then {
                maps.clear(aliases)
            }
        }
        i += 1
    }
    return Stage1OptBodyResult(body: out, changed: changed)
}

// ---------------------------------------------------------------- dead instruction elimination

// Conservative whitelist: only instructions that cannot trap or have side
// effects under the given static slot kinds may be dropped when their result
// is dead.  Anything uncertain (calls, allocations, bounds-checked ops, int
// arithmetic that may overflow/divide by zero, dynamic type-checking
// conversions, ...) is retained.
function stage1_opt_is_cmp_op(op: string) -> boolean {
    return op == "==" or op == "!=" or op == "<" or op == "<=" or op == ">" or op == ">="
}

function stage1_opt_can_remove_when_dead(instr: Stage1XirInstr, kinds: [Stage1XirScalarKind], allow_float: boolean) -> boolean {
    when instr is {
        Stage1XirInstr.i_const_int(payload: p) => {
            let kd = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.dst))
            return kd == 0 or kd == 1
        }
        Stage1XirInstr.i_const_float_bits(payload: p) => {
            let kd = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.dst))
            return kd == 0 or kd == 2
        }
        Stage1XirInstr.i_const_bool(payload: p) => {
            let kd = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.dst))
            return kd == 0 or kd == 3
        }
        Stage1XirInstr.i_const_char(payload: p) => {
            let kd = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.dst))
            return kd == 0 or kd == 4
        }
        Stage1XirInstr.i_const_string(payload: p) => {
            // x_make_string allocates and may be observed through GC stats.
            return false
        }
        Stage1XirInstr.i_const_unit(dst: d) => {
            return stage1_opt_kind_code(stage1_opt_kind_at(kinds, d)) == 0
        }
        Stage1XirInstr.i_const_none(dst: d) => {
            return stage1_opt_kind_code(stage1_opt_kind_at(kinds, d)) == 0
        }
        Stage1XirInstr.i_move(payload: p) => {
            let ks = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.src))
            let kd = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.dst))
            // Only same-kind scalar copies are pure copies: no trap, no
            // allocation and no GC-root effect.  Unboxing unknown -> scalar
            // may type-check/panic, boxing scalar -> unknown can allocate
            // (x_int_slow) and extends the GC root lifetime, different scalar
            // kinds convert through box/unbox helpers that may trap, and
            // unknown -> unknown copies carry GC-visible boxed values.
            return ks == kd and ks != 0
        }
        Stage1XirInstr.i_unary(payload: p) => {
            let ks = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.src))
            let kd = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.dst))
            if p.op == "not" then {
                return ks == 3 and kd == 3
            }
            if p.op == "+" then {
                return (ks == 1 and kd == 1) or (allow_float and ks == 2 and kd == 2)
            }
            if p.op == "~" then {
                return ks == 1 and kd == 1
            }
            if p.op == "-" then {
                // Float negation is non-trapping; int negation may panic on INT64_MIN.
                // Float ops are kept when the FP-environment gate is closed
                // (their exception flags may be observable through fenv).
                return allow_float and ks == 2 and kd == 2
            }
            return false
        }
        Stage1XirInstr.i_binary(payload: p) => {
            let kl = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.left))
            let kr = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.right))
            let kd = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.dst))
            let op = p.op
            if kl == 1 and kr == 1 then {
                if kd == 1 and (op == "&" or op == "|" or op == "^") then {
                    return true
                }
                if kd == 3 and stage1_opt_is_cmp_op(op) then {
                    return true
                }
                return false
            }
            if kl == 2 and kr == 2 then {
                if not allow_float then {
                    return false
                }
                if kd == 2 and (op == "+" or op == "-" or op == "*" or op == "/") then {
                    return true
                }
                if kd == 3 and stage1_opt_is_cmp_op(op) then {
                    return true
                }
                return false
            }
            if kl == 3 and kr == 3 and kd == 3 and (op == "and" or op == "or" or op == "==" or op == "!=") then {
                return true
            }
            // Char comparisons lower to the generic x_eq/x_lt helpers; x_char
            // is an immediate tag (no allocation) and comparing two chars
            // cannot trap.
            if kl == 4 and kr == 4 and kd == 3 and stage1_opt_is_cmp_op(op) then {
                return true
            }
            return false
        }
        Stage1XirInstr.i_nop => {
            return true
        }
        _ => {
            return false
        }
    }
    return false
}

function stage1_opt_bitset_has(words: [integer], slot: integer) -> boolean {
    let w = slot / 62
    let bit = slot % 62
    return ((words[w] >> bit) & 1) != 0
}

function stage1_opt_dce_body(body: [Stage1XirInstr], kinds: [Stage1XirScalarKind], slots: integer, allow_float: boolean) -> Stage1OptBodyResult {
    let n = body.length()
    if n == 0 then {
        return Stage1OptBodyResult(body: body, changed: false)
    }
    let mutable uses_rows: [[integer]] = []
    let mutable defs_rows: [[integer]] = []
    let mutable max_slot = slots - 1
    let mutable i = 0
    while i < n {
        let ud = stage1_opt_uses_defs(body[i])
        uses_rows.push(ud.uses)
        defs_rows.push(ud.defs)
        let mutable k = 0
        while k < ud.uses.length() {
            if ud.uses[k] > max_slot then {
                max_slot = ud.uses[k]
            }
            k += 1
        }
        k = 0
        while k < ud.defs.length() {
            if ud.defs[k] > max_slot then {
                max_slot = ud.defs[k]
            }
            k += 1
        }
        i += 1
    }
    let mutable ns = slots
    if ns < 1 then {
        ns = 1
    }
    if max_slot + 1 > ns then {
        ns = max_slot + 1
    }
    let nw = (ns + 61) / 62

    let mutable labels: {integer: integer} = {}
    i = 0
    while i < n {
        when body[i] is {
            Stage1XirInstr.i_label(label: lbl) => {
                maps.set(labels, lbl, i)
            }
            _ => { }
        }
        i += 1
    }

    let mutable succs: [[integer]] = []
    i = 0
    while i < n {
        let mutable row: [integer] = []
        when body[i] is {
            Stage1XirInstr.i_jump(label: lbl) => {
                when maps.get(labels, lbl) is {
                    Option.some(value: target) => {
                        row.push(target)
                    }
                    Option.none => { }
                }
            }
            Stage1XirInstr.i_jump_if_false(payload: p) => {
                if i + 1 < n then {
                    row.push(i + 1)
                }
                when maps.get(labels, p.label) is {
                    Option.some(value: target) => {
                        row.push(target)
                    }
                    Option.none => { }
                }
            }
            Stage1XirInstr.i_jump_if_true(payload: p) => {
                if i + 1 < n then {
                    row.push(i + 1)
                }
                when maps.get(labels, p.label) is {
                    Option.some(value: target) => {
                        row.push(target)
                    }
                    Option.none => { }
                }
            }
            Stage1XirInstr.i_jump_if_throw(label: lbl) => {
                if i + 1 < n then {
                    row.push(i + 1)
                }
                when maps.get(labels, lbl) is {
                    Option.some(value: target) => {
                        row.push(target)
                    }
                    Option.none => { }
                }
            }
            Stage1XirInstr.i_return(value: _value) => { }
            Stage1XirInstr.i_throw(src: _src) => { }
            Stage1XirInstr.i_rethrow => { }
            Stage1XirInstr.i_fail(message: _message) => { }
            _ => {
                if i + 1 < n then {
                    row.push(i + 1)
                }
            }
        }
        succs.push(row)
        i += 1
    }

    let mutable live_in: [[integer]] = []
    let mutable live_out: [[integer]] = []
    i = 0
    while i < n {
        let mutable row_in: [integer] = []
        let mutable row_out: [integer] = []
        let mutable w = 0
        while w < nw {
            row_in.push(0)
            row_out.push(0)
            w += 1
        }
        live_in.push(row_in)
        live_out.push(row_out)
        i += 1
    }

    let mutable changed = true
    while changed {
        changed = false
        let mutable ii = n - 1
        while ii >= 0 {
            let mutable scratch_out: [integer] = []
            let mutable w = 0
            while w < nw {
                scratch_out.push(0)
                w += 1
            }
            let slist = succs[ii]
            let mutable k = 0
            while k < slist.length() {
                let succ_live = live_in[slist[k]]
                w = 0
                while w < nw {
                    scratch_out[w] = scratch_out[w] | succ_live[w]
                    w += 1
                }
                k += 1
            }
            let mutable lo = live_out[ii]
            let mutable out_changed = false
            w = 0
            while w < nw {
                if scratch_out[w] != lo[w] then {
                    lo[w] = scratch_out[w]
                    out_changed = true
                }
                w += 1
            }
            let mutable scratch_inn: [integer] = []
            w = 0
            while w < nw {
                scratch_inn.push(scratch_out[w])
                w += 1
            }
            let defs_i = defs_rows[ii]
            k = 0
            while k < defs_i.length() {
                let def_slot = defs_i[k]
                if def_slot >= 0 and def_slot < ns then {
                    let wi = def_slot / 62
                    let bit = 1 << (def_slot % 62)
                    scratch_inn[wi] = scratch_inn[wi] & (~bit)
                }
                k += 1
            }
            let uses_i = uses_rows[ii]
            k = 0
            while k < uses_i.length() {
                let use_slot = uses_i[k]
                if use_slot >= 0 and use_slot < ns then {
                    let wi = use_slot / 62
                    let bit = 1 << (use_slot % 62)
                    scratch_inn[wi] = scratch_inn[wi] | bit
                }
                k += 1
            }
            let mutable li = live_in[ii]
            let mutable in_changed = false
            w = 0
            while w < nw {
                if scratch_inn[w] != li[w] then {
                    li[w] = scratch_inn[w]
                    in_changed = true
                }
                w += 1
            }
            if out_changed or in_changed then {
                changed = true
            }
            ii -= 1
        }
    }

    let mutable kept: [Stage1XirInstr] = []
    let mutable removed = false
    i = 0
    while i < n {
        let instr = body[i]
        let mutable drop = false
        if stage1_opt_can_remove_when_dead(instr, kinds, allow_float) then {
            let defs_i = defs_rows[i]
            let lo = live_out[i]
            let mutable any_live = false
            let mutable k = 0
            while k < defs_i.length() {
                let def_slot = defs_i[k]
                if def_slot >= 0 and def_slot < ns then {
                    if stage1_opt_bitset_has(lo, def_slot) then {
                        any_live = true
                    }
                } else {
                    // Malformed/negative slot: be conservative.
                    any_live = true
                }
                k += 1
            }
            if not any_live then {
                drop = true
                removed = true
            }
        }
        if not drop then {
            kept.push(instr)
        }
        i += 1
    }
    return Stage1OptBodyResult(body: kept, changed: removed)
}

// ---------------------------------------------------------------- nop elimination

function stage1_opt_nop_body(body: [Stage1XirInstr]) -> Stage1OptBodyResult {
    let mutable out: [Stage1XirInstr] = []
    let mutable changed = false
    let mutable i = 0
    while i < body.length() {
        when body[i] is {
            Stage1XirInstr.i_nop => { changed = true }
            _ => { out.push(body[i]) }
        }
        i += 1
    }
    return Stage1OptBodyResult(body: out, changed: changed)
}

// ---------------------------------------------------------------- trivial jump cleanup

// True when `label` occurs among consecutive label instructions immediately
// after `index` (no executable instruction between).  Jumping there is then
// identical to falling through.
function stage1_opt_label_is_next(body: [Stage1XirInstr], index: integer, label: integer) -> boolean {
    let mutable j = index + 1
    while j < body.length() {
        when body[j] is {
            Stage1XirInstr.i_label(label: found_label) => {
                if found_label == label then {
                    return true
                }
            }
            _ => {
                return false
            }
        }
        j += 1
    }
    return false
}

function stage1_opt_jump_cleanup_body(body: [Stage1XirInstr]) -> Stage1OptBodyResult {
    let mutable out: [Stage1XirInstr] = []
    let mutable changed = false
    let mutable i = 0
    while i < body.length() {
        let instr = body[i]
        let mutable drop = false
        when instr is {
            Stage1XirInstr.i_jump(label: lbl) => {
                if stage1_opt_label_is_next(body, i, lbl) then {
                    drop = true
                    changed = true
                }
            }
            _ => { }
        }
        if not drop then {
            out.push(instr)
        }
        i += 1
    }
    return Stage1OptBodyResult(body: out, changed: changed)
}

// ---------------------------------------------------------------- unreachable code

// Unconditional terminators stop fallthrough until the next label.
// `i_set_throw` is deliberately excluded: it installs a pending exception but
// execution continues to the following instructions.
function stage1_opt_is_terminator(instr: Stage1XirInstr) -> boolean {
    when instr is {
        Stage1XirInstr.i_jump(label: _label) => { return true }
        Stage1XirInstr.i_return(value: _value) => { return true }
        Stage1XirInstr.i_throw(src: _src) => { return true }
        Stage1XirInstr.i_rethrow => { return true }
        Stage1XirInstr.i_fail(message: _message) => { return true }
        _ => { return false }
    }
    return false
}

function stage1_opt_unreachable_body(body: [Stage1XirInstr]) -> Stage1OptBodyResult {
    let mutable out: [Stage1XirInstr] = []
    let mutable changed = false
    let mutable reachable = true
    let mutable i = 0
    while i < body.length() {
        let instr = body[i]
        let mutable is_label = false
        when instr is {
            Stage1XirInstr.i_label(label: _label) => {
                is_label = true
            }
            _ => { }
        }
        if is_label then {
            reachable = true
            out.push(instr)
        } else if reachable then {
            out.push(instr)
            if stage1_opt_is_terminator(instr) then {
                reachable = false
            }
        } else {
            changed = true
        }
        i += 1
    }
    return Stage1OptBodyResult(body: out, changed: changed)
}

// ---------------------------------------------------------------- dead label cleanup

function stage1_opt_dead_label_body(body: [Stage1XirInstr]) -> Stage1OptBodyResult {
    let mutable referenced: {integer: integer} = {}
    let mutable i = 0
    while i < body.length() {
        when body[i] is {
            Stage1XirInstr.i_jump(label: lbl) => {
                maps.set(referenced, lbl, 1)
            }
            Stage1XirInstr.i_jump_if_false(payload: p) => {
                maps.set(referenced, p.label, 1)
            }
            Stage1XirInstr.i_jump_if_true(payload: p) => {
                maps.set(referenced, p.label, 1)
            }
            Stage1XirInstr.i_jump_if_throw(label: lbl) => {
                maps.set(referenced, lbl, 1)
            }
            _ => { }
        }
        i += 1
    }
    let mutable out: [Stage1XirInstr] = []
    let mutable changed = false
    i = 0
    while i < body.length() {
        let instr = body[i]
        let mutable drop = false
        when instr is {
            Stage1XirInstr.i_label(label: lbl) => {
                when maps.get(referenced, lbl) is {
                    Option.some(value: _v) => { }
                    Option.none => {
                        drop = true
                        changed = true
                    }
                }
            }
            _ => { }
        }
        if not drop then {
            out.push(instr)
        }
        i += 1
    }
    return Stage1OptBodyResult(body: out, changed: changed)
}

// ---------------------------------------------------------------- jump threading

// Resolves a label whose block starts (after any labels) with an unconditional
// jump to the final non-forwarding label.  Cycles or chains longer than 16
// hops return `start` unchanged so the pass never oscillates.
function stage1_opt_thread_resolve(forward: {integer: integer}, start: integer) -> integer {
    let mutable cur = start
    let mutable steps = 0
    let mutable seen: {integer: integer} = {}
    maps.set(seen, start, 1)
    while steps < 16 {
        when maps.get(forward, cur) is {
            Option.some(value: next) => {
                if next == cur or next == start then {
                    return start
                }
                when maps.get(seen, next) is {
                    Option.some(value: _v) => {
                        return start
                    }
                    Option.none => {
                        maps.set(seen, next, 1)
                    }
                }
                cur = next
                steps += 1
            }
            Option.none => {
                return cur
            }
        }
    }
    return start
}

function stage1_opt_thread_body(body: [Stage1XirInstr]) -> Stage1OptBodyResult {
    let mutable forward: {integer: integer} = {}
    let mutable i = 0
    while i < body.length() {
        when body[i] is {
            Stage1XirInstr.i_label(label: lbl) => {
                let mutable j = i + 1
                let mutable found = false
                while j < body.length() and not found {
                    let mutable next_is_label = false
                    when body[j] is {
                        Stage1XirInstr.i_label(label: _inner) => {
                            next_is_label = true
                        }
                        _ => { }
                    }
                    if next_is_label then {
                        j += 1
                    } else {
                        found = true
                        when body[j] is {
                            Stage1XirInstr.i_jump(label: target) => {
                                maps.set(forward, lbl, target)
                            }
                            _ => { }
                        }
                    }
                }
            }
            _ => { }
        }
        i += 1
    }
    let mutable out: [Stage1XirInstr] = []
    let mutable changed = false
    i = 0
    while i < body.length() {
        let instr = body[i]
        let mutable replacement = instr
        let mutable rewritten = false
        when instr is {
            Stage1XirInstr.i_jump(label: lbl) => {
                let resolved = stage1_opt_thread_resolve(forward, lbl)
                if resolved != lbl then {
                    replacement = Stage1XirInstr.i_jump(label: resolved)
                    rewritten = true
                }
            }
            Stage1XirInstr.i_jump_if_false(payload: p) => {
                let resolved = stage1_opt_thread_resolve(forward, p.label)
                if resolved != p.label then {
                    replacement = Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
                        src: p.src, label: resolved))
                    rewritten = true
                }
            }
            Stage1XirInstr.i_jump_if_true(payload: p) => {
                let resolved = stage1_opt_thread_resolve(forward, p.label)
                if resolved != p.label then {
                    replacement = Stage1XirInstr.i_jump_if_true(payload: Stage1XirJumpIfTrue(
                        src: p.src, label: resolved))
                    rewritten = true
                }
            }
            Stage1XirInstr.i_jump_if_throw(label: lbl) => {
                let resolved = stage1_opt_thread_resolve(forward, lbl)
                if resolved != lbl then {
                    replacement = Stage1XirInstr.i_jump_if_throw(label: resolved)
                    rewritten = true
                }
            }
            _ => { }
        }
        if rewritten then {
            changed = true
        }
        out.push(replacement)
        i += 1
    }
    return Stage1OptBodyResult(body: out, changed: changed)
}

// ---------------------------------------------------------------- branch simplification

// Index of the first non-label instruction after `index`, or -1.
function stage1_opt_next_non_label(body: [Stage1XirInstr], index: integer) -> integer {
    let mutable j = index + 1
    while j < body.length() {
        let mutable is_label = false
        when body[j] is {
            Stage1XirInstr.i_label(label: _l) => {
                is_label = true
            }
            _ => { }
        }
        if not is_label then {
            return j
        }
        j += 1
    }
    return -1
}

// Block-local boolean negation tracking and conditional-branch simplification:
//   - `not (not x)` on static bool slots becomes a move from x;
//   - `if_false (not x) L` / `if_true (not x) L` flips the branch condition;
//   - a conditional branch to the immediately following label is removed;
//   - a conditional branch whose fallthrough block starts with an unconditional
//     jump to the same target is removed.
// The last two rules require a static bool condition slot: for an unknown-kind
// condition the codegen `x_bool_req` type check may panic, so the branch (and
// that panic) must stay.
function stage1_opt_branch_body(body: [Stage1XirInstr], kinds: [Stage1XirScalarKind]) -> Stage1OptBodyResult {
    let mutable out: [Stage1XirInstr] = []
    let mutable negated: {integer: integer} = {}
    let mutable changed = false
    let mutable i = 0
    while i < body.length() {
        let instr = body[i]
        let mutable is_label = false
        when instr is {
            Stage1XirInstr.i_label(label: _l) => {
                is_label = true
            }
            _ => { }
        }
        if is_label then {
            maps.clear(negated)
            out.push(instr)
        } else {
            let mutable handled = false
            let mutable emitted: [Stage1XirInstr] = []
            when instr is {
                Stage1XirInstr.i_unary(payload: p) => {
                    let ks = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.src))
                    let kd = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.dst))
                    if p.op == "not" and ks == 3 and kd == 3 then {
                        handled = true
                        when maps.get(negated, p.src) is {
                            Option.some(value: orig) => {
                                stage1_opt_alias_kill(negated, p.dst)
                                emitted.push(Stage1XirInstr.i_move(payload: Stage1XirMove(dst: p.dst, src: orig)))
                                changed = true
                            }
                            Option.none => {
                                stage1_opt_alias_kill(negated, p.dst)
                                if p.dst != p.src then {
                                    maps.set(negated, p.dst, p.src)
                                }
                                emitted.push(instr)
                            }
                        }
                    }
                }
                Stage1XirInstr.i_move(payload: p) => {
                    if p.dst == p.src then {
                        handled = true
                        emitted.push(instr)
                    } else {
                        let ks = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.src))
                        let kd = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.dst))
                        if ks == 3 and kd == 3 then {
                            handled = true
                            let src_neg = maps.get(negated, p.src)
                            stage1_opt_alias_kill(negated, p.dst)
                            when src_neg is {
                                Option.some(value: orig) => {
                                    if orig != p.dst then {
                                        maps.set(negated, p.dst, orig)
                                    }
                                }
                                Option.none => { }
                            }
                            emitted.push(instr)
                        }
                    }
                }
                Stage1XirInstr.i_jump_if_false(payload: p) => {
                    handled = true
                    let src_kind = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.src))
                    let mutable inverted = false
                    let mutable src_slot = p.src
                    when maps.get(negated, p.src) is {
                        Option.some(value: orig) => {
                            if src_kind == 3 and stage1_opt_kind_code(stage1_opt_kind_at(kinds, orig)) == 3 then {
                                inverted = true
                                src_slot = orig
                            }
                        }
                        Option.none => { }
                    }
                    let mutable drop = false
                    if src_kind == 3 and stage1_opt_label_is_next(body, i, p.label) then {
                        drop = true
                    }
                    if not drop and src_kind == 3 then {
                        let next_idx = stage1_opt_next_non_label(body, i)
                        if next_idx >= 0 then {
                            when body[next_idx] is {
                                Stage1XirInstr.i_jump(label: jump_target) => {
                                    if jump_target == p.label then {
                                        drop = true
                                    }
                                }
                                _ => { }
                            }
                        }
                    }
                    if drop then {
                        changed = true
                    } else if inverted then {
                        emitted.push(Stage1XirInstr.i_jump_if_true(payload: Stage1XirJumpIfTrue(
                            src: src_slot, label: p.label)))
                        changed = true
                    } else {
                        emitted.push(instr)
                    }
                }
                Stage1XirInstr.i_jump_if_true(payload: p) => {
                    handled = true
                    let src_kind = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.src))
                    let mutable inverted = false
                    let mutable src_slot = p.src
                    when maps.get(negated, p.src) is {
                        Option.some(value: orig) => {
                            if src_kind == 3 and stage1_opt_kind_code(stage1_opt_kind_at(kinds, orig)) == 3 then {
                                inverted = true
                                src_slot = orig
                            }
                        }
                        Option.none => { }
                    }
                    let mutable drop = false
                    if src_kind == 3 and stage1_opt_label_is_next(body, i, p.label) then {
                        drop = true
                    }
                    if not drop and src_kind == 3 then {
                        let next_idx = stage1_opt_next_non_label(body, i)
                        if next_idx >= 0 then {
                            when body[next_idx] is {
                                Stage1XirInstr.i_jump(label: jump_target) => {
                                    if jump_target == p.label then {
                                        drop = true
                                    }
                                }
                                _ => { }
                            }
                        }
                    }
                    if drop then {
                        changed = true
                    } else if inverted then {
                        emitted.push(Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(
                            src: src_slot, label: p.label)))
                        changed = true
                    } else {
                        emitted.push(instr)
                    }
                }
                _ => { }
            }
            if not handled then {
                let ud = stage1_opt_uses_defs(instr)
                let mutable k = 0
                while k < ud.defs.length() {
                    stage1_opt_alias_kill(negated, ud.defs[k])
                    k += 1
                }
                emitted.push(instr)
            }
            let mutable e = 0
            while e < emitted.length() {
                out.push(emitted[e])
                e += 1
            }
            if stage1_opt_is_block_end(instr) then {
                maps.clear(negated)
            }
        }
        i += 1
    }
    return Stage1OptBodyResult(body: out, changed: changed)
}

// ---------------------------------------------------------------- strength reduction (int power-of-two div/rem, mul 2)

// Stage1 strength reduction for statically typed int binary operations whose
// divisor is a known power of two (|d| = 2^k, k in 1..62; d = -1 and
// INT64_MIN are excluded).  Every replacement sequence preserves the checked
// int64 semantics of the generic fast path (`div` / `rem` in
// stage1_codegen.x): the divisor is non-zero and not -1, so neither division
// by zero nor INT64_MIN / -1 can occur, and the bias formula
//   bias = (x >> 63) & (|d| - 1)
// makes `x + bias` overflow-free for every int64 x (x >= 0 adds 0, x < 0 adds
// at most 2^62 - 1 and stays <= 2^62 - 2), so no replacement trap is
// introduced.  For x / d: q = (x + bias) >> k, negated when d < 0; since
// |q| <= 2^62 the negation cannot trap.  For x % d: r = ((x + bias) & (|d| -
// 1)) - bias.  `x * 2` becomes `x + x` (checked add traps exactly when
// checked mul by 2 overflows).  Checked `x * 2^k` for k > 1 is deliberately
// NOT rewritten to `<<`: the `<<` fast path wraps on overflow while `*`
// traps.
//
// The divisor constant is tracked block-locally (`i_const_int` definitions,
// killed at labels and on any redefinition of the slot) and cross-block for
// slots that are `i_const_int` in exactly one position of the function and
// never otherwise defined.  Replacement uses fresh int temporaries appended
// to the body; the caller extends `xslot_kinds`/`xnslots` when the pass
// reports `fresh_slots`.  The pass is idempotent: rewritten operations never
// match again (their operands are non-const ints and the op is `>>`, `&`, `+`,
// `-`, `*`).

record Stage1OptStrengthResult {
    body: [Stage1XirInstr],
    changed: boolean,
    fresh_slots: integer,
}

function stage1_opt_sr_is_pow2(d: integer) -> boolean {
    if d < 2 then {
        return false
    }
    return (d & (d - 1)) == 0
}

function stage1_opt_sr_pow2_log2(d: integer) -> integer {
    let mutable k = 0
    let mutable v = d
    while v > 1 {
        v = v >> 1
        k += 1
    }
    return k
}

function stage1_opt_sr_int64_min() -> integer {
    return stage1_opt_int64_min()
}

function stage1_opt_sr_int_const_instr(dst: integer, value: integer) -> Stage1XirInstr {
    return Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: dst, value: value))
}

function stage1_opt_sr_div_seq(mutable fresh: [integer], base: integer, dst: integer, x: integer, d: integer, k: integer, negative: boolean) -> [Stage1XirInstr] {
    let mutable out: [Stage1XirInstr] = []
    let c63 = base + fresh.length()
    fresh.push(0)
    let t_sign = base + fresh.length()
    fresh.push(0)
    let c_mask = base + fresh.length()
    fresh.push(0)
    let t_bias = base + fresh.length()
    fresh.push(0)
    let t_sum = base + fresh.length()
    fresh.push(0)
    let c_k = base + fresh.length()
    fresh.push(0)
    out.push(stage1_opt_sr_int_const_instr(c63, 63))
    out.push(Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: t_sign, op: ">>", left: x, right: c63)))
    out.push(stage1_opt_sr_int_const_instr(c_mask, d - 1))
    out.push(Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: t_bias, op: "&", left: t_sign, right: c_mask)))
    out.push(Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: t_sum, op: "+", left: x, right: t_bias)))
    out.push(stage1_opt_sr_int_const_instr(c_k, k))
    if negative then {
        let t_q = base + fresh.length()
        fresh.push(0)
        out.push(Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: t_q, op: ">>", left: t_sum, right: c_k)))
        out.push(Stage1XirInstr.i_unary(payload: Stage1XirUnary(dst: dst, op: "-", src: t_q)))
    } else {
        out.push(Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: dst, op: ">>", left: t_sum, right: c_k)))
    }
    return out
}

function stage1_opt_sr_rem_seq(mutable fresh: [integer], base: integer, dst: integer, x: integer, d: integer) -> [Stage1XirInstr] {
    let mutable out: [Stage1XirInstr] = []
    let c63 = base + fresh.length()
    fresh.push(0)
    let t_sign = base + fresh.length()
    fresh.push(0)
    let c_mask = base + fresh.length()
    fresh.push(0)
    let t_bias = base + fresh.length()
    fresh.push(0)
    let t_sum = base + fresh.length()
    fresh.push(0)
    let t_low = base + fresh.length()
    fresh.push(0)
    out.push(stage1_opt_sr_int_const_instr(c63, 63))
    out.push(Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: t_sign, op: ">>", left: x, right: c63)))
    out.push(stage1_opt_sr_int_const_instr(c_mask, d - 1))
    out.push(Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: t_bias, op: "&", left: t_sign, right: c_mask)))
    out.push(Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: t_sum, op: "+", left: x, right: t_bias)))
    out.push(Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: t_low, op: "&", left: t_sum, right: c_mask)))
    out.push(Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: dst, op: "-", left: t_low, right: t_bias)))
    return out
}

// Count definitions per slot across the body; returns a list of definition
// counts (slots >= list length count as 0 when looked up via helper).
function stage1_opt_sr_append_defs(ud: Stage1OptUsesDefs, mutable defs: [integer]) -> [integer] {
    let mutable di = 0
    while di < ud.defs.length() {
        let d = ud.defs[di]
        if d >= 0 and d < defs.length() then {
            defs[d] += 1
        }
        di += 1
    }
    return defs
}

function stage1_opt_strength_reduce_body(body: [Stage1XirInstr], kinds: [Stage1XirScalarKind]) -> Stage1OptStrengthResult {
    let nslots = kinds.length()
    let mutable def_counts: [integer] = []
    let mutable i = 0
    while i < nslots {
        def_counts.push(0)
        i += 1
    }
    i = 0
    while i < body.length() {
        let ud = stage1_opt_uses_defs(body[i])
        def_counts = stage1_opt_sr_append_defs(ud, def_counts)
        i += 1
    }
    // Single constant-int definitions that are never otherwise defined.
    let mutable ghas: [boolean] = []
    let mutable gval: [integer] = []
    i = 0
    while i < nslots {
        ghas.push(false)
        gval.push(0)
        i += 1
    }
    i = 0
    while i < body.length() {
        when body[i] is {
            Stage1XirInstr.i_const_int(payload: p) => {
                if p.dst >= 0 and p.dst < nslots and def_counts[p.dst] == 1 then {
                    ghas[p.dst] = true
                    gval[p.dst] = p.value
                }
            }
            _ => { }
        }
        i += 1
    }
    let mutable local_const: {integer: integer} = {}
    let mutable out: [Stage1XirInstr] = []
    let mutable fresh: [integer] = []
    let mutable changed = false
    i = 0
    while i < body.length() {
        let instr = body[i]
        let mutable handled = false
        when instr is {
            Stage1XirInstr.i_label(label: _label) => {
                maps.clear(local_const)
            }
            Stage1XirInstr.i_const_int(payload: p) => {
                maps.set(local_const, p.dst, p.value)
            }
            Stage1XirInstr.i_binary(payload: p) => {
                let kd = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.dst))
                let kl = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.left))
                let kr = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.right))
                if kd == 1 and kl == 1 and kr == 1 then {
                    let op = p.op
                    if op == "/" or op == "%" or op == "*" then {
                        let lknown = maps.contains_key(local_const, p.left) or ghas[p.left]
                        let mutable rknown = false
                        let mutable rv = 0
                        when maps.get(local_const, p.right) is {
                            Option.some(value: cv) => { rknown = true; rv = cv }
                            Option.none => {
                                if ghas[p.right] then {
                                    rknown = true
                                    rv = gval[p.right]
                                }
                            }
                        }
                        if rknown and not lknown then {
                            if op == "*" and rv == 2 then {
                                out.push(Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: p.dst, op: "+", left: p.left, right: p.left)))
                                handled = true
                                changed = true
                            } else if op == "/" and rv >= 2 and stage1_opt_sr_is_pow2(rv) then {
                                let seq = stage1_opt_sr_div_seq(fresh, nslots, p.dst, p.left, rv, stage1_opt_sr_pow2_log2(rv), false)
                                let mutable si = 0
                                while si < seq.length() {
                                    out.push(seq[si])
                                    si += 1
                                }
                                handled = true
                                changed = true
                            } else if op == "/" and rv <= -2 and rv != stage1_opt_sr_int64_min() then {
                                let ad = -rv
                                if stage1_opt_sr_is_pow2(ad) then {
                                    let seq = stage1_opt_sr_div_seq(fresh, nslots, p.dst, p.left, ad, stage1_opt_sr_pow2_log2(ad), true)
                                    let mutable si = 0
                                    while si < seq.length() {
                                        out.push(seq[si])
                                        si += 1
                                    }
                                    handled = true
                                    changed = true
                                }
                            } else if op == "%" and rv >= 2 and stage1_opt_sr_is_pow2(rv) then {
                                let seq = stage1_opt_sr_rem_seq(fresh, nslots, p.dst, p.left, rv)
                                let mutable si = 0
                                while si < seq.length() {
                                    out.push(seq[si])
                                    si += 1
                                }
                                handled = true
                                changed = true
                            } else if op == "%" and rv <= -2 and rv != stage1_opt_sr_int64_min() then {
                                let ad = -rv
                                if stage1_opt_sr_is_pow2(ad) then {
                                    let seq = stage1_opt_sr_rem_seq(fresh, nslots, p.dst, p.left, ad)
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
                }
            }
            _ => { }
        }
        if not handled then {
            out.push(instr)
        }
        // Any definition (including the original instruction's dst) kills a
        // tracked block-local constant unless the instruction itself is the
        // const_int recorded above.
        when instr is {
            Stage1XirInstr.i_const_int(payload: _p) => { }
            _ => {
                let ud = stage1_opt_uses_defs(instr)
                let mutable di = 0
                while di < ud.defs.length() {
                    maps.remove(local_const, ud.defs[di])
                    di += 1
                }
            }
        }
        i += 1
    }
    return Stage1OptStrengthResult(body: out, changed: changed, fresh_slots: fresh.length())
}

// ---------------------------------------------------------------- small-function inlining (XIR)

// Mirrors the MIR/SSA small-function inliner at the XIR level.  A call
// `i_call(dst, name, args)` is replaced with a copy of the callee body when
// the callee:
//   - is a plain XIR function (not naked, no closure captures, no params that
//     live in the slot kind table beyond the declared signature);
//   - has at most `stage1_opt_inline_max_instrs()` (= 6) instructions;
//   - has a single basic block: its body contains no labels and no control
//     transfers/throws/fails/rethrows (only straight-line pure/scalar
//     instructions followed by exactly one `i_return` with a value);
//   - every instruction is one of the scalar fast-path operations whose
//     semantics match checked int/bool/float arithmetic already handled by
//     the optimizer: scalar constants, unary/binary ops, moves, conversions
//     int<->float, comparisons.  Calls, builtins, method calls, allocations,
//     loads/stores and other potentially effectful instructions exclude the
//     callee (conservative, no interprocedural effect analysis).
//   - the callee is called at 1..`stage1_opt_inline_max_call_sites()` (= 4)
//     call sites in the whole program (keeps code size bounded).
// The callee's body is cloned into the caller with fresh slots appended to
// the caller's slot space (offset = old slot count); arguments are copied
// into the cloned parameter slots, all other slots are remapped by the same
// offset, and the callee's returned slot is copied to the call destination.
// Inlining preserves trap behavior exactly: the generic fallback of each
// checked operation traps with the same message as the call would, and no
// trapping instruction is dropped or speculated.  Callees with unknown/boxed
// slot kinds or non-scalar signatures are not inlined.  The caller's
// `xslot_kinds` metadata is extended with the callee's per-slot kinds for the
// cloned slots and `xnslots` grows by the callee's slot count; the callee's
// existing slot numbers are not changed, only offset by the caller's old slot
// count.  Cloned slots therefore keep the callee's static scalar kinds and
// take the same checked fast paths (same panic messages) as the original
// callee body.

record Stage1OptInlineResult {
    body: [Stage1XirInstr],
    changed: boolean,
    fresh_slots: integer,
    inlined: integer,
    fresh_kinds: [Stage1XirScalarKind],
}

function stage1_opt_inline_max_instrs() -> integer {
    return 6
}

function stage1_opt_inline_max_call_sites() -> integer {
    return 4
}

function stage1_opt_inline_find_func(prog: Stage1XirProgram, name: string) -> Option<Stage1XirFunc> {
    let mutable i = 0
    while i < prog.functions.length() {
        if prog.functions[i].xname == name then {
            return Option.some(value: prog.functions[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_opt_inline_call_counts(prog: Stage1XirProgram) -> {string: integer} {
    let mutable counts: {string: integer} = {}
    let mutable fi = 0
    while fi < prog.functions.length() {
        let body = prog.functions[fi].xbody
        let mutable ii = 0
        while ii < body.length() {
            when body[ii] is {
                Stage1XirInstr.i_call(payload: p) => {
                    let mutable n = 0
                    when maps.get(counts, p.name) is {
                        Option.some(value: existing) => { n = existing }
                        Option.none => { }
                    }
                    maps.set(counts, p.name, n + 1)
                }
                _ => { }
            }
            ii += 1
        }
        fi += 1
    }
    return counts
}

function stage1_opt_inline_count_of(counts: {string: integer}, name: string) -> integer {
    when maps.get(counts, name) is {
        Option.some(value: n) => { return n }
        Option.none => { }
    }
    return 0
}

function stage1_opt_inline_kind_code(kinds: [Stage1XirScalarKind], slot: integer) -> integer {
    return stage1_opt_kind_code(stage1_opt_kind_at(kinds, slot))
}

function stage1_opt_inline_instr_ok(instr: Stage1XirInstr, kinds: [Stage1XirScalarKind]) -> boolean {
    when instr is {
        Stage1XirInstr.i_const_int(payload: p) => {
            return stage1_opt_inline_kind_code(kinds, p.dst) == 1
        }
        Stage1XirInstr.i_const_bool(payload: p) => {
            return stage1_opt_inline_kind_code(kinds, p.dst) == 3
        }
        Stage1XirInstr.i_const_float_bits(payload: p) => {
            return stage1_opt_inline_kind_code(kinds, p.dst) == 2
        }
        Stage1XirInstr.i_const_char(payload: p) => {
            return stage1_opt_inline_kind_code(kinds, p.dst) == 4
        }
        Stage1XirInstr.i_move(payload: p) => {
            let ks = stage1_opt_inline_kind_code(kinds, p.src)
            let kd = stage1_opt_inline_kind_code(kinds, p.dst)
            return ks != 0 and ks == kd
        }
        Stage1XirInstr.i_unary(payload: p) => {
            let ks = stage1_opt_inline_kind_code(kinds, p.src)
            let kd = stage1_opt_inline_kind_code(kinds, p.dst)
            return ks != 0 and ks == kd
        }
        Stage1XirInstr.i_binary(payload: p) => {
            let kl = stage1_opt_inline_kind_code(kinds, p.left)
            let kr = stage1_opt_inline_kind_code(kinds, p.right)
            let kd = stage1_opt_inline_kind_code(kinds, p.dst)
            return kl != 0 and kl == kr and (kd == kl or (kl == 1 and kd == 3))
        }
        Stage1XirInstr.i_as_type(payload: p) => {
            let ks = stage1_opt_inline_kind_code(kinds, p.src)
            let kd = stage1_opt_inline_kind_code(kinds, p.dst)
            return ks != 0 and kd != 0
        }
        _ => { return false }
    }
    return false
}

function stage1_opt_inline_callee_ok(callee: Stage1XirFunc, call_sites: integer) -> boolean {
    if call_sites < 1 or call_sites > stage1_opt_inline_max_call_sites() then {
        return false
    }
    if callee.xnaked or callee.xcapture_count != 0 then {
        return false
    }
    let ret_code = stage1_opt_kind_code(callee.xret_kind)
    if ret_code == 0 then {
        return false
    }
    let body = callee.xbody
    if body.length() < 1 then {
        return false
    }
    let mutable i = 0
    let mutable saw_return = false
    let mutable real_instrs = 0
    while i < body.length() and not saw_return {
        when body[i] is {
            Stage1XirInstr.i_label(label: _label) => { return false }
            Stage1XirInstr.i_return(value: rv) => {
                when rv is {
                    Option.some(value: slot) => {
                        if stage1_opt_inline_kind_code(callee.xslot_kinds, slot) != ret_code then {
                            return false
                        }
                        saw_return = true
                    }
                    Option.none => { return false }
                }
            }
            _ => {
                if real_instrs >= stage1_opt_inline_max_instrs() then {
                    return false
                }
                if not stage1_opt_inline_instr_ok(body[i], callee.xslot_kinds) then {
                    return false
                }
                real_instrs += 1
            }
        }
        i += 1
    }
    if not saw_return then {
        return false
    }
    // Parameters must be distinct scalar slots with known kinds.
    let mutable pi = 0
    while pi < callee.xparams.length() {
        let pslot = callee.xparams[pi]
        if pslot < 0 or pslot >= callee.xnslots then {
            return false
        }
        if stage1_opt_inline_kind_code(callee.xslot_kinds, pslot) == 0 then {
            return false
        }
        pi += 1
    }
    return true
}

function stage1_opt_inline_remap_slot(slot: integer, base: integer) -> integer {
    if slot < 0 then {
        return slot
    }
    return base + slot
}

function stage1_opt_inline_remap_instr(instr: Stage1XirInstr, base: integer) -> Stage1XirInstr {
    when instr is {
        Stage1XirInstr.i_const_int(payload: p) => {
            return Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: base + p.dst, value: p.value))
        }
        Stage1XirInstr.i_const_bool(payload: p) => {
            return Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: base + p.dst, value: p.value))
        }
        Stage1XirInstr.i_const_float_bits(payload: p) => {
            return Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(dst: base + p.dst, bits: p.bits))
        }
        Stage1XirInstr.i_const_char(payload: p) => {
            return Stage1XirInstr.i_const_char(payload: Stage1XirConstChar(dst: base + p.dst, value: p.value))
        }
        Stage1XirInstr.i_move(payload: p) => {
            return Stage1XirInstr.i_move(payload: Stage1XirMove(dst: base + p.dst, src: base + p.src))
        }
        Stage1XirInstr.i_unary(payload: p) => {
            return Stage1XirInstr.i_unary(payload: Stage1XirUnary(dst: base + p.dst, op: p.op, src: base + p.src))
        }
        Stage1XirInstr.i_binary(payload: p) => {
            return Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: base + p.dst, op: p.op, left: base + p.left, right: base + p.right))
        }
        Stage1XirInstr.i_as_type(payload: p) => {
            return Stage1XirInstr.i_as_type(payload: Stage1XirAsType(dst: base + p.dst, src: base + p.src, ty: p.ty))
        }
        _ => { return instr }
    }
    return instr
}

function stage1_opt_inline_func(prog: Stage1XirProgram, f: Stage1XirFunc, counts: {string: integer}) -> Stage1OptInlineResult {
    let mutable body = f.xbody
    let mutable base = f.xnslots
    let mutable inlined = 0
    let mutable changed = false
    let mutable fresh_kinds: [Stage1XirScalarKind] = []
    let mutable out: [Stage1XirInstr] = []
    let mutable i = 0
    while i < body.length() {
        let instr = body[i]
        let mutable handled = false
        when instr is {
            Stage1XirInstr.i_call(payload: p) => {
                // Self-recursion is never inlined.
                if p.name != f.xname then {
                    when stage1_opt_inline_find_func(prog, p.name) is {
                        Option.some(value: callee) => {
                            let cs = stage1_opt_inline_count_of(counts, p.name)
                            if stage1_opt_inline_callee_ok(callee, cs) and p.args.length() == callee.xparams.length() then {
                                // Verify destination kind compatibility for value-returning calls.
                                let dst_code = stage1_opt_inline_kind_code(f.xslot_kinds, p.dst)
                                let ret_code = stage1_opt_kind_code(callee.xret_kind)
                                if dst_code == ret_code and ret_code != 0 then {
                                    let mutable args_ok = true
                                    let mutable ai = 0
                                    while ai < p.args.length() {
                                        let ac = stage1_opt_inline_kind_code(f.xslot_kinds, p.args[ai])
                                        let pc = stage1_opt_inline_kind_code(callee.xslot_kinds, callee.xparams[ai])
                                        if ac != pc then {
                                            args_ok = false
                                        }
                                        ai += 1
                                    }
                                    if args_ok then {
                                        // Copy arguments into the cloned parameter slots.
                                        let mutable pi = 0
                                        while pi < callee.xparams.length() {
                                            out.push(Stage1XirInstr.i_move(payload: Stage1XirMove(
                                                dst: base + callee.xparams[pi], src: p.args[pi])))
                                            pi += 1
                                        }
                                        // Clone the callee instructions except the trailing return.
                                        let cbody = callee.xbody
                                        let mutable ci = 0
                                        let mutable ret_slot = -1
                                        while ci < cbody.length() and ret_slot < 0 {
                                            when cbody[ci] is {
                                                Stage1XirInstr.i_return(value: rv) => {
                                                    when rv is {
                                                        Option.some(value: slot) => { ret_slot = slot }
                                                        Option.none => { }
                                                    }
                                                }
                                                _ => {
                                                    out.push(stage1_opt_inline_remap_instr(cbody[ci], base))
                                                }
                                            }
                                            ci += 1
                                        }
                                        if ret_slot >= 0 then {
                                            let callee_slots = callee.xnslots
                                            let mutable cki = 0
                                            while cki < callee_slots {
                                                let sk = callee.xslot_kinds[cki]
                                                fresh_kinds.push(sk)
                                                cki += 1
                                            }
                                            out.push(Stage1XirInstr.i_move(payload: Stage1XirMove(
                                                dst: p.dst, src: base + ret_slot)))
                                            base = base + callee_slots
                                            inlined += 1
                                            changed = true
                                            handled = true
                                        }
                                    }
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
            out.push(instr)
        }
        i += 1
    }
    return Stage1OptInlineResult(body: out, changed: changed, fresh_slots: base - f.xnslots, inlined: inlined, fresh_kinds: fresh_kinds)
}

// Inline once across the whole program.  Returns the updated program, the
// total number of inlined call sites, and the per-function changed bodies.
record Stage1OptInlinePassResult {
    program: Stage1XirProgram,
    inlined: integer,
    changed: boolean,
}

function stage1_opt_inline_program_once(prog: Stage1XirProgram) -> Stage1OptInlinePassResult {
    let counts = stage1_opt_inline_call_counts(prog)
    let mutable funcs: [Stage1XirFunc] = []
    let mutable total = 0
    let mutable did_inline = false
    let mutable fi = 0
    while fi < prog.functions.length() {
        let f = prog.functions[fi]
        let r = stage1_opt_inline_func(prog, f, counts)
        if r.inlined > 0 then {
            did_inline = true
            total += r.inlined
            let mutable kinds: [Stage1XirScalarKind] = []
            let mutable ki = 0
            while ki < f.xslot_kinds.length() {
                kinds.push(f.xslot_kinds[ki])
                ki += 1
            }
            // Cloned slots inherit the callee's static scalar kinds (a
            // transpiler artifact, not slot renumbering of existing slots);
            // the trailing return copy uses the caller's destination slot.
            let mutable ci = 0
            while ci < r.fresh_kinds.length() {
                kinds.push(r.fresh_kinds[ci])
                ci += 1
            }
            let new_total = f.xnslots + r.fresh_slots
            while kinds.length() < new_total {
                kinds.push(Stage1XirScalarKind.sk_unknown)
            }
            funcs.push(Stage1XirFunc(
                xname: f.xname,
                xparams: f.xparams,
                xnslots: new_total,
                xbody: r.body,
                xpos: f.xpos,
                xslot_kinds: kinds,
                xret_kind: f.xret_kind,
                xcapture_count: f.xcapture_count,
                xparam_names: f.xparam_names,
                xnaked: f.xnaked))
        } else {
            funcs.push(f)
        }
        fi += 1
    }
    return Stage1OptInlinePassResult(
        program: Stage1XirProgram(
            functions: funcs,
            globals: prog.globals,
            global_kinds: prog.global_kinds,
            init_slots: prog.init_slots,
            init_body: prog.init_body,
            records: prog.records,
            choices: prog.choices,
            global_asm: prog.global_asm,
            main_name: prog.main_name),
        inlined: total,
        changed: did_inline)
}

// ---------------------------------------------------------------- local CSE / value numbering

function stage1_opt_cse_dst(instr: Stage1XirInstr) -> integer {
    when instr is {
        Stage1XirInstr.i_unary(payload: p) => {
            return p.dst
        }
        Stage1XirInstr.i_binary(payload: p) => {
            return p.dst
        }
        _ => { }
    }
    return -1
}

function stage1_opt_cse_uses(instr: Stage1XirInstr) -> [integer] {
    when instr is {
        Stage1XirInstr.i_unary(payload: p) => {
            return [p.src]
        }
        Stage1XirInstr.i_binary(payload: p) => {
            return [p.left, p.right]
        }
        _ => { }
    }
    let empty: [integer] = []
    return empty
}

// Expression key for pure scalar unary/binary ops.  Operand order is
// canonicalized only for exact commutative int/bool/char ops; float ops are
// never canonicalized because NaN payload propagation is order-sensitive.
function stage1_opt_cse_key(instr: Stage1XirInstr, kinds: [Stage1XirScalarKind], allow_float: boolean) -> Option<string> {
    if not stage1_opt_can_remove_when_dead(instr, kinds, allow_float) then {
        return Option.none
    }
    when instr is {
        Stage1XirInstr.i_unary(payload: p) => {
            return Option.some(value: "u:" + p.op + ":" + string(p.src))
        }
        Stage1XirInstr.i_binary(payload: p) => {
            let kl = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.left))
            let kr = stage1_opt_kind_code(stage1_opt_kind_at(kinds, p.right))
            let mutable a = p.left
            let mutable b = p.right
            let mutable commutative = false
            if kl == 1 and kr == 1 and (p.op == "&" or p.op == "|" or p.op == "^" or p.op == "==" or p.op == "!=") then {
                commutative = true
            } else if kl == 3 and kr == 3 and (p.op == "and" or p.op == "or" or p.op == "==" or p.op == "!=") then {
                commutative = true
            } else if kl == 4 and kr == 4 and (p.op == "==" or p.op == "!=") then {
                commutative = true
            }
            if commutative and a > b then {
                let tmp = a
                a = b
                b = tmp
            }
            return Option.some(value: "b:" + p.op + ":" + string(a) + ":" + string(b))
        }
        _ => { }
    }
    return Option.none
}

function stage1_opt_cse_find(entries: [Stage1OptCseEntry], key: string, kinds: [Stage1XirScalarKind], dst: integer) -> Option<integer> {
    let mutable i = 0
    while i < entries.length() {
        let e = entries[i]
        if e.key == key and stage1_opt_can_alias(e.dst, dst, kinds) then {
            return Option.some(value: e.dst)
        }
        i += 1
    }
    return Option.none
}

function stage1_opt_cse_kill(entries: [Stage1OptCseEntry], slot: integer) -> [Stage1OptCseEntry] {
    let mutable out: [Stage1OptCseEntry] = []
    let mutable i = 0
    while i < entries.length() {
        let e = entries[i]
        let mutable drop = e.dst == slot
        let mutable k = 0
        while not drop and k < e.uses.length() {
            if e.uses[k] == slot then {
                drop = true
            }
            k += 1
        }
        if not drop then {
            out.push(e)
        }
        i += 1
    }
    return out
}

function stage1_opt_cse_kill_defs(entries: [Stage1OptCseEntry], defs: [integer]) -> [Stage1OptCseEntry] {
    let mutable cur = entries
    let mutable i = 0
    while i < defs.length() {
        cur = stage1_opt_cse_kill(cur, defs[i])
        i += 1
    }
    return cur
}

// Block-local common-subexpression elimination for pure scalar unary/binary
// operations.  A repeated expression (with no operand or result redefinition
// since the earlier result) becomes a same-kind scalar move from the earlier
// result slot; copy propagation then folds the move away.  The table is
// cleared at labels and after every control transfer and on inline asm.
function stage1_opt_cse_body(body: [Stage1XirInstr], kinds: [Stage1XirScalarKind], allow_float: boolean) -> Stage1OptBodyResult {
    let mutable out: [Stage1XirInstr] = []
    let mutable entries: [Stage1OptCseEntry] = []
    let mutable changed = false
    let mutable i = 0
    while i < body.length() {
        let instr = body[i]
        let mutable is_label = false
        when instr is {
            Stage1XirInstr.i_label(label: _l) => {
                is_label = true
            }
            _ => { }
        }
        if is_label then {
            entries = []
            out.push(instr)
        } else {
            let mutable handled = false
            when stage1_opt_cse_key(instr, kinds, allow_float) is {
                Option.some(value: key) => {
                    handled = true
                    let dst = stage1_opt_cse_dst(instr)
                    let hit = stage1_opt_cse_find(entries, key, kinds, dst)
                    entries = stage1_opt_cse_kill(entries, dst)
                    let uses = stage1_opt_cse_uses(instr)
                    let mutable self_use = false
                    let mutable u = 0
                    while u < uses.length() {
                        if uses[u] == dst then {
                            self_use = true
                        }
                        u += 1
                    }
                    when hit is {
                        Option.some(value: prev) => {
                            out.push(Stage1XirInstr.i_move(payload: Stage1XirMove(dst: dst, src: prev)))
                            changed = true
                        }
                        Option.none => {
                            out.push(instr)
                        }
                    }
                    if not self_use then {
                        entries.push(Stage1OptCseEntry(key: key, dst: dst, uses: uses))
                    }
                }
                Option.none => { }
            }
            if not handled then {
                when instr is {
                    Stage1XirInstr.i_inline_asm(payload: _p) => {
                        entries = []
                    }
                    _ => { }
                }
                let ud = stage1_opt_uses_defs(instr)
                entries = stage1_opt_cse_kill_defs(entries, ud.defs)
                out.push(instr)
            }
            if stage1_opt_is_block_end(instr) then {
                entries = []
            }
        }
        i += 1
    }
    return Stage1OptBodyResult(body: out, changed: changed)
}

// ---------------------------------------------------------------- loop-invariant code motion

record Stage1OptLoop {
    lo_header: integer,
    lo_end: integer,
}

function stage1_opt_jump_target(instr: Stage1XirInstr) -> Option<integer> {
    when instr is {
        Stage1XirInstr.i_jump(label: l) => { return Option.some(value: l) }
        Stage1XirInstr.i_jump_if_false(payload: p) => { return Option.some(value: p.label) }
        Stage1XirInstr.i_jump_if_true(payload: p) => { return Option.some(value: p.label) }
        _ => { }
    }
    return Option.none
}

function stage1_opt_any_jump_target(instr: Stage1XirInstr) -> Option<integer> {
    when instr is {
        Stage1XirInstr.i_jump(label: l) => { return Option.some(value: l) }
        Stage1XirInstr.i_jump_if_false(payload: p) => { return Option.some(value: p.label) }
        Stage1XirInstr.i_jump_if_true(payload: p) => { return Option.some(value: p.label) }
        Stage1XirInstr.i_jump_if_throw(label: l) => { return Option.some(value: l) }
        _ => { }
    }
    return Option.none
}

// Natural loops from backward jumps to labels; loops sharing a header are
// merged (multi-latch) and sorted by size ascending so inner loops come first.
function stage1_opt_find_loops(body: [Stage1XirInstr]) -> [Stage1OptLoop] {
    let mutable label_index: {integer: integer} = {}
    let mutable i = 0
    while i < body.length() {
        when body[i] is {
            Stage1XirInstr.i_label(label: l) => { maps.set(label_index, l, i) }
            _ => { }
        }
        i += 1
    }
    let mutable loops: [Stage1OptLoop] = []
    i = 0
    while i < body.length() {
        when stage1_opt_jump_target(body[i]) is {
            Option.some(value: target) => {
                when maps.get(label_index, target) is {
                    Option.some(value: h) => {
                        if h <= i then {
                            let mutable found = false
                            let mutable j = 0
                            while j < loops.length() {
                                if loops[j].lo_header == h then {
                                    found = true
                                    if i > loops[j].lo_end then {
                                        loops[j] = Stage1OptLoop(lo_header: h, lo_end: i)
                                    }
                                }
                                j += 1
                            }
                            if not found then {
                                loops.push(Stage1OptLoop(lo_header: h, lo_end: i))
                            }
                        }
                    }
                    Option.none => { }
                }
            }
            Option.none => { }
        }
        i += 1
    }
    let mutable k = 1
    while k < loops.length() {
        let cur = loops[k]
        let mutable j = k - 1
        while j >= 0 and (loops[j].lo_end - loops[j].lo_header) > (cur.lo_end - cur.lo_header) {
            loops[j + 1] = loops[j]
            j -= 1
        }
        loops[j + 1] = cur
        k += 1
    }
    return loops
}

// True when the instruction can be hoisted out of a loop header: pure
// scalar ops that cannot trap, plus zero-argument `.length()` and
// `list_length` (which are invariant when the loop cannot mutate heap state).
function stage1_opt_hoistable(instr: Stage1XirInstr, kinds: [Stage1XirScalarKind], allow_float: boolean) -> boolean {
    if stage1_opt_can_remove_when_dead(instr, kinds, allow_float) then {
        return true
    }
    when instr is {
        Stage1XirInstr.i_method_call(payload: p) => {
            return p.name == "length" and p.args.length() == 0
        }
        Stage1XirInstr.i_typed_list_length(payload: _p) => { return true }
        _ => { }
    }
    return false
}

// True when any instruction in [h, e] may mutate heap state (calls, builtins,
// method calls, stores, channel sends, iterator steps, builder mutations).
function stage1_opt_loop_may_mutate(body: [Stage1XirInstr], h: integer, e: integer) -> boolean {
    let mutable k = h
    while k <= e {
        when body[k] is {
            Stage1XirInstr.i_call(payload: _p) => { return true }
            Stage1XirInstr.i_call_closure(payload: _p) => { return true }
            Stage1XirInstr.i_builtin(payload: _p) => { return true }
            Stage1XirInstr.i_method_call(payload: p) => {
                // Zero-argument `.length()` is a pure read (hoistable).
                if not (p.name == "length" and p.args.length() == 0) then {
                    return true
                }
            }
            Stage1XirInstr.i_inline_asm(payload: _p) => { return true }
            Stage1XirInstr.i_index_set(payload: _p) => { return true }
            Stage1XirInstr.i_typed_index_set(payload: _p) => { return true }
            Stage1XirInstr.i_field_set(payload: _p) => { return true }
            Stage1XirInstr.i_typed_field_set(payload: _p) => { return true }
            Stage1XirInstr.i_member_set(payload: _p) => { return true }
            Stage1XirInstr.i_box_set(payload: _p) => { return true }
            Stage1XirInstr.i_channel_send(payload: _p) => { return true }
            Stage1XirInstr.i_set_global(payload: _p) => { return true }
            Stage1XirInstr.i_iter_step(payload: _p) => { return true }
            Stage1XirInstr.i_typed_builder_append_char(payload: _p) => { return true }
            Stage1XirInstr.i_typed_builder_clear(payload: _p) => { return true }
            _ => { }
        }
        k += 1
    }
    return false
}

function stage1_opt_licm_body(body: [Stage1XirInstr], kinds: [Stage1XirScalarKind], allow_float: boolean) -> Stage1OptBodyResult {
    let mutable current = body
    let mutable any_changed = false
    let mutable round = 0
    let mutable keep_going = true
    while keep_going and round < 4 {
        round += 1
        let loops = stage1_opt_find_loops(current)
        let mutable changed_this_round = false
        let mutable li = 0
        while li < loops.length() {
            let lp = loops[li]
            let h = lp.lo_header
            let e = lp.lo_end
            let mutable has_preheader = h > 0
            if has_preheader and stage1_opt_is_block_end(current[h - 1]) then {
                has_preheader = false
            }
            let mutable header_label = 0
            let mutable is_label = false
            when current[h] is {
                Stage1XirInstr.i_label(label: l) => { header_label = l; is_label = true }
                _ => { }
            }
            if has_preheader and is_label then {
                let mutable outside_entry = false
                let mutable j = 0
                while j < current.length() {
                    if j < h or j > e then {
                        when stage1_opt_any_jump_target(current[j]) is {
                            Option.some(value: t) => {
                                if t == header_label then { outside_entry = true }
                            }
                            Option.none => { }
                        }
                    }
                    j += 1
                }
                if not outside_entry then {
                    let mutable header_end = h + 1
                    while header_end <= e and not stage1_opt_is_block_end(current[header_end]) {
                        header_end += 1
                    }
                    let may_mutate = stage1_opt_loop_may_mutate(current, h, e)
                    let mutable loop_defs: {integer: integer} = {}
                    let mutable k = h
                    while k <= e {
                        let ud = stage1_opt_uses_defs(current[k])
                        let mutable di = 0
                        while di < ud.defs.length() {
                            let d = ud.defs[di]
                            when maps.get(loop_defs, d) is {
                                Option.some(value: c) => { maps.set(loop_defs, d, c + 1) }
                                Option.none => { maps.set(loop_defs, d, 1) }
                            }
                            di += 1
                        }
                        k += 1
                    }
                    let mutable hoisted: [Stage1XirInstr] = []
                    let mutable remove_indices: {integer: integer} = {}
                    k = h + 1
                    while k < header_end {
                        let instr = current[k]
                        let mutable ok = stage1_opt_hoistable(instr, kinds, allow_float)
                        if ok and may_mutate then {
                            // `.length()` / list_length may observe heap mutation.
                            when instr is {
                                Stage1XirInstr.i_method_call(payload: _p) => { ok = false }
                                Stage1XirInstr.i_typed_list_length(payload: _p) => { ok = false }
                                _ => { }
                            }
                        }
                        if ok then {
                            let ud = stage1_opt_uses_defs(instr)
                            let mutable di = 0
                            while di < ud.defs.length() {
                                let d = ud.defs[di]
                                when maps.get(loop_defs, d) is {
                                    Option.some(value: c) => { if c != 1 then { ok = false } }
                                    Option.none => { ok = false }
                                }
                                // A hoisted definition must not change a value
                                // the loop reads before this instruction.
                                let mutable j = h
                                while j < k {
                                    let udj = stage1_opt_uses_defs(current[j])
                                    let mutable uj = 0
                                    while uj < udj.uses.length() {
                                        if udj.uses[uj] == d then { ok = false }
                                        uj += 1
                                    }
                                    j += 1
                                }
                                di += 1
                            }
                            let mutable ui = 0
                            while ui < ud.uses.length() {
                                if maps.contains_key(loop_defs, ud.uses[ui]) then { ok = false }
                                ui += 1
                            }
                        }
                        if ok then {
                            hoisted.push(instr)
                            maps.set(remove_indices, k, 1)
                        }
                        k += 1
                    }
                    if hoisted.length() > 0 then {
                        let mutable out: [Stage1XirInstr] = []
                        let mutable idx = 0
                        while idx < current.length() {
                            if idx == h then {
                                let mutable hi = 0
                                while hi < hoisted.length() {
                                    out.push(hoisted[hi])
                                    hi += 1
                                }
                            }
                            if not maps.contains_key(remove_indices, idx) then {
                                out.push(current[idx])
                            }
                            idx += 1
                        }
                        current = out
                        changed_this_round = true
                        any_changed = true
                        li = loops.length()
                    }
                }
            }
            li += 1
        }
        if not changed_this_round then {
            keep_going = false
        }
    }
    return Stage1OptBodyResult(body: current, changed: any_changed)
}

// ---------------------------------------------------------------- pass selection

// Canonical pass names in pipeline order.  `stage1_opt_optimize_program_selected`
// accepts any subset; an empty list selects every pass.
constant STAGE1_OPT_PASS_NAMES: [string] = [
    "const_fold",
    "copy_prop",
    "thread_jumps",
    "simplify_branches",
    "cse",
    "licm",
    "strength_reduce",
    "inline",
    "nop_elim",
    "unreachable_elim",
    "dce",
    "fallthrough_jump",
    "dead_label",
]

function stage1_opt_pass_names() -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < STAGE1_OPT_PASS_NAMES.length() {
        out.push(STAGE1_OPT_PASS_NAMES[i])
        i += 1
    }
    return out
}

function stage1_opt_pass_names_text() -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < STAGE1_OPT_PASS_NAMES.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append(STAGE1_OPT_PASS_NAMES[i])
        i += 1
    }
    return out.to_string()
}

function stage1_opt_validate_passes(passes: [string]) -> Result<unit, string> {
    let mutable i = 0
    while i < passes.length() {
        let name = passes[i]
        let mutable known = false
        let mutable j = 0
        while j < STAGE1_OPT_PASS_NAMES.length() {
            if STAGE1_OPT_PASS_NAMES[j] == name then {
                known = true
            }
            j += 1
        }
        if not known then {
            return Result.error(problem: "unknown optimization pass `" + name + "` (known: " + stage1_opt_pass_names_text() + ")")
        }
        i += 1
    }
    return Result.ok(value: ())
}

function stage1_opt_pass_selection(passes: [string]) -> {string: boolean} {
    let mutable sel: {string: boolean} = {}
    if passes.length() == 0 then {
        let mutable i = 0
        while i < STAGE1_OPT_PASS_NAMES.length() {
            maps.set(sel, STAGE1_OPT_PASS_NAMES[i], true)
            i += 1
        }
        return sel
    }
    let mutable i = 0
    while i < passes.length() {
        maps.set(sel, passes[i], true)
        i += 1
    }
    return sel
}

function stage1_opt_selected(sel: {string: boolean}, name: string) -> boolean {
    when maps.get(sel, name) is {
        Option.some(value: on) => { return on }
        Option.none => { return false }
    }
    return false
}

// ---------------------------------------------------------------- pipeline / public API

function stage1_opt_optimize_body_selected(body: [Stage1XirInstr], kinds: [Stage1XirScalarKind], slots: integer, allow_float: boolean, sel: {string: boolean}) -> Stage1OptBodyResult {
    let mutable current = body
    let mutable any_changed = false
    let mutable iteration = 0
    let mutable keep_going = true
    while keep_going and iteration < 8 {
        let mutable round_changed = false
        if stage1_opt_selected(sel, "const_fold") then {
            let r = stage1_opt_constant_body(current, kinds, allow_float)
            current = r.body
            if r.changed then {
                any_changed = true
                round_changed = true
            }
        }
        if stage1_opt_selected(sel, "copy_prop") then {
            let r = stage1_opt_copy_body(current, kinds)
            current = r.body
            if r.changed then {
                any_changed = true
                round_changed = true
            }
        }
        if stage1_opt_selected(sel, "thread_jumps") then {
            let r = stage1_opt_thread_body(current)
            current = r.body
            if r.changed then {
                any_changed = true
                round_changed = true
            }
        }
        if stage1_opt_selected(sel, "simplify_branches") then {
            let r = stage1_opt_branch_body(current, kinds)
            current = r.body
            if r.changed then {
                any_changed = true
                round_changed = true
            }
        }
        if stage1_opt_selected(sel, "cse") then {
            let r = stage1_opt_cse_body(current, kinds, allow_float)
            current = r.body
            if r.changed then {
                any_changed = true
                round_changed = true
            }
        }
        if stage1_opt_selected(sel, "licm") then {
            let r = stage1_opt_licm_body(current, kinds, allow_float)
            current = r.body
            if r.changed then {
                any_changed = true
                round_changed = true
            }
        }
        if stage1_opt_selected(sel, "nop_elim") then {
            let r = stage1_opt_nop_body(current)
            current = r.body
            if r.changed then {
                any_changed = true
                round_changed = true
            }
        }
        if stage1_opt_selected(sel, "unreachable_elim") then {
            let r = stage1_opt_unreachable_body(current)
            current = r.body
            if r.changed then {
                any_changed = true
                round_changed = true
            }
        }
        if stage1_opt_selected(sel, "dce") then {
            let r = stage1_opt_dce_body(current, kinds, slots, allow_float)
            current = r.body
            if r.changed then {
                any_changed = true
                round_changed = true
            }
        }
        if stage1_opt_selected(sel, "fallthrough_jump") then {
            let r = stage1_opt_jump_cleanup_body(current)
            current = r.body
            if r.changed then {
                any_changed = true
                round_changed = true
            }
        }
        if stage1_opt_selected(sel, "dead_label") then {
            let r = stage1_opt_dead_label_body(current)
            current = r.body
            if r.changed then {
                any_changed = true
                round_changed = true
            }
        }
        if round_changed then {
            iteration += 1
        } else {
            keep_going = false
        }
    }
    return Stage1OptBodyResult(body: current, changed: any_changed)
}

function stage1_opt_optimize_body(body: [Stage1XirInstr], kinds: [Stage1XirScalarKind], slots: integer, allow_float: boolean) -> Stage1OptBodyResult {
    let mutable no_passes: [string] = []
    let sel = stage1_opt_pass_selection(no_passes)
    return stage1_opt_optimize_body_selected(body, kinds, slots, allow_float, sel)
}

function stage1_opt_body_dump_equal(a: [Stage1XirInstr], b: [Stage1XirInstr]) -> boolean {
    if a.length() != b.length() then {
        return false
    }
    let mutable i = 0
    while i < a.length() {
        if stage1_xir.instr_text(a[i]) != stage1_xir.instr_text(b[i]) then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_opt_optimize_func_selected(f: Stage1XirFunc, allow_float: boolean, sel: {string: boolean}) -> Stage1XirFunc {
    let mutable body = f.xbody
    let mutable kinds: [Stage1XirScalarKind] = []
    let mutable ki0 = 0
    while ki0 < f.xslot_kinds.length() {
        kinds.push(f.xslot_kinds[ki0])
        ki0 += 1
    }
    let mutable slots = f.xnslots
    let mutable did_work = false
    let mutable rounds = 0
    let mutable keep = true
    let sr_on = stage1_opt_selected(sel, "strength_reduce")
    while keep and rounds < 8 {
        rounds += 1
        let before = body
        let result = stage1_opt_optimize_body_selected(body, kinds, slots, allow_float, sel)
        body = result.body
        if result.changed then {
            did_work = true
        }
        if sr_on then {
            let sr = stage1_opt_strength_reduce_body(body, kinds)
            if sr.changed then {
                body = sr.body
                did_work = true
            }
            // Fresh int temporaries are appended to the slot kind table as
            // sk_int so the checked int fast paths (with the same panic
            // messages as the generic helpers) apply to the expanded ops.
            if sr.fresh_slots > 0 then {
                while kinds.length() < slots {
                    kinds.push(Stage1XirScalarKind.sk_unknown)
                }
                let mutable fi = 0
                while fi < sr.fresh_slots {
                    kinds.push(Stage1XirScalarKind.sk_int)
                    fi += 1
                }
                slots = slots + sr.fresh_slots
            }
        }
        // The fixed point compares the instruction list, not slot metadata:
        // fresh temporaries are only allocated when a rewrite happened.
        if stage1_opt_body_dump_equal(before, body) then {
            keep = false
        }
    }
    if not did_work then {
        return f
    }
    return Stage1XirFunc(
        xname: f.xname,
        xparams: f.xparams,
        xnslots: slots,
        xbody: body,
        xpos: f.xpos,
        xslot_kinds: kinds,
        xret_kind: f.xret_kind,
        xcapture_count: f.xcapture_count,
        xparam_names: f.xparam_names,
        xnaked: f.xnaked)
}

function stage1_opt_optimize_func(f: Stage1XirFunc, allow_float: boolean) -> Stage1XirFunc {
    let mutable no_passes: [string] = []
    let sel = stage1_opt_pass_selection(no_passes)
    return stage1_opt_optimize_func_selected(f, allow_float, sel)
}

function stage1_opt_optimize_program_selected(prog: Stage1XirProgram, profile: string, passes: [string]) -> Stage1XirProgram {
    if profile == "debug" then {
        return prog
    }
    if profile != "release" then {
        stage1_opt_fail("unknown profile `" + profile + "` (expected debug or release)")
    }
    when stage1_opt_validate_passes(passes) is {
        Result.ok(value: _) => { }
        Result.error(problem: message) => {
            stage1_opt_fail(message)
        }
    }
    let sel = stage1_opt_pass_selection(passes)
    let allow_float = not stage1_opt_program_touches_fp_env(prog)
    let inline_on = stage1_opt_selected(sel, "inline")
    let mutable current_prog = prog
    let mutable inline_rounds = 0
    let mutable keep_inlining = inline_on
    while keep_inlining and inline_rounds < 8 {
        inline_rounds += 1
        let r = stage1_opt_inline_program_once(current_prog)
        if r.changed then {
            current_prog = r.program
        } else {
            keep_inlining = false
        }
    }
    let mutable functions: [Stage1XirFunc] = []
    let mutable i = 0
    while i < current_prog.functions.length() {
        functions.push(stage1_opt_optimize_func_selected(current_prog.functions[i], allow_float, sel))
        i += 1
    }
    let prog_after_inline = current_prog
    let init_kinds: [Stage1XirScalarKind] = []
    let init_result = stage1_opt_optimize_body_selected(prog_after_inline.init_body, init_kinds, prog_after_inline.init_slots, allow_float, sel)
    let mutable init_body = init_result.body
    let mutable init_slots = prog_after_inline.init_slots
    if stage1_opt_selected(sel, "strength_reduce") then {
        let sr = stage1_opt_strength_reduce_body(init_body, init_kinds)
        if sr.changed then {
            init_body = sr.body
        }
        if sr.fresh_slots > 0 then {
            init_slots = init_slots + sr.fresh_slots
        }
    }
    return Stage1XirProgram(
        functions: functions,
        globals: prog_after_inline.globals,
        global_kinds: prog_after_inline.global_kinds,
        init_slots: init_slots,
        init_body: init_body,
        records: prog_after_inline.records,
        choices: prog_after_inline.choices,
        global_asm: prog_after_inline.global_asm,
        main_name: prog_after_inline.main_name)
}

function stage1_opt_optimize_program(prog: Stage1XirProgram, profile: string) -> Stage1XirProgram {
    let mutable no_passes: [string] = []
    return stage1_opt_optimize_program_selected(prog, profile, no_passes)
}
