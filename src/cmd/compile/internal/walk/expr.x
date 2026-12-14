// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/walk/expr.go
module walk

import fmt
import go.constant
import internal.abi
import internal.buildcfg
import strings
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.noder
import cmd.compile.internal.objw
import cmd.compile.internal.reflectdata
import cmd.compile.internal.rttype
import cmd.compile.internal.staticdata
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.objabi

// The result of walkExpr MUST be assigned back to n, e.g.
// n.Left = walkExpr(n.Left, init)
function walk_expr(mutable n: ir::Node, mutable init: &ir::Nodes) -> ir::Node {
    if n == nil {
        return n
    }
    {
        let (n, ok) = try_as<ir::InitNode>(n)
        if ok and init == n.ptr_init() {
            base::fatalf("walkExpr init == &n->ninit")
        }
    }
    if n.init().length() != 0 {
        walk_stmt_list(n.init())
        init.append(ir::take_init(n)...)
    }
    let lno = ir::set_pos(n)
    if base::flag.lower_w > 1 {
        ir::dump("before walk expr", n)
    }
    if n.typecheck() != 1 {
        base::fatalf("missed typecheck: %+v", n)
    }
    if n.type().is_untyped() {
        base::fatalf("expression has untyped type: %+v", n)
    }
    n = walk_expr1(n, init)
    {
        let mutable typ = n.type()
        if typ != nil and typ.kind() != types::TBLANK and not typ.is_func_arg_struct() {
            types::check_size(typ)
        }
    }
    {
        let (mutable n, ok) = try_as<&ir::Name>(n)
        if ok and n.heapaddr != nil {
            types::check_size(n.heapaddr.mini_expr.type())
        }
    }
    if ir::is_const(n, constant::STRING) {
        _ = staticdata::string_sym(n.pos(), constant::string_val(n.val()))
    }
    if base::flag.lower_w != 0 and n != nil {
        ir::dump("after walk expr", n)
    }
    base::pos = lno
    return n
}

