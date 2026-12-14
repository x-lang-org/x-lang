// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssagen/abi.go
module ssagen

import fmt
import internal.buildcfg
import log
import os
import strings
import cmd.compile.internal.abi
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.objw
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.obj.wasm
import internal.abi as rtabi

// SymABIs records information provided by the assembler about symbol
// definition ABIs and reference ABIs.
export struct SymABIs {
    defs: {string: obj::ABI},
    refs: {string: obj::ABISet},
}

export function new_sym_ab_is() -> &SymABIs {
    return &SymABIs { defs: ({string: obj::ABI})::new(), refs: ({string: obj::ABISet})::new() }
}

// SymABIs.canonicalize returns the canonical name used for a linker symbol in
// s's maps. Symbols in this package may be written either as "".X or
// with the package's import path already in the symbol. This rewrites
// both to use the full path, which matches compiler-generated linker
// symbol names.
function (s: &SymABIs).canonicalize(linksym: string) -> string {
    if strings::has_prefix(linksym, "\"\".") {
        panic("non-canonical symbol name: " + linksym)
    }
    return linksym
}

// SymABIs.read_sym_ab_is reads a symabis file that specifies definitions and
// references of text symbols by ABI.
// The symabis format is a set of lines, where each line is a sequence
// of whitespace-separated fields. The first field is a verb and is
// either "def" for defining a symbol ABI or "ref" for referencing a
// symbol using an ABI. For both "def" and "ref", the second field is
// the symbol name and the third field is the ABI name, as one of the
// named cmd/internal/obj.ABI constants.
export function (mutable s: &SymABIs).read_sym_ab_is(file: string) {
    let (data, err) = os::read_file(file)
    if err != nil {
        log::fatalf("-symabis: %v", err)
    }
    for (line_num, line) in strings::split(data as string, "\n") {
        line_num += 1
        line = strings::trim_space(line)
        if line == "" or strings::has_prefix(line, "#") {
            continue
        }
        let parts = strings::fields(line)
        when parts[0] is {
            "def" | "ref" => {
                if parts.length() != 3 {
                    log::fatalf("%s:%d: invalid symabi: syntax is \"%s sym abi\"", file, line_num, parts[0])
                }
                let mutable sym = parts[1]
                let abistr = parts[2]
                let (abi, valid) = obj::parse_abi(abistr)
                if not valid {
                    log::fatalf("%s:%d: invalid symabi: unknown abi \"%s\"", file, line_num, abistr)
                }
                sym = s.canonicalize(sym)
                if parts[0] == "def" {
                    s.defs[sym] = abi
                    base::ctxt.dw_text_count += 1
                } else {
                    s.refs[sym] |= obj::abi_set_of(abi)
                }
            }
            _ => {
                log::fatalf("%s:%d: invalid symabi type \"%s\"", file, line_num, parts[0])
            }
        }
    }
}

// SymABIs.has_def returns whether the given symbol has an assembly definition.
export function (mutable s: &SymABIs).has_def(sym: &types::Sym) -> boolean {
    let mutable sym_name = sym.linkname
    if sym_name == "" {
        sym_name = sym.pkg.prefix + "." + sym.name
    }
    sym_name = s.canonicalize(sym_name)
    let (_, has_def_abi) = s.defs[sym_name]
    return has_def_abi
}

