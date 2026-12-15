// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/internal/ssa/phiopt_test.x
module ssa

import testing
import cmd.compile.internal.types
import unsafe as _

//x:linkname test_phiopt_special_case cmd/compile/internal/ssa.TestPhioptSpecialCase
export function test_phiopt_special_case(mutable t: &testing::T) {
    for layout in (([struct { name: string, reverse_preds: boolean, direct_true: boolean }]) { struct { name: string, reverse_preds: boolean, direct_true: boolean } { name: "pred0/true", reverse_preds: false, direct_true: true }, struct { name: string, reverse_preds: boolean, direct_true: boolean } { name: "pred0/false", reverse_preds: false, direct_true: false }, struct { name: string, reverse_preds: boolean, direct_true: boolean } { name: "pred1/true", reverse_preds: true, direct_true: true }, struct { name: string, reverse_preds: boolean, direct_true: boolean } { name: "pred1/false", reverse_preds: true, direct_true: false } }) {
        for cyclic in (([boolean]) { false, true }) {
            let mutable name = "acyclic/"
            if cyclic {
                name = "loop/"
            }
            t.run(name + layout.name, function(mutable t: &testing::T) {
                let mutable c = test_config(t)
                let bool_type = c.config.types.bool
                let mutable succ0 = "merge"
                let mutable succ1 = "other"
                if not layout.direct_true {
                    (succ0, succ1) = (succ1, succ0)
                }
                let mutable arg0 = "false"
                let mutable arg1 = "true"
                if layout.reverse_preds {
                    (arg0, arg1) = (arg1, arg0)
                }
                let mutable merge_succ = "done"
                if cyclic {
                    merge_succ = "other"
                }
                let mutable blocks: [Bloc] = [
                    bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("cond", OP_ARG, bool_type, 0, nil), valu("cond2", OP_ARG, bool_type, 0, nil), valu("false", OP_CONST_BOOL, bool_type, 0, nil), valu("true", OP_CONST_BOOL, bool_type, 1, nil), if_cond("cond", succ0, succ1)),
                    bloc("other", if_cond("cond2", "back", "exit")), bloc("back", goto("merge")),
                    bloc("merge", valu("phi", OP_PHI, bool_type, 0, nil, arg0, arg1), if_cond("phi", merge_succ, "exit")),
                    bloc("exit", exit("mem"))
                ]
                if not cyclic {
                    blocks = blocks.appending(bloc("done", exit("mem")))
                }
                if layout.reverse_preds {
                    (blocks[0], blocks[2]) = (blocks[2], blocks[0])
                }
                let fun = c.fun("entry", blocks...)
                check_func(fun.f)
                phiopt(fun.f)
                check_func(fun.f)
                let mutable v = fun.values["phi"]
                let mutable want = OP_COPY
                if layout.direct_true {
                    want = OP_NOT
                }
                if cyclic {
                    want = OP_PHI
                }
                if v.op != want {
                    t.fatalf("phi became %s, want %s", v.long_string(), want)
                }
                if cyclic {
                    if v.args[0] != fun.values[arg0] or v.args[1] != fun.values[arg1] {
                        t.fatalf("phi arguments changed: %s", v.long_string())
                    }
                } else if v.args.length() != 1 or v.args[0] != fun.values["cond"] {
                    t.fatalf("phi should use entry condition: %s", v.long_string())
                }
            })
        }
    }
}
