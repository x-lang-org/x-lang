// X stage1 runtime-core pure-X stack-map / root-layout analysis
// (module stage1_xrt_stackmaps)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone, deterministic pure-X
// analysis pass for a future native GC.  Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is only
// exercised by `compiler/stage1/tests/xrt_stackmaps_smoke.x`.  It computes
// per-function frame layout, root/stack-map layouts, and validation errors
// from `Stage1XirFunc` / `Stage1XirProgram` records (or from the equivalent
// `Stage1XrtStackDesc` descriptor).  It does NOT scan stacks, walk frames,
// emit GC metadata tables, or wire into `stage1_native`; those remain future
// work.  No runtime intrinsic helpers are called.
//
// Frame ABI (matches `stage1_native.x`):
//   - Slot i is the 64-bit word at `[rbp - 8*(i+1)]`; slot 0 is at `[rbp-8]`,
//     slot 1 at `[rbp-16]`, and so on.  `slot_offset(slot)` returns the
//     rbp-relative byte offset `-8*(slot+1)`.
//   - The prologue subtracts `align16(xnslots * 8)` bytes, so a frame has
//     `sf_slot_count = xnslots`, `sf_slot_bytes = 8`, `sf_raw_bytes =
//     8*xnslots`, `sf_aligned_bytes = align16(sf_raw_bytes)`, and
//     `sf_alignment = 16`.  An empty frame (0 slots) has 0 raw/aligned bytes.
//   - This module describes only stack frame slots.  Register arguments,
//     saved registers, outgoing call argument areas, return addresses, and
//     global roots are out of scope.
//
// Root classification (deliberately conservative):
//   - `sk_unknown` slots are root-eligible.  The XIR lowerer assigns
//     `sk_unknown` to strings, records, choices, lists, maps, tuples,
//     closures, boxes, channels, iterators, and any value whose scalar kind
//     is not known, so these slots may hold a GC-managed reference.
//   - `sk_int`, `sk_float`, `sk_bool`, and `sk_char` slots are scalars and are
//     never roots.
//   - A slot whose index is beyond the end of `xslot_kinds` (short kind list)
//     is treated as `sk_unknown` (conservative).  A kind list longer than
//     `xnslots` is rejected as malformed.
//
// Root sets computed per function:
//   - `sm_entry_roots`: root-eligible parameter slots (`xparams`), deduplicated
//     and canonically ordered.  These are the slots holding incoming values
//     at function entry.
//   - `sm_all_roots`: every root-eligible slot in the frame, in canonical
//     order.  This is a sound conservative whole-frame superset usable when
//     exact per-site liveness is unavailable.
//   - `sm_safepoints[i].sp_roots`: root-eligible slots in the exact backward
//     liveness `live_in` set of the safepoint instruction.  `live_in` contains
//     the instruction's slot uses (call arguments, receivers, allocation
//     inputs, etc.) plus slots live across the instruction, minus slots the
//     instruction overwrites (a call/allocation destination whose old value
//     is dead is not scanned; the new value is scanned at the next safepoint
//     if it is still live).  Liveness is solved exactly over the explicit XIR
//     control-flow graph (labels, jumps, conditional jumps, throw tests,
//     returns) by a backward bitset dataflow fixed point; `i_return`,
//     `i_throw`, `i_rethrow`, and `i_fail` have no successors, `i_jump` has
//     only its target, and conditional jumps have fallthrough plus target.
//     Instruction uses/defs mirror `stage1_codegen_uses_defs` (and treat an
//     inline-asm output operand whose first character is `+` as also a use;
//     inline-asm outputs are conservative definitions and uses otherwise).
//
// Safepoint policy (fixed, documented, conservative):
//   - `sp_call`: `i_call` (op "call"), `i_call_closure` ("call_closure"),
//     `i_method_call` ("method_call"), `i_builtin` ("builtin"),
//     `i_channel_send` ("channel_send"), `i_channel_receive`
//     ("channel_receive"), `i_iter_step` ("iter_step").
//   - `sp_alloc`: `i_const_string` ("const_string"), `i_to_string_value`
//     ("to_string_value"), `i_concat_string` ("concat_string"),
//     `i_make_range` ("make_range"), `i_make_list` ("make_list"),
//     `i_make_map` ("make_map"), `i_make_tuple` ("make_tuple"),
//     `i_slice_get` ("slice_get"), `i_record_new` ("record_new"),
//     `i_choice_new` ("choice_new"), `i_make_closure` ("make_closure"),
//     `i_box_new` ("box_new"), `i_channel_new` ("channel_new"),
//     `i_iter_new` ("iter_new"), `i_typed_builder_clear`
//     ("typed_builder_clear"), `i_typed_builder_append_char`
//     ("typed_builder_append_char"), `i_typed_builder_to_string`
//     ("typed_builder_to_string").
//   - `sp_inline_asm`: `i_inline_asm` ("inline_asm").
//   - `sp_throw`: `i_throw` ("throw"), `i_rethrow` ("rethrow"), `i_fail`
//     ("fail").
//   Instructions not in this table are not safepoints in this analysis.
//   Safepoints are stored in ascending instruction-index order (`sp_index` is
//   the position in `xbody`).
//
// Canonical ordering / encoding:
//   - Root lists are deduplicated and sorted by `sr_offset` ascending (which
//     is slot index descending: deepest slot first, e.g. `-24, -16, -8`).
//   - Root encoding: `-24(t2,unknown)` (offset, slot, kind); root list encoding
//     is `[item,item]` or `[]` for empty.
//   - Root-offset encoding is `[-24,-8]` or `[]`.
//   - Safepoint encoding: `#<index> <kind>:<op> roots=[...]`.
//   - Function encoding: `function <name> slots=<n> raw=<r> aligned=<a>
//     align=<al> entry=[...] roots=[...] safepoints=[#...;#...]`.
//   - Program encoding joins function encodings with `\n` in program order,
//     followed by the optional init map (if `smp_init` is `Some`).
//   All encodings are stable and deterministic (no time, randomness, hash
//   ordering, locale, or I/O).
//
// Validation (errors are `Stage1XrtError` with prefix
// `stage1_xrt_stackmaps:`; malformed input is rejected, never silently
// repaired):
//   - negative slot count;
//   - `xslot_kinds` longer than the slot count (shorter is allowed and
//     conservatively padded with `sk_unknown`);
//   - parameter slot or instruction use/def slot below 0 or >= slot count
//     (instruction errors include the function name and instruction index);
//   - duplicate labels (`i_label` repeated in one body);
//   - jump / conditional jump / `i_jump_if_throw` target label not present in
//     the body.
//   Descriptor names are reported in messages; the constant-init map uses
//   the synthetic name "__x_init".
//
// Constant initialization: `Stage1XirProgram` has no per-slot kind table for
// `init_body`, so the init descriptor uses an empty kind list, which makes
// every init slot conservatively root-eligible.  `analyze_program` includes
// `smp_init = Some(...)` only when `init_body` is non-empty; `analyze_init`
// can be called separately.  `init_slots` is still validated even when
// `init_body` is empty.
//
// Public API (qualified as stage1_xrt_stackmaps.<name>):
//   Constants/helpers:
//     slot_bytes() -> integer                      // 8
//     frame_alignment() -> integer                 // 16
//     slot_offset(slot) -> integer                 // -8*(slot+1)
//     kind_name(kind) -> string                    // unknown/int/float/bool/char
//     kind_is_root_eligible(kind) -> boolean       // true iff sk_unknown
//     safepoint_kind_name(kind) -> string
//     safepoint_kind_code(kind) -> integer         // call=0 alloc=1 inline_asm=2 throw=3
//   Frame layout:
//     frame_for_slots(slots) -> Result<Stage1XrtStackFrame, Stage1XrtError>
//     frame_slot_offset(frame, slot) -> Result<integer, Stage1XrtError>
//   Descriptors and analysis:
//     desc_of_function(func) -> Stage1XrtStackDesc
//     desc_of_init(program) -> Stage1XrtStackDesc
//     analyze_desc(desc) -> Result<Stage1XrtStackFunctionMap, Stage1XrtError>
//     analyze_function(func) -> Result<Stage1XrtStackFunctionMap, Stage1XrtError>
//     analyze_init(program) -> Result<Stage1XrtStackFunctionMap, Stage1XrtError>
//     analyze_program(program) -> Result<Stage1XrtStackProgramMap, Stage1XrtError>
//   Root queries (operate on canonical root lists, but accept any order):
//     root_slots(roots) -> [integer]
//     root_offsets(roots) -> [integer]
//     root_contains_slot(roots, slot) -> boolean
//     root_contains_offset(roots, offset) -> boolean
//     root_find_slot(roots, slot) -> Option<Stage1XrtStackRoot>
//     root_find_offset(roots, offset) -> Option<Stage1XrtStackRoot>
//     root_offset_of_slot(roots, slot) -> Option<integer>
//     safepoint_root_slots(sp) -> [integer]
//     safepoint_root_offsets(sp) -> [integer]
//     safepoint_root_offset_of_slot(sp, slot) -> Option<integer>
//   Function/program queries:
//     lookup_function(program_map, name) -> Option<Stage1XrtStackFunctionMap>
//     lookup_safepoint(function_map, instruction_index) -> Option<Stage1XrtStackSafepoint>
//     safepoints_of_kind(function_map, kind) -> [Stage1XrtStackSafepoint]
//     function_kind_at(function_map, slot) -> Result<Stage1XirScalarKind, Stage1XrtError>
//   Deterministic encoding:
//     encode_root(root) -> string
//     encode_roots(roots) -> string
//     encode_root_offsets(roots) -> string
//     encode_safepoint(sp) -> string
//     encode_function_map(function_map) -> string
//     encode_program_map(program_map) -> string

