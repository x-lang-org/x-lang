// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/merge_conditional_branches.go
module ssa

import cmd.compile.internal.types
import unsafe as _

export const INVALID_INDEX = -1

export const TRUE_CONDITION_SUCC_INDEX = 0

export const FALSE_CONDITION_SUCC_INDEX = 1

//go:linkname merge_conditional_branches cmd/compile/internal/ssa.mergeConditionalBranches
// merge_conditional_branches performs if-conversion optimization on ARM64 by
// transforming nested conditional branches into conditional comparison instructions.
// The optimization detects patterns where two consecutive conditional branches
// implement logical AND/OR operations and replaces them with CCMP/CCMN instructions
// that execute the second conditionally based on the first comparison result.
// Transformation Pattern:
// Original CFG:
// if1 (outer condition)
// /  \
// /    \
// /      if2 (inner condition)
// |     /   \
// |    /     \
// |   /       \
// b1 (common)  b2 (target)
// Transformed CFG:
// new_if (conditional comparison)
// /   \
// /     \
// /        p (empty plain block)
// |         \
// |          \
// |           \
// b1 (common)  b2 (target)
// Transformation Conditions:
// - Both if1 and if2 must be ARM64 conditional blocks
// - if2 must have exactly one predecessor from if1
// - if2 must not contain memory operations or side effects
// - The transformation must preserve phi node consistency in successor blocks
// This optimization eliminates branch mispredictions and improves instruction-level
// parallelism by leveraging ARM64's conditional execution capabilities.
// The resulting code uses conditional comparison instructions that test the second
// condition only if the first condition evaluates to a specific value.
function merge_conditional_branches(mutable f: &Func) {
    if f.config.arch != "arm64" {
        return
    }
    let blocks = f.postorder_inner()
    for block in blocks {
        let (outer_succ_index, inner_succ_index) = detect_nested_if_pattern(block)
        if outer_succ_index != INVALID_INDEX and inner_succ_index != INVALID_INDEX {
            transform_nested_if_pattern(block, outer_succ_index, inner_succ_index)
        }
    }
}

//go:linkname find_first_non_empty_plain_block cmd/compile/internal/ssa.findFirstNonEmptyPlainBlock
// find_first_non_empty_plain_block finds the first non-empty block in a chain of empty plain blocks
// starting from the specified child index of the parent block. It skips over empty blocks
// that serve only as pass-through nodes in the control flow graph.
function find_first_non_empty_plain_block(parent_block: &Block, child_index: integer) -> &Block {
    let mutable child_block = parent_block.succs[child_index].block()
    while is_empty_plain_block(child_block) {
        child_block = child_block.succs[0].block()
    }
    return child_block
}

//go:linkname is_empty_plain_block cmd/compile/internal/ssa.isEmptyPlainBlock
// is_empty_plain_block checks if a block is empty (contains no values), has exactly one
// predecessor and is of kind BlockPlain. Such blocks are typically
// artifacts of previous optimizations and can be safely removed or bypassed.
function is_empty_plain_block(block: &Block) -> boolean {
    return block.kind == BLOCK_PLAIN and block.values.length() == 0 and block.preds.length() == 1
}

//go:linkname remove_empty_plain_block_chain cmd/compile/internal/ssa.removeEmptyPlainBlockChain
// remove_empty_plain_block_chain removes a chain of empty plain blocks starting from
// the specified child index of the parent block. It traverses through consecutive
// empty blocks and deletes them from the control flow graph, connecting the parent
// directly to the first non-empty block in the chain.
function remove_empty_plain_block_chain(parent_block: &Block, child_index: integer) -> &Block {
    let mutable child_block = parent_block.succs[child_index].block()
    while is_empty_plain_block(child_block) {
        let next_block = child_block.succs[0].block()
        remove_empty_plain_block(child_block)
        child_block = next_block
    }
    return child_block
}

//go:linkname remove_empty_plain_block cmd/compile/internal/ssa.removeEmptyPlainBlock
// remove_empty_plain_block removes a single empty plain block from the control flow graph.
// It connects the block's predecessor directly to its successor, effectively bypassing
// the empty block, and then marks the block as invalid for future cleanup.
function remove_empty_plain_block(mutable block: &Block) {
    let mutable prev_edge = block.preds[0]
    let mutable next_edge = block.succs[0]
    prev_edge.b.succs[prev_edge.i] = next_edge
    next_edge.b.preds[next_edge.i] = prev_edge
    block.remove_pred(0)
    block.remove_succ(0)
    block.reset(BLOCK_INVALID)
}