function walk_expr1(n: ir::Node, init: &ir::Nodes) -> ir::Node {
    when n.op() is {
        ir::OGETG | ir::OGETCALLERSP => {
            return n
        }
        ir::OTYPE | ir::ONAME | ir::OLITERAL | ir::ONIL | ir::OLINKSYMOFFSET => {
            return n
        }
        ir::OMETHEXPR => {
            let mutable n = assert_as<&ir::SelectorExpr>(n)
            return n.func_name()
        }
        ir::OMIN | ir::OMAX => {
            let n = assert_as<&ir::CallExpr>(n)
            return walk_min_max(n, init)
        }
        ir::ONOT | ir::ONEG | ir::OPLUS | ir::OBITNOT | ir::OREAL | ir::OIMAG | ir::OSPTR | ir::OITAB | ir::OIDATA => {
            let mutable n = assert_as<&ir::UnaryExpr>(n)
            n.x = walk_expr(n.x, init)
            return n
        }
        ir::ODOTMETH | ir::ODOTINTER => {
            let mutable n = assert_as<&ir::SelectorExpr>(n)
            n.x = walk_expr(n.x, init)
            return n
        }
        ir::OADDR => {
            let mutable n = assert_as<&ir::AddrExpr>(n)
            n.x = walk_expr(n.x, init)
            return n
        }
        ir::ODEREF => {
            let mutable n = assert_as<&ir::StarExpr>(n)
            n.x = walk_expr(n.x, init)
            return n
        }
        ir::OMAKEFACE | ir::OAND | ir::OANDNOT | ir::OSUB | ir::OMUL | ir::OADD | ir::OOR | ir::OXOR | ir::OLSH | ir::ORSH | ir::OUNSAFEADD => {
            let mutable n = assert_as<&ir::BinaryExpr>(n)
            n.x = walk_expr(n.x, init)
            n.y = walk_expr(n.y, init)
            if n.mini_expr.mini_node.op() == ir::OUNSAFEADD and ir::should_check_ptr(ir::cur_func, 1) {
                let x = typecheck::conv_nop(n.x, types::types[types::TUINTPTR])
                let y = typecheck::conv(n.y, types::types[types::TUINTPTR])
                let conv = typecheck::conv_nop(ir::new_binary_expr(n.mini_expr.mini_node.pos(), ir::OADD, x, y), types::types[types::TUNSAFEPTR])
                walk_expr(conv, init)
            }
            return n
        }
        ir::OUNSAFESLICE => {
            let n = assert_as<&ir::BinaryExpr>(n)
            return walk_unsafe_slice(n, init)
        }
        ir::OUNSAFESTRING => {
            let n = assert_as<&ir::BinaryExpr>(n)
            return walk_unsafe_string(n, init)
        }
        ir::OUNSAFESTRINGDATA | ir::OUNSAFESLICEDATA => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return walk_unsafe_data(n, init)
        }
        ir::ODOT | ir::ODOTPTR => {
            let n = assert_as<&ir::SelectorExpr>(n)
            return walk_dot(n, init)
        }
        ir::ODOTTYPE | ir::ODOTTYPE2 => {
            let n = assert_as<&ir::TypeAssertExpr>(n)
            return walk_dot_type(n, init)
        }
        ir::ODYNAMICDOTTYPE | ir::ODYNAMICDOTTYPE2 => {
            let n = assert_as<&ir::DynamicTypeAssertExpr>(n)
            return walk_dynamic_dot_type(n, init)
        }
        ir::OLEN | ir::OCAP => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return walk_len_cap(n, init)
        }
        ir::OCOMPLEX => {
            let mutable n = assert_as<&ir::BinaryExpr>(n)
            n.x = walk_expr(n.x, init)
            n.y = walk_expr(n.y, init)
            return n
        }
        ir::OEQ | ir::ONE | ir::OLT | ir::OLE | ir::OGT | ir::OGE => {
            let n = assert_as<&ir::BinaryExpr>(n)
            return walk_compare(n, init)
        }
        ir::OANDAND | ir::OOROR => {
            let n = assert_as<&ir::LogicalExpr>(n)
            return walk_logical(n, init)
        }
        ir::OPRINT | ir::OPRINTLN => {
            return walk_print(assert_as<&ir::CallExpr>(n), init)
        }
        ir::OPANIC => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return mkcall("gopanic", nil, init, n.x)
        }
        ir::ORECOVER => {
            return walk_recover(assert_as<&ir::CallExpr>(n), init)
        }
        ir::OCFUNC => {
            return n
        }
        ir::OCALLINTER | ir::OCALLFUNC => {
            let n = assert_as<&ir::CallExpr>(n)
            return walk_call(n, init)
        }
        ir::OAS | ir::OASOP => {
            return walk_assign(init, n)
        }
        ir::OAS2 => {
            let n = assert_as<&ir::AssignListStmt>(n)
            return walk_assign_list(init, n)
        }
        ir::OAS2_FUNC => {
            let n = assert_as<&ir::AssignListStmt>(n)
            return walk_assign_func(init, n)
        }
        ir::OAS2_RECV => {
            let n = assert_as<&ir::AssignListStmt>(n)
            return walk_assign_recv(init, n)
        }
        ir::OAS2_MAPR => {
            let n = assert_as<&ir::AssignListStmt>(n)
            return walk_assign_map_read(init, n)
        }
        ir::ODELETE => {
            let n = assert_as<&ir::CallExpr>(n)
            return walk_delete(init, n)
        }
        ir::OAS2_DOTTYPE => {
            let n = assert_as<&ir::AssignListStmt>(n)
            return walk_assign_dot_type(n, init)
        }
        ir::OCONVIFACE => {
            let n = assert_as<&ir::ConvExpr>(n)
            return walk_conv_interface(n, init)
        }
        ir::OCONV | ir::OCONVNOP => {
            let n = assert_as<&ir::ConvExpr>(n)
            return walk_conv(n, init)
        }
        ir::OSLICE2_ARR => {
            let n = assert_as<&ir::ConvExpr>(n)
            return walk_slice_to_array(n, init)
        }
        ir::OSLICE2_ARRPTR => {
            let mutable n = assert_as<&ir::ConvExpr>(n)
            n.x = walk_expr(n.x, init)
            return n
        }
        ir::ODIV | ir::OMOD => {
            let n = assert_as<&ir::BinaryExpr>(n)
            return walk_div_mod(n, init)
        }
        ir::OINDEX => {
            let n = assert_as<&ir::IndexExpr>(n)
            return walk_index(n, init)
        }
        ir::OINDEXMAP => {
            let n = assert_as<&ir::IndexExpr>(n)
            return walk_index_map(n, init)
        }
        ir::ORECV => {
            base::fatalf("walkExpr ORECV")
            panic("unreachable")
        }
        ir::OSLICEHEADER => {
            let n = assert_as<&ir::SliceHeaderExpr>(n)
            return walk_slice_header(n, init)
        }
        ir::OSTRINGHEADER => {
            let n = assert_as<&ir::StringHeaderExpr>(n)
            return walk_string_header(n, init)
        }
        ir::OSLICE | ir::OSLICEARR | ir::OSLICESTR | ir::OSLICE3 | ir::OSLICE3_ARR => {
            let n = assert_as<&ir::SliceExpr>(n)
            return walk_slice(n, init)
        }
        ir::ONEW => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return walk_new(n, init)
        }
        ir::OADDSTR => {
            return walk_add_string(assert_as<&ir::AddStringExpr>(n), init, nil)
        }
        ir::OAPPEND => {
            base::fatalf("append outside assignment")
            panic("unreachable")
        }
        ir::OCOPY => {
            return walk_copy(assert_as<&ir::BinaryExpr>(n), init, base::flag.cfg.instrumenting and not base::flag.compiling_runtime)
        }
        ir::OCLEAR => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return walk_clear(n, init)
        }
        ir::OCLOSE => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return walk_close(n, init)
        }
        ir::OMAKECHAN => {
            let n = assert_as<&ir::MakeExpr>(n)
            return walk_make_chan(n, init)
        }
        ir::OMAKEMAP => {
            let n = assert_as<&ir::MakeExpr>(n)
            return walk_make_map(n, init)
        }
        ir::OMAKESLICE => {
            let n = assert_as<&ir::MakeExpr>(n)
            return walk_make_slice(n, init)
        }
        ir::OMAKESLICECOPY => {
            let n = assert_as<&ir::MakeExpr>(n)
            return walk_make_slice_copy(n, init)
        }
        ir::ORUNESTR => {
            let n = assert_as<&ir::ConvExpr>(n)
            return walk_rune_to_string(n, init)
        }
        ir::OBYTES2_STR | ir::ORUNES2_STR => {
            let n = assert_as<&ir::ConvExpr>(n)
            return walk_bytes_runes_to_string(n, init)
        }
        ir::OBYTES2_STRTMP => {
            let n = assert_as<&ir::ConvExpr>(n)
            return walk_bytes_to_string_temp(n, init)
        }
        ir::OSTR2_BYTES => {
            let n = assert_as<&ir::ConvExpr>(n)
            return walk_string_to_bytes(n, init)
        }
        ir::OSTR2_BYTESTMP => {
            let n = assert_as<&ir::ConvExpr>(n)
            return walk_string_to_bytes_temp(n, init)
        }
        ir::OSTR2_RUNES => {
            let n = assert_as<&ir::ConvExpr>(n)
            return walk_string_to_runes(n, init)
        }
        ir::OARRAYLIT | ir::OSLICELIT | ir::OMAPLIT | ir::OSTRUCTLIT | ir::OPTRLIT => {
            return walk_comp_lit(n, init)
        }
        ir::OSEND => {
            let n = assert_as<&ir::SendStmt>(n)
            return walk_send(n, init)
        }
        ir::OCLOSURE => {
            return walk_closure(assert_as<&ir::ClosureExpr>(n), init)
        }
        ir::OMETHVALUE => {
            return walk_method_value(assert_as<&ir::SelectorExpr>(n), init)
        }
        ir::OMOVE2_HEAP => {
            let mutable n = assert_as<&ir::MoveToHeapExpr>(n)
            n.slice = walk_expr(n.slice, init)
            return n
        }
        _ => {
            ir::dump("walk", n)
            base::fatalf("walkExpr: switch 1 unknown op %+v", n.op())
            panic("unreachable")
        }
    }
}

