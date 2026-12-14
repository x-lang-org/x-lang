// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/dwarfgen/dwarf.go
module dwarfgen

import bytes
import flag
import fmt
import internal.buildcfg
import slices
import sort
import strings
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.reflectdata
import cmd.compile.internal.ssa
import cmd.compile.internal.ssagen
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.dwarf
import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.src

export function info(ctxt: &obj::Link, mutable fnsym: &obj::LSym, mutable infosym: &obj::LSym, curfn: obj::Func) -> ([dwarf::Scope], dwarf::InlCalls) {
    let mutable scopes: [dwarf::Scope] = nil
    let mutable inlcalls = dwarf::InlCalls {}
    let mutable fn = assert_as<&ir::Func>(curfn)
    if fn.nname != nil {
        let mutable expect = fn.linksym()
        if fnsym.attribute.abi() == obj::ABI0 {
            expect = fn.linksym_abi(obj::ABI0)
        }
        if fnsym != expect {
            base::fatalf("unexpected fnsym: %v != %v", fnsym, expect)
        }
    }
    let is_odclfunc = infosym.name == ""
    let mutable apdecls: [&ir::Name] = nil
    if is_odclfunc {
        for n in fn.dcl {
            if n.mini_expr.mini_node.op() != ir::ONAME {
                continue
            }
            when n.class is {
                ir::PAUTO => {
                    if not n.used() {
                        if fnsym.func().text != nil {
                            base::fatalf("debuginfo unused node (AllocFrame should truncate fn.Func.Dcl)")
                        }
                        continue
                    }
                }
                ir::PPARAM | ir::PPARAMOUT => {
                }
                _ => {
                    continue
                }
            }
            if not should_emit_dwarf_var(n) {
                continue
            }
            apdecls = apdecls.appending(n)
            if n.mini_expr.type().kind() == types::TSSA {
                continue
            }
            fnsym.func().record_auto_type(reflectdata::type_linksym(n.mini_expr.type()))
        }
    }
    let mutable closure_vars: {&ir::Name: int64} = nil
    if fn.needctxt() {
        closure_vars = ({&ir::Name: int64})::new()
        let mutable csiter = typecheck::new_closure_struct_iter(fn.closure_vars)
        loop {
            let (n, _, offset) = csiter.next()
            if n == nil {
                break
            }
            closure_vars[n] = offset
            if n.heapaddr != nil {
                closure_vars[n.heapaddr] = offset
            }
        }
    }
    let (decls, dwarf_vars) = create_dwarf_vars(fnsym, is_odclfunc, fn, apdecls, closure_vars)
    let mutable typesyms = []
    for t in fnsym.func().autot.keys() {
        typesyms = typesyms.appending(t)
    }
    for i in 0..<fnsym.r.length() {
        if fnsym.r[i].type == objabi::R_USEIFACE and not strings::has_prefix(fnsym.r[i].sym.name, "go:itab.") {
            typesyms = typesyms.appending(fnsym.r[i].sym)
        }
    }
    slices::sort_func(typesyms, function(a: &obj::LSym, b: &obj::LSym) -> integer {
        return strings::compare(a.name, b.name)
    })
    let mutable lastsym: &obj::LSym = nil
    for sym in typesyms {
        if sym == lastsym {
            continue
        }
        lastsym = sym
        infosym.add_rel(ctxt, obj::Reloc { type: objabi::R_USETYPE, sym: sym })
    }
    fnsym.func().autot = nil
    let mutable var_scopes: [ir::ScopeID] = nil
    for decl in decls {
        let pos = decl_pos(decl)
        var_scopes = var_scopes.appending(find_scope(fn.marks, pos))
    }
    scopes = assemble_scopes(fnsym, fn, dwarf_vars, var_scopes)
    if base::flag.gen_dwarf_inl > 0 {
        inlcalls = assemble_inlines(fnsym, dwarf_vars)
    }
    return (scopes, inlcalls)
}

function decl_pos(mutable decl: &ir::Name) -> src::XPos {
    return decl.canonical().mini_expr.mini_node.pos()
}

