// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// go-specific code shared across loaders (5l, 6l, 8l).

// Translated from go1.27.5 src/cmd/link/internal/ld/go.go
module ld

import cmd.internal.bio
import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.loader
import cmd.link.internal.sym
import debug.elf
import encoding.json
import fmt
import io
import os
import sort
import strconv
import strings

function ldpkg(ctxt: &Link, f: &bio::Reader, mutable lib: &sym::Library, length: int64, filename: string) {
    if *flag_g {
        return
    }
    if length as integer as int64 != length {
        fmt::fprintf(os::stderr, "%s: too much pkg data in %s\n", os::args[0], filename)
        return
    }
    let bdata = ([byte])::with_length(length)
    {
        let (_, err) = io::read_full(f, bdata)
        if err != nil {
            fmt::fprintf(os::stderr, "%s: short pkg read %s\n", os::args[0], filename)
            return
        }
    }
    let mutable data = bdata as string
    while data != "" {
        let mutable line: string = ""
        (line, data, _) = strings::cut(data, "\n")
        if line == "main" {
            lib.main = true
        }
        if line == "" {
            break
        }
    }
    let mutable p0 = strings::index(data, "\n$$  // cgo")
    let mutable p1: integer = 0
    if p0 >= 0 {
        p0 += p1
        let i = strings::index_byte(data[p0 + 1..], '\n')
        if i < 0 {
            fmt::fprintf(os::stderr, "%s: found $$ // cgo but no newline in %s\n", os::args[0], filename)
            return
        }
        p0 += 1 + i
        p1 = strings::index(data[p0..], "\n$$")
        if p1 < 0 {
            p1 = strings::index(data[p0..], "\n!\n")
        }
        if p1 < 0 {
            fmt::fprintf(os::stderr, "%s: cannot find end of // cgo section in %s\n", os::args[0], filename)
            return
        }
        p1 += p0
        loadcgo(ctxt, filename, objabi::path_to_prefix(lib.pkg), data[p0..<p1])
    }
}

function loadcgo(mutable ctxt: &Link, file: string, pkg: string, p: string) {
    let mutable directives: [[string]] = nil
    {
        let err = json::new_decoder(strings::new_reader(p)).decode(&directives)
        if err != nil {
            fmt::fprintf(os::stderr, "%s: %s: failed decoding cgo directives: %v\n", os::args[0], file, err)
            nerrors += 1
            return
        }
    }
    ctxt.cgodata = ctxt.cgodata.appending(Cgodata { file: file, pkg: pkg, directives: directives })
}