// walk the whole tree of the body of an
// expression or simple statement.
// the types expressions are calculated.
// compile-time constants are evaluated.
// complex side effects like statements are appended to init.
function walk_expr_list(mutable s: [ir::Node], init: &ir::Nodes) {
    for i in 0..<s.length() {
        s[i] = walk_expr(s[i], init)
    }
}

function walk_expr_list_cheap(mutable s: [ir::Node], init: &ir::Nodes) {
    for (i, n) in s {
        s[i] = cheap_expr(n, init)
        s[i] = walk_expr(s[i], init)
    }
}

function walk_expr_list_safe(mutable s: [ir::Node], init: &ir::Nodes) {
    for (i, n) in s {
        s[i] = safe_expr(n, init)
        s[i] = walk_expr(s[i], init)
    }
}

// return side-effect free and cheap n, appending side effects to init.
// result may not be assignable.
function cheap_expr(n: ir::Node, init: &ir::Nodes) -> ir::Node {
    when n.op() is {
        ir::ONAME | ir::OLITERAL | ir::ONIL => {
            return n
        }
    }
    return copy_expr(n, n.type(), init)
}

// return side effect-free n, appending side effects to init.
// result is assignable if n is.
function safe_expr(n: ir::Node, mutable init: &ir::Nodes) -> ir::Node {
    if n == nil {
        return nil
    }
    if n.init().length() != 0 {
        walk_stmt_list(n.init())
        init.append(ir::take_init(n)...)
    }
    when n.op() is {
        ir::ONAME | ir::OLITERAL | ir::ONIL | ir::OLINKSYMOFFSET => {
            return n
        }
        ir::OLEN | ir::OCAP => {
            let n = assert_as<&ir::UnaryExpr>(n)
            let l = safe_expr(n.x, init)
            if l == n.x {
                return n
            }
            let mutable a = assert_as<&ir::UnaryExpr>(ir::copy(n))
            a.x = l
            return walk_expr(typecheck::expr(a), init)
        }
        ir::ODOT | ir::ODOTPTR => {
            let n = assert_as<&ir::SelectorExpr>(n)
            let l = safe_expr(n.x, init)
            if l == n.x {
                return n
            }
            let mutable a = assert_as<&ir::SelectorExpr>(ir::copy(n))
            a.x = l
            return walk_expr(typecheck::expr(a), init)
        }
        ir::ODEREF => {
            let n = assert_as<&ir::StarExpr>(n)
            let l = safe_expr(n.x, init)
            if l == n.x {
                return n
            }
            let mutable a = assert_as<&ir::StarExpr>(ir::copy(n))
            a.x = l
            return walk_expr(typecheck::expr(a), init)
        }
        ir::OINDEX | ir::OINDEXMAP => {
            let n = assert_as<&ir::IndexExpr>(n)
            let l = safe_expr(n.x, init)
            let r = safe_expr(n.index, init)
            if l == n.x and r == n.index {
                return n
            }
            let mutable a = assert_as<&ir::IndexExpr>(ir::copy(n))
            a.x = l
            a.index = r
            return walk_expr(typecheck::expr(a), init)
        }
        ir::OSTRUCTLIT | ir::OARRAYLIT | ir::OSLICELIT => {
            let n = assert_as<&ir::CompLitExpr>(n)
            if is_static_composite_literal(n) {
                return n
            }
        }
    }
    if ir::is_addressable(n) {
        base::fatalf("missing lvalue case in safeExpr: %v", n)
    }
    return cheap_expr(n, init)
}

