// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/testcshared/cshared_test.go
module cshared_test

import bufio
import bytes
import cmd.cgo.internal.cgotest
import cmp
import debug.elf
import debug.pe
import encoding.binary
import flag
import fmt
import internal.testenv
import log
import os
import os.exec
import path.filepath
import runtime
import strings
import sync
import testing
import unicode

let mutable global_skip = function(t: &testing::T) {
}

// C compiler with args (from $(go env CC) $(go env GOGCCFLAGS)).
let mutable cc: [string] = nil

// ".exe" on Windows.
let mutable exe_suffix: string = ""

export let mutable goos: string = ""

export let mutable goarch: string = ""

export let mutable goroot: string = ""

let mutable installdir: string = ""

let mutable libgoname: string = ""

export function test_main(m: &testing::M) {
    os::exit(test_main_inner(m))
}

function test_main_inner(mutable m: &testing::M) -> integer {
    log::set_flags(log::LSHORTFILE)
    flag::parse()
    if testing::short() and testenv::builder() == "" {
        global_skip = function(mutable t: &testing::T) {
            t.common.skip("short mode and $GO_BUILDER_NAME not set")
        }
        return m.run()
    }
    if runtime::GOOS == "linux" {
        {
            let (_, err) = os::stat("/etc/alpine-release")
            if err == nil {
                global_skip = function(mutable t: &testing::T) {
                    t.common.skip("skipping failing test on alpine - go.dev/issue/19938")
                }
                return m.run()
            }
        }
    }
    if not testenv::has_go_build() {
        global_skip = function(mutable t: &testing::T) {
            t.common.skip("no go build")
        }
        return m.run()
    }
    goos = go_env("GOOS")
    goarch = go_env("GOARCH")
    goroot = go_env("GOROOT")
    {
        let (_, err) = os::stat(goroot)
        if os::is_not_exist(err) {
            log::fatalf("Unable able to find GOROOT at '%s'", goroot)
        }
    }
    cc = [go_env("CC")]
    let out = go_env("GOGCCFLAGS")
    let mutable quote = '\000'
    let mutable start = 0
    let mutable last_space = true
    let mutable backslash = false
    let s = out
    for (i, c) in s {
        if quote == '\000' and unicode::is_space(c) {
            if not last_space {
                cc = cc.appending(s[start..<i])
                last_space = true
            }
        } else {
            if last_space {
                start = i
                last_space = false
            }
            if quote == '\000' and not backslash and (c == '"' or c == '\'') {
                quote = c
                backslash = false
            } else if not backslash and quote == c {
                quote = '\000'
            } else if (quote == '\000' or quote == '"') and not backslash and c == '\\' {
                backslash = true
            } else {
                backslash = false
            }
        }
    }
    if not last_space {
        cc = cc.appending(s[start..])
    }
    when goos is {
        "darwin" | "ios" => {
            cc = cc.extend(["-framework", "CoreFoundation", "-framework", "Foundation"])
        }
        "android" => {
            cc = cc.appending("-pie")
        }
    }
    let mutable libgodir = goos + "_" + goarch
    when goos is {
        "darwin" | "ios" => {
            if goarch == "arm64" {
                libgodir += "_shared"
            }
        }
        "dragonfly" | "freebsd" | "linux" | "netbsd" | "openbsd" | "solaris" | "illumos" => {
            libgodir += "_shared"
        }
    }
    cc = cc.appending_all(["-I", filepath::join("pkg", libgodir)])
    cc = cc[..<cc.length()].clip()
    if goos == "windows" {
        exe_suffix = ".exe"
    }
    let (gopath, err) = os::mkdir_temp("", "cshared_test")
    if err != nil {
        log::panic(err)
    }
    defer os::remove_all(gopath)
    os::setenv("GOPATH", gopath)
    let mod_root = filepath::join(gopath, "src", "testcshared")
    {
        let err = cgotest::overlay_dir(mod_root, "testdata")
        if err != nil {
            log::panic(err)
        }
    }
    {
        let err = os::chdir(mod_root)
        if err != nil {
            log::panic(err)
        }
    }
    os::setenv("PWD", mod_root)
    {
        let err = os::write_file("go.mod", "module testcshared\n" as [byte], 0o666)
        if err != nil {
            log::panic(err)
        }
    }
    defer function() {
        if installdir != "" {
            let err = os::remove_all(installdir)
            if err != nil {
                log::panic(err)
            }
        }
    }()
    return m.run()
}

