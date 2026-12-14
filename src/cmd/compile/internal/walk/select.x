// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/walk/select.go
module walk

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.src

function walk_select(mutable sel: &ir::SelectStmt) {
    let lno = ir::set_pos(sel)
    if sel.mini_stmt.mini_node.walked() {
        base::fatalf("double walkSelect")
    }
    sel.mini_stmt.mini_node.set_walked(true)
    let mutable init = ir::take_init(sel)
    init = init.extend(walk_select_cases(sel.cases))
    sel.cases = nil
    sel.compiled = init
    walk_stmt_list(sel.compiled)
    base::pos = lno
}

function walk_select_cases(cases: [&ir::CommClause]) -> [ir::Node] {
    let mutable ncas = cases.length()
    let sellineno = base::pos
    if ncas == 0 {
        return [mkcallstmt("block")]
    }
    if ncas == 1 {
        let mutable cas = cases[0]
        ir::set_pos(cas)
        let mutable l = cas.mini_stmt.init()
        if cas.comm != nil {
            let mutable n = cas.comm
            l = l.extend(ir::take_init(n))
            when n.op() is {
                ir::OSEND => {
                }
                ir::OSELRECV2 => {
                    let mutable r = assert_as<&ir::AssignListStmt>(n)
                    if ir::is_blank(r.lhs[0]) and ir::is_blank(r.lhs[1]) {
                        n = r.rhs[0]
                        break
                    }
                    r.set_op(ir::OAS2_RECV)
                }
                _ => {
                    base::fatalf("select %v", n.op())
                }
            }
            l = l.appending(n)
        }
        l = l.extend(cas.body)
        l = l.appending(ir::new_branch_stmt(base::pos, ir::OBREAK, nil))
        return l
    }
    let mutable dflt: &ir::CommClause = nil
    for cas in cases {
        ir::set_pos(cas)
        let n = cas.comm
        if n == nil {
            dflt = cas
            continue
        }
        when n.op() is {
            ir::OSEND => {
                let mutable n = assert_as<&ir::SendStmt>(n)
                n.value = typecheck::nod_addr(n.value)
                n.value = typecheck::expr(n.value)
            }
            ir::OSELRECV2 => {
                let mutable n = assert_as<&ir::AssignListStmt>(n)
                if not ir::is_blank(n.lhs[0]) {
                    n.lhs[0] = typecheck::nod_addr(n.lhs[0])
                    n.lhs[0] = typecheck::expr(n.lhs[0])
                }
            }
        }
    }
    if ncas == 2 and dflt != nil {
        let mutable cas = cases[0]
        if cas == dflt {
            cas = cases[1]
        }
        let n = cas.comm
        ir::set_pos(n)
        let mutable r = ir::new_if_stmt(base::pos, nil, nil, nil)
        r.mini_stmt.set_init(cas.mini_stmt.init())
        let mutable cond: ir::Node = nil
        when n.op() is {
            ir::OSEND => {
                let n = assert_as<&ir::SendStmt>(n)
                let ch = n.chan
                cond = mkcall1(chanfn("selectnbsend", 2, ch.type()), types::types[types::TBOOL], r.mini_stmt.ptr_init(), ch, n.value)
            }
            ir::OSELRECV2 => {
                let n = assert_as<&ir::AssignListStmt>(n)
                let recv = assert_as<&ir::UnaryExpr>(n.rhs[0])
                let ch = recv.x
                let mutable elem = n.lhs[0]
                if ir::is_blank(elem) {
                    elem = typecheck::nod_nil()
                }
                cond = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TBOOL])
                let fn = chanfn("selectnbrecv", 2, ch.type())
                let call = mkcall1(fn, fn.type().results_tuple(), r.mini_stmt.ptr_init(), elem, ch)
                let as = ir::new_assign_list_stmt(r.mini_stmt.mini_node.pos(), ir::OAS2, [cond, n.lhs[1]], [call])
                r.mini_stmt.ptr_init().append(typecheck::stmt(as))
            }
            _ => {
                base::fatalf("select %v", n.op())
            }
        }
        r.cond = typecheck::expr(cond)
        r.body = cas.body
        r.else = dflt.mini_stmt.init().extend(dflt.body)
        return [r, ir::new_branch_stmt(base::pos, ir::OBREAK, nil)]
    }
    if dflt != nil {
        ncas -= 1
    }
    let mutable casorder = ([&ir::CommClause])::with_length(ncas)
    let mutable nsends = 0
    let mutable nrecvs = 0
    let mutable init: [ir::Node] = nil
    base::pos = sellineno
    let selv = typecheck::temp_at(base::pos, ir::cur_func, types::new_array(scasetype(), ncas as int64))
    init = init.appending(typecheck::stmt(ir::new_assign_stmt(base::pos, selv, nil)))
    let order = typecheck::temp_at(base::pos, ir::cur_func, types::new_array(types::types[types::TUINT16], 2 * (ncas as int64)))
    let mutable pc0: ir::Node = nil
    let mutable pcs: ir::Node = nil
    if base::flag.race {
        pcs = typecheck::temp_at(base::pos, ir::cur_func, types::new_array(types::types[types::TUINTPTR], ncas as int64))
        pc0 = typecheck::expr(typecheck::nod_addr(ir::new_index_expr(base::pos, pcs, ir::new_int(base::pos, 0))))
    } else {
        pc0 = typecheck::nod_nil()
    }
    for cas in cases {
        ir::set_pos(cas)
        init = init.extend(ir::take_init(cas))
        let n = cas.comm
        if n == nil {
            continue
        }
        let mutable i: integer = 0
        let mutable c: ir::Node = nil
        let mutable elem: ir::Node = nil
        when n.op() is {
            ir::OSEND => {
                let n = assert_as<&ir::SendStmt>(n)
                i = nsends
                nsends += 1
                c = n.chan
                elem = n.value
            }
            ir::OSELRECV2 => {
                let n = assert_as<&ir::AssignListStmt>(n)
                nrecvs += 1
                i = ncas - nrecvs
                let recv = assert_as<&ir::UnaryExpr>(n.rhs[0])
                c = recv.x
                elem = n.lhs[0]
            }
            _ => {
                base::fatalf("select %v", n.op())
            }
        }
        casorder[i] = cas
        let set_field = function(f: string, val: ir::Node) {
            let r = ir::new_assign_stmt(base::pos, ir::new_selector_expr(base::pos, ir::ODOT, ir::new_index_expr(base::pos, selv, ir::new_int(base::pos, i as int64)), typecheck::lookup(f)), val)
            init = init.appending(typecheck::stmt(r))
        }
        c = typecheck::conv_nop(c, types::types[types::TUNSAFEPTR])
        set_field("c", c)
        if not ir::is_blank(elem) {
            elem = typecheck::conv_nop(elem, types::types[types::TUNSAFEPTR])
            set_field("elem", elem)
        }
        if base::flag.race {
            let r = mkcallstmt("selectsetpc", typecheck::nod_addr(ir::new_index_expr(base::pos, pcs, ir::new_int(base::pos, i as int64))))
            init = init.appending(r)
        }
    }
    if nsends + nrecvs != ncas {
        base::fatalf("walkSelectCases: miscount: %v + %v != %v", nsends, nrecvs, ncas)
    }
    base::pos = sellineno
    let chosen = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TINT])
    let recv_ok = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TBOOL])
    let mutable r = ir::new_assign_list_stmt(base::pos, ir::OAS2, nil, nil)
    r.lhs = [chosen, recv_ok]
    let mutable fn = typecheck::lookup_runtime("selectgo")
    let mutable fn_init: ir::Nodes = nil
    r.rhs = [mkcall1(fn, fn.mini_expr.type().results_tuple(), &fn_init, byte_ptr_to_index(selv, 0), byte_ptr_to_index(order, 0), pc0, ir::new_int(base::pos, nsends as int64), ir::new_int(base::pos, nrecvs as int64), ir::new_bool(base::pos, dflt == nil))]
    init = init.extend(fn_init)
    init = init.appending(typecheck::stmt(r))
    let dispatch = function(mutable cond: ir::Node, mutable cas: &ir::CommClause) {
        let mutable list: ir::Nodes = nil
        {
            let n = cas.comm
            if n != nil and n.op() == ir::OSELRECV2 {
                let n = assert_as<&ir::AssignListStmt>(n)
                if not ir::is_blank(n.lhs[1]) {
                    let x = ir::new_assign_stmt(base::pos, n.lhs[1], recv_ok)
                    list.append(typecheck::stmt(x))
                }
            }
        }
        list.append(cas.body.take()...)
        list.append(ir::new_branch_stmt(base::pos, ir::OBREAK, nil))
        let mutable r: ir::Node = nil
        if cond != nil {
            cond = typecheck::expr(cond)
            cond = typecheck::default_lit(cond, nil)
            r = ir::new_if_stmt(base::pos, cond, list, nil)
        } else {
            r = ir::new_block_stmt(base::pos, list)
        }
        init = init.appending(r)
    }
    if dflt != nil {
        ir::set_pos(dflt)
        dispatch(ir::new_binary_expr(base::pos, ir::OLT, chosen, ir::new_int(base::pos, 0)), dflt)
    }
    for (i, cas) in casorder {
        ir::set_pos(cas)
        if i == casorder.length() - 1 {
            dispatch(nil, cas)
            break
        }
        dispatch(ir::new_binary_expr(base::pos, ir::OEQ, chosen, ir::new_int(base::pos, i as int64)), cas)
    }
    return init
}

// byte_ptr_to_index returns a Node representing "(*byte)(&n[i])".
function byte_ptr_to_index(n: ir::Node, i: int64) -> ir::Node {
    let s = typecheck::nod_addr(ir::new_index_expr(base::pos, n, ir::new_int(base::pos, i)))
    let t = types::new_ptr(types::types[types::TUINT8])
    return typecheck::conv_nop(s, t)
}

let mutable scase: &types::Type = nil

// Keep in sync with src/runtime/select.go.
function scasetype() -> &types::Type {
    if scase == nil {
        let mutable n = ir::new_decl_name_at(src::no_x_pos, ir::OTYPE, ir::pkgs.runtime.lookup("scase"))
        scase = types::new_named(n)
        n.mini_expr.set_type(scase)
        n.mini_expr.mini_node.set_typecheck(1)
        scase.set_underlying(types::new_struct([types::new_field(base::pos, typecheck::lookup("c"), types::types[types::TUNSAFEPTR]), types::new_field(base::pos, typecheck::lookup("elem"), types::types[types::TUNSAFEPTR])]))
    }
    return scase
}
