// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/poset_test.go
module ssa

import fmt
import testing
import unsafe as _

export const SET_ORDER = "SetOrder"

export const SET_ORDER_FAIL = "SetOrder_Fail"

export const SET_ORDER_OR_EQUAL = "SetOrderOrEqual"

export const SET_ORDER_OR_EQUAL_FAIL = "SetOrderOrEqual_Fail"

export const ORDERED = "Ordered"

export const ORDERED_FAIL = "Ordered_Fail"

export const ORDERED_OR_EQUAL = "OrderedOrEqual"

export const ORDERED_OR_EQUAL_FAIL = "OrderedOrEqual_Fail"

export const SET_EQUAL = "SetEqual"

export const SET_EQUAL_FAIL = "SetEqual_Fail"

export const EQUAL = "Equal"

export const EQUAL_FAIL = "Equal_Fail"

export const SET_NON_EQUAL = "SetNonEqual"

export const SET_NON_EQUAL_FAIL = "SetNonEqual_Fail"

export const NON_EQUAL = "NonEqual"

export const NON_EQUAL_FAIL = "NonEqual_Fail"

export const CHECKPOINT = "Checkpoint"

export const UNDO = "Undo"

struct PosetTestOp {
    typ: string,
    a: integer,
    b: integer,
}

function vconst(i: integer) -> integer {
    if i < -128 or i >= 128 {
        panic("invalid const")
    }
    return 1000 + 128 + i
}

//go:linkname test_poset_ops cmd/compile/internal/ssa.testPosetOps
function test_poset_ops(mutable t: &testing::T, unsigned: boolean, ops: [PosetTestOp]) {
    let mutable v: [&Value; 1512] = ([&Value; 1512])::zero()
    for i in 0..<v.length() {
        v[i] = &Value {}
        v[i].id = i as ID
        if i >= 1000 and i < 1256 {
            v[i].op = OP_CONST64
            v[i].aux_int = (i - 1000 - 128) as int64
        }
    }
    let mutable po = new_poset()
    po.set_unsigned(unsigned)
    for (idx, op) in ops {
        t.logf("op%d%v", idx, op)
        when op.typ is {
            SET_ORDER => {
                if not po.set_order(v[op.a], v[op.b]) {
                    t.errorf("FAILED: op%d%v failed", idx, op)
                }
            }
            SET_ORDER_FAIL => {
                if po.set_order(v[op.a], v[op.b]) {
                    t.errorf("FAILED: op%d%v passed", idx, op)
                }
            }
            SET_ORDER_OR_EQUAL => {
                if not po.set_order_or_equal(v[op.a], v[op.b]) {
                    t.errorf("FAILED: op%d%v failed", idx, op)
                }
            }
            SET_ORDER_OR_EQUAL_FAIL => {
                if po.set_order_or_equal(v[op.a], v[op.b]) {
                    t.errorf("FAILED: op%d%v passed", idx, op)
                }
            }
            ORDERED => {
                if not po.ordered(v[op.a], v[op.b]) {
                    t.errorf("FAILED: op%d%v failed", idx, op)
                }
            }
            ORDERED_FAIL => {
                if po.ordered(v[op.a], v[op.b]) {
                    t.errorf("FAILED: op%d%v passed", idx, op)
                }
            }
            ORDERED_OR_EQUAL => {
                if not po.ordered_or_equal(v[op.a], v[op.b]) {
                    t.errorf("FAILED: op%d%v failed", idx, op)
                }
            }
            ORDERED_OR_EQUAL_FAIL => {
                if po.ordered_or_equal(v[op.a], v[op.b]) {
                    t.errorf("FAILED: op%d%v passed", idx, op)
                }
            }
            SET_EQUAL => {
                if not po.set_equal(v[op.a], v[op.b]) {
                    t.errorf("FAILED: op%d%v failed", idx, op)
                }
            }
            SET_EQUAL_FAIL => {
                if po.set_equal(v[op.a], v[op.b]) {
                    t.errorf("FAILED: op%d%v passed", idx, op)
                }
            }
            EQUAL => {
                if not po.equal(v[op.a], v[op.b]) {
                    t.errorf("FAILED: op%d%v failed", idx, op)
                }
            }
            EQUAL_FAIL => {
                if po.equal(v[op.a], v[op.b]) {
                    t.errorf("FAILED: op%d%v passed", idx, op)
                }
            }
            SET_NON_EQUAL => {
                if not po.set_non_equal(v[op.a], v[op.b]) {
                    t.errorf("FAILED: op%d%v failed", idx, op)
                }
            }
            SET_NON_EQUAL_FAIL => {
                if po.set_non_equal(v[op.a], v[op.b]) {
                    t.errorf("FAILED: op%d%v passed", idx, op)
                }
            }
            NON_EQUAL => {
                if not po.non_equal(v[op.a], v[op.b]) {
                    t.errorf("FAILED: op%d%v failed", idx, op)
                }
            }
            NON_EQUAL_FAIL => {
                if po.non_equal(v[op.a], v[op.b]) {
                    t.errorf("FAILED: op%d%v passed", idx, op)
                }
            }
            CHECKPOINT => {
                po.checkpoint()
            }
            UNDO => {
                t.log("Undo stack", po.undo_field)
                po.undo()
            }
            _ => {
                panic("unimplemented")
            }
        }
        if false {
            po.dot_dump(fmt::sprintf("op%d.dot", idx), fmt::sprintf("Last op: %v", op))
        }
        po.check_integrity()
    }
    {
        let err = po.check_empty()
        if err != nil {
            t.error(err)
        }
    }
}

