// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/link/internal/ld/deadcode.x
module ld

import cmd.internal.goobj
import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.loader
import cmd.link.internal.sym
import fmt
import internal.abi
import internal.buildcfg
import strings
import unicode

struct DeadcodePass {
    ctxt: &Link,
    ldr: &loader::Loader,
    wq: Heap,
    iface_method: {Methodsig: boolean},
    generic_iface_method: {string: boolean},
    markable_methods: [Methodref],
    reflect_seen: boolean,
    dynlink: boolean,
    methodsigstmp: [Methodsig],
    pkginits: [loader::Sym],
    mapinitnoop: loader::Sym,
}

function (mutable d: &DeadcodePass).init() {
    d.ldr.init_reachable()
    d.iface_method = ({Methodsig: boolean})::new()
    d.generic_iface_method = ({string: boolean})::new()
    if buildcfg::experiment.flags.field_track {
        d.ldr.reachparent = ([loader::Sym])::with_length(d.ldr.n_sym())
    }
    d.dynlink = d.ctxt.dynlinking_go()
    if d.ctxt.target.build_mode == BUILD_MODE_SHARED {
        let n = d.ldr.n_def()
        {
            let mutable i = 1
            while i < n {
                let s = i as loader::Sym
                if d.ldr.sym_type(s).is_text() and d.ldr.sym_size(s) == 0 {
                    i += 1
                    continue
                }
                d.mark(s, 0)
                i += 1
            }
        }
        d.mark(d.ctxt.arch_syms.main_inittasks, 0)
        return
    }
    let mutable names: [string] = nil
    if d.ctxt.target.link_shared and (d.ctxt.target.build_mode == BUILD_MODE_EXE or d.ctxt.target.build_mode == BUILD_MODE_PIE) {
        names = names.appending_all(["main.main", "main..inittask"])
    } else {
        if d.ctxt.target.link_mode == LINK_EXTERNAL and (d.ctxt.target.build_mode == BUILD_MODE_EXE or d.ctxt.target.build_mode == BUILD_MODE_PIE) {
            if d.ctxt.target.head_type == objabi::HWINDOWS and d.ctxt.target.arch.family == sys::I386 {
                *flag_entry_symbol = "_main"
            } else {
                *flag_entry_symbol = "main"
            }
        }
        names = names.appending(*flag_entry_symbol)
    }
    names = names.appending("runtime.unreachableMethod")
    if d.ctxt.target.build_mode == BUILD_MODE_PLUGIN {
        names = names.appending_all([objabi::path_to_prefix(*flag_plugin_path) + "..inittask", objabi::path_to_prefix(*flag_plugin_path) + ".main", "go:plugin.tabs"])
        let exports_idx = d.ldr.lookup("go:plugin.exports", 0)
        if exports_idx != 0 {
            let mutable relocs = d.ldr.relocs(exports_idx)
            {
                let mutable i = 0
                while i < relocs.count() {
                    d.mark(relocs.at(i).sym(), 0)
                    i += 1
                }
            }
        }
    }
    if d.ctxt.debugvlog > 1 {
        d.ctxt.logf("deadcode start names: %v\n", names)
    }
    for name in names {
        d.mark(d.ldr.lookup(name, 0), 0)
        if abi_internal_ver != 0 {
            d.mark(d.ldr.lookup(name, abi_internal_ver), 0)
        }
    }
    for s in d.ctxt.dynexp {
        if d.ctxt.debugvlog > 1 {
            d.ctxt.logf("deadcode start dynexp: %s<%d>\n", d.ldr.sym_name(s), d.ldr.sym_version(s))
        }
        d.mark(s, 0)
    }
    for s in d.ldr.wasm_exports {
        if d.ctxt.debugvlog > 1 {
            d.ctxt.logf("deadcode start wasmexport: %s<%d>\n", d.ldr.sym_name(s), d.ldr.sym_version(s))
        }
        d.mark(s, 0)
    }
    d.mapinitnoop = d.ldr.lookup("runtime.mapinitnoop", abi_internal_ver)
    if d.mapinitnoop == 0 {
        panic("could not look up runtime.mapinitnoop")
    }
    if d.ctxt.arch_syms.main_inittasks != 0 {
        d.mark(d.ctxt.arch_syms.main_inittasks, 0)
    }
}

