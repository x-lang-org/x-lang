// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/typecheck/subr.go
module typecheck

import fmt
import slices
import strings
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.src

export function assign_conv(n: ir::Node, t: &types::Type, context: string) -> ir::Node {
    return assignconvfn(n, t, function() -> string {
        return context
    })
}

// lookup_num returns types.LocalPkg.LookupNum(prefix, n).
export function lookup_num(prefix: string, n: integer) -> &types::Sym {
    return types::local_pkg.lookup_num(prefix, n)
}

// Given funarg struct list, return list of fn args.
export function new_func_params(origs: [&types::Field]) -> [&types::Field] {
    let mutable res = ([&types::Field])::with_length(origs.length())
    for (i, orig) in origs {
        let mutable p = types::new_field(orig.pos, orig.sym, orig.type)
        p.set_is_ddd(orig.is_ddd())
        res[i] = p
    }
    return res
}

// nod_addr returns a node representing &n at base.Pos.
export function nod_addr(n: ir::Node) -> &ir::AddrExpr {
    return nod_addr_at(base::pos, n)
}

// nod_addr_at returns a node representing &n at position pos.
export function nod_addr_at(pos: src::XPos, n: ir::Node) -> &ir::AddrExpr {
    return ir::new_addr_expr(pos, expr(n))
}

// linksym_addr returns a new expression that evaluates to the address
// of lsym. typ specifies the type of the addressed memory.
export function linksym_addr(pos: src::XPos, lsym: &obj::LSym, typ: &types::Type) -> &ir::AddrExpr {
    let n = ir::new_linksym_expr(pos, lsym, typ)
    return assert_as<&ir::AddrExpr>(expr(nod_addr_at(pos, n)))
}

export function nod_nil() -> ir::Node {
    return ir::new_nil_expr(base::pos, types::types[types::TNIL])
}

// add_implicit_dots finds missing fields in obj.field that
// will give the shortest unique addressing and
// modifies the tree with missing field names.
export function add_implicit_dots(mutable n: &ir::SelectorExpr) -> &ir::SelectorExpr {
    n.x = typecheck(n.x, CTX_TYPE | CTX_EXPR)
    let t = n.x.type()
    if t == nil {
        return n
    }
    if n.x.op() == ir::OTYPE {
        return n
    }
    let s = n.sel
    if s == nil {
        return n
    }
    {
        let (path, ambig) = dotpath(s, t, nil, false)
        when {
            path != nil => {
                {
                    let mutable c = path.length() - 1
                    while c >= 0 {
                        let mutable dot = ir::new_selector_expr(n.mini_expr.mini_node.pos(), ir::ODOT, n.x, path[c].field.sym)
                        dot.set_implicit(true)
                        dot.mini_expr.set_type(path[c].field.type)
                        n.x = dot
                        c -= 1
                    }
                }
            }
            ambig => {
                base::errorf("ambiguous selector %v", n)
                n.x = nil
            }
        }
    }
    return n
}

// calc_methods calculates all the methods (including embedding) of a non-interface
// type t.
export function calc_methods(mutable t: &types::Type) {
    if t == nil or t.all_methods().length() != 0 {
        return
    }
    for f in t.methods() {
        f.sym.set_uniq(true)
    }
    slist = slist[..<0]
    expand1(t, true)
    let mutable ms: [&types::Field] = nil
    for (i, sl) in slist {
        slist[i].field = nil
        sl.field.sym.set_uniq(false)
        let mutable f: &types::Field = nil
        let (path, _) = dotpath(sl.field.sym, t, &f, false)
        if path == nil {
            continue
        }
        if not f.is_method() {
            continue
        }
        f = f.copy()
        f.embedded = 1
        for d in path {
            if d.field.type.is_ptr() {
                f.embedded = 2
                break
            }
        }
        ms = ms.appending(f)
    }
    for f in t.methods() {
        f.sym.set_uniq(false)
    }
    ms = ms.extend(t.methods())
    slices::sort_func(ms, types::compare_fields)
    t.set_all_methods(ms)
}

