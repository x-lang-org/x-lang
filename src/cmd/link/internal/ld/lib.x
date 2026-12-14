// Inferno utils/8l/asm.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/8l/asm.c
//
//	Copyright © 1994-1999 Lucent Technologies Inc.  All rights reserved.
//	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
//	Portions Copyright © 1997-1999 Vita Nuova Limited
//	Portions Copyright © 2000-2007 Vita Nuova Holdings Limited (www.vitanuova.com)
//	Portions Copyright © 2004,2006 Bruce Ellis
//	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
//	Revisions Copyright © 2000-2007 Lucent Technologies Inc. and others
//	Portions Copyright © 2009 The Go Authors. All rights reserved.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.

// Translated from go1.27.5 src/cmd/link/internal/ld/lib.go
module ld

import bytes
import debug.elf
import debug.macho
import debug.pe
import encoding.base64
import encoding.binary
import fmt
import internal.buildcfg
import internal.platform
import io
import log
import os
import os.exec
import path.filepath
import runtime
import slices
import sort
import strings
import sync
import time
import cmd.internal.bio
import cmd.internal.goobj
import cmd.internal.hash
import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.loadelf
import cmd.link.internal.loader
import cmd.link.internal.loadmacho
import cmd.link.internal.loadpe
import cmd.link.internal.loadxcoff
import cmd.link.internal.sym

// ArchSyms holds a number of architecture specific symbols used during
// relocation.  Rather than allowing them universal access to all symbols,
// we keep a subset for relocation application.
export struct ArchSyms {
    export rel: loader::Sym,
    export rela: loader::Sym,
    export rel_plt: loader::Sym,
    export rela_plt: loader::Sym,
    export link_edit_got: loader::Sym,
    export link_edit_plt: loader::Sym,
    export toc: loader::Sym,
    export dot_toc: [loader::Sym],
    export got: loader::Sym,
    export plt: loader::Sym,
    export gotplt: loader::Sym,
    export tlsg: loader::Sym,
    export tlsoffset: integer,
    export dynamic: loader::Sym,
    export dyn_sym: loader::Sym,
    export dyn_str: loader::Sym,
    unreachable_method: loader::Sym,
    main_inittasks: loader::Sym,
}

// Link.mk_arch_sym is a helper for setArchSyms, to set up a special symbol.
function (mutable ctxt: &Link).mk_arch_sym(name: string, ver: integer, mutable ls: &loader::Sym) {
    *ls = ctxt.loader.lookup_or_create_sym(name, ver)
    ctxt.loader.set_attr_reachable(*ls, true)
}

// Link.mk_arch_sym_vec is similar to  setArchSyms, but operates on elements within
// a slice, where each element corresponds to some symbol version.
function (mutable ctxt: &Link).mk_arch_sym_vec(name: string, ver: integer, mutable ls: [loader::Sym]) {
    ls[ver] = ctxt.loader.lookup_or_create_sym(name, ver)
    ctxt.loader.set_attr_reachable(ls[ver], true)
}

// Link.set_arch_syms sets up the ArchSyms structure, and must be called before
// relocations are applied.
function (mutable ctxt: &Link).set_arch_syms() {
    ctxt.mk_arch_sym(".got", 0, &ctxt.arch_syms.got)
    ctxt.mk_arch_sym(".plt", 0, &ctxt.arch_syms.plt)
    ctxt.mk_arch_sym(".got.plt", 0, &ctxt.arch_syms.gotplt)
    ctxt.mk_arch_sym(".dynamic", 0, &ctxt.arch_syms.dynamic)
    ctxt.mk_arch_sym(".dynsym", 0, &ctxt.arch_syms.dyn_sym)
    ctxt.mk_arch_sym(".dynstr", 0, &ctxt.arch_syms.dyn_str)
    ctxt.mk_arch_sym("runtime.unreachableMethod", abi_internal_ver, &ctxt.arch_syms.unreachable_method)
    if ctxt.target.is_ppc64() {
        ctxt.mk_arch_sym("TOC", 0, &ctxt.arch_syms.toc)
        ctxt.arch_syms.dot_toc = ([loader::Sym])::with_length(ctxt.max_version() + 1)
        {
            let mutable i = 0
            while i <= ctxt.max_version() {
                if i >= sym::SYM_VER_ABI_COUNT and i < sym::SYM_VER_STATIC {
                    i += 1
                    continue
                }
                ctxt.mk_arch_sym_vec(".TOC.", i, ctxt.arch_syms.dot_toc)
                i += 1
            }
        }
    }
    if ctxt.target.is_elf() {
        ctxt.mk_arch_sym(".rel", 0, &ctxt.arch_syms.rel)
        ctxt.mk_arch_sym(".rela", 0, &ctxt.arch_syms.rela)
        ctxt.mk_arch_sym(".rel.plt", 0, &ctxt.arch_syms.rel_plt)
        ctxt.mk_arch_sym(".rela.plt", 0, &ctxt.arch_syms.rela_plt)
    }
    if ctxt.target.is_darwin() {
        ctxt.mk_arch_sym(".linkedit.got", 0, &ctxt.arch_syms.link_edit_got)
        ctxt.mk_arch_sym(".linkedit.plt", 0, &ctxt.arch_syms.link_edit_plt)
    }
}

export struct Arch {
    export funcalign: integer,
    export maxalign: integer,
    export minalign: integer,
    export dwarfregsp: integer,
    export dwarfreglr: integer,
    export tramp_limit: uint64,
    export code_pad: [byte],
    export plan9_magic: uint32,
    export plan9_64_bit: boolean,
    export adddynrel: (&Target, &loader::Loader, &ArchSyms, loader::Sym, loader::Reloc, integer) -> boolean,
    export archinit: (&Link) -> unit,
    export archreloc: (&Target, &loader::Loader, &ArchSyms, loader::Reloc, loader::Sym, int64) -> (int64, integer, boolean),
    export archrelocvariant: (&Target, &loader::Loader, loader::Reloc, sym::RelocVariant, loader::Sym, int64, [byte]) -> int64,
    export trampoline: (&Link, &loader::Loader, integer, loader::Sym, loader::Sym) -> unit,
    export asmb: (&Link, &loader::Loader) -> unit,
    export asmb2: (&Link, &loader::Loader) -> unit,
    export extreloc: (&Target, &loader::Loader, loader::Reloc, loader::Sym) -> (loader::ExtReloc, boolean),
    export gentext: (&Link, &loader::Loader) -> unit,
    export machoreloc1: (&sys::Arch, &OutBuf, &loader::Loader, loader::Sym, loader::ExtReloc, int64) -> boolean,
    export machoreloc_size: uint32,
    export p_ereloc1: (&sys::Arch, &OutBuf, &loader::Loader, loader::Sym, loader::ExtReloc, int64) -> boolean,
    export xcoffreloc1: (&sys::Arch, &OutBuf, &loader::Loader, loader::Sym, loader::ExtReloc, int64) -> boolean,
    export gen_syms_late: (&Link, &loader::Loader) -> unit,
    export tlsi_eto_le: ([byte], integer, integer) -> unit,
    export assign_address: (&loader::Loader, &sym::Section, integer, loader::Sym, uint64, boolean) -> (&sym::Section, integer, uint64),
    export elf: ELFArch,
}

let mutable thearch = Arch {}

let mutable lc_size: int32 = 0

let mutable rpath = Rpath {}

let mutable sp_size: int32 = 0

let mutable sym_size: int32 = 0

// Symbol version of ABIInternal symbols. It is sym.SymVerABIInternal if ABI wrappers
// are used, 0 otherwise.
let mutable abi_internal_ver = sym::SYM_VER_ABI_INTERNAL

// Link.dynlinking_go reports whether we are producing Go code that can live
// in separate shared libraries linked together at runtime.
export function (ctxt: &Link).dynlinking_go() -> boolean {
    if not ctxt.loaded {
        panic("DynlinkingGo called before all symbols loaded")
    }
    return ctxt.target.build_mode == BUILD_MODE_SHARED or ctxt.target.link_shared or ctxt.target.build_mode == BUILD_MODE_PLUGIN or ctxt.target.can_use_plugins_field
}

// Link.can_use_plugins reports whether a plugins can be used
export function (ctxt: &Link).can_use_plugins() -> boolean {
    if not ctxt.loaded {
        panic("CanUsePlugins called before all symbols loaded")
    }
    return ctxt.target.can_use_plugins_field
}

// Link.need_code_sign reports whether we need to code-sign the output binary.
export function (mutable ctxt: &Link).need_code_sign() -> boolean {
    return ctxt.target.is_darwin() and ctxt.target.is_arm64()
}

let mutable dynlib: [string] = nil

let mutable ldflag: [string] = nil

let mutable havedynamic: integer = 0

export let mutable funcalign: integer = 0

let mutable iscgo: boolean = false

let mutable elfglobalsymndx: integer = 0

let mutable interpreter: string = ""

let mutable debug_s: boolean = false

export let mutable headr: int32 = 0

let mutable nerrors: integer = 0

let mutable liveness: int64 = 0

// See -strictdups command line flag.
let mutable check_strict_dups: integer = 0

let mutable strict_dup_msg_count: integer = 0

export let mutable segtext = sym::Segment {}

export let mutable segrodata = sym::Segment {}

export let mutable segrelrodata = sym::Segment {}

export let mutable segdata = sym::Segment {}

export let mutable segdwarf = sym::Segment {}

export let mutable segpdata = sym::Segment {}

export let mutable segxdata = sym::Segment {}

export let segments: [&sym::Segment] = [&segtext, &segrodata, &segrelrodata, &segdata, &segdwarf, &segpdata, &segxdata]

const PKGDEF = "__.PKGDEF"

// externalobj is set to true if we see an object compiled by
// the host compiler that is not from a package that is known
// to support internal linking mode.
let mutable externalobj = false

// dynimportfail is a list of packages for which generating
// the dynimport file, _cgo_import.go, failed. If there are
// any of these objects, we must link externally. Issue 52863.
let mutable dynimportfail: [string] = nil

// preferlinkext is a list of packages for which the Go command
// noticed use of peculiar C flags. If we see any of these,
// default to linking externally unless overridden by the
// user. See issues #58619, #58620, and #58848.
let mutable preferlinkext: [string] = nil

// unknown_obj_format is set to true if we see an object whose
// format we don't recognize.
let mutable unknown_obj_format = false

let mutable theline: string = ""

export function lflag(mutable ctxt: &Link, arg: string) {
    ctxt.libdir = ctxt.libdir.appending(arg)
}

// Unix doesn't like it when we write to a running (or, sometimes,
// recently run) binary, so remove the output file before writing it.
// On Windows 7, remove() can force a subsequent create() to fail.
// S_ISREG() does not exist on Plan 9.
function mayberemoveoutfile() {
    {
        let (fi, err) = os::lstat(*flag_outfile)
        if err == nil and not fi.mode().is_regular() {
            return
        }
    }
    os::remove(*flag_outfile)
}

function libinit(mutable ctxt: &Link) {
    if *flag_func_align != 0 {
        funcalign = *flag_func_align
    } else {
        funcalign = thearch.funcalign
    }
    let mutable suffix = ""
    let mutable suffixsep = ""
    if *flag_install_suffix != "" {
        suffixsep = "_"
        suffix = *flag_install_suffix
    } else if *flag_race {
        suffixsep = "_"
        suffix = "race"
    } else if *flag_msan {
        suffixsep = "_"
        suffix = "msan"
    } else if *flag_asan {
        suffixsep = "_"
        suffix = "asan"
    }
    if buildcfg::goroot != "" {
        lflag(ctxt, filepath::join(buildcfg::goroot, "pkg", fmt::sprintf("%s_%s%s%s", buildcfg::goos, buildcfg::goarch, suffixsep, suffix)))
    }
    mayberemoveoutfile()
    {
        let err = ctxt.out.open(*flag_outfile)
        if err != nil {
            exitf("cannot create %s: %v", *flag_outfile, err)
        }
    }
    if *flag_entry_symbol == "" {
        when ctxt.target.build_mode is {
            BUILD_MODE_C_SHARED | BUILD_MODE_C_ARCHIVE => {
                *flag_entry_symbol = fmt::sprintf("_rt0_%s_%s_lib", buildcfg::goarch, buildcfg::goos)
            }
            BUILD_MODE_EXE | BUILD_MODE_PIE => {
                *flag_entry_symbol = fmt::sprintf("_rt0_%s_%s", buildcfg::goarch, buildcfg::goos)
            }
            BUILD_MODE_SHARED | BUILD_MODE_PLUGIN => {
            }
            _ => {
                errorf("unknown *flagEntrySymbol for buildmode %v", ctxt.target.build_mode)
            }
        }
    }
}

