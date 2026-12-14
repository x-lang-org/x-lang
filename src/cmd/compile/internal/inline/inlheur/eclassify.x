// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/eclassify.go
module inlheur

import cmd.compile.internal.ir
import fmt
import os

// should_fold_if_name_constant analyzes expression tree 'e' to see
// whether it contains only combinations of simple references to all
// of the names in 'names' with selected constants + operators. The
// intent is to identify expression that could be folded away to a
// constant if the value of 'n' were available. Return value is TRUE
// if 'e' does look foldable given the value of 'n', and given that
// 'e' actually makes reference to 'n'. Some examples where the type
// of "n" is int64, type of "s" is string, and type of "p" is *byte:
// Simple?		Expr
// yes			n<10
// yes			n*n-100
// yes			(n < 10 || n > 100) && (n >= 12 || n <= 99 || n != 101)
// yes			s == "foo"
// yes			p == nil
// no			n<foo()
// no			n<1 || n>m
// no			float32(n)<1.0
// no			*p == 1
// no			1 + 100
// no			1 / n
// no			1 + unsafe.Sizeof(n)
// To avoid complexities (e.g. nan, inf) we stay way from folding and
// floating point or complex operations (integers, bools, and strings
// only). We also try to be conservative about avoiding any operation
// that might result in a panic at runtime, e.g. for "n" with type
// int64:
// 1<<(n-9) < 100/(n<<9999)
// we would return FALSE due to the negative shift count and/or
// potential divide by zero.
export function should_fold_if_name_constant(n: ir::Node, names: [&ir::Name]) -> boolean {
    let mutable cl = make_expr_classifier(names)
    let mutable do_node: (ir::Node) -> boolean = nil
    do_node = function(n: ir::Node) -> boolean {
        ir::do_children(n, do_node)
        cl.visit(n)
        return false
    }
    do_node(n)
    if cl.getdisp(n) != EXPR_SIMPLE {
        return false
    }
    for v in cl.names.values() {
        if not v {
            return false
        }
    }
    return true
}

// ExprClassifier holds intermediate state about nodes within an
// expression tree being analyzed by ShouldFoldIfNameConstant. Here
// "name" is the name node passed in, and "disposition" stores the
// result of classifying a given IR node.
struct ExprClassifier {
    names: {&ir::Name: boolean},
    disposition: {ir::Node: Disp},
}

type Disp = integer

// no info on this expr
const EXPR_NO_INFO: Disp = 0

// expr contains only literals
const EXPR_LITERALS: Disp = 1

// expr is legal combination of literals and specified names
const EXPR_SIMPLE: Disp = 2

export function (d: Disp).string() -> string {
    when d is {
        EXPR_NO_INFO => {
            return "noinfo"
        }
        EXPR_SIMPLE => {
            return "simple"
        }
        EXPR_LITERALS => {
            return "literals"
        }
        _ => {
            return fmt::sprintf("unknown<%d>", d)
        }
    }
}

function make_expr_classifier(names: [&ir::Name]) -> &ExprClassifier {
    let mutable m = ({&ir::Name: boolean})::with_capacity(names.length())
    for n in names {
        m[n] = false
    }
    return &ExprClassifier { names: m, disposition: ({ir::Node: Disp})::new() }
}

