// X stage1 self-hosting compiler: standalone SSA optimizer over stage1_mir_ssa
// (module stage1_mir_ssa_opt)
//
// Pipeline position: release optimization layer for SSA programs produced by
// `stage1_mir_ssa.from_mir`.  `stage1_pipeline` runs this optimizer in release
// builds and then lowers the result back to MIR with
// `stage1_mir_ssa_lower.to_mir_with_template`; it can also be invoked directly
// on a verified `Stage1MirSsaProgram`.
//
// Public API (module-qualified calls use the `stage1_mir_ssa_opt.` prefix):
//   stage1_mir_ssa_opt_optimize_program(prog: Stage1MirSsaProgram)
//       -> Result<Stage1MirSsaProgram, Stage1MirSsaError>
//   stage1_mir_ssa_opt_optimize_program_with_stats(prog)
//       -> Result<Stage1MirSsaOptResult, Stage1MirSsaError>
//   stage1_mir_ssa_opt_optimize_function(prog, func)
//       -> Result<Stage1MirSsaFunc, Stage1MirSsaError>
//   stage1_mir_ssa_opt_optimize_function_with_stats(prog, func)
//       -> Result<Stage1MirSsaOptFuncResult, Stage1MirSsaError>
//   stage1_mir_ssa_opt_zero_stats() -> Stage1MirSsaOptStats
//   stage1_mir_ssa_opt_stats_text(stats) -> string
//
// Result records:
//   Stage1MirSsaOptStats counts transformations across all rounds:
//     so_folded_constants       constant folds to const instructions
//     so_algebraic_rewrites     algebraic identities to copy/const
//     so_copies_propagated      copy instructions removed by copy propagation
//     so_phis_simplified        trivial/duplicate/constant phis removed
//     so_dead_phis              dead phis removed by backward-liveness DCE
//     so_branches_simplified    constant/same-target branches to jumps
//     so_blocks_threaded        empty jump-only trampoline blocks removed
//     so_unreachable_blocks_removed  unreachable blocks removed
//     so_dead_instrs_removed    pure non-trapping dead instructions removed
//     so_values_removed         SSA values dropped by compaction
//     so_cse_eliminated         redundant pure non-trapping instructions removed by CSE
//     so_licm_hoisted           loop-invariant pure non-trapping instructions hoisted
//     so_calls_inlined          internal calls replaced by inlined callee bodies (wave 8)
//     so_strength_reductions    div/rem by power-of-two constants rewritten (wave 8)
//   Stage1MirSsaOptResult(sor_program, sor_stats)
//   Stage1MirSsaOptFuncResult(sfr_func, sfr_stats)
//   Stats are per call; optimizing an already-optimized program yields an
//   identical program dump and all-zero stats.
//
// Passes (per function, deterministic, bounded fixed-point rounds):
//   1. Constant propagation + folding in SSA form.  Because each SSA value has
//      one definition that dominates every use, a definition `const_int` /
//      `const_bool` / `const_float_bits` (including char constants encoded as
//      `const_int` on a char destination) is available at every use.  Copy
//      chains are resolved while looking up constants, so copies of constants
//      fold in the same round.
//      Folded: bool not; int neg (only when the constant is not INT64_MIN),
//      int pos/bitnot; int comparisons and bitwise ops; checked int
//      add/sub/mul; int div/rem only with constant nonzero divisor and never
//      INT64_MIN / -1 (those traps stay in the program); checked shifts only
//      with constant shift amount 0..63 (shr only for non-negative constant
//      left operands); char comparisons; bool and/or.  Trapping constant
//      expressions are deliberately left unchanged so the runtime trap stays
//      observable with the same message.
//      Float constant folds (wave 6): unary float `neg` flips the sign bit
//      (`bits ^ 0x8000000000000000`, preserving -0.0 and NaN payloads) and
//      unary float `pos` returns the same bits; float comparisons (`eq`/`ne`/
//      `lt`/`le`/`gt`/`ge`) fold with ordered IEEE-754 semantics (NaN is false
//      for ==/</<=/>/>= and true for !=; signed zeros compare equal); float
//      arithmetic (`+ - * /`) folds for constant operands when neither operand
//      is NaN and the result is not NaN (exact signed zero, subnormal,
//      overflow-to-infinity and underflow results via the same runtime
//      bitcasts as the evaluator).  Expressions with a NaN operand or a NaN
//      result are deliberately left in place so NaN payload/canonicalization
//      behavior and existing lowering/pipeline golden tests are preserved.
//      Integer -> float folds with round-to-nearest-even (`as float`); float ->
//      int folds only when the guarded value is provably in range (-2^63 <= d <
//      2^63), so NaN/out-of-range constant conversions stay in place and their
//      runtime trap remains observable with the same message.
//   2. Safe algebraic identities, applied only after constant folding fails
//      (so trapping constant expressions are never rewritten):
//        int add/sub x,0 / 0+x; sub x,x -> 0; mul x,1 / 1,x; mul x,0 / 0,x
//        -> 0; div x,1; rem x,1 -> 0; bitand x,-1 / x,0 / x,x; bitor x,0 /
//        x,-1 / x,x; bitxor x,0 / x,x -> 0; shl/shr x,0; unary pos int/float;
//        same-operand int/char comparisons (eq/le/ge true, ne/lt/gt false;
//        never float because of NaN); bool absorbing constants on either side,
//        neutral constants on either side, and idempotence (`x and x`,
//        `x or x` -> x).  Unary float `pos` lowers to a copy (exact bit
//        preservation for -0.0 and NaN payloads).  Identities that could hide
//        a trap (int neg, mul x,-1, div/rem by -1, nonzero unknown shifts, sub
//        x,x for float) and float arithmetic identities (signed zero/NaN
//        unsafe) are never applied.
//   2b. Strength reduction (wave 8): for non-constant int `x`, `x / 2^k`
//       and `x % 2^k` (k in 1..62, positive or negative divisor, never -1 or
//       INT64_MIN) are rewritten to branch-free shift/mask/add/sub sequences
//       using arithmetic `>>` (X int64 semantics):
//         div: bias = (x >> 63) & (d-1); q = (x + bias) >> k
//              (negative divisor: q = -(x / |d|), result never INT64_MIN)
//         rem: bias = (x >> 63) & (d-1); r = ((x + bias) & (d-1)) - bias
//       where d = |divisor| = 2^k.  The add/sub cannot overflow (x >= 0
//       adds 0; x < 0 sums to at most 2^62 - 2), so no trap is introduced;
//       div/rem by |d| >= 2 never trap in the original either.  Checked
//       `mul x, 2^k` is deliberately NOT rewritten to `shl` because checked
//       mul traps on overflow while shl wraps.  Constant operands are folded
//       earlier; trapping constant expressions are never rewritten.
//   3. Copy propagation: every `copy` is resolved transitively; all uses in
//      instructions, phi incoming lists and terminators are rewritten to the
//      copy source, and the copy instructions are removed.  SSA single
//      definition and dominance make the rewrite valid for all uses.  Copies
//      flowing into phi incoming lists are resolved before phi simplification,
//      so a phi whose branch values are copies of one value collapses.
//   4. Global common subexpression elimination / value numbering (wave 7):
//      pure non-trapping instructions (the same predicate DCE uses: consts,
//      bool/bitwise/comparison ops, float arithmetic/comparisons, int->float,
//      constant-divisor safe div/rem, constant-amount safe shifts, and
//      constant in-range float->int) are numbered by a canonical expression
//      key (kind code, operator, resolved operand ids; operands of commutative
//      ops add/mul/eq/ne/bitand/bitor/bitxor/bool_and/bool_or are sorted).
//      A dominator-tree DFS maintains a scoped expression table, so a
//      redundant instruction is aliased only to a definition in a block that
//      dominates it (or earlier in the same block); sibling branches never
//      share.  Pure SSA values are immutable across calls, so expressions may
//      be reused across calls; calls and potentially trapping ops are never
//      CSE'd.  Redundant instructions are dropped and all uses (including phi
//      incoming values and terminators) are rewritten through the alias map.
//   5. Phi simplification: trivial phis (all non-self incoming values resolve
//      to one value v, with self references ignored per Braun's rule),
//      duplicate phis in the same block (identical normalized incoming
//      pred/value lists), and phis whose non-self incoming values are all
//      distinct constant definitions with the same constant value (including
//      float constants with the same exact 64-bit pattern, e.g. NaN payload
//      bits) are simplified; constant phis are replaced by a const
//      instruction at the start of the phi's block.  All uses of removed/
//      aliased phis are rewritten to the surviving value; dead phis are
//      removed by backward-liveness DCE (pass 10).
//   6. Constant branch simplification: conditional terminators with a known
//      bool condition become unconditional jumps to the taken edge; a
//      conditional whose target equals its fallthrough becomes a jump.
//      Wave 8: a conditional whose condition is the result of a bool `not`
//      is rewritten to the opposite conditional on the `not` operand (the
//      `not` instruction becomes dead and is removed by DCE).  When
//      an edge is dropped, the corresponding predecessor entry is stripped
//      from the target block's phis so phi predecessor lists stay exact.
//   7. Unreachable block removal: blocks not reachable from block index 0 are
//      dropped (remaining blocks keep labels and relative order); phi incoming
//      entries referring to removed predecessor labels are stripped.
//   8. Jump threading via trampoline elimination: an empty (no phis, no
//      instructions) jump-only block B -> C is bypassed by retargeting all
//      predecessors of B to C and rewriting C's phis (replacing the B incoming
//      entry with one entry per predecessor of B carrying the same value).
//      Elimination is skipped when a predecessor already targets C (avoiding
//      conflicting phi values), when C is the entry block, or when B is an
//      empty self-loop (B -> B); chains are handled iteratively.  Entry block
//      0 (the synthetic preheader) is never removed.
//   9. Loop-invariant code motion (wave 7): natural loops are formed from
//      dominance back edges (u -> h with h dominating u); all natural loops
//      sharing a header are unioned (multi-latch loops) and sorted by
//      (size, header) so inner loops are handled first.  A loop is eligible
//      only when its header has exactly one outside predecessor P and P
//      dominates the header (a preheader, possibly with a conditional
//      terminator).  Pure non-trapping instructions (pass 4's predicate, never
//      copies or calls) whose operands are defined outside the loop in blocks
//      dominating the header, or were hoisted earlier in this pass, are moved
//      to the end of P's instruction list (before its terminator) in
//      dominator-depth/instruction order.  Potentially trapping ops (int
//      add/sub/mul, int neg, unguarded div/rem/shifts, non-constant
//      float->int), calls and loop-phi-dependent ops stay in the loop.  No
//      blocks are created or removed, and hoisted pure non-trapping ops may
//      execute speculatively on preheader paths that skip the loop.
//  10. Dead code elimination with backward liveness: roots are terminator
//      uses and uses of instructions that cannot be removed when dead (calls,
//      potentially trapping ops).  When a value is marked live its definition
//      is inspected: a live phi marks all incoming values live and a live
//      instruction marks all operands live.  Unused phis (including
//      mutually-referencing dead phi cycles that a forward operand scan would
//      keep) and unused instructions whose operator is pure and provably
//      non-trapping are removed.  Removable: const int/bool/float_bits, copy,
//      bool not, int/float pos, int bitnot, float neg, int/char/float
//      comparisons, int/float bitwise, float arithmetic, bool and/or,
//      int->float conversions, and int div/rem or shifts whose right operand
//      is a known constant proving they cannot trap (div/rem by a constant
//      other than 0 and -1; shifts by a constant in 0..63).  Never removed:
//      calls (even with unused results, since callees may trap or have
//      effects), int neg, int add/sub/mul, float->int conversions whose
//      source is not a constant proven in range (out-of-range/NaN panics at
//      runtime), div/rem or shifts that may trap, trap terminators.  Wave 6:
//      constant int->float and constant in-range float->int conversions are
//      folded to constants first, so unused ones become unused constants and
//      are removed; a constant float->int conversion whose source is
//      NaN/out-of-range stays a conversion and DCE keeps it (and dead trapping
//      conversions still trap at evaluation).
//  11. Value compaction: SSA values whose definitions were removed are
//      dropped from `sf_values` and all remaining value ids are renumbered
//      densely in ascending original id order (kinds and originating slot
//      numbers are preserved).  This is required because the stage1_mir_ssa
//      verifier requires every declared SSA value to have exactly one
//      definition.
//  12. Program-level small-function inlining (wave 8, around the per-function
//      rounds): `optimize_program` repeats [one inlining pass; optimize every
//      function to its fixed point] until neither inlining nor optimization
//      changes the program.  A call
//      `dst = callee(args)` is inlined only when the callee (1) is linear: a
//      single block, or the canonical from_mir two-block shape (empty
//      synthetic preheader block 0 jumping to body block 1), ending in a
//      value-returning `return`, (2) has at most
//      `inline_max_instrs` (= 3) instructions, all pure and provably
//      non-trapping (the DCE predicate), with no calls (recursion and nested
//      calls are excluded), and (3) has at most `inline_max_call_sites` (= 2)
//      call sites across the program.  Callee instructions are cloned in
//      place of the call with fresh unique caller value ids (`sv_slot = -1`),
//      parameters mapped to call arguments, uses remapped to the fresh ids,
//      and the call destination defined by a `copy` from the mapped return
//      value (removed by the next copy-propagation round).  No blocks are
//      created or removed, so block labels and relative order are unchanged;
//      function names/order, parameters and return kinds are preserved and
//      callee functions are kept.  Callees that may trap, call other
//      functions, return unit, contain branches or exceed the size/call
//      thresholds stay as calls (preserving trap attribution, recursion,
//      effects and code size).  The loop is bounded by the program's call-site
//      count and keeps `optimize_program` idempotent even when inlining makes
//      a caller eligible to be inlined itself.
//
// Invariants / behavior:
//   - Input is verified with `stage1_mir_ssa.verify_program` (or
//     `verify_function`) first; an invalid input returns that typed
//     Stage1MirSsaError and is not optimized.
//   - The output is verified before being returned; any verification failure
//     is returned as an error (an internal invariant bug, never expected for
//     verified input).
//   - The input program is never mutated: fresh program/function/value/block/
//     phi/instr arrays are built.
//   - `ssa_main`, function names/order, parameter names/order/kinds, return
//     kinds, call callees and arities are preserved.  Block labels and the
//     relative order of surviving blocks are preserved; only blocks proven
//     unreachable or bypassed empty trampolines are removed.  Value ids are
//     renumbered by compaction (the one deliberate difference from
//     stage1_mir_opt, which keeps MIR slot ids stable).
//   - Deterministic: all iteration follows block/phi/instr order and
//     compaction follows ascending value id order; trampoline-added phi
//     incoming entries are appended in ascending predecessor label order;
//     CSE traverses the dominator tree in ascending child index order; LICM
//     processes loops by (size, header) and blocks by (dominator depth,
//     index), appending hoisted instructions in that order.  Wave 8 inlining
//     scans functions/blocks/instructions in order, allocates fresh value ids
//     in callee instruction order, and strength-reduction temporaries in
//     emission order.
//   - Idempotent: each function is optimized in rounds until its dump no
//     longer changes and `optimize_program` repeats [inline pass; optimize
//     functions] until neither step changes the program, so optimizing twice
//     yields the identical dump and all-zero stats.
//   - Trap behavior and evaluation semantics are preserved: trapping
//     arithmetic/division/shift instructions are kept in place (and dead
//     trapping instructions are not removed), calls that are not inlined are
//     kept, CSE only
//     replaces pure non-trapping expressions with dominating definitions, LICM
//     only hoists pure non-trapping instructions (never introducing a trap on
//     a path that skips the loop), and only semantics-preserving identities
//     under X's checked int64 semantics are applied.  Wave 6 float/conversion
//     folds follow the evaluator's exact IEEE-754 rules (same runtime
//     bitcasts, ordered NaN comparisons, signed zeros, round-to-nearest-even
//     int->float, guarded float->int with traps left observable).  Wave 7 CSE
//     and LICM use exact kind codes/float bit patterns in keys and preserve
//     NaN canonicalization/signed-zero behavior.  Wave 8 inlining only clones
//     single-block callees whose instructions are pure and provably
//     non-trapping with no calls, so no trap, call effect or trap attribution
//     moves; strength reduction only rewrites non-trapping div/rem by
//     power-of-two constants using provably non-overflowing add/sub.
//     Evaluation equivalence
//     (including traps, NaN/-0.0/infinity bit patterns, conversions and step
//     limits) is exercised by compiler/stage1/tests/mir_ssa_opt_smoke.x,
//     compiler/stage1/tests/mir_opt_wave6_smoke.x,
//     compiler/stage1/tests/mir_ssa_opt_wave7_smoke.x and
//     compiler/stage1/tests/mir_ssa_opt_wave8_smoke.x.
//
// Honest limits (prototype scope):
//   - Scalar subset only: int, bool, char and float-bits values as supported
//     by stage1_mir_ssa; no aggregates, memory, globals or builtins exist in
//     this IR.  Float arithmetic folding is limited to constant operands where
//     neither operand nor the result is NaN (NaN payload/canonicalization
//     stays with the runtime); the legacy MIR optimizer in stage1_mir_opt does
//     not fold float arithmetic at all (golden-compatibility).  The evaluator
//     in stage1_mir_ssa evaluates float functions and conversions for test
//     equivalence.
//   - Inlining is deliberately conservative: only linear (single block or
//     empty preheader + body), value-returning,
//     call-free callees with at most 3 pure non-trapping instructions and at
//     most 2 call sites in the program are inlined.  Multi-block callees,
//     unit-returning callees, trapping callees (including checked add/sub/mul
//     and non-constant float->int), recursive or nested-call callees, and
//     larger or more widely called callees stay as calls; no blocks are
//     created, no constant return propagation, no dead function elimination,
//     no call reordering or retargeting, and callee functions are always kept.
//     `optimize_function(prog, func)` returns the program-level result when
//     `func` is an identical member of a valid `prog`, so it matches
//     `optimize_program` exactly; for a modified/non-member function it falls
//     back to single-function optimization with inlining decisions based on
//     `prog`'s callee bodies as given.
//   - Strength reduction is limited to integer div/rem by power-of-two
//     constants (2^k, k in 1..62, positive or negative divisor; -1 and
//     INT64_MIN excluded).  Checked `mul x, 2^k` is NOT reduced to `shl`
//     (overflow traps would be lost); there is no strength reduction for
//     other constants, no reassociation, no partial redundancy elimination,
//     and no phi placement minimization beyond trivial/duplicate/constant/dead
//     phis.  Wave 8 expands one div/rem into several non-trapping instructions
//     (CSE merges duplicate constants), trading code size for cheaper
//     arithmetic.
//   - CSE only numbers pure non-trapping scalar expressions; commutative
//     normalization is limited to add/mul/eq/ne/bitand/bitor/bitxor/bool_and/
//     bool_or (no reassociation or inverse-operator equivalences).  CSE does
//     not rewrite constants into dominating constants if the dominating
//     definition is in a different kind (char vs int) or has different exact
//     float bits, and it never touches calls or potentially trapping ops.
//   - LICM requires the loop header to have exactly one outside predecessor P
//     that dominates the header; loops without such a preheader are left
//     unchanged (no preheader blocks are synthesized).  Hoisting is limited
//     to pure non-trapping instructions whose operands are already invariant;
//     there is no sinking, no loop unrolling, no scalar evolution, and no
//     hoisting of potentially trapping ops or calls.  Natural-loop discovery
//     is conservative on irreducible CFGs (back edges still dominate their
//     headers, and multi-latch loops are unioned per header).
//   - Dead code elimination uses backward liveness but still never removes
//     calls, potentially trapping instructions, or trap terminators; dead
//     trapping instructions continue to execute/trap exactly as before.
//   - This module only transforms Stage1MirSsaProgram values.  Lowering back
//     to slot-style MIR is in stage1_mir_ssa_lower; stage1_pipeline wires the
//     chain (from_mir -> optimize_program -> to_mir_with_template) for release
//     builds of scalar programs.
//   - Trampoline elimination is conservative when a predecessor already
//     targets the trampoline's successor or a chain would cycle; such
//     trampolines are left in place.

module stage1_mir_ssa_opt

import maps
import stage1_mir
import stage1_mir_ssa

// ---------------------------------------------------------------- types

record Stage1MirSsaOptStats {
    so_folded_constants: integer,
    so_algebraic_rewrites: integer,
    so_copies_propagated: integer,
    so_phis_simplified: integer,
    so_dead_phis: integer,
    so_branches_simplified: integer,
    so_blocks_threaded: integer,
    so_unreachable_blocks_removed: integer,
    so_dead_instrs_removed: integer,
    so_values_removed: integer,
    so_cse_eliminated: integer,
    so_licm_hoisted: integer,
    so_calls_inlined: integer,
    so_strength_reductions: integer,
}

record Stage1MirSsaOptCfg {
    cfg_labels: [integer],
    cfg_succs: [[integer]],
    cfg_preds: [[integer]],
    cfg_dom: [[boolean]],
    cfg_depth: [integer],
}

record Stage1MirSsaOptLoop {
    lp_header: integer,
    lp_blocks: [boolean],
    lp_size: integer,
}

record Stage1MirSsaOptResult {
    sor_program: Stage1MirSsaProgram,
    sor_stats: Stage1MirSsaOptStats,
}