function exit_if_errors() {
    if nerrors != 0 or (check_strict_dups > 1 and strict_dup_msg_count > 0) {
        mayberemoveoutfile()
        exit(2)
    }
}

function errorexit() {
    exit_if_errors()
    exit(0)
}

function loadinternal(mutable ctxt: &Link, name: string) -> &sym::Library {
    let zerofp = goobj::FingerprintType::zero()
    if ctxt.target.link_shared and ctxt.package_shlib != nil {
        {
            let shlib = ctxt.package_shlib[name]
            if shlib != "" {
                return addlibpath(ctxt, "internal", "internal", "", name, shlib, zerofp)
            }
        }
    }
    if ctxt.package_file != nil {
        {
            let pname = ctxt.package_file[name]
            if pname != "" {
                return addlibpath(ctxt, "internal", "internal", pname, name, "", zerofp)
            }
        }
        ctxt.logf("loadinternal: cannot find %s\n", name)
        return nil
    }
    for libdir in ctxt.libdir {
        if ctxt.target.link_shared {
            let shlibname = filepath::join(libdir, name + ".shlibname")
            if ctxt.debugvlog != 0 {
                ctxt.logf("searching for %s.a in %s\n", name, shlibname)
            }
            {
                let (_, err) = os::stat(shlibname)
                if err == nil {
                    return addlibpath(ctxt, "internal", "internal", "", name, shlibname, zerofp)
                }
            }
        }
        let pname = filepath::join(libdir, name + ".a")
        if ctxt.debugvlog != 0 {
            ctxt.logf("searching for %s.a in %s\n", name, pname)
        }
        {
            let (_, err) = os::stat(pname)
            if err == nil {
                return addlibpath(ctxt, "internal", "internal", pname, name, "", zerofp)
            }
        }
    }
    if name == "runtime" {
        exitf("error: unable to find runtime.a")
    }
    ctxt.logf("warning: unable to find %s.a\n", name)
    return nil
}

// Link.extld returns the current external linker.
function (ctxt: &Link).extld() -> [string] {
    if flag_extld.length() == 0 {
        when buildcfg::goos is {
            "darwin" | "freebsd" | "openbsd" => {
                flag_extld = ["clang"]
            }
            _ => {
                flag_extld = ["gcc"]
            }
        }
    }
    return flag_extld
}

// Link.find_lib_path_cmd uses cmd command to find gcc library libname.
// It returns library full path if found, or "none" if not found.
function (mutable ctxt: &Link).find_lib_path_cmd(cmd: string, libname: string) -> string {
    let extld = ctxt.extld()
    let name = extld[0]
    let mutable args = extld[1..]
    args = args.extend(hostlink_arch_args(ctxt.target.arch))
    args = args.appending(cmd)
    if ctxt.debugvlog != 0 {
        ctxt.logf("%s %v\n", extld, args)
    }
    let (out, err) = exec::command(name, args...).output()
    if err != nil {
        if ctxt.debugvlog != 0 {
            ctxt.logf("not using a %s file because compiler failed\n%v\n%s\n", libname, err, out)
        }
        return "none"
    }
    return strings::trim_space(out as string)
}

// Link.find_lib_path searches for library libname.
// It returns library full path if found, or "none" if not found.
function (mutable ctxt: &Link).find_lib_path(libname: string) -> string {
    return ctxt.find_lib_path_cmd("--print-file-name=" + libname, libname)
}

function (mutable ctxt: &Link).loadlib() {
    let mutable flags: uint32 = 0
    if *flag_check_linkname {
        flags |= loader::FLAG_CHECK_LINKNAME
    }
    when *flag_strict_dups is {
        0 => {
        }
        1 | 2 => {
            flags |= loader::FLAG_STRICT_DUPS
        }
        _ => {
            log::fatalf("invalid -strictdups flag value %d", *flag_strict_dups)
        }
    }
    ctxt.loader = loader::new_loader(flags, &ctxt.error_reporter.error_reporter)
    ctxt.error_reporter.sym_name = function(s: loader::Sym) -> string {
        return ctxt.loader.sym_name(s)
    }
    let mutable i = 0
    while i < ctxt.library.length() {
        let lib = ctxt.library[i]
        if lib.shlib == "" {
            if ctxt.debugvlog > 1 {
                ctxt.logf("autolib: %s (from %s)\n", lib.file, lib.objref)
            }
            loadobjfile(ctxt, lib)
        }
        i += 1
    }
    if *flag_race {
        loadinternal(ctxt, "runtime/race")
    }
    if *flag_msan {
        loadinternal(ctxt, "runtime/msan")
    }
    if *flag_asan {
        loadinternal(ctxt, "runtime/asan")
    }
    loadinternal(ctxt, "runtime")
    while i < ctxt.library.length() {
        let lib = ctxt.library[i]
        if lib.shlib == "" {
            loadobjfile(ctxt, lib)
        }
        i += 1
    }
    iscgo = ctxt.library_by_pkg["runtime/cgo"] != nil
    ctxt.target.can_use_plugins_field = ctxt.library_by_pkg["plugin"] != nil and iscgo and platform::build_mode_supported("gc", "plugin", buildcfg::goos, buildcfg::goarch)
    determine_link_mode(ctxt)
    if ctxt.target.link_mode == LINK_EXTERNAL and not iscgo and not (buildcfg::goos == "darwin" and ctxt.target.build_mode != BUILD_MODE_PLUGIN and ctxt.target.arch.family == sys::AMD64) {
        {
            let lib = loadinternal(ctxt, "runtime/cgo")
            if lib != nil and lib.shlib == "" {
                if ctxt.target.build_mode == BUILD_MODE_SHARED or ctxt.target.link_shared {
                    exitf("cannot implicitly include runtime/cgo in a shared library")
                }
                while i < ctxt.library.length() {
                    let lib = ctxt.library[i]
                    if lib.shlib == "" {
                        loadobjfile(ctxt, lib)
                    }
                    i += 1
                }
            }
        }
    }
    ctxt.loader.load_syms(ctxt.target.arch)
    for lib in ctxt.library {
        if lib.shlib != "" {
            if ctxt.debugvlog > 1 {
                ctxt.logf("autolib: %s (from %s)\n", lib.shlib, lib.objref)
            }
            ldshlibsyms(ctxt, lib.shlib)
        }
    }
    ctxt.loadcgodirectives()
    hostobjs(ctxt)
    hostlinksetup(ctxt)
    if ctxt.target.link_mode == LINK_INTERNAL and hostobj.length() != 0 {
        let mutable any_val = false
        let (undefs, froms) = ctxt.loader.undefined_reloc_targets(1)
        if undefs.length() > 0 {
            any_val = true
            if ctxt.debugvlog > 1 {
                ctxt.logf("loadlib: first unresolved is %s [%d] from %s [%d]\n", ctxt.loader.sym_name(undefs[0]), undefs[0], ctxt.loader.sym_name(froms[0]), froms[0])
            }
        }
        if any_val {
            if *flag_lib_gcc == "" {
                *flag_lib_gcc = ctxt.find_lib_path_cmd("--print-libgcc-file-name", "libgcc")
            }
            if runtime::GOOS == "freebsd" and strings::has_prefix(filepath::base(*flag_lib_gcc), "libclang_rt.builtins") {
                *flag_lib_gcc = ctxt.find_lib_path_cmd("--print-file-name=libcompiler_rt.a", "libcompiler_rt")
            }
            if runtime::GOOS == "openbsd" and *flag_lib_gcc == "libgcc.a" {
                *flag_lib_gcc = ctxt.find_lib_path_cmd("--print-file-name=libcompiler_rt.a", "libcompiler_rt")
            }
            if ctxt.target.head_type == objabi::HWINDOWS {
                load_windows_host_archives(ctxt)
            }
            if *flag_lib_gcc != "none" {
                host_archive(ctxt, *flag_lib_gcc)
            }
            let isunresolved = symbols_are_unresolved(ctxt, ["__stack_chk_fail_local"])
            if isunresolved[0] {
                {
                    let p = ctxt.find_lib_path("libc_nonshared.a")
                    if p != "none" {
                        host_archive(ctxt, p)
                    }
                }
                {
                    let p = ctxt.find_lib_path("libssp_nonshared.a")
                    if p != "none" {
                        host_archive(ctxt, p)
                    }
                }
            }
        }
    }
    loadfips(ctxt)
    ctxt.loaded = true
    strict_dup_msg_count = ctxt.loader.n_strict_dup_msgs()
}

// load_windows_host_archives loads in host archives and objects when
// doing internal linking on windows. Older toolchains seem to require
// just a single pass through the various archives, but some modern
// toolchains when linking a C program with mingw pass library paths
// multiple times to the linker, e.g. "... -lmingwex -lmingw32 ...
// -lmingwex -lmingw32 ...". To accommodate this behavior, we make two
// passes over the host archives below.
function load_windows_host_archives(mutable ctxt: &Link) {
    let mutable any_val = true
    {
        let mutable i = 0
        while any_val and i < 2 {
            let isunresolved = symbols_are_unresolved(ctxt, ["atexit"])
            if isunresolved[0] {
                {
                    let p = ctxt.find_lib_path("crt2.o")
                    if p != "none" {
                        host_object(ctxt, "crt2", p)
                    }
                }
            }
            if *flag_race {
                {
                    let p = ctxt.find_lib_path("libsynchronization.a")
                    if p != "none" {
                        host_archive(ctxt, p)
                    }
                }
            }
            {
                let p = ctxt.find_lib_path("libmingwex.a")
                if p != "none" {
                    host_archive(ctxt, p)
                }
            }
            {
                let p = ctxt.find_lib_path("libmingw32.a")
                if p != "none" {
                    host_archive(ctxt, p)
                }
            }
            {
                let p = ctxt.find_lib_path("libmsvcrt.a")
                if p != "none" {
                    host_archive(ctxt, p)
                }
            }
            any_val = false
            let (undefs, froms) = ctxt.loader.undefined_reloc_targets(1)
            if undefs.length() > 0 {
                any_val = true
                if ctxt.debugvlog > 1 {
                    ctxt.logf("loadWindowsHostArchives: remaining unresolved is %s [%d] from %s [%d]\n", ctxt.loader.sym_name(undefs[0]), undefs[0], ctxt.loader.sym_name(froms[0]), froms[0])
                }
            }
            i += 1
        }
    }
    let want = ["__CTOR_LIST__", "__DTOR_LIST__"]
    let isunresolved = symbols_are_unresolved(ctxt, want)
    for (k, w) in want {
        if isunresolved[k] {
            let mutable sb = ctxt.loader.create_sym_for_update(w, 0)
            sb.set_type(sym::SDATA)
            sb.add_uint64(ctxt.target.arch, 0)
            sb.set_reachable(true)
            ctxt.loader.set_attr_special(sb.sym(), true)
        }
    }
    {
        let err = loadpe::post_process_imports()
        if err != nil {
            errorf("%v", err)
        }
    }
}

// Link.loadcgodirectives reads the previously discovered cgo directives, creating
// symbols in preparation for host object loading or use later in the link.
function (mutable ctxt: &Link).loadcgodirectives() {
    let mutable l = ctxt.loader
    let host_obj_syms = ({loader::Sym: struct {}})::new()
    for d in ctxt.cgodata {
        set_cgo_attr(ctxt, d.file, d.pkg, d.directives, host_obj_syms)
    }
    ctxt.cgodata = nil
    if ctxt.target.link_mode == LINK_INTERNAL {
        for sym_idx in host_obj_syms.keys() {
            if l.sym_type(sym_idx) == sym::SHOSTOBJ {
                let mutable su = l.make_symbol_updater(sym_idx)
                if l.sym_extname(sym_idx) != "" and l.sym_dynimplib(sym_idx) != "" and not (l.attr_cgo_export_static(sym_idx) or l.attr_cgo_export_dynamic(sym_idx)) {
                    su.set_type(sym::SDYNIMPORT)
                } else {
                    su.set_type(0)
                }
            }
        }
    }
}

