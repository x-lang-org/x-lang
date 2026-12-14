// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/lower.go
module ssa

import unsafe as _

// convert to machine-dependent ops.
function lower(f: &Func) {
    apply_rewrite(f, f.config.lower_block, f.config.lower_value, REMOVE_DEAD_VALUES)
}

//go:linkname late_lower cmd/compile/internal/ssa.lateLower
// late_lower applies those rules that need to be run after the general lower rules.
function late_lower(f: &Func) {
    if f.config.late_lower_value != nil {
        apply_rewrite(f, f.config.late_lower_block, f.config.late_lower_value, REMOVE_DEAD_VALUES)
    }
}

//go:linkname check_lower cmd/compile/internal/ssa.checkLower
// check_lower checks for unlowered opcodes and fails if we find one.
function check_lower(mutable f: &Func) {
    for b in f.blocks {
        for v in b.values {
            if not opcode_table[v.op].generic {
                continue
            }
            when v.op is {
                OP_SP | OP_S_PANCHORED | OP_SB | OP_INIT_MEM | OP_ARG | OP_ARG_INT_REG | OP_ARG_FLOAT_REG | OP_PHI | OP_VAR_DEF | OP_VAR_LIVE | OP_KEEP_ALIVE | OP_SELECT0 | OP_SELECT1 | OP_SELECT_N | OP_CONVERT | OP_INL_MARK | OP_W_BEND => {
                    continue
                }
                OP_MAKE_RESULT => {
                    if b.controls[0] == v {
                        continue
                    }
                }
                OP_GET_G => {
                    if f.config.has_g_reg {
                        continue
                    }
                }
            }
            let mutable s = "not lowered: " + v.string() + ", " + v.op.string() + " " + v.type.simple_string()
            for a in v.args {
                s += " " + a.type.simple_string()
            }
            f.fatalf("%s", s)
        }
    }
}