record Stage1MirSsaOptFuncResult {
    sfr_func: Stage1MirSsaFunc,
    sfr_stats: Stage1MirSsaOptStats,
}

record Stage1MirSsaOptState {
    so_nvals: integer,
    so_kinds: [Stage1MirKind],
    so_ckind: [integer],
    so_cint: [integer],
    so_cbool: [boolean],
    so_alias: [integer],
}

record Stage1MirSsaOptInstrResult {
    sir_instrs: [Stage1MirSsaInstr],
    sir_kind: integer,
}

record Stage1MirSsaOptProgramResult {
    sopr_program: Stage1MirSsaProgram,
    sopr_stats: Stage1MirSsaOptStats,
    sopr_func_stats: [Stage1MirSsaOptStats],
}

record Stage1MirSsaOptInlinePass {
    ip_program: Stage1MirSsaProgram,
    ip_inlined: integer,
    ip_func_inlined: [integer],
}

record Stage1MirSsaOptInlineFunc {
    ifn_func: Stage1MirSsaFunc,
    ifn_inlined: integer,
}

record Stage1MirSsaOptInlineClone {
    ic_instrs: [Stage1MirSsaInstr],
    ic_values: [Stage1MirSsaValue],
    ic_ret: integer,
}

// ---------------------------------------------------------------- stats helpers

function stage1_mir_ssa_opt_zero_stats() -> Stage1MirSsaOptStats {
    return Stage1MirSsaOptStats(
        so_folded_constants: 0,
        so_algebraic_rewrites: 0,
        so_copies_propagated: 0,
        so_phis_simplified: 0,
        so_dead_phis: 0,
        so_branches_simplified: 0,
        so_blocks_threaded: 0,
        so_unreachable_blocks_removed: 0,
        so_dead_instrs_removed: 0,
        so_values_removed: 0,
        so_cse_eliminated: 0,
        so_licm_hoisted: 0,
        so_calls_inlined: 0,
        so_strength_reductions: 0)
}

function stage1_mir_ssa_opt_stats_add(mutable total: Stage1MirSsaOptStats, part: Stage1MirSsaOptStats) {
    total.so_folded_constants += part.so_folded_constants
    total.so_algebraic_rewrites += part.so_algebraic_rewrites
    total.so_copies_propagated += part.so_copies_propagated
    total.so_phis_simplified += part.so_phis_simplified
    total.so_dead_phis += part.so_dead_phis
    total.so_branches_simplified += part.so_branches_simplified
    total.so_blocks_threaded += part.so_blocks_threaded
    total.so_unreachable_blocks_removed += part.so_unreachable_blocks_removed
    total.so_dead_instrs_removed += part.so_dead_instrs_removed
    total.so_values_removed += part.so_values_removed
    total.so_cse_eliminated += part.so_cse_eliminated
    total.so_licm_hoisted += part.so_licm_hoisted
    total.so_calls_inlined += part.so_calls_inlined
    total.so_strength_reductions += part.so_strength_reductions
}

function stage1_mir_ssa_opt_stats_nonzero(stats: Stage1MirSsaOptStats) -> boolean {
    if stats.so_folded_constants != 0 then { return true }
    if stats.so_algebraic_rewrites != 0 then { return true }
    if stats.so_copies_propagated != 0 then { return true }
    if stats.so_phis_simplified != 0 then { return true }
    if stats.so_dead_phis != 0 then { return true }
    if stats.so_branches_simplified != 0 then { return true }
    if stats.so_blocks_threaded != 0 then { return true }
    if stats.so_unreachable_blocks_removed != 0 then { return true }
    if stats.so_dead_instrs_removed != 0 then { return true }
    if stats.so_values_removed != 0 then { return true }
    if stats.so_cse_eliminated != 0 then { return true }
    if stats.so_licm_hoisted != 0 then { return true }
    if stats.so_calls_inlined != 0 then { return true }
    if stats.so_strength_reductions != 0 then { return true }
    return false
}

function stage1_mir_ssa_opt_stats_text(stats: Stage1MirSsaOptStats) -> string {
    let mutable out = new_string_builder()
    out.append("ssa-opt: folded=")
    out.append(string(stats.so_folded_constants))
    out.append(", algebraic=")
    out.append(string(stats.so_algebraic_rewrites))
    out.append(", copies=")
    out.append(string(stats.so_copies_propagated))
    out.append(", phis=")
    out.append(string(stats.so_phis_simplified))
    out.append(", dead_phis=")
    out.append(string(stats.so_dead_phis))
    out.append(", branches=")
    out.append(string(stats.so_branches_simplified))
    out.append(", threaded=")
    out.append(string(stats.so_blocks_threaded))
    out.append(", unreachable=")
    out.append(string(stats.so_unreachable_blocks_removed))
    out.append(", dead_instrs=")
    out.append(string(stats.so_dead_instrs_removed))
    out.append(", values_removed=")
    out.append(string(stats.so_values_removed))
    out.append(", cse=")
    out.append(string(stats.so_cse_eliminated))
    out.append(", hoisted=")
    out.append(string(stats.so_licm_hoisted))
    out.append(", inlined=")
    out.append(string(stats.so_calls_inlined))
    out.append(", strength=")
    out.append(string(stats.so_strength_reductions))
    return out.to_string()
}

// ---------------------------------------------------------------- list helpers

function stage1_mir_ssa_opt_int_list(count: integer, initial: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < count {
        out.push(initial)
        i += 1
    }
    return out
}

function stage1_mir_ssa_opt_bool_list(count: integer, initial: boolean) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < count {
        out.push(initial)
        i += 1
    }
    return out
}

function stage1_mir_ssa_opt_contains_ints(items: [integer], value: integer) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_mir_ssa_opt_sorted_ints(items: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    let n = out.length()
    let mutable a = 1
    while a < n {
        let key = out[a]
        let mutable b = a - 1
        while b >= 0 and out[b] > key {
            out[b + 1] = out[b]
            b -= 1
        }
        out[b + 1] = key
        a += 1
    }
    return out
}

function stage1_mir_ssa_opt_copy_blocks(blocks: [Stage1MirSsaBlock]) -> [Stage1MirSsaBlock] {
    let mutable out: [Stage1MirSsaBlock] = []
    let mutable i = 0
    while i < blocks.length() {
        out.push(blocks[i])
        i += 1
    }
    return out
}

function stage1_mir_ssa_opt_find_block_index(blocks: [Stage1MirSsaBlock], label: integer) -> integer {
    let mutable i = 0
    while i < blocks.length() {
        if blocks[i].sb_label == label then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_mir_ssa_opt_kinds_of(values: [Stage1MirSsaValue], nvals: integer) -> [Stage1MirKind] {
    let mutable kinds: [Stage1MirKind] = []
    let mutable i = 0
    while i < nvals {
        kinds.push(Stage1MirKind.mk_unknown)
        i += 1
    }
    i = 0
    while i < values.length() {
        let v = values[i]
        if v.sv_id >= 0 and v.sv_id < nvals then {
            kinds[v.sv_id] = v.sv_kind
        }
        i += 1
    }
    return kinds
}

// ---------------------------------------------------------------- SSA IR helpers

function stage1_mir_ssa_opt_instr_uses(instr: Stage1MirSsaInstr) -> [integer] {
    let mutable out: [integer] = []
    when instr is {
        Stage1MirSsaInstr.si_const_int(dst: _d, value: _v) => { }
        Stage1MirSsaInstr.si_const_bool(dst: _d, value: _v) => { }
        Stage1MirSsaInstr.si_const_float_bits(dst: _d, bits: _b) => { }
        Stage1MirSsaInstr.si_copy(dst: _d, src: s) => {
            out.push(s)
        }
        Stage1MirSsaInstr.si_unary(dst: _d, op: _op, src: s) => {
            out.push(s)
        }
        Stage1MirSsaInstr.si_binary(dst: _d, op: _op, left: l, right: r) => {
            out.push(l)
            out.push(r)
        }
        Stage1MirSsaInstr.si_convert(dst: _d, src: s, op: _op) => {
            out.push(s)
        }
        Stage1MirSsaInstr.si_call(dst: _dst, callee: _c, args: args) => {
            let mutable i = 0
            while i < args.length() {
                out.push(args[i])
                i += 1
            }
        }
    }
    return out
}

function stage1_mir_ssa_opt_instr_def(instr: Stage1MirSsaInstr) -> Option<integer> {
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

function stage1_mir_ssa_opt_term_uses(term: Stage1MirSsaTerm) -> [integer] {
    let mutable out: [integer] = []
    when term is {
        Stage1MirSsaTerm.st_jump(target: _t) => { }
        Stage1MirSsaTerm.st_jump_if_true(cond: c, target: _t, fallthrough: _f) => {
            out.push(c)
        }
        Stage1MirSsaTerm.st_jump_if_false(cond: c, target: _t, fallthrough: _f) => {
            out.push(c)
        }
        Stage1MirSsaTerm.st_return(value: value) => {
            when value is {
                Option.some(value: s) => {
                    out.push(s)
                }
                Option.none => { }
            }
        }
        Stage1MirSsaTerm.st_trap(message: _m) => { }
    }
    return out
}

function stage1_mir_ssa_opt_term_targets(term: Stage1MirSsaTerm) -> [integer] {
    let mutable out: [integer] = []
    when term is {
        Stage1MirSsaTerm.st_jump(target: t) => {
            out.push(t)
        }
        Stage1MirSsaTerm.st_jump_if_true(cond: _c, target: t, fallthrough: f) => {
            out.push(t)
            out.push(f)
        }
        Stage1MirSsaTerm.st_jump_if_false(cond: _c, target: t, fallthrough: f) => {
            out.push(t)
            out.push(f)
        }
        Stage1MirSsaTerm.st_return(value: _v) => { }
        Stage1MirSsaTerm.st_trap(message: _m) => { }
    }
    return out
}

function stage1_mir_ssa_opt_term_targets_label(term: Stage1MirSsaTerm, label: integer) -> boolean {
    let targets = stage1_mir_ssa_opt_term_targets(term)
    let mutable i = 0
    while i < targets.length() {
        if targets[i] == label then {
            return true
        }
        i += 1
    }
    return false
}

// ---------------------------------------------------------------- checked int64 arithmetic

function stage1_mir_ssa_opt_int64_min() -> integer {
    return -9223372036854775807 - 1
}

function stage1_mir_ssa_opt_int64_max() -> integer {
    return 9223372036854775807
}

function stage1_mir_ssa_opt_checked_add(a: integer, b: integer) -> Option<integer> {
    let min = stage1_mir_ssa_opt_int64_min()
    let max = stage1_mir_ssa_opt_int64_max()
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

function stage1_mir_ssa_opt_checked_sub(a: integer, b: integer) -> Option<integer> {
    let min = stage1_mir_ssa_opt_int64_min()
    let max = stage1_mir_ssa_opt_int64_max()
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

function stage1_mir_ssa_opt_checked_mul(a: integer, b: integer) -> Option<integer> {
    let min = stage1_mir_ssa_opt_int64_min()
    let max = stage1_mir_ssa_opt_int64_max()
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

function stage1_mir_ssa_opt_checked_neg(a: integer) -> Option<integer> {
    if a == stage1_mir_ssa_opt_int64_min() then {
        return Option.none
    }
    return Option.some(value: -a)
}

// ---------------------------------------------------------------- float helpers

// Raw IEEE-754 binary64 bit patterns <-> X float values, using the exact same
// runtime bitcasts as stage1_mir_ssa's evaluator.  `from_bits` canonicalizes
// NaN materialization in X; this is why arithmetic folding is skipped whenever
// either operand or the result is NaN (see float_arith_bits), keeping NaN
// payload/runtime behavior untouched.  Unary float neg/pos are folded purely
// on bits and preserve signed zeros and NaN payloads exactly.
function stage1_mir_ssa_opt_float_from_bits(bits: integer) -> float {
    return _runtime_binary_f64_from_bits(bits) as float
}

function stage1_mir_ssa_opt_float_to_bits(value: float) -> integer {
    return _runtime_binary_f64_bits_from_double(value) as integer
}

function stage1_mir_ssa_opt_float_is_nan(bits: integer) -> boolean {
    let exp_mask = 9218868437227405312
    let frac_mask = 4503599627370495
    return (bits & exp_mask) == exp_mask and (bits & frac_mask) != 0
}

function stage1_mir_ssa_opt_float_neg_bits(bits: integer) -> integer {
    // Flip the sign bit; matches the evaluator's IEEE-754 negation for -0.0
    // and NaN payloads (payload bits otherwise preserved).
    return bits ^ stage1_mir_ssa_opt_int64_min()
}

// Fold float binary arithmetic from constant bit patterns.  Returns None for
// non-arithmetic operators, for NaN operands, or when the result is NaN, so
// NaN payload canonicalization and trap-free runtime behavior are preserved.
function stage1_mir_ssa_opt_float_arith_bits(op: Stage1MirBinaryOp, a_bits: integer, b_bits: integer) -> Option<integer> {
    if stage1_mir_ssa_opt_float_is_nan(a_bits) or stage1_mir_ssa_opt_float_is_nan(b_bits) then {
        return Option.none
    }
    let fa = stage1_mir_ssa_opt_float_from_bits(a_bits)
    let fb = stage1_mir_ssa_opt_float_from_bits(b_bits)
    let mutable result_bits = 0
    when op is {
        Stage1MirBinaryOp.mb_add => {
            result_bits = stage1_mir_ssa_opt_float_to_bits(fa + fb)
        }
        Stage1MirBinaryOp.mb_sub => {
            result_bits = stage1_mir_ssa_opt_float_to_bits(fa - fb)
        }
        Stage1MirBinaryOp.mb_mul => {
            result_bits = stage1_mir_ssa_opt_float_to_bits(fa * fb)
        }
        Stage1MirBinaryOp.mb_div => {
            result_bits = stage1_mir_ssa_opt_float_to_bits(fa / fb)
        }
        _ => {
            return Option.none
        }
    }
    if stage1_mir_ssa_opt_float_is_nan(result_bits) then {
        return Option.none
    }
    return Option.some(value: result_bits)
}

// Ordered IEEE-754 comparison of constant float bit patterns.  Matches the
// evaluator: NaN is false for ==, <, <=, >, >= and true for !=; signed zeros
// compare equal; infinities follow the usual order.
function stage1_mir_ssa_opt_float_compare_bool(op: Stage1MirBinaryOp, a_bits: integer, b_bits: integer) -> Option<boolean> {
    let fa = stage1_mir_ssa_opt_float_from_bits(a_bits)
    let fb = stage1_mir_ssa_opt_float_from_bits(b_bits)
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

// float -> int conversion guard matching X/MIR/evaluator: -2^63 <= d < 2^63
// (NaN fails the first ordered comparison).  None means the instruction traps
// at runtime and therefore must be left in place.
function stage1_mir_ssa_opt_float_to_int_value(bits: integer) -> Option<integer> {
    let d = stage1_mir_ssa_opt_float_from_bits(bits)
    let limit = 9223372036854775808.0
    if not (d >= -limit) then {
        return Option.none
    }
    if not (d < limit) then {
        return Option.none
    }
    return Option.some(value: d as integer)
}

// ---------------------------------------------------------------- const / alias_map state

function stage1_mir_ssa_opt_new_state(nvals: integer, kinds: [Stage1MirKind]) -> Stage1MirSsaOptState {
    return Stage1MirSsaOptState(
        so_nvals: nvals,
        so_kinds: kinds,
        so_ckind: stage1_mir_ssa_opt_int_list(nvals, 0),
        so_cint: stage1_mir_ssa_opt_int_list(nvals, 0),
        so_cbool: stage1_mir_ssa_opt_bool_list(nvals, false),
        so_alias: stage1_mir_ssa_opt_int_list(nvals, -1))
}

function stage1_mir_ssa_opt_record_const(mutable st: Stage1MirSsaOptState, instr: Stage1MirSsaInstr) {
    when instr is {
        Stage1MirSsaInstr.si_const_int(dst: d, value: v) => {
            if d >= 0 and d < st.so_nvals then {
                let kc = stage1_mir.kind_code(st.so_kinds[d])
                if kc == 1 or kc == 4 then {
                    st.so_ckind[d] = 1
                    st.so_cint[d] = v
                }
            }
        }
        Stage1MirSsaInstr.si_const_bool(dst: d, value: b) => {
            if d >= 0 and d < st.so_nvals then {
                if stage1_mir.kind_code(st.so_kinds[d]) == 2 then {
                    st.so_ckind[d] = 2
                    st.so_cbool[d] = b
                }
            }
        }
        Stage1MirSsaInstr.si_const_float_bits(dst: d, bits: b) => {
            if d >= 0 and d < st.so_nvals then {
                if stage1_mir.kind_code(st.so_kinds[d]) == 3 then {
                    st.so_ckind[d] = 3
                    st.so_cint[d] = b
                }
            }
        }
        _ => { }
    }
    return
}

function stage1_mir_ssa_opt_build_const_state(blocks: [Stage1MirSsaBlock], nvals: integer, kinds: [Stage1MirKind]) -> Stage1MirSsaOptState {
    let mutable st = stage1_mir_ssa_opt_new_state(nvals, kinds)
    let mutable bi = 0
    while bi < blocks.length() {
        let blk = blocks[bi]
        let mutable ii = 0
        while ii < blk.sb_instrs.length() {
            let instr = blk.sb_instrs[ii]
            when instr is {
                Stage1MirSsaInstr.si_const_int(dst: _d, value: _v) => {
                    stage1_mir_ssa_opt_record_const(st, instr)
                }
                Stage1MirSsaInstr.si_const_bool(dst: _d, value: _v) => {
                    stage1_mir_ssa_opt_record_const(st, instr)
                }
                Stage1MirSsaInstr.si_const_float_bits(dst: _d, bits: _v) => {
                    stage1_mir_ssa_opt_record_const(st, instr)
                }
                Stage1MirSsaInstr.si_copy(dst: d, src: s) => {
                    if d >= 0 and d < nvals and s >= 0 and s < nvals and d != s then {
                        st.so_alias[d] = s
                    }
                }
                _ => { }
            }
            ii += 1
        }
        bi += 1
    }
    return st
}

function stage1_mir_ssa_opt_resolve(st: Stage1MirSsaOptState, v: integer) -> integer {
    let mutable cur = v
    let mutable steps = 0
    while cur >= 0 and cur < st.so_nvals and st.so_alias[cur] >= 0 and steps < st.so_nvals + 1 {
        let next = st.so_alias[cur]
        if next == cur then {
            return cur
        }
        cur = next
        steps += 1
    }
    return cur
}

function stage1_mir_ssa_opt_resolve_alias(alias_map: [integer], nvals: integer, v: integer) -> integer {
    let mutable cur = v
    let mutable steps = 0
    while cur >= 0 and cur < nvals and alias_map[cur] >= 0 and steps < nvals + 1 {
        let next = alias_map[cur]
        if next == cur then {
            return cur
        }
        cur = next
        steps += 1
    }
    return cur
}

// ---------------------------------------------------------------- CFG / dominators / op keys

function stage1_mir_ssa_opt_unary_op_code(op: Stage1MirUnaryOp) -> integer {
    when op is {
        Stage1MirUnaryOp.mu_not => { return 1 }
        Stage1MirUnaryOp.mu_neg => { return 2 }
        Stage1MirUnaryOp.mu_pos => { return 3 }
        Stage1MirUnaryOp.mu_bitnot => { return 4 }
    }
    return 0
}

function stage1_mir_ssa_opt_binary_op_code(op: Stage1MirBinaryOp) -> integer {
    when op is {
        Stage1MirBinaryOp.mb_add => { return 1 }
        Stage1MirBinaryOp.mb_sub => { return 2 }
        Stage1MirBinaryOp.mb_mul => { return 3 }
        Stage1MirBinaryOp.mb_div => { return 4 }
        Stage1MirBinaryOp.mb_rem => { return 5 }
        Stage1MirBinaryOp.mb_eq => { return 6 }
        Stage1MirBinaryOp.mb_ne => { return 7 }
        Stage1MirBinaryOp.mb_lt => { return 8 }
        Stage1MirBinaryOp.mb_le => { return 9 }
        Stage1MirBinaryOp.mb_gt => { return 10 }
        Stage1MirBinaryOp.mb_ge => { return 11 }
        Stage1MirBinaryOp.mb_bitand => { return 12 }
        Stage1MirBinaryOp.mb_bitor => { return 13 }
        Stage1MirBinaryOp.mb_bitxor => { return 14 }
        Stage1MirBinaryOp.mb_shl => { return 15 }
        Stage1MirBinaryOp.mb_shr => { return 16 }
        Stage1MirBinaryOp.mb_bool_and => { return 17 }
        Stage1MirBinaryOp.mb_bool_or => { return 18 }
    }
    return 0
}

function stage1_mir_ssa_opt_convert_op_code(op: Stage1MirConvertOp) -> integer {
    when op is {
        Stage1MirConvertOp.mc_int_to_float => { return 1 }
        Stage1MirConvertOp.mc_float_to_int => { return 2 }
    }
    return 0
}

// Operators whose two operand orders are semantically identical for every
// supported scalar kind (checked int add/mul overflow is symmetric, IEEE-754
// add/mul is commutative including NaN/signed zero, bitwise/comparison/bool
// operators are commutative).
function stage1_mir_ssa_opt_binary_commutative(op: Stage1MirBinaryOp) -> boolean {
    when op is {
        Stage1MirBinaryOp.mb_add => { return true }
        Stage1MirBinaryOp.mb_mul => { return true }
        Stage1MirBinaryOp.mb_eq => { return true }
        Stage1MirBinaryOp.mb_ne => { return true }
        Stage1MirBinaryOp.mb_bitand => { return true }
        Stage1MirBinaryOp.mb_bitor => { return true }
        Stage1MirBinaryOp.mb_bitxor => { return true }
        Stage1MirBinaryOp.mb_bool_and => { return true }
        Stage1MirBinaryOp.mb_bool_or => { return true }
        _ => { return false }
    }
    return false
}

// Standard iterative dominator sets: dom[b][a] is true iff block a dominates
// block b; block 0 is the entry/root.
function stage1_mir_ssa_opt_dominators(preds: [[integer]]) -> [[boolean]] {
    let n = preds.length()
    let mutable dom: [[boolean]] = []
    let mutable b = 0
    while b < n {
        if b == 0 then {
            let mutable root_row = stage1_mir_ssa_opt_bool_list(n, false)
            root_row[0] = true
            dom.push(root_row)
        } else {
            dom.push(stage1_mir_ssa_opt_bool_list(n, true))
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
            let mutable row = stage1_mir_ssa_opt_bool_list(n, true)
            let p_list = preds[b]
            if p_list.length() == 0 then {
                row = stage1_mir_ssa_opt_bool_list(n, false)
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
            let mutable sj = 0
            while sj < n {
                if row[sj] != old_row[sj] then {
                    same = false
                }
                sj += 1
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

function stage1_mir_ssa_opt_build_cfg(blocks: [Stage1MirSsaBlock]) -> Stage1MirSsaOptCfg {
    let n = blocks.length()
    let mutable labels: [integer] = []
    let mutable i = 0
    while i < n {
        labels.push(blocks[i].sb_label)
        i += 1
    }
    let mutable succs: [[integer]] = []
    let mutable preds: [[integer]] = []
    i = 0
    while i < n {
        succs.push([])
        preds.push([])
        i += 1
    }
    i = 0
    while i < n {
        when blocks[i].sb_term is {
            Option.some(value: term) => {
                let targets = stage1_mir_ssa_opt_term_targets(term)
                let mutable ti = 0
                while ti < targets.length() {
                    let t_bi = stage1_mir_ssa_opt_find_block_index(blocks, targets[ti])
                    if t_bi >= 0 and not stage1_mir_ssa_opt_contains_ints(succs[i], t_bi) then {
                        let mutable srow = succs[i]
                        srow.push(t_bi)
                        succs[i] = srow
                        let mutable prow = preds[t_bi]
                        prow.push(i)
                        preds[t_bi] = prow
                    }
                    ti += 1
                }
            }
            Option.none => { }
        }
        i += 1
    }
    let dom = stage1_mir_ssa_opt_dominators(preds)
    let mutable depth: [integer] = []
    i = 0
    while i < n {
        let row = dom[i]
        let mutable count = 0
        let mutable j = 0
        while j < n {
            if row[j] then {
                count += 1
            }
            j += 1
        }
        depth.push(count)
        i += 1
    }
    return Stage1MirSsaOptCfg(cfg_labels: labels, cfg_succs: succs, cfg_preds: preds, cfg_dom: dom, cfg_depth: depth)
}

// Canonical expression key for a pure non-trapping instruction, or None for
// instructions that are not CSE candidates (copies/calls).  Operands are
// resolved through the current CSE alias map so chains of eliminated
// expressions share one key.  Destination kind code is part of the key so
// char/int constants with equal numeric bits are never merged.
function stage1_mir_ssa_opt_cse_key(instr: Stage1MirSsaInstr, kinds: [Stage1MirKind], alias_map: [integer], nvals: integer) -> Option<string> {
    when instr is {
        Stage1MirSsaInstr.si_const_int(dst: d, value: v) => {
            if d < 0 or d >= nvals then {
                return Option.none
            }
            return Option.some(value: "ci|" + string(stage1_mir.kind_code(kinds[d])) + "|" + string(v))
        }
        Stage1MirSsaInstr.si_const_bool(dst: d, value: v) => {
            if d < 0 or d >= nvals then {
                return Option.none
            }
            let mutable btext = "0"
            if v then {
                btext = "1"
            }
            return Option.some(value: "cb|" + string(stage1_mir.kind_code(kinds[d])) + "|" + btext)
        }
        Stage1MirSsaInstr.si_const_float_bits(dst: d, bits: b) => {
            if d < 0 or d >= nvals then {
                return Option.none
            }
            return Option.some(value: "cf|" + string(stage1_mir.kind_code(kinds[d])) + "|" + string(b))
        }
        Stage1MirSsaInstr.si_copy(dst: _d, src: _s) => {
            return Option.none
        }
        Stage1MirSsaInstr.si_unary(dst: d, op: op, src: s) => {
            if d < 0 or d >= nvals then {
                return Option.none
            }
            let rs = stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, s)
            return Option.some(value: "u|" + string(stage1_mir.kind_code(kinds[d])) + "|" + string(stage1_mir_ssa_opt_unary_op_code(op)) + "|" + string(rs))
        }
        Stage1MirSsaInstr.si_binary(dst: d, op: op, left: l, right: r) => {
            if d < 0 or d >= nvals then {
                return Option.none
            }
            let rl = stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, l)
            let rr = stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, r)
            let mutable a = rl
            let mutable b = rr
            if stage1_mir_ssa_opt_binary_commutative(op) and a > b then {
                a = rr
                b = rl
            }
            return Option.some(value: "b|" + string(stage1_mir.kind_code(kinds[d])) + "|" + string(stage1_mir_ssa_opt_binary_op_code(op)) + "|" + string(a) + "|" + string(b))
        }
        Stage1MirSsaInstr.si_convert(dst: d, src: s, op: op) => {
            if d < 0 or d >= nvals then {
                return Option.none
            }
            let rs = stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, s)
            return Option.some(value: "v|" + string(stage1_mir.kind_code(kinds[d])) + "|" + string(stage1_mir_ssa_opt_convert_op_code(op)) + "|" + string(rs))
        }
        Stage1MirSsaInstr.si_call(dst: _dst, callee: _c, args: _a) => {
            return Option.none
        }
    }
    return Option.none
}

// ---------------------------------------------------------------- folding

function stage1_mir_ssa_opt_fold_unary(st: Stage1MirSsaOptState, dst: integer, op: Stage1MirUnaryOp, src: integer) -> Option<Stage1MirSsaInstr> {
    if dst < 0 or dst >= st.so_nvals or src < 0 or src >= st.so_nvals then {
        return Option.none
    }
    let ck = st.so_ckind[src]
    if ck == 0 then {
        return Option.none
    }
    let rk = stage1_mir.kind_code(st.so_kinds[src])
    let dk = stage1_mir.kind_code(st.so_kinds[dst])
    when op is {
        Stage1MirUnaryOp.mu_not => {
            if ck == 2 and rk == 2 and dk == 2 then {
                return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: not st.so_cbool[src]))
            }
        }
        Stage1MirUnaryOp.mu_neg => {
            if ck == 1 and rk == 1 and dk == 1 then {
                when stage1_mir_ssa_opt_checked_neg(st.so_cint[src]) is {
                    Option.some(value: nv) => {
                        return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: nv))
                    }
                    Option.none => { }
                }
            }
            if ck == 3 and rk == 3 and dk == 3 then {
                return Option.some(value: Stage1MirSsaInstr.si_const_float_bits(
                    dst: dst,
                    bits: stage1_mir_ssa_opt_float_neg_bits(st.so_cint[src])))
            }
        }
        Stage1MirUnaryOp.mu_pos => {
            if ck == 1 and rk == 1 and dk == 1 then {
                return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: st.so_cint[src]))
            }
            if ck == 3 and rk == 3 and dk == 3 then {
                return Option.some(value: Stage1MirSsaInstr.si_const_float_bits(dst: dst, bits: st.so_cint[src]))
            }
        }
        Stage1MirUnaryOp.mu_bitnot => {
            if ck == 1 and rk == 1 and dk == 1 then {
                return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: ~st.so_cint[src]))
            }
        }
    }
    return Option.none
}