// Set up flags and special symbols depending on the platform build mode.
// This version works with loader.Loader.
function (mutable ctxt: &Link).linksetup() {
    when ctxt.target.build_mode is {
        BUILD_MODE_C_SHARED | BUILD_MODE_PLUGIN => {
            let sym_idx = ctxt.loader.lookup_or_create_sym("runtime.islibrary", 0)
            let mutable sb = ctxt.loader.make_symbol_updater(sym_idx)
            sb.set_type(sym::SNOPTRDATA)
            sb.add_uint8(1)
        }
        BUILD_MODE_C_ARCHIVE => {
            let sym_idx = ctxt.loader.lookup_or_create_sym("runtime.isarchive", 0)
            let mutable sb = ctxt.loader.make_symbol_updater(sym_idx)
            sb.set_type(sym::SNOPTRDATA)
            sb.add_uint8(1)
        }
    }
    if ctxt.target.head_type == objabi::HWINDOWS {
        peinit(ctxt)
    }
    if ctxt.target.link_mode == LINK_EXTERNAL {
        *flag_text_addr = 0
    }
    if ctxt.target.build_mode == BUILD_MODE_EXE {
        if havedynamic == 0 and ctxt.target.head_type != objabi::HDARWIN and ctxt.target.head_type != objabi::HSOLARIS {
            *flag_d = true
        }
    }
    if ctxt.target.link_mode == LINK_EXTERNAL and ctxt.target.arch.family == sys::PPC64 and buildcfg::goos != "aix" {
        let toc = ctxt.loader.lookup_or_create_sym(".TOC.", 0)
        let mutable sb = ctxt.loader.make_symbol_updater(toc)
        sb.set_type(sym::SDYNIMPORT)
    }
    if buildcfg::goos != "android" {
        let tlsg = ctxt.loader.lookup_or_create_sym("runtime.tlsg", 0)
        let mutable sb = ctxt.loader.make_symbol_updater(tlsg)
        if sb.type() == 0 {
            sb.set_type(sym::STLSBSS)
            sb.set_size(ctxt.target.arch.ptr_size as int64)
        } else if sb.type() != sym::SDYNIMPORT {
            errorf("runtime declared tlsg variable %v", sb.type())
        }
        ctxt.loader.set_attr_reachable(tlsg, true)
        ctxt.arch_syms.tlsg = tlsg
    }
    let mutable moduledata: loader::Sym = 0
    let mutable mdsb: &loader::SymbolBuilder = nil
    if ctxt.target.build_mode == BUILD_MODE_PLUGIN {
        moduledata = ctxt.loader.lookup_or_create_sym("local.pluginmoduledata", 0)
        mdsb = ctxt.loader.make_symbol_updater(moduledata)
        ctxt.loader.set_attr_local(moduledata, true)
    } else {
        moduledata = ctxt.loader.lookup_or_create_sym("runtime.firstmoduledata", 0)
        mdsb = ctxt.loader.make_symbol_updater(moduledata)
    }
    if mdsb.type() != 0 and mdsb.type() != sym::SDYNIMPORT {
        mdsb.set_size(0)
        if ctxt.target.arch.family == sys::ARM {
            let goarm = ctxt.loader.lookup_or_create_sym("runtime.goarm", 0)
            let mutable sb = ctxt.loader.make_symbol_updater(goarm)
            sb.set_type(sym::SNOPTRDATA)
            sb.set_size(0)
            sb.add_uint8(buildcfg::goarm.version as uint8)
            let goarmsoftfp = ctxt.loader.lookup_or_create_sym("runtime.goarmsoftfp", 0)
            let mutable sb2 = ctxt.loader.make_symbol_updater(goarmsoftfp)
            sb2.set_type(sym::SNOPTRDATA)
            sb2.set_size(0)
            if buildcfg::goarm.soft_float {
                sb2.add_uint8(1)
            } else {
                sb2.add_uint8(0)
            }
        }
        let mem_profile = ctxt.loader.lookup("runtime.memProfileInternal", abi_internal_ver)
        if mem_profile != 0 and not ctxt.loader.attr_reachable(mem_profile) and not ctxt.dynlinking_go() {
            let mem_prof_sym = ctxt.loader.lookup_or_create_sym("runtime.disableMemoryProfiling", 0)
            let mutable sb = ctxt.loader.make_symbol_updater(mem_prof_sym)
            sb.set_type(sym::SNOPTRDATA)
            sb.set_size(0)
            sb.add_uint8(1)
        }
    } else {
        moduledata = ctxt.loader.lookup_or_create_sym("local.moduledata", 0)
        mdsb = ctxt.loader.make_symbol_updater(moduledata)
        ctxt.loader.set_attr_local(moduledata, true)
    }
    mdsb.set_type(sym::SMODULEDATA)
    ctxt.loader.set_attr_reachable(moduledata, true)
    ctxt.moduledata = moduledata
    if ctxt.target.arch == sys::arch386 and ctxt.target.head_type != objabi::HWINDOWS {
        if (ctxt.target.build_mode == BUILD_MODE_C_ARCHIVE and ctxt.target.is_elf) or ctxt.target.build_mode == BUILD_MODE_C_SHARED or ctxt.target.build_mode == BUILD_MODE_PIE or ctxt.dynlinking_go() {
            let got = ctxt.loader.lookup_or_create_sym("_GLOBAL_OFFSET_TABLE_", 0)
            let mutable sb = ctxt.loader.make_symbol_updater(got)
            sb.set_type(sym::SDYNIMPORT)
            ctxt.loader.set_attr_reachable(got, true)
        }
    }
    ctxt.library = postorder(ctxt.library)
    let mutable intlibs = []
    for lib in ctxt.library {
        intlibs = intlibs.appending(is_runtime_dep_pkg(lib.pkg))
    }
    ctxt.textp = ctxt.loader.assign_text_symbol_order(ctxt.library, intlibs, ctxt.textp)
}

// Link.mangle_type_sym shortens the names of symbols that represent Go types
// if they are visible in the symbol table.
// As the names of these symbols are derived from the string of
// the type, they can run to many kilobytes long. So we shorten
// them using a SHA-1 when the name appears in the final binary.
// This also removes characters that upset external linkers.
// These are the symbols that begin with the prefix 'type.' and
// contain run-time type information used by the runtime and reflect
// packages. All Go binaries contain these symbols, but only
// those programs loaded dynamically in multiple parts need these
// symbols to have entries in the symbol table.
function (mutable ctxt: &Link).mangle_type_sym() {
    if ctxt.target.build_mode != BUILD_MODE_SHARED and not ctxt.target.link_shared and ctxt.target.build_mode != BUILD_MODE_PLUGIN and not ctxt.can_use_plugins() {
        return
    }
    let mutable ldr = ctxt.loader
    {
        let mutable s = 1 as loader::Sym
        while s < ldr.n_sym() as loader::Sym {
            if not ldr.attr_reachable(s) and not ctxt.target.link_shared {
                s += 1
                continue
            }
            let name = ldr.sym_name(s)
            let new_name = type_symbol_mangle(name)
            if new_name != name {
                ldr.set_sym_extname(s, new_name)
                let dup = ldr.lookup(new_name, ldr.sym_version(s))
                if dup != 0 {
                    let st = ldr.sym_type(s)
                    let dt = ldr.sym_type(dup)
                    if st == sym::SXXX and dt != sym::SXXX {
                        ldr.copy_sym(dup, s)
                    }
                }
            }
            s += 1
        }
    }
}

// type_symbol_mangle mangles the given symbol name into something shorter.
// Keep the type:. prefix, which parts of the linker (like the
// DWARF generator) know means the symbol is not decodable.
// Leave type:runtime. symbols alone, because other parts of
// the linker manipulates them.
function type_symbol_mangle(name: string) -> string {
    let is_type = strings::has_prefix(name, "type:")
    if not is_type and not strings::contains(name, "@") {
        return name
    }
    if strings::has_prefix(name, "type:runtime.") {
        return name
    }
    if strings::has_prefix(name, "go:string.") {
        return name
    }
    if name.length() <= 14 and not strings::contains(name, "@") {
        return name
    }
    if is_type {
        let hb = hash::sum32(name[5..] as [byte])
        let mutable prefix = "type:"
        if name[5] == '.' {
            prefix = "type:."
        }
        return prefix + base64::std_encoding.encode_to_string(hb[..<6])
    }
    let i = strings::index_byte(name, '[')
    let mutable j = strings::last_index_byte(name, ']')
    if j == -1 or j <= i {
        j = name.length()
    }
    let hb = hash::sum32(name[i + 1..<j] as [byte])
    return name[..<i + 1] + base64::std_encoding.encode_to_string(hb[..<6]) + name[j..]
}

// look for the next file in an archive.
// adapted from libmach.
function nextar(mutable bp: &bio::Reader, mutable off: int64, mutable a: &ArHdr) -> int64 {
    if off & 1 != 0 {
        off += 1
    }
    bp.must_seek(off, 0)
    let buf: [byte; 60] = ([byte; 60])::zero()
    {
        let (n, err) = io::read_full(bp, buf[..])
        if err != nil {
            if n == 0 and err != io::eof {
                return -1
            }
            return 0
        }
    }
    a.name = artrim(buf[0..<16])
    a.date = artrim(buf[16..<28])
    a.uid = artrim(buf[28..<34])
    a.gid = artrim(buf[34..<40])
    a.mode = artrim(buf[40..<48])
    a.size = artrim(buf[48..<58])
    a.fmag = artrim(buf[58..<60])
    let mutable arsize = atolwhex(a.size)
    if arsize & 1 != 0 {
        arsize += 1
    }
    return arsize + SAR_HDR
}

function loadobjfile(mutable ctxt: &Link, lib: &sym::Library) {
    let pkg = objabi::path_to_prefix(lib.pkg)
    if ctxt.debugvlog > 1 {
        ctxt.logf("ldobj: %s (%s)\n", lib.file, pkg)
    }
    let (mutable f, err) = bio::open(lib.file)
    if err != nil {
        exitf("cannot open file %s: %v", lib.file, err)
    }
    defer f.close()
    defer function() {
        if pkg == "main" and not lib.main {
            exitf("%s: not package main", lib.file)
        }
    }()
    {
        let mutable i = 0
        while i < ARMAG.length() {
            {
                let (c, err) = f.reader.read_byte()
                if err == nil and c == ARMAG[i] {
                    i += 1
                    continue
                }
            }
            let l = f.must_seek(0, 2)
            f.must_seek(0, 0)
            ldobj(ctxt, f, lib, l, lib.file, lib.file)
            return
            i += 1
        }
    }
    let mutable arhdr = ArHdr {}
    let mutable off = f.offset()
    loop {
        let mutable l = nextar(f, off, &arhdr)
        if l == 0 {
            break
        }
        if l < 0 {
            exitf("%s: malformed archive", lib.file)
        }
        off += l
        if arhdr.name == PKGDEF {
            continue
        }
        if arhdr.name == "dynimportfail" {
            dynimportfail = dynimportfail.appending(lib.pkg)
        }
        if arhdr.name == "preferlinkext" {
            if ctxt.target.link_mode == LINK_AUTO {
                preferlinkext = preferlinkext.appending(lib.pkg)
            }
        }
        if arhdr.name.length() < 16 {
            {
                let ext = filepath::ext(arhdr.name)
                if ext != ".o" and ext != ".syso" {
                    continue
                }
            }
        }
        let pname = fmt::sprintf("%s(%s)", lib.file, arhdr.name)
        l = atolwhex(arhdr.size)
        ldobj(ctxt, f, lib, l, pname, lib.file)
    }
}

export struct Hostobj {
    ld: (&Link, &bio::Reader, string, int64, string) -> unit,
    pkg: string,
    pn: string,
    file: string,
    off: int64,
    length: int64,
}

let mutable hostobj: [Hostobj] = nil

// These packages can use internal linking mode.
// Others trigger external mode.
let internalpkg = [
    "crypto/internal/boring", "crypto/internal/boring/syso", "crypto/x509", "net", "os/user",
    "runtime/cgo", "runtime/race", "runtime/race/internal/amd64v1",
    "runtime/race/internal/amd64v3", "runtime/msan", "runtime/asan"
]

function ldhostobj(ld: (&Link, &bio::Reader, string, int64, string) -> unit, head_type: objabi::HeadType, mutable f: &bio::Reader, pkg: string, length: int64, pn: string, file: string) -> &Hostobj {
    let mutable isinternal = false
    for intpkg in internalpkg {
        if pkg == intpkg {
            isinternal = true
            break
        }
    }
    if head_type == objabi::HDRAGONFLY {
        if pkg == "net" or pkg == "os/user" {
            isinternal = false
        }
    }
    if not isinternal {
        externalobj = true
    }
    hostobj = hostobj.appending(Hostobj {})
    let mutable h = &hostobj[hostobj.length() - 1]
    h.ld = ld
    h.pkg = pkg
    h.pn = pn
    h.file = file
    h.off = f.offset()
    h.length = length
    return h
}

function hostobjs(ctxt: &Link) {
    if ctxt.target.link_mode != LINK_INTERNAL {
        return
    }
    let mutable h: &Hostobj = nil
    {
        let mutable i = 0
        while i < hostobj.length() {
            h = &hostobj[i]
            let (mutable f, err) = bio::open(h.file)
            if err != nil {
                exitf("cannot reopen %s: %v", h.pn, err)
            }
            f.must_seek(h.off, 0)
            if h.ld == nil {
                errorf("%s: unrecognized object file format", h.pn)
                i += 1
                continue
            }
            h.ld(ctxt, f, h.pkg, h.length, h.pn)
            if *flag_capture_host_objs != "" {
                capture_host_obj(h)
            }
            f.close()
            i += 1
        }
    }
}