//go:linkname test_poset cmd/compile/internal/ssa.TestPoset
export function test_poset(t: &testing::T) {
    test_poset_ops(t, false, [
        PosetTestOp { typ: ORDERED_FAIL, a: 123, b: 124 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_ORDER, a: 100, b: 101 },
        PosetTestOp { typ: ORDERED, a: 100, b: 101 },
        PosetTestOp { typ: ORDERED_FAIL, a: 101, b: 100 },
        PosetTestOp { typ: SET_ORDER_FAIL, a: 101, b: 100 },
        PosetTestOp { typ: SET_ORDER, a: 100, b: 101 },
        PosetTestOp { typ: NON_EQUAL, a: 100, b: 101 },
        PosetTestOp { typ: NON_EQUAL, a: 101, b: 100 },
        PosetTestOp { typ: SET_EQUAL_FAIL, a: 100, b: 101 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 4, b: 7 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 4, b: 7 },
        PosetTestOp { typ: SET_ORDER, a: 7, b: 12 }, PosetTestOp { typ: ORDERED, a: 7, b: 12 },
        PosetTestOp { typ: ORDERED, a: 4, b: 12 }, PosetTestOp { typ: ORDERED_FAIL, a: 12, b: 4 },
        PosetTestOp { typ: NON_EQUAL, a: 4, b: 12 }, PosetTestOp { typ: NON_EQUAL, a: 12, b: 4 },
        PosetTestOp { typ: NON_EQUAL_FAIL, a: 4, b: 100 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 4, b: 12 },
        PosetTestOp { typ: ORDERED_OR_EQUAL_FAIL, a: 12, b: 4 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 4, b: 7 },
        PosetTestOp { typ: ORDERED_OR_EQUAL_FAIL, a: 7, b: 4 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 }, PosetTestOp { typ: SET_ORDER, a: 1, b: 4 },
        PosetTestOp { typ: ORDERED, a: 1, b: 4 }, PosetTestOp { typ: ORDERED, a: 1, b: 12 },
        PosetTestOp { typ: ORDERED_FAIL, a: 12, b: 1 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 }, PosetTestOp { typ: SET_ORDER, a: 6, b: 7 },
        PosetTestOp { typ: ORDERED, a: 6, b: 7 }, PosetTestOp { typ: ORDERED, a: 6, b: 12 },
        PosetTestOp { typ: SET_ORDER_FAIL, a: 7, b: 4 },
        PosetTestOp { typ: SET_ORDER_FAIL, a: 7, b: 6 },
        PosetTestOp { typ: SET_ORDER_FAIL, a: 7, b: 1 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 }, PosetTestOp { typ: ORDERED_FAIL, a: 1, b: 6 },
        PosetTestOp { typ: SET_ORDER, a: 1, b: 6 }, PosetTestOp { typ: ORDERED, a: 1, b: 6 },
        PosetTestOp { typ: SET_ORDER_FAIL, a: 6, b: 1 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 }, PosetTestOp { typ: ORDERED_FAIL, a: 4, b: 6 },
        PosetTestOp { typ: ORDERED_FAIL, a: 4, b: 7 }, PosetTestOp { typ: SET_ORDER, a: 4, b: 6 },
        PosetTestOp { typ: ORDERED, a: 4, b: 6 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 4, b: 6 },
        PosetTestOp { typ: ORDERED, a: 4, b: 7 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 4, b: 7 },
        PosetTestOp { typ: SET_ORDER_FAIL, a: 6, b: 4 },
        PosetTestOp { typ: ORDERED_FAIL, a: 7, b: 6 },
        PosetTestOp { typ: ORDERED_FAIL, a: 7, b: 4 },
        PosetTestOp { typ: ORDERED_OR_EQUAL_FAIL, a: 7, b: 6 },
        PosetTestOp { typ: ORDERED_OR_EQUAL_FAIL, a: 7, b: 4 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: ORDERED_FAIL, a: 6, b: 101 },
        PosetTestOp { typ: SET_ORDER, a: 6, b: 101 }, PosetTestOp { typ: ORDERED, a: 6, b: 101 },
        PosetTestOp { typ: ORDERED, a: 1, b: 101 }, PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: ORDERED_FAIL, a: 6, b: 100 },
        PosetTestOp { typ: SET_ORDER, a: 6, b: 100 }, PosetTestOp { typ: ORDERED, a: 1, b: 100 },
        PosetTestOp { typ: ORDERED, a: 100, b: 101 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: ORDERED, a: 100, b: 101 },
        PosetTestOp { typ: ORDERED_FAIL, a: 6, b: 100 },
        PosetTestOp { typ: ORDERED, a: 6, b: 101 }, PosetTestOp { typ: ORDERED, a: 1, b: 101 },
        PosetTestOp { typ: UNDO, a: 0, b: 0 }, PosetTestOp { typ: ORDERED_FAIL, a: 1, b: 100 },
        PosetTestOp { typ: ORDERED_FAIL, a: 1, b: 101 },
        PosetTestOp { typ: ORDERED_FAIL, a: 6, b: 100 },
        PosetTestOp { typ: ORDERED_FAIL, a: 6, b: 101 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 }, PosetTestOp { typ: ORDERED, a: 100, b: 101 },
        PosetTestOp { typ: SET_ORDER, a: 6, b: 100 }, PosetTestOp { typ: ORDERED, a: 6, b: 100 },
        PosetTestOp { typ: ORDERED, a: 6, b: 101 }, PosetTestOp { typ: ORDERED, a: 1, b: 101 },
        PosetTestOp { typ: UNDO, a: 0, b: 0 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: ORDERED, a: 1, b: 6 }, PosetTestOp { typ: ORDERED, a: 4, b: 12 },
        PosetTestOp { typ: ORDERED_FAIL, a: 4, b: 6 },
        PosetTestOp { typ: SET_ORDER_FAIL, a: 6, b: 1 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: UNDO, a: 0, b: 0 }, PosetTestOp { typ: ORDERED, a: 1, b: 12 },
        PosetTestOp { typ: ORDERED, a: 7, b: 12 }, PosetTestOp { typ: ORDERED_FAIL, a: 1, b: 6 },
        PosetTestOp { typ: ORDERED_FAIL, a: 6, b: 7 },
        PosetTestOp { typ: ORDERED, a: 100, b: 101 },
        PosetTestOp { typ: ORDERED_FAIL, a: 1, b: 101 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: ORDERED_FAIL, a: 1, b: 12 },
        PosetTestOp { typ: ORDERED_FAIL, a: 1, b: 4 }, PosetTestOp { typ: ORDERED, a: 4, b: 12 },
        PosetTestOp { typ: ORDERED, a: 100, b: 101 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: ORDERED_FAIL, a: 4, b: 7 },
        PosetTestOp { typ: ORDERED_FAIL, a: 7, b: 12 },
        PosetTestOp { typ: ORDERED, a: 100, b: 101 }, PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_ORDER, a: 101, b: 102 },
        PosetTestOp { typ: SET_ORDER, a: 102, b: 105 },
        PosetTestOp { typ: SET_ORDER, a: 102, b: 106 },
        PosetTestOp { typ: SET_ORDER, a: 106, b: 107 }, PosetTestOp { typ: SET_ORDER, a: 1, b: 2 },
        PosetTestOp { typ: SET_ORDER, a: 2, b: 5 }, PosetTestOp { typ: SET_ORDER, a: 2, b: 6 },
        PosetTestOp { typ: SET_EQUAL_FAIL, a: 1, b: 6 },
        PosetTestOp { typ: SET_EQUAL_FAIL, a: 107, b: 102 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 }, PosetTestOp { typ: SET_EQUAL, a: 2, b: 102 },
        PosetTestOp { typ: EQUAL, a: 2, b: 102 }, PosetTestOp { typ: SET_EQUAL, a: 2, b: 102 },
        PosetTestOp { typ: SET_NON_EQUAL_FAIL, a: 2, b: 102 },
        PosetTestOp { typ: ORDERED, a: 1, b: 107 }, PosetTestOp { typ: ORDERED, a: 101, b: 6 },
        PosetTestOp { typ: ORDERED, a: 101, b: 105 }, PosetTestOp { typ: ORDERED, a: 2, b: 106 },
        PosetTestOp { typ: ORDERED, a: 102, b: 6 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: EQUAL_FAIL, a: 2, b: 102 },
        PosetTestOp { typ: ORDERED_FAIL, a: 2, b: 102 },
        PosetTestOp { typ: ORDERED_FAIL, a: 1, b: 107 },
        PosetTestOp { typ: ORDERED_FAIL, a: 101, b: 6 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 }, PosetTestOp { typ: SET_EQUAL, a: 2, b: 100 },
        PosetTestOp { typ: ORDERED, a: 1, b: 107 }, PosetTestOp { typ: ORDERED, a: 100, b: 6 },
        PosetTestOp { typ: UNDO, a: 0, b: 0 }, PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_EQUAL, a: 2, b: 400 }, PosetTestOp { typ: SET_EQUAL, a: 401, b: 2 },
        PosetTestOp { typ: EQUAL, a: 400, b: 401 }, PosetTestOp { typ: ORDERED, a: 1, b: 400 },
        PosetTestOp { typ: ORDERED, a: 400, b: 6 }, PosetTestOp { typ: ORDERED, a: 1, b: 401 },
        PosetTestOp { typ: ORDERED, a: 401, b: 6 },
        PosetTestOp { typ: ORDERED_FAIL, a: 2, b: 401 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_EQUAL, a: 500, b: 501 },
        PosetTestOp { typ: SET_EQUAL, a: 102, b: 501 }, PosetTestOp { typ: EQUAL, a: 500, b: 102 },
        PosetTestOp { typ: ORDERED, a: 501, b: 106 }, PosetTestOp { typ: ORDERED, a: 100, b: 500 },
        PosetTestOp { typ: SET_EQUAL, a: 500, b: 501 },
        PosetTestOp { typ: ORDERED_FAIL, a: 500, b: 501 },
        PosetTestOp { typ: ORDERED_FAIL, a: 102, b: 501 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_NON_EQUAL, a: 600, b: 601 },
        PosetTestOp { typ: NON_EQUAL, a: 600, b: 601 },
        PosetTestOp { typ: SET_NON_EQUAL, a: 601, b: 602 },
        PosetTestOp { typ: NON_EQUAL, a: 601, b: 602 },
        PosetTestOp { typ: NON_EQUAL_FAIL, a: 600, b: 602 },
        PosetTestOp { typ: SET_EQUAL_FAIL, a: 601, b: 602 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: UNDO, a: 0, b: 0 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: UNDO, a: 0, b: 0 }
    ])
}

