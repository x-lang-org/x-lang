// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/link/internal/ld/pcln.x
module ld

import cmd.internal.goobj
import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.loader
import cmd.link.internal.sym
import cmp
import fmt
import internal.abi
import internal.buildcfg
import path.filepath
import slices
import strings

const FUNC_SIZE = 11 * 4

// Pclntab holds the state needed for pclntab generation.
struct Pclntab {
    first_func: loader::Sym,
    last_func: loader::Sym,
    size: int64,
    carrier: loader::Sym,
    pclntab: loader::Sym,
    pcheader: loader::Sym,
    funcnametab: loader::Sym,
    findfunctab: loader::Sym,
    cutab: loader::Sym,
    filetab: loader::Sym,
    pctab: loader::Sym,
    funcdata: loader::Sym,
    nfunc: int32,
    nfiles: uint32,
}

// Pclntab.add_generated_sym adds a generator symbol to pclntab, returning the new Sym.
// It is the caller's responsibility to save the symbol in state.
function (mutable state: &Pclntab).add_generated_sym(mutable ctxt: &Link, name: string, mutable size: int64, align: int32, f: GeneratorFunc) -> loader::Sym {
    size = rnd(size, ctxt.target.arch.ptr_size as int64)
    state.size += size
    let s = ctxt.create_generator_symbol(name, 0, sym::SPCLNTAB, size, f)
    let mutable ldr = ctxt.loader
    ldr.set_sym_align(s, align)
    ldr.set_attr_reachable(s, true)
    ldr.set_carrier_sym(s, state.carrier)
    ldr.set_attr_not_in_symbol_table(s, true)
    if align > ldr.sym_align(state.carrier) {
        ldr.set_sym_align(state.carrier, align)
    }
    return s
}

// make_pclntab makes a pclntab object, and assembles all the compilation units
// we'll need to write pclntab. Returns the pclntab structure, a slice of the
// CompilationUnits we need, and a slice of the function symbols we need to
// generate pclntab.
function make_pclntab(ctxt: &Link, container: loader::Bitmap) -> (&Pclntab, [&sym::CompilationUnit], [loader::Sym]) {
    let mutable ldr = ctxt.loader
    let mutable state = &Pclntab {}
    let mutable seen_c_us = ({&sym::CompilationUnit: struct {}})::new()
    let mutable comp_units = ([&sym::CompilationUnit])::with_length(0)
    let mutable funcs = ([loader::Sym])::with_length(0)
    for s in ctxt.textp {
        if not emit_pcln(ctxt, s, container) {
            continue
        }
        funcs = funcs.appending(s)
        state.nfunc += 1
        if state.first_func == 0 {
            state.first_func = s
        }
        state.last_func = s
        let mutable cu = ldr.sym_unit(s)
        {
            let (_, ok) = seen_c_us[cu]
            if cu != nil and not ok {
                seen_c_us[cu] = struct {}
                cu.pcln_index = comp_units.length()
                comp_units = comp_units.appending(cu)
            }
        }
    }
    return (state, comp_units, funcs)
}

function emit_pcln(mutable ctxt: &Link, s: loader::Sym, container: loader::Bitmap) -> boolean {
    if ctxt.target.is_riscv64() {
        let sym_name = ctxt.loader.sym_name(s)
        if sym_name == "" or strings::has_prefix(sym_name, ".L") {
            return false
        }
    }
    return not container.has(s)
}

function compute_defer_return(ctxt: &Link, defer_return_sym: loader::Sym, s: loader::Sym) -> uint32 {
    let mutable ldr = ctxt.loader
    let mutable target = ctxt.target
    let mutable deferreturn = 0 as uint32
    let mutable last_wasm_addr = 0 as uint32
    let mutable relocs = ldr.relocs(s)
    {
        let mutable ri = 0
        while ri < relocs.count() {
            let mutable r = relocs.at(ri)
            if target.is_wasm() and r.type() == objabi::R_ADDR {
                last_wasm_addr = r.reloc.add() as uint32
            }
            if r.type().is_direct_call() and (r.sym() == defer_return_sym or ldr.is_defer_return_tramp(r.sym())) {
                if target.is_wasm() {
                    deferreturn = last_wasm_addr - 1
                } else {
                    deferreturn = r.reloc.off() as uint32
                    when target.arch.family is {
                        sys::I386 => {
                            deferreturn -= 1
                            if ctxt.target.build_mode == BUILD_MODE_SHARED or ctxt.target.link_shared or ctxt.target.build_mode == BUILD_MODE_PLUGIN {
                                deferreturn -= 11
                            }
                        }
                        sys::AMD64 => {
                            deferreturn -= 1
                        }
                        sys::ARM | sys::ARM64 | sys::LOONG64 | sys::MIPS | sys::MIPS64 | sys::PPC64 | sys::RISCV64 => {
                        }
                        sys::S390_X => {
                            deferreturn -= 2
                        }
                        _ => {
                            panic(fmt::sprint("Unhandled architecture:", target.arch.family))
                        }
                    }
                }
                break
            }
            ri += 1
        }
    }
    return deferreturn
}

