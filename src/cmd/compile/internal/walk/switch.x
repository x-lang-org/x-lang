// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/walk/switch.go
module walk

import cmp
import fmt
import go.constant
import go.token
import math
import math.bits
import slices
import sort
import strings
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.objw
import cmd.compile.internal.reflectdata
import cmd.compile.internal.rttype
import cmd.compile.internal.ssagen
import cmd.compile.internal.staticdata
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.src

// walk_switch walks a switch statement.
function walk_switch(mutable sw: &ir::SwitchStmt) {
    if sw.mini_stmt.mini_node.walked() {
        return
    }
    sw.mini_stmt.mini_node.set_walked(true)
    if sw.tag != nil and sw.tag.op() == ir::OTYPESW {
        walk_switch_type(sw)
    } else {
        walk_switch_expr(sw)
    }
}

// walk_switch_expr generates an AST implementing sw.  sw is an
// expression switch.
function walk_switch_expr(mutable sw: &ir::SwitchStmt) {
    let lno = ir::set_pos(sw)
    let mutable cond = sw.tag
    sw.tag = nil
    if cond == nil {
        cond = ir::new_bool(base::pos, true)
        cond = typecheck::expr(cond)
        cond = typecheck::default_lit(cond, nil)
    }
    if cond.op() == ir::OBYTES2_STR and all_case_exprs_are_side_effect_free(sw) {
        let mutable cond = assert_as<&ir::ConvExpr>(cond)
        cond.set_op(ir::OBYTES2_STRTMP)
    }
    cond = walk_expr(cond, sw.mini_stmt.ptr_init())
    if cond.op() != ir::OLITERAL and cond.op() != ir::ONIL {
        cond = copy_expr(cond, cond.type(), &sw.compiled)
    }
    base::pos = lno
    try_lookup_table(sw, cond)
    let mutable s = ExprSwitch { pos: lno, exprname: cond }
    let mutable default_goto: ir::Node = nil
    let mutable body: ir::Nodes = nil
    for ncase in sw.cases {
        let label = typecheck::auto_label(".s")
        let jmp = ir::new_branch_stmt(ncase.mini_stmt.mini_node.pos(), ir::OGOTO, label)
        if ncase.list.length() == 0 {
            if default_goto != nil {
                base::fatalf("duplicate default case not detected during typechecking")
            }
            default_goto = jmp
        }
        for (i, n1) in ncase.list {
            let mutable rtype: ir::Node = nil
            if i < ncase.r_types.length() {
                rtype = ncase.r_types[i]
            }
            s.add(ncase.mini_stmt.mini_node.pos(), n1, rtype, jmp)
        }
        body.append(ir::new_label_stmt(ncase.mini_stmt.mini_node.pos(), label))
        body.append(ncase.body...)
        {
            let (fall, pos) = ends_in_fallthrough(ncase.body)
            if not fall {
                let mutable br = ir::new_branch_stmt(base::pos, ir::OBREAK, nil)
                br.mini_stmt.mini_node.set_pos(pos)
                body.append(br)
            }
        }
    }
    sw.cases = nil
    if default_goto == nil {
        let mutable br = ir::new_branch_stmt(base::pos, ir::OBREAK, nil)
        br.mini_stmt.mini_node.set_pos(br.mini_stmt.mini_node.pos().with_not_stmt())
        default_goto = br
    }
    s.emit(&sw.compiled)
    sw.compiled.append(default_goto)
    sw.compiled.append(body.take()...)
    walk_stmt_list(sw.compiled)
}

// An exprSwitch walks an expression switch.
struct ExprSwitch {
    pos: src::XPos,
    exprname: ir::Node,
    done: ir::Nodes,
    clauses: [ExprClause],
}

struct ExprClause {
    pos: src::XPos,
    lo: ir::Node,
    hi: ir::Node,
    rtype: ir::Node,
    jmp: ir::Node,
}

export function (mutable s: &ExprSwitch).add(pos: src::XPos, expr: ir::Node, rtype: ir::Node, jmp: ir::Node) {
    let c = ExprClause { pos: pos, lo: expr, hi: expr, rtype: rtype, jmp: jmp }
    if types::is_ordered[s.exprname.type().kind()] and expr.op() == ir::OLITERAL {
        s.clauses = s.clauses.appending(c)
        return
    }
    s.flush()
    s.clauses = s.clauses.appending(c)
    s.flush()
}

export function (mutable s: &ExprSwitch).emit(mutable out: &ir::Nodes) {
    s.flush()
    out.append(s.done.take()...)
}

