// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/compile/internal/walk/closure.x
module walk

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.src

// direct_closure_call rewrites a direct call of a function literal into
// a normal function call with closure variables passed as arguments.
// This avoids allocation of a closure object.
// For illustration, the following call:
// func(a int) {
// println(byval)
// byref++
// }(42)
// becomes:
// func(byval int, &byref *int, a int) {
// println(byval)
// (*&byref)++
// }(byval, &byref, 42)
function direct_closure_call(mutable n: &ir::CallExpr) {
    let clo = assert_as<&ir::ClosureExpr>(n.fun)
    let mutable clofn = clo.func
    if not clofn.is_closure() {
        return
    }
    let mutable params: [&types::Field] = nil
    let mutable decls: [&ir::Name] = nil
    for v in clofn.closure_vars {
        if not v.byval() {
            let mutable addr = ir::new_name_at(clofn.pos(), typecheck::lookup("&" + v.sym().name), types::new_ptr(v.type()))
            addr.curfn = clofn
            v.heapaddr = addr
            v = addr
        }
        v.class = ir::PPARAM
        decls = decls.appending(v)
        let mutable fld = types::new_field(src::no_x_pos, v.sym(), v.type())
        fld.nname = v
        params = params.appending(fld)
    }
    let mutable f = clofn.nname
    let mutable typ = f.type()
    typ = types::new_signature(nil, params.extend(typ.params()), typ.results())
    f.set_type(typ)
    clofn.dcl = decls.extend(clofn.dcl)
    n.fun = f
    n.args.prepend(closure_args(clo)...)
    if typ.num_results() == 1 {
        n.set_type(typ.result(0).type)
    } else {
        n.set_type(typ.results_tuple())
    }
    ir::cur_func.closures = ir::cur_func.closures.appending(clofn)
}

function walk_closure(mutable clo: &ir::ClosureExpr, init: &ir::Nodes) -> ir::Node {
    let mutable clofn = clo.func
    if not clofn.is_closure() {
        if base::debug.closure > 0 {
            base::warnf_at(clo.pos(), "closure converted to global")
        }
        return clofn.nname
    }
    ir::closure_debug_runtime_check(clo)
    clofn.set_needctxt(true)
    if not clofn.walked() {
        clofn.set_walked(true)
        ir::cur_func.closures = ir::cur_func.closures.appending(clofn)
    }
    let mutable typ = typecheck::closure_type(clo)
    let mutable clos = ir::new_comp_lit_expr(base::pos, ir::OCOMPLIT, typ, nil)
    clos.set_esc(clo.esc())
    clos.list = ([ir::Node]) { ir::new_unary_expr(base::pos, ir::OCFUNC, clofn.nname) }.extend(closure_args(clo))
    for (i, value) in clos.list {
        clos.list[i] = ir::new_struct_key_expr(base::pos, typ.field(i), value)
    }
    let mutable addr = typecheck::nod_addr(clos)
    addr.set_esc(clo.esc())
    let cfn = typecheck::conv_nop(addr, clo.type())
    {
        let mutable x = clo.prealloc
        if x != nil {
            if not types::identical(typ, x.type()) {
                panic("closure type does not match order's assigned type")
            }
            addr.prealloc = x
            clo.prealloc = nil
        }
    }
    return walk_expr(cfn, init)
}

// closure_args returns a slice of expressions that can be used to
// initialize the given closure's free variables. These correspond
// one-to-one with the variables in clo.Func.ClosureVars, and will be
// either an ONAME node (if the variable is captured by value) or an
// OADDR-of-ONAME node (if not).
function closure_args(clo: &ir::ClosureExpr) -> [ir::Node] {
    let mutable fn = clo.func
    let mutable args = ([ir::Node])::with_length(fn.closure_vars.length())
    for (i, v) in fn.closure_vars {
        let mutable outer: ir::Node = nil
        outer = v.outer
        if not v.byval() {
            outer = typecheck::nod_addr_at(fn.pos(), outer)
        }
        args[i] = typecheck::expr(outer)
    }
    return args
}

function walk_method_value(mutable n: &ir::SelectorExpr, mutable init: &ir::Nodes) -> ir::Node {
    if n.x.type().is_interface() {
        n.x = cheap_expr(n.x, init)
        n.x = walk_expr(n.x, nil)
        let tab = ir::new_unary_expr(base::pos, ir::OITAB, n.x)
        let check = ir::new_unary_expr(base::pos, ir::OCHECKNIL, tab)
        init.append(typecheck::stmt(check))
    }
    let typ = typecheck::method_value_type(n)
    let mutable clos = ir::new_comp_lit_expr(base::pos, ir::OCOMPLIT, typ, nil)
    clos.set_esc(n.esc())
    clos.list = ([ir::Node]) { ir::new_unary_expr(base::pos, ir::OCFUNC, method_value_wrapper(n)), n.x }
    let mutable addr = typecheck::nod_addr(clos)
    addr.set_esc(n.esc())
    let cfn = typecheck::conv_nop(addr, n.type())
    {
        let mutable x = n.prealloc
        if x != nil {
            if not types::identical(typ, x.type()) {
                panic("partial call type does not match order's assigned type")
            }
            addr.prealloc = x
            n.prealloc = nil
        }
    }
    return walk_expr(cfn, init)
}

// method_value_wrapper returns the ONAME node representing the
// wrapper function (*-fm) needed for the given method value. If the
// wrapper function hasn't already been created yet, it's created and
// added to typecheck.Target.Decls.
function method_value_wrapper(mutable dot: &ir::SelectorExpr) -> &ir::Name {
    if dot.op() != ir::OMETHVALUE {
        base::fatalf("methodValueWrapper: unexpected %v (%v)", dot, dot.op())
    }
    let meth = dot.sel
    let rcvrtype = dot.x.type()
    let mutable sym = ir::method_sym_suffix(rcvrtype, meth, "-fm")
    if sym.uniq() {
        return assert_as<&ir::Name>(sym.def)
    }
    sym.set_uniq(true)
    base::fatalf_at(dot.pos(), "missing wrapper for %v", meth)
    panic("unreachable")
}
