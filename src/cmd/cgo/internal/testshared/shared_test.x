// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/testshared/shared_test.go
module shared_test

import bufio
import bytes
import cmd.cgo.internal.cgotest
import debug.elf
import encoding.binary
import flag
import fmt
import go.build
import internal.platform
import internal.testenv
import io
import log
import os
import os.exec
import path.filepath
import regexp
import runtime
import sort
import strconv
import strings
import testing
import time

let mutable global_skip = function(t: testing::TB) {
}

let mutable gopath_install_dir: string = ""

let mutable goroot_install_dir: string = ""

let mutable old_goroot: string = ""

// This is the smallest set of packages we can link into a shared
// library (runtime/cgo is built implicitly).
let minpkgs = ["runtime", "sync/atomic"]

let soname = "libruntime,sync-atomic.so"

let test_x = flag::bool("testx", false, "if true, pass -x to 'go' subcommands invoked by the test")

let test_work = flag::bool("testwork", false, "if true, log and do not delete the temporary working directory")

// run runs a command and calls t.Errorf if it fails.
function run(t: &testing::T, msg: string, args: [string]...) {
    run_with_env(t, msg, nil, args...)
}

// run_with_env runs a command under the given environment and calls t.Errorf if it fails.
function run_with_env(mutable t: &testing::T, msg: string, env: [string], args: [string]...) {
    let mutable c = exec::command(args[0], args[1..]...)
    if env.length() != 0 {
        c.env = os::environ().extend(env)
    }
    {
        let (output, err) = c.combined_output()
        if err != nil {
            t.common.errorf("executing %s (%s) failed %s:\n%s", strings::join(args, " "), msg, err, output)
        }
    }
}

// go_cmd invokes the go tool with the installsuffix set up by TestMain. It calls
// t.Fatalf if the command fails.
function go_cmd(mutable t: &testing::T, args: [string]...) -> string {
    let mutable newargs = [args[0]]
    if *test_x and args[0] != "env" {
        newargs = newargs.appending_all(["-x", "-ldflags=-v"])
    }
    newargs = newargs.extend(args[1..])
    let mutable c = exec::command(filepath::join(old_goroot, "bin", "go"), newargs...)
    let mutable stderr = &strings::Builder {}
    c.stderr = stderr
    if testing::verbose() and t == nil {
        fmt::fprintf(os::stderr, "+ go %s\n", strings::join(args, " "))
        c.stderr = os::stderr
    }
    let (output, err) = c.output()
    if err != nil {
        if t != nil {
            t.common.helper()
            t.common.fatalf("executing %#q failed %v:\n%s\n%s", c, err, stderr, output)
        } else {
            log::panicf("executing %#q failed %v:\n%s\n%s", c, err, stderr, output)
        }
    }
    if testing::verbose() and t != nil {
        t.common.logf("go %s", strings::join(args, " "))
        if stderr.len() > 0 {
            t.common.logf("%s", stderr)
        }
    }
    return bytes::trim_space(output) as string
}

// TestMain calls testMain so that the latter can use defer (TestMain exits with os.Exit).
function test_main_inner(mutable m: &testing::M) -> (integer, Error) {
    if testing::short() and testenv::builder() == "" {
        global_skip = function(t: testing::TB) {
            t.skip("short mode and $GO_BUILDER_NAME not set")
        }
        return (m.run(), nil)
    }
    if not platform::build_mode_supported(runtime::COMPILER, "shared", runtime::GOOS, runtime::GOARCH) {
        global_skip = function(t: testing::TB) {
            t.skip("shared build mode not supported")
        }
        return (m.run(), nil)
    }
    if not testenv::has_cgo() {
        global_skip = testenv::must_have_cgo
        return (m.run(), nil)
    }
    let (cwd, mutable err) = os::getwd()
    if err != nil {
        log::fatal(err)
    }
    old_goroot = filepath::join(cwd, "../../../../..")
    let mutable work_dir: string = ""
    (work_dir, err) = os::mkdir_temp("", "shared_test")
    if err != nil {
        return (0, err)
    }
    if *test_work or testing::verbose() {
        fmt::printf("+ mkdir -p %s\n", work_dir)
    }
    if not (*test_work) {
        defer os::remove_all(work_dir)
    }
    os::setenv("GO111MODULE", "off")
    let gopath = filepath::join(work_dir, "gopath")
    let mutable mod_root: string = ""
    (mod_root, err) = clone_testdata_module(gopath)
    if err != nil {
        return (0, err)
    }
    if testing::verbose() {
        fmt::printf("+ export GOPATH=%s\n", gopath)
        fmt::printf("+ cd %s\n", mod_root)
    }
    os::setenv("GOPATH", gopath)
    os::setenv("GOBIN", filepath::join(gopath, "bin"))
    os::chdir(mod_root)
    os::setenv("PWD", mod_root)
    let goroot = filepath::join(work_dir, "goroot")
    {
        let err = clone_goroot_deps(goroot)
        if err != nil {
            return (0, err)
        }
    }
    if testing::verbose() {
        fmt::fprintf(os::stderr, "+ export GOROOT=%s\n", goroot)
    }
    os::setenv("GOROOT", goroot)
    let mutable my_context = build::default
    my_context.goroot = goroot
    my_context.gopath = gopath
    go_cmd(nil, ["install", "-buildmode=shared"].extend(minpkgs)...)
    let shlib = go_cmd(nil, "list", "-linkshared", "-f={{.Shlib}}", "runtime")
    if shlib != "" {
        goroot_install_dir = filepath::dir(shlib)
    }
    my_context.install_suffix = "_dynlink"
    let mutable dep_p: &build::Package = nil
    (dep_p, err) = my_context.import("./depBase", ".", build::IMPORT_COMMENT)
    if err != nil {
        return (0, fmt::errorf("import failed: %v", err))
    }
    if dep_p.pkg_target_root == "" {
        gopath_install_dir = filepath::dir(go_cmd(nil, "list", "-buildmode=shared", "-f", "{{.Target}}", "./depBase"))
    } else {
        gopath_install_dir = filepath::join(dep_p.pkg_target_root, "testshared")
    }
    return (m.run(), nil)
}