module stage1_xrt_stackmaps

import stage1_xir
import stage1_xrt

constant STAGE1_XRT_STACKMAP_SLOT_BYTES = 8
constant STAGE1_XRT_STACKMAP_FRAME_ALIGNMENT = 16

// ---------------------------------------------------------------- types

choice Stage1XrtStackSafepointKind {
    sp_call,
    sp_alloc,
    sp_inline_asm,
    sp_throw,
}

record Stage1XrtStackFrame {
    sf_slot_count: integer,
    sf_slot_bytes: integer,
    sf_raw_bytes: integer,
    sf_aligned_bytes: integer,
    sf_alignment: integer,
}

record Stage1XrtStackRoot {
    sr_slot: integer,
    sr_offset: integer,
    sr_kind: Stage1XirScalarKind,
}

record Stage1XrtStackSafepoint {
    sp_index: integer,
    sp_kind: Stage1XrtStackSafepointKind,
    sp_op: string,
    sp_roots: [Stage1XrtStackRoot],
}

record Stage1XrtStackFunctionMap {
    sm_name: string,
    sm_frame: Stage1XrtStackFrame,
    sm_slot_kinds: [Stage1XirScalarKind],
    sm_param_slots: [integer],
    sm_instruction_count: integer,
    sm_entry_roots: [Stage1XrtStackRoot],
    sm_all_roots: [Stage1XrtStackRoot],
    sm_safepoints: [Stage1XrtStackSafepoint],
}

record Stage1XrtStackProgramMap {
    smp_functions: [Stage1XrtStackFunctionMap],
    smp_init: Option<Stage1XrtStackFunctionMap>,
}

// Abstract function description accepted by `analyze_desc`.  It carries the
// same fields the analysis needs from `Stage1XirFunc`; `desc_of_function` and
// `desc_of_init` build one from stage1 XIR records.
record Stage1XrtStackDesc {
    sd_name: string,
    sd_slot_count: integer,
    sd_slot_kinds: [Stage1XirScalarKind],
    sd_params: [integer],
    sd_body: [Stage1XirInstr],
}

// ---------------------------------------------------------------- internal types

record Stage1XrtStackUsesDefs {
    ud_uses: [integer],
    ud_defs: [integer],
}

record Stage1XrtStackSafepointTag {
    st_kind: Stage1XrtStackSafepointKind,
    st_op: string,
}

// ---------------------------------------------------------------- small helpers