//go:linkname detect_nested_if_pattern cmd/compile/internal/ssa.detectNestedIfPattern
// detect_nested_if_pattern detects nested if patterns that can be transformed to conditional comparisons.
// It examines the outer block to see if it contains a nested conditional structure that matches
// the pattern for if-conversion. Returns the outer successor index (which branch contains the
// nested condition) and internal successor index (which branch of the nested condition leads to
// the common merge point), or InvalidIndex if no pattern is detected.
function detect_nested_if_pattern(outer_block: &Block) -> (integer, integer) {
    if not is_if_block(outer_block) {
        return (INVALID_INDEX, INVALID_INDEX)
    }
    let mutable then_block = find_first_non_empty_plain_block(outer_block, TRUE_CONDITION_SUCC_INDEX)
    let mutable else_block = find_first_non_empty_plain_block(outer_block, FALSE_CONDITION_SUCC_INDEX)
    if then_block == else_block {
        return (INVALID_INDEX, INVALID_INDEX)
    }
    if then_block == outer_block {
        return detect_cycle_pattern(outer_block, FALSE_CONDITION_SUCC_INDEX)
    } else if else_block == outer_block {
        return detect_cycle_pattern(outer_block, TRUE_CONDITION_SUCC_INDEX)
    }
    let mutable outer_succ_index = INVALID_INDEX
    if then_block.preds.length() == 1 and is_if_block(then_block) and can_values_be_moved(then_block) {
        outer_succ_index = TRUE_CONDITION_SUCC_INDEX
    } else if else_block.preds.length() == 1 and is_if_block(else_block) and can_values_be_moved(else_block) {
        outer_succ_index = FALSE_CONDITION_SUCC_INDEX
    } else {
        return (INVALID_INDEX, INVALID_INDEX)
    }
    let inner_block = find_first_non_empty_plain_block(outer_block, outer_succ_index)
    let common_both_block = find_first_non_empty_plain_block(outer_block, outer_succ_index ^ 1)
    then_block = find_first_non_empty_plain_block(inner_block, TRUE_CONDITION_SUCC_INDEX)
    else_block = find_first_non_empty_plain_block(inner_block, FALSE_CONDITION_SUCC_INDEX)
    let mutable inner_succ_index = INVALID_INDEX
    when common_both_block is {
        else_block => {
            inner_succ_index = TRUE_CONDITION_SUCC_INDEX
        }
        then_block => {
            inner_succ_index = FALSE_CONDITION_SUCC_INDEX
        }
        _ => {
            return (INVALID_INDEX, INVALID_INDEX)
        }
    }
    let out_to_common_index = outer_succ_index ^ 1
    let in_to_common_index = inner_succ_index ^ 1
    if not check_same_values_in_phi_nodes(outer_block, inner_block, out_to_common_index, in_to_common_index) {
        return (INVALID_INDEX, INVALID_INDEX)
    }
    return (outer_succ_index, inner_succ_index)
}

//go:linkname detect_cycle_pattern cmd/compile/internal/ssa.detectCyclePattern
// detect_cycle_pattern detects cyclic patterns where a conditional block's successor
// refers back to the original block. This handles special cases where the control
// flow forms a loop-like structure that can still be optimized with conditional comparisons.
function detect_cycle_pattern(outer_block: &Block, out_succ_index: integer) -> (integer, integer) {
    let second_cond_block = find_first_non_empty_plain_block(outer_block, out_succ_index)
    if second_cond_block.preds.length() != 1 or second_cond_block.succs.length() != 2 or not is_if_block(second_cond_block) or not can_values_be_moved(second_cond_block) {
        return (INVALID_INDEX, INVALID_INDEX)
    }
    let then_block = find_first_non_empty_plain_block(second_cond_block, TRUE_CONDITION_SUCC_INDEX)
    let else_block = find_first_non_empty_plain_block(second_cond_block, FALSE_CONDITION_SUCC_INDEX)
    if then_block == else_block {
        return (INVALID_INDEX, INVALID_INDEX)
    }
    when outer_block is {
        then_block => {
            if not check_same_values_in_phi_nodes(outer_block, then_block, out_succ_index ^ 1, TRUE_CONDITION_SUCC_INDEX) {
                return (INVALID_INDEX, INVALID_INDEX)
            }
            return (out_succ_index, FALSE_CONDITION_SUCC_INDEX)
        }
        else_block => {
            if not check_same_values_in_phi_nodes(outer_block, else_block, out_succ_index ^ 1, FALSE_CONDITION_SUCC_INDEX) {
                return (INVALID_INDEX, INVALID_INDEX)
            }
            return (out_succ_index, TRUE_CONDITION_SUCC_INDEX)
        }
        _ => {
            return (INVALID_INDEX, INVALID_INDEX)
        }
    }
}