// create_dwarf_vars process fn, returning a list of DWARF variables and the
// Nodes they represent.
function create_dwarf_vars(mutable fnsym: &obj::LSym, complex_ok: boolean, fn: &ir::Func, ap_decls: [&ir::Name], closure_vars: {&ir::Name: int64}) -> ([&ir::Name], [&dwarf::Var]) {
    let mutable vars: [&dwarf::Var] = nil
    let mutable decls: [&ir::Name] = nil
    let mutable debug: &ssa::FuncDebug = nil
    let mutable var_id_map: {&ir::Name: ssa::VarID} = nil
    if fn.debug_info != nil {
        debug = assert_as<&ssa::FuncDebug>(fn.debug_info)
        var_id_map = ({&ir::Name: ssa::VarID})::with_capacity(debug.vars.length())
        for (i, n) in debug.vars {
            var_id_map[n] = i as ssa::VarID
        }
    }
    let can_use_complex = complex_ok and debug != nil
    let mutable seen = ({&ir::Name: boolean})::new()
    let mark_var_seen = function(n: &ir::Name, var_id: ssa::VarID) {
        seen[n] = true
        if debug != nil and var_id as integer < debug.var_slots.length() {
            for slot in debug.var_slots[var_id] {
                seen[debug.slots[slot].n] = true
            }
        }
    }
    for n in ap_decls {
        if not should_emit_dwarf_var(n) {
            continue
        }
        if can_use_complex {
            {
                let (vid, ok) = var_id_map[n]
                if ok {
                    {
                        let dvar = create_complex_var(fnsym, fn, vid, closure_vars)
                        if dvar != nil {
                            decls = decls.appending(n)
                            vars = vars.appending(dvar)
                            mark_var_seen(n, vid)
                            continue
                        }
                    }
                }
            }
        }
        seen[n] = true
        decls = decls.appending(n)
        vars = vars.appending(create_simple_var(fnsym, n, closure_vars))
    }
    if can_use_complex {
        for (i, n) in debug.vars {
            if seen[n] {
                continue
            }
            if not should_emit_dwarf_var(n) {
                continue
            }
            {
                let dvar = create_complex_var(fnsym, fn, i as ssa::VarID, closure_vars)
                if dvar != nil {
                    decls = decls.appending(n)
                    vars = vars.appending(dvar)
                    mark_var_seen(n, i as ssa::VarID)
                }
            }
        }
    }
    if debug != nil {
        for n in debug.opt_dcl {
            if seen[n] {
                continue
            }
            if n.class != ir::PAUTO {
                continue
            }
            types::calc_size(n.mini_expr.type())
            if n.mini_expr.type().size() == 0 {
                decls = decls.appending(n)
                vars = vars.appending(create_simple_var(fnsym, n, closure_vars))
                vars[vars.length() - 1].stack_offset = 0
                fnsym.func().record_auto_type(reflectdata::type_linksym(n.mini_expr.type()))
                seen[n] = true
            }
        }
    }
    let mutable dcl = ap_decls
    if fnsym.attribute.was_inlined() {
        dcl = pre_inlining_dcls(fnsym)
    } else if debug != nil {
        for n in debug.reg_output_params {
            if not ssa::is_var_wanted_for_debug(n) {
                continue
            }
            if n.class != ir::PPARAMOUT or not n.is_output_param_in_registers() {
                base::fatalf("invalid ir.Name on debugInfo.RegOutputParams list")
            }
            dcl = dcl.appending(n)
        }
    }
    for n in dcl {
        if seen[n] {
            continue
        }
        if not should_emit_dwarf_var(n) {
            continue
        }
        seen[n] = true
        if can_use_complex {
            {
                let (vid, ok) = var_id_map[n]
                if ok {
                    {
                        let dvar = create_complex_var(fnsym, fn, vid, closure_vars)
                        if dvar != nil {
                            decls = decls.appending(n)
                            vars = vars.appending(dvar)
                            continue
                        }
                    }
                }
            }
        }
        if n.class == ir::PPARAM and not ssa::can_ssa(n.mini_expr.type()) {
            decls = decls.appending(n)
            vars = vars.appending(create_simple_var(fnsym, n, closure_vars))
            continue
        }
        decls = decls.appending(n)
        vars = vars.appending(create_conservative_var(fnsym, fn, n, closure_vars))
    }
    sort_decls_and_vars(fn, decls, vars)
    return (decls, vars)
}

