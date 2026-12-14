// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/bloop/bloop.go
module bloop

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.src

// get_name_from_node tries to iteratively peel down the node to
// get the name.
function get_name_from_node(mutable n: ir::Node) -> &ir::Name {
    while n != nil {
        when n.op() is {
            ir::ONAME => {
                return assert_as<&ir::Name>(n)
            }
            ir::OSLICE | ir::OSLICE3 => {
                n = (assert_as<&ir::SliceExpr>(n)).x
            }
            ir::ODOT => {
                n = (assert_as<&ir::SelectorExpr>(n)).x
            }
            ir::OCONV | ir::OCONVIFACE | ir::OCONVNOP => {
                n = (assert_as<&ir::ConvExpr>(n)).x
            }
            ir::OADDR => {
                n = (assert_as<&ir::AddrExpr>(n)).x
            }
            ir::ODOTPTR => {
                n = (assert_as<&ir::SelectorExpr>(n)).x
            }
            ir::OINDEX | ir::OINDEXMAP => {
                n = (assert_as<&ir::IndexExpr>(n)).x
            }
            _ => {
                n = nil
            }
        }
    }
    return nil
}

// get_addressable_name_from_node is like getNameFromNode but returns nil if the node is not addressable.
function get_addressable_name_from_node(n: ir::Node) -> &ir::Name {
    {
        let name = get_name_from_node(n)
        if name != nil and ir::is_addressable(name) {
            return name
        }
    }
    return nil
}

// get_keep_alive_nodes analyzes an IR node and returns a list of nodes that must be kept alive.
function get_keep_alive_nodes(pos: src::XPos, n: ir::Node) -> ir::Nodes {
    let name = get_addressable_name_from_node(n)
    if name != nil {
        debug_name(name, pos)
        return [name]
    } else {
        {
            let (deref, ok) = try_as<&ir::StarExpr>(n)
            if ok and deref != nil {
                if base::flag.lower_m > 1 {
                    base::warnf_at(pos, "dereference will be kept alive")
                }
                return [deref]
            } else if base::flag.lower_m > 1 {
                base::warnf_at(pos, "expr is unknown to bloop pass")
            }
        }
    }
    return nil
}

// keep_alive_at returns a statement that is either curNode, or a
// block containing curNode followed by a call to runtime.KeepAlive for each
// node in ns. These calls ensure that nodes in ns will be live until
// after curNode's execution.
function keep_alive_at(ns: ir::Nodes, cur_node: ir::Node) -> ir::Node {
    if ns.length() == 0 {
        return cur_node
    }
    let pos = cur_node.pos()
    let mutable calls: ir::Nodes = [cur_node]
    for n in ns {
        if n == nil or n.sym() == nil or n.sym().is_blank() {
            continue
        }
        if not ir::is_addressable(n) {
            base::fatalf_at(n.pos(), "keepAliveAt: node %v is not addressable", n)
        }
        let arg = ir::new_conv_expr(pos, ir::OCONV, types::types[types::TUNSAFEPTR], typecheck::nod_addr(n))
        let mutable call_expr = assert_as<&ir::CallExpr>(typecheck::call(pos, typecheck::lookup_runtime("KeepAlive"), [arg], false))
        call_expr.is_compiler_var_live = true
        call_expr.no_inline = true
        calls = calls.appending(call_expr)
    }
    return ir::new_block_stmt(pos, calls)
}

function debug_name(mutable name: &ir::Name, pos: src::XPos) {
    if base::flag.lower_m > 1 {
        if name.linksym() != nil {
            base::warnf_at(pos, "%s will be kept alive", name.linksym().name)
        } else {
            base::warnf_at(pos, "expr will be kept alive")
        }
    }
}