//go:linkname check_same_values_in_phi_nodes cmd/compile/internal/ssa.checkSameValuesInPhiNodes
// check_same_values_in_phi_nodes checks if phi nodes in merge blocks have the same values
// for the given successor indices. This ensures that after transformation, phi nodes
// will receive the correct values from both paths. Returns true if all phi nodes
// have consistent arguments for the specified paths.
function check_same_values_in_phi_nodes(mutable outer_block: &Block, mutable inner_block: &Block, mutable out_to_common_index: integer, mutable in_to_common_index: integer) -> boolean {
    while is_empty_plain_block(outer_block.succs[out_to_common_index].block()) {
        outer_block = outer_block.succs[out_to_common_index].block()
        out_to_common_index = 0
    }
    while is_empty_plain_block(inner_block.succs[in_to_common_index].block()) {
        inner_block = inner_block.succs[in_to_common_index].block()
        in_to_common_index = 0
    }
    if outer_block.succs[out_to_common_index].block() != inner_block.succs[in_to_common_index].block() {
        panic("checkSameValuesInPhiNodes: paths do not lead to the same merge block - invalid CFG pattern for if-conversion")
    }
    let arg_index1 = outer_block.succs[out_to_common_index].index()
    let arg_index2 = inner_block.succs[in_to_common_index].index()
    let result_block = outer_block.succs[out_to_common_index].block()
    for v in result_block.values {
        if v.op != OP_PHI {
            continue
        }
        if v.args[arg_index1] != v.args[arg_index2] {
            return false
        }
    }
    return true
}

//go:linkname can_values_be_moved cmd/compile/internal/ssa.canValuesBeMoved
// can_values_be_moved checks if all values in a block can be safely moved to another block.
// This is necessary because during transformation, values from the inner conditional
// block are moved to the outer block. Values with side effects, memory operations,
// or phi nodes cannot be moved.
function can_values_be_moved(b: &Block) -> boolean {
    for v in b.values {
        if not can_value_be_moved(v) {
            return false
        }
    }
    return true
}

//go:linkname can_value_be_moved cmd/compile/internal/ssa.canValueBeMoved
// can_value_be_moved checks if a single value can be safely moved to another block.
// Returns false for values that have side effects, are memory operations, phi nodes,
// or nil checks, as moving these could change program semantics.
function can_value_be_moved(mutable v: &Value) -> boolean {
    if v.op == OP_PHI {
        return false
    }
    if v.type.is_memory() {
        return false
    }
    if v.op.has_side_effects() {
        return false
    }
    if opcode_table[v.op].nil_check {
        return false
    }
    if v.memory_arg() != nil {
        return false
    }
    return true
}

//go:linkname is_if_block cmd/compile/internal/ssa.isIfBlock
// is_if_block checks if a block is a conditional block that can participate in
// if-conversion. This includes all ARM64 conditional block kinds (EQ, NE, LT, etc.)
// and zero/non-zero test blocks (Z, NZ, ZW, NZW).
function is_if_block(b: &Block) -> boolean {
    when b.kind is {
        BLOCK_ARM64_EQ | BLOCK_ARM64_NE | BLOCK_ARM64_LT | BLOCK_ARM64_LE | BLOCK_ARM64_GT | BLOCK_ARM64_GE | BLOCK_ARM64_ULT | BLOCK_ARM64_ULE | BLOCK_ARM64_UGT | BLOCK_ARM64_UGE => {
            return is_comparison_operation(b.controls[0])
        }
        BLOCK_ARM64_Z | BLOCK_ARM64_NZ | BLOCK_ARM64_ZW | BLOCK_ARM64_NZW => {
            return true
        }
        _ => {
            return false
        }
    }
}

//go:linkname is_comparison_operation cmd/compile/internal/ssa.isComparisonOperation
// is_comparison_operation checks if a value represents a comparison operation
// that can be used in conditional execution. Also ensures the value has only
// one use to prevent unexpected side effects from transformation.
function is_comparison_operation(value: &Value) -> boolean {
    if value.uses != 1 {
        return false
    }
    when value.op is {
        OP_ARM64_CMP | OP_ARM64_CM_PCONST | OP_ARM64_CMN | OP_ARM64_CM_NCONST | OP_ARM64_CMPW | OP_ARM64_CMP_WCONST | OP_ARM64_CMNW | OP_ARM64_CMN_WCONST => {
            return true
        }
        _ => {
            return false
        }
    }
}