function stage1_mir_ssa_opt_fold_binary(st: Stage1MirSsaOptState, dst: integer, op: Stage1MirBinaryOp, left: integer, right: integer) -> Option<Stage1MirSsaInstr> {
    if dst < 0 or dst >= st.so_nvals or left < 0 or left >= st.so_nvals or right < 0 or right >= st.so_nvals then {
        return Option.none
    }
    let lk = stage1_mir.kind_code(st.so_kinds[left])
    let rk = stage1_mir.kind_code(st.so_kinds[right])
    let dk = stage1_mir.kind_code(st.so_kinds[dst])
    let lck = st.so_ckind[left]
    let rck = st.so_ckind[right]
    if lck == 0 or rck == 0 then {
        return Option.none
    }
    if lk == 1 and rk == 1 and lck == 1 and rck == 1 then {
        let a = st.so_cint[left]
        let b = st.so_cint[right]
        when op is {
            Stage1MirBinaryOp.mb_eq => {
                if dk == 2 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: a == b))
                }
            }
            Stage1MirBinaryOp.mb_ne => {
                if dk == 2 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: a != b))
                }
            }
            Stage1MirBinaryOp.mb_lt => {
                if dk == 2 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: a < b))
                }
            }
            Stage1MirBinaryOp.mb_le => {
                if dk == 2 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: a <= b))
                }
            }
            Stage1MirBinaryOp.mb_gt => {
                if dk == 2 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: a > b))
                }
            }
            Stage1MirBinaryOp.mb_ge => {
                if dk == 2 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: a >= b))
                }
            }
            Stage1MirBinaryOp.mb_add => {
                if dk == 1 then {
                    when stage1_mir_ssa_opt_checked_add(a, b) is {
                        Option.some(value: v) => {
                            return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: v))
                        }
                        Option.none => { }
                    }
                }
            }
            Stage1MirBinaryOp.mb_sub => {
                if dk == 1 then {
                    when stage1_mir_ssa_opt_checked_sub(a, b) is {
                        Option.some(value: v) => {
                            return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: v))
                        }
                        Option.none => { }
                    }
                }
            }
            Stage1MirBinaryOp.mb_mul => {
                if dk == 1 then {
                    when stage1_mir_ssa_opt_checked_mul(a, b) is {
                        Option.some(value: v) => {
                            return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: v))
                        }
                        Option.none => { }
                    }
                }
            }
            Stage1MirBinaryOp.mb_div => {
                if dk == 1 and b != 0 and not (a == stage1_mir_ssa_opt_int64_min() and b == -1) then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: a / b))
                }
            }
            Stage1MirBinaryOp.mb_rem => {
                if dk == 1 and b != 0 and not (a == stage1_mir_ssa_opt_int64_min() and b == -1) then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: a % b))
                }
            }
            Stage1MirBinaryOp.mb_bitand => {
                if dk == 1 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: a & b))
                }
            }
            Stage1MirBinaryOp.mb_bitor => {
                if dk == 1 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: a | b))
                }
            }
            Stage1MirBinaryOp.mb_bitxor => {
                if dk == 1 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: a ^ b))
                }
            }
            Stage1MirBinaryOp.mb_shl => {
                if dk == 1 and b >= 0 and b < 64 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: a << b))
                }
            }
            Stage1MirBinaryOp.mb_shr => {
                // Arithmetic right shift of a negative value is
                // implementation-defined in C; fold only non-negative left
                // operands, matching stage1_mir_opt.
                if dk == 1 and b >= 0 and b < 64 and a >= 0 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: a >> b))
                }
            }
            _ => { }
        }
        return Option.none
    }
    if lk == 4 and rk == 4 and lck == 1 and rck == 1 then {
        let a = st.so_cint[left]
        let b = st.so_cint[right]
        when op is {
            Stage1MirBinaryOp.mb_eq => {
                if dk == 2 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: a == b))
                }
            }
            Stage1MirBinaryOp.mb_ne => {
                if dk == 2 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: a != b))
                }
            }
            Stage1MirBinaryOp.mb_lt => {
                if dk == 2 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: a < b))
                }
            }
            Stage1MirBinaryOp.mb_le => {
                if dk == 2 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: a <= b))
                }
            }
            Stage1MirBinaryOp.mb_gt => {
                if dk == 2 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: a > b))
                }
            }
            Stage1MirBinaryOp.mb_ge => {
                if dk == 2 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: a >= b))
                }
            }
            _ => { }
        }
        return Option.none
    }
    if lk == 3 and rk == 3 and lck == 3 and rck == 3 then {
        let a = st.so_cint[left]
        let b = st.so_cint[right]
        when op is {
            Stage1MirBinaryOp.mb_eq => {
                if dk == 2 then {
                    when stage1_mir_ssa_opt_float_compare_bool(op, a, b) is {
                        Option.some(value: c) => {
                            return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: c))
                        }
                        Option.none => { }
                    }
                }
            }
            Stage1MirBinaryOp.mb_ne => {
                if dk == 2 then {
                    when stage1_mir_ssa_opt_float_compare_bool(op, a, b) is {
                        Option.some(value: c) => {
                            return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: c))
                        }
                        Option.none => { }
                    }
                }
            }
            Stage1MirBinaryOp.mb_lt => {
                if dk == 2 then {
                    when stage1_mir_ssa_opt_float_compare_bool(op, a, b) is {
                        Option.some(value: c) => {
                            return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: c))
                        }
                        Option.none => { }
                    }
                }
            }
            Stage1MirBinaryOp.mb_le => {
                if dk == 2 then {
                    when stage1_mir_ssa_opt_float_compare_bool(op, a, b) is {
                        Option.some(value: c) => {
                            return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: c))
                        }
                        Option.none => { }
                    }
                }
            }
            Stage1MirBinaryOp.mb_gt => {
                if dk == 2 then {
                    when stage1_mir_ssa_opt_float_compare_bool(op, a, b) is {
                        Option.some(value: c) => {
                            return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: c))
                        }
                        Option.none => { }
                    }
                }
            }
            Stage1MirBinaryOp.mb_ge => {
                if dk == 2 then {
                    when stage1_mir_ssa_opt_float_compare_bool(op, a, b) is {
                        Option.some(value: c) => {
                            return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: c))
                        }
                        Option.none => { }
                    }
                }
            }
            Stage1MirBinaryOp.mb_add => {
                if dk == 3 then {
                    when stage1_mir_ssa_opt_float_arith_bits(op, a, b) is {
                        Option.some(value: r) => {
                            return Option.some(value: Stage1MirSsaInstr.si_const_float_bits(dst: dst, bits: r))
                        }
                        Option.none => { }
                    }
                }
            }
            Stage1MirBinaryOp.mb_sub => {
                if dk == 3 then {
                    when stage1_mir_ssa_opt_float_arith_bits(op, a, b) is {
                        Option.some(value: r) => {
                            return Option.some(value: Stage1MirSsaInstr.si_const_float_bits(dst: dst, bits: r))
                        }
                        Option.none => { }
                    }
                }
            }
            Stage1MirBinaryOp.mb_mul => {
                if dk == 3 then {
                    when stage1_mir_ssa_opt_float_arith_bits(op, a, b) is {
                        Option.some(value: r) => {
                            return Option.some(value: Stage1MirSsaInstr.si_const_float_bits(dst: dst, bits: r))
                        }
                        Option.none => { }
                    }
                }
            }
            Stage1MirBinaryOp.mb_div => {
                if dk == 3 then {
                    when stage1_mir_ssa_opt_float_arith_bits(op, a, b) is {
                        Option.some(value: r) => {
                            return Option.some(value: Stage1MirSsaInstr.si_const_float_bits(dst: dst, bits: r))
                        }
                        Option.none => { }
                    }
                }
            }
            _ => { }
        }
        return Option.none
    }
    if lk == 2 and rk == 2 and lck == 2 and rck == 2 then {
        let ab = st.so_cbool[left]
        let bb = st.so_cbool[right]
        when op is {
            Stage1MirBinaryOp.mb_bool_and => {
                if dk == 2 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: ab and bb))
                }
            }
            Stage1MirBinaryOp.mb_bool_or => {
                if dk == 2 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: ab or bb))
                }
            }
            _ => { }
        }
        return Option.none
    }
    return Option.none
}

// Constant-fold int<->float conversions from known constants.
//   int -> float is total: fold always using the same float cast as the
//   evaluator (round-to-nearest-even, including INT64_MAX -> 2^63).
//   float -> int traps on NaN/out-of-range in X: fold only when the guarded
//   value is in range; trapping conversions stay in place so the runtime trap
//   remains observable with the same message.
function stage1_mir_ssa_opt_fold_convert(st: Stage1MirSsaOptState, dst: integer, src: integer, op: Stage1MirConvertOp) -> Option<Stage1MirSsaInstr> {
    if dst < 0 or dst >= st.so_nvals or src < 0 or src >= st.so_nvals then {
        return Option.none
    }
    let sk = stage1_mir.kind_code(st.so_kinds[src])
    let dk = stage1_mir.kind_code(st.so_kinds[dst])
    let ck = st.so_ckind[src]
    when op is {
        Stage1MirConvertOp.mc_int_to_float => {
            if ck == 1 and sk == 1 and dk == 3 then {
                let bits = stage1_mir_ssa_opt_float_to_bits(st.so_cint[src] as float)
                return Option.some(value: Stage1MirSsaInstr.si_const_float_bits(dst: dst, bits: bits))
            }
        }
        Stage1MirConvertOp.mc_float_to_int => {
            if ck == 3 and sk == 3 and dk == 1 then {
                when stage1_mir_ssa_opt_float_to_int_value(st.so_cint[src]) is {
                    Option.some(value: v) => {
                        return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: v))
                    }
                    Option.none => { }
                }
            }
        }
    }
    return Option.none
}

// Algebraic identities are applied only after constant folding fails, so a
// trapping constant expression is never rewritten by an identity.  Every rule
// preserves both result and trap behavior under checked int64 semantics.
function stage1_mir_ssa_opt_simplify_algebraic(st: Stage1MirSsaOptState, dst: integer, op: Stage1MirBinaryOp, left: integer, right: integer) -> Option<Stage1MirSsaInstr> {
    if dst < 0 or dst >= st.so_nvals or left < 0 or left >= st.so_nvals or right < 0 or right >= st.so_nvals then {
        return Option.none
    }
    let lkc = stage1_mir.kind_code(st.so_kinds[left])
    let rkc = stage1_mir.kind_code(st.so_kinds[right])
    let dkc = stage1_mir.kind_code(st.so_kinds[dst])

    // Same-operand comparisons for int and char (never float: NaN).
    if left == right and dkc == 2 and ((lkc == 1 and rkc == 1) or (lkc == 4 and rkc == 4)) then {
        when op is {
            Stage1MirBinaryOp.mb_eq => {
                return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: true))
            }
            Stage1MirBinaryOp.mb_le => {
                return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: true))
            }
            Stage1MirBinaryOp.mb_ge => {
                return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: true))
            }
            Stage1MirBinaryOp.mb_ne => {
                return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: false))
            }
            Stage1MirBinaryOp.mb_lt => {
                return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: false))
            }
            Stage1MirBinaryOp.mb_gt => {
                return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: false))
            }
            _ => { }
        }
    }

    if lkc == 1 and rkc == 1 and dkc == 1 then {
        let lconst = st.so_ckind[left] == 1
        let rconst = st.so_ckind[right] == 1
        let lv = st.so_cint[left]
        let rv = st.so_cint[right]
        when op is {
            Stage1MirBinaryOp.mb_add => {
                if rconst and rv == 0 then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: left))
                }
                if lconst and lv == 0 then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: right))
                }
            }
            Stage1MirBinaryOp.mb_sub => {
                if rconst and rv == 0 then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: left))
                }
                if left == right then {
                    // Checked x - x is always 0 and cannot overflow.
                    return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: 0))
                }
            }
            Stage1MirBinaryOp.mb_mul => {
                if (lconst and lv == 0) or (rconst and rv == 0) then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: 0))
                }
                if rconst and rv == 1 then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: left))
                }
                if lconst and lv == 1 then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: right))
                }
            }
            Stage1MirBinaryOp.mb_div => {
                if rconst and rv == 1 then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: left))
                }
            }
            Stage1MirBinaryOp.mb_rem => {
                if rconst and rv == 1 then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: 0))
                }
            }
            Stage1MirBinaryOp.mb_bitand => {
                if (lconst and lv == 0) or (rconst and rv == 0) then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: 0))
                }
                if rconst and rv == -1 then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: left))
                }
                if lconst and lv == -1 then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: right))
                }
                if left == right then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: left))
                }
            }
            Stage1MirBinaryOp.mb_bitor => {
                if (lconst and lv == -1) or (rconst and rv == -1) then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: -1))
                }
                if rconst and rv == 0 then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: left))
                }
                if lconst and lv == 0 then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: right))
                }
                if left == right then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: left))
                }
            }
            Stage1MirBinaryOp.mb_bitxor => {
                if rconst and rv == 0 then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: left))
                }
                if lconst and lv == 0 then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: right))
                }
                if left == right then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_int(dst: dst, value: 0))
                }
            }
            Stage1MirBinaryOp.mb_shl => {
                if rconst and rv == 0 then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: left))
                }
            }
            Stage1MirBinaryOp.mb_shr => {
                if rconst and rv == 0 then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: left))
                }
            }
            _ => { }
        }
        return Option.none
    }

    if lkc == 2 and rkc == 2 and dkc == 2 then {
        let lconst = st.so_ckind[left] == 2
        let rconst = st.so_ckind[right] == 2
        let lb = st.so_cbool[left]
        let rb = st.so_cbool[right]
        when op is {
            Stage1MirBinaryOp.mb_bool_and => {
                if (lconst and not lb) or (rconst and not rb) then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: false))
                }
                if rconst and rb then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: left))
                }
                if lconst and lb then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: right))
                }
                if left == right then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: left))
                }
            }
            Stage1MirBinaryOp.mb_bool_or => {
                if (lconst and lb) or (rconst and rb) then {
                    return Option.some(value: Stage1MirSsaInstr.si_const_bool(dst: dst, value: true))
                }
                if rconst and not rb then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: left))
                }
                if lconst and not lb then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: right))
                }
                if left == right then {
                    return Option.some(value: Stage1MirSsaInstr.si_copy(dst: dst, src: left))
                }
            }
            _ => { }
        }
        return Option.none
    }
    return Option.none
}