function (mutable s: &ExprSwitch).flush() {
    let mutable cc = s.clauses
    s.clauses = nil
    if cc.length() == 0 {
        return
    }
    if s.exprname.type().is_string() and cc.length() >= 2 {
        slices::sort_func(cc, function(a: ExprClause, b: ExprClause) -> integer {
            let si = ir::string_val(a.lo)
            let sj = ir::string_val(b.lo)
            if si.length() != sj.length() {
                return cmp::compare(si.length(), sj.length())
            }
            return strings::compare(si, sj)
        })
        let run_len = function(run: [ExprClause]) -> int64 {
            return ir::string_val(run[0].lo).length() as int64
        }
        let mutable runs: [[ExprClause]] = nil
        let mutable start = 0
        {
            let mutable i = 1
            while i < cc.length() {
                if run_len(cc[start..]) != run_len(cc[i..]) {
                    runs = runs.appending(cc[start..<i])
                    start = i
                }
                i += 1
            }
        }
        runs = runs.appending(cc[start..])
        let outer_label = typecheck::auto_label(".s")
        let end_label = typecheck::auto_label(".s")
        s.done.append(ir::new_branch_stmt(s.pos, ir::OGOTO, outer_label))
        let mutable outer = ExprSwitch {}
        outer.exprname = ir::new_unary_expr(s.pos, ir::OLEN, s.exprname)
        outer.exprname.set_type(types::types[types::TINT])
        for run in runs {
            let label = typecheck::auto_label(".s")
            let pos = run[0].pos
            s.done.append(ir::new_label_stmt(pos, label))
            string_search(s.exprname, run, &s.done)
            s.done.append(ir::new_branch_stmt(pos, ir::OGOTO, end_label))
            let cas = ir::new_int(pos, run_len(run))
            let jmp = ir::new_branch_stmt(pos, ir::OGOTO, label)
            outer.add(pos, cas, nil, jmp)
        }
        s.done.append(ir::new_label_stmt(s.pos, outer_label))
        outer.emit(&s.done)
        s.done.append(ir::new_label_stmt(s.pos, end_label))
        return
    }
    sort::slice(cc, function(i: integer, j: integer) -> boolean {
        return constant::compare(cc[i].lo.val(), token::LSS, cc[j].lo.val())
    })
    if s.exprname.type().is_integer() {
        let consecutive = function(last: constant::Value, next: constant::Value) -> boolean {
            let delta = constant::binary_op(next, token::SUB, last)
            return constant::compare(delta, token::EQL, constant::make_int64(1))
        }
        let mutable merged = cc[..<1]
        for c in cc[1..] {
            let mutable last = &merged[merged.length() - 1]
            if last.jmp == c.jmp and consecutive(last.hi.val(), c.lo.val()) {
                last.hi = c.lo
            } else {
                merged = merged.appending(c)
            }
        }
        cc = merged
    }
    s.search(cc, &s.done)
}

function (mutable s: &ExprSwitch).search(mutable cc: [ExprClause], out: &ir::Nodes) {
    if s.try_jump_table(cc, out) {
        return
    }
    binary_search(cc.length(), out, function(i: integer) -> ir::Node {
        return ir::new_binary_expr(base::pos, ir::OLE, s.exprname, cc[i - 1].hi)
    }, function(i: integer, mutable nif: &ir::IfStmt) {
        let mutable c = &cc[i]
        nif.cond = c.test(s.exprname)
        nif.body = [c.jmp]
    })
}

// Try to implement the clauses with a jump table. Returns true if successful.
function (s: &ExprSwitch).try_jump_table(cc: [ExprClause], mutable out: &ir::Nodes) -> boolean {
    const MIN_CASES = 8
    const MIN_DENSITY = 4
    if base::flag.n != 0 or not ssagen::arch.link_arch.arch.can_jump_table or base::ctxt.retpoline {
        return false
    }
    if cc.length() < MIN_CASES {
        return false
    }
    if cc[0].lo.val().kind() != constant::INT {
        return false
    }
    if s.exprname.type().size() > types::ptr_size as int64 {
        return false
    }
    let min = cc[0].lo.val()
    let max = cc[cc.length() - 1].hi.val()
    let width = constant::binary_op(constant::binary_op(max, token::SUB, min), token::ADD, constant::make_int64(1))
    let limit = constant::make_int64((cc.length() as int64) * MIN_DENSITY)
    if constant::compare(width, token::GTR, limit) {
        return false
    }
    let mutable jt = ir::new_jump_table_stmt(base::pos, s.exprname)
    for c in cc {
        let mutable jmp = assert_as<&ir::BranchStmt>(c.jmp)
        if jmp.mini_stmt.mini_node.op() != ir::OGOTO or jmp.label == nil {
            panic("bad switch case body")
        }
        {
            let mutable i = c.lo.val()
            while constant::compare(i, token::LEQ, c.hi.val()) {
                jt.cases = jt.cases.appending(i)
                jt.targets = jt.targets.appending(jmp.label)
                i = constant::binary_op(i, token::ADD, constant::make_int64(1))
            }
        }
    }
    out.append(jt)
    return true
}