//go:linkname transform_nested_if_pattern cmd/compile/internal/ssa.transformNestedIfPattern
// transform_nested_if_pattern transforms a detected nested if pattern into a
// conditional comparison. This is the main transformation function that
// coordinates all the steps needed to convert the nested conditionals into
// a single conditional comparison instruction.
function transform_nested_if_pattern(outer_block: &Block, out_succ_index: integer, in_succ_index: integer) {
    clear_pattern_from_empty_plain_blocks(outer_block, out_succ_index)
    let inner_block = outer_block.succs[out_succ_index].block()
    transform_primary_comparison_value(outer_block)
    transform_dependent_comparison_value(inner_block)
    transform_to_conditional_comparison_value(outer_block, out_succ_index, in_succ_index)
    fix_comparison_with_constant(inner_block, out_succ_index)
    set_new_control_value(outer_block, inner_block, out_succ_index, in_succ_index)
    move_all_values(outer_block, inner_block)
    elim_nested_block(inner_block, in_succ_index)
}

//go:linkname clear_pattern_from_empty_plain_blocks cmd/compile/internal/ssa.clearPatternFromEmptyPlainBlocks
// clear_pattern_from_empty_plain_blocks removes all empty plain blocks from the
// detected pattern to simplify the control flow graph before transformation.
function clear_pattern_from_empty_plain_blocks(outer_block: &Block, out_succ_index: integer) {
    let inner_block = remove_empty_plain_block_chain(outer_block, out_succ_index)
    remove_empty_plain_block_chain(outer_block, out_succ_index ^ 1)
    remove_empty_plain_block_chain(inner_block, TRUE_CONDITION_SUCC_INDEX)
    remove_empty_plain_block_chain(inner_block, FALSE_CONDITION_SUCC_INDEX)
}

//go:linkname move_all_values cmd/compile/internal/ssa.moveAllValues
// move_all_values moves all values from the source block to the destination block.
// This is used to consolidate the computations from the inner conditional block
// into the outer block as part of the if-conversion process.
function move_all_values(mutable dest: &Block, mutable src: &Block) {
    for value in src.values {
        value.block = dest
        dest.values = dest.values.appending(value)
    }
    src.truncate_values(0)
}

//go:linkname elim_nested_block cmd/compile/internal/ssa.elimNestedBlock
// elim_nested_block eliminates a nested block that has been incorporated into
// the outer block through if-conversion. It removes the specified successor
// edge and updates phi nodes in the target block to remove the corresponding argument.
function elim_nested_block(mutable b: &Block, index: integer) {
    let removed_edge = b.succs[index ^ 1]
    let mutable not_both_met_block = removed_edge.block()
    let i = removed_edge.index()
    b.remove_succ(index ^ 1)
    not_both_met_block.remove_pred(i)
    for v in not_both_met_block.values {
        if v.op != OP_PHI {
            continue
        }
        not_both_met_block.remove_phi_arg(v, i)
    }
    b.func.invalidate_cfg()
    b.reset(BLOCK_PLAIN)
    b.likely = BRANCH_UNKNOWN
}

//go:linkname set_new_control_value cmd/compile/internal/ssa.setNewControlValue
// set_new_control_value sets the new control value for the transformed block
// based on the inner block's control value. It also updates the branch
// likelihood based on the original block's branch prediction.
function set_new_control_value(mutable outer_block: &Block, inner_block: &Block, out_succ_index: integer, in_succ_index: integer) {
    outer_block.reset_with_control(inner_block.kind, inner_block.controls[0])
    if not is_branch_likely_consistent_with_index(outer_block, out_succ_index) or not is_branch_likely_consistent_with_index(inner_block, in_succ_index) {
        outer_block.likely = BRANCH_UNKNOWN
    }
}

//go:linkname is_branch_likely_consistent_with_index cmd/compile/internal/ssa.isBranchLikelyConsistentWithIndex
// is_branch_likely_consistent_with_index checks if the branch likelihood matches the expected
// index. Returns true if the likelihood is consistent with the branch direction.
function is_branch_likely_consistent_with_index(b: &Block, index: integer) -> boolean {
    if index == TRUE_CONDITION_SUCC_INDEX and b.likely == BRANCH_LIKELY {
        return true
    } else if index == FALSE_CONDITION_SUCC_INDEX and b.likely == BRANCH_UNLIKELY {
        return true
    }
    return false
}

