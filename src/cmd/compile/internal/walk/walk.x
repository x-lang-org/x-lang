// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/walk/walk.go
module walk

import fmt
import internal.abi
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.rttype
import cmd.compile.internal.ssagen
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.src

// The constant is known to runtime.
const TMPSTRINGBUFSIZE = 32

export function walk(fn: &ir::Func) {
    ir::cur_func = fn
    analyze_pre_walk(fn)
    defer function() {
        static_values = nil
        shape_conv_sources = nil
    }()
    let errors_before = base::errors()
    order(fn)
    if base::errors() > errors_before {
        return
    }
    if base::flag.w != 0 {
        let s = fmt::sprintf("\nbefore walk %v", ir::cur_func.sym())
        ir::dump_list(s, ir::cur_func.body)
    }
    walk_stmt_list(ir::cur_func.body)
    if base::flag.w != 0 {
        let s = fmt::sprintf("after walk %v", ir::cur_func.sym())
        ir::dump_list(s, ir::cur_func.body)
    }
    for n in fn.dcl {
        types::calc_size(n.mini_expr.type())
    }
}

// walk_recv walks an ORECV node.
function walk_recv(mutable n: &ir::UnaryExpr) -> ir::Node {
    if n.mini_expr.mini_node.typecheck() == 0 {
        base::fatalf("missing typecheck: %+v", n)
    }
    let mutable init = ir::take_init(n)
    n.x = walk_expr(n.x, &init)
    let call = walk_expr(mkcall1(chanfn("chanrecv1", 2, n.x.type()), nil, &init, n.x, typecheck::nod_nil()), &init)
    return ir::init_expr(init, call)
}

function convas(mutable n: &ir::AssignStmt, init: &ir::Nodes) -> &ir::AssignStmt {
    if n.mini_stmt.mini_node.op() != ir::OAS {
        base::fatalf("convas: not OAS %v", n.mini_stmt.mini_node.op())
    }
    n.mini_stmt.mini_node.set_typecheck(1)
    if n.x == nil or n.y == nil {
        return n
    }
    let lt = n.x.type()
    let rt = n.y.type()
    if lt == nil or rt == nil {
        return n
    }
    if ir::is_blank(n.x) {
        n.y = typecheck::default_lit(n.y, nil)
        return n
    }
    if not types::identical(lt, rt) {
        n.y = typecheck::assign_conv(n.y, lt, "assignment")
        n.y = walk_expr(n.y, init)
    }
    types::calc_size(n.y.type())
    return n
}

function vmkcall(fn: ir::Node, t: &types::Type, init: &ir::Nodes, va: [ir::Node]) -> &ir::CallExpr {
    if init == nil {
        base::fatalf("mkcall with nil init: %v", fn)
    }
    if fn.type() == nil or fn.type().kind() != types::TFUNC {
        base::fatalf("mkcall %v %v", fn, fn.type())
    }
    let n = fn.type().num_params()
    if n != va.length() {
        base::fatalf("vmkcall %v needs %v args got %v", fn, n, va.length())
    }
    let mutable call = assert_as<&ir::CallExpr>(typecheck::call(base::pos, fn, va, false))
    call.mini_expr.set_type(t)
    return assert_as<&ir::CallExpr>(walk_expr(call, init))
}

function mkcall(name: string, t: &types::Type, init: &ir::Nodes, args: [ir::Node]...) -> &ir::CallExpr {
    return vmkcall(typecheck::lookup_runtime(name), t, init, args)
}

function mkcallstmt(name: string, args: [ir::Node]...) -> ir::Node {
    return mkcallstmt1(typecheck::lookup_runtime(name), args...)
}

function mkcall1(fn: ir::Node, t: &types::Type, init: &ir::Nodes, args: [ir::Node]...) -> &ir::CallExpr {
    return vmkcall(fn, t, init, args)
}

function mkcallstmt1(fn: ir::Node, args: [ir::Node]...) -> ir::Node {
    let mutable init: ir::Nodes = nil
    let mutable n = vmkcall(fn, nil, &init, args)
    if init.length() == 0 {
        return n
    }
    init.append(n)
    return ir::new_block_stmt(n.mini_expr.mini_node.pos(), init)
}