// gen_inl_tree_sym generates the InlTree sym for a function with the
// specified FuncInfo.
function gen_inl_tree_sym(ctxt: &Link, cu: &sym::CompilationUnit, mutable fi: loader::FuncInfo, arch: &sys::Arch, name_offsets: {loader::Sym: uint32}) -> loader::Sym {
    let mutable ldr = ctxt.loader
    let its = ldr.create_ext_sym("", 0)
    let mutable inl_tree_sym = ldr.make_symbol_updater(its)
    inl_tree_sym.set_type(sym::SPCLNTAB)
    ldr.set_attr_reachable(its, true)
    ldr.set_sym_align(its, 4)
    let ninl = fi.num_inl_tree()
    {
        let mutable i = 0
        while i < ninl as integer {
            let call = fi.inl_tree(i)
            let (name_off, ok) = name_offsets[call.func]
            if not ok {
                panic("couldn't find function name offset")
            }
            let mutable inl_func = ldr.func_info(call.func)
            let mutable func_id: abi::FuncID = 0
            let mutable start_line = 0 as int32
            if inl_func.valid() {
                func_id = inl_func.func_id()
                start_line = inl_func.start_line()
            } else if not ctxt.target.link_shared {
                panic(fmt::sprintf("inlined function %s missing func info", ldr.sym_name(call.func)))
            }
            // Construct runtime.inlinedCall value.
            const SIZE = 16
            inl_tree_sym.set_uint8(arch, (i * SIZE + 0) as int64, func_id as uint8)
            inl_tree_sym.set_uint32(arch, (i * SIZE + 4) as int64, name_off)
            inl_tree_sym.set_uint32(arch, (i * SIZE + 8) as int64, call.parent_pc as uint32)
            inl_tree_sym.set_uint32(arch, (i * SIZE + 12) as int64, start_line as uint32)
            i += 1
        }
    }
    return its
}

// make_inl_syms returns a map of loader.Sym that are created inlSyms.
function make_inl_syms(ctxt: &Link, funcs: [loader::Sym], name_offsets: {loader::Sym: uint32}) -> {loader::Sym: loader::Sym} {
    let mutable ldr = ctxt.loader
    let mutable inl_syms = ({loader::Sym: loader::Sym})::new()
    for s in funcs {
        {
            let mutable fi = ldr.func_info(s)
            if fi.valid() {
                fi.preload()
                if fi.num_inl_tree() > 0 {
                    inl_syms[s] = gen_inl_tree_sym(ctxt, ldr.sym_unit(s), fi, ctxt.target.arch, name_offsets)
                }
            }
        }
    }
    return inl_syms
}

// Pclntab.generate_pc_header creates the runtime.pcheader symbol, setting it up as a
// generator to fill in its data later.
function (mutable state: &Pclntab).generate_pc_header(ctxt: &Link) {
    let mutable ldr = ctxt.loader
    let size = (8 + 8 * ctxt.target.arch.ptr_size) as int64
    let write_header = function(mutable ctxt: &Link, s: loader::Sym) {
        let mutable header = ctxt.loader.make_symbol_updater(s)
        let write_sym_offset = function(off: int64, ws: loader::Sym) -> int64 {
            let diff = ldr.sym_value(ws) - ldr.sym_value(s)
            if diff <= 0 {
                let name = ldr.sym_name(ws)
                panic(fmt::sprintf("expected runtime.pcheader(%x) to be placed before %s(%x)", ldr.sym_value(s), name, ldr.sym_value(ws)))
            }
            return header.set_uintptr(ctxt.target.arch, off, diff as uintptr)
        }
        header.set_uint32(ctxt.target.arch, 0, abi::CURRENT_PC_LN_TAB_MAGIC as uint32)
        header.set_uint8(ctxt.target.arch, 6, ctxt.target.arch.min_lc as uint8)
        header.set_uint8(ctxt.target.arch, 7, ctxt.target.arch.ptr_size as uint8)
        let mutable off = header.set_uint(ctxt.target.arch, 8, state.nfunc as uint64)
        off = header.set_uint(ctxt.target.arch, off, state.nfiles as uint64)
        off = header.set_uintptr(ctxt.target.arch, off, 0)
        off = write_sym_offset(off, state.funcnametab)
        off = write_sym_offset(off, state.cutab)
        off = write_sym_offset(off, state.filetab)
        off = write_sym_offset(off, state.pctab)
        off = write_sym_offset(off, state.pclntab)
        if off != size {
            panic(fmt::sprintf("pcHeader size: %d != %d", off, size))
        }
    }
    state.pcheader = state.add_generated_sym(ctxt, "runtime.pcheader", size, ctxt.target.arch.ptr_size as int32, write_header)
}