function (mutable d: &DeadcodePass).flood() {
    let mutable methods: [Methodref] = nil
    while not d.wq.empty() {
        let sym_idx = d.wq.pop()
        d.reflect_seen = d.reflect_seen or d.ldr.is_reflect_method(sym_idx)
        let isgotype = d.ldr.is_go_type(sym_idx)
        let mutable relocs = d.ldr.relocs(sym_idx)
        let mutable used_in_iface: boolean = false
        if isgotype {
            if d.dynlink {
                d.ldr.set_attr_used_in_iface(sym_idx, true)
            }
            used_in_iface = d.ldr.attr_used_in_iface(sym_idx)
        }
        methods = methods[..<0]
        {
            let mutable i = 0
            while i < relocs.count() {
                let mutable r = relocs.at(i)
                if r.weak() {
                    let mutable convert_weak_to_strong = false
                    if d.ctxt.target.link_shared and d.ldr.is_itab(sym_idx) {
                        convert_weak_to_strong = true
                    }
                    if d.ctxt.target.can_use_plugins_field and r.type().is_direct_call() {
                        convert_weak_to_strong = true
                    }
                    if not convert_weak_to_strong {
                        i += 1
                        continue
                    }
                }
                let t = r.type()
                when t is {
                    objabi::R_METHODOFF => {
                        if i + 2 >= relocs.count() {
                            panic("expect three consecutive R_METHODOFF relocs")
                        }
                        if used_in_iface {
                            methods = methods.appending(Methodref { src: sym_idx, r: i })
                            let rs = r.sym()
                            if not d.ldr.attr_used_in_iface(rs) {
                                d.ldr.set_attr_used_in_iface(rs, true)
                                if d.ldr.attr_reachable(rs) {
                                    d.ldr.set_attr_reachable(rs, false)
                                    d.mark(rs, sym_idx)
                                }
                            }
                        }
                        i += 2
                        i += 1
                        continue
                    }
                    objabi::R_USETYPE => {
                        i += 1
                        continue
                    }
                    objabi::R_USEIFACE => {
                        let mutable rs = r.sym()
                        if d.ldr.is_itab(rs) {
                            rs = decode_itab_type(d.ldr, d.ctxt.target.arch, rs)
                        }
                        if not d.ldr.is_go_type(rs) and not d.ctxt.target.link_shared {
                            panic(fmt::sprintf("R_USEIFACE in %s references %s which is not a type or itab", d.ldr.sym_name(sym_idx), d.ldr.sym_name(rs)))
                        }
                        if not d.ldr.attr_used_in_iface(rs) {
                            d.ldr.set_attr_used_in_iface(rs, true)
                            if d.ldr.attr_reachable(rs) {
                                d.ldr.set_attr_reachable(rs, false)
                                d.mark(rs, sym_idx)
                            }
                        }
                        i += 1
                        continue
                    }
                    objabi::R_USEIFACEMETHOD => {
                        let rs = r.sym()
                        if d.ctxt.target.link_shared and (d.ldr.sym_type(rs) == sym::SDYNIMPORT or d.ldr.sym_type(rs) == sym::SXXX) {
                            i += 1
                            continue
                        }
                        let m = d.decode_iface_method(d.ldr, d.ctxt.target.arch, rs, r.reloc.add())
                        if d.ctxt.debugvlog > 1 {
                            d.ctxt.logf("reached iface method: %v\n", m)
                        }
                        d.iface_method[m] = true
                        i += 1
                        continue
                    }
                    objabi::R_USENAMEDMETHOD => {
                        let name = d.decode_generic_iface_method(d.ldr, r.sym())
                        if d.ctxt.debugvlog > 1 {
                            d.ctxt.logf("reached generic iface method: %s\n", name)
                        }
                        d.generic_iface_method[name] = true
                        i += 1
                        continue
                    }
                    objabi::R_INITORDER => {
                        i += 1
                        continue
                    }
                }
                let rs = r.sym()
                if isgotype and used_in_iface and d.ldr.is_go_type(rs) and not d.ldr.attr_used_in_iface(rs) {
                    d.ldr.set_attr_used_in_iface(rs, true)
                    d.ldr.set_attr_reachable(rs, false)
                }
                d.mark(rs, sym_idx)
                i += 1
            }
        }
        let naux = d.ldr.n_aux(sym_idx)
        {
            let mutable i = 0
            while i < naux {
                let mutable a = d.ldr.aux(sym_idx, i)
                if a.aux.type() == goobj::AUX_GOTYPE {
                    i += 1
                    continue
                }
                d.mark(a.sym(), sym_idx)
                i += 1
            }
        }
        if naux != 0 and d.ldr.is_pkg_init(sym_idx) {
            d.pkginits = d.pkginits.appending(sym_idx)
        }
        if d.ldr.is_external(sym_idx) {
            d.mark(d.ldr.outer_sym(sym_idx), sym_idx)
            d.mark(d.ldr.sub_sym(sym_idx), sym_idx)
        }
        if methods.length() != 0 {
            if not isgotype {
                panic("method found on non-type symbol")
            }
            let (methodsigs, exported) = d.decodetype_methods(d.ldr, d.ctxt.target.arch, sym_idx, &relocs)
            if methods.length() != methodsigs.length() {
                panic(fmt::sprintf("%q has %d method relocations for %d methods", d.ldr.sym_name(sym_idx), methods.length(), methodsigs.length()))
            }
            for (i, m) in methodsigs {
                methods[i].m = m
                methods[i].exported = exported[i]
                if d.ctxt.debugvlog > 1 {
                    d.ctxt.logf("markable method: %v of sym %v %s\n", m, sym_idx, d.ldr.sym_name(sym_idx))
                }
            }
            d.markable_methods = d.markable_methods.extend(methods)
        }
    }
}