function stage1_xrt_stackmaps_internal_error(message: string) -> Stage1XrtError {
    return Stage1XrtError(message: "stage1_xrt_stackmaps: " + message)
}

function stage1_xrt_stackmaps_internal_list_contains_int(items: [integer], value: integer) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_xrt_stackmaps_internal_copy_words(words: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < words.length() {
        out.push(words[i])
        i += 1
    }
    return out
}

function stage1_xrt_stackmaps_internal_copy_ints(items: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function stage1_xrt_stackmaps_internal_zero(nw: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable w = 0
    while w < nw {
        out.push(0)
        w += 1
    }
    return out
}

function stage1_xrt_stackmaps_internal_bitset_has(words: [integer], slot: integer) -> boolean {
    let w = slot / 62
    let bit = slot % 62
    return ((words[w] >> bit) & 1) != 0
}

function stage1_xrt_stackmaps_internal_kind_at(kinds: [Stage1XirScalarKind], slot: integer) -> Stage1XirScalarKind {
    if slot >= 0 and slot < kinds.length() then {
        return kinds[slot]
    }
    return Stage1XirScalarKind.sk_unknown
}

// ---------------------------------------------------------------- kinds

function kind_name(kind: Stage1XirScalarKind) -> string {
    when kind is {
        Stage1XirScalarKind.sk_unknown => { return "unknown" }
        Stage1XirScalarKind.sk_int => { return "int" }
        Stage1XirScalarKind.sk_float => { return "float" }
        Stage1XirScalarKind.sk_bool => { return "bool" }
        Stage1XirScalarKind.sk_char => { return "char" }
    }
    return "unknown"
}

function kind_is_root_eligible(kind: Stage1XirScalarKind) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_unknown => { return true }
        Stage1XirScalarKind.sk_int => { return false }
        Stage1XirScalarKind.sk_float => { return false }
        Stage1XirScalarKind.sk_bool => { return false }
        Stage1XirScalarKind.sk_char => { return false }
    }
    return true
}

function safepoint_kind_name(kind: Stage1XrtStackSafepointKind) -> string {
    when kind is {
        Stage1XrtStackSafepointKind.sp_call => { return "call" }
        Stage1XrtStackSafepointKind.sp_alloc => { return "alloc" }
        Stage1XrtStackSafepointKind.sp_inline_asm => { return "inline_asm" }
        Stage1XrtStackSafepointKind.sp_throw => { return "throw" }
    }
    return "?"
}

function safepoint_kind_code(kind: Stage1XrtStackSafepointKind) -> integer {
    when kind is {
        Stage1XrtStackSafepointKind.sp_call => { return 0 }
        Stage1XrtStackSafepointKind.sp_alloc => { return 1 }
        Stage1XrtStackSafepointKind.sp_inline_asm => { return 2 }
        Stage1XrtStackSafepointKind.sp_throw => { return 3 }
    }
    return -1
}

// ---------------------------------------------------------------- frame layout

function slot_bytes() -> integer {
    return STAGE1_XRT_STACKMAP_SLOT_BYTES
}

function frame_alignment() -> integer {
    return STAGE1_XRT_STACKMAP_FRAME_ALIGNMENT
}

// rbp-relative byte offset of frame slot `slot`: [rbp - 8*(slot+1)].
// Callers validate the slot index (see frame_slot_offset / frame_for_slots).
function slot_offset(slot: integer) -> integer {
    return -STAGE1_XRT_STACKMAP_SLOT_BYTES * (slot + 1)
}

function stage1_xrt_stackmaps_internal_make_frame(slots: integer) -> Stage1XrtStackFrame {
    let raw = STAGE1_XRT_STACKMAP_SLOT_BYTES * slots
    let aligned = ((raw + (STAGE1_XRT_STACKMAP_FRAME_ALIGNMENT - 1)) / STAGE1_XRT_STACKMAP_FRAME_ALIGNMENT) * STAGE1_XRT_STACKMAP_FRAME_ALIGNMENT
    return Stage1XrtStackFrame(
        sf_slot_count: slots,
        sf_slot_bytes: STAGE1_XRT_STACKMAP_SLOT_BYTES,
        sf_raw_bytes: raw,
        sf_aligned_bytes: aligned,
        sf_alignment: STAGE1_XRT_STACKMAP_FRAME_ALIGNMENT)
}

function frame_for_slots(slots: integer) -> Result<Stage1XrtStackFrame, Stage1XrtError> {
    if slots < 0 then {
        return Result.error(problem: stage1_xrt_stackmaps_internal_error(
            "frame: negative slot count " + string(slots)))
    }
    return Result.ok(value: stage1_xrt_stackmaps_internal_make_frame(slots))
}

function frame_slot_offset(frame: Stage1XrtStackFrame, slot: integer) -> Result<integer, Stage1XrtError> {
    if slot < 0 or slot >= frame.sf_slot_count then {
        return Result.error(problem: stage1_xrt_stackmaps_internal_error(
            "frame: slot " + string(slot) + " out of range (slot count " + string(frame.sf_slot_count) + ")"))
    }
    return Result.ok(value: slot_offset(slot))
}

// ---------------------------------------------------------------- instruction uses/defs