// Set symbol attributes or flags based on cgo directives.
// Any newly discovered HOSTOBJ syms are added to 'hostObjSyms'.
function set_cgo_attr(mutable ctxt: &Link, file: string, pkg: string, directives: [[string]], mutable host_obj_syms: {loader::Sym: struct {}}) {
    let mutable l = ctxt.loader
    for f in directives {
        when f[0] is {
            "cgo_import_dynamic" => {
                if f.length() < 2 or f.length() > 4 {
                    break
                }
                let local = f[1]
                let mutable remote = local
                if f.length() > 2 {
                    remote = f[2]
                }
                let mutable lib = ""
                if f.length() > 3 {
                    lib = f[3]
                }
                if strings::contains(local, ",") or strings::contains(remote, ",") {
                    fmt::fprintf(os::stderr, "%s: %s: invalid symbol in cgo_import_dynamic directive: %q\n", os::args[0], file, f)
                    nerrors += 1
                    return
                }
                if *flag_d {
                    fmt::fprintf(os::stderr, "%s: %s: cannot use dynamic imports with -d flag\n", os::args[0], file)
                    nerrors += 1
                    return
                }
                if local == "_" and remote == "_" {
                    havedynamic = 1
                    if ctxt.target.head_type == objabi::HDARWIN {
                        machoadddynlib(lib, ctxt.target.link_mode)
                    } else {
                        dynlib = dynlib.appending(lib)
                    }
                    continue
                }
                let mutable q = ""
                {
                    let (before, after, found) = strings::cut(remote, "#")
                    if found {
                        (remote, q) = (before, after)
                    }
                }
                let s = l.lookup_or_create_sym(local, 0)
                if l.attr_cgo_export_static(s) or l.attr_cgo_export_dynamic(s) {
                    continue
                }
                let st = l.sym_type(s)
                if st == 0 or st == sym::SXREF or st == sym::SBSS or st == sym::SNOPTRBSS or st == sym::SHOSTOBJ {
                    l.set_sym_dynimplib(s, lib)
                    l.set_sym_extname(s, remote)
                    l.set_sym_dynimpvers(s, q)
                    if st != sym::SHOSTOBJ {
                        let mutable su = l.make_symbol_updater(s)
                        su.set_type(sym::SDYNIMPORT)
                    } else {
                        host_obj_syms[s] = struct {}
                    }
                    havedynamic = 1
                    if lib != "" and ctxt.target.is_darwin() {
                        machoadddynlib(lib, ctxt.target.link_mode)
                    }
                }
                continue
            }
            "cgo_import_static" => {
                if f.length() != 2 {
                    break
                }
                let local = f[1]
                if strings::contains(local, ",") {
                    fmt::fprintf(os::stderr, "%s: %s: invalid symbol in cgo_import_static directive: %q\n", os::args[0], file, f)
                    nerrors += 1
                    return
                }
                let s = l.lookup_or_create_sym(local, 0)
                let mutable su = l.make_symbol_updater(s)
                su.set_type(sym::SHOSTOBJ)
                su.set_size(0)
                host_obj_syms[s] = struct {}
                continue
            }
            "cgo_export_static" | "cgo_export_dynamic" => {
                if f.length() < 2 or f.length() > 4 {
                    break
                }
                let local = f[1]
                let mutable remote = local
                if f.length() > 2 {
                    remote = f[2]
                }
                if strings::contains(local, ",") or strings::contains(remote, ",") {
                    fmt::fprintf(os::stderr, "%s: %s: invalid symbol in %s directive: %q\n", os::args[0], file, f[0], f)
                    nerrors += 1
                    return
                }
                let mutable abi = obj::ABI0
                if f.length() > 3 {
                    let mutable ok: boolean = false
                    (abi, ok) = obj::parse_abi(f[3])
                    if not ok {
                        fmt::fprintf(os::stderr, "%s: bad ABI in cgo_export directive %s\n", os::args[0], f)
                        nerrors += 1
                        return
                    }
                }
                let s = l.lookup_or_create_sym(local, sym::abi_to_version(abi))
                if l.sym_type(s) == sym::SHOSTOBJ {
                    host_obj_syms[s] = struct {}
                }
                when ctxt.target.build_mode is {
                    BUILD_MODE_C_SHARED | BUILD_MODE_C_ARCHIVE | BUILD_MODE_PLUGIN => {
                        if s == l.lookup("main", 0) {
                            continue
                        }
                    }
                }
                if l.sym_dynimplib(s) != "" or l.sym_type(s) == sym::SDYNIMPORT {
                    l.set_sym_dynimplib(s, "")
                    l.set_sym_dynimpvers(s, "")
                    l.set_sym_extname(s, "")
                    let mutable su: &loader::SymbolBuilder = nil
                    su = l.make_symbol_updater(s)
                    su.set_type(0)
                }
                if not (l.attr_cgo_export_static(s) or l.attr_cgo_export_dynamic(s)) {
                    l.set_sym_extname(s, remote)
                } else if l.sym_extname(s) != remote {
                    fmt::fprintf(os::stderr, "%s: conflicting cgo_export directives: %s as %s and %s\n", os::args[0], l.sym_name(s), l.sym_extname(s), remote)
                    nerrors += 1
                    return
                }
                if f[0] == "cgo_export_static" {
                    if ctxt.target.link_mode == LINK_EXTERNAL and not l.attr_cgo_export_static(s) {
                        ctxt.dynexp = ctxt.dynexp.appending(s)
                    }
                    if ctxt.target.link_mode == LINK_INTERNAL {
                        l.add_cgo_export(s)
                    }
                    l.set_attr_cgo_export_static(s, true)
                } else {
                    if ctxt.target.link_mode == LINK_INTERNAL and not l.attr_cgo_export_dynamic(s) {
                        ctxt.dynexp = ctxt.dynexp.appending(s)
                    }
                    l.set_attr_cgo_export_dynamic(s, true)
                }
                continue
            }
            "cgo_dynamic_linker" => {
                if f.length() != 2 {
                    break
                }
                if strings::contains(f[1], ",") {
                    fmt::fprintf(os::stderr, "%s: %s: invalid path in cgo_dynamic_linker directive: %q\n", os::args[0], file, f[1])
                    nerrors += 1
                    return
                }
                if *flag_interpreter == "" {
                    if interpreter != "" and interpreter != f[1] {
                        fmt::fprintf(os::stderr, "%s: conflict dynlinker: %s and %s\n", os::args[0], interpreter, f[1])
                        nerrors += 1
                        return
                    }
                    interpreter = f[1]
                }
                continue
            }
            "cgo_ldflag" => {
                if f.length() != 2 {
                    break
                }
                ldflag = ldflag.appending(f[1])
                continue
            }
        }
        fmt::fprintf(os::stderr, "%s: %s: invalid cgo directive: %q\n", os::args[0], file, f)
        nerrors += 1
    }
    return
}