function stage1_mir_ssa_opt_single_result(instr: Stage1MirSsaInstr, kind: integer) -> Stage1MirSsaOptInstrResult {
    let mutable out: [Stage1MirSsaInstr] = []
    out.push(instr)
    return Stage1MirSsaOptInstrResult(sir_instrs: out, sir_kind: kind)
}

// Append a fresh int SSA value (sv_slot = -1, allocated by compaction) and
// return its id.  Used by wave 8 strength-reduction expansion; `values` and
// `kinds` stay dense and aligned.
function stage1_mir_ssa_opt_new_temp(mutable values: [Stage1MirSsaValue], mutable kinds: [Stage1MirKind], kind: Stage1MirKind) -> integer {
    let id = values.length()
    values.push(Stage1MirSsaValue(sv_id: id, sv_kind: kind, sv_slot: -1))
    kinds.push(kind)
    return id
}

function stage1_mir_ssa_opt_is_pow2(d: integer) -> boolean {
    if d < 2 then {
        return false
    }
    return (d & (d - 1)) == 0
}

function stage1_mir_ssa_opt_pow2_log2(d: integer) -> integer {
    let mutable k = 0
    let mutable v = d
    while v > 1 {
        v = v >> 1
        k += 1
    }
    return k
}

// x / d with d = 2^k, k in 1..62, as arithmetic shifts.  bias = (x >> 63) &
// (d - 1) rounds negative non-multiples toward zero; x + bias cannot
// overflow (x >= 0 adds 0, x < 0 adds at most 2^62 - 1 and stays <= 2^62 - 2),
// so the checked add never traps.  Negative divisors compute q = x / d and
// negate (|q| <= 2^62, so the neg cannot trap).
function stage1_mir_ssa_opt_expand_div_pow2(mutable values: [Stage1MirSsaValue], mutable kinds: [Stage1MirKind], dst: integer, x: integer, d: integer, k: integer, negative: boolean) -> [Stage1MirSsaInstr] {
    let mutable out: [Stage1MirSsaInstr] = []
    let c63 = stage1_mir_ssa_opt_new_temp(values, kinds, Stage1MirKind.mk_int)
    let t_sign = stage1_mir_ssa_opt_new_temp(values, kinds, Stage1MirKind.mk_int)
    let c_mask = stage1_mir_ssa_opt_new_temp(values, kinds, Stage1MirKind.mk_int)
    let t_bias = stage1_mir_ssa_opt_new_temp(values, kinds, Stage1MirKind.mk_int)
    let t_sum = stage1_mir_ssa_opt_new_temp(values, kinds, Stage1MirKind.mk_int)
    let c_k = stage1_mir_ssa_opt_new_temp(values, kinds, Stage1MirKind.mk_int)
    out.push(Stage1MirSsaInstr.si_const_int(dst: c63, value: 63))
    out.push(Stage1MirSsaInstr.si_binary(dst: t_sign, op: Stage1MirBinaryOp.mb_shr, left: x, right: c63))
    out.push(Stage1MirSsaInstr.si_const_int(dst: c_mask, value: d - 1))
    out.push(Stage1MirSsaInstr.si_binary(dst: t_bias, op: Stage1MirBinaryOp.mb_bitand, left: t_sign, right: c_mask))
    out.push(Stage1MirSsaInstr.si_binary(dst: t_sum, op: Stage1MirBinaryOp.mb_add, left: x, right: t_bias))
    out.push(Stage1MirSsaInstr.si_const_int(dst: c_k, value: k))
    if negative then {
        let t_q = stage1_mir_ssa_opt_new_temp(values, kinds, Stage1MirKind.mk_int)
        out.push(Stage1MirSsaInstr.si_binary(dst: t_q, op: Stage1MirBinaryOp.mb_shr, left: t_sum, right: c_k))
        out.push(Stage1MirSsaInstr.si_unary(dst: dst, op: Stage1MirUnaryOp.mu_neg, src: t_q))
    } else {
        out.push(Stage1MirSsaInstr.si_binary(dst: dst, op: Stage1MirBinaryOp.mb_shr, left: t_sum, right: c_k))
    }
    return out
}

// x % d with d = 2^k (or |d| = 2^k for negative divisors; the truncated
// remainder follows the dividend sign and is independent of divisor sign):
// bias = (x >> 63) & (d - 1); r = ((x + bias) & (d - 1)) - bias.  Both the
// checked add and the checked sub are provably overflow-free for all int64 x.
function stage1_mir_ssa_opt_expand_rem_pow2(mutable values: [Stage1MirSsaValue], mutable kinds: [Stage1MirKind], dst: integer, x: integer, d: integer) -> [Stage1MirSsaInstr] {
    let mutable out: [Stage1MirSsaInstr] = []
    let c63 = stage1_mir_ssa_opt_new_temp(values, kinds, Stage1MirKind.mk_int)
    let t_sign = stage1_mir_ssa_opt_new_temp(values, kinds, Stage1MirKind.mk_int)
    let c_mask = stage1_mir_ssa_opt_new_temp(values, kinds, Stage1MirKind.mk_int)
    let t_bias = stage1_mir_ssa_opt_new_temp(values, kinds, Stage1MirKind.mk_int)
    let t_sum = stage1_mir_ssa_opt_new_temp(values, kinds, Stage1MirKind.mk_int)
    let t_low = stage1_mir_ssa_opt_new_temp(values, kinds, Stage1MirKind.mk_int)
    out.push(Stage1MirSsaInstr.si_const_int(dst: c63, value: 63))
    out.push(Stage1MirSsaInstr.si_binary(dst: t_sign, op: Stage1MirBinaryOp.mb_shr, left: x, right: c63))
    out.push(Stage1MirSsaInstr.si_const_int(dst: c_mask, value: d - 1))
    out.push(Stage1MirSsaInstr.si_binary(dst: t_bias, op: Stage1MirBinaryOp.mb_bitand, left: t_sign, right: c_mask))
    out.push(Stage1MirSsaInstr.si_binary(dst: t_sum, op: Stage1MirBinaryOp.mb_add, left: x, right: t_bias))
    out.push(Stage1MirSsaInstr.si_binary(dst: t_low, op: Stage1MirBinaryOp.mb_bitand, left: t_sum, right: c_mask))
    out.push(Stage1MirSsaInstr.si_binary(dst: dst, op: Stage1MirBinaryOp.mb_sub, left: t_low, right: t_bias))
    return out
}

// Wave 8 strength reduction: rewrite non-constant int `x / d` and `x % d`
// for d = +/-2^k (k in 1..62; -1 and INT64_MIN are excluded because they can
// trap or negate-overflow) into non-trapping shift/mask/add/sub sequences.
// Constant dividends were folded (or trap and must stay), so only non-constant
// dividends are rewritten here.
function stage1_mir_ssa_opt_strength_reduce(mutable st: Stage1MirSsaOptState, mutable values: [Stage1MirSsaValue], mutable kinds: [Stage1MirKind], dst: integer, op: Stage1MirBinaryOp, left: integer, right: integer) -> Option<[Stage1MirSsaInstr]> {
    if dst < 0 or dst >= st.so_nvals or left < 0 or left >= st.so_nvals or right < 0 or right >= st.so_nvals then {
        return Option.none
    }
    if stage1_mir.kind_code(st.so_kinds[dst]) != 1 then {
        return Option.none
    }
    if stage1_mir.kind_code(st.so_kinds[left]) != 1 then {
        return Option.none
    }
    if stage1_mir.kind_code(st.so_kinds[right]) != 1 then {
        return Option.none
    }
    if st.so_ckind[left] != 0 then {
        return Option.none
    }
    if st.so_ckind[right] != 1 then {
        return Option.none
    }
    let d = st.so_cint[right]
    when op is {
        Stage1MirBinaryOp.mb_div => {
            if d >= 2 and stage1_mir_ssa_opt_is_pow2(d) then {
                let k = stage1_mir_ssa_opt_pow2_log2(d)
                let instrs = stage1_mir_ssa_opt_expand_div_pow2(values, kinds, dst, left, d, k, false)
                return Option.some(value: instrs)
            }
            if d <= -2 and d != stage1_mir_ssa_opt_int64_min() then {
                let ad = -d
                if stage1_mir_ssa_opt_is_pow2(ad) then {
                    let k = stage1_mir_ssa_opt_pow2_log2(ad)
                    let instrs = stage1_mir_ssa_opt_expand_div_pow2(values, kinds, dst, left, ad, k, true)
                    return Option.some(value: instrs)
                }
            }
        }
        Stage1MirBinaryOp.mb_rem => {
            if d >= 2 and stage1_mir_ssa_opt_is_pow2(d) then {
                let instrs = stage1_mir_ssa_opt_expand_rem_pow2(values, kinds, dst, left, d)
                return Option.some(value: instrs)
            }
            if d <= -2 and d != stage1_mir_ssa_opt_int64_min() then {
                let ad = -d
                if stage1_mir_ssa_opt_is_pow2(ad) then {
                    let instrs = stage1_mir_ssa_opt_expand_rem_pow2(values, kinds, dst, left, ad)
                    return Option.some(value: instrs)
                }
            }
        }
        _ => { }
    }
    return Option.none
}

function stage1_mir_ssa_opt_simplify_instr(mutable st: Stage1MirSsaOptState, mutable values: [Stage1MirSsaValue], mutable kinds: [Stage1MirKind], instr: Stage1MirSsaInstr) -> Stage1MirSsaOptInstrResult {
    when instr is {
        Stage1MirSsaInstr.si_const_int(dst: _d, value: _v) => {
            return stage1_mir_ssa_opt_single_result(instr, 0)
        }
        Stage1MirSsaInstr.si_const_bool(dst: _d, value: _v) => {
            return stage1_mir_ssa_opt_single_result(instr, 0)
        }
        Stage1MirSsaInstr.si_const_float_bits(dst: _d, bits: _b) => {
            return stage1_mir_ssa_opt_single_result(instr, 0)
        }
        Stage1MirSsaInstr.si_copy(dst: d, src: s) => {
            let rs = stage1_mir_ssa_opt_resolve(st, s)
            return stage1_mir_ssa_opt_single_result(Stage1MirSsaInstr.si_copy(dst: d, src: rs), 0)
        }
        Stage1MirSsaInstr.si_unary(dst: d, op: op, src: s) => {
            let rs = stage1_mir_ssa_opt_resolve(st, s)
            when stage1_mir_ssa_opt_fold_unary(st, d, op, rs) is {
                Option.some(value: folded) => {
                    return stage1_mir_ssa_opt_single_result(folded, 1)
                }
                Option.none => { }
            }
            if d >= 0 and d < st.so_nvals and rs >= 0 and rs < st.so_nvals then {
                let rk = stage1_mir.kind_code(st.so_kinds[rs])
                let dk = stage1_mir.kind_code(st.so_kinds[d])
                when op is {
                    Stage1MirUnaryOp.mu_pos => {
                        // Unary plus on int and float is a non-trapping
                        // bit-preserving identity (safe for -0.0 and NaN
                        // payloads); lower it to a copy for propagation.
                        if (rk == 1 and dk == 1) or (rk == 3 and dk == 3) then {
                            return stage1_mir_ssa_opt_single_result(Stage1MirSsaInstr.si_copy(dst: d, src: rs), 2)
                        }
                    }
                    _ => { }
                }
            }
            return stage1_mir_ssa_opt_single_result(Stage1MirSsaInstr.si_unary(dst: d, op: op, src: rs), 0)
        }
        Stage1MirSsaInstr.si_binary(dst: d, op: op, left: l, right: r) => {
            let rl = stage1_mir_ssa_opt_resolve(st, l)
            let rr = stage1_mir_ssa_opt_resolve(st, r)
            when stage1_mir_ssa_opt_fold_binary(st, d, op, rl, rr) is {
                Option.some(value: folded) => {
                    return stage1_mir_ssa_opt_single_result(folded, 1)
                }
                Option.none => { }
            }
            when stage1_mir_ssa_opt_simplify_algebraic(st, d, op, rl, rr) is {
                Option.some(value: simplified) => {
                    return stage1_mir_ssa_opt_single_result(simplified, 2)
                }
                Option.none => { }
            }
            when stage1_mir_ssa_opt_strength_reduce(st, values, kinds, d, op, rl, rr) is {
                Option.some(value: expanded) => {
                    return Stage1MirSsaOptInstrResult(sir_instrs: expanded, sir_kind: 3)
                }
                Option.none => { }
            }
            return stage1_mir_ssa_opt_single_result(Stage1MirSsaInstr.si_binary(dst: d, op: op, left: rl, right: rr), 0)
        }
        Stage1MirSsaInstr.si_convert(dst: d, src: s, op: op) => {
            let rs = stage1_mir_ssa_opt_resolve(st, s)
            when stage1_mir_ssa_opt_fold_convert(st, d, rs, op) is {
                Option.some(value: folded) => {
                    return stage1_mir_ssa_opt_single_result(folded, 1)
                }
                Option.none => { }
            }
            return stage1_mir_ssa_opt_single_result(Stage1MirSsaInstr.si_convert(dst: d, src: rs, op: op), 0)
        }
        Stage1MirSsaInstr.si_call(dst: dst, callee: callee, args: args) => {
            let mutable new_args: [integer] = []
            let mutable i = 0
            while i < args.length() {
                new_args.push(stage1_mir_ssa_opt_resolve(st, args[i]))
                i += 1
            }
            return stage1_mir_ssa_opt_single_result(Stage1MirSsaInstr.si_call(dst: dst, callee: callee, args: new_args), 0)
        }
    }
    return stage1_mir_ssa_opt_single_result(instr, 0)
}

// ---------------------------------------------------------------- use rewriting

function stage1_mir_ssa_opt_rewrite_instr_uses(instr: Stage1MirSsaInstr, alias_map: [integer], nvals: integer) -> Stage1MirSsaInstr {
    when instr is {
        Stage1MirSsaInstr.si_const_int(dst: d, value: v) => {
            return Stage1MirSsaInstr.si_const_int(dst: d, value: v)
        }
        Stage1MirSsaInstr.si_const_bool(dst: d, value: v) => {
            return Stage1MirSsaInstr.si_const_bool(dst: d, value: v)
        }
        Stage1MirSsaInstr.si_const_float_bits(dst: d, bits: b) => {
            return Stage1MirSsaInstr.si_const_float_bits(dst: d, bits: b)
        }
        Stage1MirSsaInstr.si_copy(dst: d, src: s) => {
            return Stage1MirSsaInstr.si_copy(dst: d, src: stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, s))
        }
        Stage1MirSsaInstr.si_unary(dst: d, op: op, src: s) => {
            return Stage1MirSsaInstr.si_unary(dst: d, op: op, src: stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, s))
        }
        Stage1MirSsaInstr.si_binary(dst: d, op: op, left: l, right: r) => {
            return Stage1MirSsaInstr.si_binary(
                dst: d,
                op: op,
                left: stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, l),
                right: stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, r))
        }
        Stage1MirSsaInstr.si_convert(dst: d, src: s, op: op) => {
            return Stage1MirSsaInstr.si_convert(
                dst: d,
                src: stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, s),
                op: op)
        }
        Stage1MirSsaInstr.si_call(dst: dst, callee: callee, args: args) => {
            let mutable out: [integer] = []
            let mutable i = 0
            while i < args.length() {
                out.push(stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, args[i]))
                i += 1
            }
            return Stage1MirSsaInstr.si_call(dst: dst, callee: callee, args: out)
        }
    }
    return instr
}

function stage1_mir_ssa_opt_rewrite_term_uses_opt(opt: Option<Stage1MirSsaTerm>, alias_map: [integer], nvals: integer) -> Option<Stage1MirSsaTerm> {
    when opt is {
        Option.some(value: term) => {
            when term is {
                Stage1MirSsaTerm.st_jump(target: t) => {
                    return Option.some(value: Stage1MirSsaTerm.st_jump(target: t))
                }
                Stage1MirSsaTerm.st_jump_if_true(cond: c, target: t, fallthrough: f) => {
                    return Option.some(value: Stage1MirSsaTerm.st_jump_if_true(
                        cond: stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, c),
                        target: t,
                        fallthrough: f))
                }
                Stage1MirSsaTerm.st_jump_if_false(cond: c, target: t, fallthrough: f) => {
                    return Option.some(value: Stage1MirSsaTerm.st_jump_if_false(
                        cond: stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, c),
                        target: t,
                        fallthrough: f))
                }
                Stage1MirSsaTerm.st_return(value: value) => {
                    when value is {
                        Option.some(value: s) => {
                            return Option.some(value: Stage1MirSsaTerm.st_return(value: Option.some(
                                value: stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, s))))
                        }
                        Option.none => {
                            return Option.some(value: Stage1MirSsaTerm.st_return(value: Option.none))
                        }
                    }
                }
                Stage1MirSsaTerm.st_trap(message: m) => {
                    return Option.some(value: Stage1MirSsaTerm.st_trap(message: m))
                }
            }
        }
        Option.none => {
            return Option.none
        }
    }
    return Option.none
}

// ---------------------------------------------------------------- copy propagation

function stage1_mir_ssa_opt_copy_propagate(blocks: [Stage1MirSsaBlock], nvals: integer, mutable stats: Stage1MirSsaOptStats) -> [Stage1MirSsaBlock] {
    let mutable alias_map = stage1_mir_ssa_opt_int_list(nvals, -1)
    let mutable copy_count = 0
    let mutable bi = 0
    while bi < blocks.length() {
        let blk = blocks[bi]
        let mutable ii = 0
        while ii < blk.sb_instrs.length() {
            when blk.sb_instrs[ii] is {
                Stage1MirSsaInstr.si_copy(dst: d, src: s) => {
                    if d >= 0 and d < nvals and s >= 0 and s < nvals and d != s then {
                        alias_map[d] = s
                        copy_count += 1
                    }
                }
                _ => { }
            }
            ii += 1
        }
        bi += 1
    }
    if copy_count == 0 then {
        return blocks
    }

    let mutable out: [Stage1MirSsaBlock] = []
    bi = 0
    while bi < blocks.length() {
        let blk = blocks[bi]
        let mutable new_phis: [Stage1MirSsaPhi] = []
        let mutable pi = 0
        while pi < blk.sb_phis.length() {
            let phi = blk.sb_phis[pi]
            let mutable incoming: [Stage1MirSsaPhiArg] = []
            let mutable ai = 0
            while ai < phi.sp_incoming.length() {
                let arg = phi.sp_incoming[ai]
                incoming.push(Stage1MirSsaPhiArg(
                    spa_pred: arg.spa_pred,
                    spa_value: stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, arg.spa_value)))
                ai += 1
            }
            new_phis.push(Stage1MirSsaPhi(sp_dst: phi.sp_dst, sp_incoming: incoming))
            pi += 1
        }
        let mutable new_instrs: [Stage1MirSsaInstr] = []
        let mutable ii = 0
        while ii < blk.sb_instrs.length() {
            let instr = blk.sb_instrs[ii]
            let mutable drop = false
            when instr is {
                Stage1MirSsaInstr.si_copy(dst: d, src: s) => {
                    if d >= 0 and d < nvals and s >= 0 and s < nvals and d != s then {
                        drop = true
                    }
                }
                _ => { }
            }
            if not drop then {
                new_instrs.push(stage1_mir_ssa_opt_rewrite_instr_uses(instr, alias_map, nvals))
            }
            ii += 1
        }
        let new_term = stage1_mir_ssa_opt_rewrite_term_uses_opt(blk.sb_term, alias_map, nvals)
        out.push(Stage1MirSsaBlock(
            sb_label: blk.sb_label,
            sb_phis: new_phis,
            sb_instrs: new_instrs,
            sb_term: new_term))
        bi += 1
    }
    stats.so_copies_propagated += copy_count
    return out
}

// ---------------------------------------------------------------- global CSE / GVN