function copy_expr(n: ir::Node, t: &types::Type, init: &ir::Nodes) -> ir::Node {
    let l = typecheck::temp_at(base::pos, ir::cur_func, t)
    append_walk_stmt(init, ir::new_assign_stmt(base::pos, l, n))
    return l
}

// walk_add_string walks a string concatenation expression x.
// If conv is non nil, x is the conv.X field.
function walk_add_string(mutable x: &ir::AddStringExpr, init: &ir::Nodes, mutable conv: &ir::ConvExpr) -> ir::Node {
    let c = x.list.length()
    if c < 2 {
        base::fatalf("walkAddString count %d too small", c)
    }
    let mutable typ = x.mini_expr.type()
    if conv != nil {
        typ = conv.mini_expr.type()
    }
    let mutable args: [ir::Node] = nil
    let mutable fn: string = ""
    let mutable fnsmall: string = ""
    let mutable fnbig: string = ""
    let mutable buf = typecheck::nod_nil()
    when {
        typ.is_string() => {
            if x.mini_expr.mini_node.esc() == ir::ESC_NONE {
                let mutable sz = 0 as int64
                for n1 in x.list {
                    if n1.op() == ir::OLITERAL {
                        sz += ir::string_val(n1).length() as int64
                    }
                }
                if sz < TMPSTRINGBUFSIZE {
                    buf = stack_buf_addr(TMPSTRINGBUFSIZE, types::types[types::TUINT8])
                }
            }
            args = [buf]
            (fnsmall, fnbig) = ("concatstring%d", "concatstrings")
        }
        typ.is_slice() and typ.elem().is_kind(types::TUINT8) => {
            if conv != nil and conv.mini_expr.mini_node.esc() == ir::ESC_NONE {
                buf = stack_buf_addr(TMPSTRINGBUFSIZE, types::types[types::TUINT8])
            }
            args = [buf]
            (fnsmall, fnbig) = ("concatbyte%d", "concatbytes")
        }
        _ => {
            base::fatalf_at(x.mini_expr.mini_node.pos(), "unexpected type: %v", typ)
        }
    }
    if c <= 5 {
        fn = fmt::sprintf(fnsmall, c)
        for n2 in x.list {
            args = args.appending(typecheck::conv(n2, types::types[types::TSTRING]))
        }
    } else {
        fn = fnbig
        let t = types::new_slice(types::types[types::TSTRING])
        let mutable slargs = ([ir::Node])::with_length(x.list.length())
        for (i, n2) in x.list {
            slargs[i] = typecheck::conv(n2, types::types[types::TSTRING])
        }
        let mutable slice = ir::new_comp_lit_expr(base::pos, ir::OCOMPLIT, t, slargs)
        slice.prealloc = x.prealloc
        args = args.appending(slice)
        slice.mini_expr.mini_node.set_esc(ir::ESC_NONE)
    }
    let cat = typecheck::lookup_runtime(fn)
    let mutable r = ir::new_call_expr(base::pos, ir::OCALL, cat, nil)
    r.args = args
    let mutable r1 = typecheck::expr(r)
    r1 = walk_expr(r1, init)
    r1.set_type(typ)
    return r1
}

struct HookInfo {
    param_type: types::Kind,
    args_num: integer,
    runtime_func: string,
}

let hooks = { "strings.EqualFold": HookInfo { param_type: types::TSTRING, args_num: 2, runtime_func: "libfuzzerHookEqualFold" } }