// walk_funcs iterates over the funcs, calling a function for each unique
// function and inlined function.
function walk_funcs(ctxt: &Link, funcs: [loader::Sym], f: (loader::Sym) -> unit) {
    let mutable ldr = ctxt.loader
    let mutable seen = ({loader::Sym: struct {}})::new()
    for s in funcs {
        {
            let (_, ok) = seen[s]
            if not ok {
                f(s)
                seen[s] = struct {}
            }
        }
        let mutable fi = ldr.func_info(s)
        if not fi.valid() {
            continue
        }
        fi.preload()
        {
            let mutable i = 0
            let ni = fi.num_inl_tree()
            while i < ni as integer {
                let call = fi.inl_tree(i).func
                {
                    let (_, ok) = seen[call]
                    if not ok {
                        f(call)
                        seen[call] = struct {}
                    }
                }
                i += 1
            }
        }
    }
}

// Pclntab.generate_funcnametab creates the function name table. Returns a map of
// func symbol to the name offset in runtime.funcnamtab.
function (mutable state: &Pclntab).generate_funcnametab(mutable ctxt: &Link, funcs: [loader::Sym]) -> {loader::Sym: uint32} {
    let mutable name_offsets = ({loader::Sym: uint32})::with_capacity(state.nfunc)
    let write_func_name_tab = function(mutable ctxt: &Link, s: loader::Sym) {
        let mutable symtab = ctxt.loader.make_symbol_updater(s)
        for (s, off) in name_offsets {
            symtab.add_c_string_at(off as int64, ctxt.loader.sym_name(s))
        }
    }
    let mutable size: int64 = 0
    walk_funcs(ctxt, funcs, function(s: loader::Sym) {
        name_offsets[s] = size as uint32
        size += (ctxt.loader.sym_name(s).length() + 1) as int64
    })
    state.funcnametab = state.add_generated_sym(ctxt, "runtime.funcnametab", size, 1, write_func_name_tab)
    return name_offsets
}

// walk_filenames walks funcs, calling a function for each filename used in each
// function's line table.
function walk_filenames(ctxt: &Link, funcs: [loader::Sym], f: (&sym::CompilationUnit, goobj::CUFileIndex) -> unit) {
    let mutable ldr = ctxt.loader
    for s in funcs {
        let mutable fi = ldr.func_info(s)
        if not fi.valid() {
            continue
        }
        fi.preload()
        let cu = ldr.sym_unit(s)
        {
            let mutable i = 0
            let nf = fi.num_file() as integer
            while i < nf {
                f(cu, fi.file(i))
                i += 1
            }
        }
        {
            let mutable i = 0
            let ninl = fi.num_inl_tree() as integer
            while i < ninl {
                let call = fi.inl_tree(i)
                f(cu, call.file)
                i += 1
            }
        }
    }
}

// Pclntab.generate_filename_tabs creates LUTs needed for filename lookup. Returns a slice
// of the index at which each CU begins in runtime.cutab.
// Function objects keep track of the files they reference to print the stack.
// This function creates a per-CU list of filenames if CU[M] references
// files[1-N], the following is generated:
// runtime.cutab:
// CU[M]
// offsetToFilename[0]
// offsetToFilename[1]
// ..
// runtime.filetab
// filename[0]
// filename[1]
// Looking up a filename then becomes:
// 0. Given a func, and filename index [K]
// 1. Get Func.CUIndex:       M := func.cuOffset
// 2. Find filename offset:   fileOffset := runtime.cutab[M+K]
// 3. Get the filename:       getcstring(runtime.filetab[fileOffset])
function (mutable state: &Pclntab).generate_filename_tabs(ctxt: &Link, comp_units: [&sym::CompilationUnit], funcs: [loader::Sym]) -> [uint32] {
    let mutable cu_entries = ([goobj::CUFileIndex])::with_length(comp_units.length())
    let mutable file_offsets = ({string: uint32})::new()
    let mutable file_size: int64 = 0
    walk_filenames(ctxt, funcs, function(cu: &sym::CompilationUnit, i: goobj::CUFileIndex) {
        let filename = cu.file_table[i]
        {
            let (_, ok) = file_offsets[filename]
            if not ok {
                file_offsets[filename] = file_size as uint32
                file_size += (expand_file(filename).length() + 1) as int64
            }
        }
        if cu_entries[cu.pcln_index] < i + 1 {
            cu_entries[cu.pcln_index] = i + 1
        }
    })
    let mutable total_entries: uint32 = 0
    let mutable cu_offsets = ([uint32])::with_length(cu_entries.length())
    for (i, entries) in cu_entries {
        cu_offsets[i] = total_entries
        total_entries += entries as uint32
    }
    let write_cutab = function(mutable ctxt: &Link, s: loader::Sym) {
        let mutable sb = ctxt.loader.make_symbol_updater(s)
        let mutable off: int64 = 0
        for (i, max) in cu_entries {
            let cu = comp_units[i]
            {
                let mutable j = 0 as goobj::CUFileIndex
                while j < max {
                    let (mutable file_offset, ok) = file_offsets[cu.file_table[j]]
                    if not ok {
                        file_offset = ~(0 as uint32)
                    }
                    off = sb.set_uint32(ctxt.target.arch, off, file_offset)
                    j += 1
                }
            }
        }
    }
    state.cutab = state.add_generated_sym(ctxt, "runtime.cutab", (total_entries * 4) as int64, 4, write_cutab)
    let write_filetab = function(mutable ctxt: &Link, s: loader::Sym) {
        let mutable sb = ctxt.loader.make_symbol_updater(s)
        for (filename, loc) in file_offsets {
            sb.add_string_at(loc as int64, expand_file(filename))
        }
    }
    state.nfiles = file_offsets.length() as uint32
    state.filetab = state.add_generated_sym(ctxt, "runtime.filetab", file_size, 1, write_filetab)
    return cu_offsets
}