function hostlinksetup(mutable ctxt: &Link) {
    if ctxt.target.link_mode != LINK_EXTERNAL {
        return
    }
    debug_s = *flag_s
    *flag_s = false
    if *flag_tmpdir == "" {
        let (dir, err) = os::mkdir_temp("", "go-link-")
        if err != nil {
            log::fatal(err)
        }
        *flag_tmpdir = dir
        own_tmp_dir = true
        at_exit(function() {
            os::remove_all(*flag_tmpdir)
        })
    }
    {
        let err = ctxt.out.close()
        if err != nil {
            exitf("error closing output file")
        }
    }
    mayberemoveoutfile()
    let p = filepath::join(*flag_tmpdir, "go.o")
    {
        let err = ctxt.out.open(p)
        if err != nil {
            exitf("cannot create %s: %v", p, err)
        }
    }
}

// clean_time_stamps resets the timestamps for the specified list of
// existing files to the Unix epoch (1970-01-01 00:00:00 +0000 UTC).
// We take this step in order to help preserve reproducible builds;
// this seems to be primarily needed for external linking on Darwin
// with later versions of xcode, which (unfortunately) seem to want to
// incorporate object file times into the final output file's build
// ID. See issue 64947 for the unpleasant details.
function clean_time_stamps(files: [string]) {
    let epocht = time::unix(0, 0)
    for f in files {
        {
            let err = os::chtimes(f, epocht, epocht)
            if err != nil {
                exitf("cannot chtimes %s: %v", f, err)
            }
        }
    }
}

// Link.hostobj_copy creates a copy of the object files in hostobj in a
// temporary directory.
function (mutable ctxt: &Link).hostobj_copy() -> [string] {
    let mutable paths: [string] = nil
    let mutable wg = sync::WaitGroup {}
    let sema = Channel<struct {}>::new(runtime::num_cpu())
    for (i, h) in hostobj {
        let h = h
        let dst = filepath::join(*flag_tmpdir, fmt::sprintf("%06d.o", i))
        paths = paths.appending(dst)
        if ctxt.debugvlog != 0 {
            ctxt.logf("host obj copy: %s from pkg %s -> %s\n", h.pn, h.pkg, dst)
        }
        wg.add(1)
        concurrently { function() {
            sema.send(struct {})
            defer function() {
                sema.receive()
                wg.done()
            }()
            let (mutable f, mutable err) = os::open(h.file)
            if err != nil {
                exitf("cannot reopen %s: %v", h.pn, err)
            }
            defer f.close()
            {
                let (_, err) = f.seek(h.off, 0)
                if err != nil {
                    exitf("cannot seek %s: %v", h.pn, err)
                }
            }
            let mutable w: &os::File = nil
            (w, err) = os::create(dst)
            if err != nil {
                exitf("cannot create %s: %v", dst, err)
            }
            {
                let (_, err) = io::copy_n(w, f, h.length)
                if err != nil {
                    exitf("cannot write %s: %v", dst, err)
                }
            }
            {
                let err = w.close()
                if err != nil {
                    exitf("cannot close %s: %v", dst, err)
                }
            }
        }() }
    }
    wg.wait()
    return paths
}

// write_gdb_linker_script creates gcc linker script file in temp
// directory. writeGDBLinkerScript returns created file path.
// The script is used to work around gcc bug
// (see https://golang.org/issue/20183 for details).
function write_gdb_linker_script() -> string {
    let name = "fix_debug_gdb_scripts.ld"
    let path = filepath::join(*flag_tmpdir, name)
    let src = "SECTIONS\n{\n  .debug_gdb_scripts BLOCK(__section_alignment__) (NOLOAD) :\n  {\n    *(.debug_gdb_scripts)\n  }\n}\nINSERT AFTER .debug_types;\n"
    let err = os::write_file(path, src as [byte], 0o666)
    if err != nil {
        errorf("WriteFile %s failed: %v", name, err)
    }
    return path
}

type MachoUpdateFunc = (&Link, &os::File, &macho::File, string) -> Error

// Link.archive builds a .a archive from the hostobj object files.
function (mutable ctxt: &Link).archive() {
    if ctxt.target.build_mode != BUILD_MODE_C_ARCHIVE {
        return
    }
    exit_if_errors()
    if *flag_extar == "" {
        const PRINT_PROG_NAME = "--print-prog-name=ar"
        let cc = ctxt.extld()
        *flag_extar = "ar"
        if linker_flag_supported(ctxt.target.arch, cc[0], "", PRINT_PROG_NAME) {
            *flag_extar = ctxt.find_ext_link_tool("ar")
        }
    }
    mayberemoveoutfile()
    {
        let err = ctxt.out.close()
        if err != nil {
            exitf("error closing %v", *flag_outfile)
        }
    }
    let mutable argv = [*flag_extar, "-q", "-c", "-s"]
    if ctxt.target.head_type == objabi::HAIX {
        argv = argv.appending("-X64")
    }
    let godotopath = filepath::join(*flag_tmpdir, "go.o")
    clean_time_stamps([godotopath])
    let host_obj_copy_paths = ctxt.hostobj_copy()
    clean_time_stamps(host_obj_copy_paths)
    argv = argv.appending(*flag_outfile)
    argv = argv.appending(godotopath)
    argv = argv.extend(host_obj_copy_paths)
    if ctxt.debugvlog != 0 {
        ctxt.logf("archive: %s\n", strings::join(argv, " "))
    }
    if SYSCALL_EXEC_SUPPORTED and not own_tmp_dir {
        run_at_exit_funcs()
        ctxt.exec_archive(argv)
        panic("should not get here")
    }
    {
        let (out, err) = exec::command(argv[0], argv[1..]...).combined_output()
        if err != nil {
            exitf("running %s failed: %v\n%s", argv[0], err, out)
        }
    }
}

