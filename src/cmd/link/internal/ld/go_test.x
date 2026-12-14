// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/go_test.go
module ld

import internal.testenv
import os
import path.filepath
import reflect
import runtime
import testing
import cmd.internal.bio
import cmd.internal.objabi
import cmd.link.internal.loader
import cmd.link.internal.sym

export function test_dedup_libraries(mutable t: &testing::T) {
    let mutable ctxt = &Link {}
    ctxt.target.head_type = objabi::HLINUX
    let libs = ["libc.so", "libc.so.6"]
    let got = dedup_libraries(ctxt, libs)
    if not reflect::deep_equal(got, libs) {
        t.common.errorf("dedupLibraries(%v) = %v, want %v", libs, got, libs)
    }
}

export function test_dedup_libraries_open_bsd(mutable t: &testing::T) {
    let mutable ctxt = &Link {}
    ctxt.target.head_type = objabi::HOPENBSD
    let tests: [struct { libs: [string], want: [string] }] = [
        struct { libs: [string], want: [string] } { libs: ["libc.so"], want: ["libc.so"] },
        struct { libs: [string], want: [string] } { libs: ["libc.so", "libc.so.96.1"], want: ["libc.so.96.1"] },
        struct { libs: [string], want: [string] } { libs: ["libc.so.96.1", "libc.so"], want: ["libc.so.96.1"] },
        struct { libs: [string], want: [string] } { libs: ["libc.a", "libc.so.96.1"], want: ["libc.a", "libc.so.96.1"] },
        struct { libs: [string], want: [string] } { libs: ["libpthread.so", "libc.so"], want: ["libc.so", "libpthread.so"] },
        struct { libs: [string], want: [string] } { libs: ["libpthread.so.26.1", "libpthread.so", "libc.so.96.1", "libc.so"], want: ["libc.so.96.1", "libpthread.so.26.1"] },
        struct { libs: [string], want: [string] } { libs: ["libpthread.so.26.1", "libpthread.so", "libc.so.96.1", "libc.so", "libfoo.so"], want: ["libc.so.96.1", "libfoo.so", "libpthread.so.26.1"] }
    ]
    for test in tests {
        t.run("dedup", function(mutable t: &testing::T) {
            let got = dedup_libraries(ctxt, test.libs)
            if not reflect::deep_equal(got, test.want) {
                t.common.errorf("dedupLibraries(%v) = %v, want %v", test.libs, got, test.want)
            }
        })
    }
}

