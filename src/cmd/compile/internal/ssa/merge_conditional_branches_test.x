// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/merge_conditional_branches_test.go
module ssa

import cmd.compile.internal.types
import testing
import unsafe as _

//go:linkname arm64_lt cmd/compile/internal/ssa.ARM64Lt
// arm64_lt specifies BlockARM64LT
export function arm64_lt(cond: string, sub: string, alt: string) -> Ctrl {
    return Ctrl { kind: BLOCK_ARM64_LT, control: cond, succs: [sub, alt] }
}

//go:linkname arm64_gt cmd/compile/internal/ssa.ARM64Gt
// arm64_gt specifies BlockARM64GT
export function arm64_gt(cond: string, sub: string, alt: string) -> Ctrl {
    return Ctrl { kind: BLOCK_ARM64_GT, control: cond, succs: [sub, alt] }
}

//go:linkname arm64_ne cmd/compile/internal/ssa.ARM64Ne
// arm64_ne specifies BlockARM64NE
export function arm64_ne(cond: string, sub: string, alt: string) -> Ctrl {
    return Ctrl { kind: BLOCK_ARM64_NE, control: cond, succs: [sub, alt] }
}

//go:linkname arm64_eq cmd/compile/internal/ssa.ARM64Eq
// arm64_eq specifies BlockARM64EQ
export function arm64_eq(cond: string, sub: string, alt: string) -> Ctrl {
    return Ctrl { kind: BLOCK_ARM64_EQ, control: cond, succs: [sub, alt] }
}

//go:linkname is_new_condition_correct cmd/compile/internal/ssa.isNewConditionCorrect
// is_new_condition_correct verifies that a block has been correctly transformed
// to use conditional comparison (CCMP) with the expected parameters.
// It checks:
// - The block kind is BlockARM64LT (less than condition)
// - The control operation is OpARM64CCMPconst (conditional comparison with constant)
// - The condition code is OpARM64GreaterThan
// - The NZCV flags are set to 1
// - The constant value being compared is 4
// Returns true if all conditions match the expected transformation pattern
function is_new_condition_correct(b: &Block) -> boolean {
    if b.kind != BLOCK_ARM64_LT {
        return false
    }
    let mutable v = b.controls[0]
    if v.op != OP_ARM64_CCM_PCONST {
        return false
    }
    let params = v.aux_arm64_conditional_params()
    if params.cond() != OP_ARM64_GREATER_THAN {
        return false
    }
    if params.nzcv() != 1 {
        return false
    }
    {
        let (imm, ok) = params.const_value()
        if not ok or imm != 4 {
            return false
        }
    }
    return true
}

//go:linkname contains_op_arm64_ccmp cmd/compile/internal/ssa.containsOpARM64CCMP
// contains_op_arm64_ccmp checks if a block contains any ARM64 conditional comparison
// operations (CCMP or CCMPconst). This is used in tests to verify that the
// if-conversion optimization successfully generated conditional comparison
// instructions or to ensure they were not generated when inappropriate.
function contains_op_arm64_ccmp(b: &Block) -> boolean {
    for v in b.values {
        if v.op == OP_ARM64_CCMP or v.op == OP_ARM64_CCM_PCONST {
            return true
        }
    }
    return false
}