function (mutable ctxt: &Link).hostlink() {
    if ctxt.target.link_mode != LINK_EXTERNAL or nerrors > 0 {
        return
    }
    if ctxt.target.build_mode == BUILD_MODE_C_ARCHIVE {
        return
    }
    let mutable argv: [string] = nil
    argv = argv.extend(ctxt.extld())
    argv = argv.extend(hostlink_arch_args(ctxt.target.arch))
    if *flag_s or debug_s {
        if ctxt.target.head_type == objabi::HDARWIN {
        } else {
            argv = argv.appending("-s")
        }
    } else if *flag_w {
        if not ctxt.target.is_aix() and not ctxt.target.is_solaris() {
            argv = argv.appending("-Wl,-S")
        }
    }
    let combine_dwarf = ctxt.target.is_darwin() and not (*flag_w) and macho_platform == PLATFORM_MACOS
    let mutable is_msvc: boolean = false
    let mutable is_lld: boolean = false
    let mutable wl_prefix = "-Wl,--"
    when ctxt.target.head_type is {
        objabi::HDARWIN => {
            if combine_dwarf {
                argv = argv.appending("-Wl,-headerpad,1144")
            }
            if ctxt.dynlinking_go() and buildcfg::goos != "ios" {
                argv = argv.appending_all(["-Wl,-flat_namespace", "-Wl,-bind_at_load"])
                if combine_dwarf and linker_flag_supported(ctxt.target.arch, argv[0], "", "-Wl,-no_fixup_chains") {
                    argv = argv.appending("-Wl,-no_fixup_chains")
                }
            }
            if not combine_dwarf {
                argv = argv.appending("-Wl,-S")
                if debug_s {
                    argv = argv.appending("-Wl,-x")
                }
            }
            if *flag_race {
                argv = argv.appending("-Wl,-U,__dyld_get_dyld_header")
            }
            if *flag_host_buildid == "none" {
                argv = argv.appending("-Wl,-no_uuid")
            }
        }
        objabi::HOPENBSD => {
            argv = argv.appending("-pthread")
            if ctxt.target.build_mode != BUILD_MODE_PIE {
                argv = argv.appending("-Wl,-nopie")
            }
            if linker_flag_supported(ctxt.target.arch, argv[0], "", "-Wl,-z,nobtcfi") {
                argv = argv.appending("-Wl,-z,nobtcfi")
            }
            if ctxt.target.arch.in_family(sys::ARM64) {
                argv = argv.appending("-Wl,--no-execute-only")
            }
        }
        objabi::HWINDOWS => {
            is_msvc = ctxt.is_msvc()
            is_lld = ctxt.is_lld()
            if is_msvc {
                wl_prefix = "-Wl,-"
            }
            if windowsgui {
                argv = argv.appending("-mwindows")
            } else {
                argv = argv.appending("-mconsole")
            }
            argv = argv.appending(wl_prefix + "tsaware")
            argv = argv.appending(wl_prefix + "nxcompat")
            if not is_msvc {
                let mutable pe_major_version = PE_MINIMUM_TARGET_MAJOR_VERSION
                let mutable pe_minor_version = PE_MINIMUM_TARGET_MINOR_VERSION
                if pe_major_version >= 10 and not is_lld and not pe_has_load_config_directory_support(ctxt.target.arch, argv[0]) {
                    pe_major_version = 6
                    pe_minor_version = 1
                }
                argv = argv.appending(fmt::sprintf("-Wl,--major-os-version=%d", pe_major_version))
                argv = argv.appending(fmt::sprintf("-Wl,--minor-os-version=%d", pe_minor_version))
                argv = argv.appending(fmt::sprintf("-Wl,--major-subsystem-version=%d", pe_major_version))
                argv = argv.appending(fmt::sprintf("-Wl,--minor-subsystem-version=%d", pe_minor_version))
            }
        }
        objabi::HAIX => {
            argv = argv.appending("-pthread")
            argv = argv.appending("-Wl,-bnoobjreorder")
            argv = argv.appending("-mcmodel=large")
            argv = argv.appending("-Wl,-bbigtoc")
        }
    }
    if ctxt.target.is_ppc64() and ctxt.target.is_elf() and buildcfg::goppc64 >= 10 {
        if not linker_flag_supported(ctxt.target.arch, argv[0], "", "-mcpu=power10") {
            exitf("The external toolchain does not support -mcpu=power10. " + " This is required to externally link GOPPC64 >= power10")
        }
    }
    let add_asl_rargs = function(mutable argv: [string], val: boolean) -> [string] {
        let mutable dbopt: string = ""
        let mutable heopt: string = ""
        let dbon = wl_prefix + "dynamicbase"
        let mutable heon = wl_prefix + "high-entropy-va"
        let mutable dboff = wl_prefix + "disable-dynamicbase"
        let mutable heoff = wl_prefix + "disable-high-entropy-va"
        if is_msvc {
            heon = wl_prefix + "highentropyva"
            heoff = wl_prefix + "highentropyva:no"
            dboff = wl_prefix + "dynamicbase:no"
        }
        if val {
            dbopt = dbon
            heopt = heon
        } else {
            let newer = linker_flag_supported(ctxt.target.arch, argv[0], "", dboff)
            if newer {
                dbopt = dboff
                heopt = heoff
            } else {
                dbopt = ""
                heopt = ""
            }
        }
        if dbopt != "" {
            argv = argv.appending(dbopt)
        }
        if ctxt.target.arch.ptr_size >= 8 and heopt != "" {
            argv = argv.appending(heopt)
        }
        return argv
    }
    when ctxt.target.build_mode is {
        BUILD_MODE_EXE => {
            if ctxt.target.head_type == objabi::HDARWIN {
                if macho_platform == PLATFORM_MACOS and ctxt.target.is_amd64() {
                    argv = argv.appending("-Wl,-no_pie")
                }
            }
            if *flag_race and ctxt.target.head_type == objabi::HWINDOWS {
                argv = add_asl_rargs(argv, false)
            }
        }
        BUILD_MODE_PIE => {
            when ctxt.target.head_type is {
                objabi::HDARWIN | objabi::HAIX => {
                }
                objabi::HWINDOWS => {
                    if *flag_aslr and *flag_race {
                        *flag_aslr = false
                    }
                    argv = add_asl_rargs(argv, *flag_aslr)
                }
                _ => {
                    if ctxt.target.use_relro() {
                        argv = argv.appending("-Wl,-z,relro")
                    }
                    argv = argv.appending("-pie")
                }
            }
        }
        BUILD_MODE_C_SHARED => {
            if ctxt.target.head_type == objabi::HDARWIN {
                argv = argv.appending("-dynamiclib")
            } else {
                if ctxt.target.use_relro() {
                    argv = argv.appending("-Wl,-z,relro")
                }
                argv = argv.appending("-shared")
                if ctxt.target.head_type == objabi::HWINDOWS {
                    argv = add_asl_rargs(argv, *flag_aslr)
                } else {
                    argv = argv.appending("-Wl,-z,nodelete")
                    argv = argv.appending("-Wl,-Bsymbolic")
                }
            }
        }
        BUILD_MODE_SHARED => {
            if ctxt.target.use_relro() {
                argv = argv.appending("-Wl,-z,relro")
            }
            argv = argv.appending("-shared")
        }
        BUILD_MODE_PLUGIN => {
            if ctxt.target.head_type == objabi::HDARWIN {
                argv = argv.appending("-dynamiclib")
            } else {
                if ctxt.target.use_relro() {
                    argv = argv.appending("-Wl,-z,relro")
                }
                argv = argv.appending("-shared")
            }
        }
    }
    let mutable alt_linker: string = ""
    if ctxt.target.is_elf and (ctxt.dynlinking_go() or *flag_bind_now) {
        argv = argv.appending("-Wl,-z,now")
    }
    if ctxt.target.is_elf and ctxt.dynlinking_go() {
        argv = argv.appending("-Wl,-z,nocopyreloc")
        if buildcfg::goos == "android" {
            alt_linker = "lld"
        }
        if ctxt.target.arch.in_family(sys::ARM64) and buildcfg::goos == "linux" {
            let mutable use_gold = false
            let name = flag_extld[0]
            let mutable args = flag_extld[1..]
            args = args.appending("-Wl,--version")
            let mutable cmd = exec::command(name, args...)
            {
                let (out, err) = cmd.combined_output()
                if err == nil {
                    for line in strings::lines(out as string) {
                        if not strings::has_prefix(line, "GNU ld ") {
                            continue
                        }
                        let fields = strings::fields(line["GNU ld ".length()..])
                        let mutable major: integer = 0
                        let mutable minor: integer = 0
                        {
                            let (ret, err) = fmt::sscanf(fields[fields.length() - 1], "%d.%d", &major, &minor)
                            if ret == 2 and err == nil {
                                if major == 2 and minor <= 35 {
                                    use_gold = true
                                }
                                break
                            }
                        }
                    }
                }
            }
            if use_gold {
                alt_linker = "gold"
                args = flag_extld[1..]
                args = args.appending_all(["-fuse-ld=gold", "-Wl,--version"])
                cmd = exec::command(name, args...)
                {
                    let (out, err) = cmd.combined_output()
                    if err == nil {
                        if not bytes::contains(out, "GNU gold" as [byte]) {
                            log::fatalf("ARM64 external linker must be ld>=2.36 or gold (issue #15696, 22040), but is not: %s", out)
                        }
                    }
                }
            }
        }
    }
    if ctxt.target.arch.family == sys::ARM64 and buildcfg::goos == "freebsd" {
        alt_linker = "bfd"
        let name = flag_extld[0]
        let mutable args = flag_extld[1..]
        args = args.appending_all(["-fuse-ld=bfd", "-Wl,--version"])
        let mutable cmd = exec::command(name, args...)
        {
            let (out, err) = cmd.combined_output()
            if err == nil {
                if not bytes::contains(out, "GNU ld" as [byte]) {
                    log::fatalf("ARM64 external linker must be ld.bfd (issue #35197), please install devel/binutils")
                }
            }
        }
    }
    if alt_linker != "" {
        argv = argv.appending("-fuse-ld=" + alt_linker)
    }
    if ctxt.target.is_elf and linker_flag_supported(ctxt.target.arch, argv[0], "", "-Wl,--build-id=0x1234567890abcdef") {
        if buildinfo.length() > 0 {
            argv = argv.appending(fmt::sprintf("-Wl,--build-id=0x%x", buildinfo))
        } else if *flag_host_buildid == "none" {
            argv = argv.appending("-Wl,--build-id=none")
        }
    }
    let mutable outopt = *flag_outfile
    if buildcfg::goos == "windows" and runtime::GOOS == "windows" and filepath::ext(outopt) == "" {
        outopt += "."
    }
    argv = argv.appending("-o")
    argv = argv.appending(outopt)
    if rpath.val != "" {
        argv = argv.appending(fmt::sprintf("-Wl,-rpath,%s", rpath.val))
    }
    if *flag_interpreter != "" {
        if strings::contains(*flag_interpreter, ",") {
            exitf("invalid dynamic linker path %q", *flag_interpreter)
        }
        argv = argv.appending(fmt::sprintf("-Wl,--dynamic-linker=%s", *flag_interpreter))
    }
    when {
        ctxt.target.is_elf => {
            if ctxt.dynlinking_go() or ctxt.target.build_mode == BUILD_MODE_C_SHARED or not linker_flag_supported(ctxt.target.arch, argv[0], alt_linker, "-Wl,--export-dynamic-symbol=main") {
                argv = argv.appending("-rdynamic")
            } else {
                let mutable exports: [string] = nil
                ctxt.loader.for_all_cgo_export_dynamic(function(s: loader::Sym) {
                    let extname = ctxt.loader.sym_extname(s)
                    if strings::contains(extname, ",") {
                        exitf("invalid exported symbol name %q", extname)
                    }
                    exports = exports.appending("-Wl,--export-dynamic-symbol=" + extname)
                })
                sort::strings(exports)
                argv = argv.extend(exports)
            }
        }
        ctxt.target.is_aix() => {
            let file_name = xcoff_create_export_file(ctxt)
            argv = argv.appending("-Wl,-bE:" + file_name)
        }
        ctxt.target.is_windows() and not slices::contains(flag_extldflags, wl_prefix + "export-all-symbols") => {
            let file_name = pe_create_export_file(ctxt, filepath::base(outopt))
            let mutable prefix = ""
            if is_msvc {
                prefix = "-Wl,-def:"
            }
            argv = argv.appending(prefix + file_name)
        }
    }
    const UNUSED_ARGUMENTS = "-Qunused-arguments"
    if linker_flag_supported(ctxt.target.arch, argv[0], alt_linker, UNUSED_ARGUMENTS) {
        argv = argv.appending(UNUSED_ARGUMENTS)
    }
    if ctxt.target.is_windows() {
        // Suppress generation of the PE file header timestamp,
        // so as to avoid spurious build ID differences between
        // linked binaries that are otherwise identical other than
        // the date/time they were linked.
        const NO_TIME_STAMP = "-Wl,--no-insert-timestamp"
        if linker_flag_supported(ctxt.target.arch, argv[0], alt_linker, NO_TIME_STAMP) {
            argv = argv.appending(NO_TIME_STAMP)
        }
    }
    const COMPRESS_DWARF = "-Wl,--compress-debug-sections=zlib"
    if ctxt.compress_dwarf and linker_flag_supported(ctxt.target.arch, argv[0], alt_linker, COMPRESS_DWARF) {
        argv = argv.appending(COMPRESS_DWARF)
    }
    let host_obj_copy_paths = ctxt.hostobj_copy()
    clean_time_stamps(host_obj_copy_paths)
    let godotopath = filepath::join(*flag_tmpdir, "go.o")
    clean_time_stamps([godotopath])
    argv = argv.appending(godotopath)
    argv = argv.extend(host_obj_copy_paths)
    if ctxt.target.head_type == objabi::HAIX {
        argv = argv.appending("-nostartfiles")
        argv = argv.appending("/lib/crt0_64.o")
        let extld = ctxt.extld()
        let name = extld[0]
        let args = extld[1..]
        let get_path_file = function(file: string) -> string {
            let args = args.appending_all(["-maix64", "--print-file-name=" + file])
            let (out, err) = exec::command(name, args...).combined_output()
            if err != nil {
                log::fatalf("running %s failed: %v\n%s", extld, err, out)
            }
            return strings::trim(out as string, "\n")
        }
        let mutable crtcxa = get_path_file("crtcxa_64.o")
        if not filepath::is_abs(crtcxa) {
            crtcxa = get_path_file("crtcxa.o")
        }
        let mutable crtdbase = get_path_file("crtdbase_64.o")
        if not filepath::is_abs(crtdbase) {
            crtdbase = get_path_file("crtdbase.o")
        }
        argv = argv.appending(crtcxa)
        argv = argv.appending(crtdbase)
    }
    if ctxt.target.link_shared {
        let mutable seen_dirs = ({string: boolean})::new()
        let mutable seen_libs = ({string: boolean})::new()
        let addshlib = function(path: string) {
            let (dir, mutable base) = filepath::split(path)
            if not seen_dirs[dir] {
                argv = argv.appending("-L" + dir)
                if not rpath.set_field {
                    argv = argv.appending("-Wl,-rpath=" + dir)
                }
                seen_dirs[dir] = true
            }
            base = strings::trim_suffix(base, ".so")
            base = strings::trim_prefix(base, "lib")
            if not seen_libs[base] {
                argv = argv.appending("-l" + base)
                seen_libs[base] = true
            }
        }
        for shlib in ctxt.shlibs {
            addshlib(shlib.path)
            for dep in shlib.deps {
                if dep == "" {
                    continue
                }
                let libpath = findshlib(ctxt, dep)
                if libpath != "" {
                    addshlib(libpath)
                }
            }
        }
    }
    let check_static = function(arg: string) {
        if ctxt.target.is_elf and arg == "-static" {
            for i in 0..<argv.length() {
                if argv[i] == "-rdynamic" or strings::has_prefix(argv[i], "-Wl,--dynamic-linker=") {
                    argv[i] = "-static"
                }
            }
        }
    }
    for p in ldflag {
        argv = argv.appending(p)
        check_static(p)
    }
    if ctxt.target.build_mode == BUILD_MODE_EXE and not ctxt.target.link_shared and not (ctxt.target.is_darwin() and ctxt.target.is_arm64()) {
        for nopie in ["-no-pie", "-nopie"] {
            if linker_flag_supported(ctxt.target.arch, argv[0], alt_linker, nopie) {
                argv = argv.appending(nopie)
                break
            }
        }
    }
    for p in flag_extldflags {
        argv = argv.appending(p)
        check_static(p)
    }
    if ctxt.target.head_type == objabi::HWINDOWS {
        if not is_lld {
            let p = write_gdb_linker_script()
            argv = argv.appending("-Wl,-T," + p)
        }
        if *flag_race {
            if is_msvc or ctxt.find_lib_path("libsynchronization.a") != "libsynchronization.a" {
                argv = argv.appending("-lsynchronization")
            }
        }
        if not is_msvc {
            argv = argv.appending_all(["-Wl,--start-group", "-lmingwex", "-lmingw32", "-Wl,--end-group"])
        }
        argv = argv.extend(peimporteddlls())
    }
    argv = ctxt.pass_long_args_in_response_file(argv, alt_linker)
    if ctxt.debugvlog != 0 {
        ctxt.logf("host link:")
        for v in argv {
            ctxt.logf(" %q", v)
        }
        ctxt.logf("\n")
    }
    let mutable cmd = exec::command(argv[0], argv[1..]...)
    let (mutable out, err) = cmd.combined_output()
    if err != nil {
        exitf("running %s failed: %v\n%s\n%s", argv[0], err, cmd, out)
    }
    let mutable save: [[byte]] = nil
    let mutable skip_lines: integer = 0
    for line in bytes::split_after(out, "\n" as [byte]) {
        if bytes::contains(line, "ld: warning: text-based stub file" as [byte]) {
            continue
        }
        if skip_lines > 0 {
            skip_lines -= 1
            continue
        }
        if bytes::contains(line, "ld: 0711-783" as [byte]) {
            skip_lines = 2
            continue
        }
        save = save.appending(line)
    }
    out = bytes::join(save, nil)
    if out.length() > 0 {
        if ctxt.target.is_darwin() and ctxt.target.is_amd64() {
            const NO_PIE_WARNING = "ld: warning: -no_pie is deprecated when targeting new OS versions\n"
            {
                let i = bytes::index(out, NO_PIE_WARNING as [byte])
                if i >= 0 {
                    out = out[..<i].extend(out[i + NO_PIE_WARNING.length()..])
                }
            }
        }
        if ctxt.target.is_darwin() {
            const BIND_AT_LOAD_WARNING = "ld: warning: -bind_at_load is deprecated on macOS\n"
            {
                let i = bytes::index(out, BIND_AT_LOAD_WARNING as [byte])
                if i >= 0 {
                    out = out[..<i].extend(out[i + BIND_AT_LOAD_WARNING.length()..])
                }
            }
        }
        ctxt.logf("%s", out)
    }
    let update_macho_out_file = function(op: string, update_func: MachoUpdateFunc) {
        let rewritten_output = *flag_outfile + "~"
        let (mutable exef, mutable err) = os::open(*flag_outfile)
        if err != nil {
            exitf("%s: %s failed: %v", os::args[0], op, err)
        }
        defer exef.close()
        let mutable exem: &macho::File = nil
        (exem, err) = macho::new_file(exef)
        if err != nil {
            exitf("%s: parsing Mach-O header failed: %v", os::args[0], err)
        }
        {
            let err = update_func(ctxt, exef, exem, rewritten_output)
            if err != nil {
                exitf("%s: %s failed: %v", os::args[0], op, err)
            }
        }
        os::remove(*flag_outfile)
        {
            let err = os::rename(rewritten_output, *flag_outfile)
            if err != nil {
                exitf("%s: %v", os::args[0], err)
            }
        }
    }
    let mutable uuid_updated = false
    if combine_dwarf {
        let dsymutil_cmd = ctxt.find_ext_link_tool("dsymutil")
        let strip_cmd = ctxt.find_ext_link_tool("strip")
        let dsym = filepath::join(*flag_tmpdir, "go.dwarf")
        let mutable cmd = exec::command(dsymutil_cmd, "-f", *flag_outfile, "-o", dsym)
        let dsym_dir = filepath::join(*flag_tmpdir, "dsymutil")
        let err = os::mkdir_all(dsym_dir, 0o777)
        if err != nil {
            exitf("fail to create temp dir: %v", err)
        }
        cmd.env = os::environ().appending("DSYMUTIL_REPRODUCER_PATH=" + dsym_dir)
        if ctxt.debugvlog != 0 {
            ctxt.logf("host link dsymutil:")
            for v in cmd.args {
                ctxt.logf(" %q", v)
            }
            ctxt.logf("\n")
        }
        {
            let (out, err) = cmd.combined_output()
            if err != nil {
                exitf("%s: running dsymutil failed: %v\n%s\n%s", os::args[0], err, cmd, out)
            }
        }
        let mutable strip_args = ["-S"]
        if debug_s {
            strip_args = strip_args.appending("-x")
        }
        strip_args = strip_args.appending(*flag_outfile)
        if ctxt.debugvlog != 0 {
            ctxt.logf("host link strip: %q", strip_cmd)
            for v in strip_args {
                ctxt.logf(" %q", v)
            }
            ctxt.logf("\n")
        }
        cmd = exec::command(strip_cmd, strip_args...)
        {
            let (out, err) = cmd.combined_output()
            if err != nil {
                exitf("%s: running strip failed: %v\n%s\n%s", os::args[0], err, cmd, out)
            }
        }
        {
            let (_, err) = os::stat(dsym)
            if err == nil {
                update_macho_out_file("combining dwarf", function(ctxt: &Link, exef: &os::File, exem: &macho::File, outexe: string) -> Error {
                    return macho_combine_dwarf(ctxt, exef, exem, dsym, outexe)
                })
                uuid_updated = true
            }
        }
    }
    if ctxt.target.is_darwin() and not uuid_updated and buildinfo.length() > 0 {
        update_macho_out_file("rewriting uuid", function(ctxt: &Link, exef: &os::File, exem: &macho::File, outexe: string) -> Error {
            return macho_rewrite_uuid(ctxt, exef, exem, outexe)
        })
    }
    hostlinkfips(ctxt, *flag_outfile, *flag_fipso)
    if ctxt.need_code_sign() {
        let err = macho_code_sign(ctxt, *flag_outfile)
        if err != nil {
            exitf("%s: code signing failed: %v", os::args[0], err)
        }
    }
}