// preserve_call_results assigns the results of a call statement to temporary variables to ensure they remain alive.
function preserve_call_results(cur_fn: &ir::Func, mutable call: &ir::CallExpr) -> ir::Node {
    let mutable ns: ir::Nodes = nil
    let mutable lhs = ir::Nodes::with_length(call.fun.type().num_results())
    for (i, res) in call.fun.type().results() {
        let tmp = typecheck::temp_at(call.mini_expr.mini_node.pos(), cur_fn, res.type)
        lhs[i] = tmp
        ns = ns.appending(tmp)
    }
    if base::flag.lower_m > 1 {
        let mutable plural = ""
        if call.fun.type().num_results() > 1 {
            plural = "s"
        }
        base::warnf_at(call.mini_expr.mini_node.pos(), "function result%s will be kept alive", plural)
    }
    let mutable assign = assert_as<&ir::AssignListStmt>(typecheck::assign_expr(ir::new_assign_list_stmt(call.mini_expr.mini_node.pos(), ir::OAS2, lhs, [call])))
    assign.def = true
    for tmp in lhs {
        assign.mini_stmt.ptr_init().append(typecheck::stmt(ir::new_decl(assign.mini_stmt.mini_node.pos(), ir::ODCL, assert_as<&ir::Name>(tmp))))
    }
    return keep_alive_at(ns, assign)
}

// preserve_call_args ensures the arguments of a call statement are kept alive by transforming them into temporaries if necessary.
function preserve_call_args(cur_fn: &ir::Func, mutable call: &ir::CallExpr) -> ir::Node {
    let mutable arg_tmps: ir::Nodes = nil
    let mutable names: ir::Nodes = nil
    let preserve_tmp = function(pos: src::XPos, n: ir::Node) -> ir::Node {
        let tmp = typecheck::temp_at(pos, cur_fn, n.type())
        let mutable assign = ir::new_assign_stmt(pos, tmp, n)
        assign.def = true
        assign.mini_stmt.ptr_init().append(typecheck::stmt(ir::new_decl(assign.mini_stmt.mini_node.pos(), ir::ODCL, tmp)))
        arg_tmps = arg_tmps.appending(typecheck::assign_expr(assign))
        names = names.appending(tmp)
        if base::flag.lower_m > 1 {
            base::warnf_at(call.mini_expr.mini_node.pos(), "function arg will be kept alive")
        }
        return tmp
    }
    for (i, a) in call.args {
        {
            let name = get_addressable_name_from_node(a)
            if name != nil {
                debug_name(name, call.mini_expr.mini_node.pos())
                names = names.appending(name)
            } else if a.op() == ir::OSLICELIT {
                let mutable s = assert_as<&ir::CompLitExpr>(a)
                let mutable ns: ir::Nodes = nil
                for (i, elem) in s.list {
                    {
                        let name = get_addressable_name_from_node(elem)
                        if name != nil {
                            debug_name(name, call.mini_expr.mini_node.pos())
                            ns = ns.appending(name)
                        } else {
                            s.list[i] = preserve_tmp(elem.pos(), elem)
                        }
                    }
                }
                names = names.extend(ns)
            } else {
                call.args[i] = preserve_tmp(call.mini_expr.mini_node.pos(), a)
            }
        }
    }
    if arg_tmps.length() > 0 {
        arg_tmps = arg_tmps.appending(call)
        return keep_alive_at(names, ir::new_block_stmt(call.mini_expr.mini_node.pos(), arg_tmps))
    }
    return keep_alive_at(names, call)
}

// preserve_stmt transforms stmt so that any names defined/assigned within it
// are used after stmt's execution, preventing their dead code elimination
// and dead store elimination. The return value is the transformed statement.
function preserve_stmt(cur_fn: &ir::Func, mutable stmt: ir::Node) -> ir::Node {
    when stmt is {
        &ir::AssignStmt as n => {
            if ir::is_blank(n.x) {
                let tmp = typecheck::temp_at(n.mini_stmt.mini_node.pos(), cur_fn, n.y.type())
                n.x = tmp
                n.def = true
                n.mini_stmt.ptr_init().append(typecheck::stmt(ir::new_decl(n.mini_stmt.mini_node.pos(), ir::ODCL, tmp)))
                stmt = typecheck::assign_expr(n)
                n = assert_as<&ir::AssignStmt>(stmt)
            }
            return keep_alive_at(get_keep_alive_nodes(n.mini_stmt.mini_node.pos(), n.x), n)
        }
        &ir::AssignListStmt as n => {
            let mutable ns: ir::Nodes = nil
            let mutable has_blank = false
            for (i, lhs) in n.lhs {
                if ir::is_blank(lhs) {
                    let mutable typ: &types::Type = nil
                    if n.rhs.length() == 1 and n.rhs[0].type() != nil and n.rhs[0].type().is_tuple() and n.lhs.length() == n.rhs[0].type().num_fields() {
                        typ = n.rhs[0].type().field(i).type
                    } else if n.rhs.length() == n.lhs.length() {
                        typ = n.rhs[i].type()
                    } else {
                        base::warnf_at(n.mini_stmt.mini_node.pos(), "unrecognized shape for assign list stmt for blank assignment")
                        continue
                    }
                    let tmp = typecheck::temp_at(n.mini_stmt.mini_node.pos(), cur_fn, typ)
                    n.lhs[i] = tmp
                    n.mini_stmt.ptr_init().append(typecheck::stmt(ir::new_decl(n.mini_stmt.mini_node.pos(), ir::ODCL, tmp)))
                    has_blank = true
                }
                ns = ns.extend(get_keep_alive_nodes(n.mini_stmt.mini_node.pos(), n.lhs[i]))
            }
            if has_blank {
                n.def = true
                stmt = typecheck::assign_expr(n)
                n = assert_as<&ir::AssignListStmt>(stmt)
            }
            return keep_alive_at(ns, n)
        }
        &ir::AssignOpStmt as n => {
            return keep_alive_at(get_keep_alive_nodes(n.mini_stmt.mini_node.pos(), n.x), n)
        }
        &ir::CallExpr as n => {
            if n.fun != nil and n.fun.type() != nil and n.fun.type().num_results() != 0 {
                return preserve_call_results(cur_fn, n)
            }
            return preserve_call_args(cur_fn, n)
        }
    }
    return stmt
}