function go_env(key: string) -> string {
    let (out, err) = exec::command("go", "env", key).output()
    if err != nil {
        log::printf("go env %s failed:\n%s", key, err)
        log::panicf("%s", (assert_as<&exec::ExitError>(err)).stderr)
    }
    return strings::trim_space(out as string)
}

function cmd_to_run(name: string) -> string {
    return "./" + name + exe_suffix
}

function run(mutable t: &testing::T, extra_env: [string], args: [string]...) -> string {
    t.common.helper()
    let mutable cmd = exec::command(args[0], args[1..]...)
    if extra_env.length() > 0 {
        cmd.env = os::environ().extend(extra_env)
    }
    let mutable stderr = &strings::Builder {}
    cmd.stderr = stderr
    if goos != "windows" {
        cmd.extra_files = ([&os::File])::with_length(28)
    }
    t.common.logf("run: %v", args)
    let (out, err) = cmd.output()
    if stderr.len() > 0 {
        t.common.logf("stderr:\n%s", stderr)
    }
    if err != nil {
        t.common.fatalf("command failed: %v\n%v\n%s\n", args, err, out)
    }
    return out as string
}

function run_exe(mutable t: &testing::T, extra_env: [string], args: [string]...) -> string {
    t.common.helper()
    return run(t, extra_env, args...)
}

function run_cc(mutable t: &testing::T, args: [string]...) -> string {
    t.common.helper()
    return run(t, nil, (nil as [string]).extend(cc).extend(args)...)
}

function create_headers() -> Error {
    let (obj_dir, mutable err) = os::mkdir_temp("", "testcshared_obj")
    if err != nil {
        return err
    }
    defer os::remove_all(obj_dir)
    let mutable args = ["go", "tool", "cgo", "-objdir", obj_dir, "-exportheader", "p.h", filepath::join(".", "p", "p.go")]
    let mutable cmd = exec::command(args[0], args[1..]...)
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        return fmt::errorf("command failed: %v\n%v\n%s\n", args, err, out)
    }
    (installdir, err) = os::mkdir_temp("", "testcshared")
    if err != nil {
        return err
    }
    libgoname = "libgo.a"
    args = ["go", "build", "-buildmode=c-shared", "-o", filepath::join(installdir, libgoname), "./libgo"]
    cmd = exec::command(args[0], args[1..]...)
    (out, err) = cmd.combined_output()
    if err != nil {
        return fmt::errorf("command failed: %v\n%v\n%s\n", args, err, out)
    }
    args = [
        "go", "build", "-buildmode=c-shared", "-installsuffix", "testcshared", "-o", libgoname,
        filepath::join(".", "libgo", "libgo.go")
    ]
    if goos == "windows" and strings::has_suffix(args[6], ".a") {
        args[6] = strings::trim_suffix(args[6], ".a") + ".dll"
    }
    cmd = exec::command(args[0], args[1..]...)
    (out, err) = cmd.combined_output()
    if err != nil {
        return fmt::errorf("command failed: %v\n%v\n%s\n", args, err, out)
    }
    if goos == "windows" {
        err = os::write_file("libgo.def", "LIBRARY libgo.dll\nEXPORTS\n\tDidInitRun\n\tDidMainRun\n\tDivu\n\tFromPkg\n" as [byte], 0o644)
        if err != nil {
            return fmt::errorf("unable to write def file: %v", err)
        }
        (out, err) = exec::command(cc[0], cc[1..].appending("-print-prog-name=dlltool")...).combined_output()
        if err != nil {
            return fmt::errorf("unable to find dlltool path: %v\n%s\n", err, out)
        }
        let mutable dlltoolpath = strings::trim_space(out as string)
        if filepath::ext(dlltoolpath) == "" {
            {
                let (lp, err) = exec::look_path(dlltoolpath)
                if err == nil {
                    dlltoolpath = lp
                }
            }
        }
        let mutable args = [dlltoolpath, "-D", args[6], "-l", libgoname, "-d", "libgo.def"]
        if filepath::ext(dlltoolpath) == "" {
            let (dlltool_contents, err) = os::read_file(args[0])
            if err != nil {
                return fmt::errorf("unable to read dlltool: %v\n", err)
            }
            if bytes::has_prefix(dlltool_contents, "#!/bin/sh" as [byte]) and bytes::contains(dlltool_contents, "llvm-dlltool" as [byte]) {
                let (base, name) = filepath::split(args[0])
                args[0] = filepath::join(base, "llvm-dlltool")
                let mutable machine: string = ""
                {
                    let (prefix, _, _) = strings::cut(name, "-")
                    when prefix is {
                        "i686" => {
                            machine = "i386"
                        }
                        "x86_64" => {
                            machine = "i386:x86-64"
                        }
                        "armv7" => {
                            machine = "arm"
                        }
                        "aarch64" => {
                            machine = "arm64"
                        }
                    }
                }
                if machine.length() > 0 {
                    args = args.appending_all(["-m", machine])
                }
            }
        }
        (out, err) = exec::command(args[0], args[1..]...).combined_output()
        if err != nil {
            return fmt::errorf("unable to run dlltool to create import library: %v\n%s\n", err, out)
        }
    }
    return nil
}