// openbsd_trim_lib_version indicates whether a shared library is
// versioned and if it is, returns the unversioned name. The
// OpenBSD library naming scheme is lib<name>.so.<major>.<minor>
function openbsd_trim_lib_version(lib: string) -> (string, boolean) {
    let parts = strings::split(lib, ".")
    if parts.length() != 4 {
        return ("", false)
    }
    if parts[1] != "so" {
        return ("", false)
    }
    {
        let (_, err) = strconv::atoi(parts[2])
        if err != nil {
            return ("", false)
        }
    }
    {
        let (_, err) = strconv::atoi(parts[3])
        if err != nil {
            return ("", false)
        }
    }
    return (fmt::sprintf("%s.%s", parts[0], parts[1]), true)
}

// dedup_libraries_open_bsd dedups a list of shared libraries, treating versioned
// and unversioned libraries as equivalents. Versioned libraries are preferred
// and retained over unversioned libraries. This avoids the situation where
// the use of cgo results in a DT_NEEDED for a versioned library (for example,
// libc.so.96.1), while a dynamic import specifies an unversioned library (for
// example, libc.so) - this would otherwise result in two DT_NEEDED entries
// for the same library, resulting in a failure when ld.so attempts to load
// the Go binary.
function dedup_libraries_open_bsd(ctxt: &Link, mutable libs: [string]) -> [string] {
    let mutable libraries = ({string: string})::new()
    for lib in libs {
        {
            let (name, ok) = openbsd_trim_lib_version(lib)
            if ok {
                seenlib[name] = true
                libraries[name] = lib
            } else {
                {
                    let (_, ok) = libraries[lib]
                    if not ok {
                        libraries[lib] = lib
                    }
                }
            }
        }
    }
    libs = nil
    for lib in libraries.values() {
        libs = libs.appending(lib)
    }
    sort::strings(libs)
    return libs
}

function dedup_libraries(mutable ctxt: &Link, libs: [string]) -> [string] {
    if ctxt.target.is_openbsd() {
        return dedup_libraries_open_bsd(ctxt, libs)
    }
    return libs
}

let mutable seenlib = ({string: boolean})::new()