// create_conservative_var creates a DWARF variable with a conservative location
// description. This is used for variables that were optimized away or otherwise
// don't have precise location info. The intent is to communicate that "yes,
// there is a variable named X in this function, but no, I don't have enough
// information to reliably report its contents."
// For heap-escaped variables, a location list is created that describes
// dereferencing the pointer at the stack offset.
function create_conservative_var(mutable fnsym: &obj::LSym, fn: &ir::Func, mutable n: &ir::Name, closure_vars: {&ir::Name: int64}) -> &dwarf::Var {
    let typename = dwarf::INFO_PREFIX + types::type_sym_name(n.mini_expr.type())
    let mutable tag = dwarf::DW_TAG_VARIABLE
    let is_return_value = n.class == ir::PPARAMOUT
    if n.class == ir::PPARAM or n.class == ir::PPARAMOUT {
        tag = dwarf::DW_TAG_FORMAL_PARAMETER
    }
    let mutable inl_index = 0
    if base::flag.gen_dwarf_inl > 1 {
        if n.inl_formal() or n.inl_local() {
            inl_index = pos_inl_index(n.mini_expr.mini_node.pos()) + 1
            if n.inl_formal() {
                tag = dwarf::DW_TAG_FORMAL_PARAMETER
            }
        }
    }
    let declpos = base::ctxt.innermost_pos(n.mini_expr.mini_node.pos())
    let mutable dvar = &dwarf::Var {
        name: n.sym().name,
        is_return_value: is_return_value,
        tag: tag,
        with_loclist: true,
        stack_offset: n.frame_offset() as int32,
        type: base::ctxt.lookup(typename),
        decl_file: declpos.rel_filename(),
        decl_line: declpos.rel_line(),
        decl_col: declpos.rel_col(),
        inl_index: inl_index as int32,
        child_index: -1,
        dict_index: n.dict_index,
        closure_offset: closure_offset(n, closure_vars),
    }
    if n.mini_expr.mini_node.esc() == ir::ESC_HEAP and n.heapaddr != nil {
        let mutable debug = assert_as<&ssa::FuncDebug>(fn.debug_info)
        let list = create_heap_deref_location_list(n, debug.entry_id)
        dvar.put_location_list = function(list_sym: dwarf::Sym, start_pc: dwarf::Sym) {
            debug.put_location_list(list, base::ctxt, assert_as<&obj::LSym>(list_sym), assert_as<&obj::LSym>(start_pc))
        }
    }
    fnsym.func().record_auto_type(reflectdata::type_linksym(n.mini_expr.type()))
    return dvar
}

// sort_decls_and_vars sorts the decl and dwarf var lists according to
// parameter declaration order, so as to insure that when a subprogram
// DIE is emitted, its parameter children appear in declaration order.
// Prior to the advent of the register ABI, sorting by frame offset
// would achieve this; with the register we now need to go back to the
// original function signature.
function sort_decls_and_vars(mutable fn: &ir::Func, decls: [&ir::Name], vars: [&dwarf::Var]) {
    let mutable param_order = ({&ir::Name: integer})::new()
    let mutable idx = 1
    for f in fn.type().recv_params_results() {
        {
            let (n, ok) = try_as<&ir::Name>(f.nname)
            if ok {
                param_order[n] = idx
                idx += 1
            }
        }
    }
    sort::stable(VarsAndDecls { decls: decls, vars: vars, param_order: param_order })
}

struct VarsAndDecls {
    decls: [&ir::Name],
    vars: [&dwarf::Var],
    param_order: {&ir::Name: integer},
}

export function (v: VarsAndDecls).len() -> integer {
    return v.decls.length()
}

export function (v: VarsAndDecls).less(i: integer, j: integer) -> boolean {
    let name_lt = function(ni: &ir::Name, nj: &ir::Name) -> boolean {
        let (oi, foundi) = v.param_order[ni]
        let (oj, foundj) = v.param_order[nj]
        if foundi {
            if foundj {
                return oi < oj
            } else {
                return true
            }
        }
        return false
    }
    return name_lt(v.decls[i], v.decls[j])
}

export function (mutable v: VarsAndDecls).swap(i: integer, j: integer) {
    (v.vars[i], v.vars[j]) = (v.vars[j], v.vars[i])
    (v.decls[i], v.decls[j]) = (v.decls[j], v.decls[i])
}

// Given a function that was inlined at some point during the
// compilation, return a sorted list of nodes corresponding to the
// autos/locals in that function prior to inlining. If this is a
// function that is not local to the package being compiled, then the
// names of the variables may have been "versioned" to avoid conflicts
// with local vars; disregard this versioning when sorting.
function pre_inlining_dcls(fnsym: &obj::LSym) -> [&ir::Name] {
    let fn = assert_as<&ir::Func>(base::ctxt.dw_fixups.get_precursor_func(fnsym))
    let mutable rdcl: [&ir::Name] = nil
    for n in fn.inl.dcl {
        if n.sym().name[0] == '.' or not should_emit_dwarf_var_safe(n) {
            continue
        }
        rdcl = rdcl.appending(n)
    }
    return rdcl
}