// SymABIs.gen_abi_wrappers applies ABI information to Funcs and generates ABI
// wrapper functions where necessary.
export function (mutable s: &SymABIs).gen_abi_wrappers() {
    let mutable cgo_exports = ({string: [&[string]]})::new()
    for (i, prag) in typecheck::target.cgo_pragmas {
        when prag[0] is {
            "cgo_export_static" | "cgo_export_dynamic" => {
                let sym_name = s.canonicalize(prag[1])
                let pprag = &typecheck::target.cgo_pragmas[i]
                cgo_exports[sym_name] = cgo_exports[sym_name].appending(pprag)
            }
        }
    }
    for fn in typecheck::target.funcs {
        let mutable nam = fn.nname
        if ir::is_blank(nam) {
            continue
        }
        let mutable sym = nam.sym()
        let mutable sym_name = sym.linkname
        if sym_name == "" {
            sym_name = sym.pkg.prefix + "." + sym.name
        }
        sym_name = s.canonicalize(sym_name)
        let (def_abi, has_def_abi) = s.defs[sym_name]
        if has_def_abi {
            if fn.body.length() != 0 {
                base::errorf_at(fn.mini_node.pos(), 0, "%v defined in both Go and assembly", fn)
            }
            fn.abi = def_abi
        }
        if fn.pragma & ir::CGO_UNSAFE_ARGS != 0 {
            fn.abi = obj::ABI0
            if sym.linksym().attribute.is_linkname() {
                sym.linksym_abi(fn.abi).attribute.set(obj::ATTR_LINKNAME, true)
            }
            if sym.linksym().attribute.is_linkname_std() {
                sym.linksym_abi(fn.abi).attribute.set(obj::ATTR_LINKNAME_STD, true)
            }
        }
        let cgo_export = cgo_exports[sym_name]
        for pprag in cgo_export {
            if (*pprag).length() == 2 {
                *pprag = (*pprag).appending((*pprag)[1])
            }
            *pprag = (*pprag).appending(fn.abi.string())
        }
        {
            let (abis, ok) = s.refs[sym_name]
            if ok {
                fn.abi_refs |= abis
            }
        }
        fn.abi_refs.set(obj::ABI_INTERNAL, true)
        let has_body = fn.body.length() != 0
        if sym.linkname != "" and (has_body or has_def_abi) and cgo_export.length() == 0 {
            fn.abi_refs |= obj::ABI_SET_CALLABLE
        }
        if cgo_export.length() > 0 and fn.abi_refs & ~obj::abi_set_of(fn.abi) != 0 {
            base::fatalf("cgo exported function %v cannot have ABI wrappers", fn)
        }
        if not buildcfg::experiment.flags.regabi_wrappers {
            continue
        }
        for_each_wrapper_abi(fn, make_abi_wrapper)
    }
}

function for_each_wrapper_abi(fn: &ir::Func, cb: (&ir::Func, obj::ABI) -> unit) {
    let mutable need = fn.abi_refs & ~obj::abi_set_of(fn.abi)
    if need == 0 {
        return
    }
    {
        let mutable wrapper_abi = 0 as obj::ABI
        while wrapper_abi < obj::ABI_COUNT {
            if not need.get(wrapper_abi) {
                wrapper_abi += 1
                continue
            }
            cb(fn, wrapper_abi)
            wrapper_abi += 1
        }
    }
}

// make_abi_wrapper creates a new function that will be called with
// wrapperABI and calls "f" using f.ABI.
function make_abi_wrapper(mutable f: &ir::Func, wrapper_abi: obj::ABI) {
    if base::debug.abi_wrap != 0 {
        fmt::fprintf(os::stderr, "=-= %v to %v wrapper for %v\n", wrapper_abi, f.abi, f)
    }
    let savepos = base::pos
    let savedcurfn = ir::cur_func
    let pos = base::autogenerated_pos
    base::pos = pos
    let mutable ft = f.nname.mini_expr.type()
    if ft.num_recvs() != 0 {
        base::errorf_at(f.mini_node.pos(), 0, "makeABIWrapper support for wrapping methods not implemented")
        return
    }
    let mutable fn = ir::new_func(pos, pos, f.sym(), types::new_signature(nil, typecheck::new_func_params(ft.params()), typecheck::new_func_params(ft.results())))
    fn.abi = wrapper_abi
    typecheck::decl_func(fn)
    fn.set_abi_wrapper(true)
    fn.set_dupok(true)
    fn.linksym_abi(fn.abi).attribute.set(obj::ATTR_LINKNAME, f.linksym().attribute.is_linkname())
    fn.linksym_abi(fn.abi).attribute.set(obj::ATTR_LINKNAME_STD, f.linksym().attribute.is_linkname_std())
    fn.pragma |= ir::NOSPLIT
    let mutable tailcall = fn.type().num_results() == 0 and fn.type().num_params() == 0 and fn.type().num_recvs() == 0
    if (base::ctxt.arch.arch.name == "ppc64le" or base::ctxt.arch.arch.name == "ppc64") and base::ctxt.flag_dynlink {
        tailcall = false
    }
    if base::ctxt.arch.arch.name == "amd64" and wrapper_abi == obj::ABI_INTERNAL {
        tailcall = false
    }
    let mutable tail: ir::Node = nil
    let mutable call = ir::new_call_expr(base::pos, ir::OCALL, f.nname, nil)
    call.args = ir::param_names(fn.type())
    call.is_ddd = fn.type().is_variadic()
    tail = call
    if tailcall {
        tail = ir::new_tail_call_stmt(base::pos, call)
    } else if fn.type().num_results() > 0 {
        let mutable n = ir::new_return_stmt(base::pos, nil)
        n.results = [call]
        tail = n
    }
    fn.body.append(tail)
    typecheck::finish_func_body()
    ir::cur_func = fn
    typecheck::stmts(fn.body)
    base::pos = savepos
    ir::cur_func = savedcurfn
}