// adddot1 returns the number of fields or methods named s at depth d in Type t.
// If exactly one exists, it will be returned in *save (if save is not nil),
// and dotlist will contain the path of embedded fields traversed to find it,
// in reverse order. If none exist, more will indicate whether t contains any
// embedded fields at depth d, so callers can decide whether to retry at
// a greater depth.
function adddot1(s: &types::Sym, mutable t: &types::Type, mutable d: integer, save: &&types::Field, ignorecase: boolean) -> (integer, boolean) {
    let mutable c: integer = 0
    let mutable more: boolean = false
    if t.recur() {
        return (c, more)
    }
    t.set_recur(true)
    defer t.set_recur(false)
    let mutable u: &types::Type = nil
    d -= 1
    if d < 0 {
        c = lookdot0(s, t, save, ignorecase)
        if c != 0 {
            return (c, false)
        }
    }
    u = t
    if u.is_ptr() {
        u = u.elem()
    }
    if not u.is_struct() and not u.is_interface() {
        return (c, false)
    }
    let mutable fields: [&types::Field] = nil
    if u.is_struct() {
        fields = u.fields()
    } else {
        fields = u.all_methods()
    }
    for f in fields {
        if f.embedded == 0 or f.sym == nil {
            continue
        }
        if d < 0 {
            return (c, true)
        }
        let (a, more1) = adddot1(s, f.type, d, save, ignorecase)
        if a != 0 and c == 0 {
            dotlist[d].field = f
        }
        c += a
        if more1 {
            more = true
        }
    }
    return (c, more)
}

// dotlist is used by adddot1 to record the path of embedded fields
// used to access a target field or method.
// Must be non-nil so that dotpath returns a non-nil slice even if d is zero.
let mutable dotlist = ([Dlist])::with_length(10)

// Convert node n for assignment to type t.
function assignconvfn(mutable n: ir::Node, mutable t: &types::Type, context: () -> string) -> ir::Node {
    if n == nil or n.type() == nil {
        return n
    }
    if t.kind() == types::TBLANK and n.type().kind() == types::TNIL {
        base::errorf("use of untyped nil")
    }
    n = convlit1(n, t, false, context)
    if n.type() == nil {
        base::fatalf("cannot assign %v to %v", n, t)
    }
    if n.type().is_untyped() {
        base::fatalf("%L has untyped type", n)
    }
    if t.kind() == types::TBLANK {
        return n
    }
    if types::identical(n.type(), t) {
        return n
    }
    let (mutable op, why) = assign_op(n.type(), t)
    if op == ir::OXXX {
        base::errorf("cannot use %L as type %v in %s%s", n, t, context(), why)
        op = ir::OCONV
    }
    let mutable r = ir::new_conv_expr(base::pos, op, t, n)
    r.mini_expr.mini_node.set_typecheck(1)
    r.set_implicit(true)
    return r
}

// Is type src assignment compatible to type dst?
// If so, return op code to use in conversion.
// If not, return OXXX. In this case, the string return parameter may
// hold a reason why. In all other cases, it'll be the empty string.
function assign_op(mutable src: &types::Type, mutable dst: &types::Type) -> (ir::Op, string) {
    if src == dst {
        return (ir::OCONVNOP, "")
    }
    if src == nil or dst == nil or src.kind() == types::TFORW or dst.kind() == types::TFORW or src.underlying() == nil or dst.underlying() == nil {
        return (ir::OXXX, "")
    }
    if types::identical(src, dst) {
        return (ir::OCONVNOP, "")
    }
    if types::identical(src.underlying(), dst.underlying()) {
        if src.is_empty_interface() {
            return (ir::OCONVNOP, "")
        }
        if (src.sym() == nil or dst.sym() == nil) and not src.is_interface() {
            return (ir::OCONVNOP, "")
        }
        if src.is_shape() or dst.is_shape() {
            return (ir::OCONVNOP, "")
        }
    }
    if dst.is_interface() and src.kind() != types::TNIL {
        if src.is_shape() {
            return (ir::OCONVIFACE, "")
        }
        if src.has_shape() {
            return (ir::OCONVIFACE, "")
        }
        let why = implements_explain(src, dst)
        if why == "" {
            return (ir::OCONVIFACE, "")
        }
        return (ir::OXXX, ":\n\t" + why)
    }
    if isptrto(dst, types::TINTER) {
        let why = fmt::sprintf(":\n\t%v is pointer to interface, not interface", dst)
        return (ir::OXXX, why)
    }
    if src.is_interface() and dst.kind() != types::TBLANK {
        let mutable why: string = ""
        if implements(dst, src) {
            why = ": need type assertion"
        }
        return (ir::OXXX, why)
    }
    if src.is_chan() and src.chan_dir() == types::CBOTH and dst.is_chan() {
        if types::identical(src.elem(), dst.elem()) and (src.sym() == nil or dst.sym() == nil) {
            return (ir::OCONVNOP, "")
        }
    }
    if src.kind() == types::TNIL {
        when dst.kind() is {
            types::TPTR | types::TFUNC | types::TMAP | types::TCHAN | types::TINTER | types::TSLICE => {
                return (ir::OCONVNOP, "")
            }
        }
    }
    if dst.kind() == types::TBLANK {
        return (ir::OCONVNOP, "")
    }
    return (ir::OXXX, "")
}