export function test_main(m: &testing::M) {
    log::set_flags(log::LSHORTFILE)
    flag::parse()
    let (exit_code, err) = test_main_inner(m)
    if err != nil {
        log::fatal(err)
    }
    os::exit(exit_code)
}

// clone_testdata_module clones the packages from src/testshared into gopath.
// It returns the directory within gopath at which the module root is located.
function clone_testdata_module(gopath: string) -> (string, Error) {
    let mod_root = filepath::join(gopath, "src", "testshared")
    {
        let err = cgotest::overlay_dir(mod_root, "testdata")
        if err != nil {
            return ("", err)
        }
    }
    {
        let err = os::write_file(filepath::join(mod_root, "go.mod"), "module testshared\n" as [byte], 0o644)
        if err != nil {
            return ("", err)
        }
    }
    return (mod_root, nil)
}

// clone_goroot_deps copies (or symlinks) the portions of GOROOT/src and
// GOROOT/pkg relevant to this test into the given directory.
// It must be run from within the testdata module.
function clone_goroot_deps(goroot: string) -> Error {
    let list_args = ["list", "-deps", "-f", "{{if and .Standard (not .ForTest)}}{{.ImportPath}}{{end}}"]
    let std_deps = go_cmd(nil, list_args.extend(minpkgs)...)
    let testdata_deps = go_cmd(nil, list_args.appending_all(["-test", "./..."])...)
    let pkgs = strings::split(strings::trim_space(std_deps), "\n").extend(strings::split(strings::trim_space(testdata_deps), "\n"))
    sort::strings(pkgs)
    let mutable pkg_roots: [string] = nil
    for pkg in pkgs {
        let mutable parent_found = false
        for prev in pkg_roots {
            if pkg == prev or strings::has_prefix(pkg, prev + "/") {
                parent_found = true
                break
            }
        }
        if not parent_found {
            pkg_roots = pkg_roots.appending(pkg)
        }
    }
    let mutable goroot_dirs = ["pkg/tool", "pkg/include"]
    for pkg in pkg_roots {
        goroot_dirs = goroot_dirs.appending(filepath::join("src", pkg))
    }
    for dir in goroot_dirs {
        if testing::verbose() {
            fmt::fprintf(os::stderr, "+ cp -r %s %s\n", filepath::join(old_goroot, dir), filepath::join(goroot, dir))
        }
        {
            let err = cgotest::overlay_dir(filepath::join(goroot, dir), filepath::join(old_goroot, dir))
            if err != nil {
                return err
            }
        }
    }
    return nil
}

// The shared library was built at the expected location.
export function test_so_built(mutable t: &testing::T) {
    global_skip(t)
    let (_, err) = os::stat(filepath::join(goroot_install_dir, soname))
    if err != nil {
        t.common.error(err)
    }
}

function has_dyn_tag(mutable f: &elf::File, tag: elf::DynTag) -> boolean {
    let mutable ds = f.section_by_type(elf::SHT_DYNAMIC)
    if ds == nil {
        return false
    }
    let (mutable d, err) = ds.data()
    if err != nil {
        return false
    }
    while d.length() > 0 {
        let mutable t: elf::DynTag = 0
        when f.file_header.class is {
            elf::ELFCLASS32 => {
                t = f.file_header.byte_order.uint32(d[0..<4]) as elf::DynTag
                d = d[8..]
            }
            elf::ELFCLASS64 => {
                t = f.file_header.byte_order.uint64(d[0..<8]) as elf::DynTag
                d = d[16..]
            }
        }
        if t == tag {
            return true
        }
    }
    return false
}