//go:linkname transform_primary_comparison_value cmd/compile/internal/ssa.transformPrimaryComparisonValue
// transform_primary_comparison_value transforms special block kinds (Z, NZ, ZW, NZW)
// into standard comparison operations. These block kinds test for zero/non-zero
// and need to be converted to explicit comparisons with zero for conditional execution.
function transform_primary_comparison_value(mutable block: &Block) {
    when block.kind is {
        BLOCK_ARM64_Z => {
            let arg0 = block.controls[0]
            let control_value = block.new_value1_i(arg0.pos, OP_ARM64_CM_PCONST, types::type_flags, 0, arg0)
            block.reset_with_control(BLOCK_ARM64_EQ, control_value)
        }
        BLOCK_ARM64_NZ => {
            let arg0 = block.controls[0]
            let control_value = block.new_value1_i(arg0.pos, OP_ARM64_CM_PCONST, types::type_flags, 0, arg0)
            block.reset_with_control(BLOCK_ARM64_NE, control_value)
        }
        BLOCK_ARM64_ZW => {
            let arg0 = block.controls[0]
            let control_value = block.new_value1_i(arg0.pos, OP_ARM64_CMP_WCONST, types::type_flags, 0, arg0)
            block.reset_with_control(BLOCK_ARM64_EQ, control_value)
        }
        BLOCK_ARM64_NZW => {
            let arg0 = block.controls[0]
            let control_value = block.new_value1_i(arg0.pos, OP_ARM64_CMP_WCONST, types::type_flags, 0, arg0)
            block.reset_with_control(BLOCK_ARM64_NE, control_value)
        }
        _ => {
            return
        }
    }
}

//go:linkname transform_dependent_comparison_value cmd/compile/internal/ssa.transformDependentComparisonValue
// transform_dependent_comparison_value transforms the comparison in the dependent
// (inner) block to prepare it for conditional execution. This involves converting
// constant comparisons to register comparisons and handling special block kinds.
function transform_dependent_comparison_value(mutable block: &Block) {
    let typ = &block.func.config.types
    when block.kind is {
        BLOCK_ARM64_EQ | BLOCK_ARM64_NE | BLOCK_ARM64_LT | BLOCK_ARM64_LE | BLOCK_ARM64_GT | BLOCK_ARM64_GE | BLOCK_ARM64_ULT | BLOCK_ARM64_ULE | BLOCK_ARM64_UGT | BLOCK_ARM64_UGE => {
            let mutable value = block.controls[0]
            when value.op is {
                OP_ARM64_CM_PCONST => {
                    let arg0 = value.args[0]
                    let aux_constant = aux_int_to_int64(value.aux_int)
                    value.reset(OP_ARM64_CMP)
                    let constant_value = block.func.const_val(OP_ARM64_MOV_DCONST, typ.u_int64, aux_constant, true)
                    value.add_arg2(arg0, constant_value)
                }
                OP_ARM64_CM_NCONST => {
                    let arg0 = value.args[0]
                    let aux_constant = aux_int_to_int64(value.aux_int)
                    value.reset(OP_ARM64_CMN)
                    let constant_value = block.func.const_val(OP_ARM64_MOV_DCONST, typ.u_int64, aux_constant, true)
                    value.add_arg2(arg0, constant_value)
                }
                OP_ARM64_CMP_WCONST => {
                    let arg0 = value.args[0]
                    let aux_constant = aux_int_to_int32(value.aux_int)
                    value.reset(OP_ARM64_CMPW)
                    let constant_value = block.func.const_val(OP_ARM64_MOV_DCONST, typ.u_int64, aux_constant as int64, true)
                    value.add_arg2(arg0, constant_value)
                }
                OP_ARM64_CMN_WCONST => {
                    let arg0 = value.args[0]
                    let aux_constant = aux_int_to_int32(value.aux_int)
                    value.reset(OP_ARM64_CMNW)
                    let constant_value = block.func.const_val(OP_ARM64_MOV_DCONST, typ.u_int64, aux_constant as int64, true)
                    value.add_arg2(arg0, constant_value)
                }
                _ => {
                    return
                }
            }
        }
        BLOCK_ARM64_Z => {
            let arg0 = block.controls[0]
            let arg1 = block.func.const_val(OP_ARM64_MOV_DCONST, typ.u_int64, 0, true)
            let comparison_value = block.new_value2(arg0.pos, OP_ARM64_CMP, types::type_flags, arg0, arg1)
            block.reset_with_control(BLOCK_ARM64_EQ, comparison_value)
        }
        BLOCK_ARM64_NZ => {
            let arg0 = block.controls[0]
            let arg1 = block.func.const_val(OP_ARM64_MOV_DCONST, typ.u_int64, 0, true)
            let comparison_value = block.new_value2(arg0.pos, OP_ARM64_CMP, types::type_flags, arg0, arg1)
            block.reset_with_control(BLOCK_ARM64_NE, comparison_value)
        }
        BLOCK_ARM64_ZW => {
            let arg0 = block.controls[0]
            let arg1 = block.func.const_val(OP_ARM64_MOV_DCONST, typ.u_int64, 0, true)
            let comparison_value = block.new_value2(arg0.pos, OP_ARM64_CMPW, types::type_flags, arg0, arg1)
            block.reset_with_control(BLOCK_ARM64_EQ, comparison_value)
        }
        BLOCK_ARM64_NZW => {
            let arg0 = block.controls[0]
            let arg1 = block.func.const_val(OP_ARM64_MOV_DCONST, typ.u_int64, 0, true)
            let comparison_value = block.new_value2(arg0.pos, OP_ARM64_CMPW, types::type_flags, arg0, arg1)
            block.reset_with_control(BLOCK_ARM64_NE, comparison_value)
        }
        _ => {
            panic("Wrong block kind")
        }
    }
}