// Scoped dominator-tree expression table: an expression computed in a block is
// available only in that block's dominator-tree subtree, so sibling branches
// never share a definition that does not dominate them.  Only pure,
// non-trapping instructions are numbered (the same predicate DCE uses), so
// replacing a later evaluation by an earlier dominating one cannot introduce a
// trap or change side effects; calls are never CSE'd and pure SSA values are
// immutable across calls (the IR has no memory/globals).  Redundant
// instructions are aliased to the surviving value and removed; all uses
// (instructions, phi incoming values, terminators) are rewritten through the
// alias map before returning.
function stage1_mir_ssa_opt_cse(blocks: [Stage1MirSsaBlock], nvals: integer, kinds: [Stage1MirKind], mutable stats: Stage1MirSsaOptStats) -> [Stage1MirSsaBlock] {
    let n = blocks.length()
    if n == 0 then {
        return blocks
    }
    let cfg = stage1_mir_ssa_opt_build_cfg(blocks)
    let st = stage1_mir_ssa_opt_build_const_state(blocks, nvals, kinds)

    // Dominator-tree children (ascending block index order).
    let mutable children: [[integer]] = []
    let mutable i = 0
    while i < n {
        children.push([])
        i += 1
    }
    let mutable b = 1
    while b < n {
        let mutable best = 0
        let mutable best_depth = -1
        let mutable a = 0
        while a < n {
            if a != b and cfg.cfg_dom[b][a] and cfg.cfg_depth[a] > best_depth then {
                best_depth = cfg.cfg_depth[a]
                best = a
            }
            a += 1
        }
        let mutable ch = children[best]
        ch.push(b)
        children[best] = ch
        b += 1
    }

    let mutable alias_map = stage1_mir_ssa_opt_int_list(nvals, -1)
    let mutable eliminated = 0
    let mutable avail: {string: integer} = {}
    let mutable undo_keys: [string] = []
    let mutable stack_b: [integer] = []
    let mutable stack_child: [integer] = []
    let mutable stack_mark: [integer] = []
    stack_b.push(0)
    stack_child.push(-1)
    stack_mark.push(0)
    while stack_b.length() > 0 {
        let top = stack_b.length() - 1
        let bi = stack_b[top]
        let ci = stack_child[top]
        if ci == -1 then {
            let blk = blocks[bi]
            let mutable ii = 0
            while ii < blk.sb_instrs.length() {
                let instr = blk.sb_instrs[ii]
                let mutable candidate = false
                when instr is {
                    Stage1MirSsaInstr.si_const_int(dst: _d, value: _v) => { candidate = true }
                    Stage1MirSsaInstr.si_const_bool(dst: _d, value: _v) => { candidate = true }
                    Stage1MirSsaInstr.si_const_float_bits(dst: _d, bits: _b) => { candidate = true }
                    Stage1MirSsaInstr.si_copy(dst: _d, src: _s) => { candidate = false }
                    Stage1MirSsaInstr.si_call(dst: _d, callee: _c, args: _a) => { candidate = false }
                    _ => {
                        candidate = stage1_mir_ssa_opt_can_remove_when_dead(instr, kinds, st)
                    }
                }
                if candidate then {
                    when stage1_mir_ssa_opt_instr_def(instr) is {
                        Option.some(value: d) => {
                            if d >= 0 and d < nvals and alias_map[d] < 0 then {
                                when stage1_mir_ssa_opt_cse_key(instr, kinds, alias_map, nvals) is {
                                    Option.some(value: key) => {
                                        let mutable found = -1
                                        when maps.get(avail, key) is {
                                            Option.some(value: existing) => {
                                                if existing >= 0 then {
                                                    found = existing
                                                }
                                            }
                                            Option.none => { }
                                        }
                                        if found >= 0 then {
                                            alias_map[d] = found
                                            eliminated += 1
                                        } else {
                                            maps.set(avail, key, d)
                                            undo_keys.push(key)
                                        }
                                    }
                                    Option.none => { }
                                }
                            }
                        }
                        Option.none => { }
                    }
                }
                ii += 1
            }
            stack_child[top] = 0
        } else {
            let ch = children[bi]
            if ci < ch.length() then {
                let child = ch[ci]
                stack_child[top] = ci + 1
                stack_b.push(child)
                stack_child.push(-1)
                stack_mark.push(undo_keys.length())
            } else {
                let mark = stack_mark[top]
                while undo_keys.length() > mark {
                    let k = undo_keys[undo_keys.length() - 1]
                    undo_keys.pop()
                    maps.set(avail, k, -1)
                }
                stack_b.pop()
                stack_child.pop()
                stack_mark.pop()
            }
        }
    }

    if eliminated == 0 then {
        return blocks
    }

    let mutable out: [Stage1MirSsaBlock] = []
    let mutable bi2 = 0
    while bi2 < blocks.length() {
        let blk = blocks[bi2]
        let mutable new_phis: [Stage1MirSsaPhi] = []
        let mutable pi = 0
        while pi < blk.sb_phis.length() {
            let phi = blk.sb_phis[pi]
            let mutable incoming: [Stage1MirSsaPhiArg] = []
            let mutable ai = 0
            while ai < phi.sp_incoming.length() {
                let arg = phi.sp_incoming[ai]
                incoming.push(Stage1MirSsaPhiArg(
                    spa_pred: arg.spa_pred,
                    spa_value: stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, arg.spa_value)))
                ai += 1
            }
            new_phis.push(Stage1MirSsaPhi(sp_dst: phi.sp_dst, sp_incoming: incoming))
            pi += 1
        }
        let mutable new_instrs: [Stage1MirSsaInstr] = []
        let mutable ii = 0
        while ii < blk.sb_instrs.length() {
            let instr = blk.sb_instrs[ii]
            let mutable drop = false
            when stage1_mir_ssa_opt_instr_def(instr) is {
                Option.some(value: d) => {
                    if d >= 0 and d < nvals and alias_map[d] >= 0 then {
                        drop = true
                    }
                }
                Option.none => { }
            }
            if not drop then {
                new_instrs.push(stage1_mir_ssa_opt_rewrite_instr_uses(instr, alias_map, nvals))
            }
            ii += 1
        }
        let new_term = stage1_mir_ssa_opt_rewrite_term_uses_opt(blk.sb_term, alias_map, nvals)
        out.push(Stage1MirSsaBlock(
            sb_label: blk.sb_label,
            sb_phis: new_phis,
            sb_instrs: new_instrs,
            sb_term: new_term))
        bi2 += 1
    }
    stats.so_cse_eliminated += eliminated
    return out
}

// ---------------------------------------------------------------- phi simplification

function stage1_mir_ssa_opt_phi_same_incoming(phi1: Stage1MirSsaPhi, phi2: Stage1MirSsaPhi, alias_map: [integer], nvals: integer) -> boolean {
    if phi1.sp_incoming.length() != phi2.sp_incoming.length() then {
        return false
    }
    let mutable i = 0
    while i < phi1.sp_incoming.length() {
        let a1 = phi1.sp_incoming[i]
        let v1 = stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, a1.spa_value)
        let mutable found = false
        let mutable j = 0
        while j < phi2.sp_incoming.length() {
            let a2 = phi2.sp_incoming[j]
            if a2.spa_pred == a1.spa_pred then {
                let v2 = stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, a2.spa_value)
                if v1 == v2 then {
                    found = true
                }
            }
            j += 1
        }
        if not found then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_mir_ssa_opt_phi_simplify(blocks: [Stage1MirSsaBlock], nvals: integer, kinds: [Stage1MirKind], mutable stats: Stage1MirSsaOptStats) -> [Stage1MirSsaBlock] {
    let const_st = stage1_mir_ssa_opt_build_const_state(blocks, nvals, kinds)
    let mutable alias_map = stage1_mir_ssa_opt_int_list(nvals, -1)
    let mutable const_kind = stage1_mir_ssa_opt_int_list(nvals, 0)
    let mutable const_int = stage1_mir_ssa_opt_int_list(nvals, 0)
    let mutable const_bool = stage1_mir_ssa_opt_bool_list(nvals, false)
    let mutable changed = true
    let mutable guard = 0
    while changed and guard < nvals + 2 {
        changed = false
        guard += 1
        let mutable bi = 0
        while bi < blocks.length() {
            let blk = blocks[bi]
            let mutable pi = 0
            while pi < blk.sb_phis.length() {
                let phi = blk.sb_phis[pi]
                let dst = phi.sp_dst
                if dst >= 0 and dst < nvals and const_kind[dst] == 0 and stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, dst) == dst then {
                    let mutable distinct: [integer] = []
                    let mutable ai = 0
                    while ai < phi.sp_incoming.length() {
                        let rv = stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, phi.sp_incoming[ai].spa_value)
                        if rv != dst and not stage1_mir_ssa_opt_contains_ints(distinct, rv) then {
                            distinct.push(rv)
                        }
                        ai += 1
                    }
                    let mutable handled = false
                    let mutable trivial_target = -1
                    if distinct.length() == 1 then {
                        let v = distinct[0]
                        if v != dst and stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, v) != dst then {
                            trivial_target = v
                        }
                    }
                    if trivial_target >= 0 then {
                        alias_map[dst] = trivial_target
                        stats.so_phis_simplified += 1
                        changed = true
                        handled = true
                    }
                    // Constant-equal incoming values (including self backedge
                    // references): replace the phi with a const instruction at
                    // the start of the block.  The phi's own block already
                    // dominated every use, so the const definition keeps the
                    // same dominance and same-block position (first instr).
                    if not handled and distinct.length() > 0 then {
                        let mutable all_const = true
                        let mutable seen_const = false
                        let mutable ck = 0
                        let mutable ci = 0
                        let mutable cb = false
                        let mutable ai2 = 0
                        while ai2 < phi.sp_incoming.length() {
                            let rv = stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, phi.sp_incoming[ai2].spa_value)
                            if rv != dst then {
                                let mutable rk = 0
                                let mutable ri = 0
                                let mutable rb = false
                                if rv >= 0 and rv < nvals then {
                                    if const_kind[rv] != 0 then {
                                        rk = const_kind[rv]
                                        ri = const_int[rv]
                                        rb = const_bool[rv]
                                    } else if const_st.so_ckind[rv] != 0 then {
                                        rk = const_st.so_ckind[rv]
                                        ri = const_st.so_cint[rv]
                                        rb = const_st.so_cbool[rv]
                                    }
                                }
                                if rk == 0 then {
                                    all_const = false
                                } else if not seen_const then {
                                    seen_const = true
                                    ck = rk
                                    ci = ri
                                    cb = rb
                                } else if rk != ck then {
                                    all_const = false
                                } else if ck == 1 and ri != ci then {
                                    all_const = false
                                } else if ck == 2 and rb != cb then {
                                    all_const = false
                                } else if ck == 3 and ri != ci then {
                                    // Float constant phi: exact 64-bit pattern
                                    // must match (NaN payloads/signed zeros).
                                    all_const = false
                                }
                            }
                            ai2 += 1
                        }
                        if all_const and seen_const then {
                            let dkc = stage1_mir.kind_code(kinds[dst])
                            let valid = (ck == 1 and (dkc == 1 or dkc == 4)) or (ck == 2 and dkc == 2) or (ck == 3 and dkc == 3)
                            if valid then {
                                const_kind[dst] = ck
                                const_int[dst] = ci
                                const_bool[dst] = cb
                                stats.so_phis_simplified += 1
                                changed = true
                                handled = true
                            }
                        }
                    }
                    if not handled then {
                        let mutable dup_target = -1
                        let mutable q = 0
                        while q < pi and dup_target < 0 {
                            let other = blk.sb_phis[q]
                            let od = other.sp_dst
                            if od >= 0 and od < nvals and const_kind[od] == 0 and stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, od) == od then {
                                if stage1_mir_ssa_opt_phi_same_incoming(phi, other, alias_map, nvals) then {
                                    dup_target = od
                                }
                            }
                            q += 1
                        }
                        if dup_target >= 0 then {
                            alias_map[dst] = dup_target
                            stats.so_phis_simplified += 1
                            changed = true
                        }
                    }
                }
                pi += 1
            }
            bi += 1
        }
    }

    let mutable out: [Stage1MirSsaBlock] = []
    let mutable bi2 = 0
    while bi2 < blocks.length() {
        let blk = blocks[bi2]
        let mutable new_phis: [Stage1MirSsaPhi] = []
        let mutable new_instrs: [Stage1MirSsaInstr] = []
        let mutable pi = 0
        while pi < blk.sb_phis.length() {
            let phi = blk.sb_phis[pi]
            let dst = phi.sp_dst
            if dst >= 0 and dst < nvals and const_kind[dst] != 0 then {
                if const_kind[dst] == 1 then {
                    new_instrs.push(Stage1MirSsaInstr.si_const_int(dst: dst, value: const_int[dst]))
                } else if const_kind[dst] == 2 then {
                    new_instrs.push(Stage1MirSsaInstr.si_const_bool(dst: dst, value: const_bool[dst]))
                } else {
                    new_instrs.push(Stage1MirSsaInstr.si_const_float_bits(dst: dst, bits: const_int[dst]))
                }
            } else {
                let rd = stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, dst)
                if rd == dst then {
                    let mutable incoming: [Stage1MirSsaPhiArg] = []
                    let mutable ai = 0
                    while ai < phi.sp_incoming.length() {
                        let arg = phi.sp_incoming[ai]
                        incoming.push(Stage1MirSsaPhiArg(
                            spa_pred: arg.spa_pred,
                            spa_value: stage1_mir_ssa_opt_resolve_alias(alias_map, nvals, arg.spa_value)))
                        ai += 1
                    }
                    new_phis.push(Stage1MirSsaPhi(sp_dst: dst, sp_incoming: incoming))
                }
            }
            pi += 1
        }
        let mutable ii = 0
        while ii < blk.sb_instrs.length() {
            new_instrs.push(stage1_mir_ssa_opt_rewrite_instr_uses(blk.sb_instrs[ii], alias_map, nvals))
            ii += 1
        }
        let new_term = stage1_mir_ssa_opt_rewrite_term_uses_opt(blk.sb_term, alias_map, nvals)
        out.push(Stage1MirSsaBlock(
            sb_label: blk.sb_label,
            sb_phis: new_phis,
            sb_instrs: new_instrs,
            sb_term: new_term))
        bi2 += 1
    }
    return out
}

// ---------------------------------------------------------------- branch simplification

function stage1_mir_ssa_opt_const_bool_of(st: Stage1MirSsaOptState, v: integer) -> integer {
    let r = stage1_mir_ssa_opt_resolve(st, v)
    if r < 0 or r >= st.so_nvals then {
        return -1
    }
    if st.so_ckind[r] != 2 then {
        return -1
    }
    if st.so_cbool[r] then {
        return 1
    }
    return 0
}

function stage1_mir_ssa_opt_branch_simplify(blocks: [Stage1MirSsaBlock], nvals: integer, kinds: [Stage1MirKind], mutable stats: Stage1MirSsaOptStats) -> [Stage1MirSsaBlock] {
    let st = stage1_mir_ssa_opt_build_const_state(blocks, nvals, kinds)
    // Wave 8: map bool `not` results to their operand so branches can be
    // inverted without waiting for a separate pass.
    let mutable not_src = stage1_mir_ssa_opt_int_list(nvals, -1)
    let mutable nbi = 0
    while nbi < blocks.length() {
        let nblk = blocks[nbi]
        let mutable nii = 0
        while nii < nblk.sb_instrs.length() {
            when nblk.sb_instrs[nii] is {
                Stage1MirSsaInstr.si_unary(dst: d, op: op, src: s) => {
                    when op is {
                        Stage1MirUnaryOp.mu_not => {
                            if d >= 0 and d < nvals and s >= 0 and s < nvals then {
                                not_src[d] = s
                            }
                        }
                        _ => { }
                    }
                }
                _ => { }
            }
            nii += 1
        }
        nbi += 1
    }
    let nb = blocks.length()
    let mutable terms: [Option<Stage1MirSsaTerm>] = []
    let mutable dropped_sources: [integer] = []
    let mutable dropped_targets: [integer] = []
    let mutable bi = 0
    while bi < nb {
        let blk = blocks[bi]
        let mutable new_term = blk.sb_term
        when blk.sb_term is {
            Option.some(value: term) => {
                when term is {
                    Stage1MirSsaTerm.st_jump_if_true(cond: c, target: t, fallthrough: f) => {
                        let cb = stage1_mir_ssa_opt_const_bool_of(st, c)
                        if cb >= 0 then {
                            let mutable taken = t
                            let mutable other = f
                            if cb == 0 then {
                                taken = f
                                other = t
                            }
                            new_term = Option.some(value: Stage1MirSsaTerm.st_jump(target: taken))
                            stats.so_branches_simplified += 1
                            if taken != other then {
                                dropped_sources.push(blk.sb_label)
                                dropped_targets.push(other)
                            }
                        } else if t == f then {
                            new_term = Option.some(value: Stage1MirSsaTerm.st_jump(target: t))
                            stats.so_branches_simplified += 1
                        } else {
                            let rc = stage1_mir_ssa_opt_resolve(st, c)
                            if rc >= 0 and rc < nvals and not_src[rc] >= 0 then {
                                new_term = Option.some(value: Stage1MirSsaTerm.st_jump_if_false(cond: not_src[rc], target: t, fallthrough: f))
                                stats.so_branches_simplified += 1
                            }
                        }
                    }
                    Stage1MirSsaTerm.st_jump_if_false(cond: c, target: t, fallthrough: f) => {
                        let cb = stage1_mir_ssa_opt_const_bool_of(st, c)
                        if cb >= 0 then {
                            let mutable taken = f
                            let mutable other = t
                            if cb == 0 then {
                                taken = t
                                other = f
                            }
                            new_term = Option.some(value: Stage1MirSsaTerm.st_jump(target: taken))
                            stats.so_branches_simplified += 1
                            if taken != other then {
                                dropped_sources.push(blk.sb_label)
                                dropped_targets.push(other)
                            }
                        } else if t == f then {
                            new_term = Option.some(value: Stage1MirSsaTerm.st_jump(target: t))
                            stats.so_branches_simplified += 1
                        } else {
                            let rc = stage1_mir_ssa_opt_resolve(st, c)
                            if rc >= 0 and rc < nvals and not_src[rc] >= 0 then {
                                new_term = Option.some(value: Stage1MirSsaTerm.st_jump_if_true(cond: not_src[rc], target: t, fallthrough: f))
                                stats.so_branches_simplified += 1
                            }
                        }
                    }
                    _ => { }
                }
            }
            Option.none => { }
        }
        terms.push(new_term)
        bi += 1
    }

    let mutable out: [Stage1MirSsaBlock] = []
    bi = 0
    while bi < nb {
        let blk = blocks[bi]
        let mutable new_phis: [Stage1MirSsaPhi] = []
        let mutable pi = 0
        while pi < blk.sb_phis.length() {
            let phi = blk.sb_phis[pi]
            let mutable incoming: [Stage1MirSsaPhiArg] = []
            let mutable ai = 0
            while ai < phi.sp_incoming.length() {
                let arg = phi.sp_incoming[ai]
                let mutable drop = false
                let mutable di = 0
                while di < dropped_sources.length() {
                    if dropped_targets[di] == blk.sb_label and dropped_sources[di] == arg.spa_pred then {
                        drop = true
                    }
                    di += 1
                }
                if not drop then {
                    incoming.push(arg)
                }
                ai += 1
            }
            new_phis.push(Stage1MirSsaPhi(sp_dst: phi.sp_dst, sp_incoming: incoming))
            pi += 1
        }
        out.push(Stage1MirSsaBlock(
            sb_label: blk.sb_label,
            sb_phis: new_phis,
            sb_instrs: blk.sb_instrs,
            sb_term: terms[bi]))
        bi += 1
    }
    return out
}

// ---------------------------------------------------------------- unreachable block removal

function stage1_mir_ssa_opt_remove_unreachable(blocks: [Stage1MirSsaBlock], mutable stats: Stage1MirSsaOptStats) -> [Stage1MirSsaBlock] {
    let n = blocks.length()
    if n == 0 then {
        return blocks
    }
    let mutable reachable = stage1_mir_ssa_opt_bool_list(n, false)
    let mutable work: [integer] = [0]
    reachable[0] = true
    while work.length() > 0 {
        let idx = work[work.length() - 1]
        work.pop()
        when blocks[idx].sb_term is {
            Option.some(value: term) => {
                let targets = stage1_mir_ssa_opt_term_targets(term)
                let mutable ti = 0
                while ti < targets.length() {
                    let t = targets[ti]
                    let mutable found = -1
                    let mutable bi = 0
                    while bi < n {
                        if blocks[bi].sb_label == t then {
                            found = bi
                        }
                        bi += 1
                    }
                    if found >= 0 and not reachable[found] then {
                        reachable[found] = true
                        work.push(found)
                    }
                    ti += 1
                }
            }
            Option.none => { }
        }
    }
    let mutable removed_count = 0
    let mutable removed_labels: [integer] = []
    let mutable i = 0
    while i < n {
        if not reachable[i] then {
            removed_count += 1
            removed_labels.push(blocks[i].sb_label)
        }
        i += 1
    }
    if removed_count == 0 then {
        return blocks
    }
    let mutable out: [Stage1MirSsaBlock] = []
    i = 0
    while i < n {
        if reachable[i] then {
            let blk = blocks[i]
            let mutable new_phis: [Stage1MirSsaPhi] = []
            let mutable pi = 0
            while pi < blk.sb_phis.length() {
                let phi = blk.sb_phis[pi]
                let mutable incoming: [Stage1MirSsaPhiArg] = []
                let mutable ai = 0
                while ai < phi.sp_incoming.length() {
                    let arg = phi.sp_incoming[ai]
                    if not stage1_mir_ssa_opt_contains_ints(removed_labels, arg.spa_pred) then {
                        incoming.push(arg)
                    }
                    ai += 1
                }
                new_phis.push(Stage1MirSsaPhi(sp_dst: phi.sp_dst, sp_incoming: incoming))
                pi += 1
            }
            out.push(Stage1MirSsaBlock(
                sb_label: blk.sb_label,
                sb_phis: new_phis,
                sb_instrs: blk.sb_instrs,
                sb_term: blk.sb_term))
        }
        i += 1
    }
    stats.so_unreachable_blocks_removed += removed_count
    return out
}