// try_lookup_table attempts to replace constant-returning cases of an integer
// switch with a static lookup table. Cases whose bodies are a single "return
// <int constant>" are served from a read-only array, eliminating branching.
// Remaining cases (non-constant bodies, default) are left in sw.Cases for
// normal switch compilation.
// For example:
// switch x {
// case 0: return 10
// case 1: return 20
// case 2, 3: return 30
// default: return -1
// }
// Becomes:
// var table = [4]int{10, 20, 30, 30}
// if uint(x) < 4 { return table[x] }
// // remaining switch for default
// Partial optimization also works when some cases have non-constant bodies:
// switch x {
// case 1: return 1
// case 2: return 4
// case 3: sideEffect(); return 9
// ...
// default: return x * x
// }
// Becomes:
// var table = [8]int{1, 4, 0, ...}
// var mask  = [8]uint8{1, 1, 0, ...}
// if uint(x-1) <= 7 && mask[x-1] != 0 { return table[x-1] }
// // remaining switch for case 3 + default
function try_lookup_table(mutable sw: &ir::SwitchStmt, cond: ir::Node) {
    const MIN_CASES = 4
    if base::flag.n != 0 {
        return
    }
    if not cond.type().is_integer() {
        return
    }
    if cond.type().size() > types::ptr_size as int64 {
        return
    }
    let mutable fn = ir::cur_func
    if fn == nil or fn.type().num_results() != 1 {
        return
    }
    let mutable result_type = fn.type().results()[0].type
    let mutable const_set = ({int64: ir::Node})::new()
    let mutable const_case_set = ({integer: boolean})::new()
    let mutable exclude_set = ({int64: boolean})::new()
    let mutable default_val: ir::Node = nil
    let mutable min_val = math::MAX_INT64 as int64
    let mutable max_val = math::MIN_INT64 as int64
    let mutable exclude_next_case: boolean = false
    for (i, ncase) in sw.cases {
        let is_fallthrough_target = exclude_next_case
        (exclude_next_case, _) = ends_in_fallthrough(ncase.body)
        if ncase.list.length() == 0 {
            if is_const_return(ncase) and not is_fallthrough_target {
                default_val = (assert_as<&ir::ReturnStmt>(ncase.body[0])).results[0]
            }
            continue
        }
        let (vals, ok) = const_int_case_vals(ncase)
        if not ok {
            return
        }
        if not is_const_return(ncase) or is_fallthrough_target or exclude_next_case {
            for v in vals {
                exclude_set[v] = true
            }
            continue
        }
        let ret_val = (assert_as<&ir::ReturnStmt>(ncase.body[0])).results[0]
        for v in vals {
            const_set[v] = ret_val
            min_val = min(min_val, v)
            max_val = max(max_val, v)
        }
        const_case_set[i] = true
    }
    if const_set.length() < MIN_CASES {
        return
    }
    let table_size = max_val - min_val + 1
    if table_size <= 0 or not is_switch_dense(const_set.length() as int64, table_size) {
        return
    }
    let tab_type = types::new_array(result_type, table_size)
    let mutable tab_name = readonlystaticname(tab_type)
    let elem_size = result_type.size() as integer
    let max_bitmask_size = (types::ptr_size * 8) as int64
    let mutable need_mask: boolean = false
    let mutable bitmask: uint64 = 0
    let mutable valid_slots = ([boolean])::with_length(table_size)
    tab_name.linksym().write_int(base::ctxt, table_size * (elem_size as int64) - 1, 1, 0)
    {
        let mutable i: int64 = 0
        while i < table_size {
            let case_val = min_val + i
            if exclude_set[case_val] {
                need_mask = true
            } else {
                let mutable val = const_set[case_val]
                if val == nil {
                    if default_val == nil {
                        need_mask = true
                        i += 1
                        continue
                    }
                    val = default_val
                }
                staticdata::init_const(tab_name, i * (elem_size as int64), val, elem_size)
                valid_slots[i] = true
                bitmask |= 1 << (i as uint)
            }
            i += 1
        }
    }
    let mutable mask_name: &ir::Name = nil
    let use_bitmask = need_mask and table_size <= max_bitmask_size
    if need_mask and not use_bitmask {
        let mask_type = types::new_array(types::types[types::TUINT8], table_size)
        mask_name = readonlystaticname(mask_type)
        let mutable mask_sym = mask_name.linksym()
        {
            let mutable i: int64 = 0
            while i < table_size {
                let mutable v: uint8 = 0
                if valid_slots[i] {
                    v = 1
                }
                mask_sym.write_int(base::ctxt, i, 1, v as int64)
                i += 1
            }
        }
    }
    let pos = sw.mini_stmt.mini_node.pos()
    let int_type = types::types[types::TINT]
    let wide_cond = typecheck::conv(cond, int_type)
    let mutable idx: ir::Node = nil
    if min_val != 0 {
        let min_lit = ir::new_basic_lit(pos, int_type, constant::make_int64(min_val))
        idx = typecheck::expr(ir::new_binary_expr(pos, ir::OSUB, wide_cond, min_lit))
    } else {
        idx = wide_cond
    }
    let uint_type = types::types[types::TUINT]
    let mutable uidx = typecheck::conv(idx, uint_type)
    uidx = copy_expr(uidx, uint_type, &sw.compiled)
    let range_lit = ir::new_basic_lit(pos, uint_type, constant::make_uint64((max_val - min_val) as uint64))
    let mutable bounds_check = typecheck::expr(ir::new_binary_expr(pos, ir::OLE, uidx, range_lit))
    bounds_check = typecheck::default_lit(bounds_check, nil)
    let mutable lookup = ir::new_index_expr(pos, tab_name, uidx)
    lookup.mini_expr.set_bounded(true)
    lookup = assert_as<&ir::IndexExpr>(typecheck::expr(lookup))
    let ret_stmt = ir::new_return_stmt(pos, [lookup])
    let mutable if_body: [ir::Node] = nil
    if need_mask {
        let mutable mask_check: ir::Node = nil
        if use_bitmask {
            let bitmask_type = types::types[types::TUINTPTR]
            let bitmask_lit = ir::new_basic_lit(pos, bitmask_type, constant::make_uint64(bitmask))
            let shifted = typecheck::expr(ir::new_binary_expr(pos, ir::ORSH, bitmask_lit, uidx))
            let one = ir::new_basic_lit(pos, bitmask_type, constant::make_uint64(1))
            let masked = typecheck::expr(ir::new_binary_expr(pos, ir::OAND, shifted, one))
            let zero = ir::new_basic_lit(pos, bitmask_type, constant::make_uint64(0))
            mask_check = typecheck::expr(ir::new_binary_expr(pos, ir::ONE, masked, zero))
        } else {
            let mutable mask_lookup = ir::new_index_expr(pos, mask_name, uidx)
            mask_lookup.mini_expr.set_bounded(true)
            mask_lookup = assert_as<&ir::IndexExpr>(typecheck::expr(mask_lookup))
            let zero = ir::new_basic_lit(pos, types::types[types::TUINT8], constant::make_int64(0))
            mask_check = typecheck::expr(ir::new_binary_expr(pos, ir::ONE, mask_lookup, zero))
        }
        mask_check = typecheck::default_lit(mask_check, nil)
        let inner_if = ir::new_if_stmt(pos, mask_check, [ret_stmt], nil)
        if_body = [inner_if]
    } else {
        if_body = [ret_stmt]
    }
    let outer_if = ir::new_if_stmt(pos, bounds_check, if_body, nil)
    sw.compiled.append(outer_if)
    let mutable new_cases = ([&ir::CaseClause])::with_capacity(sw.cases.length() - const_case_set.length())
    for (i, ncase) in sw.cases {
        if not const_case_set[i] {
            new_cases = new_cases.appending(ncase)
        }
    }
    sw.cases = new_cases
}