// The shared library does not have relocations against the text segment.
export function test_no_textrel(mutable t: &testing::T) {
    global_skip(t)
    let sopath = filepath::join(goroot_install_dir, soname)
    let (mutable f, err) = elf::open(sopath)
    if err != nil {
        t.common.fatal("elf.Open failed: ", err)
    }
    defer f.close()
    if has_dyn_tag(f, elf::DT_TEXTREL) {
        t.common.errorf("%s has DT_TEXTREL set", soname)
    }
}

// The shared library does not contain symbols called ".dup"
// (See golang.org/issue/14841.)
export function test_no_dup_symbols(mutable t: &testing::T) {
    global_skip(t)
    let sopath = filepath::join(goroot_install_dir, soname)
    let (mutable f, mutable err) = elf::open(sopath)
    if err != nil {
        t.common.fatal("elf.Open failed: ", err)
    }
    defer f.close()
    let mutable syms: [elf::Symbol] = nil
    (syms, err) = f.symbols()
    if err != nil {
        t.common.errorf("error reading symbols %v", err)
        return
    }
    for s in syms {
        if s.name == ".dup" {
            t.common.fatalf("%s contains symbol called .dup", sopath)
        }
    }
}

// The install command should have created a "shlibname" file for the
// listed packages (and runtime/cgo, and math on arm) indicating the
// name of the shared library containing it.
export function test_shlibname_files(mutable t: &testing::T) {
    global_skip(t)
    let mutable pkgs = ([string])::with_length(0).extend(minpkgs)
    pkgs = pkgs.appending("runtime/cgo")
    if runtime::GOARCH == "arm" {
        pkgs = pkgs.appending("math")
    }
    for pkg in pkgs {
        let shlibnamefile = filepath::join(goroot_install_dir, pkg + ".shlibname")
        let (contentsb, err) = os::read_file(shlibnamefile)
        if err != nil {
            t.common.errorf("error reading shlibnamefile for %s: %v", pkg, err)
            continue
        }
        let contents = strings::trim_space(contentsb as string)
        if contents != soname {
            t.common.errorf("shlibnamefile for %s has wrong contents: %q", pkg, contents)
        }
    }
}

// Is a given offset into the file contained in a loaded segment?
function is_offset_loaded(f: &elf::File, offset: uint64) -> boolean {
    for prog in f.progs {
        if prog.prog_header.type == elf::PT_LOAD {
            if prog.prog_header.off <= offset and offset < prog.prog_header.off + prog.prog_header.filesz {
                return true
            }
        }
    }
    return false
}

function rnd(mutable v: int32, r: int32) -> int32 {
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

function readwithpad(r: io::Reader, sz: int32) -> ([byte], Error) {
    let mutable data = ([byte])::with_length(rnd(sz, 4))
    let (_, err) = io::read_full(r, data)
    if err != nil {
        return (nil, err)
    }
    data = data[..<sz]
    return (data, nil)
}

struct Note {
    name: string,
    tag: int32,
    desc: string,
    section: &elf::Section,
}

// Read all notes from f. As ELF section names are not supposed to be special, one
// looks for a particular note by scanning all SHT_NOTE sections looking for a note
// with a particular "name" and "tag".
function read_notes(f: &elf::File) -> ([&Note], Error) {
    let mutable notes: [&Note] = nil
    for sect in f.sections {
        if sect.section_header.type != elf::SHT_NOTE {
            continue
        }
        let r = sect.open()
        loop {
            let mutable namesize: int32 = 0
            let mutable descsize: int32 = 0
            let mutable tag: int32 = 0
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
            err = binary::read(r, f.file_header.byte_order, &tag)
            if err != nil {
                return (nil, fmt::errorf("read type failed: %v", err))
            }
            let mutable name: [byte] = nil
            (name, err) = readwithpad(r, namesize)
            if err != nil {
                return (nil, fmt::errorf("read name failed: %v", err))
            }
            let mutable desc: [byte] = nil
            (desc, err) = readwithpad(r, descsize)
            if err != nil {
                return (nil, fmt::errorf("read desc failed: %v", err))
            }
            notes = notes.appending(&Note { name: name as string, tag: tag, desc: desc as string, section: sect })
        }
    }
    return (notes, nil)
}

function dyn_strings(mutable t: &testing::T, path: string, flag: elf::DynTag) -> [string] {
    t.common.helper()
    let (mutable f, mutable err) = elf::open(path)
    if err != nil {
        t.common.fatalf("elf.Open(%q) failed: %v", path, err)
    }
    defer f.close()
    let mutable dynstrings: [string] = nil
    (dynstrings, err) = f.dyn_string(flag)
    if err != nil {
        t.common.fatalf("DynString(%s) failed on %s: %v", flag, path, err)
    }
    return dynstrings
}

export function assert_is_linked_to_regexp(mutable t: &testing::T, path: string, mutable re: &regexp::Regexp) {
    t.common.helper()
    for dynstring in dyn_strings(t, path, elf::DT_NEEDED) {
        if re.match_string(dynstring) {
            return
        }
    }
    t.common.errorf("%s is not linked to anything matching %v", path, re)
}

export function assert_is_linked_to(mutable t: &testing::T, path: string, lib: string) {
    t.common.helper()
    assert_is_linked_to_regexp(t, path, regexp::must_compile(regexp::quote_meta(lib)))
}

export function assert_has_r_path(mutable t: &testing::T, path: string, dir: string) {
    t.common.helper()
    for tag in [elf::DT_RPATH, elf::DT_RUNPATH] {
        for dynstring in dyn_strings(t, path, tag) {
            for rpath in strings::split(dynstring, ":") {
                if filepath::clean(rpath) == filepath::clean(dir) {
                    return
                }
            }
        }
    }
    t.common.errorf("%s does not have rpath %s", path, dir)
}

// Build a trivial program that links against the shared runtime and check it runs.
export function test_trivial_executable(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-linkshared", "./trivial")
    run(t, "trivial executable", "../../bin/trivial")
    assert_is_linked_to(t, "../../bin/trivial", soname)
    assert_has_r_path(t, "../../bin/trivial", goroot_install_dir)
    check_size(t, "../../bin/trivial", 256000)
}

// Build a trivial program in PIE mode that links against the shared runtime and check it runs.
export function test_trivial_executable_pie(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "build", "-buildmode=pie", "-o", "trivial.pie", "-linkshared", "./trivial")
    run(t, "trivial executable", "./trivial.pie")
    assert_is_linked_to(t, "./trivial.pie", soname)
    assert_has_r_path(t, "./trivial.pie", goroot_install_dir)
    check_size(t, "./trivial.pie", 256000)
}