// ---------------------------------------------------------------- trampoline elimination (jump threading)

function stage1_mir_ssa_opt_retarget_term(term: Stage1MirSsaTerm, from_label: integer, to_label: integer) -> Stage1MirSsaTerm {
    when term is {
        Stage1MirSsaTerm.st_jump(target: t) => {
            if t == from_label then {
                return Stage1MirSsaTerm.st_jump(target: to_label)
            }
            return term
        }
        Stage1MirSsaTerm.st_jump_if_true(cond: c, target: t, fallthrough: f) => {
            let mutable nt = t
            let mutable nf = f
            if t == from_label then {
                nt = to_label
            }
            if f == from_label then {
                nf = to_label
            }
            if nt == nf then {
                return Stage1MirSsaTerm.st_jump(target: nt)
            }
            return Stage1MirSsaTerm.st_jump_if_true(cond: c, target: nt, fallthrough: nf)
        }
        Stage1MirSsaTerm.st_jump_if_false(cond: c, target: t, fallthrough: f) => {
            let mutable nt = t
            let mutable nf = f
            if t == from_label then {
                nt = to_label
            }
            if f == from_label then {
                nf = to_label
            }
            if nt == nf then {
                return Stage1MirSsaTerm.st_jump(target: nt)
            }
            return Stage1MirSsaTerm.st_jump_if_false(cond: c, target: nt, fallthrough: nf)
        }
        _ => {
            return term
        }
    }
    return term
}

function stage1_mir_ssa_opt_eliminate_trampolines(blocks: [Stage1MirSsaBlock], mutable stats: Stage1MirSsaOptStats) -> [Stage1MirSsaBlock] {
    let mutable cur = stage1_mir_ssa_opt_copy_blocks(blocks)
    let mutable keep_going = true
    while keep_going {
        keep_going = false
        let nb = cur.length()
        let mutable bi = 1
        while bi < nb and not keep_going {
            let blk = cur[bi]
            let mutable c_label = 0
            let mutable is_tramp = false
            if blk.sb_phis.length() == 0 and blk.sb_instrs.length() == 0 then {
                when blk.sb_term is {
                    Option.some(value: term) => {
                        when term is {
                            Stage1MirSsaTerm.st_jump(target: t) => {
                                c_label = t
                                is_tramp = true
                            }
                            _ => { }
                        }
                    }
                    Option.none => { }
                }
            }
            if is_tramp and c_label != blk.sb_label then {
                let c_idx = stage1_mir_ssa_opt_find_block_index(cur, c_label)
                if c_idx > 0 then {
                    // c_idx > 0: never bypass into the entry block.
                    let mutable safe = true
                    let mutable pred_labels: [integer] = []
                    let mutable pbi = 0
                    while pbi < nb {
                        if pbi != bi then {
                            let pblk = cur[pbi]
                            let mutable targets_b = false
                            let mutable targets_c = false
                            when pblk.sb_term is {
                                Option.some(value: pterm) => {
                                    targets_b = stage1_mir_ssa_opt_term_targets_label(pterm, blk.sb_label)
                                    targets_c = stage1_mir_ssa_opt_term_targets_label(pterm, c_label)
                                }
                                Option.none => { }
                            }
                            if targets_b then {
                                if targets_c then {
                                    // Retargeting would create a duplicate edge
                                    // whose phi values could conflict.
                                    safe = false
                                } else if not stage1_mir_ssa_opt_contains_ints(pred_labels, pblk.sb_label) then {
                                    pred_labels.push(pblk.sb_label)
                                }
                            }
                        }
                        pbi += 1
                    }
                    if pred_labels.length() == 0 then {
                        safe = false
                    }
                    if safe then {
                        let c_blk = cur[c_idx]
                        let mutable c_phis_ok = true
                        let mutable pi = 0
                        while pi < c_blk.sb_phis.length() {
                            let phi = c_blk.sb_phis[pi]
                            let mutable found = false
                            let mutable ai = 0
                            while ai < phi.sp_incoming.length() {
                                if phi.sp_incoming[ai].spa_pred == blk.sb_label then {
                                    found = true
                                }
                                ai += 1
                            }
                            if not found then {
                                c_phis_ok = false
                            }
                            pi += 1
                        }
                        if c_phis_ok then {
                            let sorted_preds = stage1_mir_ssa_opt_sorted_ints(pred_labels)
                            let mutable new_c_phis: [Stage1MirSsaPhi] = []
                            pi = 0
                            while pi < c_blk.sb_phis.length() {
                                let phi = c_blk.sb_phis[pi]
                                let mutable new_incoming: [Stage1MirSsaPhiArg] = []
                                let mutable b_val = -1
                                let mutable ai = 0
                                while ai < phi.sp_incoming.length() {
                                    let arg = phi.sp_incoming[ai]
                                    if arg.spa_pred == blk.sb_label then {
                                        b_val = arg.spa_value
                                    } else {
                                        new_incoming.push(arg)
                                    }
                                    ai += 1
                                }
                                let mutable si = 0
                                while si < sorted_preds.length() {
                                    new_incoming.push(Stage1MirSsaPhiArg(
                                        spa_pred: sorted_preds[si],
                                        spa_value: b_val))
                                    si += 1
                                }
                                new_c_phis.push(Stage1MirSsaPhi(sp_dst: phi.sp_dst, sp_incoming: new_incoming))
                                pi += 1
                            }
                            let mutable next_blocks = stage1_mir_ssa_opt_copy_blocks(cur)
                            next_blocks[c_idx] = Stage1MirSsaBlock(
                                sb_label: c_blk.sb_label,
                                sb_phis: new_c_phis,
                                sb_instrs: c_blk.sb_instrs,
                                sb_term: c_blk.sb_term)
                            let mutable pj = 0
                            while pj < sorted_preds.length() {
                                let plabel = sorted_preds[pj]
                                let pidx = stage1_mir_ssa_opt_find_block_index(next_blocks, plabel)
                                if pidx >= 0 then {
                                    let pblk = next_blocks[pidx]
                                    let mutable new_term_opt: Option<Stage1MirSsaTerm> = Option.none
                                    when pblk.sb_term is {
                                        Option.some(value: pterm) => {
                                            new_term_opt = Option.some(value: stage1_mir_ssa_opt_retarget_term(pterm, blk.sb_label, c_label))
                                        }
                                        Option.none => { }
                                    }
                                    next_blocks[pidx] = Stage1MirSsaBlock(
                                        sb_label: pblk.sb_label,
                                        sb_phis: pblk.sb_phis,
                                        sb_instrs: pblk.sb_instrs,
                                        sb_term: new_term_opt)
                                }
                                pj += 1
                            }
                            let mutable out: [Stage1MirSsaBlock] = []
                            let mutable oi = 0
                            while oi < next_blocks.length() {
                                if oi != bi then {
                                    out.push(next_blocks[oi])
                                }
                                oi += 1
                            }
                            cur = out
                            stats.so_blocks_threaded += 1
                            keep_going = true
                        }
                    }
                }
            }
            bi += 1
        }
    }
    return cur
}

// ---------------------------------------------------------------- loop-invariant code motion

// Collect natural loops keyed by header: for every back edge u -> h with h
// dominating u, compute the natural loop (nodes that reach u without passing
// h) and union all loops sharing header h (multi-latch loops).  Loops are
// sorted by (size, header) ascending so inner loops are processed first.
function stage1_mir_ssa_opt_find_loops(cfg: Stage1MirSsaOptCfg, n: integer) -> [Stage1MirSsaOptLoop] {
    let mutable loops: [Stage1MirSsaOptLoop] = []
    let mutable hi = 0
    while hi < n {
        let mutable in_loop = stage1_mir_ssa_opt_bool_list(n, false)
        let mutable any_back = false
        let mutable ui = 0
        while ui < n {
            let succs_u = cfg.cfg_succs[ui]
            let mutable has_edge = false
            let mutable si = 0
            while si < succs_u.length() {
                if succs_u[si] == hi then {
                    has_edge = true
                }
                si += 1
            }
            if has_edge and cfg.cfg_dom[ui][hi] then {
                any_back = true
                in_loop[hi] = true
                let mutable work: [integer] = []
                if not in_loop[ui] then {
                    in_loop[ui] = true
                    work.push(ui)
                }
                while work.length() > 0 {
                    let x = work[work.length() - 1]
                    work.pop()
                    let p_list = cfg.cfg_preds[x]
                    let mutable pi = 0
                    while pi < p_list.length() {
                        let p = p_list[pi]
                        if p != hi and not in_loop[p] then {
                            in_loop[p] = true
                            work.push(p)
                        }
                        pi += 1
                    }
                }
            }
            ui += 1
        }
        if any_back then {
            let mutable size = 0
            let mutable ci = 0
            while ci < n {
                if in_loop[ci] then {
                    size += 1
                }
                ci += 1
            }
            loops.push(Stage1MirSsaOptLoop(lp_header: hi, lp_blocks: in_loop, lp_size: size))
        }
        hi += 1
    }
    let mutable a = 1
    while a < loops.length() {
        let key = loops[a]
        let mutable b = a - 1
        while b >= 0 and (loops[b].lp_size > key.lp_size or (loops[b].lp_size == key.lp_size and loops[b].lp_header > key.lp_header)) {
            loops[b + 1] = loops[b]
            b -= 1
        }
        loops[b + 1] = key
        a += 1
    }
    return loops
}

// Hoist pure, non-trapping instructions out of natural loops into a unique
// outside predecessor (preheader) of the loop header.  An instruction is
// loop-invariant when every operand is defined outside the loop in a block
// dominating the header, or was itself hoisted earlier in this pass (loop
// blocks are visited in dominator-depth order, so hoisted definitions are
// emitted in dependency order).  The predicate `can_remove_when_dead` is the
// same proof DCE uses: int add/sub/mul, int neg, unguarded div/rem/shifts,
// non-constant float->int conversions and all calls are never hoisted, so no
// trap or effect is introduced on paths where the loop is skipped.  No blocks
// are created or removed; instructions move to the end of the preheader block
// before its terminator.  When the header has zero or multiple outside
// predecessors, or its unique outside predecessor does not dominate it, the
// loop is left unchanged.
function stage1_mir_ssa_opt_licm(blocks: [Stage1MirSsaBlock], nvals: integer, kinds: [Stage1MirKind], mutable stats: Stage1MirSsaOptStats) -> [Stage1MirSsaBlock] {
    let n = blocks.length()
    if n == 0 then {
        return blocks
    }
    let cfg = stage1_mir_ssa_opt_build_cfg(blocks)
    let loops = stage1_mir_ssa_opt_find_loops(cfg, n)
    if loops.length() == 0 then {
        return blocks
    }
    let mutable cur = stage1_mir_ssa_opt_copy_blocks(blocks)
    let mutable li = 0
    while li < loops.length() {
        let lp = loops[li]
        let h = lp.lp_header
        let in_loop = lp.lp_blocks
        let p_list = cfg.cfg_preds[h]
        let mutable outside_count = 0
        let mutable pidx = -1
        let mutable pi = 0
        while pi < p_list.length() {
            let p = p_list[pi]
            if not in_loop[p] then {
                outside_count += 1
                pidx = p
            }
            pi += 1
        }
        if outside_count == 1 and pidx >= 0 and not in_loop[pidx] and cfg.cfg_dom[h][pidx] then {
            // Rebuild the definition-block map for the current block contents.
            let mutable def_block = stage1_mir_ssa_opt_int_list(nvals, -1)
            let mutable bi = 0
            while bi < n {
                let blk = cur[bi]
                let mutable q = 0
                while q < blk.sb_phis.length() {
                    let d = blk.sb_phis[q].sp_dst
                    if d >= 0 and d < nvals then {
                        def_block[d] = bi
                    }
                    q += 1
                }
                let mutable ii = 0
                while ii < blk.sb_instrs.length() {
                    when stage1_mir_ssa_opt_instr_def(blk.sb_instrs[ii]) is {
                        Option.some(value: d) => {
                            if d >= 0 and d < nvals then {
                                def_block[d] = bi
                            }
                        }
                        Option.none => { }
                    }
                    ii += 1
                }
                bi += 1
            }
            // Values without a phi/instruction definition are parameters,
            // defined at function entry (block 0).
            let mutable vi = 0
            while vi < nvals {
                if def_block[vi] < 0 then {
                    def_block[vi] = 0
                }
                vi += 1
            }
            let const_st = stage1_mir_ssa_opt_build_const_state(cur, nvals, kinds)
            let mutable order: [integer] = []
            let mutable oi = 0
            while oi < n {
                if in_loop[oi] then {
                    order.push(oi)
                }
                oi += 1
            }
            let mutable oa = 1
            while oa < order.length() {
                let key = order[oa]
                let mutable ob = oa - 1
                while ob >= 0 and (cfg.cfg_depth[order[ob]] > cfg.cfg_depth[key] or (cfg.cfg_depth[order[ob]] == cfg.cfg_depth[key] and order[ob] > key)) {
                    order[ob + 1] = order[ob]
                    ob -= 1
                }
                order[ob + 1] = key
                oa += 1
            }
            let mutable next_blocks = stage1_mir_ssa_opt_copy_blocks(cur)
            let mutable hoisted: [Stage1MirSsaInstr] = []
            let mutable hoist_count = 0
            let mutable oi2 = 0
            while oi2 < order.length() {
                let lbi = order[oi2]
                let blk = cur[lbi]
                let mutable kept: [Stage1MirSsaInstr] = []
                let mutable ii = 0
                while ii < blk.sb_instrs.length() {
                    let instr = blk.sb_instrs[ii]
                    let mutable can_hoist = stage1_mir_ssa_opt_can_remove_when_dead(instr, kinds, const_st)
                    when instr is {
                        Stage1MirSsaInstr.si_copy(dst: _d, src: _s) => { can_hoist = false }
                        Stage1MirSsaInstr.si_call(dst: _dst, callee: _c, args: _a) => { can_hoist = false }
                        _ => { }
                    }
                    if can_hoist then {
                        let uses = stage1_mir_ssa_opt_instr_uses(instr)
                        let mutable ui = 0
                        while ui < uses.length() {
                            let u = uses[ui]
                            if u < 0 or u >= nvals then {
                                can_hoist = false
                            } else {
                                let db = def_block[u]
                                if db < 0 or in_loop[db] or not cfg.cfg_dom[h][db] then {
                                    can_hoist = false
                                }
                            }
                            ui += 1
                        }
                    }
                    if can_hoist then {
                        hoisted.push(instr)
                        hoist_count += 1
                        when stage1_mir_ssa_opt_instr_def(instr) is {
                            Option.some(value: d) => {
                                if d >= 0 and d < nvals then {
                                    def_block[d] = pidx
                                }
                            }
                            Option.none => { }
                        }
                    } else {
                        kept.push(instr)
                    }
                    ii += 1
                }
                if kept.length() != blk.sb_instrs.length() then {
                    next_blocks[lbi] = Stage1MirSsaBlock(
                        sb_label: blk.sb_label,
                        sb_phis: blk.sb_phis,
                        sb_instrs: kept,
                        sb_term: blk.sb_term)
                }
                oi2 += 1
            }
            if hoisted.length() > 0 then {
                let pb = next_blocks[pidx]
                let mutable p_instrs: [Stage1MirSsaInstr] = []
                let mutable pii = 0
                while pii < pb.sb_instrs.length() {
                    p_instrs.push(pb.sb_instrs[pii])
                    pii += 1
                }
                let mutable hii = 0
                while hii < hoisted.length() {
                    p_instrs.push(hoisted[hii])
                    hii += 1
                }
                next_blocks[pidx] = Stage1MirSsaBlock(
                    sb_label: pb.sb_label,
                    sb_phis: pb.sb_phis,
                    sb_instrs: p_instrs,
                    sb_term: pb.sb_term)
                cur = next_blocks
                stats.so_licm_hoisted += hoist_count
            }
        }
        li += 1
    }
    return cur
}

// ---------------------------------------------------------------- dead code elimination

function stage1_mir_ssa_opt_mark_used_value(mutable used: [boolean], mutable queue: [integer], nvals: integer, v: integer) {
    if v >= 0 and v < nvals and not used[v] then {
        used[v] = true
        queue.push(v)
    }
}

function stage1_mir_ssa_opt_can_remove_when_dead(instr: Stage1MirSsaInstr, kinds: [Stage1MirKind], st: Stage1MirSsaOptState) -> boolean {
    when instr is {
        Stage1MirSsaInstr.si_const_int(dst: _d, value: _v) => {
            return true
        }
        Stage1MirSsaInstr.si_const_bool(dst: _d, value: _v) => {
            return true
        }
        Stage1MirSsaInstr.si_const_float_bits(dst: _d, bits: _b) => {
            return true
        }
        Stage1MirSsaInstr.si_copy(dst: _d, src: _s) => {
            return true
        }
        Stage1MirSsaInstr.si_call(dst: _dst, callee: _c, args: _a) => {
            // Calls may trap or have effects: never remove, used or not.
            return false
        }
        Stage1MirSsaInstr.si_convert(dst: _d, src: s, op: op) => {
            when op is {
                Stage1MirConvertOp.mc_int_to_float => {
                    // int->float is total and pure.
                    return true
                }
                Stage1MirConvertOp.mc_float_to_int => {
                    // Out-of-range/NaN float->int traps at runtime; only a
                    // constant source proven in range (never trapping) may be
                    // removed when dead.  Trapping/unknown sources stay.
                    let rs = stage1_mir_ssa_opt_resolve(st, s)
                    if rs >= 0 and rs < st.so_nvals and st.so_ckind[rs] == 3 then {
                        when stage1_mir_ssa_opt_float_to_int_value(st.so_cint[rs]) is {
                            Option.some(value: _) => { return true }
                            Option.none => { }
                        }
                    }
                    return false
                }
            }
            return false
        }
        Stage1MirSsaInstr.si_unary(dst: _d, op: op, src: s) => {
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
                    // Float negation is non-trapping; int negation can trap
                    // on INT64_MIN and is kept when dead.
                    return kc == 3
                }
            }
            return false
        }
        Stage1MirSsaInstr.si_binary(dst: _d, op: op, left: l, right: r) => {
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
                    Stage1MirBinaryOp.mb_div => {
                        let rr = stage1_mir_ssa_opt_resolve(st, r)
                        if rr >= 0 and rr < st.so_nvals and st.so_ckind[rr] == 1 then {
                            let c = st.so_cint[rr]
                            return c != 0 and c != -1
                        }
                        return false
                    }
                    Stage1MirBinaryOp.mb_rem => {
                        let rr = stage1_mir_ssa_opt_resolve(st, r)
                        if rr >= 0 and rr < st.so_nvals and st.so_ckind[rr] == 1 then {
                            let c = st.so_cint[rr]
                            return c != 0 and c != -1
                        }
                        return false
                    }
                    Stage1MirBinaryOp.mb_shl => {
                        let rr = stage1_mir_ssa_opt_resolve(st, r)
                        if rr >= 0 and rr < st.so_nvals and st.so_ckind[rr] == 1 then {
                            let c = st.so_cint[rr]
                            return c >= 0 and c < 64
                        }
                        return false
                    }
                    Stage1MirBinaryOp.mb_shr => {
                        let rr = stage1_mir_ssa_opt_resolve(st, r)
                        if rr >= 0 and rr < st.so_nvals and st.so_ckind[rr] == 1 then {
                            let c = st.so_cint[rr]
                            return c >= 0 and c < 64
                        }
                        return false
                    }
                    _ => { return false }
                }
            }
            if lc == 3 and rc == 3 then {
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
            if lc == 4 and rc == 4 then {
                when op is {
                    Stage1MirBinaryOp.mb_eq => { return true }
                    Stage1MirBinaryOp.mb_ne => { return true }
                    Stage1MirBinaryOp.mb_lt => { return true }
                    Stage1MirBinaryOp.mb_le => { return true }
                    Stage1MirBinaryOp.mb_gt => { return true }
                    Stage1MirBinaryOp.mb_ge => { return true }
                    _ => { return false }
                }
            }
            return false
        }
    }
    return false
}