// Mirrors stage1_codegen_uses_defs so the liveness solution matches the
// backend's view of each instruction.  Inline asm: inputs and '+' outputs are
// uses; all outputs plus the instruction dst are defs.
function stage1_xrt_stackmaps_internal_uses_defs(instr: Stage1XirInstr) -> Stage1XrtStackUsesDefs {
    when instr is {
        Stage1XirInstr.i_const_int(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_const_float_bits(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_const_bool(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_const_char(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_const_string(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_const_unit(dst: dst) => {
            return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [dst])
        }
        Stage1XirInstr.i_const_none(dst: dst) => {
            return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [dst])
        }
        Stage1XirInstr.i_get_global(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_move(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.src], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_unary(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.src], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_binary(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.left, p.right], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_make_range(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.start, p.stop], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_is_type(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.src], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_as_type(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.src], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_to_string_value(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.src], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_concat_string(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.left, p.right], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_make_list(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: p.items, ud_defs: [p.dst])
        }
        Stage1XirInstr.i_make_tuple(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: p.items, ud_defs: [p.dst])
        }
        Stage1XirInstr.i_make_map(payload: p) => {
            let mutable uses: [integer] = []
            let mutable i = 0
            while i < p.entries.length() {
                uses.push(p.entries[i].key)
                uses.push(p.entries[i].value)
                i += 1
            }
            return Stage1XrtStackUsesDefs(ud_uses: uses, ud_defs: [p.dst])
        }
        Stage1XirInstr.i_index_get(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.obj, p.index], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_index_set(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.obj, p.index, p.value], ud_defs: [])
        }
        Stage1XirInstr.i_typed_index_get(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.obj, p.index], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_typed_index_set(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.obj, p.index, p.value], ud_defs: [])
        }
        Stage1XirInstr.i_typed_string_get(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.obj, p.index], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_typed_list_length(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.obj], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_typed_builder_clear(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.obj], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_typed_builder_append_char(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.obj, p.value], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_typed_builder_to_string(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.obj], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_slice_get(payload: p) => {
            let mutable uses: [integer] = [p.obj]
            when p.start is {
                Stage1XirSliceStart.start_slot(slot: s) => { uses.push(s) }
                Stage1XirSliceStart.start_none => { }
            }
            when p.stop is {
                Stage1XirSliceStop.stop_until(slot: s) => { uses.push(s) }
                Stage1XirSliceStop.stop_through(slot: s) => { uses.push(s) }
                Stage1XirSliceStop.stop_none => { }
            }
            return Stage1XrtStackUsesDefs(ud_uses: uses, ud_defs: [p.dst])
        }
        Stage1XirInstr.i_field_get(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.obj], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_field_set(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.obj, p.value], ud_defs: [])
        }
        Stage1XirInstr.i_typed_field_get(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.obj], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_typed_field_set(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.obj, p.value], ud_defs: [])
        }
        Stage1XirInstr.i_member_get(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.obj], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_member_set(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.obj, p.value], ud_defs: [])
        }
        Stage1XirInstr.i_record_new(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: p.fields, ud_defs: [p.dst])
        }
        Stage1XirInstr.i_choice_new(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: p.fields, ud_defs: [p.dst])
        }
        Stage1XirInstr.i_choice_test(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.src], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_tuple_get(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.obj], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_call(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: p.args, ud_defs: [p.dst])
        }
        Stage1XirInstr.i_call_closure(payload: p) => {
            let mutable uses: [integer] = [p.fn]
            let mutable i = 0
            while i < p.args.length() {
                uses.push(p.args[i].slot)
                i += 1
            }
            return Stage1XrtStackUsesDefs(ud_uses: uses, ud_defs: [p.dst])
        }
        Stage1XirInstr.i_make_closure(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: p.captures, ud_defs: [p.dst])
        }
        Stage1XirInstr.i_box_new(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.init], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_box_get(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.box], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_box_set(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.box, p.value], ud_defs: [])
        }
        Stage1XirInstr.i_channel_new(dst: dst) => {
            return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [dst])
        }
        Stage1XirInstr.i_channel_send(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.channel, p.value], ud_defs: [])
        }
        Stage1XirInstr.i_channel_receive(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.channel], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_builtin(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: p.args, ud_defs: [p.dst])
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
            return Stage1XrtStackUsesDefs(ud_uses: uses, ud_defs: defs)
        }
        Stage1XirInstr.i_method_call(payload: p) => {
            let mutable uses: [integer] = [p.receiver]
            let mutable i = 0
            while i < p.args.length() {
                uses.push(p.args[i])
                i += 1
            }
            return Stage1XrtStackUsesDefs(ud_uses: uses, ud_defs: [p.dst])
        }
        Stage1XirInstr.i_iter_new(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.src], ud_defs: [p.dst])
        }
        Stage1XirInstr.i_iter_step(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.iter], ud_defs: [p.dst, p.key, p.value])
        }
        Stage1XirInstr.i_set_global(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.src], ud_defs: [])
        }
        Stage1XirInstr.i_jump_if_false(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.src], ud_defs: [])
        }
        Stage1XirInstr.i_jump_if_true(payload: p) => {
            return Stage1XrtStackUsesDefs(ud_uses: [p.src], ud_defs: [])
        }
        Stage1XirInstr.i_return(value: value) => {
            when value is {
                Option.some(value: slot) => {
                    return Stage1XrtStackUsesDefs(ud_uses: [slot], ud_defs: [])
                }
                Option.none => {
                    return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [])
                }
            }
        }
        Stage1XirInstr.i_throw(src: src) => {
            return Stage1XrtStackUsesDefs(ud_uses: [src], ud_defs: [])
        }
        Stage1XirInstr.i_set_throw(src: src) => {
            return Stage1XrtStackUsesDefs(ud_uses: [src], ud_defs: [])
        }
        Stage1XirInstr.i_get_thrown(dst: dst) => {
            return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [dst])
        }
        Stage1XirInstr.i_jump(label: _) => {
            return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [])
        }
        Stage1XirInstr.i_clear_throw => {
            return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [])
        }
        Stage1XirInstr.i_jump_if_throw(label: _) => {
            return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [])
        }
        Stage1XirInstr.i_rethrow => {
            return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [])
        }
        Stage1XirInstr.i_fail(message: _) => {
            return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [])
        }
        Stage1XirInstr.i_label(label: _) => {
            return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [])
        }
        Stage1XirInstr.i_nop => {
            return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [])
        }
    }
    return Stage1XrtStackUsesDefs(ud_uses: [], ud_defs: [])
}

// ---------------------------------------------------------------- validation

function stage1_xrt_stackmaps_internal_find_label(body: [Stage1XirInstr], label: integer) -> Option<integer> {
    let mutable i = 0
    while i < body.length() {
        when body[i] is {
            Stage1XirInstr.i_label(label: found) => {
                if found == label then {
                    return Option.some(value: i)
                }
            }
            _ => { }
        }
        i += 1
    }
    return Option.none
}