function chanfn(name: string, n: integer, mutable t: &types::Type) -> ir::Node {
    if not t.is_chan() {
        base::fatalf("chanfn %v", t)
    }
    when n is {
        1 => {
            return typecheck::lookup_runtime(name, t.elem())
        }
        2 => {
            return typecheck::lookup_runtime(name, t.elem(), t.elem())
        }
    }
    base::fatalf("chanfn %d", n)
    return nil
}

function mapfn(name: string, mutable t: &types::Type, isfat: boolean) -> ir::Node {
    if not t.is_map() {
        base::fatalf("mapfn %v", t)
    }
    if mapfast(t) == MAPSLOW or isfat {
        return typecheck::lookup_runtime(name, t.key(), t.elem(), t.key(), t.elem())
    }
    return typecheck::lookup_runtime(name, t.key(), t.elem(), t.elem())
}

function mapfndel(name: string, mutable t: &types::Type) -> ir::Node {
    if not t.is_map() {
        base::fatalf("mapfn %v", t)
    }
    if mapfast(t) == MAPSLOW {
        return typecheck::lookup_runtime(name, t.key(), t.elem(), t.key())
    }
    return typecheck::lookup_runtime(name, t.key(), t.elem())
}

const MAPSLOW = 0

const MAPFAST32 = 1

const MAPFAST32PTR = 2

const MAPFAST64 = 3

const MAPFAST64PTR = 4

const MAPFASTSTR = 5

const NMAPFAST = 6

type Mapnames = [string; 6]

function mkmapnames(base: string, ptr: string) -> Mapnames {
    return [
        base, base + "_fast32", base + "_fast32" + ptr, base + "_fast64", base + "_fast64" + ptr,
        base + "_faststr"
    ]
}

let mapaccess1 = mkmapnames("mapaccess1", "")

let mapaccess2 = mkmapnames("mapaccess2", "")

let mapassign = mkmapnames("mapassign", "ptr")

let mapdelete = mkmapnames("mapdelete", "")

function mapfast(mutable t: &types::Type) -> integer {
    if t.elem().size() > abi::MAP_MAX_ELEM_BYTES {
        return MAPSLOW
    }
    when alg_type(t.key()) is {
        types::AMEM32 => {
            if not t.key().has_pointers() {
                return MAPFAST32
            }
            if types::ptr_size == 4 {
                return MAPFAST32PTR
            }
            base::fatalf("small pointer %v", t.key())
        }
        types::AMEM64 => {
            if not t.key().has_pointers() {
                return MAPFAST64
            }
            if types::ptr_size == 8 {
                return MAPFAST64PTR
            }
        }
        types::ASTRING => {
            return MAPFASTSTR
        }
    }
    return MAPSLOW
}

// alg_type returns the fixed-width AMEMxx variants instead of the general
// AMEM kind when possible.
function alg_type(mutable t: &types::Type) -> types::AlgKind {
    let a = types::alg_type(t)
    if a == types::AMEM {
        if t.alignment() < base::ctxt.arch.arch.alignment as int64 and t.alignment() < t.size() {
            return a
        }
        when t.size() is {
            0 => {
                return types::AMEM0
            }
            1 => {
                return types::AMEM8
            }
            2 => {
                return types::AMEM16
            }
            4 => {
                return types::AMEM32
            }
            8 => {
                return types::AMEM64
            }
            16 => {
                return types::AMEM128
            }
        }
    }
    return a
}

function walk_append_args(n: &ir::CallExpr, init: &ir::Nodes) {
    walk_expr_list_safe(n.args, init)
    let mutable ls = n.args
    for (i1, n1) in ls {
        ls[i1] = cheap_expr(n1, init)
    }
}

// append_walk_stmt typechecks and walks stmt and then appends it to init.
function append_walk_stmt(mutable init: &ir::Nodes, stmt: ir::Node) {
    let op = stmt.op()
    let mutable n = typecheck::stmt(stmt)
    if op == ir::OAS or op == ir::OAS2 {
        n = walk_expr(n, init)
    } else {
        n = walk_stmt(n)
    }
    init.append(n)
}

// The max number of defers in a function using open-coded defers. We enforce this
// limit because the deferBits bitmask is currently a single byte (to minimize code size)
const MAX_OPEN_DEFERS = 8

