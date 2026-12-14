// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/checkbce.go
module ssa

import cmd.compile.internal.logopt

// checkbce prints all bounds checks that are present in the function.
// Useful to find regressions. checkbce is only activated when with
// corresponding debug options, so it's off by default.
// See test/checkbce.go
function checkbce(mutable f: &Func) {
    if f.pass.debug <= 0 and not logopt::enabled() {
        return
    }
    for b in f.blocks {
        if b.kind == BLOCK_INVALID {
            continue
        }
        for v in b.values {
            if v.op == OP_IS_IN_BOUNDS or v.op == OP_IS_SLICE_IN_BOUNDS {
                if f.pass.debug > 0 {
                    f.warnl(v.pos, "Found %v", v.op)
                }
                if logopt::enabled() {
                    if v.op == OP_IS_IN_BOUNDS {
                        logopt::log_opt(v.pos, "isInBounds", "checkbce", f.name)
                    }
                    if v.op == OP_IS_SLICE_IN_BOUNDS {
                        logopt::log_opt(v.pos, "isSliceInBounds", "checkbce", f.name)
                    }
                }
            }
        }
    }
}