// Link.pass_long_args_in_response_file writes the arguments into a file if they
// are very long.
function (mutable ctxt: &Link).pass_long_args_in_response_file(argv: [string], alt_linker: string) -> [string] {
    let mutable c = 0
    for arg in argv {
        c += arg.length()
    }
    if c < sys::EXEC_ARG_LENGTH_LIMIT {
        return argv
    }
    let response = filepath::join(*flag_tmpdir, "response")
    {
        let err = os::write_file(response, nil, 0o644)
        if err != nil {
            log::fatalf("failed while testing response file: %v", err)
        }
    }
    if not linker_flag_supported(ctxt.target.arch, argv[0], alt_linker, "@" + response) {
        if ctxt.debugvlog != 0 {
            ctxt.logf("not using response file because linker does not support one")
        }
        return argv
    }
    let mutable buf = bytes::Buffer {}
    for arg in argv[1..] {
        fmt::fprintf(&buf, "%q\n", arg)
    }
    {
        let err = os::write_file(response, buf.bytes(), 0o644)
        if err != nil {
            log::fatalf("failed while writing response file: %v", err)
        }
    }
    if ctxt.debugvlog != 0 {
        ctxt.logf("response file %s contents:\n%s", response, buf.bytes())
    }
    return [argv[0], "@" + response]
}

let mutable create_trivial_c_once = sync::Once {}

function linker_flag_supported(arch: &sys::Arch, linker: string, alt_linker: string, flag: string) -> boolean {
    create_trivial_c_once.do(function() {
        let src = filepath::join(*flag_tmpdir, "trivial.c")
        {
            let err = os::write_file(src, "int main() { return 0; }" as [byte], 0o666)
            if err != nil {
                errorf("WriteFile trivial.c failed: %v", err)
            }
        }
    })
    let mutable flags = hostlink_arch_args(arch)
    let more_flags = trim_linker_argv(ldflag.extend(flag_extldflags))
    flags = flags.extend(more_flags)
    if alt_linker != "" {
        flags = flags.appending("-fuse-ld=" + alt_linker)
    }
    let trivial_path = filepath::join(*flag_tmpdir, "trivial.c")
    let out_path = filepath::join(*flag_tmpdir, "a.out")
    flags = flags.appending_all(["-o", out_path, flag, trivial_path])
    let mutable cmd = exec::command(linker, flags...)
    cmd.env = ["LC_ALL=C"].extend(os::environ())
    let (out, err) = cmd.combined_output()
    return err == nil and not bytes::contains(out, "unrecognized" as [byte]) and not bytes::contains(out, "unknown" as [byte])
}

// pe_has_load_config_directory_support checks whether the external linker
// populates the PE Load Configuration Directory data directory entry
// when it encounters a _load_config_used symbol.
// GNU ld gained this support in binutils 2.45. MSVC link.exe and
// LLVM lld-link have always supported it.
function pe_has_load_config_directory_support(arch: &sys::Arch, linker: string) -> boolean {
    let src = filepath::join(*flag_tmpdir, "loadcfg_test.c")
    {
        let err = os::write_file(src, "\n#ifdef _WIN64\ntypedef unsigned long long uintptr;\n#else\ntypedef unsigned long uintptr;\n#endif\nconst uintptr _load_config_used[2] = { sizeof(_load_config_used), 0 };\nint main() { return 0; }\n" as [byte], 0o666)
        if err != nil {
            return false
        }
    }
    let out_path = filepath::join(*flag_tmpdir, "loadcfg_test.exe")
    let mutable flags = hostlink_arch_args(arch)
    flags = flags.appending_all(["-o", out_path, src])
    let mutable cmd = exec::command(linker, flags...)
    cmd.env = ["LC_ALL=C"].extend(os::environ())
    {
        let err = cmd.run()
        if err != nil {
            return false
        }
    }
    let (mutable f, err) = pe::open(out_path)
    if err != nil {
        return false
    }
    defer f.close()
    when f.optional_header is {
        &pe::OptionalHeader64 as oh => {
            if pe::IMAGE_DIRECTORY_ENTRY_LOAD_CONFIG as integer < oh.data_directory.length() {
                return oh.data_directory[pe::IMAGE_DIRECTORY_ENTRY_LOAD_CONFIG].virtual_address != 0
            }
        }
        &pe::OptionalHeader32 as oh => {
            if pe::IMAGE_DIRECTORY_ENTRY_LOAD_CONFIG as integer < oh.data_directory.length() {
                return oh.data_directory[pe::IMAGE_DIRECTORY_ENTRY_LOAD_CONFIG].virtual_address != 0
            }
        }
    }
    return false
}

// trim_linker_argv returns a new copy of argv that does not include flags
// that are not relevant for testing whether some linker option works.
function trim_linker_argv(argv: [string]) -> [string] {
    let flags_with_next_arg_skip = ["-F", "-l", "-framework", "-Wl,-framework", "-Wl,-rpath", "-Wl,-undefined"]
    let flags_with_next_arg_keep = [
        "-B", "-L", "-arch", "-isysroot", "--sysroot", "-target", "--target", "-resource-dir",
        "-rtlib", "--rtlib", "-stdlib", "--stdlib", "-unwindlib", "--unwindlib"
    ]
    let prefixes_to_keep = [
        "-B", "-L", "-f", "-m", "-p", "-Wl,", "-arch", "-isysroot", "--sysroot", "-target",
        "--target", "-resource-dir", "-rtlib", "--rtlib", "-stdlib", "--stdlib", "-unwindlib",
        "--unwindlib", "-nostdlib++", "-nostdlib", "-nodefaultlibs", "-nostartfiles",
        "-nostdinc++", "-nostdinc", "-nobuiltininc"
    ]
    let mutable flags: [string] = nil
    let mutable keep = false
    let mutable skip = false
    for f in argv {
        if keep {
            flags = flags.appending(f)
            keep = false
        } else if skip {
            skip = false
        } else if f == "" or f[0] != '-' {
        } else if slices::contains(flags_with_next_arg_skip, f) {
            skip = true
        } else if slices::contains(flags_with_next_arg_keep, f) {
            flags = flags.appending(f)
            keep = true
        } else {
            for p in prefixes_to_keep {
                if strings::has_prefix(f, p) {
                    flags = flags.appending(f)
                    break
                }
            }
        }
    }
    return flags
}

// hostlink_arch_args returns arguments to pass to the external linker
// based on the architecture.
function hostlink_arch_args(arch: &sys::Arch) -> [string] {
    when arch.family is {
        sys::I386 => {
            return ["-m32"]
        }
        sys::AMD64 => {
            if buildcfg::goos == "darwin" {
                return ["-arch", "x86_64", "-m64"]
            }
            return ["-m64"]
        }
        sys::S390_X => {
            return ["-m64"]
        }
        sys::ARM => {
            return ["-marm"]
        }
        sys::ARM64 => {
            if buildcfg::goos == "darwin" {
                return ["-arch", "arm64"]
            }
        }
        sys::LOONG64 => {
            return ["-mabi=lp64d"]
        }
        sys::MIPS64 => {
            return ["-mabi=64"]
        }
        sys::MIPS => {
            return ["-mabi=32"]
        }
        sys::PPC64 => {
            if buildcfg::goos == "aix" {
                return ["-maix64"]
            } else {
                return ["-m64"]
            }
        }
    }
    return nil
}

let want_hdr = objabi::header_string()