// DeadcodePass.mapinitcleanup walks all pkg init functions and looks for weak relocations
// to mapinit symbols that are no longer reachable. It rewrites
// the relocs to target a new no-op routine in the runtime.
function (mutable d: &DeadcodePass).mapinitcleanup() {
    for idx in d.pkginits {
        let mutable relocs = d.ldr.relocs(idx)
        let mutable su: &loader::SymbolBuilder = nil
        {
            let mutable i = 0
            while i < relocs.count() {
                let r = relocs.at(i)
                let rs = r.sym()
                if r.weak() and r.type().is_direct_call() and not d.ldr.attr_reachable(rs) {
                    let rsn = d.ldr.sym_name(rs)
                    if not strings::contains(rsn, "map.init") {
                        panic(fmt::sprintf("internal error: expected map.init sym for weak call reloc, got %s -> %s", d.ldr.sym_name(idx), rsn))
                    }
                    d.ldr.set_attr_reachable(d.mapinitnoop, true)
                    if d.ctxt.debugvlog > 1 {
                        d.ctxt.logf("deadcode: %s rewrite %s ref to %s\n", d.ldr.sym_name(idx), rsn, d.ldr.sym_name(d.mapinitnoop))
                    }
                    if su == nil {
                        su = d.ldr.make_symbol_updater(idx)
                    }
                    su.set_reloc_sym(i, d.mapinitnoop)
                }
                i += 1
            }
        }
    }
}