// create_wasm_import_wrapper creates a wrapper for imported WASM functions to
// adapt them to the Go calling convention. The body for this function is
// generated in cmd/internal/obj/wasm/wasmobj.go
export function create_wasm_import_wrapper(mutable fn: &ir::Func) -> boolean {
    if fn.wasm_import == nil {
        return false
    }
    if buildcfg::goarch != "wasm" {
        base::fatalf_at(fn.mini_node.pos(), "CreateWasmImportWrapper call not supported on %s: func was %v", buildcfg::goarch, fn)
    }
    ir::init_l_sym(fn, true)
    setup_wasm_import(fn)
    let mutable pp = objw::new_progs(fn, 0)
    defer pp.free()
    pp.text.to.type = obj::TYPE_TEXTSIZE
    pp.text.to.val = types::round_up(fn.type().arg_width(), types::reg_size as int64) as int32
    pp.text.to.offset = 0
    pp.flush()
    return true
}

export function gen_wasm_export_wrapper(mutable wrapped: &ir::Func) {
    if wrapped.wasm_export == nil {
        return
    }
    if buildcfg::goarch != "wasm" {
        base::fatalf_at(wrapped.mini_node.pos(), "GenWasmExportWrapper call not supported on %s: func was %v", buildcfg::goarch, wrapped)
    }
    let pos = base::autogenerated_pos
    let sym = &types::Sym { name: wrapped.wasm_export.name, linkname: wrapped.wasm_export.name }
    let mutable ft = wrapped.nname.mini_expr.type()
    let mutable fn = ir::new_func(pos, pos, sym, types::new_signature(nil, typecheck::new_func_params(ft.params()), typecheck::new_func_params(ft.results())))
    fn.abi = obj::ABI0
    if ft.arg_width() > rtabi::STACK_SMALL {
        base::errorf_at(wrapped.mini_node.pos(), 0, "wasmexport function argument too large")
    }
    fn.pragma |= ir::NOSPLIT
    ir::init_l_sym(fn, true)
    setup_wasm_export(fn, wrapped)
    let mutable pp = objw::new_progs(fn, 0)
    defer pp.free()
    pp.text.to.type = obj::TYPE_TEXTSIZE
    pp.text.to.val = 0 as int32
    pp.text.to.offset = types::round_up(ft.arg_width(), types::reg_size as int64)
    let mutable p = pp.prog(obj::AFUNCDATA)
    p.from.set_const(rtabi::FUNCDATA_LOCALS_POINTER_MAPS)
    p.to.type = obj::TYPE_MEM
    p.to.name = obj::NAME_EXTERN
    p.to.sym = base::ctxt.lookup("no_pointers_stackmap")
    pp.flush()
}

function params_to_wasm_fields(mutable f: &ir::Func, pragma: string, result: &abi::ABIParamResultInfo, abi_params: [abi::ABIParamAssignment]) -> [obj::WasmField] {
    let mutable wfs = ([obj::WasmField])::with_capacity(abi_params.length())
    for p in abi_params {
        let mutable t = p.type
        let mutable wt: obj::WasmFieldType = 0
        if t.is_simd() {
            wt = obj::WASM_V128
        } else {
            when t.kind() is {
                types::TINT32 | types::TUINT32 => {
                    wt = obj::WASM_I32
                }
                types::TINT64 | types::TUINT64 => {
                    wt = obj::WASM_I64
                }
                types::TFLOAT32 => {
                    wt = obj::WASM_F32
                }
                types::TFLOAT64 => {
                    wt = obj::WASM_F64
                }
                types::TUNSAFEPTR | types::TUINTPTR => {
                    wt = obj::WASM_PTR
                }
                types::TBOOL => {
                    wt = obj::WASM_BOOL
                }
                types::TSTRING => {
                    wt = obj::WASM_PTR
                    wfs = wfs.appending(obj::WasmField { type: wt, offset: p.frame_offset(result) })
                    wfs = wfs.appending(obj::WasmField { type: wt, offset: p.frame_offset(result) + (types::ptr_size as int64) })
                    continue
                }
                types::TPTR => {
                    if wasm_elem_type_allowed(t.elem()) {
                        wt = obj::WASM_PTR
                        break
                    }
                    {
                        base::errorf_at(f.mini_node.pos(), 0, "%s: unsupported parameter type %s", pragma, t.string())
                    }
                }
                _ => {
                    base::errorf_at(f.mini_node.pos(), 0, "%s: unsupported parameter type %s", pragma, t.string())
                }
            }
        }
        wfs = wfs.appending(obj::WasmField { type: wt, offset: p.frame_offset(result) })
    }
    return wfs
}