// ldobj loads an input object. If it is a host object (an object
// compiled by a non-Go compiler) it returns the Hostobj pointer. If
// it is a Go object, it returns nil.
function ldobj(mutable ctxt: &Link, mutable f: &bio::Reader, mutable lib: &sym::Library, length: int64, pn: string, file: string) -> &Hostobj {
    let pkg = objabi::path_to_prefix(lib.pkg)
    let eof = f.offset() + length
    let start = f.offset()
    let mutable c1 = bgetc(f)
    let mutable c2 = bgetc(f)
    let mutable c3 = bgetc(f)
    let c4 = bgetc(f)
    f.must_seek(start, 0)
    let unit = &sym::CompilationUnit { lib: lib }
    lib.units = lib.units.appending(unit)
    let magic = ((c1 as uint32) << 24) | ((c2 as uint32) << 16) | ((c3 as uint32) << 8) | (c4 as uint32)
    if magic == 0x7f454c46 {
        let ldelf = function(mutable ctxt: &Link, f: &bio::Reader, pkg: string, length: int64, pn: string) {
            let (textp, flags, err) = loadelf::load(ctxt.loader, ctxt.target.arch, ctxt.inc_version(), f, pkg, length, pn, ehdr.flags)
            if err != nil {
                errorf("%v", err)
                return
            }
            ehdr.flags = flags
            ctxt.textp = ctxt.textp.extend(textp)
        }
        return ldhostobj(ldelf, ctxt.target.head_type, f, pkg, length, pn, file)
    }
    if magic & ~(1 as uint32) == 0xfeedface or magic & ~(0x01000000 as uint32) == 0xcefaedfe {
        let ldmacho = function(mutable ctxt: &Link, f: &bio::Reader, pkg: string, length: int64, pn: string) {
            let (textp, err) = loadmacho::load(ctxt.loader, ctxt.target.arch, ctxt.inc_version(), f, pkg, length, pn)
            if err != nil {
                errorf("%v", err)
                return
            }
            ctxt.textp = ctxt.textp.extend(textp)
        }
        return ldhostobj(ldmacho, ctxt.target.head_type, f, pkg, length, pn, file)
    }
    when (c1 << 8) | c2 is {
        0x4c01 | 0x6486 | 0xc401 | 0x64aa => {
            let ldpe = function(mutable ctxt: &Link, f: &bio::Reader, pkg: string, length: int64, pn: string) {
                let (ls, err) = loadpe::load(ctxt.loader, ctxt.target.arch, ctxt.inc_version(), f, pkg, length, pn)
                if err != nil {
                    errorf("%v", err)
                    return
                }
                if ls.resources.length() != 0 {
                    setpersrc(ctxt, ls.resources)
                }
                sehp.pdata = sehp.pdata.extend(ls.p_data)
                if ls.x_data != 0 {
                    sehp.xdata = sehp.xdata.appending(ls.x_data)
                }
                ctxt.textp = ctxt.textp.extend(ls.textp)
            }
            return ldhostobj(ldpe, ctxt.target.head_type, f, pkg, length, pn, file)
        }
    }
    if c1 == 0x01 and (c2 == 0xD7 or c2 == 0xF7) {
        let ldxcoff = function(mutable ctxt: &Link, f: &bio::Reader, pkg: string, length: int64, pn: string) {
            let (textp, err) = loadxcoff::load(ctxt.loader, ctxt.target.arch, ctxt.inc_version(), f, pkg, length, pn)
            if err != nil {
                errorf("%v", err)
                return
            }
            ctxt.textp = ctxt.textp.extend(textp)
        }
        return ldhostobj(ldxcoff, ctxt.target.head_type, f, pkg, length, pn, file)
    }
    if strings::has_suffix(file, ".syso") or strings::has_suffix(pn, ".syso") or strings::has_suffix(pn, ".syso)") {
        errorf("%s: unsupported object format in .syso file", pn)
        return nil
    }
    if c1 != 'g' or c2 != 'o' or c3 != ' ' or c4 != 'o' {
        unknown_obj_format = true
        return ldhostobj(nil, ctxt.target.head_type, f, pkg, length, pn, file)
    }
    let (line, err) = f.reader.read_string('\n')
    if err != nil {
        errorf("truncated object file: %s: %v", pn, err)
        return nil
    }
    if not strings::has_prefix(line, "go object ") {
        if strings::has_suffix(pn, ".go") {
            exitf("%s: uncompiled .go source file", pn)
            return nil
        }
        if line == ctxt.target.arch.name {
            errorf("%s: stale object file", pn)
            return nil
        }
        errorf("%s: not an object file: @%d %q", pn, start, line)
        return nil
    }
    if line != want_hdr and not (*flag_f) {
        errorf("%s: linked object header mismatch:\nhave %q\nwant %q\n", pn, line, want_hdr)
    }
    let import0 = f.offset()
    c1 = '\n'
    c2 = bgetc(f)
    c3 = bgetc(f)
    let mutable markers = 0
    loop {
        if c1 == '\n' {
            if markers % 2 == 0 and c2 == '!' and c3 == '\n' {
                break
            }
            if c2 == '$' and c3 == '$' {
                markers += 1
            }
        }
        c1 = c2
        c2 = c3
        c3 = bgetc(f)
        if c3 == -1 {
            errorf("truncated object file: %s", pn)
            return nil
        }
    }
    let import1 = f.offset()
    f.must_seek(import0, 0)
    ldpkg(ctxt, f, lib, import1 - import0 - 2, pn)
    f.must_seek(import1, 0)
    let fingerprint = ctxt.loader.preload(ctxt.inc_version(), f, lib, unit, eof - f.offset())
    if not fingerprint.is_zero() {
        if lib.fingerprint.is_zero() {
            lib.fingerprint = fingerprint
        }
        check_fingerprint(lib, fingerprint, lib.srcref, lib.fingerprint)
    }
    add_imports(ctxt, lib, pn)
    return nil
}

// symbols_are_unresolved scans through the loader's list of unresolved
// symbols and checks to see whether any of them match the names of the
// symbols in 'want'. Return value is a list of bools, with list[K] set
// to true if there is an unresolved reference to the symbol in want[K].
function symbols_are_unresolved(mutable ctxt: &Link, want: [string]) -> [boolean] {
    let return_all_undefs = -1
    let (undefs, _) = ctxt.loader.undefined_reloc_targets(return_all_undefs)
    let mutable seen = ({loader::Sym: struct {}})::new()
    let mutable rval = ([boolean])::with_length(want.length())
    let mutable wantm = ({string: integer})::new()
    for (k, w) in want {
        wantm[w] = k
    }
    let mutable count = 0
    for s in undefs {
        {
            let (_, ok) = seen[s]
            if ok {
                continue
            }
        }
        seen[s] = struct {}
        {
            let (k, ok) = wantm[ctxt.loader.sym_name(s)]
            if ok {
                rval[k] = true
                count += 1
                if count == want.length() {
                    return rval
                }
            }
        }
    }
    return rval
}

// host_object reads a single host object file (compare to "hostArchive").
// This is used as part of internal linking when we need to pull in
// files such as "crt?.o".
function host_object(mutable ctxt: &Link, objname: string, path: string) {
    if ctxt.debugvlog > 1 {
        ctxt.logf("hostObject(%s)\n", path)
    }
    let mutable objlib = sym::Library { pkg: objname }
    let (mutable f, err) = bio::open(path)
    if err != nil {
        exitf("cannot open host object %q file %s: %v", objname, path, err)
    }
    defer f.close()
    let mutable h = ldobj(ctxt, f, &objlib, 0, path, path)
    if h.ld == nil {
        exitf("unrecognized object file format in %s", path)
    }
    h.file = path
    h.length = f.must_seek(0, 2)
    f.must_seek(h.off, 0)
    h.ld(ctxt, f, h.pkg, h.length, h.pn)
    if *flag_capture_host_objs != "" {
        capture_host_obj(h)
    }
}

function check_fingerprint(lib: &sym::Library, libfp: goobj::FingerprintType, src: string, srcfp: goobj::FingerprintType) {
    if libfp != srcfp {
        exitf("fingerprint mismatch: %s has %x, import from %s expecting %x", lib, libfp, src, srcfp)
    }
}

function readelfsymboldata(ctxt: &Link, f: &elf::File, sym: &elf::Symbol) -> [byte] {
    let data = ([byte])::with_length(sym.size)
    let sect = f.sections[sym.section]
    if sect.section_header.type != elf::SHT_PROGBITS and sect.section_header.type != elf::SHT_NOTE {
        errorf("reading %s from non-data section", sym.name)
    }
    let (n, err) = sect.reader_at.read_at(data, (sym.value - sect.section_header.addr) as int64)
    if n as uint64 != sym.size {
        errorf("reading contents of %s: %v", sym.name, err)
    }
    return data
}

function readwithpad(r: io::Reader, sz: int32) -> ([byte], Error) {
    let mutable data = ([byte])::with_length(rnd(sz as int64, 4))
    let (_, err) = io::read_full(r, data)
    if err != nil {
        return (nil, err)
    }
    data = data[..<sz]
    return (data, nil)
}

function readnote(f: &elf::File, name: [byte], typ: int32) -> ([byte], Error) {
    for sect in f.sections {
        if sect.section_header.type != elf::SHT_NOTE {
            continue
        }
        let r = sect.open()
        loop {
            let mutable namesize: int32 = 0
            let mutable descsize: int32 = 0
            let mutable note_type: int32 = 0
            let mutable err = binary::read(r, f.file_header.byte_order, &namesize)
            if err != nil {
                if err == io::eof {
                    break
                }
                return (nil, fmt::errorf("read namesize failed: %v", err))
            }
            err = binary::read(r, f.file_header.byte_order, &descsize)
            if err != nil {
                return (nil, fmt::errorf("read descsize failed: %v", err))
            }
            err = binary::read(r, f.file_header.byte_order, &note_type)
            if err != nil {
                return (nil, fmt::errorf("read type failed: %v", err))
            }
            let mutable note_name: [byte] = nil
            (note_name, err) = readwithpad(r, namesize)
            if err != nil {
                return (nil, fmt::errorf("read name failed: %v", err))
            }
            let mutable desc: [byte] = nil
            (desc, err) = readwithpad(r, descsize)
            if err != nil {
                return (nil, fmt::errorf("read desc failed: %v", err))
            }
            if name as string == note_name as string and typ == note_type {
                return (desc, nil)
            }
        }
    }
    return (nil, nil)
}

function findshlib(ctxt: &Link, shlib: string) -> string {
    if filepath::is_abs(shlib) {
        return shlib
    }
    for libdir in ctxt.libdir {
        let libpath = filepath::join(libdir, shlib)
        {
            let (_, err) = os::stat(libpath)
            if err == nil {
                return libpath
            }
        }
    }
    errorf("cannot find shared library: %s", shlib)
    return ""
}

function ldshlibsyms(mutable ctxt: &Link, mutable shlib: string) {
    let mutable libpath: string = ""
    if filepath::is_abs(shlib) {
        libpath = shlib
        shlib = filepath::base(shlib)
    } else {
        libpath = findshlib(ctxt, shlib)
        if libpath == "" {
            return
        }
    }
    for processedlib in ctxt.shlibs {
        if processedlib.path == libpath {
            return
        }
    }
    if ctxt.debugvlog > 1 {
        ctxt.logf("ldshlibsyms: found library with name %s at %s\n", shlib, libpath)
    }
    let (mutable f, mutable err) = elf::open(libpath)
    if err != nil {
        errorf("cannot open shared library: %s", libpath)
        return
    }
    let mutable hash: [byte] = nil
    (hash, err) = readnote(f, elf_note_go_name, ELF_NOTE_GOABIHASH_TAG)
    if err != nil {
        errorf("cannot read ABI hash from shared library %s: %v", libpath, err)
        return
    }
    let mutable depsbytes: [byte] = nil
    (depsbytes, err) = readnote(f, elf_note_go_name, ELF_NOTE_GODEPS_TAG)
    if err != nil {
        errorf("cannot read dep list from shared library %s: %v", libpath, err)
        return
    }
    let mutable deps: [string] = nil
    for dep in strings::split(depsbytes as string, "\n") {
        if dep == "" {
            continue
        }
        if not filepath::is_abs(dep) {
            let abs = filepath::join(filepath::dir(libpath), dep)
            {
                let (_, err) = os::stat(abs)
                if err == nil {
                    dep = abs
                }
            }
        }
        deps = deps.appending(dep)
    }
    let mutable syms: [elf::Symbol] = nil
    (syms, err) = f.dynamic_symbols()
    if err != nil {
        errorf("cannot read symbols from shared library: %s", libpath)
        return
    }
    let mutable sym_addr = ({string: uint64})::new()
    for elfsym in syms {
        if elf::st_type(elfsym.info) == elf::STT_NOTYPE or elf::st_type(elfsym.info) == elf::STT_SECTION {
            continue
        }
        let mutable ver = 0
        let mutable symname = elfsym.name
        if elf::st_type(elfsym.info) == elf::STT_FUNC and strings::has_prefix(elfsym.name, "type:") {
            ver = abi_internal_ver
        } else if buildcfg::experiment.flags.regabi_wrappers and elf::st_type(elfsym.info) == elf::STT_FUNC {
            if strings::has_suffix(elfsym.name, ".abiinternal") {
                ver = sym::SYM_VER_ABI_INTERNAL
                symname = strings::trim_suffix(elfsym.name, ".abiinternal")
            } else if strings::has_suffix(elfsym.name, ".abi0") {
                ver = 0
                symname = strings::trim_suffix(elfsym.name, ".abi0")
            }
        }
        let mutable l = ctxt.loader
        let s = l.lookup_or_create_sym(symname, ver)
        if l.sym_type(s) != 0 and l.sym_type(s) != sym::SDYNIMPORT {
            continue
        }
        let mutable su = l.make_symbol_updater(s)
        su.set_type(sym::SDYNIMPORT)
        l.set_sym_elf_type(s, elf::st_type(elfsym.info))
        su.set_size(elfsym.size as int64)
        if elfsym.section != elf::SHN_UNDEF {
            l.set_sym_pkg(s, libpath)
            let sname = l.sym_name(s)
            if strings::has_prefix(sname, "type:") and not strings::has_prefix(sname, "type:.") {
                su.set_data(readelfsymboldata(ctxt, f, &elfsym))
            }
        }
        if symname != elfsym.name {
            l.set_sym_extname(s, elfsym.name)
        }
        sym_addr[elfsym.name] = elfsym.value
    }
    let mutable reloc_target = ({uint64: string})::new()
    let mutable addends = false
    let mutable sect = f.section_by_type(elf::SHT_REL)
    if sect == nil {
        sect = f.section_by_type(elf::SHT_RELA)
        if sect == nil {
            log::fatalf("can't find SHT_REL or SHT_RELA section of %s", shlib)
        }
        addends = true
    }
    let mutable data: [byte] = nil
    (data, err) = sect.data()
    if err != nil {
        log::fatalf("can't read relocation section of %s: %v", shlib, err)
    }
    let bo = f.file_header.byte_order
    while data.length() > 0 {
        let mutable off: uint64 = 0
        let mutable idx: uint64 = 0
        let mutable addend: int64 = 0
        when f.file_header.class is {
            elf::ELFCLASS64 => {
                off = bo.uint64(data)
                let info = bo.uint64(data[8..])
                data = data[16..]
                if addends {
                    addend = bo.uint64(data) as int64
                    data = data[8..]
                }
                idx = info >> 32
                let typ = info & 0xffff
                when typ is {
                    elf::R_X86_64_64 as uint64 => {
                    }
                    elf::R_AARCH64_ABS64 as uint64 => {
                    }
                    elf::R_LARCH_64 as uint64 => {
                    }
                    elf::R_390_64 as uint64 => {
                    }
                    elf::R_PPC64_ADDR64 as uint64 => {
                    }
                    _ => {
                        continue
                    }
                }
            }
            elf::ELFCLASS32 => {
                off = bo.uint32(data) as uint64
                let info = bo.uint32(data[4..])
                data = data[8..]
                if addends {
                    addend = bo.uint32(data) as int32 as int64
                    data = data[4..]
                }
                idx = (info >> 8) as uint64
                let typ = info & 0xff
                when typ is {
                    elf::R_386_32 as uint32 => {
                    }
                    elf::R_ARM_ABS32 as uint32 => {
                    }
                    _ => {
                        continue
                    }
                }
            }
            _ => {
                log::fatalf("unknown bit size %s", f.file_header.class)
            }
        }
        if addend != 0 {
            continue
        }
        reloc_target[off] = syms[idx - 1].name
    }
    ctxt.shlibs = ctxt.shlibs.appending(Shlib { path: libpath, hash: hash, deps: deps, file: f, sym_addr: sym_addr, reloc_target: reloc_target })
}