// is_switch_dense reports whether a lookup table with tableSize entries
// for numCases cases is dense enough to be worth building.
// It requires at least 40% of table slots to be used, matching the
// density threshold used by LLVM's SimplifyCFG.
function is_switch_dense(num_cases: int64, table_size: int64) -> boolean {
    const MIN_DENSITY = 40
    if table_size >= math::MAX_INT64 / 100 {
        return false
    }
    return num_cases * 100 >= table_size * MIN_DENSITY
}

// is_const_return reports whether ncase has a body that is a single
// return statement returning one constant.
function is_const_return(ncase: &ir::CaseClause) -> boolean {
    if ncase.body.length() != 1 {
        return false
    }
    let (ret, ok) = try_as<&ir::ReturnStmt>(ncase.body[0])
    if not ok or ret.results.length() != 1 {
        return false
    }
    return ret.results[0].op() == ir::OLITERAL
}

// const_int_case_vals returns the int64 values of all case expressions in
// ncase, if they are all integer constants. Returns ok=false if any
// case expression is not a constant integer.
function const_int_case_vals(ncase: &ir::CaseClause) -> ([int64], boolean) {
    let mutable vals: [int64] = nil
    for n1 in ncase.list {
        if n1.op() != ir::OLITERAL or n1.val().kind() != constant::INT {
            return (nil, false)
        }
        let (v, fit) = constant::int64_val(n1.val())
        if not fit {
            return (nil, false)
        }
        vals = vals.appending(v)
    }
    return (vals, true)
}

function (c: &ExprClause).test(exprname: ir::Node) -> ir::Node {
    if c.hi != c.lo {
        let low = ir::new_binary_expr(c.pos, ir::OGE, exprname, c.lo)
        let high = ir::new_binary_expr(c.pos, ir::OLE, exprname, c.hi)
        return ir::new_logical_expr(c.pos, ir::OANDAND, low, high)
    }
    if ir::is_const(exprname, constant::BOOL) and not c.lo.type().is_interface() {
        if ir::bool_val(exprname) {
            return c.lo
        } else {
            return ir::new_unary_expr(c.pos, ir::ONOT, c.lo)
        }
    }
    let mutable n = ir::new_binary_expr(c.pos, ir::OEQ, exprname, c.lo)
    n.r_type = c.rtype
    return n
}

function all_case_exprs_are_side_effect_free(sw: &ir::SwitchStmt) -> boolean {
    for ncase in sw.cases {
        for v in ncase.list {
            if v.op() != ir::OLITERAL {
                return false
            }
        }
    }
    return true
}