export function test_dedup_libraries_open_bsd_link(mutable t: &testing::T) {
    if runtime::GOOS != "openbsd" {
        t.common.skip("test only useful on openbsd")
    }
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    t.parallel()
    let dir = t.common.temp_dir()
    let src_file = filepath::join(dir, "x.go")
    let src = "package main\n\nimport (\n\t_ \"net\"\n)\n\n//go:cgo_import_dynamic _ _ \"libc.so\"\n\nfunc main() {}"
    {
        let err = os::write_file(src_file, src as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let exe = filepath::join(dir, "deduped.exe")
    let (out, mutable err) = testenv::command(t, testenv::go_tool_path(t), "build", "-o", exe, src_file).combined_output()
    if err != nil {
        t.common.fatalf("build failure: %s\n%s\n", err, out as string)
    }
    {
        (_, err) = testenv::command(t, exe).combined_output()
        if err != nil {
            t.common.fatal(err)
        }
    }
}

export function test_ldobj_rejects_go_object_and_unknown_syso(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    let go_syso = filepath::join(dir, "inject.syso")
    let payload = want_hdr + "\n\n$$  // cgo\n[[\"cgo_ldflag\", \"-Wl,-plugin,/tmp/pwn.so\"]]\n$$\n!\n"
    {
        let err = os::write_file(go_syso, payload as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (mutable f, mutable err) = bio::open(go_syso)
    if err != nil {
        t.common.fatal(err)
    }
    defer f.close()
    let old_errors = nerrors
    let old_unknown = unknown_obj_format
    defer function() {
        nerrors = old_errors
        unknown_obj_format = old_unknown
    }()
    let mutable er = loader::ErrorReporter {}
    let ctxt = &Link { loader: loader::new_loader(0, &er) }
    let lib = &sym::Library { pkg: "main" }
    let old_flag_f = *flag_f
    *flag_f = true
    defer function() {
        *flag_f = old_flag_f
    }()
    function() {
        defer function() {
            recover()
        }()
        ldobj(ctxt, f, lib, payload.length() as int64, "pkg.a(inject.syso)", "pkg.a")
    }()
    if ctxt.cgodata.length() != 0 {
        t.common.errorf("ldobj loaded cgo directives from .syso disguised as Go object: %+v", ctxt.cgodata)
    }
    let unknown_syso = filepath::join(dir, "unknown.syso")
    let unknown_payload = "BC\xc0\xde20140000"
    {
        let err = os::write_file(unknown_syso, unknown_payload as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable f2: &bio::Reader = nil
    (f2, err) = bio::open(unknown_syso)
    if err != nil {
        t.common.fatal(err)
    }
    defer f2.close()
    unknown_obj_format = false
    let hobj = ldobj(ctxt, f2, lib, unknown_payload.length() as int64, "pkg.a(unknown.syso)", "pkg.a")
    if unknown_obj_format or hobj != nil {
        t.common.errorf("ldobj accepted unrecognized .syso format (unknownObjFormat=%v, hobj=%v)", unknown_obj_format, hobj)
    }
}

export function test_set_cgo_attr_validates_extname_and_dynlinker(mutable t: &testing::T) {
    let old_errors = nerrors
    let old_interp = interpreter
    defer function() {
        nerrors = old_errors
        interpreter = old_interp
    }()
    let mutable er = loader::ErrorReporter {}
    let mutable ctxt = &Link { loader: loader::new_loader(0, &er) }
    let host_obj_syms = ({loader::Sym: struct {}})::new()
    let s = ctxt.loader.lookup_or_create_sym("_cgo_panic", 0)
    let mutable su = ctxt.loader.make_symbol_updater(s)
    su.set_type(sym::SBSS)
    set_cgo_attr(ctxt, "test.a", "runtime/cgo", [["cgo_export_dynamic", "_cgo_panic", "_cgo_panic"], ["cgo_import_dynamic", "_cgo_panic", "overwritten_panic"]], host_obj_syms)
    {
        let got = ctxt.loader.sym_extname(s)
        if got != "_cgo_panic" {
            t.common.errorf("cgo_import_dynamic overwrote exported symbol SymExtname: got %q, want %q", got, "_cgo_panic")
        }
    }
    let s2 = ctxt.loader.lookup_or_create_sym("_cgo_export_after_import", 0)
    set_cgo_attr(ctxt, "test.a", "runtime/cgo", [["cgo_import_dynamic", "_cgo_export_after_import", "imported_name"], ["cgo_export_dynamic", "_cgo_export_after_import", "_cgo_export_after_import"]], host_obj_syms)
    {
        let got = ctxt.loader.sym_extname(s2)
        if got != "_cgo_export_after_import" {
            t.common.errorf("cgo_export_dynamic did not override prior cgo_import_dynamic SymExtname: got %q, want %q", got, "_cgo_export_after_import")
        }
    }
    {
        let got = ctxt.loader.sym_type(s2)
        if got == sym::SDYNIMPORT {
            t.common.errorf("cgo_export_dynamic did not clear SDYNIMPORT from prior cgo_import_dynamic")
        }
    }
    nerrors = 0
    interpreter = ""
    set_cgo_attr(ctxt, "test.a", "main", [["cgo_import_dynamic", "foo", "foo,--plugin=/tmp/pwn.so"]], host_obj_syms)
    if nerrors == 0 {
        t.common.errorf("expected error for comma in cgo_import_dynamic remote symbol, got nerrors=0")
    }
    nerrors = 0
    set_cgo_attr(ctxt, "test.a", "main", [["cgo_export_dynamic", "bar", "bar,--plugin=/tmp/pwn.so"]], host_obj_syms)
    if nerrors == 0 {
        t.common.errorf("expected error for comma in cgo_export_dynamic remote symbol, got nerrors=0")
    }
    nerrors = 0
    set_cgo_attr(ctxt, "test.a", "main", [["cgo_dynamic_linker", "/lib64/ld.so,--plugin=/tmp/pwn.so"]], host_obj_syms)
    if nerrors == 0 or interpreter != "" {
        t.common.errorf("expected error for comma in cgo_dynamic_linker, got nerrors=%d interpreter=%q", nerrors, interpreter)
    }
}

export function test_pe_imported_dl_ls_validation(mutable t: &testing::T) {
    let old_dr = dr
    let old_errors = nerrors
    defer function() {
        dr = old_dr
        nerrors = old_errors
    }()
    dr = &Dll { name: "../../../../../../tmp/evil.dll", next: &Dll { name: "kernel32.dll" } }
    nerrors = 0
    let dlls = peimporteddlls()
    if nerrors == 0 {
        t.common.errorf("expected error for path traversal in PE imported DLL name, got nerrors=0 (dlls=%v)", dlls)
    }
    for arg in dlls {
        if arg == "-l../../../../../../tmp/evil" {
            t.common.errorf("peimporteddlls emitted unsafe -l path traversal flag: %q", arg)
        }
    }
}