// Can we convert a value of type src to a value of type dst?
// If so, return op code to use in conversion (maybe OCONVNOP).
// If not, return OXXX. In this case, the string return parameter may
// hold a reason why. In all other cases, it'll be the empty string.
// srcConstant indicates whether the value of type src is a constant.
function convert_op(src_constant: boolean, mutable src: &types::Type, mutable dst: &types::Type) -> (ir::Op, string) {
    if src == dst {
        return (ir::OCONVNOP, "")
    }
    if src == nil or dst == nil {
        return (ir::OXXX, "")
    }
    if src.is_ptr() and dst.is_ptr() and dst.elem().not_in_heap() and not src.elem().not_in_heap() {
        let why = fmt::sprintf(":\n\t%v is incomplete (or unallocatable), but %v is not", dst.elem(), src.elem())
        return (ir::OXXX, why)
    }
    if src.is_string() and dst.is_slice() and dst.elem().not_in_heap() and (dst.elem().kind() == types::byte_type.kind() or dst.elem().kind() == types::rune_type.kind()) {
        let why = fmt::sprintf(":\n\t%v is incomplete (or unallocatable)", dst.elem())
        return (ir::OXXX, why)
    }
    let (op, why) = assign_op(src, dst)
    if op != ir::OXXX {
        return (op, why)
    }
    if src.is_interface() or dst.is_interface() {
        return (ir::OXXX, why)
    }
    if types::identical_ignore_tags(src.underlying(), dst.underlying()) {
        return (ir::OCONVNOP, "")
    }
    if src.is_ptr() and dst.is_ptr() and src.sym() == nil and dst.sym() == nil {
        if types::identical_ignore_tags(src.elem().underlying(), dst.elem().underlying()) {
            return (ir::OCONVNOP, "")
        }
    }
    if (src.is_integer() or src.is_float()) and (dst.is_integer() or dst.is_float()) {
        if types::sim_type[src.kind()] == types::sim_type[dst.kind()] {
            return (ir::OCONVNOP, "")
        }
        return (ir::OCONV, "")
    }
    if src.is_complex() and dst.is_complex() {
        if types::sim_type[src.kind()] == types::sim_type[dst.kind()] {
            return (ir::OCONVNOP, "")
        }
        return (ir::OCONV, "")
    }
    if src_constant and (src.is_integer() or src.is_float() or src.is_complex()) and (dst.is_integer() or dst.is_float() or dst.is_complex()) {
        return (ir::OCONV, "")
    }
    if src.is_integer() and dst.is_string() {
        return (ir::ORUNESTR, "")
    }
    if src.is_slice() and dst.is_string() {
        if src.elem().kind() == types::byte_type.kind() {
            return (ir::OBYTES2_STR, "")
        }
        if src.elem().kind() == types::rune_type.kind() {
            return (ir::ORUNES2_STR, "")
        }
    }
    if src.is_string() and dst.is_slice() {
        if dst.elem().kind() == types::byte_type.kind() {
            return (ir::OSTR2_BYTES, "")
        }
        if dst.elem().kind() == types::rune_type.kind() {
            return (ir::OSTR2_RUNES, "")
        }
    }
    if (src.is_ptr() or src.is_uintptr()) and dst.is_unsafe_ptr() {
        return (ir::OCONVNOP, "")
    }
    if src.is_unsafe_ptr() and (dst.is_ptr() or dst.is_uintptr()) {
        return (ir::OCONVNOP, "")
    }
    if src.is_slice() {
        if dst.is_array() and types::identical(src.elem(), dst.elem()) {
            return (ir::OSLICE2_ARR, "")
        }
        if dst.is_ptr() and dst.elem().is_array() and types::identical(src.elem(), dst.elem().elem()) {
            return (ir::OSLICE2_ARRPTR, "")
        }
    }
    return (ir::OXXX, "")
}