function (mutable d: &DeadcodePass).mark(sym_idx: loader::Sym, parent: loader::Sym) {
    if sym_idx != 0 and not d.ldr.attr_reachable(sym_idx) {
        d.wq.push(sym_idx)
        d.ldr.set_attr_reachable(sym_idx, true)
        if buildcfg::experiment.flags.field_track and d.ldr.reachparent[sym_idx] == 0 {
            d.ldr.reachparent[sym_idx] = parent
        }
        if *flag_dump_dep {
            let mutable to = d.ldr.sym_name(sym_idx)
            if to != "" {
                to = d.dump_dep_add_flags(to, sym_idx)
                let mutable from = "_"
                if parent != 0 {
                    from = d.ldr.sym_name(parent)
                    from = d.dump_dep_add_flags(from, parent)
                }
                fmt::printf("%s -> %s\n", from, to)
            }
        }
    }
}

function (mutable d: &DeadcodePass).dump_dep_add_flags(name: string, sym_idx: loader::Sym) -> string {
    let mutable flags = strings::Builder {}
    if d.ldr.attr_used_in_iface(sym_idx) {
        flags.write_string("<UsedInIface>")
    }
    if d.ldr.is_reflect_method(sym_idx) {
        flags.write_string("<ReflectMethod>")
    }
    if flags.len() > 0 {
        return name + " " + flags.string()
    }
    return name
}

function (mutable d: &DeadcodePass).mark_method(m: Methodref) {
    let mutable relocs = d.ldr.relocs(m.src)
    d.mark(relocs.at(m.r).sym(), m.src)
    d.mark(relocs.at(m.r + 1).sym(), m.src)
    d.mark(relocs.at(m.r + 2).sym(), m.src)
}

// deadcode marks all reachable symbols.
// The basis of the dead code elimination is a flood fill of symbols,
// following their relocations, beginning at *flagEntrySymbol.
// This flood fill is wrapped in logic for pruning unused methods.
// All methods are mentioned by relocations on their receiver's *rtype.
// These relocations are specially defined as R_METHODOFF by the compiler
// so we can detect and manipulated them here.
// There are three ways a method of a reachable type can be invoked:
// 1. direct call
// 2. through a reachable interface type
// 3. reflect.Value.Method (or MethodByName), or reflect.Type.Method
// (or MethodByName)
// The first case is handled by the flood fill, a directly called method
// is marked as reachable.
// The second case is handled by decomposing all reachable interface
// types into method signatures. Each encountered method is compared
// against the interface method signatures, if it matches it is marked
// as reachable. This is extremely conservative, but easy and correct.
// The third case is handled by looking for functions that compiler flagged
// as REFLECTMETHOD. REFLECTMETHOD on a function F means that F does a method
// lookup with reflection, but the compiler was not able to statically determine
// the method name.
// All functions that call reflect.Value.Method or reflect.Type.Method are REFLECTMETHODs.
// Functions that call reflect.Value.MethodByName or reflect.Type.MethodByName with
// a non-constant argument are REFLECTMETHODs, too. If we find a REFLECTMETHOD,
// we give up on static analysis, and mark all exported methods of all reachable
// types as reachable.
// If the argument to MethodByName is a compile-time constant, the compiler
// emits a relocation with the method name. Matching methods are kept in all
// reachable types.
// Any unreached text symbols are removed from ctxt.Textp.
function deadcode(mutable ctxt: &Link) {
    let ldr = ctxt.loader
    let mutable d = DeadcodePass { ctxt: ctxt, ldr: ldr }
    d.init()
    d.flood()
    if ctxt.dynlinking_go() {
        d.reflect_seen = true
    }
    loop {
        let mutable rem = d.markable_methods[..<0]
        for m in d.markable_methods {
            if (d.reflect_seen and (m.is_exported() or d.dynlink)) or d.iface_method[m.m] or d.generic_iface_method[m.m.name] {
                d.mark_method(m)
            } else {
                rem = rem.appending(m)
            }
        }
        d.markable_methods = rem
        if d.wq.empty() {
            break
        }
        d.flood()
    }
    if *flag_prune_weak_map {
        d.mapinitcleanup()
    }
}