function stage1_xrt_stackmaps_internal_validate_desc(desc: Stage1XrtStackDesc) -> Result<unit, Stage1XrtError> {
    let name = desc.sd_name
    if desc.sd_slot_count < 0 then {
        return Result.error(problem: stage1_xrt_stackmaps_internal_error(
            "function `" + name + "`: negative slot count " + string(desc.sd_slot_count)))
    }
    if desc.sd_slot_kinds.length() > desc.sd_slot_count then {
        return Result.error(problem: stage1_xrt_stackmaps_internal_error(
            "function `" + name + "`: slot kinds count " + string(desc.sd_slot_kinds.length()) +
            " exceeds slot count " + string(desc.sd_slot_count)))
    }
    let mutable pi = 0
    while pi < desc.sd_params.length() {
        let ps = desc.sd_params[pi]
        if ps < 0 or ps >= desc.sd_slot_count then {
            return Result.error(problem: stage1_xrt_stackmaps_internal_error(
                "function `" + name + "`: parameter slot " + string(ps) +
                " out of range (slot count " + string(desc.sd_slot_count) + ")"))
        }
        pi += 1
    }
    let body = desc.sd_body
    let n = body.length()
    // Reject duplicate labels first so target lookup is unambiguous.
    let mutable seen_labels: [integer] = []
    let mutable i = 0
    while i < n {
        when body[i] is {
            Stage1XirInstr.i_label(label: label) => {
                if stage1_xrt_stackmaps_internal_list_contains_int(seen_labels, label) then {
                    return Result.error(problem: stage1_xrt_stackmaps_internal_error(
                        "function `" + name + "`: instruction " + string(i) +
                        ": duplicate label " + string(label)))
                }
                seen_labels.push(label)
            }
            _ => { }
        }
        i += 1
    }
    // Validate every referenced slot and every jump target.
    i = 0
    while i < n {
        let ud = stage1_xrt_stackmaps_internal_uses_defs(body[i])
        let mutable ui = 0
        while ui < ud.ud_uses.length() {
            let us = ud.ud_uses[ui]
            if us < 0 or us >= desc.sd_slot_count then {
                return Result.error(problem: stage1_xrt_stackmaps_internal_error(
                    "function `" + name + "`: instruction " + string(i) +
                    ": slot " + string(us) + " out of range (slot count " +
                    string(desc.sd_slot_count) + ")"))
            }
            ui += 1
        }
        let mutable di = 0
        while di < ud.ud_defs.length() {
            let ds = ud.ud_defs[di]
            if ds < 0 or ds >= desc.sd_slot_count then {
                return Result.error(problem: stage1_xrt_stackmaps_internal_error(
                    "function `" + name + "`: instruction " + string(i) +
                    ": slot " + string(ds) + " out of range (slot count " +
                    string(desc.sd_slot_count) + ")"))
            }
            di += 1
        }
        let mutable target: Option<integer> = Option.none
        when body[i] is {
            Stage1XirInstr.i_jump(label: l) => { target = Option.some(value: l) }
            Stage1XirInstr.i_jump_if_false(payload: p) => { target = Option.some(value: p.label) }
            Stage1XirInstr.i_jump_if_true(payload: p) => { target = Option.some(value: p.label) }
            Stage1XirInstr.i_jump_if_throw(label: l) => { target = Option.some(value: l) }
            _ => { }
        }
        when target is {
            Option.some(value: l) => {
                when stage1_xrt_stackmaps_internal_find_label(body, l) is {
                    Option.some(value: _) => { }
                    Option.none => {
                        return Result.error(problem: stage1_xrt_stackmaps_internal_error(
                            "function `" + name + "`: instruction " + string(i) +
                            ": label " + string(l) + " not found"))
                    }
                }
            }
            Option.none => { }
        }
        i += 1
    }
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- CFG + liveness

function stage1_xrt_stackmaps_internal_succs(body: [Stage1XirInstr], index: integer) -> [integer] {
    let mutable out: [integer] = []
    let n = body.length()
    when body[index] is {
        Stage1XirInstr.i_jump(label: label) => {
            when stage1_xrt_stackmaps_internal_find_label(body, label) is {
                Option.some(value: target) => { out.push(target) }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_jump_if_false(payload: p) => {
            if index + 1 < n then {
                out.push(index + 1)
            }
            when stage1_xrt_stackmaps_internal_find_label(body, p.label) is {
                Option.some(value: target) => { out.push(target) }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_jump_if_true(payload: p) => {
            if index + 1 < n then {
                out.push(index + 1)
            }
            when stage1_xrt_stackmaps_internal_find_label(body, p.label) is {
                Option.some(value: target) => { out.push(target) }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_jump_if_throw(label: label) => {
            if index + 1 < n then {
                out.push(index + 1)
            }
            when stage1_xrt_stackmaps_internal_find_label(body, label) is {
                Option.some(value: target) => { out.push(target) }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_return(value: _) => { }
        Stage1XirInstr.i_throw(src: _) => { }
        Stage1XirInstr.i_rethrow => { }
        Stage1XirInstr.i_fail(message: _) => { }
        _ => {
            if index + 1 < n then {
                out.push(index + 1)
            }
        }
    }
    return out
}

// Backward exact liveness over all slots; returns live_in rows (bitsets,
// 62 bits per word) indexed by instruction.  Input must already be validated.
function stage1_xrt_stackmaps_internal_liveness(desc: Stage1XrtStackDesc) -> [[integer]] {
    let body = desc.sd_body
    let n = body.length()
    let ns = desc.sd_slot_count
    let nw = (ns + 61) / 62
    let mutable succs: [[integer]] = []
    let mutable uses_rows: [[integer]] = []
    let mutable defs_rows: [[integer]] = []
    let mutable i = 0
    while i < n {
        succs.push(stage1_xrt_stackmaps_internal_succs(body, i))
        let ud = stage1_xrt_stackmaps_internal_uses_defs(body[i])
        uses_rows.push(ud.ud_uses)
        defs_rows.push(ud.ud_defs)
        i += 1
    }
    let mutable live_in: [[integer]] = []
    let mutable live_out: [[integer]] = []
    i = 0
    while i < n {
        live_in.push(stage1_xrt_stackmaps_internal_zero(nw))
        live_out.push(stage1_xrt_stackmaps_internal_zero(nw))
        i += 1
    }
    let mutable changed = true
    while changed {
        changed = false
        let mutable ii = n - 1
        while ii >= 0 {
            let mutable scratch_out = stage1_xrt_stackmaps_internal_zero(nw)
            let mutable w = 0
            let slist = succs[ii]
            let mutable k = 0
            while k < slist.length() {
                let j = slist[k]
                let succ_live = live_in[j]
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
            let mutable scratch_in = stage1_xrt_stackmaps_internal_copy_words(scratch_out)
            let defs_i = defs_rows[ii]
            k = 0
            while k < defs_i.length() {
                let ds = defs_i[k]
                let wi = ds / 62
                let bit = 1 << (ds % 62)
                scratch_in[wi] = scratch_in[wi] & (~bit)
                k += 1
            }
            let uses_i = uses_rows[ii]
            k = 0
            while k < uses_i.length() {
                let us = uses_i[k]
                let wi = us / 62
                let bit = 1 << (us % 62)
                scratch_in[wi] = scratch_in[wi] | bit
                k += 1
            }
            let mutable li = live_in[ii]
            let mutable in_changed = false
            w = 0
            while w < nw {
                if scratch_in[w] != li[w] then {
                    li[w] = scratch_in[w]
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
    return live_in
}

// ---------------------------------------------------------------- root builders

function stage1_xrt_stackmaps_internal_make_root(slot: integer, kind: Stage1XirScalarKind) -> Stage1XrtStackRoot {
    return Stage1XrtStackRoot(
        sr_slot: slot,
        sr_offset: slot_offset(slot),
        sr_kind: kind)
}

function stage1_xrt_stackmaps_internal_normalize_kinds(desc: Stage1XrtStackDesc) -> [Stage1XirScalarKind] {
    let mutable out: [Stage1XirScalarKind] = []
    let mutable s = 0
    while s < desc.sd_slot_count {
        out.push(stage1_xrt_stackmaps_internal_kind_at(desc.sd_slot_kinds, s))
        s += 1
    }
    return out
}

// All root-eligible slots; scanning slots high-to-low emits offsets in
// ascending order (most negative first).
function stage1_xrt_stackmaps_internal_all_roots(slot_count: integer, kinds: [Stage1XirScalarKind]) -> [Stage1XrtStackRoot] {
    let mutable roots: [Stage1XrtStackRoot] = []
    let mutable slot = slot_count - 1
    while slot >= 0 {
        let kind = kinds[slot]
        if kind_is_root_eligible(kind) then {
            roots.push(stage1_xrt_stackmaps_internal_make_root(slot, kind))
        }
        slot -= 1
    }
    return roots
}

// Root-eligible parameter slots, deduplicated, offsets ascending.
function stage1_xrt_stackmaps_internal_entry_roots(slot_count: integer, kinds: [Stage1XirScalarKind], params: [integer]) -> [Stage1XrtStackRoot] {
    let mutable marked: [boolean] = []
    let mutable s = 0
    while s < slot_count {
        marked.push(false)
        s += 1
    }
    let mutable i = 0
    while i < params.length() {
        let p = params[i]
        if kind_is_root_eligible(kinds[p]) then {
            marked[p] = true
        }
        i += 1
    }
    let mutable roots: [Stage1XrtStackRoot] = []
    s = slot_count - 1
    while s >= 0 {
        if marked[s] then {
            roots.push(stage1_xrt_stackmaps_internal_make_root(s, kinds[s]))
        }
        s -= 1
    }
    return roots
}

// Root-eligible slots that are live-in at a safepoint, offsets ascending.
function stage1_xrt_stackmaps_internal_live_roots(slot_count: integer, kinds: [Stage1XirScalarKind], live_words: [integer]) -> [Stage1XrtStackRoot] {
    let mutable roots: [Stage1XrtStackRoot] = []
    let mutable slot = slot_count - 1
    while slot >= 0 {
        let kind = kinds[slot]
        if kind_is_root_eligible(kind) and stage1_xrt_stackmaps_internal_bitset_has(live_words, slot) then {
            roots.push(stage1_xrt_stackmaps_internal_make_root(slot, kind))
        }
        slot -= 1
    }
    return roots
}

// ---------------------------------------------------------------- safepoint classification

function stage1_xrt_stackmaps_internal_classify(instr: Stage1XirInstr) -> Option<Stage1XrtStackSafepointTag> {
    when instr is {
        Stage1XirInstr.i_call(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_call, st_op: "call"))
        }
        Stage1XirInstr.i_call_closure(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_call, st_op: "call_closure"))
        }
        Stage1XirInstr.i_method_call(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_call, st_op: "method_call"))
        }
        Stage1XirInstr.i_builtin(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_call, st_op: "builtin"))
        }
        Stage1XirInstr.i_channel_send(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_call, st_op: "channel_send"))
        }
        Stage1XirInstr.i_channel_receive(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_call, st_op: "channel_receive"))
        }
        Stage1XirInstr.i_iter_step(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_call, st_op: "iter_step"))
        }
        Stage1XirInstr.i_const_string(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_alloc, st_op: "const_string"))
        }
        Stage1XirInstr.i_to_string_value(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_alloc, st_op: "to_string_value"))
        }
        Stage1XirInstr.i_concat_string(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_alloc, st_op: "concat_string"))
        }
        Stage1XirInstr.i_make_range(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_alloc, st_op: "make_range"))
        }
        Stage1XirInstr.i_make_list(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_alloc, st_op: "make_list"))
        }
        Stage1XirInstr.i_make_map(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_alloc, st_op: "make_map"))
        }
        Stage1XirInstr.i_make_tuple(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_alloc, st_op: "make_tuple"))
        }
        Stage1XirInstr.i_slice_get(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_alloc, st_op: "slice_get"))
        }
        Stage1XirInstr.i_record_new(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_alloc, st_op: "record_new"))
        }
        Stage1XirInstr.i_choice_new(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_alloc, st_op: "choice_new"))
        }
        Stage1XirInstr.i_make_closure(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_alloc, st_op: "make_closure"))
        }
        Stage1XirInstr.i_box_new(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_alloc, st_op: "box_new"))
        }
        Stage1XirInstr.i_channel_new(dst: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_alloc, st_op: "channel_new"))
        }
        Stage1XirInstr.i_iter_new(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_alloc, st_op: "iter_new"))
        }
        Stage1XirInstr.i_typed_builder_clear(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_alloc, st_op: "typed_builder_clear"))
        }
        Stage1XirInstr.i_typed_builder_append_char(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_alloc, st_op: "typed_builder_append_char"))
        }
        Stage1XirInstr.i_typed_builder_to_string(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_alloc, st_op: "typed_builder_to_string"))
        }
        Stage1XirInstr.i_inline_asm(payload: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_inline_asm, st_op: "inline_asm"))
        }
        Stage1XirInstr.i_throw(src: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_throw, st_op: "throw"))
        }
        Stage1XirInstr.i_rethrow => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_throw, st_op: "rethrow"))
        }
        Stage1XirInstr.i_fail(message: _) => {
            return Option.some(value: Stage1XrtStackSafepointTag(
                st_kind: Stage1XrtStackSafepointKind.sp_throw, st_op: "fail"))
        }
        _ => {
            return Option.none
        }
    }
    return Option.none
}