// A dlist stores a pointer to a TFIELD Type embedded within
// a TSTRUCT or TINTER Type.
struct Dlist {
    field: &types::Field,
}

// dotpath computes the unique shortest explicit selector path to fully qualify
// a selection expression x.f, where x is of type t and f is the symbol s.
// If no such path exists, dotpath returns nil.
// If there are multiple shortest paths to the same depth, ambig is true.
function dotpath(s: &types::Sym, t: &types::Type, save: &&types::Field, ignorecase: boolean) -> ([Dlist], boolean) {
    {
        let mutable d = 0
        loop {
            if d > dotlist.length() {
                dotlist = dotlist.appending(Dlist {})
            }
            {
                let (c, more) = adddot1(s, t, d, save, ignorecase)
                if c == 1 {
                    return (dotlist[..<d], false)
                } else if c > 1 {
                    return (nil, true)
                } else if not more {
                    return (nil, false)
                }
            }
            d += 1
        }
    }
}

function expand0(t: &types::Type) {
    let mutable u = t
    if u.is_ptr() {
        u = u.elem()
    }
    if u.is_interface() {
        for f in u.all_methods() {
            if f.sym.uniq() {
                continue
            }
            f.sym.set_uniq(true)
            slist = slist.appending(Symlink { field: f })
        }
        return
    }
    u = types::receiver_base_type(t)
    if u != nil {
        for f in u.methods() {
            if f.sym.uniq() {
                continue
            }
            f.sym.set_uniq(true)
            slist = slist.appending(Symlink { field: f })
        }
    }
}

function expand1(mutable t: &types::Type, top: boolean) {
    if t.recur() {
        return
    }
    t.set_recur(true)
    if not top {
        expand0(t)
    }
    let mutable u = t
    if u.is_ptr() {
        u = u.elem()
    }
    if u.is_struct() or u.is_interface() {
        let mutable fields: [&types::Field] = nil
        if u.is_struct() {
            fields = u.fields()
        } else {
            fields = u.all_methods()
        }
        for f in fields {
            if f.embedded == 0 {
                continue
            }
            if f.sym == nil {
                continue
            }
            expand1(f.type, false)
        }
    }
    t.set_recur(false)
}

function ifacelookdot(s: &types::Sym, t: &types::Type, ignorecase: boolean) -> &types::Field {
    if t == nil {
        return nil
    }
    let mutable m: &types::Field = nil
    let (path, _) = dotpath(s, t, &m, ignorecase)
    if path == nil {
        return nil
    }
    if not m.is_method() {
        return nil
    }
    return m
}

// implements reports whether t implements the interface iface. t can be
// an interface, a type parameter, or a concrete type.
export function implements(t: &types::Type, iface: &types::Type) -> boolean {
    let mutable missing: &types::Field = nil
    let mutable have: &types::Field = nil
    let mutable ptr: integer = 0
    return implements_inner(t, iface, &missing, &have, &ptr)
}

// implements_explain reports whether t implements the interface iface. t can be
// an interface, a type parameter, or a concrete type. If t does not implement
// iface, a non-empty string is returned explaining why.
export function implements_explain(t: &types::Type, iface: &types::Type) -> string {
    let mutable missing: &types::Field = nil
    let mutable have: &types::Field = nil
    let mutable ptr: integer = 0
    if implements_inner(t, iface, &missing, &have, &ptr) {
        return ""
    }
    if isptrto(t, types::TINTER) {
        return fmt::sprintf("%v is pointer to interface, not interface", t)
    } else if have != nil and have.sym == missing.sym and have.nointerface() {
        return fmt::sprintf("%v does not implement %v (%v method is marked 'nointerface')", t, iface, missing.sym)
    } else if have != nil and have.sym == missing.sym {
        return fmt::sprintf("%v does not implement %v (wrong type for %v method)\n" + "\t\thave %v%S\n\t\twant %v%S", t, iface, missing.sym, have.sym, have.type, missing.sym, missing.type)
    } else if ptr != 0 {
        return fmt::sprintf("%v does not implement %v (%v method has pointer receiver)", t, iface, missing.sym)
    } else if have != nil {
        return fmt::sprintf("%v does not implement %v (missing %v method)\n" + "\t\thave %v%S\n\t\twant %v%S", t, iface, missing.sym, have.sym, have.type, missing.sym, missing.type)
    }
    return fmt::sprintf("%v does not implement %v (missing %v method)", t, iface, missing.sym)
}

