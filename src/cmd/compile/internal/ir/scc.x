// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ir/scc.go
module ir

struct BottomUpVisitor {
    analyze: ([&Func], boolean) -> unit,
    visitgen: uint32,
    node_id: {&Func: uint32},
    stack: [&Func],
}

// visit_funcs_bottom_up invokes analyze on the ODCLFUNC nodes listed in list.
// It calls analyze with successive groups of functions, working from
// the bottom of the call graph upward. Each time analyze is called with
// a list of functions, every function on that list only calls other functions
// on the list or functions that have been passed in previous invocations of
// analyze. Closures appear in the same list as their outer functions.
// The lists are as short as possible while preserving those requirements.
// (In a typical program, many invocations of analyze will be passed just
// a single function.) The boolean argument 'recursive' passed to analyze
// specifies whether the functions on the list are mutually recursive.
// If recursive is false, the list consists of only a single function and its closures.
// If recursive is true, the list may still contain only a single function,
// if that function is itself recursive.
export function visit_funcs_bottom_up(list: [&Func], analyze: ([&Func], boolean) -> unit) {
    let mutable v = BottomUpVisitor {}
    v.analyze = analyze
    v.node_id = ({&Func: uint32})::new()
    for n in list {
        if not n.is_closure() {
            v.visit(n)
        }
    }
}

function (mutable v: &BottomUpVisitor).visit(mutable n: &Func) -> uint32 {
    {
        let id = v.node_id[n]
        if id > 0 {
            return id
        }
    }
    v.visitgen += 1
    let id = v.visitgen
    v.node_id[n] = id
    v.visitgen += 1
    let mutable min_visit_gen = v.visitgen
    v.stack = v.stack.appending(n)
    let do = function(defn: Node) {
        if defn != nil {
            {
                let m = v.visit(assert_as<&Func>(defn))
                if m < min_visit_gen {
                    min_visit_gen = m
                }
            }
        }
    }
    visit(n, function(n: Node) {
        when n.op() is {
            ONAME => {
                {
                    let n = assert_as<&Name>(n)
                    if n.class == PFUNC {
                        do(n.defn)
                    }
                }
            }
            ODOTMETH | OMETHVALUE | OMETHEXPR => {
                {
                    let fn = method_expr_name(n)
                    if fn != nil {
                        do(fn.defn)
                    }
                }
            }
            OCLOSURE => {
                let n = assert_as<&ClosureExpr>(n)
                do(n.func)
            }
        }
    })
    if (min_visit_gen == id or min_visit_gen == id + 1) and not n.is_closure() {
        let recursive = min_visit_gen == id
        let mutable i: integer = 0
        {
            i = v.stack.length() - 1
            while i >= 0 {
                let x = v.stack[i]
                v.node_id[x] = ~(0 as uint32)
                if x == n {
                    break
                }
                i -= 1
            }
        }
        let block = v.stack[i..]
        v.stack = v.stack[..<i]
        v.analyze(block, recursive)
    }
    return min_visit_gen
}