// ---------------------------------------------------------------- descriptors + analysis

function desc_of_function(func: Stage1XirFunc) -> Stage1XrtStackDesc {
    return Stage1XrtStackDesc(
        sd_name: func.xname,
        sd_slot_count: func.xnslots,
        sd_slot_kinds: func.xslot_kinds,
        sd_params: func.xparams,
        sd_body: func.xbody)
}

function desc_of_init(program: Stage1XirProgram) -> Stage1XrtStackDesc {
    return Stage1XrtStackDesc(
        sd_name: "__x_init",
        sd_slot_count: program.init_slots,
        sd_slot_kinds: [],
        sd_params: [],
        sd_body: program.init_body)
}

function analyze_desc(desc: Stage1XrtStackDesc) -> Result<Stage1XrtStackFunctionMap, Stage1XrtError> {
    when stage1_xrt_stackmaps_internal_validate_desc(desc) is {
        Result.ok(value: _) => { }
        Result.error(problem: p) => { return Result.error(problem: p) }
    }
    let kinds = stage1_xrt_stackmaps_internal_normalize_kinds(desc)
    let frame = stage1_xrt_stackmaps_internal_make_frame(desc.sd_slot_count)
    let entry_roots = stage1_xrt_stackmaps_internal_entry_roots(desc.sd_slot_count, kinds, desc.sd_params)
    let all_roots = stage1_xrt_stackmaps_internal_all_roots(desc.sd_slot_count, kinds)
    let live_rows = stage1_xrt_stackmaps_internal_liveness(desc)
    let body = desc.sd_body
    let mutable safepoints: [Stage1XrtStackSafepoint] = []
    let mutable i = 0
    while i < body.length() {
        when stage1_xrt_stackmaps_internal_classify(body[i]) is {
            Option.some(value: tag) => {
                let roots = stage1_xrt_stackmaps_internal_live_roots(desc.sd_slot_count, kinds, live_rows[i])
                safepoints.push(Stage1XrtStackSafepoint(
                    sp_index: i,
                    sp_kind: tag.st_kind,
                    sp_op: tag.st_op,
                    sp_roots: roots))
            }
            Option.none => { }
        }
        i += 1
    }
    return Result.ok(value: Stage1XrtStackFunctionMap(
        sm_name: desc.sd_name,
        sm_frame: frame,
        sm_slot_kinds: kinds,
        sm_param_slots: stage1_xrt_stackmaps_internal_copy_ints(desc.sd_params),
        sm_instruction_count: body.length(),
        sm_entry_roots: entry_roots,
        sm_all_roots: all_roots,
        sm_safepoints: safepoints))
}