// Pclntab.generate_pctab creates the runtime.pctab variable, holding all the
// deduplicated pcdata.
function (mutable state: &Pclntab).generate_pctab(ctxt: &Link, funcs: [loader::Sym]) {
    let mutable ldr = ctxt.loader
    let mutable size = 1 as int64
    let mutable seen = ({loader::Sym: struct {}})::new()
    let save_offset = function(pc_sym: loader::Sym) {
        {
            let (_, ok) = seen[pc_sym]
            if not ok {
                let dat_size = ldr.sym_size(pc_sym)
                if dat_size != 0 {
                    ldr.set_sym_value(pc_sym, size)
                } else {
                    ldr.set_sym_value(pc_sym, 0)
                }
                size += dat_size
                seen[pc_sym] = struct {}
            }
        }
    }
    let mutable pcsp: loader::Sym = 0
    let mutable pcline: loader::Sym = 0
    let mutable pcfile: loader::Sym = 0
    let mutable pcinline: loader::Sym = 0
    let mutable pcdata: [loader::Sym] = nil
    for s in funcs {
        let mutable fi = ldr.func_info(s)
        if not fi.valid() {
            continue
        }
        fi.preload()
        (pcsp, pcfile, pcline, pcinline, pcdata) = ldr.pcdata_auxs(s, pcdata)
        let pc_syms: [loader::Sym] = [pcsp, pcfile, pcline]
        for pc_sym in pc_syms {
            save_offset(pc_sym)
        }
        for pc_sym in pcdata {
            save_offset(pc_sym)
        }
        if fi.num_inl_tree() > 0 {
            save_offset(pcinline)
        }
    }
    let write_pctab = function(ctxt: &Link, s: loader::Sym) {
        let mutable ldr = ctxt.loader
        let mutable sb = ldr.make_symbol_updater(s)
        for sym in seen.keys() {
            sb.set_bytes_at(ldr.sym_value(sym), ldr.data(sym))
        }
    }
    state.pctab = state.add_generated_sym(ctxt, "runtime.pctab", size, 1, write_pctab)
}