//go:linkname test_poset_strict cmd/compile/internal/ssa.TestPosetStrict
export function test_poset_strict(t: &testing::T) {
    test_poset_ops(t, false, [
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_NON_EQUAL, a: 20, b: 30 },
        PosetTestOp { typ: SET_ORDER, a: 10, b: 20 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 20, b: 30 },
        PosetTestOp { typ: SET_ORDER, a: 30, b: 40 }, PosetTestOp { typ: ORDERED, a: 10, b: 30 },
        PosetTestOp { typ: ORDERED, a: 20, b: 30 }, PosetTestOp { typ: ORDERED, a: 10, b: 40 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 10, b: 30 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 20, b: 30 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 10, b: 40 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 }, PosetTestOp { typ: SET_ORDER, a: 10, b: 20 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 20, b: 30 },
        PosetTestOp { typ: SET_ORDER, a: 30, b: 40 }, PosetTestOp { typ: ORDERED, a: 10, b: 30 },
        PosetTestOp { typ: ORDERED_FAIL, a: 20, b: 30 },
        PosetTestOp { typ: ORDERED, a: 10, b: 40 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 10, b: 30 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 20, b: 30 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 10, b: 40 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_NON_EQUAL, a: 20, b: 30 },
        PosetTestOp { typ: ORDERED, a: 10, b: 30 }, PosetTestOp { typ: ORDERED, a: 20, b: 30 },
        PosetTestOp { typ: ORDERED, a: 10, b: 40 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 10, b: 30 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 20, b: 30 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 10, b: 40 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 30, b: 35 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 20, b: 35 },
        PosetTestOp { typ: ORDERED_FAIL, a: 20, b: 35 },
        PosetTestOp { typ: SET_NON_EQUAL, a: 20, b: 35 },
        PosetTestOp { typ: ORDERED, a: 20, b: 35 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 50, b: 60 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 60, b: 50 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 50, b: 60 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 60, b: 50 },
        PosetTestOp { typ: ORDERED_FAIL, a: 50, b: 60 },
        PosetTestOp { typ: ORDERED_FAIL, a: 60, b: 50 }, PosetTestOp { typ: EQUAL, a: 50, b: 60 },
        PosetTestOp { typ: EQUAL, a: 60, b: 50 },
        PosetTestOp { typ: NON_EQUAL_FAIL, a: 50, b: 60 },
        PosetTestOp { typ: NON_EQUAL_FAIL, a: 60, b: 50 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: UNDO, a: 0, b: 0 }
    ])
}