// ends_in_fallthrough reports whether stmts ends with a "fallthrough" statement.
function ends_in_fallthrough(stmts: [ir::Node]) -> (boolean, src::XPos) {
    if stmts.length() == 0 {
        return (false, src::no_x_pos)
    }
    let i = stmts.length() - 1
    return (stmts[i].op() == ir::OFALL, stmts[i].pos())
}

// walk_switch_type generates an AST that implements sw, where sw is a
// type switch.
function walk_switch_type(mutable sw: &ir::SwitchStmt) {
    let mutable s = TypeSwitch {}
    let orig_src = (assert_as<&ir::TypeSwitchGuard>(sw.tag)).x
    s.src_name = orig_src
    s.src_name = walk_expr(s.src_name, sw.mini_stmt.ptr_init())
    s.src_name = copy_expr(s.src_name, s.src_name.type(), &sw.compiled)
    s.ok_name = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TBOOL])
    s.itab_name = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TUINT8].ptr_to())
    let src_itab = ir::new_unary_expr(base::pos, ir::OITAB, s.src_name)
    let mutable src_data = ir::new_unary_expr(base::pos, ir::OIDATA, s.src_name)
    src_data.mini_expr.set_type(types::types[types::TUINT8].ptr_to())
    src_data.mini_expr.mini_node.set_typecheck(1)
    let mutable if_nil = ir::new_if_stmt(base::pos, nil, nil, nil)
    if_nil.cond = ir::new_binary_expr(base::pos, ir::OEQ, src_itab, typecheck::nod_nil())
    base::pos = base::pos.with_not_stmt()
    if_nil.cond = typecheck::expr(if_nil.cond)
    if_nil.cond = typecheck::default_lit(if_nil.cond, nil)
    sw.compiled.append(if_nil)
    let mutable dot_hash = type_hash_field_of(base::pos, src_itab)
    s.hash_name = copy_expr(dot_hash, dot_hash.mini_expr.type(), &sw.compiled)
    let mutable labels = ([&types::Sym])::with_length(sw.cases.length())
    for i in 0..<sw.cases.length() {
        labels[i] = typecheck::auto_label(".s")
    }
    let br = ir::new_branch_stmt(base::pos, ir::OBREAK, nil)
    // Assemble a list of all the types we're looking for.
    // This pass flattens the case lists, as well as handles
    // some unusual cases, like default and nil cases.
    struct OneCase {
        pos: src::XPos,
        jmp: ir::Node,
        typ: ir::Node,
        val: ir::Node,
        idx: integer,
    }
    let mutable cases: [OneCase] = nil
    let mutable default_goto: ir::Node = nil
    let mutable nil_goto: ir::Node = nil
    for (i, ncase) in sw.cases {
        let jmp = ir::new_branch_stmt(ncase.mini_stmt.mini_node.pos(), ir::OGOTO, labels[i])
        if ncase.list.length() == 0 {
            if default_goto != nil {
                base::fatalf("duplicate default case not detected during typechecking")
            }
            default_goto = jmp
        }
        for n1 in ncase.list {
            if ir::is_nil(n1) {
                if nil_goto != nil {
                    base::fatalf("duplicate nil case not detected during typechecking")
                }
                nil_goto = jmp
                continue
            }
            let mutable idx = -1
            let mutable val: ir::Node = nil
            if ncase.list.length() == 1 and ncase.list[0].op() == ir::ODYNAMICTYPE and ncase.var != nil {
                val = typecheck::temp_at(ncase.mini_stmt.mini_node.pos(), ir::cur_func, ncase.var.mini_expr.type())
                idx = i
            }
            cases = cases.appending(OneCase { pos: ncase.mini_stmt.mini_node.pos(), typ: n1, jmp: jmp, val: val, idx: idx })
        }
    }
    if default_goto == nil {
        default_goto = br
    }
    if nil_goto == nil {
        nil_goto = default_goto
    }
    if_nil.body = [nil_goto]
    let mutable concrete_cases: [OneCase] = nil
    let mutable interface_cases: [OneCase] = nil
    let flush = function() {
        if concrete_cases.length() > 0 {
            let mutable clauses: [TypeClause] = nil
            for c in concrete_cases {
                let as = ir::new_assign_list_stmt(c.pos, ir::OAS2, [ir::blank_node, s.ok_name], [ir::new_type_assert_expr(c.pos, s.src_name, c.typ.type())])
                let nif = ir::new_if_stmt(c.pos, s.ok_name, [c.jmp], nil)
                clauses = clauses.appending(TypeClause { hash: types::type_hash(c.typ.type()), body: [typecheck::stmt(as), typecheck::stmt(nif)] })
            }
            s.flush(clauses, &sw.compiled)
            concrete_cases = concrete_cases[..<0]
        }
        let mutable any_goto: ir::Node = nil
        if interface_cases.length() > 0 and interface_cases[interface_cases.length() - 1].typ.type().is_empty_interface() {
            any_goto = interface_cases[interface_cases.length() - 1].jmp
            interface_cases = interface_cases[..<interface_cases.length() - 1]
        }
        if interface_cases.length() > 0 {
            let mutable lsym = types::local_pkg.lookup(fmt::sprintf(".interfaceSwitch.%d", interface_switch_gen)).linksym_abi(obj::ABI0)
            interface_switch_gen += 1
            let c = rttype::new_cursor(lsym, 0, rttype::interface_switch)
            c.field("Cache").write_ptr(typecheck::lookup_runtime_var("emptyInterfaceSwitchCache"))
            c.field("NCases").write_int(interface_cases.length() as int64)
            let (array, size_delta) = c.field("Cases").modify_array(interface_cases.length())
            for (i, c) in interface_cases {
                array.elem(i).write_ptr(reflectdata::type_linksym(c.typ.type()))
            }
            objw::global(lsym, (rttype::interface_switch.size() + size_delta) as int32, obj::LOCAL)
            lsym.gotype = reflectdata::type_linksym(rttype::interface_switch)
            let mutable type_arg: ir::Node = nil
            if s.src_name.type().is_empty_interface() {
                type_arg = ir::new_conv_expr(base::pos, ir::OCONVNOP, types::types[types::TUINT8].ptr_to(), src_itab)
            } else {
                type_arg = itab_type(src_itab)
            }
            let case_var = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TINT])
            let isw = ir::new_interface_switch_stmt(base::pos, case_var, s.itab_name, type_arg, dot_hash, lsym)
            sw.compiled.append(isw)
            let mutable new_cases: [&ir::CaseClause] = nil
            for (i, c) in interface_cases {
                new_cases = new_cases.appending(&ir::CaseClause { list: [ir::new_int(base::pos, i as int64)], body: [c.jmp] })
            }
            let sw2 = ir::new_switch_stmt(base::pos, case_var, new_cases)
            sw.compiled.append(typecheck::stmt(sw2))
            interface_cases = interface_cases[..<0]
        }
        if any_goto != nil {
            sw.compiled.append(any_goto)
        }
    }
    label 'case_loop:
    for c in cases {
        if c.typ.op() == ir::ODYNAMICTYPE {
            flush()
            let dt = assert_as<&ir::DynamicType>(c.typ)
            let mutable dot = ir::new_dynamic_type_assert_expr(c.pos, ir::ODYNAMICDOTTYPE, s.src_name, dt.r_type)
            dot.i_tab = dt.i_tab
            dot.mini_expr.set_type(c.typ.type())
            dot.mini_expr.mini_node.set_typecheck(1)
            let mutable as = ir::new_assign_list_stmt(c.pos, ir::OAS2, nil, nil)
            as.lhs = [ir::blank_node, s.ok_name]
            if c.val != nil {
                as.lhs[0] = c.val
            }
            as.rhs = [dot]
            typecheck::stmt(as)
            let nif = ir::new_if_stmt(c.pos, s.ok_name, [c.jmp], nil)
            sw.compiled.append(as, nif)
            continue
        }
        for ic in interface_cases {
            if typecheck::implements(c.typ.type(), ic.typ.type()) {
                continue 'case_loop
            }
        }
        if shape_type_assert_impossible(orig_src, c.typ.type()) {
            continue
        }
        if c.typ.type().is_interface() {
            interface_cases = interface_cases.appending(c)
        } else {
            concrete_cases = concrete_cases.appending(c)
        }
    }
    flush()
    sw.compiled.append(default_goto)
    for (i, ncase) in sw.cases {
        sw.compiled.append(ir::new_label_stmt(ncase.mini_stmt.mini_node.pos(), labels[i]))
        {
            let mutable case_var = ncase.var
            if case_var != nil {
                let mutable val = s.src_name
                if ncase.list.length() == 1 {
                    if ncase.list[0].op() == ir::OTYPE {
                        let mutable t = ncase.list[0].type()
                        if t.is_interface() {
                            if t.is_empty_interface() {
                                let mutable typ: ir::Node = nil
                                if s.src_name.type().is_empty_interface() {
                                    typ = src_itab
                                } else {
                                    typ = itab_type(src_itab)
                                    typ.set_pos(ncase.mini_stmt.mini_node.pos())
                                }
                                val = ir::new_binary_expr(ncase.mini_stmt.mini_node.pos(), ir::OMAKEFACE, typ, src_data)
                            } else {
                                val = ir::new_binary_expr(ncase.mini_stmt.mini_node.pos(), ir::OMAKEFACE, s.itab_name, src_data)
                            }
                        } else {
                            val = iface_data(ncase.mini_stmt.mini_node.pos(), s.src_name, t)
                        }
                    } else if ncase.list[0].op() == ir::ODYNAMICTYPE {
                        let mutable found: boolean = false
                        for c in cases {
                            if c.idx == i {
                                val = c.val
                                found = val != nil
                                break
                            }
                        }
                        if not found {
                            base::fatalf("an error occurred when processing type switch case %v", ncase.list[0])
                        }
                    } else if ir::is_nil(ncase.list[0]) {
                    } else {
                        base::fatalf("unhandled type switch case %v", ncase.list[0])
                    }
                    val.set_type(case_var.mini_expr.type())
                    val.set_typecheck(1)
                }
                let l: [ir::Node] = [ir::new_decl(ncase.mini_stmt.mini_node.pos(), ir::ODCL, case_var), ir::new_assign_stmt(ncase.mini_stmt.mini_node.pos(), case_var, val)]
                typecheck::stmts(l)
                sw.compiled.append(l...)
            }
        }
        sw.compiled.append(ncase.body...)
        sw.compiled.append(br)
    }
    walk_stmt_list(sw.compiled)
    sw.tag = nil
    sw.cases = nil
}