// Pclntab.generate_funcdata writes out the funcdata information.
function (mutable state: &Pclntab).generate_funcdata(mutable ctxt: &Link, funcs: [loader::Sym], inlsyms: {loader::Sym: loader::Sym}) {
    let mutable ldr = ctxt.loader
    let mutable seen = ({loader::Sym: struct {}})::with_capacity(funcs.length())
    let mutable fd_syms = ([loader::Sym])::with_capacity(funcs.length())
    let fd = ([loader::Sym])::with_length(0)
    for s in funcs {
        let mutable fi = ldr.func_info(s)
        if not fi.valid() {
            continue
        }
        fi.preload()
        let fd = func_data(ldr, s, fi, inlsyms[s], fd)
        for (j, fd_sym) in fd {
            if ignore_func_data(ldr, s, j, fd_sym) {
                continue
            }
            {
                let (_, ok) = seen[fd_sym]
                if not ok {
                    fd_syms = fd_syms.appending(fd_sym)
                    seen[fd_sym] = struct {}
                }
            }
        }
    }
    seen = nil
    let mutable max_align: int32 = 0
    slices::sort_stable_func(fd_syms, function(a: loader::Sym, b: loader::Sym) -> integer {
        let a_align = symalign(ldr, a)
        let b_align = symalign(ldr, b)
        max_align = max(max_align, a_align, b_align)
        return -cmp::compare(a_align, b_align)
    })
    let mutable size = 0 as int64
    for fd_sym in fd_syms {
        let dat_size = ldr.sym_size(fd_sym)
        if dat_size == 0 {
            ctxt.errorf(fd_sym, "zero size funcdata")
            continue
        }
        size = rnd(size, symalign(ldr, fd_sym) as int64)
        ldr.set_sym_value(fd_sym, size)
        size += dat_size
        ldr.set_attr_not_in_symbol_table(fd_sym, true)
        ldr.set_attr_special(fd_sym, true)
    }
    let resolve_relocs = function(mutable ldr: &loader::Loader, fd_sym: loader::Sym, data: [byte]) {
        let mutable relocs = ldr.relocs(fd_sym)
        {
            let mutable i = 0
            while i < relocs.count() {
                let mutable r = relocs.at(i)
                if r.type() != objabi::R_ADDROFF {
                    ctxt.errorf(fd_sym, "unsupported reloc %d (%s) for funcdata symbol", r.type(), sym::reloc_name(ctxt.target.arch, r.type()))
                    return
                }
                if r.reloc.siz() != 4 {
                    ctxt.errorf(fd_sym, "unsupported ADDROFF reloc size %d for funcdata symbol", r.reloc.siz())
                    return
                }
                let rs = r.sym()
                if r.weak() and not ldr.attr_reachable(rs) {
                    return
                }
                let sect = ldr.sym_sect(rs)
                if sect == nil {
                    ctxt.errorf(fd_sym, "missing section for relocation target %s for funcdata symbol", ldr.sym_name(rs))
                }
                let mutable o = ldr.sym_value(rs)
                if sect.name != ".text" {
                    o -= sect.vaddr as int64
                } else {
                    o -= segtext.sections[0].vaddr as int64
                    if ctxt.target.is_wasm() {
                        if o & ((1 << 16) - 1) != 0 {
                            ctxt.errorf(fd_sym, "textoff relocation does not target function entry for funcdata symbol: %s %#x", ldr.sym_name(rs), o)
                        }
                        o >>= 16
                    }
                }
                o += r.reloc.add()
                if o != o as int32 as int64 and o != o as uint32 as int64 {
                    ctxt.errorf(fd_sym, "ADDROFF relocation out of range for funcdata symbol: %#x", o)
                }
                ctxt.target.arch.byte_order.put_uint32(data[r.reloc.off()..], o as uint32)
                i += 1
            }
        }
    }
    let write_func_data = function(ctxt: &Link, s: loader::Sym) {
        let mutable ldr = ctxt.loader
        let mutable sb = ldr.make_symbol_updater(s)
        for fd_sym in fd_syms {
            let off = ldr.sym_value(fd_sym)
            let fd_sym_data = ldr.data(fd_sym)
            sb.set_bytes_at(off, fd_sym_data)
            resolve_relocs(ldr, fd_sym, sb.data()[off..<off + (fd_sym_data.length() as int64)])
        }
    }
    state.funcdata = state.add_generated_sym(ctxt, "go:func.*", size, max_align, write_func_data)
    ldr.set_attr_not_in_symbol_table(state.funcdata, false)
}

// ignore_func_data reports whether we should ignore a funcdata symbol.
// cmd/internal/obj optimistically populates ArgsPointerMaps and
// ArgInfo for assembly functions, hoping that the compiler will
// emit appropriate symbols from their Go stub declarations. If
// it didn't though, just ignore it.
// TODO(cherryyz): Fix arg map generation (see discussion on CL 523335).
function ignore_func_data(mutable ldr: &loader::Loader, s: loader::Sym, j: integer, fd_sym: loader::Sym) -> boolean {
    if fd_sym == 0 {
        return true
    }
    if (j == abi::FUNCDATA_ARGS_POINTER_MAPS or j == abi::FUNCDATA_ARG_INFO) and ldr.is_from_assembly(s) and ldr.data(fd_sym) == nil {
        return true
    }
    return false
}

// num_pc_data returns the number of PCData syms for the FuncInfo.
// NB: Preload must be called on valid FuncInfos before calling this function.
function num_pc_data(mutable ldr: &loader::Loader, s: loader::Sym, mutable fi: loader::FuncInfo) -> uint32 {
    if not fi.valid() {
        return 0
    }
    let mutable num_pc_data = ldr.num_pcdata(s) as uint32
    if fi.num_inl_tree() > 0 {
        if num_pc_data < abi::PCDATA_INL_TREE_INDEX + 1 {
            num_pc_data = abi::PCDATA_INL_TREE_INDEX + 1
        }
    }
    return num_pc_data
}

// Pclntab.generate_functab creates the runtime.functab
// runtime.functab contains two things:
// - pc->func look up table.
// - array of func objects, interleaved with pcdata and funcdata
function (mutable state: &Pclntab).generate_functab(ctxt: &Link, funcs: [loader::Sym], inl_syms: {loader::Sym: loader::Sym}, cu_offsets: [uint32], name_offsets: {loader::Sym: uint32}) {
    let (size, start_locations) = state.calculate_functab_size(ctxt, funcs)
    let write_pcln = function(ctxt: &Link, s: loader::Sym) {
        let mutable ldr = ctxt.loader
        let sb = ldr.make_symbol_updater(s)
        write_pc_to_func(ctxt, sb, funcs, start_locations)
        write_funcs(ctxt, sb, funcs, inl_syms, start_locations, cu_offsets, name_offsets)
    }
    state.pclntab = state.add_generated_sym(ctxt, "runtime.functab", size, 4, write_pcln)
}