//go:linkname test_poset_collapse cmd/compile/internal/ssa.TestPosetCollapse
export function test_poset_collapse(t: &testing::T) {
    test_poset_ops(t, false, [
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 10, b: 15 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 15, b: 20 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 20, b: vconst(20) },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: vconst(20), b: 25 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 10, b: 12 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 12, b: 16 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 16, b: vconst(20) },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 10, b: 17 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 17, b: 25 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 15, b: 18 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 18, b: vconst(20) },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 15, b: 19 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 19, b: 25 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 10, b: 11 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 11, b: 26 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 13, b: 25 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 100, b: 25 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 101, b: 15 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 102, b: 10 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 25, b: 103 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 20, b: 104 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 25, b: 10 },
        PosetTestOp { typ: EQUAL, a: 10, b: 12 }, PosetTestOp { typ: EQUAL, a: 10, b: 15 },
        PosetTestOp { typ: EQUAL, a: 10, b: 16 }, PosetTestOp { typ: EQUAL, a: 10, b: 17 },
        PosetTestOp { typ: EQUAL, a: 10, b: 18 }, PosetTestOp { typ: EQUAL, a: 10, b: 19 },
        PosetTestOp { typ: EQUAL, a: 10, b: vconst(20) }, PosetTestOp { typ: EQUAL, a: 10, b: 25 },
        PosetTestOp { typ: EQUAL, a: 12, b: 15 }, PosetTestOp { typ: EQUAL, a: 12, b: 16 },
        PosetTestOp { typ: EQUAL, a: 12, b: 17 }, PosetTestOp { typ: EQUAL, a: 12, b: 18 },
        PosetTestOp { typ: EQUAL, a: 12, b: 19 }, PosetTestOp { typ: EQUAL, a: 12, b: vconst(20) },
        PosetTestOp { typ: EQUAL, a: 12, b: 25 }, PosetTestOp { typ: EQUAL, a: 15, b: 16 },
        PosetTestOp { typ: EQUAL, a: 15, b: 17 }, PosetTestOp { typ: EQUAL, a: 15, b: 18 },
        PosetTestOp { typ: EQUAL, a: 15, b: 19 }, PosetTestOp { typ: EQUAL, a: 15, b: vconst(20) },
        PosetTestOp { typ: EQUAL, a: 15, b: 25 }, PosetTestOp { typ: EQUAL, a: 16, b: 17 },
        PosetTestOp { typ: EQUAL, a: 16, b: 18 }, PosetTestOp { typ: EQUAL, a: 16, b: 19 },
        PosetTestOp { typ: EQUAL, a: 16, b: vconst(20) }, PosetTestOp { typ: EQUAL, a: 16, b: 25 },
        PosetTestOp { typ: EQUAL, a: 17, b: 18 }, PosetTestOp { typ: EQUAL, a: 17, b: 19 },
        PosetTestOp { typ: EQUAL, a: 17, b: vconst(20) }, PosetTestOp { typ: EQUAL, a: 17, b: 25 },
        PosetTestOp { typ: EQUAL, a: 18, b: 19 }, PosetTestOp { typ: EQUAL, a: 18, b: vconst(20) },
        PosetTestOp { typ: EQUAL, a: 18, b: 25 }, PosetTestOp { typ: EQUAL, a: 19, b: vconst(20) },
        PosetTestOp { typ: EQUAL, a: 19, b: 25 }, PosetTestOp { typ: EQUAL, a: vconst(20), b: 25 },
        PosetTestOp { typ: EQUAL_FAIL, a: 10, b: 11 },
        PosetTestOp { typ: EQUAL_FAIL, a: 10, b: 26 },
        PosetTestOp { typ: EQUAL_FAIL, a: 10, b: 100 },
        PosetTestOp { typ: EQUAL_FAIL, a: 10, b: 101 },
        PosetTestOp { typ: EQUAL_FAIL, a: 10, b: 102 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 10, b: 26 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 25, b: 26 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 13, b: 25 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 13, b: 10 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 10, b: 25 },
        PosetTestOp { typ: EQUAL_FAIL, a: 10, b: 12 },
        PosetTestOp { typ: EQUAL_FAIL, a: 10, b: 15 },
        PosetTestOp { typ: EQUAL_FAIL, a: 10, b: 25 }, PosetTestOp { typ: UNDO, a: 0, b: 0 }
    ])
    test_poset_ops(t, false, [
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 10, b: 15 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 15, b: 20 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 20, b: 25 },
        PosetTestOp { typ: SET_ORDER, a: 10, b: 16 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 16, b: 20 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL_FAIL, a: 20, b: 10 },
        PosetTestOp { typ: UNDO, a: 0, b: 0 }
    ])
}