function preserve_stmts(cur_fn: &ir::Func, mutable list: ir::Nodes) {
    for i in 0..<list.length() {
        list[i] = preserve_stmt(cur_fn, list[i])
    }
}

// is_testing_b_loop returns true if it matches the node as a
// testing.(*B).Loop. See issue #61515.
function is_testing_b_loop(t: ir::Node) -> boolean {
    if t.op() != ir::OFOR {
        return false
    }
    let (n_for, mutable ok) = try_as<&ir::ForStmt>(t)
    if not ok or n_for.cond == nil or n_for.cond.op() != ir::OCALLFUNC {
        return false
    }
    let mutable n: &ir::CallExpr = nil
    (n, ok) = try_as<&ir::CallExpr>(n_for.cond)
    if not ok or n.fun == nil or n.fun.op() != ir::OMETHEXPR {
        return false
    }
    let mutable name = ir::method_expr_name(n.fun)
    if name == nil {
        return false
    }
    {
        let f_sym = name.sym()
        if f_sym != nil and name.class == ir::PFUNC and f_sym.pkg != nil and f_sym.name == "(*B).Loop" and f_sym.pkg.path == "testing" {
            return true
        }
    }
    return false
}

struct Editor {
    in_bloop: boolean,
    cur_fn: &ir::Func,
}

function (mutable e: Editor).edit(n: ir::Node) -> ir::Node {
    e.in_bloop = is_testing_b_loop(n) or e.in_bloop
    ir::edit_children(n, e.edit)
    if e.in_bloop {
        when n is {
            &ir::ForStmt as n => {
                preserve_stmts(e.cur_fn, n.body)
            }
            &ir::IfStmt as n => {
                preserve_stmts(e.cur_fn, n.body)
                preserve_stmts(e.cur_fn, n.else)
            }
            &ir::BlockStmt as n => {
                preserve_stmts(e.cur_fn, n.list)
            }
            &ir::CaseClause as n => {
                preserve_stmts(e.cur_fn, n.list)
                preserve_stmts(e.cur_fn, n.body)
            }
            &ir::CommClause as n => {
                preserve_stmts(e.cur_fn, n.body)
            }
            &ir::RangeStmt as n => {
                preserve_stmts(e.cur_fn, n.body)
            }
        }
    }
    return n
}

// walk performs a walk on all functions in the package
// if it imports testing and wrap the results of all qualified
// statements in a runtime.KeepAlive intrinsic call. See package
// doc for more details.
// for b.Loop() {...}
// loop's body.
export function walk(pkg: &ir::Package) {
    let mutable has_testing = false
    for i in pkg.imports {
        if i.path == "testing" {
            has_testing = true
            break
        }
    }
    if not has_testing {
        return
    }
    for fn in pkg.funcs {
        let e = Editor { in_bloop: false, cur_fn: fn }
        ir::edit_children(fn, e.edit)
        if ir::match_ast_dump(fn, "bloop") {
            ir::ast_dump(fn, "bloop, " + ir::func_name(fn))
        }
    }
}