// func_data returns the funcdata and offsets for the FuncInfo.
// The funcdata are written into runtime.functab after each func
// object. This is a helper function to make querying the FuncInfo object
// cleaner.
// NB: Preload must be called on the FuncInfo before calling.
// NB: fdSyms is used as scratch space.
function func_data(mutable ldr: &loader::Loader, s: loader::Sym, mutable fi: loader::FuncInfo, inl_sym: loader::Sym, mutable fd_syms: [loader::Sym]) -> [loader::Sym] {
    fd_syms = fd_syms[..<0]
    if fi.valid() {
        fd_syms = ldr.funcdata(s, fd_syms)
        if fi.num_inl_tree() > 0 {
            if fd_syms.length() < abi::FUNCDATA_INL_TREE + 1 {
                fd_syms = fd_syms.extend(([loader::Sym])::with_length(abi::FUNCDATA_INL_TREE + 1 - fd_syms.length()))
            }
            fd_syms[abi::FUNCDATA_INL_TREE] = inl_sym
        }
    }
    return fd_syms
}

// Pclntab.calculate_functab_size calculates the size of the pclntab, and the offsets in
// the output buffer for individual func entries.
function (state: Pclntab).calculate_functab_size(ctxt: &Link, funcs: [loader::Sym]) -> (int64, [uint32]) {
    let mutable ldr = ctxt.loader
    let mutable start_locations = ([uint32])::with_length(funcs.length())
    let mutable size = ((state.nfunc as integer) * 2 * 4 + 4) as int64
    for (i, s) in funcs {
        size = rnd(size, ctxt.target.arch.ptr_size as int64)
        start_locations[i] = size as uint32
        let mutable fi = ldr.func_info(s)
        size += FUNC_SIZE
        if fi.valid() {
            fi.preload()
            let mutable num_func_data = ldr.num_funcdata(s)
            if fi.num_inl_tree() > 0 {
                if num_func_data < abi::FUNCDATA_INL_TREE + 1 {
                    num_func_data = abi::FUNCDATA_INL_TREE + 1
                }
            }
            size += (num_pc_data(ldr, s, fi) * 4) as int64
            size += (num_func_data * 4) as int64
        }
    }
    return (size, start_locations)
}

// text_off computes the offset of a text symbol, relative to textStart,
// similar to an R_ADDROFF relocation,  for various runtime metadata and
// tables (see runtime/symtab.go:(*moduledata).textAddr).
function text_off(mutable ctxt: &Link, s: loader::Sym, text_start: int64) -> uint32 {
    let mutable ldr = ctxt.loader
    let mutable off = ldr.sym_value(s) - text_start
    if off < 0 {
        panic(fmt::sprintf("expected func %s(%x) to be placed at or after textStart (%x)", ldr.sym_name(s), ldr.sym_value(s), text_start))
    }
    if ctxt.target.is_wasm() {
        if off & ((1 << 16) - 1) != 0 {
            ctxt.errorf(s, "nonzero PC_B at function entry: %#x", off)
        }
        off >>= 16
    }
    if off as uint32 as int64 != off {
        ctxt.errorf(s, "textOff overflow: %#x", off)
    }
    return off as uint32
}

// write_pc_to_func writes the PC->func lookup table.
function write_pc_to_func(mutable ctxt: &Link, mutable sb: &loader::SymbolBuilder, funcs: [loader::Sym], start_locations: [uint32]) {
    let mutable ldr = ctxt.loader
    let text_start = ldr.sym_value(ldr.lookup("runtime.text", 0))
    let pc_off = function(s: loader::Sym) -> uint32 {
        return text_off(ctxt, s, text_start)
    }
    for (i, s) in funcs {
        sb.set_uint32(ctxt.target.arch, (i * 2 * 4) as int64, pc_off(s))
        sb.set_uint32(ctxt.target.arch, ((i * 2 + 1) * 4) as int64, start_locations[i])
    }
    let last_func = funcs[funcs.length() - 1]
    let mutable last_pc = pc_off(last_func) + (ldr.sym_size(last_func) as uint32)
    if ctxt.target.is_wasm() {
        last_pc = pc_off(last_func) + 1
    }
    sb.set_uint32(ctxt.target.arch, (funcs.length() as int64) * 2 * 4, last_pc)
}