//go:linkname test_poset_set_equal cmd/compile/internal/ssa.TestPosetSetEqual
export function test_poset_set_equal(t: &testing::T) {
    test_poset_ops(t, false, [
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 10, b: 20 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 20, b: 30 },
        PosetTestOp { typ: SET_ORDER, a: 30, b: 40 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 20, b: 100 },
        PosetTestOp { typ: SET_ORDER, a: 100, b: 110 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 10, b: 30 },
        PosetTestOp { typ: ORDERED_OR_EQUAL_FAIL, a: 30, b: 10 },
        PosetTestOp { typ: ORDERED_FAIL, a: 10, b: 30 },
        PosetTestOp { typ: ORDERED_FAIL, a: 30, b: 10 },
        PosetTestOp { typ: ORDERED, a: 10, b: 40 },
        PosetTestOp { typ: ORDERED_FAIL, a: 40, b: 10 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 }, PosetTestOp { typ: SET_EQUAL, a: 10, b: 20 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 10, b: 20 },
        PosetTestOp { typ: ORDERED_FAIL, a: 10, b: 20 }, PosetTestOp { typ: EQUAL, a: 10, b: 20 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 10, b: 20 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 20, b: 10 },
        PosetTestOp { typ: SET_ORDER_FAIL, a: 10, b: 20 },
        PosetTestOp { typ: SET_ORDER_FAIL, a: 20, b: 10 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 }, PosetTestOp { typ: SET_EQUAL, a: 20, b: 10 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 10, b: 20 },
        PosetTestOp { typ: ORDERED_FAIL, a: 10, b: 20 }, PosetTestOp { typ: EQUAL, a: 10, b: 20 },
        PosetTestOp { typ: UNDO, a: 0, b: 0 }, PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_EQUAL_FAIL, a: 10, b: 40 },
        PosetTestOp { typ: SET_EQUAL_FAIL, a: 40, b: 10 },
        PosetTestOp { typ: SET_EQUAL_FAIL, a: 30, b: 40 },
        PosetTestOp { typ: SET_EQUAL_FAIL, a: 40, b: 30 },
        PosetTestOp { typ: SET_EQUAL_FAIL, a: 10, b: 110 },
        PosetTestOp { typ: SET_EQUAL_FAIL, a: 110, b: 10 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 }, PosetTestOp { typ: SET_EQUAL, a: 40, b: 110 },
        PosetTestOp { typ: SET_EQUAL_FAIL, a: 10, b: 40 },
        PosetTestOp { typ: SET_EQUAL_FAIL, a: 40, b: 10 },
        PosetTestOp { typ: SET_EQUAL_FAIL, a: 10, b: 110 },
        PosetTestOp { typ: SET_EQUAL_FAIL, a: 110, b: 10 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_ORDER_FAIL, a: 40, b: 20 },
        PosetTestOp { typ: SET_ORDER_FAIL, a: 30, b: 20 },
        PosetTestOp { typ: SET_ORDER_FAIL, a: 110, b: 10 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_ORDER_OR_EQUAL, a: 30, b: 20 },
        PosetTestOp { typ: EQUAL, a: 30, b: 20 },
        PosetTestOp { typ: ORDERED_OR_EQUAL, a: 30, b: 100 },
        PosetTestOp { typ: ORDERED, a: 30, b: 110 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: UNDO, a: 0, b: 0 }
    ])
}