// backing_array_ptr_len extracts the pointer and length from a slice or string.
// This constructs two nodes referring to n, so n must be a cheapExpr.
function backing_array_ptr_len(n: ir::Node) -> (ir::Node, ir::Node) {
    let mutable ptr: ir::Node = nil
    let mutable length: ir::Node = nil
    let mutable init: ir::Nodes = nil
    let c = cheap_expr(n, &init)
    if c != n or init.length() != 0 {
        base::fatalf("backingArrayPtrLen not cheap: %v", n)
    }
    ptr = ir::new_unary_expr(base::pos, ir::OSPTR, n)
    if n.type().is_string() {
        ptr.set_type(types::types[types::TUINT8].ptr_to())
    } else {
        ptr.set_type(n.type().elem().ptr_to())
    }
    ptr.set_typecheck(1)
    length = ir::new_unary_expr(base::pos, ir::OLEN, n)
    length.set_type(types::types[types::TINT])
    length.set_typecheck(1)
    return (ptr, length)
}

// may_call reports whether evaluating expression n may require
// function calls, which could clobber function call arguments/results
// currently on the stack.
function may_call(n: ir::Node) -> boolean {
    if n.op() == ir::OLITERAL {
        return false
    }
    if base::flag.cfg.instrumenting {
        return true
    }
    let is_soft_float = function(mutable typ: &types::Type) -> boolean {
        return types::is_float[typ.kind()] or types::is_complex[typ.kind()]
    }
    return ir::any_val(n, function(n: ir::Node) -> boolean {
        if n.init().length() != 0 {
            base::fatalf_at(n.pos(), "mayCall %+v", n)
        }
        when n.op() is {
            ir::OCALLFUNC | ir::OCALLINTER | ir::OUNSAFEADD | ir::OUNSAFESLICE => {
                return true
            }
            ir::OINDEX | ir::OSLICE | ir::OSLICEARR | ir::OSLICE3 | ir::OSLICE3_ARR | ir::OSLICESTR | ir::ODEREF | ir::ODOTPTR | ir::ODOTTYPE | ir::ODYNAMICDOTTYPE | ir::ODIV | ir::OMOD | ir::OSLICE2_ARR | ir::OSLICE2_ARRPTR => {
                return true
            }
            ir::OANDAND | ir::OOROR => {
                let n = assert_as<&ir::LogicalExpr>(n)
                return n.y.init().length() != 0
            }
            ir::OADD | ir::OSUB | ir::OMUL | ir::ONEG => {
                return ssagen::arch.soft_float and is_soft_float(n.type())
            }
            ir::OLT | ir::OEQ | ir::ONE | ir::OLE | ir::OGE | ir::OGT => {
                let n = assert_as<&ir::BinaryExpr>(n)
                return ssagen::arch.soft_float and is_soft_float(n.x.type())
            }
            ir::OCONV => {
                let mutable n = assert_as<&ir::ConvExpr>(n)
                return ssagen::arch.soft_float and (is_soft_float(n.mini_expr.type()) or is_soft_float(n.x.type()))
            }
            ir::OMIN | ir::OMAX => {
                return n.type().is_string() or n.type().is_float()
            }
            ir::OLITERAL | ir::ONIL | ir::ONAME | ir::OLINKSYMOFFSET | ir::OMETHEXPR | ir::OAND | ir::OANDNOT | ir::OLSH | ir::OOR | ir::ORSH | ir::OXOR | ir::OCOMPLEX | ir::OMAKEFACE | ir::OADDR | ir::OBITNOT | ir::ONOT | ir::OPLUS | ir::OCAP | ir::OIMAG | ir::OLEN | ir::OREAL | ir::OCONVNOP | ir::ODOT | ir::OCFUNC | ir::OIDATA | ir::OITAB | ir::OSPTR | ir::OBYTES2_STRTMP | ir::OGETG | ir::OGETCALLERSP | ir::OSLICEHEADER | ir::OSTRINGHEADER => {
            }
            _ => {
                base::fatalf_at(n.pos(), "mayCall %+v", n)
            }
        }
        return false
    })
}

// itab_type loads the _type field from a runtime.itab struct.
function itab_type(itab: ir::Node) -> ir::Node {
    if itab_type_field == nil {
        itab_type_field = runtime_field("Type", rttype::i_tab.offset_of("Type"), types::new_ptr(types::types[types::TUINT8]))
    }
    return bounded_dot_ptr(base::pos, itab, itab_type_field)
}