// ExprClassifier.visit sets the classification for 'n' based on the previously
// calculated classifications for n's children, as part of a bottom-up
// walk over an expression tree.
export function (mutable ec: &ExprClassifier).visit(n: ir::Node) {
    let mutable ndisp = EXPR_NO_INFO
    let binparts = function(n: ir::Node) -> (ir::Node, ir::Node) {
        {
            let (lex, ok) = try_as<&ir::LogicalExpr>(n)
            if ok {
                return (lex.x, lex.y)
            } else {
                {
                    let (bex, ok) = try_as<&ir::BinaryExpr>(n)
                    if ok {
                        return (bex.x, bex.y)
                    } else {
                        panic("bad")
                    }
                }
            }
        }
    }
    let mutable t = n.type()
    if t == nil {
        if DEBUG_TRACE & DEBUG_TRACE_EXPR_CLASSIFY != 0 {
            fmt::fprintf(os::stderr, "=-= *** untyped op=%s\n", n.op().string())
        }
    } else if t.is_integer() or t.is_string() or t.is_boolean() or t.has_nil() {
        when n.op() is {
            ir::ONIL => {
                ndisp = EXPR_LITERALS
            }
            ir::OLITERAL => {
                {
                    let (_, ok) = try_as<&ir::BasicLit>(n)
                    if ok {
                    } else {
                        panic("unexpected")
                    }
                }
                ndisp = EXPR_LITERALS
            }
            ir::ONAME => {
                let mutable nn = assert_as<&ir::Name>(n)
                {
                    let (_, ok) = ec.names[nn]
                    if ok {
                        ndisp = EXPR_SIMPLE
                        ec.names[nn] = true
                    } else {
                        let sv = ir::static_value(n)
                        if sv.op() == ir::ONAME {
                            nn = assert_as<&ir::Name>(sv)
                        }
                        {
                            let (_, ok) = ec.names[nn]
                            if ok {
                                ndisp = EXPR_SIMPLE
                                ec.names[nn] = true
                            }
                        }
                    }
                }
            }
            ir::ONOT | ir::OPLUS | ir::ONEG => {
                let uex = assert_as<&ir::UnaryExpr>(n)
                ndisp = ec.getdisp(uex.x)
            }
            ir::OEQ | ir::ONE | ir::OLT | ir::OGT | ir::OGE | ir::OLE => {
                let (x, y) = binparts(n)
                ndisp = ec.dispmeet(x, y)
                if DEBUG_TRACE & DEBUG_TRACE_EXPR_CLASSIFY != 0 {
                    fmt::fprintf(os::stderr, "=-= meet(%s,%s) = %s for op=%s\n", ec.getdisp(x), ec.getdisp(y), ec.dispmeet(x, y), n.op().string())
                }
            }
            ir::OLSH | ir::ORSH | ir::ODIV | ir::OMOD => {
                let (x, y) = binparts(n)
                if ec.getdisp(y) == EXPR_LITERALS {
                    ndisp = ec.dispmeet(x, y)
                }
            }
            ir::OADD | ir::OSUB | ir::OOR | ir::OXOR | ir::OMUL | ir::OAND | ir::OANDNOT | ir::OANDAND | ir::OOROR => {
                let (x, y) = binparts(n)
                if DEBUG_TRACE & DEBUG_TRACE_EXPR_CLASSIFY != 0 {
                    fmt::fprintf(os::stderr, "=-= meet(%s,%s) = %s for op=%s\n", ec.getdisp(x), ec.getdisp(y), ec.dispmeet(x, y), n.op().string())
                }
                ndisp = ec.dispmeet(x, y)
            }
        }
    }
    if DEBUG_TRACE & DEBUG_TRACE_EXPR_CLASSIFY != 0 {
        fmt::fprintf(os::stderr, "=-= op=%s disp=%v\n", n.op().string(), ndisp.string())
    }
    ec.disposition[n] = ndisp
}

function (ec: &ExprClassifier).getdisp(x: ir::Node) -> Disp {
    {
        let (d, ok) = ec.disposition[x]
        if ok {
            return d
        } else {
            panic("missing node from disp table")
        }
    }
}

// ExprClassifier.dispmeet performs a "meet" operation on the data flow states of
// node x and y (where the term "meet" is being drawn from traditional
// lattice-theoretical data flow analysis terminology).
function (mutable ec: &ExprClassifier).dispmeet(x: ir::Node, y: ir::Node) -> Disp {
    let xd = ec.getdisp(x)
    if xd == EXPR_NO_INFO {
        return EXPR_NO_INFO
    }
    let yd = ec.getdisp(y)
    if yd == EXPR_NO_INFO {
        return EXPR_NO_INFO
    }
    if xd == EXPR_SIMPLE or yd == EXPR_SIMPLE {
        return EXPR_SIMPLE
    }
    if xd != EXPR_LITERALS or yd != EXPR_LITERALS {
        panic("unexpected")
    }
    return EXPR_LITERALS
}