// walk_call walks an OCALLFUNC or OCALLINTER node.
function walk_call(mutable n: &ir::CallExpr, init: &ir::Nodes) -> ir::Node {
    if n.mini_expr.mini_node.op() == ir::OCALLMETH {
        base::fatalf_at(n.mini_expr.mini_node.pos(), "OCALLMETH missed by typecheck")
    }
    if n.mini_expr.mini_node.op() == ir::OCALLINTER or n.fun.op() == ir::OMETHEXPR {
        usemethod(n)
    }
    if n.mini_expr.mini_node.op() == ir::OCALLINTER {
        reflectdata::mark_used_iface_method(n)
    }
    if n.mini_expr.mini_node.op() == ir::OCALLFUNC and n.fun.op() == ir::OCLOSURE {
        direct_closure_call(n)
    }
    if ir::is_func_pc_intrinsic(n) {
        let name = (assert_as<&ir::Name>(n.fun)).sym().name
        let arg = n.args[0]
        let mutable want_abi: obj::ABI = 0
        when name is {
            "FuncPCABI0" => {
                want_abi = obj::ABI0
            }
            "FuncPCABIInternal" => {
                want_abi = obj::ABI_INTERNAL
            }
        }
        if n.mini_expr.type() != types::types[types::TUINTPTR] {
            base::fatalf_at(n.mini_expr.mini_node.pos(), "FuncPC intrinsic should return uintptr, got %v", n.mini_expr.type())
        }
        let n = ir::func_pc(n.mini_expr.mini_node.pos(), arg, want_abi)
        return walk_expr(n, init)
    }
    if n.mini_expr.mini_node.op() == ir::OCALLFUNC {
        let mutable fn = ir::static_callee_name(n.fun)
        if fn != nil and fn.sym().pkg.path == "internal/abi" and strings::has_prefix(fn.sym().name, "EscapeNonString[") {
            let mutable ps = fn.mini_expr.type().params()
            if ps.length() == 2 and ps[1].type.is_shape() {
                return walk_expr(n.args[1], init)
            }
        }
    }
    {
        let (mutable name, ok) = try_as<&ir::Name>(n.fun)
        if ok {
            let sym = name.sym()
            if sym.pkg.path == "go.runtime" and sym.name == "deferrangefunc" {
                ir::cur_func.set_has_defer(true)
                ir::cur_func.set_open_coded_defer_disallowed(true)
            }
        }
    }
    walk_call1(n, init)
    return n
}

function walk_call1(mutable n: &ir::CallExpr, mutable init: &ir::Nodes) {
    if n.mini_expr.mini_node.walked() {
        return
    }
    n.mini_expr.mini_node.set_walked(true)
    if n.mini_expr.mini_node.op() == ir::OCALLMETH {
        base::fatalf_at(n.mini_expr.mini_node.pos(), "OCALLMETH missed by typecheck")
    }
    let mutable args = n.args
    let params = n.fun.type().params()
    n.fun = walk_expr(n.fun, init)
    walk_expr_list(args, init)
    for (i, arg) in args {
        let param = params[i]
        if not types::identical(arg.type(), param.type) {
            base::fatalf_at(n.mini_expr.mini_node.pos(), "assigning %L to parameter %v (type %v)", arg, param.sym, param.type)
        }
        if may_call(arg) {
            let tmp = typecheck::temp_at(base::pos, ir::cur_func, param.type)
            init.append(convas(assert_as<&ir::AssignStmt>(typecheck::stmt(ir::new_assign_stmt(base::pos, tmp, arg))), init))
            args[i] = tmp
        }
    }
    let fun_sym = n.fun.sym()
    if base::debug.libfuzzer != 0 and fun_sym != nil {
        {
            let (hook, found) = hooks[fun_sym.pkg.path + "." + fun_sym.name]
            if found {
                if args.length() != hook.args_num {
                    panic(fmt::sprintf("%s.%s expects %d arguments, but received %d", fun_sym.pkg.path, fun_sym.name, hook.args_num, args.length()))
                }
                let mutable hook_args: [ir::Node] = nil
                for arg in args {
                    hook_args = hook_args.appending(tracecmp_arg(arg, types::types[hook.param_type], init))
                }
                hook_args = hook_args.appending(fake_pc(n))
                init.append(mkcall(hook.runtime_func, nil, init, hook_args...))
            }
        }
    }
}

// walk_div_mod walks an ODIV or OMOD node.
function walk_div_mod(mutable n: &ir::BinaryExpr, init: &ir::Nodes) -> ir::Node {
    n.x = walk_expr(n.x, init)
    n.y = walk_expr(n.y, init)
    let et = n.x.type().kind()
    if types::is_complex[et] and n.mini_expr.mini_node.op() == ir::ODIV {
        let t = n.mini_expr.type()
        let call = mkcall("complex128div", types::types[types::TCOMPLEX128], init, typecheck::conv(n.x, types::types[types::TCOMPLEX128]), typecheck::conv(n.y, types::types[types::TCOMPLEX128]))
        return typecheck::conv(call, t)
    }
    if types::is_float[et] {
        return n
    }
    if types::reg_size < 8 and (et == types::TINT64 or et == types::TUINT64) {
        if n.y.op() == ir::OLITERAL {
            when et is {
                types::TINT64 => {
                    if ir::int64_val(n.y) != 0 {
                        return n
                    }
                }
                types::TUINT64 => {
                    if ir::uint64_val(n.y) != 0 {
                        return n
                    }
                }
            }
        }
        let mutable fn: string = ""
        if et == types::TINT64 {
            fn = "int64"
        } else {
            fn = "uint64"
        }
        if n.mini_expr.mini_node.op() == ir::ODIV {
            fn += "div"
        } else {
            fn += "mod"
        }
        return mkcall(fn, n.mini_expr.type(), init, typecheck::conv(n.x, types::types[et]), typecheck::conv(n.y, types::types[et]))
    }
    return n
}

// walk_dot walks an ODOT or ODOTPTR node.
function walk_dot(mutable n: &ir::SelectorExpr, init: &ir::Nodes) -> ir::Node {
    usefield(n)
    n.x = walk_expr(n.x, init)
    return n
}