// Check that the file size does not exceed a limit.
function check_size(mutable t: &testing::T, f: string, limit: int64) {
    let (fi, err) = os::stat(f)
    if err != nil {
        t.common.fatalf("stat failed: %v", err)
    }
    {
        let sz = fi.size()
        if sz > limit {
            t.common.errorf("file too large: got %d, want <= %d", sz, limit)
        }
    }
}

// Build a division test program and check it runs.
export function test_division_executable(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-linkshared", "./division")
    run(t, "division executable", "../../bin/division")
}

// Build an executable that uses cgo linked against the shared runtime and check it
// runs.
export function test_cgo_executable(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-linkshared", "./execgo")
    run(t, "cgo executable", "../../bin/execgo")
}

function check_pie(mutable t: &testing::T, name: string) {
    let (mutable f, err) = elf::open(name)
    if err != nil {
        t.common.fatal("elf.Open failed: ", err)
    }
    defer f.close()
    if f.file_header.type != elf::ET_DYN {
        t.common.errorf("%s has type %v, want ET_DYN", name, f.file_header.type)
    }
    if has_dyn_tag(f, elf::DT_TEXTREL) {
        t.common.errorf("%s has DT_TEXTREL set", name)
    }
}

export function test_trivial_pie(mutable t: &testing::T) {
    if strings::contains(testenv::builder(), "-alpine") {
        t.common.skip("skipping on alpine until issue #54354 resolved")
    }
    global_skip(t)
    testenv::must_have_build_mode(t, "pie")
    let name = "trivial_pie"
    go_cmd(t, "build", "-buildmode=pie", "-o=" + name, "./trivial")
    defer os::remove(name)
    run(t, name, "./" + name)
    check_pie(t, name)
}

export function test_cgo_pie(t: &testing::T) {
    global_skip(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "pie")
    let name = "cgo_pie"
    go_cmd(t, "build", "-buildmode=pie", "-o=" + name, "./execgo")
    defer os::remove(name)
    run(t, name, "./" + name)
    check_pie(t, name)
}

// Build a GOPATH package into a shared library that links against the goroot runtime
// and an executable that links against both.
export function test_gopath_shlib(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./depBase")
    let shlib = go_cmd(t, "list", "-f", "{{.Shlib}}", "-buildmode=shared", "-linkshared", "./depBase")
    assert_is_linked_to(t, shlib, soname)
    go_cmd(t, "install", "-linkshared", "./exe")
    assert_is_linked_to(t, "../../bin/exe", soname)
    assert_is_linked_to(t, "../../bin/exe", filepath::base(shlib))
    assert_has_r_path(t, "../../bin/exe", goroot_install_dir)
    assert_has_r_path(t, "../../bin/exe", filepath::dir(gopath_install_dir))
    run(t, "executable linked to GOPATH library", "../../bin/exe")
}

// The shared library contains a note listing the packages it contains in a section
// that is not mapped into memory.
function test_pkg_list_note(mutable t: &testing::T, f: &elf::File, note: &Note) {
    if note.section.section_header.flags != 0 {
        t.common.errorf("package list section has flags %v, want 0", note.section.section_header.flags)
    }
    if is_offset_loaded(f, note.section.section_header.offset) {
        t.common.errorf("package list section contained in PT_LOAD segment")
    }
    if note.desc != "testshared/depBase\n" {
        t.common.errorf("incorrect package list %q, want %q", note.desc, "testshared/depBase\n")
    }
}