function adddynlib(mutable ctxt: &Link, lib: string) {
    if seenlib[lib] or ctxt.target.link_mode == LINK_EXTERNAL {
        return
    }
    seenlib[lib] = true
    if ctxt.target.is_elf {
        let mutable dsu = ctxt.loader.make_symbol_updater(ctxt.arch_syms.dyn_str)
        if dsu.size() == 0 {
            dsu.addstring("")
        }
        let du = ctxt.loader.make_symbol_updater(ctxt.arch_syms.dynamic)
        elfwritedynent(ctxt.target.arch, du, elf::DT_NEEDED, dsu.addstring(lib) as uint64)
    } else {
        errorf("adddynlib: unsupported binary format")
    }
}

export function adddynsym(mutable ldr: &loader::Loader, target: &Target, syms: &ArchSyms, s: loader::Sym) {
    if ldr.sym_dynid(s) >= 0 or target.link_mode == LINK_EXTERNAL {
        return
    }
    if target.is_elf {
        elfadddynsym(ldr, target, syms, s)
    } else if target.head_type == objabi::HDARWIN {
        ldr.errorf(s, "adddynsym: missed symbol (Extname=%s)", ldr.sym_extname(s))
    } else if target.head_type == objabi::HWINDOWS {
    } else {
        ldr.errorf(s, "adddynsym: unsupported binary format")
    }
}

function fieldtrack(arch: &sys::Arch, mutable l: &loader::Loader) {
    let mutable buf = strings::Builder {}
    {
        let mutable i = 1 as loader::Sym
        while i < l.n_sym() as loader::Sym {
            {
                let name = l.sym_name(i)
                if strings::has_prefix(name, "go:track.") {
                    if l.attr_reachable(i) {
                        l.set_attr_special(i, true)
                        l.set_attr_not_in_symbol_table(i, true)
                        buf.write_string(name[9..])
                        {
                            let mutable p = l.reachparent[i]
                            while p != 0 {
                                buf.write_string("\t")
                                buf.write_string(l.sym_name(p))
                                p = l.reachparent[p]
                            }
                        }
                        buf.write_string("\n")
                    }
                }
            }
            i += 1
        }
    }
    l.reachparent = nil
    if *flag_field_track == "" {
        return
    }
    let s = l.lookup(*flag_field_track, 0)
    if s == 0 or not l.attr_reachable(s) {
        return
    }
    let mutable bld = l.make_symbol_updater(s)
    bld.set_type(sym::SDATA)
    addstrdata(arch, l, *flag_field_track, buf.string())
}

function (mutable ctxt: &Link).addexport() {
    if ctxt.target.link_mode == LINK_EXTERNAL {
        for s in ctxt.textp {
            if ctxt.loader.attr_special(s) or ctxt.loader.attr_sub_symbol(s) {
                continue
            }
            let mutable relocs = ctxt.loader.relocs(s)
            {
                let mutable i = 0
                while i < relocs.count() {
                    {
                        let rs = relocs.at(i).sym()
                        if rs != 0 {
                            if ctxt.loader.sym_type(rs) == sym::SXXX and not ctxt.loader.attr_local(rs) {
                                if ctxt.loader.data(rs).length() != 0 {
                                    panic("expected no data on undef symbol")
                                }
                                let mutable su = ctxt.loader.make_symbol_updater(rs)
                                su.set_type(sym::SUNDEFEXT)
                            }
                        }
                    }
                    i += 1
                }
            }
        }
    }
    if ctxt.target.head_type == objabi::HDARWIN or ctxt.target.head_type == objabi::HAIX {
        return
    }
    for s in ctxt.dynexp {
        if not ctxt.loader.attr_reachable(s) {
            panic("dynexp entry not reachable")
        }
        adddynsym(ctxt.loader, &ctxt.target, &ctxt.arch_syms, s)
    }
    for lib in dedup_libraries(ctxt, dynlib) {
        adddynlib(ctxt, lib)
    }
}