// walk_dot_type walks an ODOTTYPE or ODOTTYPE2 node.
function walk_dot_type(mutable n: &ir::TypeAssertExpr, init: &ir::Nodes) -> ir::Node {
    n.x = walk_expr(n.x, init)
    if not n.mini_expr.type().is_interface() and not n.x.type().is_empty_interface() {
        n.i_tab = reflectdata::i_tab_addr_at(base::pos, n.mini_expr.type(), n.x.type())
    }
    if n.x.type().is_interface() and n.mini_expr.type().is_interface() and not n.mini_expr.type().is_empty_interface() {
        n.descriptor = make_type_assert_descriptor(n.mini_expr.type(), n.mini_expr.mini_node.op() == ir::ODOTTYPE2)
    }
    return n
}

// shape_type_assert_impossible reports whether a type assertion from src
// to concrete type dst can never succeed because they have
// incompatible shape types.
function shape_type_assert_impossible(src: ir::Node, mutable dst: &types::Type) -> boolean {
    if dst.is_interface() {
        return false
    }
    let src_shape = conv_iface_shape_type(src)
    if src_shape == nil {
        return false
    }
    return not types::identical(src_shape, noder::shapify(dst, false)) and not types::identical(src_shape, noder::shapify(dst, true))
}

// conv_iface_shape_type returns the shape type from which src was
// created via OCONVIFACE, or nil.
function conv_iface_shape_type(mutable src: ir::Node) -> &types::Type {
    loop {
        when src is {
            &ir::ParenExpr as s => {
                src = s.x
                continue
            }
            &ir::ConvExpr as s => {
                if s.mini_expr.mini_node.op() == ir::OCONVNOP {
                    src = s.x
                    continue
                }
                if s.mini_expr.mini_node.op() == ir::OCONVIFACE {
                    let mutable src_type = s.x.type()
                    if src_type != nil and not src_type.is_interface() and src_type.is_shape() {
                        return src_type
                    }
                    return nil
                }
            }
        }
        break
    }
    {
        let (mutable name, ok) = try_as<&ir::Name>(src)
        if ok and shape_conv_sources != nil {
            return shape_conv_sources[name.canonical()]
        }
    }
    return nil
}

function make_type_assert_descriptor(target: &types::Type, can_fail: boolean) -> &obj::LSym {
    let mutable lsym = types::local_pkg.lookup(fmt::sprintf(".typeAssert.%d", type_assert_gen)).linksym_abi(obj::ABI0)
    type_assert_gen += 1
    let c = rttype::new_cursor(lsym, 0, rttype::type_assert)
    c.field("Cache").write_ptr(typecheck::lookup_runtime_var("emptyTypeAssertCache"))
    c.field("Inter").write_ptr(reflectdata::type_linksym(target))
    c.field("CanFail").write_bool(can_fail)
    objw::global(lsym, rttype::type_assert.size() as int32, obj::LOCAL)
    lsym.gotype = reflectdata::type_linksym(rttype::type_assert)
    return lsym
}

let mutable type_assert_gen: integer = 0

// walk_dynamic_dot_type walks an ODYNAMICDOTTYPE or ODYNAMICDOTTYPE2 node.
function walk_dynamic_dot_type(mutable n: &ir::DynamicTypeAssertExpr, init: &ir::Nodes) -> ir::Node {
    n.x = walk_expr(n.x, init)
    n.r_type = walk_expr(n.r_type, init)
    n.i_tab = walk_expr(n.i_tab, init)
    if n.r_type != nil and n.r_type.op() == ir::OADDR {
        let addr = assert_as<&ir::AddrExpr>(n.r_type)
        if addr.x.op() == ir::OLINKSYMOFFSET {
            let mutable r = ir::new_type_assert_expr(n.mini_expr.mini_node.pos(), n.x, n.mini_expr.type())
            if n.mini_expr.mini_node.op() == ir::ODYNAMICDOTTYPE2 {
                r.set_op(ir::ODOTTYPE2)
            }
            r.mini_expr.set_type(n.mini_expr.type())
            r.mini_expr.mini_node.set_typecheck(1)
            return walk_expr(r, init)
        }
    }
    return n
}

// walk_index walks an OINDEX node.
function walk_index(mutable n: &ir::IndexExpr, init: &ir::Nodes) -> ir::Node {
    n.x = walk_expr(n.x, init)
    let r = n.index
    n.index = walk_expr(n.index, init)
    if n.mini_expr.bounded() {
        return n
    }
    let mutable t = n.x.type()
    if t != nil and t.is_ptr() {
        t = t.elem()
    }
    if t.is_array() {
        n.mini_expr.set_bounded(bounded(r, t.num_elem()))
        if base::flag.lower_m != 0 and n.mini_expr.bounded() and not ir::is_const(n.index, constant::INT) {
            base::warn("index bounds check elided")
        }
    } else if ir::is_const(n.x, constant::STRING) {
        n.mini_expr.set_bounded(bounded(r, ir::string_val(n.x).length() as int64))
        if base::flag.lower_m != 0 and n.mini_expr.bounded() and not ir::is_const(n.index, constant::INT) {
            base::warn("index bounds check elided")
        }
    }
    return n
}