// The shared library contains a note containing the ABI hash that is mapped into
// memory and there is a local symbol called go.link.abihashbytes that points 16
// bytes into it.
function test_abi_hash_note(mutable t: &testing::T, mutable f: &elf::File, note: &Note) {
    if note.section.section_header.flags != elf::SHF_ALLOC {
        t.common.errorf("abi hash section has flags %v, want SHF_ALLOC", note.section.section_header.flags)
    }
    if not is_offset_loaded(f, note.section.section_header.offset) {
        t.common.errorf("abihash section not contained in PT_LOAD segment")
    }
    let mutable hashbytes = elf::Symbol {}
    let (symbols, err) = f.symbols()
    if err != nil {
        t.common.errorf("error reading symbols %v", err)
        return
    }
    for sym in symbols {
        if sym.name == "go:link.abihashbytes" {
            hashbytes = sym
        }
    }
    if hashbytes.name == "" {
        t.common.errorf("no symbol called go:link.abihashbytes")
        return
    }
    if elf::st_bind(hashbytes.info) != elf::STB_LOCAL {
        t.common.errorf("%s has incorrect binding %v, want STB_LOCAL", hashbytes.name, elf::st_bind(hashbytes.info))
    }
    if f.sections[hashbytes.section] != note.section {
        t.common.errorf("%s has incorrect section %v, want %s", hashbytes.name, f.sections[hashbytes.section].section_header.name, note.section.section_header.name)
    }
    if hashbytes.value - note.section.section_header.addr != 16 {
        t.common.errorf("%s has incorrect offset into section %d, want 16", hashbytes.name, hashbytes.value - note.section.section_header.addr)
    }
}

// A Go shared library contains a note indicating which other Go shared libraries it
// was linked against in an unmapped section.
function test_deps_note(mutable t: &testing::T, f: &elf::File, note: &Note) {
    if note.section.section_header.flags != 0 {
        t.common.errorf("package list section has flags %v, want 0", note.section.section_header.flags)
    }
    if is_offset_loaded(f, note.section.section_header.offset) {
        t.common.errorf("package list section contained in PT_LOAD segment")
    }
    if note.desc != soname {
        t.common.errorf("incorrect dependency list %q, want %q", note.desc, soname)
    }
}

// The shared library contains notes with defined contents; see above.
export function test_notes(mutable t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./depBase")
    let shlib = go_cmd(t, "list", "-f", "{{.Shlib}}", "-buildmode=shared", "-linkshared", "./depBase")
    let (mutable f, mutable err) = elf::open(shlib)
    if err != nil {
        t.common.fatal(err)
    }
    defer f.close()
    let mutable notes: [&Note] = nil
    (notes, err) = read_notes(f)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable pkg_list_note_found = false
    let mutable abi_hash_note_found = false
    let mutable deps_note_found = false
    for note in notes {
        if note.name != "Go\x00\x00" {
            continue
        }
        when note.tag is {
            1 => {
                if pkg_list_note_found {
                    t.common.error("multiple package list notes")
                }
                test_pkg_list_note(t, f, note)
                pkg_list_note_found = true
            }
            2 => {
                if abi_hash_note_found {
                    t.common.error("multiple abi hash notes")
                }
                test_abi_hash_note(t, f, note)
                abi_hash_note_found = true
            }
            3 => {
                if deps_note_found {
                    t.common.error("multiple dependency list notes")
                }
                test_deps_note(t, f, note)
                deps_note_found = true
            }
        }
    }
    if not pkg_list_note_found {
        t.common.error("package list note not found")
    }
    if not abi_hash_note_found {
        t.common.error("abi hash note not found")
    }
    if not deps_note_found {
        t.common.error("deps note not found")
    }
}

// Build a GOPATH package (depBase) into a shared library that links against the goroot
// runtime, another package (dep2) that links against the first, and an
// executable that links against dep2.
export function test_two_gopath_shlibs(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./depBase")
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./dep2")
    go_cmd(t, "install", "-linkshared", "./exe2")
    run(t, "executable linked to GOPATH library", "../../bin/exe2")
}

export function test_three_gopath_shlibs(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./depBase")
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./dep2")
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./dep3")
    go_cmd(t, "install", "-linkshared", "./exe3")
    run(t, "executable linked to GOPATH library", "../../bin/exe3")
}

// If gccgo is not available or not new enough, call t.Skip.
function require_gccgo(mutable t: &testing::T) {
    t.common.helper()
    if runtime::GOARCH == "ppc64" or runtime::GOARCH == "ppc64le" {
        t.common.skip("gccgo test skipped on PPC64 until issue #60798 is resolved")
    }
    let mutable gccgo_name = os::getenv("GCCGO")
    if gccgo_name == "" {
        gccgo_name = "gccgo"
    }
    let (gccgo_path, mutable err) = exec::look_path(gccgo_name)
    if err != nil {
        t.common.skip("gccgo not found")
    }
    let mutable cmd = exec::command(gccgo_path, "-dumpversion")
    let mutable output: [byte] = nil
    (output, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("%s -dumpversion failed: %v\n%s", gccgo_path, err, output)
    }
    let dot = bytes::index(output, ['.'])
    if dot > 0 {
        output = output[..<dot]
    }
    let mutable major: integer = 0
    (major, err) = strconv::atoi(strings::trim_space(output as string))
    if err != nil {
        t.common.skipf("can't parse gccgo version number %s", output)
    }
    if major < 5 {
        t.common.skipf("gccgo too old (%s)", strings::trim_space(output as string))
    }
    let mutable gomod: [byte] = nil
    (gomod, err) = exec::command("go", "env", "GOMOD").output()
    if err != nil {
        t.common.fatalf("go env GOMOD: %v", err)
    }
    if bytes::trim_space(gomod).length() > 0 {
        t.common.skipf("gccgo not supported in module mode; see golang.org/issue/30344")
    }
}