//go:linkname test_merge_conditional_branches_without_pointers cmd/compile/internal/ssa.TestMergeConditionalBranchesWithoutPointers
// test_merge_conditional_branches_without_pointers tests the if-conversion optimization
// on a simple case of logical AND (cond1 && cond2) without pointer operations.
// The test verifies that:
// - The optimization correctly transforms nested conditionals into CCMP instructions
// - The block structure is properly simplified (inner block becomes plain and empty)
// - The resulting control flow uses conditional comparison with correct parameters
// - No important blocks are accidentally deleted during transformation
// This represents the ideal case where the optimization should apply successfully.
export function test_merge_conditional_branches_without_pointers(mutable t: &testing::T) {
    t.run("arm64", function(mutable t: &testing::T) {
        let mutable c = test_config_arch(t, "arm64")
        let int_type = c.config.types.int64
        let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("a", OP_ARG, int_type, 0, c.temp(int_type)), valu("b", OP_ARG, int_type, 1, c.temp(int_type)), valu("cond1", OP_ARM64_CM_PCONST, types::type_flags, 1, nil, "a"), arm64_gt("cond1", "second_comparison", "ret_false")), bloc("second_comparison", valu("cond2", OP_ARM64_CM_PCONST, types::type_flags, 4, nil, "b"), arm64_lt("cond2", "ret_false", "ret_true")), bloc("ret_true", valu("const1", OP_ARM64_MOV_DCONST, int_type, 1, nil), valu("true_result", OP_MAKE_RESULT, types::type_mem, 0, nil, "const1", "mem"), ret("true_result")), bloc("ret_false", valu("const0", OP_ARM64_MOV_DCONST, int_type, 0, nil), valu("false_result", OP_MAKE_RESULT, types::type_mem, 0, nil, "const0", "mem"), ret("false_result")))
        check_func(fun.f)
        merge_conditional_branches(fun.f)
        check_func(fun.f)
        if fun.blocks.length() != 4 {
            t.errorf("Important block was deleted")
        }
        let entry_block = fun.blocks["entry"]
        let second_block = fun.blocks["second_comparison"]
        if second_block.kind != BLOCK_PLAIN or second_block.values.length() != 0 {
            t.errorf("Block with second condition wasn't cleaned")
        }
        if not is_new_condition_correct(entry_block) {
            t.errorf("Entry block doesn't contain CCMP opertation")
        }
    })
}

//go:linkname test_no_ccmp_with_pointer_and_memory_load cmd/compile/internal/ssa.TestNoCCMPWithPointerAndMemoryLoad
// Test that pointer comparison with memory load doesn't generate CCMP
export function test_no_ccmp_with_pointer_and_memory_load(mutable t: &testing::T) {
    t.run("arm64", function(mutable t: &testing::T) {
        let mutable c = test_config_arch(t, "arm64")
        let int_type = c.config.types.int64
        let ptr_type = c.config.types.byte_ptr
        let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("ptr", OP_ARG, ptr_type, 0, c.temp(ptr_type)), valu("cond1", OP_ARM64_CM_PCONST, types::type_flags, 0, nil, "ptr"), arm64_ne("cond1", "second_comparison", "ret_false")), bloc("second_comparison", valu("load", OP_LOAD, int_type, 0, nil, "ptr", "mem"), valu("cond2", OP_ARM64_CM_PCONST, types::type_flags, 3, nil, "load"), arm64_eq("cond2", "ret_true", "ret_false")), bloc("ret_true", valu("const1", OP_ARM64_MOV_DCONST, int_type, 1, nil), valu("true_result", OP_MAKE_RESULT, types::type_mem, 0, nil, "const1", "mem"), ret("true_result")), bloc("ret_false", valu("const0", OP_ARM64_MOV_DCONST, int_type, 0, nil), valu("false_result", OP_MAKE_RESULT, types::type_mem, 0, nil, "const0", "mem"), ret("false_result")))
        check_func(fun.f)
        merge_conditional_branches(fun.f)
        check_func(fun.f)
        if fun.blocks["second_comparison"] == nil {
            t.errorf("Second comparison block was incorrectly removed")
        }
        let entry_block = fun.blocks["entry"]
        let second_block = fun.blocks["second_comparison"]
        if contains_op_arm64_ccmp(entry_block) {
            t.errorf("Entry block contains CCMP operation, but shouldn't due to memory load")
        }
        let mutable has_load = false
        for v in second_block.values {
            if v.op == OP_LOAD {
                has_load = true
                break
            }
        }
        if not has_load {
            t.errorf("Second comparison block should contain load operation")
        }
        if second_block.kind == BLOCK_PLAIN {
            t.errorf("Block with memory load was incorrectly cleaned")
        }
    })
}