//go:linkname fix_comparison_with_constant cmd/compile/internal/ssa.fixComparisonWithConstant
// fix_comparison_with_constant optimizes conditional comparisons by converting
// them to constant forms when one operand is a small constant. This generates
// more efficient CCMPconst/CCMNconst instructions.
function fix_comparison_with_constant(block: &Block, index: integer) {
    let get_imm64 = function(aux_int: int64) -> (uint8, boolean) {
        let imm = aux_int_to_int64(aux_int)
        if imm & ~0x1f == 0 {
            return (imm as uint8, true)
        }
        return (0, false)
    }
    let get_imm32 = function(aux_int: int64) -> (uint8, boolean) {
        let imm = aux_int_to_int32(aux_int)
        if imm & ~0x1f == 0 {
            return (imm as uint8, true)
        }
        return (0, false)
    }
    let try_convert_to_const_form = function(mutable value: &Value, new_op: Op, get_imm: (int64) -> (uint8, boolean)) {
        let mutable params = value.aux_arm64_conditional_params()
        let arg0 = value.args[0]
        let arg1 = value.args[1]
        let arg2 = value.args[2]
        if arg1.op == OP_ARM64_MOV_DCONST {
            {
                let (imm, ok) = get_imm(arg1.aux_int)
                if ok {
                    value.reset(new_op)
                    params.const_value_field = imm
                    params.ind = true
                    value.aux_int = arm64_conditional_params_to_aux_int(params)
                    value.add_arg2(arg0, arg2)
                    return
                }
            }
        }
        if arg0.op == OP_ARM64_MOV_DCONST {
            {
                let (imm, ok) = get_imm(arg0.aux_int)
                if ok {
                    value.reset(new_op)
                    invert_conditions_in_block(block, &params, index)
                    params.const_value_field = imm
                    params.ind = true
                    value.aux_int = arm64_conditional_params_to_aux_int(params)
                    value.add_arg2(arg1, arg2)
                    return
                }
            }
        }
    }
    let control_value = block.controls[0]
    when control_value.op is {
        OP_ARM64_CCMP => {
            try_convert_to_const_form(control_value, OP_ARM64_CCM_PCONST, get_imm64)
        }
        OP_ARM64_CCMN => {
            try_convert_to_const_form(control_value, OP_ARM64_CCM_NCONST, get_imm64)
        }
        OP_ARM64_CCMPW => {
            try_convert_to_const_form(control_value, OP_ARM64_CCMP_WCONST, get_imm32)
        }
        OP_ARM64_CCMNW => {
            try_convert_to_const_form(control_value, OP_ARM64_CCMN_WCONST, get_imm32)
        }
        _ => {
            return
        }
    }
}

//go:linkname invert_conditions_in_block cmd/compile/internal/ssa.invertConditionsInBlock
// invert_conditions_in_block inverts the condition in a block and returns updated
// conditional parameters. This is used when swapping operands in constant
// optimizations to maintain correct semantics.
function invert_conditions_in_block(mutable block: &Block, mutable params: &Arm64ConditionalParams, index: integer) {
    let mutable invert_kind = invert_block_kind(block.kind)
    block.kind = invert_kind
    if index == FALSE_CONDITION_SUCC_INDEX {
        invert_kind = negate_block_kind(invert_kind)
    }
    params.nzcv_field = nzcv_by_block_kind(invert_kind)
}