// Build a GOPATH package into a shared library with gccgo and an executable that
// links against it.
export function test_go_path_shlib_gccgo(t: &testing::T) {
    global_skip(t)
    require_gccgo(t)
    let libgo_re = regexp::must_compile("libgo.so.[0-9]+")
    go_cmd(t, "install", "-compiler=gccgo", "-buildmode=shared", "-linkshared", "./depBase")
    let shlib = go_cmd(t, "list", "-compiler=gccgo", "-buildmode=shared", "-linkshared", "-f", "{{.Shlib}}", "./depBase")
    assert_is_linked_to_regexp(t, shlib, libgo_re)
    go_cmd(t, "install", "-compiler=gccgo", "-linkshared", "./exe")
    assert_is_linked_to_regexp(t, "../../bin/exe", libgo_re)
    assert_is_linked_to(t, "../../bin/exe", filepath::base(shlib))
    assert_has_r_path(t, "../../bin/exe", filepath::dir(shlib))
    run(t, "gccgo-built", "../../bin/exe")
}

// The gccgo version of TestTwoGopathShlibs: build a GOPATH package into a shared
// library with gccgo, another GOPATH package that depends on the first and an
// executable that links the second library.
export function test_two_gopath_shlibs_gccgo(t: &testing::T) {
    global_skip(t)
    require_gccgo(t)
    let libgo_re = regexp::must_compile("libgo.so.[0-9]+")
    go_cmd(t, "install", "-compiler=gccgo", "-buildmode=shared", "-linkshared", "./depBase")
    go_cmd(t, "install", "-compiler=gccgo", "-buildmode=shared", "-linkshared", "./dep2")
    go_cmd(t, "install", "-compiler=gccgo", "-linkshared", "./exe2")
    let dep2 = go_cmd(t, "list", "-compiler=gccgo", "-buildmode=shared", "-linkshared", "-f", "{{.Shlib}}", "./dep2")
    let dep_base = go_cmd(t, "list", "-compiler=gccgo", "-buildmode=shared", "-linkshared", "-f", "{{.Shlib}}", "./depBase")
    assert_is_linked_to_regexp(t, dep_base, libgo_re)
    assert_is_linked_to_regexp(t, dep2, libgo_re)
    assert_is_linked_to(t, dep2, filepath::base(dep_base))
    assert_is_linked_to_regexp(t, "../../bin/exe2", libgo_re)
    assert_is_linked_to(t, "../../bin/exe2", filepath::base(dep2))
    assert_is_linked_to(t, "../../bin/exe2", filepath::base(dep_base))
    run(t, "gccgo-built", "../../bin/exe2")
}

// Testing rebuilding of shared libraries when they are stale is a bit more
// complicated that it seems like it should be. First, we make everything "old": but
// only a few seconds old, or it might be older than gc (or the runtime source) and
// everything will get rebuilt. Then define a timestamp slightly newer than this
// time, which is what we set the mtime to of a file to cause it to be seen as new,
// and finally another slightly even newer one that we can compare files against to
// see if they have been rebuilt.
let old_time = time::now().add(-9 * time::SECOND)

let nearly_new = time::now().add(-6 * time::SECOND)

let stamp_time = time::now().add(-3 * time::SECOND)

// reset_file_stamps makes "everything" (bin, src, pkg from GOPATH and the
// test-specific parts of GOROOT) appear old.
function reset_file_stamps() {
    let chtime = function(path: string, info: os::FileInfo, err: Error) -> Error {
        return os::chtimes(path, old_time, old_time)
    }
    let reset = function(path: string) {
        {
            let err = filepath::walk(path, chtime)
            if err != nil {
                log::panicf("resetFileStamps failed: %v", err)
            }
        }
    }
    reset("../../bin")
    reset("../../pkg")
    reset("../../src")
    reset(goroot_install_dir)
}