let mutable interface_switch_gen: integer = 0

// type_hash_field_of returns an expression to select the type hash field
// from an interface's descriptor word (whether a *runtime._type or
// *runtime.itab pointer).
function type_hash_field_of(pos: src::XPos, mutable itab: &ir::UnaryExpr) -> &ir::SelectorExpr {
    if itab.mini_expr.mini_node.op() != ir::OITAB {
        base::fatalf("expected OITAB, got %v", itab.mini_expr.mini_node.op())
    }
    let mutable hash_field: &types::Field = nil
    if itab.x.type().is_empty_interface() {
        if rtype_hash_field == nil {
            rtype_hash_field = runtime_field("hash", rttype::type_val.offset_of("Hash"), types::types[types::TUINT32])
        }
        hash_field = rtype_hash_field
    } else {
        if itab_hash_field == nil {
            itab_hash_field = runtime_field("hash", rttype::i_tab.offset_of("Hash"), types::types[types::TUINT32])
        }
        hash_field = itab_hash_field
    }
    return bounded_dot_ptr(pos, itab, hash_field)
}

let mutable rtype_hash_field: &types::Field = nil

let mutable itab_hash_field: &types::Field = nil

// A typeSwitch walks a type switch.
struct TypeSwitch {
    src_name: ir::Node,
    hash_name: ir::Node,
    ok_name: ir::Node,
    itab_name: ir::Node,
}