function analyze_function(func: Stage1XirFunc) -> Result<Stage1XrtStackFunctionMap, Stage1XrtError> {
    return analyze_desc(desc_of_function(func))
}

function analyze_init(program: Stage1XirProgram) -> Result<Stage1XrtStackFunctionMap, Stage1XrtError> {
    return analyze_desc(desc_of_init(program))
}

function analyze_program(program: Stage1XirProgram) -> Result<Stage1XrtStackProgramMap, Stage1XrtError> {
    let mutable functions: [Stage1XrtStackFunctionMap] = []
    let mutable i = 0
    while i < program.functions.length() {
        when analyze_function(program.functions[i]) is {
            Result.ok(value: fm) => { functions.push(fm) }
            Result.error(problem: p) => { return Result.error(problem: p) }
        }
        i += 1
    }
    // Validate init even when init_body is empty (e.g. negative init_slots).
    when stage1_xrt_stackmaps_internal_validate_desc(desc_of_init(program)) is {
        Result.ok(value: _) => { }
        Result.error(problem: p) => { return Result.error(problem: p) }
    }
    let mutable init_map: Option<Stage1XrtStackFunctionMap> = Option.none
    if program.init_body.length() > 0 then {
        when analyze_init(program) is {
            Result.ok(value: im) => { init_map = Option.some(value: im) }
            Result.error(problem: p) => { return Result.error(problem: p) }
        }
    }
    return Result.ok(value: Stage1XrtStackProgramMap(
        smp_functions: functions,
        smp_init: init_map))
}

// ---------------------------------------------------------------- root queries

function root_slots(roots: [Stage1XrtStackRoot]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < roots.length() {
        out.push(roots[i].sr_slot)
        i += 1
    }
    return out
}

function root_offsets(roots: [Stage1XrtStackRoot]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < roots.length() {
        out.push(roots[i].sr_offset)
        i += 1
    }
    return out
}

function root_contains_slot(roots: [Stage1XrtStackRoot], slot: integer) -> boolean {
    let mutable i = 0
    while i < roots.length() {
        if roots[i].sr_slot == slot then {
            return true
        }
        i += 1
    }
    return false
}

function root_contains_offset(roots: [Stage1XrtStackRoot], offset: integer) -> boolean {
    let mutable i = 0
    while i < roots.length() {
        if roots[i].sr_offset == offset then {
            return true
        }
        i += 1
    }
    return false
}