function create_simple_var(mutable fnsym: &obj::LSym, mutable n: &ir::Name, closure_vars: {&ir::Name: int64}) -> &dwarf::Var {
    let mutable tag: integer = 0
    let mutable offs: int64 = 0
    let local_auto_offset = function() -> int64 {
        offs = n.frame_offset()
        if base::ctxt.arch.arch.fixed_frame_size == 0 {
            offs -= types::ptr_size as int64
        }
        if buildcfg::frame_pointer_enabled {
            offs -= types::ptr_size as int64
        }
        return offs
    }
    when n.class is {
        ir::PAUTO => {
            offs = local_auto_offset()
            tag = dwarf::DW_TAG_VARIABLE
        }
        ir::PPARAM | ir::PPARAMOUT => {
            tag = dwarf::DW_TAG_FORMAL_PARAMETER
            if n.is_output_param_in_registers() {
                offs = local_auto_offset()
            } else {
                offs = n.frame_offset() + base::ctxt.arch.arch.fixed_frame_size
            }
        }
        _ => {
            base::fatalf("createSimpleVar unexpected class %v for node %v", n.class, n)
        }
    }
    let typename = dwarf::INFO_PREFIX + types::type_sym_name(n.mini_expr.type())
    fnsym.func().autot.remove(reflectdata::type_linksym(n.mini_expr.type()))
    let mutable inl_index = 0
    if base::flag.gen_dwarf_inl > 1 {
        if n.inl_formal() or n.inl_local() {
            inl_index = pos_inl_index(n.mini_expr.mini_node.pos()) + 1
            if n.inl_formal() {
                tag = dwarf::DW_TAG_FORMAL_PARAMETER
            }
        }
    }
    let declpos = base::ctxt.innermost_pos(decl_pos(n))
    return &dwarf::Var {
        name: n.sym().name,
        is_return_value: n.class == ir::PPARAMOUT,
        is_inl_formal: n.inl_formal(),
        tag: tag,
        stack_offset: offs as int32,
        type: base::ctxt.lookup(typename),
        decl_file: declpos.rel_filename(),
        decl_line: declpos.rel_line(),
        decl_col: declpos.rel_col(),
        inl_index: inl_index as int32,
        child_index: -1,
        dict_index: n.dict_index,
        closure_offset: closure_offset(n, closure_vars),
    }
}

// create_complex_var builds a single DWARF variable entry and location list.
function create_complex_var(mutable fnsym: &obj::LSym, fn: &ir::Func, var_id: ssa::VarID, closure_vars: {&ir::Name: int64}) -> &dwarf::Var {
    let mutable debug = assert_as<&ssa::FuncDebug>(fn.debug_info)
    let mutable n = debug.vars[var_id]
    let mutable tag: integer = 0
    when n.class is {
        ir::PAUTO => {
            tag = dwarf::DW_TAG_VARIABLE
        }
        ir::PPARAM | ir::PPARAMOUT => {
            tag = dwarf::DW_TAG_FORMAL_PARAMETER
        }
        _ => {
            return nil
        }
    }
    let gotype = reflectdata::type_linksym(n.mini_expr.type())
    fnsym.func().autot.remove(gotype)
    let typename = dwarf::INFO_PREFIX + gotype.name["type:".length()..]
    let mutable inl_index = 0
    if base::flag.gen_dwarf_inl > 1 {
        if n.inl_formal() or n.inl_local() {
            inl_index = pos_inl_index(n.mini_expr.mini_node.pos()) + 1
            if n.inl_formal() {
                tag = dwarf::DW_TAG_FORMAL_PARAMETER
            }
        }
    }
    let declpos = base::ctxt.innermost_pos(n.mini_expr.mini_node.pos())
    let mutable dvar = &dwarf::Var {
        name: n.sym().name,
        is_return_value: n.class == ir::PPARAMOUT,
        is_inl_formal: n.inl_formal(),
        tag: tag,
        with_loclist: true,
        type: base::ctxt.lookup(typename),
        stack_offset: ssagen::stack_offset(debug.slots[debug.var_slots[var_id][0]]),
        decl_file: declpos.rel_filename(),
        decl_line: declpos.rel_line(),
        decl_col: declpos.rel_col(),
        inl_index: inl_index as int32,
        child_index: -1,
        dict_index: n.dict_index,
        closure_offset: closure_offset(n, closure_vars),
    }
    let list = debug.location_lists[var_id]
    if list.length() != 0 {
        dvar.put_location_list = function(list_sym: dwarf::Sym, start_pc: dwarf::Sym) {
            debug.put_location_list(list, base::ctxt, assert_as<&obj::LSym>(list_sym), assert_as<&obj::LSym>(start_pc))
        }
    }
    return dvar
}