// map_key_arg returns an expression for key that is suitable to be passed
// as the key argument for runtime map* functions.
// n is the map indexing or delete Node (to provide Pos).
function map_key_arg(fast: integer, n: ir::Node, key: ir::Node, assigned: boolean) -> ir::Node {
    if fast == MAPSLOW {
        return typecheck::nod_addr(key)
    }
    if assigned {
        return key
    }
    when fast is {
        MAPFAST32PTR => {
            return ir::new_conv_expr(n.pos(), ir::OCONVNOP, types::types[types::TUINT32], key)
        }
        MAPFAST64PTR => {
            return ir::new_conv_expr(n.pos(), ir::OCONVNOP, types::types[types::TUINT64], key)
        }
        _ => {
            return key
        }
    }
}

// walk_index_map walks an OINDEXMAP node.
// It replaces m[k] with *map{access1,assign}(maptype, m, &k)
function walk_index_map(mutable n: &ir::IndexExpr, init: &ir::Nodes) -> ir::Node {
    n.x = walk_expr(n.x, init)
    n.index = walk_expr(n.index, init)
    let map_ = n.x
    let mutable t = map_.type()
    let fast = mapfast(t)
    let key = map_key_arg(fast, n, n.index, n.assigned)
    let mutable args: [ir::Node] = [reflectdata::index_map_r_type(base::pos, n), map_, key]
    let mutable map_fn: ir::Node = nil
    when {
        n.assigned => {
            map_fn = mapfn(mapassign[fast], t, false)
        }
        t.elem().size() > abi::ZERO_VAL_SIZE => {
            args = args.appending(reflectdata::zero_addr(t.elem().size()))
            map_fn = mapfn("mapaccess1_fat", t, true)
        }
        _ => {
            map_fn = mapfn(mapaccess1[fast], t, false)
        }
    }
    let mutable call = mkcall1(map_fn, nil, init, args...)
    call.mini_expr.set_type(types::new_ptr(t.elem()))
    call.mini_expr.mark_non_nil()
    let mutable star = ir::new_star_expr(base::pos, call)
    star.mini_expr.set_type(t.elem())
    star.mini_expr.mini_node.set_typecheck(1)
    return star
}

// walk_logical walks an OANDAND or OOROR node.
function walk_logical(mutable n: &ir::LogicalExpr, init: &ir::Nodes) -> ir::Node {
    n.x = walk_expr(n.x, init)
    let mutable ll: ir::Nodes = nil
    n.y = walk_expr(n.y, &ll)
    n.y = ir::init_expr(ll, n.y)
    return n
}

// walk_send walks an OSEND node.
function walk_send(n: &ir::SendStmt, init: &ir::Nodes) -> ir::Node {
    let mutable n1 = n.value
    n1 = typecheck::assign_conv(n1, n.chan.type().elem(), "chan send")
    n1 = walk_expr(n1, init)
    n1 = typecheck::nod_addr(n1)
    return mkcall1(chanfn("chansend1", 2, n.chan.type()), nil, init, n.chan, n1)
}

// walk_slice walks an OSLICE, OSLICEARR, OSLICESTR, OSLICE3, or OSLICE3ARR node.
function walk_slice(mutable n: &ir::SliceExpr, init: &ir::Nodes) -> ir::Node {
    n.x = walk_expr(n.x, init)
    n.low = walk_expr(n.low, init)
    if n.low != nil and ir::is_zero(n.low) {
        n.low = nil
    }
    n.high = walk_expr(n.high, init)
    n.max = walk_expr(n.max, init)
    if (n.mini_expr.mini_node.op() == ir::OSLICE or n.mini_expr.mini_node.op() == ir::OSLICESTR) and n.low == nil and n.high == nil {
        if base::debug.slice > 0 {
            base::warn("slice: omit slice operation")
        }
        return n.x
    }
    return n
}

// walk_slice_header walks an OSLICEHEADER node.
function walk_slice_header(mutable n: &ir::SliceHeaderExpr, init: &ir::Nodes) -> ir::Node {
    n.ptr = walk_expr(n.ptr, init)
    n.len = walk_expr(n.len, init)
    n.cap = walk_expr(n.cap, init)
    return n
}

// walk_string_header walks an OSTRINGHEADER node.
function walk_string_header(mutable n: &ir::StringHeaderExpr, init: &ir::Nodes) -> ir::Node {
    n.ptr = walk_expr(n.ptr, init)
    n.len = walk_expr(n.len, init)
    return n
}