//go:linkname test_poset_non_equal cmd/compile/internal/ssa.TestPosetNonEqual
export function test_poset_non_equal(t: &testing::T) {
    test_poset_ops(t, false, [
        PosetTestOp { typ: EQUAL_FAIL, a: 10, b: 20 },
        PosetTestOp { typ: NON_EQUAL_FAIL, a: 10, b: 20 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_NON_EQUAL, a: 10, b: 20 },
        PosetTestOp { typ: EQUAL_FAIL, a: 10, b: 20 },
        PosetTestOp { typ: NON_EQUAL, a: 10, b: 20 },
        PosetTestOp { typ: SET_EQUAL_FAIL, a: 10, b: 20 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 },
        PosetTestOp { typ: SET_NON_EQUAL, a: 10, b: 20 },
        PosetTestOp { typ: EQUAL_FAIL, a: 10, b: 20 },
        PosetTestOp { typ: NON_EQUAL, a: 10, b: 20 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: EQUAL_FAIL, a: 10, b: 20 },
        PosetTestOp { typ: NON_EQUAL, a: 10, b: 20 },
        PosetTestOp { typ: SET_EQUAL_FAIL, a: 10, b: 20 }, PosetTestOp { typ: UNDO, a: 0, b: 0 },
        PosetTestOp { typ: EQUAL_FAIL, a: 10, b: 20 },
        PosetTestOp { typ: NON_EQUAL_FAIL, a: 10, b: 20 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 }, PosetTestOp { typ: SET_EQUAL, a: 10, b: 20 },
        PosetTestOp { typ: EQUAL, a: 10, b: 20 },
        PosetTestOp { typ: NON_EQUAL_FAIL, a: 10, b: 20 },
        PosetTestOp { typ: SET_NON_EQUAL_FAIL, a: 10, b: 20 },
        PosetTestOp { typ: CHECKPOINT, a: 0, b: 0 }, PosetTestOp { typ: SET_EQUAL, a: 10, b: 20 },
        PosetTestOp { typ: EQUAL, a: 10, b: 20 },
        PosetTestOp { typ: NON_EQUAL_FAIL, a: 10, b: 20 },
        PosetTestOp { typ: SET_NON_EQUAL_FAIL, a: 10, b: 20 },
        PosetTestOp { typ: UNDO, a: 0, b: 0 }, PosetTestOp { typ: EQUAL, a: 10, b: 20 },
        PosetTestOp { typ: NON_EQUAL_FAIL, a: 10, b: 20 },
        PosetTestOp { typ: SET_NON_EQUAL_FAIL, a: 10, b: 20 },
        PosetTestOp { typ: UNDO, a: 0, b: 0 }, PosetTestOp { typ: EQUAL_FAIL, a: 10, b: 20 },
        PosetTestOp { typ: NON_EQUAL_FAIL, a: 10, b: 20 }
    ])
}