function addsection(mutable ldr: &loader::Loader, arch: &sys::Arch, mutable seg: &sym::Segment, name: string, rwx: integer) -> &sym::Section {
    let mutable sect = ldr.new_section()
    sect.rwx = rwx as uint8
    sect.name = name
    sect.seg = seg
    sect.align = arch.ptr_size as int32
    seg.sections = seg.sections.appending(sect)
    return sect
}

function usage() {
    fmt::fprintf(os::stderr, "usage: link [options] main.o\n")
    objabi::flagprint(os::stderr)
    exit(2)
}

export type SymbolType = int8

// see also https://9p.io/magic/man2html/1/nm
export const TEXT_SYM: SymbolType = 'T'

export const DATA_SYM: SymbolType = 'D'

export const BSS_SYM: SymbolType = 'B'

export const UNDEFINED_SYM: SymbolType = 'U'

export const TLS_SYM: SymbolType = 't'

export const FRAME_SYM: SymbolType = 'm'

export const PARAM_SYM: SymbolType = 'p'

export const AUTO_SYM: SymbolType = 'a'

// Deleted auto (not a real sym, just placeholder for type)
export const DELETED_AUTO_SYM = 'x'

// Link.define_internal defines a symbol used internally by the go runtime.
function (mutable ctxt: &Link).define_internal(p: string, t: sym::SymKind) -> loader::Sym {
    let mutable s = ctxt.loader.create_sym_for_update(p, 0)
    s.set_type(t)
    s.set_special(true)
    s.set_local(true)
    return s.sym()
}

function (mutable ctxt: &Link).xdefine(p: string, t: sym::SymKind, v: int64) -> loader::Sym {
    let s = ctxt.define_internal(p, t)
    ctxt.loader.set_sym_value(s, v)
    return s
}

function datoff(mutable ldr: &loader::Loader, s: loader::Sym, addr: int64) -> int64 {
    if addr as uint64 >= segdata.vaddr {
        return ((addr as uint64) - segdata.vaddr + segdata.fileoff) as int64
    }
    if addr as uint64 >= segtext.vaddr {
        return ((addr as uint64) - segtext.vaddr + segtext.fileoff) as int64
    }
    ldr.errorf(s, "invalid datoff %#x", addr)
    return 0
}

export function entryvalue(mutable ctxt: &Link) -> int64 {
    let a = *flag_entry_symbol
    if a[0] >= '0' and a[0] <= '9' {
        return atolwhex(a)
    }
    let mutable ldr = ctxt.loader
    let s = ldr.lookup(a, 0)
    if s == 0 {
        errorf("missing entry symbol %q", a)
        return 0
    }
    let st = ldr.sym_type(s)
    if st == 0 {
        return *flag_text_addr
    }
    if not ctxt.target.is_aix() and not st.is_text() {
        ldr.errorf(s, "entry not text")
    }
    return ldr.sym_value(s)
}

function (mutable ctxt: &Link).callgraph() {
    if not (*flag_c) {
        return
    }
    let mutable ldr = ctxt.loader
    for s in ctxt.textp {
        let mutable relocs = ldr.relocs(s)
        {
            let mutable i = 0
            while i < relocs.count() {
                let r = relocs.at(i)
                let rs = r.sym()
                if rs == 0 {
                    i += 1
                    continue
                }
                if r.type().is_direct_call() and ldr.sym_type(rs).is_text() {
                    ctxt.logf("%s calls %s\n", ldr.sym_name(s), ldr.sym_name(rs))
                }
                i += 1
            }
        }
    }
}

export function rnd(mutable v: int64, r: int64) -> int64 {
    if r <= 0 {
        return v
    }
    v += r - 1
    let mutable c = v % r
    if c < 0 {
        c += r
    }
    v -= c
    return v
}

function bgetc(mutable r: &bio::Reader) -> integer {
    let (c, err) = r.reader.read_byte()
    if err != nil {
        if err != io::eof {
            log::fatalf("reading input: %v", err)
        }
        return -1
    }
    return c as integer
}

type MarkKind = uint8

const VISITING: MarkKind = 1

const VISITED: MarkKind = 2

function postorder(libs: [&sym::Library]) -> [&sym::Library] {
    let mutable order = ([&sym::Library])::with_capacity(libs.length())
    let mark = ({&sym::Library: MarkKind})::with_capacity(libs.length())
    for lib in libs {
        dfs(lib, mark, &order)
    }
    return order
}

function dfs(lib: &sym::Library, mutable mark: {&sym::Library: MarkKind}, mutable order: &[&sym::Library]) {
    if mark[lib] == VISITED {
        return
    }
    if mark[lib] == VISITING {
        panic("found import cycle while visiting " + lib.pkg)
    }
    mark[lib] = VISITING
    for i in lib.imports {
        dfs(i, mark, order)
    }
    mark[lib] = VISITED
    *order = (*order).appending(lib)
}

export function elf_sym_for_reloc(mutable ctxt: &Link, s: loader::Sym) -> int32 {
    let les = ctxt.loader.sym_local_elf_sym(s)
    if les != 0 {
        return les
    } else {
        return ctxt.loader.sym_elf_sym(s)
    }
}

export function add_got_sym(mutable target: &Target, mutable ldr: &loader::Loader, syms: &ArchSyms, s: loader::Sym, elf_reloc_typ: uint32) {
    if ldr.sym_got(s) >= 0 {
        return
    }
    adddynsym(ldr, target, syms, s)
    let mutable got = ldr.make_symbol_updater(syms.got)
    ldr.set_got(s, got.size() as int32)
    got.add_uint(target.arch, 0)
    if target.is_elf() {
        if target.arch.ptr_size == 8 {
            let mutable rela = ldr.make_symbol_updater(syms.rela)
            rela.add_addr_plus(target.arch, got.sym(), ldr.sym_got(s) as int64)
            rela.add_uint64(target.arch, elf::r_info(ldr.sym_dynid(s) as uint32, elf_reloc_typ))
            rela.add_uint64(target.arch, 0)
        } else {
            let mutable rel = ldr.make_symbol_updater(syms.rel)
            rel.add_addr_plus(target.arch, got.sym(), ldr.sym_got(s) as int64)
            rel.add_uint32(target.arch, elf::r_info32(ldr.sym_dynid(s) as uint32, elf_reloc_typ))
        }
    } else if target.is_darwin() {
        let mutable leg = ldr.make_symbol_updater(syms.link_edit_got)
        leg.add_uint32(target.arch, ldr.sym_dynid(s) as uint32)
        if target.is_pie() and target.is_internal() {
            macho_add_bind(syms.got, ldr.sym_got(s) as int64, s)
        }
    } else {
        ldr.errorf(s, "addgotsym: unsupported binary format")
    }
}

let mutable hostobjcounter: integer = 0

// capture_host_obj writes out the content of a host object (pulled from
// an archive or loaded from a *.o file directly) to a directory
// specified via the linker's "-capturehostobjs" debugging flag. This
// is intended to make it easier for a developer to inspect the actual
// object feeding into "CGO internal" link step.
function capture_host_obj(h: &Hostobj) {
    let ofile = fmt::sprintf("captured-obj-%d.o", hostobjcounter)
    let ifile = fmt::sprintf("captured-obj-%d.txt", hostobjcounter)
    hostobjcounter += 1
    let opath = filepath::join(*flag_capture_host_objs, ofile)
    let ipath = filepath::join(*flag_capture_host_objs, ifile)
    let info = fmt::sprintf("pkg: %s\npn: %s\nfile: %s\noff: %d\nlen: %d\n", h.pkg, h.pn, h.file, h.off, h.length)
    {
        let err = os::write_file(ipath, info as [byte], 0o666)
        if err != nil {
            log::fatalf("error writing captured host obj info %s: %v", ipath, err)
        }
    }
    let read_obj_data = function() -> [byte] {
        let (mutable inf, err) = os::open(h.file)
        if err != nil {
            log::fatalf("capturing host obj: open failed on %s: %v", h.pn, err)
        }
        defer inf.close()
        let res = ([byte])::with_length(h.length)
        {
            let (n, err) = inf.read_at(res, h.off)
            if err != nil or n != h.length as integer {
                log::fatalf("capturing host obj: readat failed on %s: %v", h.pn, err)
            }
        }
        return res
    }
    {
        let err = os::write_file(opath, read_obj_data(), 0o666)
        if err != nil {
            log::fatalf("error writing captured host object %s: %v", opath, err)
        }
    }
    fmt::fprintf(os::stderr, "link: info: captured host object %s to %s\n", h.file, opath)
}

// Link.find_ext_link_tool invokes the external linker CC with --print-prog-name
// passing the name of the tool we're interested in, such as "strip",
// "ar", or "dsymutil", and returns the path passed back from the command.
function (mutable ctxt: &Link).find_ext_link_tool(toolname: string) -> string {
    let mutable cc: [string] = nil
    cc = cc.extend(ctxt.extld())
    cc = cc.extend(hostlink_arch_args(ctxt.target.arch))
    cc = cc.appending_all(["--print-prog-name", toolname])
    let (out, err) = exec::command(cc[0], cc[1..]...).combined_output()
    if err != nil {
        exitf("%s: finding %s failed: %v\n%s", os::args[0], toolname, err, out)
    }
    let cmdpath = strings::trim_right(out as string, "\r\n")
    return cmdpath
}

// Link.is_msvc reports whether the C toolchain is clang with a -msvc target,
// e.g. the clang bundled in MSVC.
function (mutable ctxt: &Link).is_msvc() -> boolean {
    let extld = ctxt.extld()
    let name = extld[0]
    let mutable args = extld[1..]
    args = args.extend(trim_linker_argv(flag_extldflags))
    args = args.appending("--version")
    let mutable cmd = exec::command(name, args...)
    {
        let (out, err) = cmd.combined_output()
        if err == nil {
            if bytes::contains(out, "-msvc\n" as [byte]) or bytes::contains(out, "-msvc\r" as [byte]) {
                return true
            }
        }
    }
    return false
}

// Link.is_lld reports whether the C toolchain is using LLD as the linker.
function (mutable ctxt: &Link).is_lld() -> boolean {
    let extld = ctxt.extld()
    let name = extld[0]
    let mutable args = extld[1..]
    args = args.extend(trim_linker_argv(flag_extldflags))
    args = args.appending("-Wl,--version")
    let mutable cmd = exec::command(name, args...)
    {
        let (out, err) = cmd.combined_output()
        if err == nil {
            if bytes::contains(out, "LLD " as [byte]) {
                return true
            }
        }
    }
    return false
}