// Backward-liveness DCE: roots are terminator uses and uses of instructions
// that cannot be removed when dead (calls, potentially trapping ops).  When a
// value is marked live, its definition is inspected: a live phi marks all its
// incoming values live, a live instruction marks all its operands live.
// Phis are therefore dead unless reachable from a live root, which removes
// mutually-referencing dead phi cycles that a forward operand scan would keep.
function stage1_mir_ssa_opt_dce(blocks: [Stage1MirSsaBlock], nvals: integer, kinds: [Stage1MirKind], mutable stats: Stage1MirSsaOptStats) -> [Stage1MirSsaBlock] {
    let st = stage1_mir_ssa_opt_build_const_state(blocks, nvals, kinds)
    let mutable def_kind = stage1_mir_ssa_opt_int_list(nvals, 0)
    let mutable def_block = stage1_mir_ssa_opt_int_list(nvals, -1)
    let mutable def_slot = stage1_mir_ssa_opt_int_list(nvals, -1)
    let mutable bi = 0
    while bi < blocks.length() {
        let blk = blocks[bi]
        let mutable pi = 0
        while pi < blk.sb_phis.length() {
            let d = blk.sb_phis[pi].sp_dst
            if d >= 0 and d < nvals then {
                def_kind[d] = 1
                def_block[d] = bi
                def_slot[d] = pi
            }
            pi += 1
        }
        let mutable ii = 0
        while ii < blk.sb_instrs.length() {
            when stage1_mir_ssa_opt_instr_def(blk.sb_instrs[ii]) is {
                Option.some(value: d) => {
                    if d >= 0 and d < nvals then {
                        def_kind[d] = 2
                        def_block[d] = bi
                        def_slot[d] = ii
                    }
                }
                Option.none => { }
            }
            ii += 1
        }
        bi += 1
    }
    let mutable used = stage1_mir_ssa_opt_bool_list(nvals, false)
    let mutable queue: [integer] = []
    bi = 0
    while bi < blocks.length() {
        let blk = blocks[bi]
        when blk.sb_term is {
            Option.some(value: term) => {
                let uses = stage1_mir_ssa_opt_term_uses(term)
                let mutable ui = 0
                while ui < uses.length() {
                    stage1_mir_ssa_opt_mark_used_value(used, queue, nvals, uses[ui])
                    ui += 1
                }
            }
            Option.none => { }
        }
        let mutable ii = 0
        while ii < blk.sb_instrs.length() {
            let instr = blk.sb_instrs[ii]
            if not stage1_mir_ssa_opt_can_remove_when_dead(instr, kinds, st) then {
                let uses = stage1_mir_ssa_opt_instr_uses(instr)
                let mutable ui = 0
                while ui < uses.length() {
                    stage1_mir_ssa_opt_mark_used_value(used, queue, nvals, uses[ui])
                    ui += 1
                }
            }
            ii += 1
        }
        bi += 1
    }
    let mutable qi = 0
    while qi < queue.length() {
        let v = queue[qi]
        qi += 1
        let dk = def_kind[v]
        if dk == 1 then {
            let b = def_block[v]
            let idx = def_slot[v]
            let phi = blocks[b].sb_phis[idx]
            let mutable ai = 0
            while ai < phi.sp_incoming.length() {
                stage1_mir_ssa_opt_mark_used_value(used, queue, nvals, phi.sp_incoming[ai].spa_value)
                ai += 1
            }
        } else if dk == 2 then {
            let b = def_block[v]
            let idx = def_slot[v]
            let instr = blocks[b].sb_instrs[idx]
            let uses = stage1_mir_ssa_opt_instr_uses(instr)
            let mutable ui = 0
            while ui < uses.length() {
                stage1_mir_ssa_opt_mark_used_value(used, queue, nvals, uses[ui])
                ui += 1
            }
        }
    }
    let mutable changed = false
    let mutable out: [Stage1MirSsaBlock] = []
    bi = 0
    while bi < blocks.length() {
        let blk = blocks[bi]
        let mutable kept_phis: [Stage1MirSsaPhi] = []
        let mutable pi = 0
        while pi < blk.sb_phis.length() {
            let phi = blk.sb_phis[pi]
            let dst = phi.sp_dst
            if dst >= 0 and dst < nvals and not used[dst] then {
                stats.so_dead_phis += 1
                changed = true
            } else {
                kept_phis.push(phi)
            }
            pi += 1
        }
        let mutable kept_instrs: [Stage1MirSsaInstr] = []
        let mutable ii = 0
        while ii < blk.sb_instrs.length() {
            let instr = blk.sb_instrs[ii]
            let mutable remove = false
            when stage1_mir_ssa_opt_instr_def(instr) is {
                Option.some(value: d) => {
                    if d >= 0 and d < nvals and not used[d] then {
                        if stage1_mir_ssa_opt_can_remove_when_dead(instr, kinds, st) then {
                            remove = true
                        }
                    }
                }
                Option.none => { }
            }
            if remove then {
                stats.so_dead_instrs_removed += 1
                changed = true
            } else {
                kept_instrs.push(instr)
            }
            ii += 1
        }
        if kept_phis.length() != blk.sb_phis.length() or kept_instrs.length() != blk.sb_instrs.length() then {
            out.push(Stage1MirSsaBlock(
                sb_label: blk.sb_label,
                sb_phis: kept_phis,
                sb_instrs: kept_instrs,
                sb_term: blk.sb_term))
        } else {
            out.push(blk)
        }
        bi += 1
    }
    if not changed then {
        return blocks
    }
    return out
}

// ---------------------------------------------------------------- value compaction

function stage1_mir_ssa_opt_remap(map: [integer], v: integer, fname: string) -> integer {
    if v < 0 or v >= map.length() then {
        throw Stage1MirSsaError.ssa_construction_failed(func: fname, message: "internal: value v" + string(v) + " out of range during compaction")
    }
    let nv = map[v]
    if nv < 0 then {
        throw Stage1MirSsaError.ssa_construction_failed(func: fname, message: "internal: value v" + string(v) + " has no definition during compaction")
    }
    return nv
}

function stage1_mir_ssa_opt_remap_option(map: [integer], opt: Option<integer>, fname: string) -> Option<integer> {
    when opt is {
        Option.some(value: v) => {
            return Option.some(value: stage1_mir_ssa_opt_remap(map, v, fname))
        }
        Option.none => {
            return Option.none
        }
    }
    return Option.none
}

function stage1_mir_ssa_opt_compact_instr(instr: Stage1MirSsaInstr, map: [integer], fname: string) -> Stage1MirSsaInstr {
    when instr is {
        Stage1MirSsaInstr.si_const_int(dst: d, value: v) => {
            return Stage1MirSsaInstr.si_const_int(dst: stage1_mir_ssa_opt_remap(map, d, fname), value: v)
        }
        Stage1MirSsaInstr.si_const_bool(dst: d, value: v) => {
            return Stage1MirSsaInstr.si_const_bool(dst: stage1_mir_ssa_opt_remap(map, d, fname), value: v)
        }
        Stage1MirSsaInstr.si_const_float_bits(dst: d, bits: b) => {
            return Stage1MirSsaInstr.si_const_float_bits(dst: stage1_mir_ssa_opt_remap(map, d, fname), bits: b)
        }
        Stage1MirSsaInstr.si_copy(dst: d, src: s) => {
            return Stage1MirSsaInstr.si_copy(
                dst: stage1_mir_ssa_opt_remap(map, d, fname),
                src: stage1_mir_ssa_opt_remap(map, s, fname))
        }
        Stage1MirSsaInstr.si_unary(dst: d, op: op, src: s) => {
            return Stage1MirSsaInstr.si_unary(
                dst: stage1_mir_ssa_opt_remap(map, d, fname),
                op: op,
                src: stage1_mir_ssa_opt_remap(map, s, fname))
        }
        Stage1MirSsaInstr.si_binary(dst: d, op: op, left: l, right: r) => {
            return Stage1MirSsaInstr.si_binary(
                dst: stage1_mir_ssa_opt_remap(map, d, fname),
                op: op,
                left: stage1_mir_ssa_opt_remap(map, l, fname),
                right: stage1_mir_ssa_opt_remap(map, r, fname))
        }
        Stage1MirSsaInstr.si_convert(dst: d, src: s, op: op) => {
            return Stage1MirSsaInstr.si_convert(
                dst: stage1_mir_ssa_opt_remap(map, d, fname),
                src: stage1_mir_ssa_opt_remap(map, s, fname),
                op: op)
        }
        Stage1MirSsaInstr.si_call(dst: dst, callee: callee, args: args) => {
            let mutable new_args: [integer] = []
            let mutable i = 0
            while i < args.length() {
                new_args.push(stage1_mir_ssa_opt_remap(map, args[i], fname))
                i += 1
            }
            return Stage1MirSsaInstr.si_call(
                dst: stage1_mir_ssa_opt_remap_option(map, dst, fname),
                callee: callee,
                args: new_args)
        }
    }
    return instr
}

function stage1_mir_ssa_opt_compact_term(term: Stage1MirSsaTerm, map: [integer], fname: string) -> Stage1MirSsaTerm {
    when term is {
        Stage1MirSsaTerm.st_jump(target: t) => {
            return Stage1MirSsaTerm.st_jump(target: t)
        }
        Stage1MirSsaTerm.st_jump_if_true(cond: c, target: t, fallthrough: f) => {
            return Stage1MirSsaTerm.st_jump_if_true(
                cond: stage1_mir_ssa_opt_remap(map, c, fname),
                target: t,
                fallthrough: f)
        }
        Stage1MirSsaTerm.st_jump_if_false(cond: c, target: t, fallthrough: f) => {
            return Stage1MirSsaTerm.st_jump_if_false(
                cond: stage1_mir_ssa_opt_remap(map, c, fname),
                target: t,
                fallthrough: f)
        }
        Stage1MirSsaTerm.st_return(value: value) => {
            return Stage1MirSsaTerm.st_return(value: stage1_mir_ssa_opt_remap_option(map, value, fname))
        }
        Stage1MirSsaTerm.st_trap(message: m) => {
            return Stage1MirSsaTerm.st_trap(message: m)
        }
    }
    return term
}

function stage1_mir_ssa_opt_compact(func: Stage1MirSsaFunc, values: [Stage1MirSsaValue], blocks: [Stage1MirSsaBlock], mutable stats: Stage1MirSsaOptStats) -> Stage1MirSsaFunc {
    let fname = func.sf_name
    let params = func.sf_params
    let nvals = values.length()

    let mutable old_kind: [Stage1MirKind] = []
    let mutable old_slot: [integer] = []
    let mutable i = 0
    while i < nvals {
        old_kind.push(Stage1MirKind.mk_unknown)
        old_slot.push(-1)
        i += 1
    }
    i = 0
    while i < values.length() {
        let v = values[i]
        if v.sv_id >= 0 and v.sv_id < nvals then {
            old_kind[v.sv_id] = v.sv_kind
            old_slot[v.sv_id] = v.sv_slot
        }
        i += 1
    }

    let mutable defined = stage1_mir_ssa_opt_bool_list(nvals, false)
    i = 0
    while i < params.length() {
        let pv = params[i].ssp_value
        if pv >= 0 and pv < nvals then {
            defined[pv] = true
        }
        i += 1
    }
    let mutable bi = 0
    while bi < blocks.length() {
        let blk = blocks[bi]
        let mutable pi = 0
        while pi < blk.sb_phis.length() {
            let d = blk.sb_phis[pi].sp_dst
            if d >= 0 and d < nvals then {
                defined[d] = true
            }
            pi += 1
        }
        let mutable ii = 0
        while ii < blk.sb_instrs.length() {
            when stage1_mir_ssa_opt_instr_def(blk.sb_instrs[ii]) is {
                Option.some(value: d) => {
                    if d >= 0 and d < nvals then {
                        defined[d] = true
                    }
                }
                Option.none => { }
            }
            ii += 1
        }
        bi += 1
    }

    let mutable map = stage1_mir_ssa_opt_int_list(nvals, -1)
    let mutable new_values: [Stage1MirSsaValue] = []
    let mutable new_count = 0
    i = 0
    while i < nvals {
        if defined[i] then {
            map[i] = new_count
            new_values.push(Stage1MirSsaValue(sv_id: new_count, sv_kind: old_kind[i], sv_slot: old_slot[i]))
            new_count += 1
        }
        i += 1
    }
    let removed = nvals - new_count
    if removed > 0 then {
        stats.so_values_removed += removed
    }

    let mutable new_params: [Stage1MirSsaParam] = []
    i = 0
    while i < params.length() {
        let p = params[i]
        new_params.push(Stage1MirSsaParam(
            ssp_value: stage1_mir_ssa_opt_remap(map, p.ssp_value, fname),
            ssp_name: p.ssp_name))
        i += 1
    }

    let mutable new_blocks: [Stage1MirSsaBlock] = []
    bi = 0
    while bi < blocks.length() {
        let blk = blocks[bi]
        let mutable new_phis: [Stage1MirSsaPhi] = []
        let mutable pi = 0
        while pi < blk.sb_phis.length() {
            let phi = blk.sb_phis[pi]
            let mutable incoming: [Stage1MirSsaPhiArg] = []
            let mutable ai = 0
            while ai < phi.sp_incoming.length() {
                let arg = phi.sp_incoming[ai]
                incoming.push(Stage1MirSsaPhiArg(
                    spa_pred: arg.spa_pred,
                    spa_value: stage1_mir_ssa_opt_remap(map, arg.spa_value, fname)))
                ai += 1
            }
            new_phis.push(Stage1MirSsaPhi(
                sp_dst: stage1_mir_ssa_opt_remap(map, phi.sp_dst, fname),
                sp_incoming: incoming))
            pi += 1
        }
        let mutable new_instrs: [Stage1MirSsaInstr] = []
        let mutable ii = 0
        while ii < blk.sb_instrs.length() {
            new_instrs.push(stage1_mir_ssa_opt_compact_instr(blk.sb_instrs[ii], map, fname))
            ii += 1
        }
        let mutable new_term: Option<Stage1MirSsaTerm> = Option.none
        when blk.sb_term is {
            Option.some(value: term) => {
                new_term = Option.some(value: stage1_mir_ssa_opt_compact_term(term, map, fname))
            }
            Option.none => { }
        }
        new_blocks.push(Stage1MirSsaBlock(
            sb_label: blk.sb_label,
            sb_phis: new_phis,
            sb_instrs: new_instrs,
            sb_term: new_term))
        bi += 1
    }
    return Stage1MirSsaFunc(
        sf_name: func.sf_name,
        sf_params: new_params,
        sf_values: new_values,
        sf_blocks: new_blocks,
        sf_ret_kind: func.sf_ret_kind)
}

// ---------------------------------------------------------------- round / fixed point

function stage1_mir_ssa_opt_function_round(func: Stage1MirSsaFunc, mutable stats: Stage1MirSsaOptStats) -> Stage1MirSsaFunc {
    // Copy the value table so strength-reduction expansion can append fresh
    // SSA values (sv_slot = -1); compaction renumbers everything densely.
    let mutable values: [Stage1MirSsaValue] = []
    let mutable vi = 0
    while vi < func.sf_values.length() {
        values.push(func.sf_values[vi])
        vi += 1
    }
    let mutable kinds = stage1_mir_ssa_opt_kinds_of(values, values.length())
    let mutable nvals = values.length()
    let mutable blocks = stage1_mir_ssa_opt_copy_blocks(func.sf_blocks)

    // 1. Constant folding + algebraic simplification + strength reduction
    //    (with copy aliases resolved so copies of constants fold immediately).
    let mutable st = stage1_mir_ssa_opt_build_const_state(blocks, nvals, kinds)
    let mutable simplified: [Stage1MirSsaBlock] = []
    let mutable bi = 0
    while bi < blocks.length() {
        let blk = blocks[bi]
        let mutable new_instrs: [Stage1MirSsaInstr] = []
        let mutable ii = 0
        while ii < blk.sb_instrs.length() {
            let r = stage1_mir_ssa_opt_simplify_instr(st, values, kinds, blk.sb_instrs[ii])
            let mutable oi = 0
            while oi < r.sir_instrs.length() {
                stage1_mir_ssa_opt_record_const(st, r.sir_instrs[oi])
                new_instrs.push(r.sir_instrs[oi])
                oi += 1
            }
            if r.sir_kind == 1 then {
                stats.so_folded_constants += 1
            } else if r.sir_kind == 2 then {
                stats.so_algebraic_rewrites += 1
            } else if r.sir_kind == 3 then {
                stats.so_strength_reductions += 1
            }
            ii += 1
        }
        simplified.push(Stage1MirSsaBlock(
            sb_label: blk.sb_label,
            sb_phis: blk.sb_phis,
            sb_instrs: new_instrs,
            sb_term: blk.sb_term))
        bi += 1
    }
    blocks = simplified
    nvals = values.length()

    // 2. Copy propagation.
    blocks = stage1_mir_ssa_opt_copy_propagate(blocks, nvals, stats)

    // 3. Global common subexpression elimination (pure non-trapping ops).
    blocks = stage1_mir_ssa_opt_cse(blocks, nvals, kinds, stats)

    // 4. Phi simplification (trivial, duplicate, constant-equal).
    blocks = stage1_mir_ssa_opt_phi_simplify(blocks, nvals, kinds, stats)

    // 5. Constant branch simplification.
    blocks = stage1_mir_ssa_opt_branch_simplify(blocks, nvals, kinds, stats)

    // 6. Unreachable block removal.
    blocks = stage1_mir_ssa_opt_remove_unreachable(blocks, stats)

    // 7. Jump threading via empty trampoline elimination.
    blocks = stage1_mir_ssa_opt_eliminate_trampolines(blocks, stats)

    // 8. Loop-invariant code motion (pure non-trapping ops).
    blocks = stage1_mir_ssa_opt_licm(blocks, nvals, kinds, stats)

    // 9. Dead code elimination (backward liveness, incl. dead phi cycles).
    blocks = stage1_mir_ssa_opt_dce(blocks, nvals, kinds, stats)

    // 10. Value compaction / renumbering.
    return stage1_mir_ssa_opt_compact(func, values, blocks, stats)
}

function stage1_mir_ssa_opt_round_limit(func: Stage1MirSsaFunc) -> integer {
    let mutable count = func.sf_values.length() * 2 + func.sf_blocks.length() * 4 + 64
    let mutable bi = 0
    while bi < func.sf_blocks.length() {
        count += func.sf_blocks[bi].sb_instrs.length() * 4
        count += func.sf_blocks[bi].sb_phis.length() * 2
        bi += 1
    }
    return count
}

function stage1_mir_ssa_opt_run_function(func: Stage1MirSsaFunc, mutable stats: Stage1MirSsaOptStats) -> Stage1MirSsaFunc {
    let max_rounds = stage1_mir_ssa_opt_round_limit(func)
    let mutable cur = func
    let mutable rounds = 0
    let mutable done = false
    while not done and rounds < max_rounds {
        let before = stage1_mir_ssa.dump_function(cur)
        let mutable round_stats = stage1_mir_ssa_opt_zero_stats()
        let next = stage1_mir_ssa_opt_function_round(cur, round_stats)
        rounds += 1
        let after = stage1_mir_ssa.dump_function(next)
        if after == before then {
            done = true
        } else {
            stage1_mir_ssa_opt_stats_add(stats, round_stats)
            cur = next
        }
    }
    return cur
}

// ---------------------------------------------------------------- small-function inlining (wave 8)

function stage1_mir_ssa_opt_inline_max_instrs() -> integer {
    return 3
}

function stage1_mir_ssa_opt_inline_max_call_sites() -> integer {
    return 2
}