//go:linkname transform_to_conditional_comparison_value cmd/compile/internal/ssa.transformToConditionalComparisonValue
// transform_to_conditional_comparison_value transforms the comparison operations
// to conditional comparison operations (CCMP/CCMN). This is the core transformation
// that creates the conditional execution pattern by combining the outer and inner
// conditions into a single conditional comparison instruction.
function transform_to_conditional_comparison_value(mutable outer_block: &Block, mutable out_succ_index: integer, in_succ_index: integer) {
    let inner_block = outer_block.succs[out_succ_index].block()
    if out_succ_index != in_succ_index {
        outer_block.kind = negate_block_kind(outer_block.kind)
        outer_block.swap_successors()
        out_succ_index ^= 1
    }
    let outer_control = outer_block.controls[0]
    let mutable outer_kind = outer_block.kind
    let mutable inner_control = inner_block.controls[0]
    let mutable inner_kind = inner_block.kind
    if out_succ_index == FALSE_CONDITION_SUCC_INDEX {
        outer_kind = negate_block_kind(outer_kind)
        inner_kind = negate_block_kind(inner_kind)
    }
    let params = create_conditional_params_by_block_kind(outer_kind, inner_kind)
    inner_control.add_arg(outer_control)
    inner_control.op = transform_op_to_conditional_comparison_operation(inner_control.op)
    inner_control.aux_int = arm64_conditional_params_to_aux_int(params)
}

//go:linkname transform_op_to_conditional_comparison_operation cmd/compile/internal/ssa.transformOpToConditionalComparisonOperation
// transform_op_to_conditional_comparison_operation maps standard comparison operations
// to their conditional comparison counterparts (e.g., CMP -> CCMP, CMN -> CCMN).
function transform_op_to_conditional_comparison_operation(op: Op) -> Op {
    when op is {
        OP_ARM64_CMP => {
            return OP_ARM64_CCMP
        }
        OP_ARM64_CMN => {
            return OP_ARM64_CCMN
        }
        OP_ARM64_CM_PCONST => {
            return OP_ARM64_CCM_PCONST
        }
        OP_ARM64_CM_NCONST => {
            return OP_ARM64_CCM_NCONST
        }
        OP_ARM64_CMPW => {
            return OP_ARM64_CCMPW
        }
        OP_ARM64_CMNW => {
            return OP_ARM64_CCMNW
        }
        OP_ARM64_CMP_WCONST => {
            return OP_ARM64_CCMP_WCONST
        }
        OP_ARM64_CMN_WCONST => {
            return OP_ARM64_CCMN_WCONST
        }
        _ => {
            panic("Incorrect operation")
        }
    }
}

//go:linkname create_conditional_params_by_block_kind cmd/compile/internal/ssa.createConditionalParamsByBlockKind
// create_conditional_params_by_block_kind constructs conditional parameters for ARM64 conditional instructions.
// It combines two block kinds:
// - outerKind specifies the main condition (e.g., LT, GT) to be evaluated.
// - innerKind determines the NZCV flag pattern to be used when the main condition is FALSE.
// The resulting parameters are typically used by conditional comparison operations (CCMP, CCMN).
function create_conditional_params_by_block_kind(outer_kind: BlockKind, inner_kind: BlockKind) -> Arm64ConditionalParams {
    let cond = cond_by_block_kind(outer_kind)
    let nzcv = nzcv_by_block_kind(inner_kind)
    return arm64_conditional_params_aux_int(cond, nzcv)
}

//go:linkname cond_by_block_kind cmd/compile/internal/ssa.condByBlockKind
// cond_by_block_kind maps block kinds to their corresponding condition codes
// for ARM64 conditional execution.
function cond_by_block_kind(kind: BlockKind) -> Op {
    when kind is {
        BLOCK_ARM64_EQ => {
            return OP_ARM64_EQUAL
        }
        BLOCK_ARM64_NE => {
            return OP_ARM64_NOT_EQUAL
        }
        BLOCK_ARM64_LT => {
            return OP_ARM64_LESS_THAN
        }
        BLOCK_ARM64_LE => {
            return OP_ARM64_LESS_EQUAL
        }
        BLOCK_ARM64_GT => {
            return OP_ARM64_GREATER_THAN
        }
        BLOCK_ARM64_GE => {
            return OP_ARM64_GREATER_EQUAL
        }
        BLOCK_ARM64_ULT => {
            return OP_ARM64_LESS_THAN_U
        }
        BLOCK_ARM64_ULE => {
            return OP_ARM64_LESS_EQUAL_U
        }
        BLOCK_ARM64_UGT => {
            return OP_ARM64_GREATER_THAN_U
        }
        BLOCK_ARM64_UGE => {
            return OP_ARM64_GREATER_EQUAL_U
        }
        _ => {
            panic("Incorrect kind of Block")
        }
    }
}