// touch changes path and returns a function that changes it back.
// It also sets the time of the file, so that we can see if it is rewritten.
function touch(mutable t: &testing::T, path: string) -> () -> unit {
    t.common.helper()
    let (mutable data, mutable err) = os::read_file(path)
    if err != nil {
        t.common.fatal(err)
    }
    let old = ([byte])::with_length(data.length())
    old.copy_from(data)
    if bytes::has_prefix(data, "!<arch>\n" as [byte]) {
        // Change last digit of build ID.
        // (Content ID in the new content-based build IDs.)
        const MARKER = "build id \""
        let mutable i = bytes::index(data, MARKER as [byte])
        if i < 0 {
            t.common.fatal("cannot find build id in archive")
        }
        let j = bytes::index_byte(data[i + MARKER.length()..], '"')
        if j < 0 {
            t.common.fatal("cannot find build id in archive")
        }
        i += MARKER.length() + j - 1
        if data[i] == 'a' {
            data[i] = 'b'
        } else {
            data[i] = 'a'
        }
    } else {
        data = data.appending('\n')
    }
    let mutable fi: os::FileInfo = nil
    (fi, err) = os::lstat(path)
    if err == nil and not fi.mode().is_regular() {
        (fi, err) = os::stat(path)
        {
            let err = os::remove(path)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
    if err != nil {
        t.common.fatal(err)
    }
    let perm = fi.mode().perm() | 0o200
    {
        let err = os::write_file(path, data, perm)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::chtimes(path, nearly_new, nearly_new)
        if err != nil {
            t.common.fatal(err)
        }
    }
    return function() {
        {
            let err = os::write_file(path, old, perm)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
}

// is_new returns if the path is newer than the time stamp used by touch.
function is_new(mutable t: &testing::T, path: string) -> boolean {
    t.common.helper()
    let (fi, err) = os::stat(path)
    if err != nil {
        t.common.fatal(err)
    }
    return fi.mod_time().after(stamp_time)
}

// Fail unless path has been rebuilt (i.e. is newer than the time stamp used by
// isNew)
export function assert_rebuilt(mutable t: &testing::T, msg: string, path: string) {
    t.common.helper()
    if not is_new(t, path) {
        t.common.errorf("%s was not rebuilt (%s)", msg, path)
    }
}

// Fail if path has been rebuilt (i.e. is newer than the time stamp used by isNew)
export function assert_not_rebuilt(mutable t: &testing::T, msg: string, path: string) {
    t.common.helper()
    if is_new(t, path) {
        t.common.errorf("%s was rebuilt (%s)", msg, path)
    }
}

export function test_rebuilding(mutable t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./depBase")
    go_cmd(t, "install", "-linkshared", "./exe")
    let info = strings::fields(go_cmd(t, "list", "-buildmode=shared", "-linkshared", "-f", "{{.Target}} {{.Shlib}}", "./depBase"))
    if info.length() != 2 {
        t.common.fatalf("go list failed to report Target and/or Shlib")
    }
    let target = info[0]
    let shlib = info[1]
    t.run("newsource", function(t: &testing::T) {
        reset_file_stamps()
        let cleanup = touch(t, "./depBase/dep.go")
        defer function() {
            cleanup()
            go_cmd(t, "install", "-linkshared", "./exe")
        }()
        go_cmd(t, "install", "-linkshared", "./exe")
        assert_rebuilt(t, "new source", target)
        assert_rebuilt(t, "new source", shlib)
    })
    t.run("newarchive", function(t: &testing::T) {
        reset_file_stamps()
        assert_not_rebuilt(t, "new .a file before build", target)
        go_cmd(t, "list", "-linkshared", "-f={{.ImportPath}} {{.Stale}} {{.StaleReason}} {{.Target}}", "./depBase")
        assert_not_rebuilt(t, "new .a file before build", target)
        let cleanup = touch(t, target)
        defer function() {
            cleanup()
            go_cmd(t, "install", "-v", "-linkshared", "./exe")
        }()
        go_cmd(t, "install", "-v", "-linkshared", "./exe")
        assert_not_rebuilt(t, "new .a file", target)
        assert_rebuilt(t, "new .a file", shlib)
    })
}

function append_file(mutable t: &testing::T, path: string, content: string) {
    t.common.helper()
    let (mutable f, mutable err) = os::open_file(path, os::O_WRONLY | os::O_APPEND, 0o660)
    if err != nil {
        t.common.fatalf("os.OpenFile failed: %v", err)
    }
    defer function() {
        let err = f.close()
        if err != nil {
            t.common.fatalf("f.Close failed: %v", err)
        }
    }()
    (_, err) = f.write_string(content)
    if err != nil {
        t.common.fatalf("f.WriteString failed: %v", err)
    }
}

function create_file(mutable t: &testing::T, path: string, content: string) {
    t.common.helper()
    let (mutable f, mutable err) = os::open_file(path, os::O_WRONLY | os::O_CREATE | os::O_EXCL, 0o644)
    if err != nil {
        t.common.fatalf("os.OpenFile failed: %v", err)
    }
    (_, err) = f.write_string(content)
    {
        let close_err = f.close()
        if err == nil {
            err = close_err
        }
    }
    if err != nil {
        t.common.fatalf("WriteString failed: %v", err)
    }
}

export function test_abi_checking(mutable t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./depBase")
    go_cmd(t, "install", "-linkshared", "./exe")
    reset_file_stamps()
    create_file(t, "./depBase/break.go", "package depBase\nfunc ABIBreak() {}\n")
    defer os::remove("./depBase/break.go")
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./depBase")
    let mutable c = exec::command("../../bin/exe")
    let (output, mutable err) = c.combined_output()
    if err == nil {
        t.common.fatal("executing exe did not fail after ABI break")
    }
    let mutable scanner = bufio::new_scanner(bytes::new_reader(output))
    let mutable found_msg = false
    const WANT_PREFIX = "abi mismatch detected between the executable and lib"
    while scanner.scan() {
        if strings::has_prefix(scanner.text(), WANT_PREFIX) {
            found_msg = true
            break
        }
    }
    {
        err = scanner.err()
        if err != nil {
            t.common.errorf("scanner encountered error: %v", err)
        }
    }
    if not found_msg {
        t.common.fatalf("exe failed, but without line %q; got output:\n%s", WANT_PREFIX, output)
    }
    go_cmd(t, "install", "-linkshared", "./exe")
    run(t, "rebuilt exe", "../../bin/exe")
    reset_file_stamps()
    create_file(t, "./depBase/dep2.go", "package depBase\nfunc noABIBreak() {}\n")
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./depBase")
    run(t, "after non-ABI breaking change", "../../bin/exe")
}

// If a package 'explicit' imports a package 'implicit', building
// 'explicit' into a shared library implicitly includes implicit in
// the shared library. Building an executable that imports both
// explicit and implicit builds the code from implicit into the
// executable rather than fetching it from the shared library. The
// link still succeeds and the executable still runs though.
export function test_implicit_inclusion(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./explicit")
    go_cmd(t, "install", "-linkshared", "./implicitcmd")
    run(t, "running executable linked against library that contains same package as it", "../../bin/implicitcmd")
}

// Tests to make sure that the type fields of empty interfaces and itab
// fields of nonempty interfaces are unique even across modules,
// so that interface equality works correctly.
export function test_interface(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./iface_a")
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./iface_b")
    go_cmd(t, "install", "-linkshared", "./iface")
    run(t, "running type/itab uniqueness tester", "../../bin/iface")
}

// Access a global variable from a library.
export function test_global(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./globallib")
    go_cmd(t, "install", "-linkshared", "./global")
    run(t, "global executable", "../../bin/global")
    assert_is_linked_to(t, "../../bin/global", soname)
    assert_has_r_path(t, "../../bin/global", goroot_install_dir)
}

// Run a test using -linkshared of an installed shared package.
// Issue 26400.
export function test_test_installed_shared(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "test", "-linkshared", "-test.short", "sync/atomic")
}

// Test generated pointer method with -linkshared.
// Issue 25065.
export function test_generated_method(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./issue25065")
}

// Test use of shared library struct with generated hash function.
// Issue 30768.
export function test_generated_hash(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./issue30768/issue30768lib")
    go_cmd(t, "test", "-linkshared", "./issue30768")
}

// Test that packages can be added not in dependency order (here a depends on b, and a adds
// before b). This could happen with e.g. go build -buildmode=shared std. See issue 39777.
export function test_package_order(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./issue39777/a", "./issue39777/b")
}

// Test that GC data are generated correctly by the linker when it needs a type defined in
// a shared library. See issue 39927.
export function test_gc_data(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./gcdata/p")
    go_cmd(t, "build", "-linkshared", "./gcdata/main")
    run_with_env(t, "running gcdata/main", ["GODEBUG=clobberfree=1"], "./main")
}

// Test that we don't decode type symbols from shared libraries (which has no data,
// causing panic). See issue 44031.
export function test_issue44031(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./issue44031/a")
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./issue44031/b")
    go_cmd(t, "run", "-linkshared", "./issue44031/main")
}

// Test that we use a variable from shared libraries (which implement an
// interface in shared libraries.). A weak reference is used in the itab
// in main process. It can cause unreachable panic. See issue 47873.
export function test_issue47873(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./issue47837/a")
    go_cmd(t, "run", "-linkshared", "./issue47837/main")
}

export function test_issue62277(t: &testing::T) {
    global_skip(t)
    go_cmd(t, "install", "-buildmode=shared", "-linkshared", "./issue62277/p")
    go_cmd(t, "test", "-linkshared", "./issue62277")
}

// Test that we can build std in shared mode.
export function test_std(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skip in short mode")
    }
    global_skip(t)
    t.parallel()
    let tmp_dir = t.common.temp_dir()
    run_with_env(t, "building std", ["GOROOT=" + old_goroot, "GOEXPERIMENT=nosimd"], filepath::join(old_goroot, "bin", "go"), "install", "-buildmode=shared", "-pkgdir=" + tmp_dir, "std")
    run_with_env(t, "testing issue #58966", ["GOROOT=" + old_goroot, "GOEXPERIMENT=nosimd"], filepath::join(old_goroot, "bin", "go"), "run", "-linkshared", "-pkgdir=" + tmp_dir, "./issue58966/main.go")
}