function results_to_wasm_fields(mutable f: &ir::Func, pragma: string, result: &abi::ABIParamResultInfo, abi_params: [abi::ABIParamAssignment]) -> [obj::WasmField] {
    if abi_params.length() > 1 {
        base::errorf_at(f.mini_node.pos(), 0, "%s: too many return values", pragma)
        return nil
    }
    let mutable wfs = ([obj::WasmField])::with_length(abi_params.length())
    for (i, p) in abi_params {
        let mutable t = p.type
        if t.is_simd() {
            wfs[i].type = obj::WASM_V128
        } else {
            when t.kind() is {
                types::TINT32 | types::TUINT32 => {
                    wfs[i].type = obj::WASM_I32
                }
                types::TINT64 | types::TUINT64 => {
                    wfs[i].type = obj::WASM_I64
                }
                types::TFLOAT32 => {
                    wfs[i].type = obj::WASM_F32
                }
                types::TFLOAT64 => {
                    wfs[i].type = obj::WASM_F64
                }
                types::TUNSAFEPTR | types::TUINTPTR => {
                    wfs[i].type = obj::WASM_PTR
                }
                types::TBOOL => {
                    wfs[i].type = obj::WASM_BOOL
                }
                types::TPTR => {
                    if wasm_elem_type_allowed(t.elem()) {
                        wfs[i].type = obj::WASM_PTR
                        break
                    }
                    {
                        base::errorf_at(f.mini_node.pos(), 0, "%s: unsupported result type %s", pragma, t.string())
                    }
                }
                _ => {
                    base::errorf_at(f.mini_node.pos(), 0, "%s: unsupported result type %s", pragma, t.string())
                }
            }
        }
        wfs[i].offset = p.frame_offset(result)
    }
    return wfs
}

// wasm_elem_type_allowed reports whether t is allowed to be passed in memory
// (as a pointer's element type, a field of it, etc.) between the Go wasm
// module and the host.
function wasm_elem_type_allowed(mutable t: &types::Type) -> boolean {
    when t.kind() is {
        types::TINT8 | types::TUINT8 | types::TINT16 | types::TUINT16 | types::TINT32 | types::TUINT32 | types::TINT64 | types::TUINT64 | types::TFLOAT32 | types::TFLOAT64 | types::TBOOL => {
            return true
        }
        types::TARRAY => {
            return wasm_elem_type_allowed(t.elem())
        }
        types::TSTRUCT => {
            if t.fields().length() == 0 {
                return true
            }
            let mutable seen_host_layout = false
            for f in t.fields() {
                let sym = f.type.sym()
                if sym != nil and sym.name == "HostLayout" and sym.pkg.path == "structs" {
                    seen_host_layout = true
                    continue
                }
                if not wasm_elem_type_allowed(f.type) {
                    return false
                }
            }
            return seen_host_layout
        }
    }
    return false
}

// setup_wasm_import calculates the params and results in terms of WebAssembly values for the given function,
// and sets up the wasmimport metadata.
function setup_wasm_import(mutable f: &ir::Func) {
    let mutable wi = obj::WasmImport { module: f.wasm_import.module, name: f.wasm_import.name }
    if wi.module == wasm::GOJS_MODULE {
        wi.wasm_func_type.params = [obj::WasmField { type: obj::WASM_I32 }]
    } else {
        let mutable abi_config = abi_for_bodyless_func_stack_map(f)
        let mutable abi_info = abi_config.abi_analyze_func_type(f.type())
        wi.wasm_func_type.params = params_to_wasm_fields(f, "go:wasmimport", abi_info, abi_info.in_params())
        wi.wasm_func_type.results = results_to_wasm_fields(f, "go:wasmimport", abi_info, abi_info.out_params())
    }
    f.l_sym.func().wasm_import = &wi
}

// setup_wasm_export calculates the params and results in terms of WebAssembly values for the given function,
// and sets up the wasmexport metadata.
function setup_wasm_export(mutable f: &ir::Func, mutable wrapped: &ir::Func) {
    let mutable we = obj::WasmExport { wrapped_sym: wrapped.l_sym }
    let mutable abi_config = abi_for_bodyless_func_stack_map(wrapped)
    let mutable abi_info = abi_config.abi_analyze_func_type(wrapped.type())
    we.wasm_func_type.params = params_to_wasm_fields(wrapped, "go:wasmexport", abi_info, abi_info.in_params())
    we.wasm_func_type.results = results_to_wasm_fields(wrapped, "go:wasmexport", abi_info, abi_info.out_params())
    f.l_sym.func().wasm_export = &we
}