// write_funcs writes the func structures and pcdata to runtime.functab.
function write_funcs(ctxt: &Link, mutable sb: &loader::SymbolBuilder, funcs: [loader::Sym], inl_syms: {loader::Sym: loader::Sym}, start_locations: [uint32], cu_offsets: [uint32], name_offsets: {loader::Sym: uint32}) {
    let mutable ldr = ctxt.loader
    let defer_return_sym = ldr.lookup("runtime.deferreturn", abi_internal_ver)
    let text_start = ldr.sym_value(ldr.lookup("runtime.text", 0))
    let mutable funcdata = ([loader::Sym])::with_length(0)
    let mutable pcsp: loader::Sym = 0
    let mutable pcfile: loader::Sym = 0
    let mutable pcline: loader::Sym = 0
    let mutable pcinline: loader::Sym = 0
    let mutable pcdata: [loader::Sym] = nil
    for (i, s) in funcs {
        let mutable start_line = 0 as int32
        let mutable fi = ldr.func_info(s)
        if fi.valid() {
            fi.preload()
            (pcsp, pcfile, pcline, pcinline, pcdata) = ldr.pcdata_auxs(s, pcdata)
            start_line = fi.start_line()
        }
        let mutable off = start_locations[i] as int64
        let entry_off = text_off(ctxt, s, text_start)
        off = sb.set_uint32(ctxt.target.arch, off, entry_off)
        let (name_off, ok) = name_offsets[s]
        if not ok {
            panic("couldn't find function name offset")
        }
        off = sb.set_uint32(ctxt.target.arch, off, name_off)
        let mutable args = 0 as uint32
        if fi.valid() {
            args = fi.args() as uint32
        }
        off = sb.set_uint32(ctxt.target.arch, off, args)
        let deferreturn = compute_defer_return(ctxt, defer_return_sym, s)
        off = sb.set_uint32(ctxt.target.arch, off, deferreturn)
        if fi.valid() {
            off = sb.set_uint32(ctxt.target.arch, off, ldr.sym_value(pcsp) as uint32)
            off = sb.set_uint32(ctxt.target.arch, off, ldr.sym_value(pcfile) as uint32)
            off = sb.set_uint32(ctxt.target.arch, off, ldr.sym_value(pcline) as uint32)
        } else {
            off += 12
        }
        off = sb.set_uint32(ctxt.target.arch, off, num_pc_data(ldr, s, fi))
        let mutable cu_idx = ~(0 as uint32)
        {
            let cu = ldr.sym_unit(s)
            if cu != nil {
                cu_idx = cu_offsets[cu.pcln_index]
            }
        }
        off = sb.set_uint32(ctxt.target.arch, off, cu_idx)
        off = sb.set_uint32(ctxt.target.arch, off, start_line as uint32)
        let mutable func_id: abi::FuncID = 0
        if fi.valid() {
            func_id = fi.func_id()
        }
        off = sb.set_uint8(ctxt.target.arch, off, func_id as uint8)
        let mutable flag: abi::FuncFlag = 0
        if fi.valid() {
            flag = fi.func_flag()
        }
        off = sb.set_uint8(ctxt.target.arch, off, flag as uint8)
        off += 1
        funcdata = func_data(ldr, s, fi, 0, funcdata)
        off = sb.set_uint8(ctxt.target.arch, off, funcdata.length() as uint8)
        if fi.valid() {
            for (j, pc_sym) in pcdata {
                sb.set_uint32(ctxt.target.arch, off + ((j * 4) as int64), ldr.sym_value(pc_sym) as uint32)
            }
            if fi.num_inl_tree() > 0 {
                sb.set_uint32(ctxt.target.arch, off + abi::PCDATA_INL_TREE_INDEX * 4, ldr.sym_value(pcinline) as uint32)
            }
        }
        funcdata = func_data(ldr, s, fi, inl_syms[s], funcdata)
        off = (start_locations[i] + FUNC_SIZE + num_pc_data(ldr, s, fi) * 4) as int64
        for j in 0..<funcdata.length() {
            let dataoff = off + ((4 * j) as int64)
            let fdsym = funcdata[j]
            if ignore_func_data(ldr, s, j, fdsym) {
                sb.set_uint32(ctxt.target.arch, dataoff, ~(0 as uint32))
                continue
            }
            sb.set_uint32(ctxt.target.arch, dataoff, ldr.sym_value(fdsym) as uint32)
        }
    }
}

// Link.pclntab generates the pcln table for the link output.
function (ctxt: &Link).pclntab(container: loader::Bitmap) -> &Pclntab {
    let (mutable state, comp_units, funcs) = make_pclntab(ctxt, container)
    let mutable ldr = ctxt.loader
    state.carrier = ldr.lookup_or_create_sym("runtime.pclntab", 0)
    ldr.make_symbol_updater(state.carrier).set_type(sym::SPCLNTAB)
    ldr.set_attr_reachable(state.carrier, true)
    set_carrier_sym(sym::SPCLNTAB, state.carrier)
    ldr.set_sym_align(state.carrier, ctxt.target.arch.ptr_size as int32)
    state.generate_pc_header(ctxt)
    let name_offsets = state.generate_funcnametab(ctxt, funcs)
    let cu_offsets = state.generate_filename_tabs(ctxt, comp_units, funcs)
    state.generate_pctab(ctxt, funcs)
    let inl_syms = make_inl_syms(ctxt, funcs, name_offsets)
    state.generate_functab(ctxt, funcs, inl_syms, cu_offsets, name_offsets)
    state.generate_funcdata(ctxt, funcs, inl_syms)
    return state
}