// bounded reports whether integer n must be in range [0, max).
function bounded(n: ir::Node, max: int64) -> boolean {
    if n.type() == nil or not n.type().is_integer() {
        return false
    }
    let sign = n.type().is_signed()
    let mutable bits = (8 * n.type().size()) as int32
    if ir::is_small_int_const(n) {
        let v = ir::int64_val(n)
        return 0 <= v and v < max
    }
    when n.op() is {
        ir::OAND | ir::OANDNOT => {
            let mutable n = assert_as<&ir::BinaryExpr>(n)
            let mutable v = (-1) as int64
            when {
                ir::is_small_int_const(n.x) => {
                    v = ir::int64_val(n.x)
                }
                ir::is_small_int_const(n.y) => {
                    v = ir::int64_val(n.y)
                    if n.mini_expr.mini_node.op() == ir::OANDNOT {
                        v = ~v
                        if not sign {
                            v &= (1 << (bits as uint)) - 1
                        }
                    }
                }
            }
            if 0 <= v and v < max {
                return true
            }
        }
        ir::OMOD => {
            let n = assert_as<&ir::BinaryExpr>(n)
            if not sign and ir::is_small_int_const(n.y) {
                let v = ir::int64_val(n.y)
                if 0 <= v and v <= max {
                    return true
                }
            }
        }
        ir::ODIV => {
            let n = assert_as<&ir::BinaryExpr>(n)
            if not sign and ir::is_small_int_const(n.y) {
                let mutable v = ir::int64_val(n.y)
                while bits > 0 and v >= 2 {
                    bits -= 1
                    v >>= 1
                }
            }
        }
        ir::ORSH => {
            let n = assert_as<&ir::BinaryExpr>(n)
            if not sign and ir::is_small_int_const(n.y) {
                let v = ir::int64_val(n.y)
                if v > bits as int64 {
                    return max > 0
                }
                bits -= v as int32
            }
        }
    }
    if not sign and bits <= 62 and 1 << (bits as uint) <= max {
        return true
    }
    return false
}

// usemethod checks calls for uses of Method and MethodByName of reflect.Value,
// reflect.Type, reflect.(*rtype), and reflect.(*interfaceType).
function usemethod(n: &ir::CallExpr) {
    if base::ctxt.pkgpath == "reflect" {
        {
            let fn = ir::cur_func.nname.sym().name
            when {
                fn == "(*rtype).Method" | fn == "(*rtype).MethodByName" => {
                    return
                }
                fn == "(*interfaceType).Method" | fn == "(*interfaceType).MethodByName" => {
                    return
                }
                fn == "Value.Method" | fn == "Value.MethodByName" => {
                    return
                }
            }
        }
    }
    let (mutable dot, ok) = try_as<&ir::SelectorExpr>(n.fun)
    if not ok {
        return
    }
    let method_name = dot.sel.name
    let mutable t = dot.selection.type
    if t.num_params() != 1 or (t.num_results() != 1 and t.num_results() != 2) {
        return
    }
    {
        let p_kind = t.param(0).type.kind()
        when {
            method_name == "Method" and p_kind == types::TINT | method_name == "MethodByName" and p_kind == types::TSTRING => {
            }
            _ => {
                return
            }
        }
    }
    {
        let s = t.result(0).type.sym()
        when {
            s != nil and types::reflect_sym_name(s) == "Method" | s != nil and types::reflect_sym_name(s) == "Value" => {
            }
            _ => {
                return
            }
        }
    }
    let mutable target_name: ir::Node = nil
    when dot.mini_expr.mini_node.op() is {
        ir::ODOTINTER => {
            if method_name == "MethodByName" {
                target_name = n.args[0]
            }
        }
        ir::OMETHEXPR => {
            if method_name == "MethodByName" {
                target_name = n.args[1]
            }
        }
        _ => {
            base::fatalf_at(dot.mini_expr.mini_node.pos(), "usemethod: unexpected dot.Op() %s", dot.mini_expr.mini_node.op())
        }
    }
    if ir::is_const(target_name, constant::STRING) {
        let name = constant::string_val(target_name.val())
        ir::cur_func.l_sym.add_rel(base::ctxt, obj::Reloc { type: objabi::R_USENAMEDMETHOD, sym: staticdata::string_sym_no_common(name) })
    } else {
        ir::cur_func.l_sym.attribute.set(obj::ATTR_REFLECT_METHOD, true)
    }
}

function usefield(mutable n: &ir::SelectorExpr) {
    if not buildcfg::experiment.flags.field_track {
        return
    }
    when n.mini_expr.mini_node.op() is {
        ir::ODOT | ir::ODOTPTR => {
            break
        }
        _ => {
            base::fatalf("usefield %v", n.mini_expr.mini_node.op())
        }
    }
    let field = n.selection
    if field == nil {
        base::fatalf("usefield %v %v without paramfld", n.x.type(), n.sel)
    }
    if field.sym != n.sel {
        base::fatalf("field inconsistency: %v != %v", field.sym, n.sel)
    }
    if not strings::contains(field.note, "go:\"track\"") {
        return
    }
    let mutable outer = n.x.type()
    if outer.is_ptr() {
        outer = outer.elem()
    }
    if outer.sym() == nil {
        base::errorf("tracked field must be in named struct type")
    }
    let sym = reflectdata::track_sym(outer, field)
    if ir::cur_func.field_track == nil {
        ir::cur_func.field_track = ({&obj::LSym: struct {}})::new()
    }
    ir::cur_func.field_track[sym] = struct {}
}