struct TypeClause {
    hash: uint32,
    body: ir::Nodes,
}

function (mutable s: &TypeSwitch).flush(mutable cc: [TypeClause], compiled: &ir::Nodes) {
    if cc.length() == 0 {
        return
    }
    slices::sort_func(cc, function(a: TypeClause, b: TypeClause) -> integer {
        return cmp::compare(a.hash, b.hash)
    })
    let mutable merged = cc[..<1]
    for c in cc[1..] {
        let mutable last = &merged[merged.length() - 1]
        if last.hash == c.hash {
            last.body.append(c.body.take()...)
        } else {
            merged = merged.appending(c)
        }
    }
    cc = merged
    if s.try_jump_table(cc, compiled) {
        return
    }
    binary_search(cc.length(), compiled, function(i: integer) -> ir::Node {
        return ir::new_binary_expr(base::pos, ir::OLE, s.hash_name, ir::new_int(base::pos, cc[i - 1].hash as int64))
    }, function(i: integer, mutable nif: &ir::IfStmt) {
        let mutable c = cc[i]
        nif.cond = ir::new_binary_expr(base::pos, ir::OEQ, s.hash_name, ir::new_int(base::pos, c.hash as int64))
        nif.body.append(c.body.take()...)
    })
}

// Try to implement the clauses with a jump table. Returns true if successful.
function (s: &TypeSwitch).try_jump_table(cc: [TypeClause], mutable out: &ir::Nodes) -> boolean {
    const MIN_CASES = 5
    if base::flag.n != 0 or not ssagen::arch.link_arch.arch.can_jump_table or base::ctxt.retpoline {
        return false
    }
    if cc.length() < MIN_CASES {
        return false
    }
    let mutable hashes = ([uint32])::with_length(cc.length())
    let b0 = bits::len((cc.length() - 1) as uint)
    {
        let mutable b = b0
        while b < b0 + 3 {
            label 'pick_i:
            let mutable i = 0
            while i <= 32 - b {
                hashes = hashes[..<0]
                for c in cc {
                    let h = (c.hash >> i) & ((1 << b) - 1)
                    hashes = hashes.appending(h)
                }
                slices::sort(hashes)
                {
                    let mutable j = 1
                    while j < hashes.length() {
                        if hashes[j] == hashes[j - 1] {
                            continue 'pick_i
                        }
                        j += 1
                    }
                }
                let mutable h = s.hash_name
                if i != 0 {
                    h = ir::new_binary_expr(base::pos, ir::ORSH, h, ir::new_int(base::pos, i as int64))
                }
                h = ir::new_binary_expr(base::pos, ir::OAND, h, ir::new_int(base::pos, ((1 << b) - 1) as int64))
                h = typecheck::expr(h)
                let mutable jt = ir::new_jump_table_stmt(base::pos, h)
                jt.cases = ([constant::Value])::with_length(1 << b)
                jt.targets = ([&types::Sym])::with_length(1 << b)
                out.append(jt)
                let no_match = typecheck::auto_label(".s")
                {
                    let mutable j = 0
                    while j < 1 << b {
                        jt.cases[j] = constant::make_int64(j as int64)
                        jt.targets[j] = no_match
                        j += 1
                    }
                }
                out.append(ir::new_branch_stmt(base::pos, ir::OGOTO, no_match))
                for c in cc {
                    let h = (c.hash >> i) & ((1 << b) - 1)
                    let label = typecheck::auto_label(".s")
                    jt.targets[h] = label
                    out.append(ir::new_label_stmt(base::pos, label))
                    out.append(c.body...)
                    out.append(ir::new_branch_stmt(base::pos, ir::OGOTO, no_match))
                }
                out.append(ir::new_label_stmt(base::pos, no_match))
                return true
                i += 1
            }
            b += 1
        }
    }
    return false
}