function root_find_slot(roots: [Stage1XrtStackRoot], slot: integer) -> Option<Stage1XrtStackRoot> {
    let mutable i = 0
    while i < roots.length() {
        if roots[i].sr_slot == slot then {
            return Option.some(value: roots[i])
        }
        i += 1
    }
    return Option.none
}

function root_find_offset(roots: [Stage1XrtStackRoot], offset: integer) -> Option<Stage1XrtStackRoot> {
    let mutable i = 0
    while i < roots.length() {
        if roots[i].sr_offset == offset then {
            return Option.some(value: roots[i])
        }
        i += 1
    }
    return Option.none
}

function root_offset_of_slot(roots: [Stage1XrtStackRoot], slot: integer) -> Option<integer> {
    when root_find_slot(roots, slot) is {
        Option.some(value: r) => { return Option.some(value: r.sr_offset) }
        Option.none => { return Option.none }
    }
    return Option.none
}

function safepoint_root_slots(sp: Stage1XrtStackSafepoint) -> [integer] {
    return root_slots(sp.sp_roots)
}

function safepoint_root_offsets(sp: Stage1XrtStackSafepoint) -> [integer] {
    return root_offsets(sp.sp_roots)
}

function safepoint_root_offset_of_slot(sp: Stage1XrtStackSafepoint, slot: integer) -> Option<integer> {
    return root_offset_of_slot(sp.sp_roots, slot)
}

// ---------------------------------------------------------------- function/program queries

function lookup_function(map: Stage1XrtStackProgramMap, name: string) -> Option<Stage1XrtStackFunctionMap> {
    let mutable i = 0
    while i < map.smp_functions.length() {
        if map.smp_functions[i].sm_name == name then {
            return Option.some(value: map.smp_functions[i])
        }
        i += 1
    }
    return Option.none
}

function lookup_safepoint(map: Stage1XrtStackFunctionMap, instruction_index: integer) -> Option<Stage1XrtStackSafepoint> {
    let mutable i = 0
    while i < map.sm_safepoints.length() {
        if map.sm_safepoints[i].sp_index == instruction_index then {
            return Option.some(value: map.sm_safepoints[i])
        }
        i += 1
    }
    return Option.none
}

function safepoints_of_kind(map: Stage1XrtStackFunctionMap, kind: Stage1XrtStackSafepointKind) -> [Stage1XrtStackSafepoint] {
    let mutable out: [Stage1XrtStackSafepoint] = []
    let code = safepoint_kind_code(kind)
    let mutable i = 0
    while i < map.sm_safepoints.length() {
        if safepoint_kind_code(map.sm_safepoints[i].sp_kind) == code then {
            out.push(map.sm_safepoints[i])
        }
        i += 1
    }
    return out
}

function function_kind_at(map: Stage1XrtStackFunctionMap, slot: integer) -> Result<Stage1XirScalarKind, Stage1XrtError> {
    if slot < 0 or slot >= map.sm_frame.sf_slot_count then {
        return Result.error(problem: stage1_xrt_stackmaps_internal_error(
            "function `" + map.sm_name + "`: slot " + string(slot) +
            " out of range (slot count " + string(map.sm_frame.sf_slot_count) + ")"))
    }
    return Result.ok(value: map.sm_slot_kinds[slot])
}

// ---------------------------------------------------------------- deterministic encoding

function encode_root(root: Stage1XrtStackRoot) -> string {
    return string(root.sr_offset) + "(t" + string(root.sr_slot) + "," + kind_name(root.sr_kind) + ")"
}

function encode_roots(roots: [Stage1XrtStackRoot]) -> string {
    let mutable out = new_string_builder()
    out.append("[")
    let mutable i = 0
    while i < roots.length() {
        if i > 0 then {
            out.append(",")
        }
        out.append(encode_root(roots[i]))
        i += 1
    }
    out.append("]")
    return out.to_string()
}

function encode_root_offsets(roots: [Stage1XrtStackRoot]) -> string {
    let mutable out = new_string_builder()
    out.append("[")
    let mutable i = 0
    while i < roots.length() {
        if i > 0 then {
            out.append(",")
        }
        out.append(string(roots[i].sr_offset))
        i += 1
    }
    out.append("]")
    return out.to_string()
}

function encode_safepoint(sp: Stage1XrtStackSafepoint) -> string {
    return "#" + string(sp.sp_index) + " " + safepoint_kind_name(sp.sp_kind) + ":" + sp.sp_op +
        " roots=" + encode_roots(sp.sp_roots)
}

function encode_function_map(map: Stage1XrtStackFunctionMap) -> string {
    let mutable out = new_string_builder()
    out.append("function ")
    out.append(map.sm_name)
    out.append(" slots=")
    out.append(string(map.sm_frame.sf_slot_count))
    out.append(" raw=")
    out.append(string(map.sm_frame.sf_raw_bytes))
    out.append(" aligned=")
    out.append(string(map.sm_frame.sf_aligned_bytes))
    out.append(" align=")
    out.append(string(map.sm_frame.sf_alignment))
    out.append(" entry=")
    out.append(encode_roots(map.sm_entry_roots))
    out.append(" roots=")
    out.append(encode_roots(map.sm_all_roots))
    out.append(" safepoints=[")
    let mutable i = 0
    while i < map.sm_safepoints.length() {
        if i > 0 then {
            out.append(";")
        }
        out.append(encode_safepoint(map.sm_safepoints[i]))
        i += 1
    }
    out.append("]")
    return out.to_string()
}

function encode_program_map(map: Stage1XrtStackProgramMap) -> string {
    let mutable out = new_string_builder()
    let mutable wrote = false
    let mutable i = 0
    while i < map.smp_functions.length() {
        if wrote then {
            out.append("\n")
        }
        out.append(encode_function_map(map.smp_functions[i]))
        wrote = true
        i += 1
    }
    when map.smp_init is {
        Option.some(value: init_map) => {
            if wrote then {
                out.append("\n")
            }
            out.append(encode_function_map(init_map))
            wrote = true
        }
        Option.none => { }
    }
    return out.to_string()
}
