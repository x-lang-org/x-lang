// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ir/reassignment.go
module ir

import cmd.compile.internal.base
import cmd.compile.internal.types

// A ReassignOracle efficiently answers queries about whether local
// variables are reassigned. This helper works by looking for function
// params and short variable declarations (e.g.
// https://go.dev/ref/spec#Short_variable_declarations) that are
// neither address taken nor subsequently re-assigned. It is intended
// to operate much like "ir.StaticValue" and "ir.Reassigned", but in a
// way that does just a single walk of the containing function (as
// opposed to a new walk on every call).
export struct ReassignOracle {
    fn: &Func,
    single_def: {&Name: Node},
    func_assigns: {&Name: [&AssignStmt]},
}

// ReassignOracle.init initializes the oracle based on the IR in function fn, laying
// the groundwork for future calls to the StaticValue and Reassigned
// methods. If the fn's IR is subsequently modified, Init must be
// called again.
export function (mutable ro: &ReassignOracle).init(mutable fn: &Func) {
    ro.fn = fn
    ro.single_def = ({&Name: Node})::new()
    ro.func_assigns = ({&Name: [&AssignStmt]})::new()
    let mutable sig = fn.type()
    let num_params = sig.num_recvs() + sig.num_params()
    for param in fn.dcl[..<num_params] {
        if is_blank(param) {
            continue
        }
        ro.single_def[param] = fn
    }
    let mutable find_locals: (Node) -> boolean = nil
    find_locals = function(n: Node) -> boolean {
        {
            let (mutable nn, ok) = try_as<&Name>(n)
            if ok {
                if nn.class == PAUTO and not nn.addrtaken() {
                    let is_func = nn.mini_expr.type().kind() == types::TFUNC
                    if nn.defn == nil {
                        if is_func {
                            ro.func_assigns[nn] = nil
                        }
                    } else {
                        {
                            let (_, ok) = try_as<&AssignStmt>(nn.defn)
                            if ok {
                                ro.single_def[nn] = nn.defn
                                if is_func {
                                    ro.func_assigns[nn] = nil
                                }
                            } else {
                                ro.single_def[nn] = nn.defn
                            }
                        }
                    }
                }
            } else {
                {
                    let (nn, ok) = try_as<&ClosureExpr>(n)
                    if ok {
                        any_val(nn.func, find_locals)
                    }
                }
            }
        }
        return false
    }
    any_val(fn, find_locals)
    let outer_name = function(x: Node) -> &Name {
        if x == nil {
            return nil
        }
        let (mutable n, ok) = try_as<&Name>(outer_value(x))
        if ok {
            return n.canonical()
        }
        return nil
    }
    let prune_if_needed = function(nn: Node, asn: Node) {
        let oname = outer_name(nn)
        if oname == nil {
            return
        }
        {
            let (defn, ok) = ro.single_def[oname]
            if ok {
                let param_assigned = oname.class == PPARAM
                let local_assigned = oname.class == PAUTO and asn != defn
                if param_assigned or local_assigned {
                    ro.single_def.remove(oname)
                }
            }
        }
        {
            let (_, ok) = ro.func_assigns[oname]
            if ok {
                let (as, is_oas) = try_as<&AssignStmt>(asn)
                if is_oas and is_nil_assign(as) {
                } else if not is_oas {
                    ro.func_assigns.remove(oname)
                } else {
                    ro.func_assigns[oname] = ro.func_assigns[oname].appending(as)
                }
            }
        }
    }
    let mutable do: (Node) -> boolean = nil
    do = function(n: Node) -> boolean {
        when n.op() is {
            OAS => {
                let asn = assert_as<&AssignStmt>(n)
                prune_if_needed(asn.x, n)
            }
            OAS2 | OAS2_FUNC | OAS2_MAPR | OAS2_DOTTYPE | OAS2_RECV | OSELRECV2 => {
                let asn = assert_as<&AssignListStmt>(n)
                for p in asn.lhs {
                    prune_if_needed(p, n)
                }
            }
            OASOP => {
                let asn = assert_as<&AssignOpStmt>(n)
                prune_if_needed(asn.x, n)
            }
            ORANGE => {
                let rs = assert_as<&RangeStmt>(n)
                prune_if_needed(rs.key, n)
                prune_if_needed(rs.value, n)
            }
            OCLOSURE => {
                let n = assert_as<&ClosureExpr>(n)
                any_val(n.func, do)
            }
        }
        return false
    }
    any_val(fn, do)
}

// ReassignOracle.static_value method has the same semantics as the ir package function
// of the same name; see comments on `static_value`.
export function (mutable ro: &ReassignOracle).static_value(mutable n: Node) -> Node {
    let arg = n
    loop {
        if n.op() == OCONVNOP {
            n = (assert_as<&ConvExpr>(n)).x
            continue
        }
        if n.op() == OINLCALL {
            n = (assert_as<&InlinedCallExpr>(n)).single_result()
            continue
        }
        if n.op() == OPAREN {
            n = (assert_as<&ParenExpr>(n)).x
            continue
        }
        let n1 = ro.static_value1(n)
        if n1 == nil {
            if CONSISTENCY_CHECK_ENABLED {
                check_static_value_result(arg, n)
            }
            return n
        }
        n = n1
    }
}

function (ro: &ReassignOracle).static_value1(nn: Node) -> Node {
    if nn.op() != ONAME {
        return nil
    }
    let n = (assert_as<&Name>(nn)).canonical()
    if n.class != PAUTO {
        return nil
    }
    let defn = n.defn
    if defn == nil {
        return nil
    }
    let mutable rhs: Node = nil
    label 'find_rhs:
    when defn.op() is {
        OAS => {
            let defn = assert_as<&AssignStmt>(defn)
            rhs = defn.y
        }
        OAS2 => {
            let mutable defn = assert_as<&AssignListStmt>(defn)
            for (i, lhs) in defn.lhs {
                if lhs == n {
                    rhs = defn.rhs[i]
                    break 'find_rhs
                }
            }
            base::fatalf_at(defn.mini_stmt.mini_node.pos(), "%v missing from LHS of %v", n, defn)
        }
        _ => {
            return nil
        }
    }
    if rhs == nil {
        base::fatalf_at(defn.pos(), "RHS is nil: %v", defn)
    }
    {
        let (_, ok) = ro.single_def[n]
        if not ok {
            return nil
        }
    }
    return rhs
}

// ReassignOracle.reassigned method has the same semantics as the ir package function
// of the same name; see comments on `reassigned` for more info.
export function (ro: &ReassignOracle).reassigned(n: &Name) -> boolean {
    let (_, ok) = ro.single_def[n]
    let result = not ok
    if CONSISTENCY_CHECK_ENABLED {
        check_reassigned_result(n, result)
    }
    return result
}

// ReassignOracle.func_assignments returns all known simple assignments to a func-typed
// variable. For variables defined with := and a non-zero value, the
// defining assignment is included. Returns nil if the variable is not
// func-typed, was invalidated (addr-taken, non-simple assignment,
// too many assignments), or has no tracked assignments. Assignments
// inside nested closures are accepted because the only alternative
// value is nil, which panics on call.
export function (ro: &ReassignOracle).func_assignments(mutable name: &Name) -> [&AssignStmt] {
    return ro.func_assigns[name.canonical()]
}

// is_nil_assign reports whether as has a nil or absent RHS.
function is_nil_assign(as: &AssignStmt) -> boolean {
    if as.y == nil {
        return true
    }
    let mutable y = as.y
    while y.op() == OCONVNOP {
        y = (assert_as<&ConvExpr>(y)).x
    }
    return is_nil(y)
}