// Methodsig is a typed method signature (name + type).
struct Methodsig {
    name: string,
    typ: loader::Sym,
}

// Methodref holds the relocations from a receiver type symbol to its
// method. There are three relocations, one for each of the fields in
// the reflect.method struct: mtyp, ifn, and tfn.
struct Methodref {
    m: Methodsig,
    src: loader::Sym,
    r: integer,
    exported: boolean,
}

function (m: Methodref).is_exported() -> boolean {
    if m.exported {
        return true
    }
    for r in m.m.name {
        return unicode::is_upper(r)
    }
    panic("methodref has no signature")
}

// DeadcodePass.decode_method_sig decodes an array of method signature information.
// Each element of the array is size bytes. The first 4 bytes is a
// nameOff for the method name, and the next 4 bytes is a typeOff for
// the function type.
// Conveniently this is the layout of both runtime.method and runtime.imethod.
function (mutable d: &DeadcodePass).decode_method_sig(ldr: &loader::Loader, arch: &sys::Arch, sym_idx: loader::Sym, relocs: &loader::Relocs, mutable off: integer, size: integer, count: integer) -> ([Methodsig], [boolean]) {
    if d.methodsigstmp.capacity() < count {
        d.methodsigstmp = d.methodsigstmp[..<0].extend(([Methodsig])::with_length(count))
    }
    let mutable methods = d.methodsigstmp[..<count]
    let mutable exported = ([boolean])::with_length(count)
    {
        let mutable i = 0
        while i < count {
            methods[i].name = decodetype_name(ldr, sym_idx, relocs, off)
            methods[i].typ = decode_reloc_sym(ldr, sym_idx, relocs, (off + 4) as int32)
            exported[i] = decodetype_name_exported(ldr, sym_idx, relocs, off)
            off += size
            i += 1
        }
    }
    return (methods, exported)
}

// Decode the method of interface type symbol symIdx at offset off.
function (d: &DeadcodePass).decode_iface_method(mutable ldr: &loader::Loader, arch: &sys::Arch, sym_idx: loader::Sym, off: int64) -> Methodsig {
    let p = ldr.data(sym_idx)
    if p == nil {
        panic(fmt::sprintf("missing symbol %q", ldr.sym_name(sym_idx)))
    }
    if decodetype_kind(arch, p) != abi::INTERFACE {
        panic(fmt::sprintf("symbol %q is not an interface", ldr.sym_name(sym_idx)))
    }
    let mutable relocs = ldr.relocs(sym_idx)
    let mutable m = Methodsig {}
    m.name = decodetype_name(ldr, sym_idx, &relocs, off as integer)
    m.typ = decode_reloc_sym(ldr, sym_idx, &relocs, (off + 4) as int32)
    return m
}

// Decode the method name stored in symbol symIdx. The symbol should contain just the bytes of a method name.
function (d: &DeadcodePass).decode_generic_iface_method(mutable ldr: &loader::Loader, sym_idx: loader::Sym) -> string {
    return ldr.data_string(sym_idx)
}

function (mutable d: &DeadcodePass).decodetype_methods(mutable ldr: &loader::Loader, arch: &sys::Arch, sym_idx: loader::Sym, relocs: &loader::Relocs) -> ([Methodsig], [boolean]) {
    let p = ldr.data(sym_idx)
    if not decodetype_has_uncommon(arch, p) {
        panic(fmt::sprintf("no methods on %q", ldr.sym_name(sym_idx)))
    }
    let mutable off = abi::r_type_size(decodetype_kind(arch, p), arch.ptr_size)
    let mcount = decode_inuxi(arch, p[off + 4..], 2) as integer
    let moff = decode_inuxi(arch, p[off + 4 + 2 + 2..], 4) as integer
    off += moff
    const SIZEOF_METHOD = 4 * 4
    return d.decode_method_sig(ldr, arch, sym_idx, relocs, off, SIZEOF_METHOD, mcount)
}