function stage1_mir_ssa_opt_total_call_sites(prog: Stage1MirSsaProgram) -> integer {
    let mutable count = 0
    let mutable fi = 0
    while fi < prog.ssa_functions.length() {
        let f = prog.ssa_functions[fi]
        let mutable bi = 0
        while bi < f.sf_blocks.length() {
            let blk = f.sf_blocks[bi]
            let mutable ii = 0
            while ii < blk.sb_instrs.length() {
                when blk.sb_instrs[ii] is {
                    Stage1MirSsaInstr.si_call(dst: _d, callee: _c, args: _a) => {
                        count += 1
                    }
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

function stage1_mir_ssa_opt_call_site_counts(prog: Stage1MirSsaProgram) -> {string: integer} {
    let mutable counts: {string: integer} = {}
    let mutable fi = 0
    while fi < prog.ssa_functions.length() {
        let f = prog.ssa_functions[fi]
        let mutable bi = 0
        while bi < f.sf_blocks.length() {
            let blk = f.sf_blocks[bi]
            let mutable ii = 0
            while ii < blk.sb_instrs.length() {
                when blk.sb_instrs[ii] is {
                    Stage1MirSsaInstr.si_call(dst: _d, callee: c, args: _a) => {
                        let mutable n = 0
                        when maps.get(counts, c) is {
                            Option.some(value: existing) => {
                                n = existing
                            }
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

function stage1_mir_ssa_opt_add_call_counts_func(func: Stage1MirSsaFunc, mutable counts: {string: integer}) {
    let mutable bi = 0
    while bi < func.sf_blocks.length() {
        let blk = func.sf_blocks[bi]
        let mutable ii = 0
        while ii < blk.sb_instrs.length() {
            when blk.sb_instrs[ii] is {
                Stage1MirSsaInstr.si_call(dst: _d, callee: c, args: _a) => {
                    let mutable n = 0
                    when maps.get(counts, c) is {
                        Option.some(value: existing) => {
                            n = existing
                        }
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
    return
}

function stage1_mir_ssa_opt_call_count(counts: {string: integer}, name: string) -> integer {
    when maps.get(counts, name) is {
        Option.some(value: n) => {
            return n
        }
        Option.none => { }
    }
    return 0
}

// Linear callee shape: either one block, or the canonical from_mir two-block
// shape (empty synthetic preheader block 0 jumping to the body block 1).
// Returns the body block index, or -1 when the callee is not linear.
function stage1_mir_ssa_opt_callee_body_index(callee: Stage1MirSsaFunc) -> integer {
    if callee.sf_blocks.length() == 1 then {
        return 0
    }
    if callee.sf_blocks.length() != 2 then {
        return -1
    }
    let pre = callee.sf_blocks[0]
    if pre.sb_phis.length() != 0 or pre.sb_instrs.length() != 0 then {
        return -1
    }
    let body = callee.sf_blocks[1]
    let mutable jumps_to_body = false
    when pre.sb_term is {
        Option.some(value: term) => {
            when term is {
                Stage1MirSsaTerm.st_jump(target: t) => {
                    if t == body.sb_label then {
                        jumps_to_body = true
                    }
                }
                _ => { }
            }
        }
        Option.none => { }
    }
    if not jumps_to_body then {
        return -1
    }
    return 1
}

// Eligibility: linear callee (single block or empty preheader + body) ending
// in a value return, at most 3 instructions that are all pure and provably
// non-trapping (DCE predicate, so no traps and no calls/recursion), and at
// most 2 call sites in the program.
function stage1_mir_ssa_opt_callee_eligible(callee: Stage1MirSsaFunc, call_sites: integer) -> boolean {
    if call_sites < 1 or call_sites > stage1_mir_ssa_opt_inline_max_call_sites() then {
        return false
    }
    let body_idx = stage1_mir_ssa_opt_callee_body_index(callee)
    if body_idx < 0 then {
        return false
    }
    if stage1_mir.kind_is_unit(callee.sf_ret_kind) or not stage1_mir.kind_is_value(callee.sf_ret_kind) then {
        return false
    }
    let blk = callee.sf_blocks[body_idx]
    if blk.sb_phis.length() != 0 then {
        return false
    }
    if blk.sb_instrs.length() > stage1_mir_ssa_opt_inline_max_instrs() then {
        return false
    }
    let mutable ret_ok = false
    when blk.sb_term is {
        Option.some(value: term) => {
            when term is {
                Stage1MirSsaTerm.st_return(value: rv) => {
                    when rv is {
                        Option.some(value: _v) => {
                            ret_ok = true
                        }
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
    let nvals = callee.sf_values.length()
    let kinds = stage1_mir_ssa_opt_kinds_of(callee.sf_values, nvals)
    let st = stage1_mir_ssa_opt_build_const_state(callee.sf_blocks, nvals, kinds)
    let mutable ii = 0
    while ii < blk.sb_instrs.length() {
        let instr = blk.sb_instrs[ii]
        let mutable is_call = false
        when instr is {
            Stage1MirSsaInstr.si_call(dst: _d, callee: _c, args: _a) => {
                is_call = true
            }
            _ => { }
        }
        if is_call then {
            return false
        }
        if not stage1_mir_ssa_opt_can_remove_when_dead(instr, kinds, st) then {
            return false
        }
        ii += 1
    }
    return true
}

function stage1_mir_ssa_opt_map_val(vmap: [integer], nvals: integer, v: integer) -> integer {
    if v < 0 or v >= nvals then {
        return -1
    }
    return vmap[v]
}

function stage1_mir_ssa_opt_map_instr_uses(instr: Stage1MirSsaInstr, vmap: [integer], nvals: integer) -> Stage1MirSsaInstr {
    when instr is {
        Stage1MirSsaInstr.si_const_int(dst: _d, value: _v) => {
            return instr
        }
        Stage1MirSsaInstr.si_const_bool(dst: _d, value: _v) => {
            return instr
        }
        Stage1MirSsaInstr.si_const_float_bits(dst: _d, bits: _b) => {
            return instr
        }
        Stage1MirSsaInstr.si_copy(dst: d, src: s) => {
            return Stage1MirSsaInstr.si_copy(dst: d, src: stage1_mir_ssa_opt_map_val(vmap, nvals, s))
        }
        Stage1MirSsaInstr.si_unary(dst: d, op: op, src: s) => {
            return Stage1MirSsaInstr.si_unary(dst: d, op: op, src: stage1_mir_ssa_opt_map_val(vmap, nvals, s))
        }
        Stage1MirSsaInstr.si_binary(dst: d, op: op, left: l, right: r) => {
            return Stage1MirSsaInstr.si_binary(
                dst: d,
                op: op,
                left: stage1_mir_ssa_opt_map_val(vmap, nvals, l),
                right: stage1_mir_ssa_opt_map_val(vmap, nvals, r))
        }
        Stage1MirSsaInstr.si_convert(dst: d, src: s, op: op) => {
            return Stage1MirSsaInstr.si_convert(
                dst: d,
                src: stage1_mir_ssa_opt_map_val(vmap, nvals, s),
                op: op)
        }
        Stage1MirSsaInstr.si_call(dst: dst, callee: callee, args: args) => {
            let mutable new_args: [integer] = []
            let mutable i = 0
            while i < args.length() {
                new_args.push(stage1_mir_ssa_opt_map_val(vmap, nvals, args[i]))
                i += 1
            }
            let mutable new_dst: Option<integer> = Option.none
            when dst is {
                Option.some(value: d) => {
                    new_dst = Option.some(value: stage1_mir_ssa_opt_map_val(vmap, nvals, d))
                }
                Option.none => { }
            }
            return Stage1MirSsaInstr.si_call(dst: new_dst, callee: callee, args: new_args)
        }
    }
    return instr
}

function stage1_mir_ssa_opt_set_instr_dst(instr: Stage1MirSsaInstr, fresh: integer) -> Stage1MirSsaInstr {
    when instr is {
        Stage1MirSsaInstr.si_const_int(dst: _d, value: v) => {
            return Stage1MirSsaInstr.si_const_int(dst: fresh, value: v)
        }
        Stage1MirSsaInstr.si_const_bool(dst: _d, value: v) => {
            return Stage1MirSsaInstr.si_const_bool(dst: fresh, value: v)
        }
        Stage1MirSsaInstr.si_const_float_bits(dst: _d, bits: b) => {
            return Stage1MirSsaInstr.si_const_float_bits(dst: fresh, bits: b)
        }
        Stage1MirSsaInstr.si_copy(dst: _d, src: s) => {
            return Stage1MirSsaInstr.si_copy(dst: fresh, src: s)
        }
        Stage1MirSsaInstr.si_unary(dst: _d, op: op, src: s) => {
            return Stage1MirSsaInstr.si_unary(dst: fresh, op: op, src: s)
        }
        Stage1MirSsaInstr.si_binary(dst: _d, op: op, left: l, right: r) => {
            return Stage1MirSsaInstr.si_binary(dst: fresh, op: op, left: l, right: r)
        }
        Stage1MirSsaInstr.si_convert(dst: _d, src: s, op: op) => {
            return Stage1MirSsaInstr.si_convert(dst: fresh, src: s, op: op)
        }
        Stage1MirSsaInstr.si_call(dst: _dst, callee: callee, args: args) => {
            return Stage1MirSsaInstr.si_call(dst: Option.some(value: fresh), callee: callee, args: args)
        }
    }
    return instr
}

// Clone an eligible callee's instructions with fresh caller value ids starting
// at `base` (caller values length).  Returns None if any operand cannot be
// mapped (defensive; verified callees always map).
function stage1_mir_ssa_opt_clone_callee(callee: Stage1MirSsaFunc, args: [integer], base: integer) -> Option<Stage1MirSsaOptInlineClone> {
    let callee_nvals = callee.sf_values.length()
    let body_idx = stage1_mir_ssa_opt_callee_body_index(callee)
    if body_idx < 0 then {
        return Option.none
    }
    if args.length() != callee.sf_params.length() then {
        return Option.none
    }
    let kinds = stage1_mir_ssa_opt_kinds_of(callee.sf_values, callee_nvals)
    let mutable vmap = stage1_mir_ssa_opt_int_list(callee_nvals, -1)
    let mutable pi = 0
    while pi < callee.sf_params.length() {
        let pv = callee.sf_params[pi].ssp_value
        if pv < 0 or pv >= callee_nvals then {
            return Option.none
        }
        vmap[pv] = args[pi]
        pi += 1
    }
    let blk = callee.sf_blocks[body_idx]
    let mutable cloned: [Stage1MirSsaInstr] = []
    let mutable new_vals: [Stage1MirSsaValue] = []
    let mutable next = base
    let mutable ok = true
    let mutable ii = 0
    while ii < blk.sb_instrs.length() and ok {
        let cinstr = blk.sb_instrs[ii]
        let mapped = stage1_mir_ssa_opt_map_instr_uses(cinstr, vmap, callee_nvals)
        let uses = stage1_mir_ssa_opt_instr_uses(mapped)
        let mutable ui = 0
        while ui < uses.length() {
            if uses[ui] < 0 then {
                ok = false
            }
            ui += 1
        }
        if ok then {
            when stage1_mir_ssa_opt_instr_def(cinstr) is {
                Option.some(value: d) => {
                    if d < 0 or d >= callee_nvals then {
                        ok = false
                    } else {
                        let fresh = next
                        next += 1
                        vmap[d] = fresh
                        new_vals.push(Stage1MirSsaValue(sv_id: fresh, sv_kind: kinds[d], sv_slot: -1))
                        cloned.push(stage1_mir_ssa_opt_set_instr_dst(mapped, fresh))
                    }
                }
                Option.none => {
                    cloned.push(mapped)
                }
            }
        }
        ii += 1
    }
    if not ok then {
        return Option.none
    }
    let mutable ret_val = -1
    when blk.sb_term is {
        Option.some(value: term) => {
            when term is {
                Stage1MirSsaTerm.st_return(value: rv) => {
                    when rv is {
                        Option.some(value: v) => {
                            ret_val = stage1_mir_ssa_opt_map_val(vmap, callee_nvals, v)
                        }
                        Option.none => { }
                    }
                }
                _ => { }
            }
        }
        Option.none => { }
    }
    if ret_val < 0 then {
        return Option.none
    }
    return Option.some(value: Stage1MirSsaOptInlineClone(ic_instrs: cloned, ic_values: new_vals, ic_ret: ret_val))
}

function stage1_mir_ssa_opt_inline_func(func: Stage1MirSsaFunc, callees: [Stage1MirSsaFunc], counts: {string: integer}) -> Stage1MirSsaOptInlineFunc {
    let mutable values: [Stage1MirSsaValue] = []
    let mutable vi = 0
    while vi < func.sf_values.length() {
        values.push(func.sf_values[vi])
        vi += 1
    }
    let mutable inlined = 0
    let mutable new_blocks: [Stage1MirSsaBlock] = []
    let mutable bi = 0
    while bi < func.sf_blocks.length() {
        let blk = func.sf_blocks[bi]
        let mutable new_instrs: [Stage1MirSsaInstr] = []
        let mutable ii = 0
        while ii < blk.sb_instrs.length() {
            let instr = blk.sb_instrs[ii]
            let mutable handled = false
            when instr is {
                Stage1MirSsaInstr.si_call(dst: dst, callee: callee_name, args: args) => {
                    let mutable dst_ok = false
                    when dst is {
                        Option.some(value: _d) => {
                            dst_ok = true
                        }
                        Option.none => { }
                    }
                    if dst_ok then {
                        let mutable callee_opt: Option<Stage1MirSsaFunc> = Option.none
                        let mutable ci = 0
                        while ci < callees.length() {
                            if callees[ci].sf_name == callee_name then {
                                callee_opt = Option.some(value: callees[ci])
                            }
                            ci += 1
                        }
                        when callee_opt is {
                            Option.some(value: callee) => {
                                let cs = stage1_mir_ssa_opt_call_count(counts, callee_name)
                                if stage1_mir_ssa_opt_callee_eligible(callee, cs) then {
                                    let base = values.length()
                                    when stage1_mir_ssa_opt_clone_callee(callee, args, base) is {
                                        Option.some(value: clone) => {
                                            let mutable vi2 = 0
                                            while vi2 < clone.ic_values.length() {
                                                values.push(clone.ic_values[vi2])
                                                vi2 += 1
                                            }
                                            let mutable ci2 = 0
                                            while ci2 < clone.ic_instrs.length() {
                                                new_instrs.push(clone.ic_instrs[ci2])
                                                ci2 += 1
                                            }
                                            when dst is {
                                                Option.some(value: d) => {
                                                    new_instrs.push(Stage1MirSsaInstr.si_copy(dst: d, src: clone.ic_ret))
                                                }
                                                Option.none => { }
                                            }
                                            inlined += 1
                                            handled = true
                                        }
                                        Option.none => { }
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
        new_blocks.push(Stage1MirSsaBlock(
            sb_label: blk.sb_label,
            sb_phis: blk.sb_phis,
            sb_instrs: new_instrs,
            sb_term: blk.sb_term))
        bi += 1
    }
    let out = Stage1MirSsaFunc(
        sf_name: func.sf_name,
        sf_params: func.sf_params,
        sf_values: values,
        sf_blocks: new_blocks,
        sf_ret_kind: func.sf_ret_kind)
    return Stage1MirSsaOptInlineFunc(ifn_func: out, ifn_inlined: inlined)
}

function stage1_mir_ssa_opt_inline_program_once(prog: Stage1MirSsaProgram) -> Stage1MirSsaOptInlinePass {
    let counts = stage1_mir_ssa_opt_call_site_counts(prog)
    let mutable new_funcs: [Stage1MirSsaFunc] = []
    let mutable func_inlined: [integer] = []
    let mutable total = 0
    let mutable fi = 0
    while fi < prog.ssa_functions.length() {
        let r = stage1_mir_ssa_opt_inline_func(prog.ssa_functions[fi], prog.ssa_functions, counts)
        new_funcs.push(r.ifn_func)
        func_inlined.push(r.ifn_inlined)
        total += r.ifn_inlined
        fi += 1
    }
    return Stage1MirSsaOptInlinePass(
        ip_program: Stage1MirSsaProgram(ssa_functions: new_funcs, ssa_main: prog.ssa_main),
        ip_inlined: total,
        ip_func_inlined: func_inlined)
}

// Program-level fixed point: [one inlining pass; optimize every function]
// until neither inlining nor per-function optimization changes the program.
// Each inlining pass strictly decreases the number of calls (inlined calls are
// replaced by call-free pure instructions), so the loop is bounded by the
// original call-site count and idempotent.  Running inlining before the
// per-function rounds lets originally tiny callees be inlined even if
// optimization (e.g. strength reduction) would later expand them, while the
// repeated rounds also inline callees that only become small enough after
// optimization or after their own calls were inlined.
function stage1_mir_ssa_opt_optimize_program_result(prog: Stage1MirSsaProgram) -> Stage1MirSsaOptProgramResult {
    let nfuncs = prog.ssa_functions.length()
    let mutable func_stats: [Stage1MirSsaOptStats] = []
    let mutable zi = 0
    while zi < nfuncs {
        func_stats.push(stage1_mir_ssa_opt_zero_stats())
        zi += 1
    }
    let mutable total = stage1_mir_ssa_opt_zero_stats()
    let max_iters = stage1_mir_ssa_opt_total_call_sites(prog) * 2 + 6
    let mutable cur = prog
    let mutable it = 0
    let mutable done = false
    let mutable opt_fixed = false
    while not done and it < max_iters {
        it += 1
        let pass = stage1_mir_ssa_opt_inline_program_once(cur)
        let mutable next = cur
        if pass.ip_inlined > 0 then {
            total.so_calls_inlined += pass.ip_inlined
            let mutable pi = 0
            while pi < pass.ip_func_inlined.length() and pi < nfuncs {
                if pass.ip_func_inlined[pi] > 0 then {
                    let mutable acc = func_stats[pi]
                    acc.so_calls_inlined += pass.ip_func_inlined[pi]
                    func_stats[pi] = acc
                }
                pi += 1
            }
            next = pass.ip_program
            opt_fixed = false
        }
        if opt_fixed and pass.ip_inlined == 0 then {
            done = true
        } else {
            let mutable optimized_funcs: [Stage1MirSsaFunc] = []
            let mutable changed_opt = false
            let mutable fi = 0
            while fi < nfuncs {
                let mutable fs = stage1_mir_ssa_opt_zero_stats()
                let of = stage1_mir_ssa_opt_run_function(next.ssa_functions[fi], fs)
                if stage1_mir_ssa_opt_stats_nonzero(fs) then {
                    changed_opt = true
                }
                stage1_mir_ssa_opt_stats_add(total, fs)
                let mutable acc = func_stats[fi]
                stage1_mir_ssa_opt_stats_add(acc, fs)
                func_stats[fi] = acc
                optimized_funcs.push(of)
                fi += 1
            }
            let optimized = Stage1MirSsaProgram(ssa_functions: optimized_funcs, ssa_main: next.ssa_main)
            cur = optimized
            opt_fixed = true
            // A no-op optimization with no inlining this iteration is a fixed
            // point; if optimization changed something (e.g. a callee became
            // small enough to inline), the next iteration probes inlining.
            if not changed_opt and pass.ip_inlined == 0 then {
                done = true
            }
        }
    }
    return Stage1MirSsaOptProgramResult(sopr_program: cur, sopr_stats: total, sopr_func_stats: func_stats)
}

// ---------------------------------------------------------------- public API

function stage1_mir_ssa_opt_optimize_function_with_stats(prog: Stage1MirSsaProgram, func: Stage1MirSsaFunc) -> Result<Stage1MirSsaOptFuncResult, Stage1MirSsaError> {
    when stage1_mir_ssa.verify_function(prog, func) is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: _) => { }
    }
    try {
        // When `func` is an identical member of a valid program, return the
        // program-level optimized function so single-function and program
        // optimization stay in exact parity (including inlining).
        let mutable member_index = -1
        let mutable prog_ok = false
        when stage1_mir_ssa.verify_program(prog) is {
            Result.ok(value: _) => {
                prog_ok = true
            }
            Result.error(problem: _e) => { }
        }
        if prog_ok then {
            let func_dump = stage1_mir_ssa.dump_function(func)
            let mutable mi = 0
            while mi < prog.ssa_functions.length() {
                if member_index < 0 and prog.ssa_functions[mi].sf_name == func.sf_name then {
                    if stage1_mir_ssa.dump_function(prog.ssa_functions[mi]) == func_dump then {
                        member_index = mi
                    }
                }
                mi += 1
            }
        }
        if member_index >= 0 then {
            let pr = stage1_mir_ssa_opt_optimize_program_result(prog)
            let out_func = pr.sopr_program.ssa_functions[member_index]
            when stage1_mir_ssa.verify_function(pr.sopr_program, out_func) is {
                Result.error(problem: e) => {
                    return Result.error(problem: e)
                }
                Result.ok(value: _) => { }
            }
            let fstats = pr.sopr_func_stats[member_index]
            return Result.ok(value: Stage1MirSsaOptFuncResult(sfr_func: out_func, sfr_stats: fstats))
        }

        // Fallback for a modified or non-member function: optimize it alone,
        // inlining calls against `prog`'s callee bodies and call-site counts.
        let mutable stats = stage1_mir_ssa_opt_zero_stats()
        let mutable out = stage1_mir_ssa_opt_run_function(func, stats)
        let mutable counts = stage1_mir_ssa_opt_call_site_counts(prog)
        stage1_mir_ssa_opt_add_call_counts_func(func, counts)
        let max_iters = stage1_mir_ssa_opt_total_call_sites(prog) + 4
        let mutable it = 0
        let mutable done = false
        while not done and it < max_iters {
            it += 1
            let r = stage1_mir_ssa_opt_inline_func(out, prog.ssa_functions, counts)
            if r.ifn_inlined == 0 then {
                done = true
            } else {
                stats.so_calls_inlined += r.ifn_inlined
                out = stage1_mir_ssa_opt_run_function(r.ifn_func, stats)
            }
        }
        when stage1_mir_ssa.verify_function(prog, out) is {
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
            Result.ok(value: _) => { }
        }
        return Result.ok(value: Stage1MirSsaOptFuncResult(sfr_func: out, sfr_stats: stats))
    } catch e: Stage1MirSsaError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1MirSsaError.ssa_construction_failed(func: func.sf_name, message: "unreachable"))
}

function stage1_mir_ssa_opt_optimize_function(prog: Stage1MirSsaProgram, func: Stage1MirSsaFunc) -> Result<Stage1MirSsaFunc, Stage1MirSsaError> {
    when stage1_mir_ssa_opt_optimize_function_with_stats(prog, func) is {
        Result.ok(value: r) => {
            return Result.ok(value: r.sfr_func)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: Stage1MirSsaError.ssa_construction_failed(func: func.sf_name, message: "unreachable"))
}

function stage1_mir_ssa_opt_optimize_program_with_stats(prog: Stage1MirSsaProgram) -> Result<Stage1MirSsaOptResult, Stage1MirSsaError> {
    when stage1_mir_ssa.verify_program(prog) is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: _) => { }
    }
    try {
        let pr = stage1_mir_ssa_opt_optimize_program_result(prog)
        let out = pr.sopr_program
        when stage1_mir_ssa.verify_program(out) is {
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
            Result.ok(value: _) => { }
        }
        return Result.ok(value: Stage1MirSsaOptResult(sor_program: out, sor_stats: pr.sopr_stats))
    } catch e: Stage1MirSsaError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1MirSsaError.ssa_construction_failed(func: "", message: "unreachable"))
}

function stage1_mir_ssa_opt_optimize_program(prog: Stage1MirSsaProgram) -> Result<Stage1MirSsaProgram, Stage1MirSsaError> {
    when stage1_mir_ssa_opt_optimize_program_with_stats(prog) is {
        Result.ok(value: r) => {
            return Result.ok(value: r.sor_program)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: Stage1MirSsaError.ssa_construction_failed(func: "", message: "unreachable"))
}