let mutable itab_type_field: &types::Field = nil

// bounded_dot_ptr returns a selector expression representing ptr.field
// and omits nil-pointer checks for ptr.
function bounded_dot_ptr(pos: src::XPos, ptr: ir::Node, field: &types::Field) -> &ir::SelectorExpr {
    let mutable sel = ir::new_selector_expr(pos, ir::ODOTPTR, ptr, field.sym)
    sel.selection = field
    sel.mini_expr.set_type(field.type)
    sel.mini_expr.mini_node.set_typecheck(1)
    sel.mini_expr.set_bounded(true)
    return sel
}

function runtime_field(name: string, offset: int64, typ: &types::Type) -> &types::Field {
    let mutable f = types::new_field(src::no_x_pos, ir::pkgs.runtime.lookup(name), typ)
    f.offset = offset
    return f
}

// iface_data loads the data field from an interface.
// The concrete type must be known to have type t.
// It follows the pointer if !IsDirectIface(t).
function iface_data(pos: src::XPos, n: ir::Node, mutable t: &types::Type) -> ir::Node {
    if t.is_interface() {
        base::fatalf("ifaceData interface: %v", t)
    }
    let mutable ptr = ir::new_unary_expr(pos, ir::OIDATA, n)
    if types::is_direct_iface(t) {
        ptr.mini_expr.set_type(t)
        ptr.mini_expr.mini_node.set_typecheck(1)
        return ptr
    }
    ptr.mini_expr.set_type(types::new_ptr(t))
    ptr.mini_expr.mini_node.set_typecheck(1)
    let mutable ind = ir::new_star_expr(pos, ptr)
    ind.mini_expr.set_type(t)
    ind.mini_expr.mini_node.set_typecheck(1)
    ind.mini_expr.set_bounded(true)
    return ind
}

// static_value returns the earliest expression it can find that always
// evaluates to n, with similar semantics to `ir::static_value`.
// It only returns results for the ir.CurFunc being processed in `walk`,
// including its closures, and uses a cache to reduce duplicative work.
// It can return n or nil if it does not find an earlier expression.
// The current use case is reducing OCONVIFACE allocations, and hence
// staticValue is currently only useful when given an *ir.ConvExpr.X as n.
function static_value(n: ir::Node) -> ir::Node {
    if static_values == nil {
        base::fatalf("staticValues is nil. staticValue called outside of walk.Walk?")
    }
    return static_values[n]
}

// static_values is a cache of static values for use by staticValue.
let mutable static_values: {ir::Node: ir::Node} = nil

// shape_conv_sources maps an *ir.Name (a PAUTO interface variable) to
// the shape type of the OCONVIFACE expression that is its single
// static value, if any.
let mutable shape_conv_sources: {&ir::Name: &types::Type} = nil

// analyze_pre_walk populates staticValues and shapeConvSources using a
// single AST traversal. We can't use an ir.ReassignOracle or
// ir.StaticValue in the middle of walk because they don't currently
// handle transformed assignments (e.g., will complain about
// 'RHS == nil'). So we build these maps before walk begins.
function analyze_pre_walk(fn: &ir::Func) {
    let mutable ro = &ir::ReassignOracle {}
    ro.init(fn)
    let mutable sv = ({ir::Node: ir::Node})::new()
    let mutable scs = ({&ir::Name: &types::Type})::new()
    ir::visit(fn, function(n: ir::Node) {
        when n.op() is {
            ir::OCONVIFACE => {
                let x = (assert_as<&ir::ConvExpr>(n)).x
                let v = ro.static_value(x)
                if v != nil and v != x {
                    sv[x] = v
                }
            }
            ir::ONAME => {
                let mutable name = (assert_as<&ir::Name>(n)).canonical()
                if name.class != ir::PAUTO or name.mini_expr.type() == nil or not name.mini_expr.type().is_interface() {
                    return
                }
                let val = ro.static_value(name)
                if val == nil or val.op() != ir::OCONVIFACE {
                    return
                }
                let mutable src_type = (assert_as<&ir::ConvExpr>(val)).x.type()
                if src_type != nil and not src_type.is_interface() and src_type.is_shape() {
                    scs[name] = src_type
                }
            }
        }
    })
    static_values = sv
    shape_conv_sources = scs
}
