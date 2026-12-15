// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/internal/ssa/copyelim.x
module ssa

import unsafe as _

//x:linkname copyelim_inner cmd/compile/internal/ssa.copyelim
// combine copyelim and phielim into a single pass.
// copyelim removes all uses of OpCopy values from f.
// A subsequent deadcode pass is needed to actually remove the copies.
function copyelim_inner(f: &Func) {
    phielim(f)
    for b in f.blocks {
        for (i, v) in b.control_values() {
            if v.op == OP_COPY {
                b.replace_control(i, v.args[0])
            }
        }
    }
    for name in f.names {
        let mutable values = f.named_values[*name]
        for (i, v) in values {
            if v.op == OP_COPY {
                values[i] = v.args[0]
            }
        }
    }
}

//x:linkname copy_source cmd/compile/internal/ssa.copySource
// copy_source returns the (non-copy) op which is the
// ultimate source of v.  v must be a copy op.
function copy_source(mutable v: &Value) -> &Value {
    let mutable w = v.args[0]
    let mutable slow = w
    let mutable advance: boolean = false
    while w.op == OP_COPY {
        w = w.args[0]
        if w == slow {
            w.reset(OP_UNKNOWN)
            break
        }
        if advance {
            slow = slow.args[0]
        }
        advance = not advance
    }
    while v != w {
        let x = v.args[0]
        v.set_arg(0, w)
        v = x
    }
    return w
}

//x:linkname copyelim_value cmd/compile/internal/ssa.copyelimValue
// copyelim_value ensures that no args of v are copies.
function copyelim_value(mutable v: &Value) {
    for (i, a) in v.args {
        if a.op == OP_COPY {
            v.set_arg(i, copy_source(a))
        }
    }
}

// phielim eliminates redundant phi values from f.
// A phi is redundant if its arguments are all equal. For
// purposes of counting, ignore the phi itself. Both of
// these phis are redundant:
// v = phi(x,x,x)
// v = phi(x,v,x,v)
// We repeat this process to also catch situations like:
// v = phi(x, phi(x, x), phi(x, v))
// TODO: Can we also simplify cases like:
// v = phi(v, w, x)
// w = phi(v, w, x)
// and would that be useful?
function phielim(f: &Func) {
    loop {
        let mutable change = false
        for b in f.blocks {
            for v in b.values {
                {
                    let mutable t = v.type
                    if (t.is_struct() or t.is_array()) and t.size() == 0 {
                        v.reset(OP_EMPTY)
                    }
                }
                copyelim_value(v)
                change = phielim_value(v) or change
            }
        }
        if not change {
            break
        }
    }
}

//x:linkname phielim_value cmd/compile/internal/ssa.phielimValue
// phielim_value tries to convert the phi v to a copy.
function phielim_value(mutable v: &Value) -> boolean {
    if v.op != OP_PHI {
        return false
    }
    let mutable w: &Value = nil
    for x in v.args {
        if x == v {
            continue
        }
        if x == w {
            continue
        }
        if w != nil {
            return false
        }
        w = x
    }
    if w == nil {
        return false
    }
    v.op = OP_COPY
    v.set_args1(w)
    let mutable f = v.block.func
    if f.pass.debug > 0 {
        f.warnl(v.pos, "eliminated phi")
    }
    return true
}