// binary_search constructs a binary search tree for handling n cases,
// and appends it to out. It's used for efficiently implementing
// switch statements.
// less(i) should return a boolean expression. If it evaluates true,
// then cases before i will be tested; otherwise, cases i and later.
// leaf(i, nif) should setup nif (an OIF node) to test case i. In
// particular, it should set nif.Cond and nif.Body.
function binary_search(n: integer, out: &ir::Nodes, less: (integer) -> ir::Node, leaf: (integer, &ir::IfStmt) -> unit) {
    const BINARY_SEARCH_MIN = 4
    let mutable do: (integer, integer, &ir::Nodes) -> unit = nil
    do = function(lo: integer, hi: integer, mutable out: &ir::Nodes) {
        let n = hi - lo
        if n < BINARY_SEARCH_MIN {
            {
                let mutable i = lo
                while i < hi {
                    let mutable nif = ir::new_if_stmt(base::pos, nil, nil, nil)
                    leaf(i, nif)
                    base::pos = base::pos.with_not_stmt()
                    nif.cond = typecheck::expr(nif.cond)
                    nif.cond = typecheck::default_lit(nif.cond, nil)
                    out.append(nif)
                    out = &nif.else
                    i += 1
                }
            }
            return
        }
        let half = lo + n / 2
        let mutable nif = ir::new_if_stmt(base::pos, nil, nil, nil)
        nif.cond = less(half)
        base::pos = base::pos.with_not_stmt()
        nif.cond = typecheck::expr(nif.cond)
        nif.cond = typecheck::default_lit(nif.cond, nil)
        do(lo, half, &nif.body)
        do(half, hi, &nif.else)
        out.append(nif)
    }
    do(0, n, out)
}

function string_search(expr: ir::Node, cc: [ExprClause], mutable out: &ir::Nodes) {
    if cc.length() < 4 {
        for c in cc {
            let mutable nif = ir::new_if_stmt(base::pos.with_not_stmt(), typecheck::default_lit(typecheck::expr(c.test(expr)), nil), [c.jmp], nil)
            out.append(nif)
            out = &nif.else
        }
        return
    }
    let n = ir::string_val(cc[0].lo).length()
    let mutable best_score = 0 as int64
    let mutable best_idx = 0
    let mutable best_byte = 0 as int8
    {
        let mutable idx = 0
        while idx < n {
            {
                let mutable b = (-128) as int8
                while b < 127 {
                    let mutable le = 0
                    for c in cc {
                        let s = ir::string_val(c.lo)
                        if s[idx] as int8 <= b {
                            le += 1
                        }
                    }
                    let score = (le as int64) * ((cc.length() - le) as int64)
                    if score > best_score {
                        best_score = score
                        best_idx = idx
                        best_byte = b
                    }
                    b += 1
                }
            }
            idx += 1
        }
    }
    if best_score == 0 {
        base::fatalf("unable to split string set")
    }
    let mutable slice = ir::new_conv_expr(base::pos, ir::OSTR2_BYTESTMP, types::new_slice(types::types[types::TINT8]), expr)
    slice.mini_expr.mini_node.set_typecheck(1)
    slice.mini_expr.mark_non_nil()
    let load = ir::new_index_expr(base::pos, slice, ir::new_int(base::pos, best_idx as int64))
    let mutable cmp = ir::new_binary_expr(base::pos, ir::OLE, load, ir::new_int(base::pos, best_byte as int64)) as ir::Node
    cmp = typecheck::default_lit(typecheck::expr(cmp), nil)
    let mutable nif = ir::new_if_stmt(base::pos, cmp, nil, nil)
    let mutable le: [ExprClause] = nil
    let mutable gt: [ExprClause] = nil
    for c in cc {
        let s = ir::string_val(c.lo)
        if s[best_idx] as int8 <= best_byte {
            le = le.appending(c)
        } else {
            gt = gt.appending(c)
        }
    }
    string_search(expr, le, &nif.body)
    string_search(expr, gt, &nif.else)
    out.append(nif)
}