// create_heap_deref_location_list creates a location list for a heap-escaped variable
// that describes "dereference pointer at stack offset"
function create_heap_deref_location_list(mutable n: &ir::Name, entry_id: ssa::ID) -> [ssa::LocListEntry] {
    let mutable heap_ptr_offset = n.heapaddr.frame_offset()
    if base::ctxt.arch.arch.fixed_frame_size == 0 {
        heap_ptr_offset -= types::ptr_size as int64
    }
    if buildcfg::frame_pointer_enabled {
        heap_ptr_offset -= types::ptr_size as int64
    }
    let mutable expr: [byte] = nil
    expr = expr.appending(dwarf::DW_OP_FBREG)
    expr = dwarf::append_sleb128(expr, heap_ptr_offset)
    expr = expr.appending(dwarf::DW_OP_DEREF)
    return [ssa::LocListEntry {
        start_block: entry_id,
        start_value: ssa::block_start.id,
        end_block: entry_id,
        end_value: ssa::func_end.id,
        expr: expr,
    }]
}

// record_flags records the specified command-line flags to be placed
// in the DWARF info.
export function record_flags(flags: [string]...) {
    if base::ctxt.pkgpath == "" {
        base::fatalf("missing pkgpath")
    }
    interface BoolFlag {
        function is_bool_flag() -> boolean
    }
    interface CountFlag {
        function is_count_flag() -> boolean
    }
    let mutable cmd = bytes::Buffer {}
    for name in flags {
        let f = flag::lookup(name)
        if f == nil {
            continue
        }
        let getter = assert_as<flag::Getter>(f.value)
        if getter.string() == f.def_value {
            continue
        }
        {
            let (bf, ok) = try_as<BoolFlag>(f.value)
            if ok and bf.is_bool_flag() {
                let (val, ok) = try_as<boolean>(getter.get())
                if ok and val {
                    fmt::fprintf(&cmd, " -%s", f.name)
                    continue
                }
            }
        }
        {
            let (cf, ok) = try_as<CountFlag>(f.value)
            if ok and cf.is_count_flag() {
                let (val, ok) = try_as<integer>(getter.get())
                if ok and val == 1 {
                    fmt::fprintf(&cmd, " -%s", f.name)
                    continue
                }
            }
        }
        fmt::fprintf(&cmd, " -%s=%v", f.name, getter.get())
    }
    if buildcfg::experiment.flags.regabi_args {
        cmd.write(" regabi" as [byte])
    }
    if cmd.len() == 0 {
        return
    }
    let mutable s = base::ctxt.lookup(dwarf::CU_INFO_PREFIX + "producer." + base::ctxt.pkgpath)
    s.type = objabi::SDWARFCUINFO
    s.attribute.set(obj::ATTR_DUPLICATE_OK, true)
    base::ctxt.data = base::ctxt.data.appending(s)
    s.p = cmd.bytes()[1..]
}

// record_package_name records the name of the package being
// compiled, so that the linker can save it in the compile unit's DIE.
export function record_package_name() {
    let mutable s = base::ctxt.lookup(dwarf::CU_INFO_PREFIX + "packagename." + base::ctxt.pkgpath)
    s.type = objabi::SDWARFCUINFO
    s.attribute.set(obj::ATTR_DUPLICATE_OK, true)
    base::ctxt.data = base::ctxt.data.appending(s)
    s.p = types::local_pkg.name as [byte]
}

// should_emit_dwarf_var reports whether n should have a DWARF variable entry.
// This consolidates filtering that was previously spread across IR (AutoTemp),
// SSA (IsVarWantedForDebug), and dwarfgen (symbol name checks).
function should_emit_dwarf_var(n: &ir::Name) -> boolean {
    if ir::is_auto_tmp(n) {
        return false
    }
    return should_emit_dwarf_var_safe(n)
}

// should_emit_dwarf_var_safe is like shouldEmitDwarfVar but omits the ir.IsAutoTmp
// check, making it safe to call during parallel compilation on shared ir.Name
// nodes (e.g., in preInliningDcls). ir.IsAutoTmp reads the mutable flags bitset,
// which can race with other tasks writing different flags during compilation.
// Auto temps have names starting with "." so callers must filter those separately.
function should_emit_dwarf_var_safe(mutable n: &ir::Name) -> boolean {
    if not ssa::is_var_wanted_for_debug(n) {
        return false
    }
    if n.sym().name == "_" {
        return false
    }
    if n.mini_expr.type().is_untyped() {
        return false
    }
    return true
}

function closure_offset(n: &ir::Name, closure_vars: {&ir::Name: int64}) -> int64 {
    return closure_vars[n]
}