function expand_goroot(s: string) -> string {
    const N = "$GOROOT".length()
    if s.length() >= N + 1 and s[..<N] == "$GOROOT" and (s[N] == '/' or s[N] == '\\') {
        {
            let final = buildcfg::goroot
            if final != "" {
                return filepath::to_slash(filepath::join(final, s[N..]))
            }
        }
    }
    return s
}

export const SUBBUCKETS = 16

export const SUBBUCKETSIZE = abi::FUNC_TAB_BUCKET_SIZE / SUBBUCKETS

export const NOIDX = 0x7fffffff

// Link.findfunctab generates a lookup table to quickly find the containing
// function for a pc. See src/runtime/symtab.go:findfunc for details.
function (mutable ctxt: &Link).findfunctab(mutable state: &Pclntab, container: loader::Bitmap) {
    let mutable ldr = ctxt.loader
    let min = ldr.sym_value(ctxt.textp[0])
    let lastp = ctxt.textp[ctxt.textp.length() - 1]
    let max = ldr.sym_value(lastp) + ldr.sym_size(lastp)
    let n = ((max - min + SUBBUCKETSIZE - 1) / SUBBUCKETSIZE) as int32
    let nbuckets = ((max - min + abi::FUNC_TAB_BUCKET_SIZE - 1) / abi::FUNC_TAB_BUCKET_SIZE) as int32
    let size = 4 * (nbuckets as int64) + (n as int64)
    let write_find_func_tab = function(_: &Link, s: loader::Sym) {
        let mutable t = ldr.make_symbol_updater(s)
        let mutable indexes = ([int32])::with_length(n)
        {
            let mutable i = 0 as int32
            while i < n {
                indexes[i] = NOIDX
                i += 1
            }
        }
        let mutable idx = 0 as int32
        for (i, s) in ctxt.textp {
            if not emit_pcln(ctxt, s, container) {
                continue
            }
            let mutable p = ldr.sym_value(s)
            let mutable e: loader::Sym = 0
            i += 1
            if i < ctxt.textp.length() {
                e = ctxt.textp[i]
            }
            while e != 0 and not emit_pcln(ctxt, e, container) and i < ctxt.textp.length() {
                e = ctxt.textp[i]
                i += 1
            }
            let mutable q = max
            if e != 0 {
                q = ldr.sym_value(e)
            }
            while p < q {
                i = ((p - min) / SUBBUCKETSIZE) as integer
                if indexes[i] > idx {
                    indexes[i] = idx
                }
                p += SUBBUCKETSIZE
            }
            i = ((q - 1 - min) / SUBBUCKETSIZE) as integer
            if indexes[i] > idx {
                indexes[i] = idx
            }
            idx += 1
        }
        {
            let mutable i = 0 as int32
            while i < nbuckets {
                let base = indexes[i * SUBBUCKETS]
                if base == NOIDX {
                    errorf("hole in findfunctab")
                }
                t.set_uint32(ctxt.target.arch, (i as int64) * (4 + SUBBUCKETS), base as uint32)
                {
                    let mutable j = 0 as int32
                    while j < SUBBUCKETS and i * SUBBUCKETS + j < n {
                        idx = indexes[i * SUBBUCKETS + j]
                        if idx == NOIDX {
                            errorf("hole in findfunctab")
                        }
                        if idx - base >= 256 {
                            errorf("too many functions in a findfunc bucket! %d/%d %d %d", i, nbuckets, j, idx - base)
                        }
                        t.set_uint8(ctxt.target.arch, (i as int64) * (4 + SUBBUCKETS) + 4 + (j as int64), (idx - base) as uint8)
                        j += 1
                    }
                }
                i += 1
            }
        }
    }
    state.findfunctab = ctxt.create_generator_symbol("runtime.findfunctab", 0, sym::SPCLNTAB, size, write_find_func_tab)
    ldr.set_sym_align(state.findfunctab, 4)
    ldr.set_attr_reachable(state.findfunctab, true)
    ldr.set_attr_local(state.findfunctab, true)
}

// Link.find_container_syms returns a bitmap, indexed by symbol number, where there's
// a 1 for every container symbol.
function (ctxt: &Link).find_container_syms() -> loader::Bitmap {
    let mutable ldr = ctxt.loader
    let container = loader::make_bitmap(ldr.n_sym())
    for s in ctxt.textp {
        let outer = ldr.outer_sym(s)
        if outer != 0 {
            container.set(outer)
        }
    }
    return container
}
