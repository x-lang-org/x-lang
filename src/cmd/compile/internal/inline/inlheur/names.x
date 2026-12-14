// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/names.go
module inlheur

import cmd.compile.internal.ir
import go.constant

// NameFinder provides a set of "isXXX" query methods for clients to
// ask whether a given AST node corresponds to a function, a constant
// value, and so on. These methods use an underlying ir.ReassignOracle
// to return more precise results in cases where an "interesting"
// value is assigned to a singly-defined local temp. Example:
// const q = 101
// fq := func() int { return q }
// copyOfConstant := q
// copyOfFunc := f
// interestingCall(copyOfConstant, copyOfFunc)
// A name finder query method invoked on the arguments being passed to
// "interestingCall" will be able detect that 'copyOfConstant' always
// evaluates to a constant (even though it is in fact a PAUTO local
// variable). A given nameFinder can also operate without using
// ir.ReassignOracle (in cases where it is not practical to look
// at the entire function); in such cases queries will still work
// for explicit constant values and functions.
struct NameFinder {
    ro: &ir::ReassignOracle,
}

// new_name_finder returns a new nameFinder object with a reassignment
// oracle initialized based on the function fn, or if fn is nil,
// without an underlying ReassignOracle.
function new_name_finder(fn: &ir::Func) -> &NameFinder {
    let mutable ro: &ir::ReassignOracle = nil
    if fn != nil {
        ro = &ir::ReassignOracle {}
        ro.init(fn)
    }
    return &NameFinder { ro: ro }
}

// NameFinder.func_name returns the *ir.Name for the func or method
// corresponding to node 'n', or nil if n can't be proven
// to contain a function value.
function (mutable nf: &NameFinder).func_name(n: ir::Node) -> &ir::Name {
    let mutable sv = n
    if nf.ro != nil {
        sv = nf.ro.static_value(n)
    }
    {
        let name = ir::static_callee_name(sv)
        if name != nil {
            return name
        }
    }
    return nil
}

// NameFinder.is_allocated_mem returns true if node n corresponds to a memory
// allocation expression (make, new, or equivalent).
function (mutable nf: &NameFinder).is_allocated_mem(n: ir::Node) -> boolean {
    let mutable sv = n
    if nf.ro != nil {
        sv = nf.ro.static_value(n)
    }
    when sv.op() is {
        ir::OMAKESLICE | ir::ONEW | ir::OPTRLIT | ir::OSLICELIT => {
            return true
        }
    }
    return false
}

// NameFinder.const_value returns the underlying constant.Value for an AST node n
// if n is itself a constant value/expr, or if n is a singly assigned
// local containing constant expr/value (or nil not constant).
function (mutable nf: &NameFinder).const_value(n: ir::Node) -> constant::Value {
    let mutable sv = n
    if nf.ro != nil {
        sv = nf.ro.static_value(n)
    }
    if sv.op() == ir::OLITERAL {
        return sv.val()
    }
    return nil
}

// NameFinder.is_nil returns whether n is nil (or singly
// assigned local containing nil).
function (mutable nf: &NameFinder).is_nil(n: ir::Node) -> boolean {
    let mutable sv = n
    if nf.ro != nil {
        sv = nf.ro.static_value(n)
    }
    return sv.op() == ir::ONIL
}

function (mutable nf: &NameFinder).static_value(n: ir::Node) -> ir::Node {
    if nf.ro == nil {
        return n
    }
    return nf.ro.static_value(n)
}

function (mutable nf: &NameFinder).reassigned(n: &ir::Name) -> boolean {
    if nf.ro == nil {
        return true
    }
    return nf.ro.reassigned(n)
}

function (mutable nf: &NameFinder).is_concrete_conv_iface(n: ir::Node) -> boolean {
    let mutable sv = n
    if nf.ro != nil {
        sv = nf.ro.static_value(n)
    }
    if sv.op() != ir::OCONVIFACE {
        return false
    }
    return not (assert_as<&ir::ConvExpr>(sv)).x.type().is_interface()
}

function is_same_func_name(v1: &ir::Name, v2: &ir::Name) -> boolean {
    return v1 == v2
}