//go:linkname nzcv_by_block_kind cmd/compile/internal/ssa.nzcvByBlockKind
// nzcv_by_block_kind returns NZCV flags encoding the *logical opposite* of the specified block condition.
// The returned flags represent the processor state to be used when the primary comparison condition
// evaluates to false.
// Each case constructs the flag pattern for the inverse condition:
// EQ -> NE, LT -> GE, GT -> LE, etc.
function nzcv_by_block_kind(kind: BlockKind) -> uint8 {
    when kind is {
        BLOCK_ARM64_EQ => {
            return pack_nzcv(false, false, false, false)
        }
        BLOCK_ARM64_NE => {
            return pack_nzcv(false, true, false, false)
        }
        BLOCK_ARM64_LT => {
            return pack_nzcv(false, false, false, false)
        }
        BLOCK_ARM64_LE => {
            return pack_nzcv(false, false, false, false)
        }
        BLOCK_ARM64_GT => {
            return pack_nzcv(false, true, false, false)
        }
        BLOCK_ARM64_GE => {
            return pack_nzcv(false, false, false, true)
        }
        BLOCK_ARM64_ULT => {
            return pack_nzcv(false, false, true, false)
        }
        BLOCK_ARM64_ULE => {
            return pack_nzcv(false, false, true, false)
        }
        BLOCK_ARM64_UGT => {
            return pack_nzcv(false, false, false, false)
        }
        BLOCK_ARM64_UGE => {
            return pack_nzcv(false, false, false, false)
        }
        _ => {
            panic("Incorrect kind of Block")
        }
    }
}

//go:linkname pack_nzcv cmd/compile/internal/ssa.packNZCV
// pack_nzcv packs boolean condition flags into a single byte representing
// the ARM64 NZCV condition flags: Negative, Zero, Carry, Overflow.
function pack_nzcv(n: boolean, z: boolean, c: boolean, v: boolean) -> uint8 {
    let mutable nzcv_flags: uint8 = 0
    if n {
        nzcv_flags |= 1 << 3
    }
    if z {
        nzcv_flags |= 1 << 2
    }
    if c {
        nzcv_flags |= 1 << 1
    }
    if v {
        nzcv_flags |= 1
    }
    return nzcv_flags
}

//go:linkname negate_block_kind cmd/compile/internal/ssa.negateBlockKind
// negate_block_kind returns the logical negation of a block kind
// (e.g., EQ becomes NE, LT becomes GE).
function negate_block_kind(kind: BlockKind) -> BlockKind {
    when kind is {
        BLOCK_ARM64_EQ => {
            return BLOCK_ARM64_NE
        }
        BLOCK_ARM64_NE => {
            return BLOCK_ARM64_EQ
        }
        BLOCK_ARM64_LT => {
            return BLOCK_ARM64_GE
        }
        BLOCK_ARM64_LE => {
            return BLOCK_ARM64_GT
        }
        BLOCK_ARM64_GT => {
            return BLOCK_ARM64_LE
        }
        BLOCK_ARM64_GE => {
            return BLOCK_ARM64_LT
        }
        BLOCK_ARM64_ULT => {
            return BLOCK_ARM64_UGE
        }
        BLOCK_ARM64_ULE => {
            return BLOCK_ARM64_UGT
        }
        BLOCK_ARM64_UGT => {
            return BLOCK_ARM64_ULE
        }
        BLOCK_ARM64_UGE => {
            return BLOCK_ARM64_ULT
        }
        _ => {
            panic("Incorrect kind of Block")
        }
    }
}

//go:linkname invert_block_kind cmd/compile/internal/ssa.invertBlockKind
// invert_block_kind inverts the operands of a comparison block kind
// (e.g., LT becomes GT, LE becomes GE).
function invert_block_kind(kind: BlockKind) -> BlockKind {
    when kind is {
        BLOCK_ARM64_EQ => {
            return BLOCK_ARM64_EQ
        }
        BLOCK_ARM64_NE => {
            return BLOCK_ARM64_NE
        }
        BLOCK_ARM64_LT => {
            return BLOCK_ARM64_GT
        }
        BLOCK_ARM64_LE => {
            return BLOCK_ARM64_GE
        }
        BLOCK_ARM64_GT => {
            return BLOCK_ARM64_LT
        }
        BLOCK_ARM64_GE => {
            return BLOCK_ARM64_LE
        }
        BLOCK_ARM64_ULT => {
            return BLOCK_ARM64_UGT
        }
        BLOCK_ARM64_ULE => {
            return BLOCK_ARM64_UGE
        }
        BLOCK_ARM64_UGT => {
            return BLOCK_ARM64_ULT
        }
        BLOCK_ARM64_UGE => {
            return BLOCK_ARM64_ULE
        }
        _ => {
            panic("Incorrect kind of Block")
        }
    }
}