let mutable headers_once = sync::Once {}

let mutable headers_err: Error = nil

function create_headers_once(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-shared")
    headers_once.do(function() {
        headers_err = create_headers()
    })
    if headers_err != nil {
        t.common.helper()
        t.common.fatal(headers_err)
    }
}

// test0: exported symbols in shared lib are accessible.
export function test_exported_symbols(mutable t: &testing::T) {
    global_skip(t)
    testenv::must_have_cgo(t)
    testenv::must_have_exec(t)
    t.parallel()
    let cmd = "testp0"
    let bin = cmd_to_run(cmd)
    create_headers_once(t)
    run_cc(t, "-I", installdir, "-o", cmd, "main0.c", libgoname)
    defer os::remove(bin)
    let out = run_exe(t, ["LD_LIBRARY_PATH=."], bin)
    if strings::trim_space(out) != "PASS" {
        t.common.error(out)
    }
}

function check_number_of_exported_symbols_windows(mutable t: &testing::T, mutable exported_symbols: integer, want_all: boolean) {
    t.parallel()
    let tmpdir = t.common.temp_dir()
    let mutable prog = "\npackage main\nimport \"C\"\nfunc main() {}\n"
    for i in 0..<exported_symbols {
        prog += fmt::sprintf("\n//export GoFunc%d\nfunc GoFunc%d() {}\n", i, i)
    }
    let srcfile = filepath::join(tmpdir, "test.go")
    let objfile = filepath::join(tmpdir, "test.dll")
    {
        let err = os::write_file(srcfile, prog as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable argv = ["build", "-buildmode=c-shared"]
    if want_all {
        argv = argv.appending_all(["-ldflags", "-extldflags=-Wl,--export-all-symbols"])
    }
    argv = argv.appending_all(["-o", objfile, srcfile])
    let (out, mutable err) = exec::command(testenv::go_tool_path(t), argv...).combined_output()
    if err != nil {
        t.common.fatalf("build failure: %s\n%s\n", err, out as string)
    }
    let mutable f: &pe::File = nil
    (f, err) = pe::open(objfile)
    if err != nil {
        t.common.fatalf("pe.Open failed: %v", err)
    }
    defer f.close()
    let (_, pe64) = try_as<&pe::OptionalHeader64>(f.optional_header)
    let mutable idd = pe::DataDirectory {}
    if pe64 {
        idd = (assert_as<&pe::OptionalHeader64>(f.optional_header)).data_directory[pe::IMAGE_DIRECTORY_ENTRY_EXPORT]
    } else {
        idd = (assert_as<&pe::OptionalHeader32>(f.optional_header)).data_directory[pe::IMAGE_DIRECTORY_ENTRY_EXPORT]
    }
    let mutable section: &pe::Section = nil
    for s in f.sections {
        if s.section_header.offset == 0 {
            continue
        }
        if s.section_header.virtual_address <= idd.virtual_address and idd.virtual_address - s.section_header.virtual_address < s.section_header.virtual_size {
            section = s
            break
        }
    }
    if section == nil {
        t.common.fatal("no section contains export directory")
    }
    let mutable d: [byte] = nil
    (d, err) = section.data()
    if err != nil {
        t.common.fatal(err)
    }
    d = d[idd.virtual_address - section.section_header.virtual_address..]
    // TODO: deduplicate this struct from cmd/link/internal/ld/pe.go
    struct IMAGE_EXPORT_DIRECTORY {
        _pad0: [uint32; 2],
        _pad1: [uint16; 2],
        _pad2: [uint32; 2],
        export number_of_functions: uint32,
        export number_of_names: uint32,
        _pad3: [uint32; 3],
    }
    let mutable e = IMAGE_EXPORT_DIRECTORY {}
    {
        let err = binary::read(bytes::new_reader(d), binary::little_endian, &e)
        if err != nil {
            t.common.fatalf("binary.Read failed: %v", err)
        }
    }
    exported_symbols = cmp::or_else(exported_symbols, 1)
    if want_all {
        if e.number_of_names <= exported_symbols as uint32 {
            t.common.errorf("got %d exported names, want > %d", e.number_of_names, exported_symbols)
        }
    } else {
        if e.number_of_names != exported_symbols as uint32 {
            t.common.errorf("got %d exported names, want %d", e.number_of_names, exported_symbols)
        }
    }
}

export function test_number_of_exported_functions(mutable t: &testing::T) {
    if goos != "windows" {
        t.common.skip("skipping windows only test")
    }
    global_skip(t)
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-shared")
    t.parallel()
    for i in 0..<3 {
        t.run(fmt::sprintf("OnlyExported/%d", i), function(t: &testing::T) {
            check_number_of_exported_symbols_windows(t, i, false)
        })
        t.run(fmt::sprintf("All/%d", i), function(t: &testing::T) {
            check_number_of_exported_symbols_windows(t, i, true)
        })
    }
}

// test1: shared library can be dynamically loaded and exported symbols are accessible.
export function test_exported_symbols_with_dynamic_load(mutable t: &testing::T) {
    if goos == "windows" {
        t.common.skipf("Skipping on %s", goos)
    }
    global_skip(t)
    testenv::must_have_cgo(t)
    testenv::must_have_exec(t)
    t.parallel()
    let cmd = "testp1"
    let bin = cmd_to_run(cmd)
    create_headers_once(t)
    if goos != "freebsd" {
        run_cc(t, "-o", cmd, "main1.c", "-ldl")
    } else {
        run_cc(t, "-o", cmd, "main1.c")
    }
    defer os::remove(bin)
    let out = run_exe(t, nil, bin, "./" + libgoname)
    if strings::trim_space(out) != "PASS" {
        t.common.error(out)
    }
}

// test2: tests libgo2 which does not export any functions.
export function test_unexported_symbols(mutable t: &testing::T) {
    if goos == "windows" {
        t.common.skipf("Skipping on %s", goos)
    }
    global_skip(t)
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-shared")
    t.parallel()
    let cmd = "testp2"
    let bin = cmd_to_run(cmd)
    let libname = "libgo2.a"
    run(t, nil, "go", "build", "-buildmode=c-shared", "-installsuffix", "testcshared", "-o", libname, "./libgo2")
    let mutable link_flags = "-Wl,--no-as-needed"
    if goos == "darwin" or goos == "ios" {
        link_flags = ""
    }
    run_cc(t, "-o", cmd, "main2.c", link_flags, libname)
    defer os::remove(libname)
    defer os::remove(bin)
    let out = run_exe(t, ["LD_LIBRARY_PATH=."], bin)
    if strings::trim_space(out) != "PASS" {
        t.common.error(out)
    }
}

// test3: tests main.main is exported on android.
export function test_main_exported_on_android(mutable t: &testing::T) {
    global_skip(t)
    testenv::must_have_cgo(t)
    testenv::must_have_exec(t)
    t.parallel()
    when goos is {
        "android" => {
            break
        }
        _ => {
            t.common.logf("Skipping on %s", goos)
            return
        }
    }
    let cmd = "testp3"
    let bin = cmd_to_run(cmd)
    create_headers_once(t)
    run_cc(t, "-o", cmd, "main3.c", "-ldl")
    defer os::remove(bin)
    let out = run_exe(t, nil, bin, "./" + libgoname)
    if strings::trim_space(out) != "PASS" {
        t.common.error(out)
    }
}

function test_signal_handlers_inner(mutable t: &testing::T, pkgname: string, cfile: string, cmd: string) {
    if goos == "windows" {
        t.common.skipf("Skipping on %s", goos)
    }
    global_skip(t)
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-shared")
    let libname = pkgname + ".a"
    run(t, nil, "go", "build", "-buildmode=c-shared", "-installsuffix", "testcshared", "-o", libname, pkgname)
    if goos != "freebsd" {
        run_cc(t, "-pthread", "-o", cmd, cfile, "-ldl")
    } else {
        run_cc(t, "-pthread", "-o", cmd, cfile)
    }
    let bin = cmd_to_run(cmd)
    defer os::remove(libname)
    defer os::remove(bin)
    defer os::remove(pkgname + ".h")
    let mutable args = [bin, "./" + libname]
    if testing::verbose() {
        args = args.appending("verbose")
    }
    let out = run_exe(t, nil, args...)
    if strings::trim_space(out) != "PASS" {
        t.common.errorf("%v%s", args, out)
    }
}

// test4: test signal handlers
export function test_signal_handlers(mutable t: &testing::T) {
    t.parallel()
    test_signal_handlers_inner(t, "./libgo4", "main4.c", "testp4")
}

// test5: test signal handlers with os/signal.Notify
export function test_signal_handlers_with_notify(mutable t: &testing::T) {
    t.parallel()
    test_signal_handlers_inner(t, "./libgo5", "main5.c", "testp5")
}

export function test_pie(mutable t: &testing::T) {
    when goos is {
        "linux" | "android" => {
            break
        }
        _ => {
            t.common.skipf("Skipping on %s", goos)
        }
    }
    global_skip(t)
    t.parallel()
    create_headers_once(t)
    let (mutable f, mutable err) = elf::open(libgoname)
    if err != nil {
        t.common.fatalf("elf.Open failed: %v", err)
    }
    defer f.close()
    let mutable ds = f.section_by_type(elf::SHT_DYNAMIC)
    if ds == nil {
        t.common.fatalf("no SHT_DYNAMIC section")
    }
    let mutable d: [byte] = nil
    (d, err) = ds.data()
    if err != nil {
        t.common.fatalf("can't read SHT_DYNAMIC contents: %v", err)
    }
    while d.length() > 0 {
        let mutable tag: elf::DynTag = 0
        when f.file_header.class is {
            elf::ELFCLASS32 => {
                tag = f.file_header.byte_order.uint32(d[..<4]) as elf::DynTag
                d = d[8..]
            }
            elf::ELFCLASS64 => {
                tag = f.file_header.byte_order.uint64(d[..<8]) as elf::DynTag
                d = d[16..]
            }
        }
        if tag == elf::DT_TEXTREL {
            t.common.fatalf("%s has DT_TEXTREL flag", libgoname)
        }
    }
}

// Test that installing a second time recreates the header file.
export function test_cached_install(mutable t: &testing::T) {
    global_skip(t)
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-shared")
    let (tmpdir, mutable err) = os::mkdir_temp("", "cshared")
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove_all(tmpdir)
    copy_file(t, filepath::join(tmpdir, "src", "testcshared", "go.mod"), "go.mod")
    copy_file(t, filepath::join(tmpdir, "src", "testcshared", "libgo", "libgo.go"), filepath::join("libgo", "libgo.go"))
    copy_file(t, filepath::join(tmpdir, "src", "testcshared", "p", "p.go"), filepath::join("p", "p.go"))
    let buildcmd = ["go", "install", "-x", "-buildmode=c-shared", "-installsuffix", "testcshared", "./libgo"]
    let mutable cmd = exec::command(buildcmd[0], buildcmd[1..]...)
    cmd.dir = filepath::join(tmpdir, "src", "testcshared")
    let env = cmd.environ().appending_all(["GOPATH=" + tmpdir, "GOBIN=" + filepath::join(tmpdir, "bin"), "GO111MODULE=off"])
    cmd.env = env
    t.common.log(buildcmd)
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    t.common.logf("%s", out)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable libgoh: string = ""
    let mutable ph: string = ""
    let walker = function(path: string, info: os::FileInfo, err: Error) -> Error {
        if err != nil {
            t.common.fatal(err)
        }
        let mutable ps: &string = nil
        when filepath::base(path) is {
            "libgo.h" => {
                ps = &libgoh
            }
            "p.h" => {
                ps = &ph
            }
        }
        if ps != nil {
            if *ps != "" {
                t.common.fatalf("%s found again", *ps)
            }
            *ps = path
        }
        return nil
    }
    {
        let err = filepath::walk(tmpdir, walker)
        if err != nil {
            t.common.fatal(err)
        }
    }
    if libgoh == "" {
        t.common.fatal("libgo.h not installed")
    }
    {
        let err = os::remove(libgoh)
        if err != nil {
            t.common.fatal(err)
        }
    }
    cmd = exec::command(buildcmd[0], buildcmd[1..]...)
    cmd.dir = filepath::join(tmpdir, "src", "testcshared")
    cmd.env = env
    t.common.log(buildcmd)
    (out, err) = cmd.combined_output()
    t.common.logf("%s", out)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let (_, err) = os::stat(libgoh)
        if err != nil {
            t.common.errorf("libgo.h not installed in second run: %v", err)
        }
    }
}

// copy_file copies src to dst.
function copy_file(mutable t: &testing::T, dst: string, src: string) {
    t.common.helper()
    let (data, err) = os::read_file(src)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let err = os::mkdir_all(filepath::dir(dst), 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(dst, data, 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
}

export function test_go2_c2_go(mutable t: &testing::T) {
    when goos is {
        "darwin" | "ios" | "windows" => {
            t.common.skipf("linking c-shared into Go programs not supported on %s; issue 29061, 49457", goos)
        }
        "android" => {
            t.common.skip("test fails on android; issue 29087")
        }
    }
    global_skip(t)
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-shared")
    t.parallel()
    let (tmpdir, err) = os::mkdir_temp("", "cshared-TestGo2C2Go")
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove_all(tmpdir)
    let mutable lib = filepath::join(tmpdir, "libtestgo2c2go.a")
    let mutable env: [string] = nil
    if goos == "windows" and strings::has_suffix(lib, ".a") {
        env = env.appending_all(["CGO_LDFLAGS=-Wl,--out-implib," + lib, "CGO_LDFLAGS_ALLOW=.*"])
        lib = strings::trim_suffix(lib, ".a") + ".dll"
    }
    run(t, env, "go", "build", "-buildmode=c-shared", "-o", lib, "./go2c2go/go")
    let mutable cgo_cflags = os::getenv("CGO_CFLAGS")
    if cgo_cflags != "" {
        cgo_cflags += " "
    }
    cgo_cflags += "-I" + tmpdir
    let mutable cgo_ldflags = os::getenv("CGO_LDFLAGS")
    if cgo_ldflags != "" {
        cgo_ldflags += " "
    }
    cgo_ldflags += "-L" + tmpdir + " -ltestgo2c2go"
    let goenv = ["CGO_CFLAGS=" + cgo_cflags, "CGO_LDFLAGS=" + cgo_ldflags]
    let mutable ld_lib_path = os::getenv("LD_LIBRARY_PATH")
    if ld_lib_path != "" {
        ld_lib_path += ":"
    }
    ld_lib_path += tmpdir
    let runenv = ["LD_LIBRARY_PATH=" + ld_lib_path]
    let mutable bin = filepath::join(tmpdir, "m1") + exe_suffix
    run(t, goenv, "go", "build", "-o", bin, "./go2c2go/m1")
    run_exe(t, runenv, bin)
    bin = filepath::join(tmpdir, "m2") + exe_suffix
    run(t, goenv, "go", "build", "-o", bin, "./go2c2go/m2")
    run_exe(t, runenv, bin)
}

export function test_issue36233(mutable t: &testing::T) {
    global_skip(t)
    testenv::must_have_cgo(t)
    t.parallel()
    let (tmpdir, mutable err) = os::mkdir_temp("", "cshared-TestIssue36233")
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove_all(tmpdir)
    const EXPORT_HEADER = "issue36233.h"
    run(t, nil, "go", "tool", "cgo", "-exportheader", EXPORT_HEADER, "-objdir", tmpdir, "./issue36233/issue36233.go")
    let mutable data: [byte] = nil
    (data, err) = os::read_file(EXPORT_HEADER)
    if err != nil {
        t.common.fatal(err)
    }
    let funcs: [struct { name: string, signature: string }] = [struct { name: string, signature: string } { name: "exportComplex64", signature: "GoComplex64 exportComplex64(GoComplex64 v)" }, struct { name: string, signature: string } { name: "exportComplex128", signature: "GoComplex128 exportComplex128(GoComplex128 v)" }, struct { name: string, signature: string } { name: "exportComplexfloat", signature: "GoComplex64 exportComplexfloat(GoComplex64 v)" }, struct { name: string, signature: string } { name: "exportComplexdouble", signature: "GoComplex128 exportComplexdouble(GoComplex128 v)" }]
    let mutable scanner = bufio::new_scanner(bytes::new_reader(data))
    let mutable found: integer = 0
    while scanner.scan() {
        let b = scanner.bytes()
        for fn in funcs {
            if bytes::contains(b, fn.name as [byte]) {
                found += 1
                if not bytes::contains(b, fn.signature as [byte]) {
                    t.common.errorf("function signature mismatch; got %q, want %q", b, fn.signature)
                }
            }
        }
    }
    {
        err = scanner.err()
        if err != nil {
            t.common.errorf("scanner encountered error: %v", err)
        }
    }
    if found != funcs.length() {
        t.common.error("missing functions")
    }
}

export function test_issue68411(mutable t: &testing::T) {
    global_skip(t)
    testenv::must_have_cgo(t)
    t.parallel()
    let tmpdir = t.common.temp_dir()
    const EXPORT_HEADER = "issue68411.h"
    run(t, nil, "go", "tool", "cgo", "-exportheader", EXPORT_HEADER, "-objdir", tmpdir, "./issue68411/issue68411.go")
    let (data, err) = os::read_file(EXPORT_HEADER)
    if err != nil {
        t.common.fatal(err)
    }
    let funcs: [struct { name: string, signature: string }] = [struct { name: string, signature: string } { name: "exportFuncWithNoParams", signature: "void exportFuncWithNoParams(void)" }, struct { name: string, signature: string } { name: "exportFuncWithParams", signature: "exportFuncWithParams(GoInt a, GoInt b)" }]
    let mutable found: integer = 0
    for line in bytes::lines(data) {
        for fn in funcs {
            if bytes::contains(line, fn.name as [byte]) {
                found += 1
                if not bytes::contains(line, fn.signature as [byte]) {
                    t.common.errorf("function signature mismatch; got %q, want %q", line, fn.signature)
                }
            }
        }
    }
    if found != funcs.length() {
        t.common.error("missing functions")
    }
}

export function test_symbolic_functions(mutable t: &testing::T) {
    global_skip(t)
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-shared")
    if goos != "linux" {
        t.common.skip("Skipping on non-Linux OS")
    }
    t.parallel()
    let tmpdir = t.common.temp_dir()
    let libname = filepath::join(tmpdir, "libbsymbolic.a")
    run(t, nil, "go", "build", "-buildmode=c-shared", "-installsuffix", "testcshared", "-ldflags=-extldflags=-Wl,-Bsymbolic-functions", "-o", libname, "./libgo")
}