// implements_inner reports whether t implements the interface iface. t can be
// an interface, a type parameter, or a concrete type. If implements returns
// false, it stores a method of iface that is not implemented in *m. If the
// method name matches but the type is wrong, it additionally stores the type
// of the method (on t) in *samename.
function implements_inner(mutable t: &types::Type, mutable iface: &types::Type, mutable m: &&types::Field, mutable samename: &&types::Field, mutable ptr: &integer) -> boolean {
    let t0 = t
    if t == nil {
        return false
    }
    if t.is_interface() {
        let mutable i = 0
        let tms = t.all_methods()
        for im in iface.all_methods() {
            while i < tms.length() and tms[i].sym != im.sym {
                i += 1
            }
            if i == tms.length() {
                *m = im
                *samename = nil
                *ptr = 0
                return false
            }
            let tm = tms[i]
            if not types::identical(tm.type, im.type) {
                *m = im
                *samename = tm
                *ptr = 0
                return false
            }
        }
        return true
    }
    t = types::receiver_base_type(t)
    let mutable tms: [&types::Field] = nil
    if t != nil {
        calc_methods(t)
        tms = t.all_methods()
    }
    let mutable i = 0
    for im in iface.all_methods() {
        while i < tms.length() and tms[i].sym != im.sym {
            i += 1
        }
        if i == tms.length() {
            *m = im
            *samename = ifacelookdot(im.sym, t, true)
            *ptr = 0
            return false
        }
        let mutable tm = tms[i]
        if tm.nointerface() or not types::identical(tm.type, im.type) {
            *m = im
            *samename = tm
            *ptr = 0
            return false
        }
        if not types::is_method_applicable(t0, tm) {
            if false and base::flag.lower_r != 0 {
                base::errorf("interface pointer mismatch")
            }
            *m = im
            *samename = nil
            *ptr = 1
            return false
        }
    }
    return true
}

function isptrto(mutable t: &types::Type, et: types::Kind) -> boolean {
    if t == nil {
        return false
    }
    if not t.is_ptr() {
        return false
    }
    t = t.elem()
    if t == nil {
        return false
    }
    if t.kind() != et {
        return false
    }
    return true
}

// lookdot0 returns the number of fields or methods named s associated
// with Type t. If exactly one exists, it will be returned in *save
// (if save is not nil).
function lookdot0(s: &types::Sym, mutable t: &types::Type, mutable save: &&types::Field, ignorecase: boolean) -> integer {
    let mutable u = t
    if u.is_ptr() {
        u = u.elem()
    }
    let mutable c = 0
    if u.is_struct() or u.is_interface() {
        let mutable fields: [&types::Field] = nil
        if u.is_struct() {
            fields = u.fields()
        } else {
            fields = u.all_methods()
        }
        for f in fields {
            if f.sym == s or (ignorecase and f.is_method() and strings::equal_fold(f.sym.name, s.name)) {
                if save != nil {
                    *save = f
                }
                c += 1
            }
        }
    }
    u = t
    if t.sym() != nil and t.is_ptr() and not t.elem().is_ptr() {
        u = t.elem()
    }
    u = types::receiver_base_type(u)
    if u != nil {
        for f in u.methods() {
            if f.embedded == 0 and (f.sym == s or (ignorecase and strings::equal_fold(f.sym.name, s.name))) {
                if save != nil {
                    *save = f
                }
                c += 1
            }
        }
    }
    return c
}

let mutable slist: [Symlink] = nil

struct Symlink {
    field: &types::Field,
}

// field_offset returns the offset of field f in t,
// including any implicit offsets from embedded fields.
export function field_offset(t: &types::Type, f: &types::Field) -> int64 {
    if f.sym == nil {
        return f.offset
    }
    let (path, ambig) = dotpath(f.sym, t, nil, false)
    if path == nil or ambig {
        return f.offset
    }
    let mutable offset: int64 = 0
    for d in path {
        offset += d.field.offset
    }
    offset += f.offset
    return offset
}
