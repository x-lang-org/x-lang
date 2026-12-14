// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test uses various syscall.SIG* constants that are defined on Unix
// platforms and Windows.
//go:build unix || windows

// Translated from go1.27.5 src/cmd/cgo/internal/testcarchive/carchive_test.go
module carchive_test

import bufio
import bytes
import cmd.cgo.internal.cgotest
import debug.elf
import flag
import fmt
import internal.testenv
import io
import log
import os
import os.exec
import path.filepath
import regexp
import runtime
import strconv
import strings
import sync
import syscall
import testing
import time
import unicode

let mutable global_skip = function(t: testing::TB) {
}

// Program to run.
let mutable bin: [string] = nil

// C compiler with args (from $(go env CC) $(go env GOGCCFLAGS)).
let mutable cc: [string] = nil

// ".exe" on Windows.
let mutable exe_suffix: string = ""

export let mutable goos: string = ""

export let mutable goarch: string = ""

export let mutable gopath: string = ""

let mutable libgodir: string = ""

let mutable test_work: boolean = false

export function test_main(m: &testing::M) {
    flag::bool_var(&test_work, "testwork", false, "if true, log and preserve the test's temporary working directory")
    flag::parse()
    log::set_flags(log::LSHORTFILE)
    os::exit(test_main_inner(m))
}

function test_main_inner(mutable m: &testing::M) -> integer {
    if testing::short() and testenv::builder() == "" {
        global_skip = function(t: testing::TB) {
            t.skip("short mode and $GO_BUILDER_NAME not set")
        }
        return m.run()
    }
    if runtime::GOOS == "linux" {
        {
            let (_, err) = os::stat("/etc/alpine-release")
            if err == nil {
                global_skip = function(t: testing::TB) {
                    t.skip("skipping failing test on alpine - go.dev/issue/19938")
                }
                return m.run()
            }
        }
    }
    let mutable err: Error = nil
    (gopath, err) = os::mkdir_temp("", "carchive_test")
    if err != nil {
        log::panic(err)
    }
    if test_work {
        log::println(gopath)
    } else {
        defer os::remove_all(gopath)
    }
    os::setenv("GOPATH", gopath)
    let mod_root = filepath::join(gopath, "src", "testcarchive")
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
        let err = os::write_file("go.mod", "module testcarchive\n" as [byte], 0o666)
        if err != nil {
            log::panic(err)
        }
    }
    goos = go_env("GOOS")
    goarch = go_env("GOARCH")
    bin = cmd_to_run("./testp")
    let cc_out = go_env("CC")
    cc = [cc_out]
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
    if goos == "aix" {
        cc = cc.appending("-Wl,-bnoobjreorder")
    }
    if goos == "ios" {
        cc = cc.appending_all(["-framework", "CoreFoundation"])
    }
    let mutable libbase = goos + "_" + goarch
    if runtime::COMPILER == "gccgo" {
        libbase = "gccgo_" + libgodir + "_fPIC"
    } else {
        when goos is {
            "darwin" | "ios" => {
                if goarch == "arm64" {
                    libbase += "_shared"
                }
            }
            "dragonfly" | "freebsd" | "linux" | "netbsd" | "openbsd" | "solaris" | "illumos" => {
                libbase += "_shared"
            }
        }
    }
    libgodir = filepath::join(gopath, "pkg", libbase, "testcarchive")
    cc = cc.appending_all(["-I", libgodir])
    cc = cc[..<cc.length()].clip()
    if goos == "windows" {
        exe_suffix = ".exe"
    }
    return m.run()
}

function go_env(key: string) -> string {
    let (out, err) = exec::command("go", "env", key).output()
    if err != nil {
        {
            let (ee, ok) = try_as<&exec::ExitError>(err)
            if ok {
                fmt::fprintf(os::stderr, "%s", ee.stderr)
            }
        }
        log::panicf("go env %s failed:\n%s\n", key, err)
    }
    return strings::trim_space(out as string)
}

function cmd_to_run(name: string) -> [string] {
    let exec_script = "go_" + go_env("GOOS") + "_" + go_env("GOARCH") + "_exec"
    let (executor, err) = exec::look_path(exec_script)
    if err != nil {
        return [name]
    }
    return [executor, name]
}

// gen_header writes a C header file for the C-exported declarations found in .go
// source files in dir.
// TODO(golang.org/issue/35715): This should be simpler.
function gen_header(mutable t: &testing::T, header: string, dir: string) {
    t.common.helper()
    let (obj_dir, mutable err) = os::mkdir_temp(gopath, "_obj")
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove_all(obj_dir)
    let mutable files: [string] = nil
    (files, err) = filepath::glob(filepath::join(dir, "*.go"))
    if err != nil {
        t.common.fatal(err)
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "tool", "cgo", "-objdir", obj_dir, "-exportheader", header)
    cmd.args = cmd.args.extend(files)
    t.common.log(cmd.args)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
}

function test_install_inner(mutable t: &testing::T, exe: string, libgoa: string, libgoh: string, buildcmd: [string]...) {
    t.common.helper()
    let mutable cmd = exec::command(buildcmd[0], buildcmd[1..]...)
    cmd.env = cmd.environ().appending("GO111MODULE=off")
    t.common.log(buildcmd)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    if not test_work {
        defer function() {
            os::remove(libgoa)
            os::remove(libgoh)
        }()
    }
    let mutable cc_args = cc.appending_all(["-o", exe, "main.c"])
    if goos == "windows" {
        cc_args = cc_args.appending_all(["main_windows.c", libgoa, "-lntdll", "-lws2_32", "-lwinmm"])
    } else {
        cc_args = cc_args.appending_all(["main_unix.c", libgoa])
    }
    if runtime::COMPILER == "gccgo" {
        cc_args = cc_args.appending("-lgo")
    }
    t.common.log(cc_args)
    {
        let (out, err) = exec::command(cc_args[0], cc_args[1..]...).combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    if not test_work {
        defer os::remove(exe)
    }
    let bin_args = cmd_to_run(exe).appending_all(["arg1", "arg2"])
    cmd = exec::command(bin_args[0], bin_args[1..]...)
    if runtime::COMPILER == "gccgo" {
        cmd.env = cmd.environ().appending("GCCGO=1")
    }
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    check_line_comments(t, libgoh)
}

let mutable bad_line_regexp = regexp::must_compile("(?m)^#line [0-9]+ \"/.*$")

// check_line_comments checks that the export header generated by
// -buildmode=c-archive doesn't have any absolute paths in the #line
// comments. We don't want those paths because they are unhelpful for
// the user and make the files change based on details of the location
// of GOPATH.
function check_line_comments(mutable t: &testing::T, hdrname: string) {
    let (hdr, err) = os::read_file(hdrname)
    if err != nil {
        if not os::is_not_exist(err) {
            t.common.error(err)
        }
        return
    }
    {
        let line = bad_line_regexp.find(hdr)
        if line != nil {
            t.common.errorf("bad #line directive with absolute path in %s: %q", hdrname, line)
        }
    }
}

// check_archive verifies that the created library looks OK.
// We just check a couple of things now, we can add more checks as needed.
function check_archive(mutable t: &testing::T, arname: string) {
    t.common.helper()
    when goos is {
        "aix" | "darwin" | "ios" | "windows" => {
            {
                let (_, err) = os::stat(arname)
                if err != nil {
                    t.common.errorf("archive %s does not exist: %v", arname, err)
                }
            }
        }
        _ => {
            check_elf_archive(t, arname)
        }
    }
}

// check_elf_archive checks an ELF archive.
function check_elf_archive(mutable t: &testing::T, arname: string) {
    t.common.helper()
    let (mutable f, err) = os::open(arname)
    if err != nil {
        t.common.errorf("archive %s does not exist: %v", arname, err)
        return
    }
    defer f.close()
    const MAGIC = "!<arch>\n"
    const FMAG = "`\n"
    const NAMELEN = 16
    const DATELEN = 12
    const UIDLEN = 6
    const GIDLEN = 6
    const MODELEN = 8
    const SIZELEN = 10
    const FMAGLEN = 2
    const HDRLEN = NAMELEN + DATELEN + UIDLEN + GIDLEN + MODELEN + SIZELEN + FMAGLEN
    struct Arhdr {
        name: string,
        date: string,
        uid: string,
        gid: string,
        mode: string,
        size: string,
        fmag: string,
    }
    let magbuf: [byte; 8] = ([byte; 8])::zero()
    {
        let (_, err) = io::read_full(f, magbuf[..])
        if err != nil {
            t.common.errorf("%s: archive too short", arname)
            return
        }
    }
    if magbuf[..] as string != MAGIC {
        t.common.errorf("%s: incorrect archive magic string %q", arname, magbuf)
    }
    let mutable off = MAGIC.length() as int64
    loop {
        if off & 1 != 0 {
            let b: [byte; 1] = ([byte; 1])::zero()
            {
                let (_, err) = f.read(b[..])
                if err != nil {
                    if err == io::eof {
                        break
                    }
                    t.common.errorf("%s: error skipping alignment byte at %d: %v", arname, off, err)
                }
            }
            off += 1
        }
        let hdrbuf: [byte; 60] = ([byte; 60])::zero()
        {
            let (_, err) = io::read_full(f, hdrbuf[..])
            if err != nil {
                if err == io::eof {
                    break
                }
                t.common.errorf("%s: error reading archive header at %d: %v", arname, off, err)
                return
            }
        }
        let mutable hdr = Arhdr {}
        let mutable hdrslice = hdrbuf[..]
        let set = function(len: integer, mutable ps: &string) {
            *ps = bytes::trim_space(hdrslice[..<len]) as string
            hdrslice = hdrslice[len..]
        }
        set(NAMELEN, &hdr.name)
        set(DATELEN, &hdr.date)
        set(UIDLEN, &hdr.uid)
        set(GIDLEN, &hdr.gid)
        set(MODELEN, &hdr.mode)
        set(SIZELEN, &hdr.size)
        hdr.fmag = hdrslice[..<FMAGLEN] as string
        hdrslice = hdrslice[FMAGLEN..]
        if hdrslice.length() != 0 {
            t.common.fatalf("internal error: len(hdrslice) == %d", hdrslice.length())
        }
        if hdr.fmag != FMAG {
            t.common.errorf("%s: invalid fmagic value %q at %d", arname, hdr.fmag, off)
            return
        }
        let (size, err) = strconv::parse_int(hdr.size, 10, 64)
        if err != nil {
            t.common.errorf("%s: error parsing size %q at %d: %v", arname, hdr.size, off, err)
            return
        }
        off += HDRLEN
        when hdr.name is {
            "__.SYMDEF" | "/" | "/SYM64/" => {
            }
            "//" | "ARFILENAMES/" => {
            }
            _ => {
                check_elf_archive_object(t, arname, off, io::new_section_reader(f, off, size))
            }
        }
        off += size
        {
            let (_, err) = f.seek(off, io::SEEK_START)
            if err != nil {
                t.common.errorf("%s: failed to seek to %d: %v", arname, off, err)
            }
        }
    }
}

// check_elf_archive_object checks an object in an ELF archive.
function check_elf_archive_object(mutable t: &testing::T, arname: string, off: int64, obj: io::ReaderAt) {
    t.common.helper()
    let (mutable ef, err) = elf::new_file(obj)
    if err != nil {
        t.common.errorf("%s: failed to open ELF file at %d: %v", arname, off, err)
        return
    }
    defer ef.close()
    for sec in ef.sections {
        let mutable want = elf::SHT_NULL
        when sec.section_header.name is {
            ".text" | ".data" => {
                want = elf::SHT_PROGBITS
            }
            ".bss" => {
                want = elf::SHT_NOBITS
            }
            ".symtab" => {
                want = elf::SHT_SYMTAB
            }
            ".strtab" => {
                want = elf::SHT_STRTAB
            }
            ".init_array" => {
                want = elf::SHT_INIT_ARRAY
            }
            ".fini_array" => {
                want = elf::SHT_FINI_ARRAY
            }
            ".preinit_array" => {
                want = elf::SHT_PREINIT_ARRAY
            }
        }
        if want != elf::SHT_NULL and sec.section_header.type != want {
            t.common.errorf("%s: incorrect section type in elf file at %d for section %q: got %v want %v", arname, off, sec.section_header.name, sec.section_header.type, want)
        }
    }
}

export function test_install(t: &testing::T) {
    global_skip(t)
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-archive")
    if not test_work {
        defer os::remove_all(filepath::join(gopath, "pkg"))
    }
    let mutable libgoa = "libgo.a"
    if runtime::COMPILER == "gccgo" {
        libgoa = "liblibgo.a"
    }
    gen_header(t, "p.h", "./p")
    test_install_inner(t, "./testp1" + exe_suffix, filepath::join(libgodir, libgoa), filepath::join(libgodir, "libgo.h"), "go", "install", "-buildmode=c-archive", "./libgo")
    test_install_inner(t, "./testp2" + exe_suffix, "libgo.a", "libgo.h", "go", "build", "-buildmode=c-archive", filepath::join(".", "libgo", "libgo.go"))
    test_install_inner(t, "./testp3" + exe_suffix, "libgo.a", "libgo.h", "go", "build", "-buildmode=c-archive", "-o", "libgo.a", "./libgo")
}

export function test_early_signal_handler(mutable t: &testing::T) {
    when goos is {
        "ios" => {
            when goarch is {
                "arm64" => {
                    t.common.skipf("skipping on %s/%s; see https://golang.org/issue/13701", goos, goarch)
                }
            }
        }
        "windows" => {
            t.common.skip("skipping signal test on Windows")
        }
    }
    global_skip(t)
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-archive")
    if not test_work {
        defer function() {
            os::remove("libgo2.a")
            os::remove("libgo2.h")
            os::remove("testp" + exe_suffix)
            os::remove_all(filepath::join(gopath, "pkg"))
        }()
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-buildmode=c-archive", "-o", "libgo2.a", "./libgo2")
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    check_line_comments(t, "libgo2.h")
    check_archive(t, "libgo2.a")
    let mutable cc_args = cc.appending_all(["-o", "testp" + exe_suffix, "main2.c", "libgo2.a"])
    if runtime::COMPILER == "gccgo" {
        cc_args = cc_args.appending("-lgo")
    }
    {
        let (out, err) = exec::command(cc_args[0], cc_args[1..]...).combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    let mutable darwin = "0"
    if runtime::GOOS == "darwin" {
        darwin = "1"
    }
    cmd = exec::command(bin[0], bin[1..].appending(darwin)...)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
}

export function test_signal_forwarding(mutable t: &testing::T) {
    global_skip(t)
    check_signal_forwarding_test(t)
    build_signal_forwarding_test(t)
    let mutable cmd = exec::command(bin[0], bin[1..].appending("1")...)
    let (mutable out, mutable err) = cmd.combined_output()
    t.common.logf("%v\n%s", cmd.args, out)
    expect_signal(t, err, syscall::SIGSEGV, 0)
    if runtime::GOOS != "darwin" and runtime::GOOS != "ios" {
        cmd = exec::command(bin[0], bin[1..].appending("3")...)
        (out, err) = cmd.combined_output()
        if out.length() > 0 {
            t.common.logf("%s", out)
        }
        expect_signal(t, err, syscall::SIGPIPE, 0)
    }
}

export function test_signal_forwarding_external(mutable t: &testing::T) {
    if goos == "freebsd" or goos == "aix" {
        t.common.skipf("skipping on %s/%s; signal always goes to the Go runtime", goos, goarch)
    } else if goos == "darwin" and goarch == "amd64" {
        t.common.skipf("skipping on %s/%s: runtime does not permit SI_USER SIGSEGV", goos, goarch)
    }
    global_skip(t)
    check_signal_forwarding_test(t)
    build_signal_forwarding_test(t)
    // We want to send the process a signal and see if it dies.
    // Normally the signal goes to the C thread, the Go signal
    // handler picks it up, sees that it is running in a C thread,
    // and the program dies. Unfortunately, occasionally the
    // signal is delivered to a Go thread, which winds up
    // discarding it because it was sent by another program and
    // there is no Go handler for it. To avoid this, run the
    // program several times in the hopes that it will eventually
    // fail.
    const TRIES = 20
    {
        let mutable i = 0
        while i < TRIES {
            let err = run_signal_forwarding_test(t, "2")
            if err == nil {
                i += 1
                continue
            }
            if expect_signal(t, err, syscall::SIGSEGV, syscall::SIGQUIT) {
                return
            }
            i += 1
        }
    }
    t.common.errorf("program succeeded unexpectedly %d times", TRIES)
}

export function test_signal_forwarding_go(mutable t: &testing::T) {
    if runtime::GOOS == "darwin" and runtime::GOARCH == "amd64" {
        t.common.skip("not supported on darwin-amd64")
    }
    global_skip(t)
    check_signal_forwarding_test(t)
    build_signal_forwarding_test(t)
    let err = run_signal_forwarding_test(t, "4")
    expect_signal(t, err, syscall::SIGQUIT, syscall::SIGSEGV)
}

// check_signal_forwarding_test calls t.Skip if the SignalForwarding test
// doesn't work on this platform.
function check_signal_forwarding_test(mutable t: &testing::T) {
    when goos is {
        "darwin" | "ios" => {
            when goarch is {
                "arm64" => {
                    t.common.skipf("skipping on %s/%s; see https://golang.org/issue/13701", goos, goarch)
                }
            }
        }
        "windows" => {
            t.common.skip("skipping signal test on Windows")
        }
    }
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-archive")
}

// build_signal_forwarding_test builds the executable used by the various
// signal forwarding tests.
function build_signal_forwarding_test(mutable t: &testing::T) {
    if not test_work {
        t.common.cleanup(function() {
            os::remove("libgo2.a")
            os::remove("libgo2.h")
            os::remove("testp" + exe_suffix)
            os::remove_all(filepath::join(gopath, "pkg"))
        })
    }
    t.common.log("go build -buildmode=c-archive -o libgo2.a ./libgo2")
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-buildmode=c-archive", "-o", "libgo2.a", "./libgo2")
    let (mutable out, mutable err) = cmd.combined_output()
    if out.length() > 0 {
        t.common.logf("%s", out)
    }
    if err != nil {
        t.common.fatal(err)
    }
    check_line_comments(t, "libgo2.h")
    check_archive(t, "libgo2.a")
    let mutable cc_args = cc.appending_all(["-o", "testp" + exe_suffix, "main5.c", "libgo2.a"])
    if runtime::COMPILER == "gccgo" {
        cc_args = cc_args.appending("-lgo")
    }
    t.common.log(cc_args)
    (out, err) = exec::command(cc_args[0], cc_args[1..]...).combined_output()
    if out.length() > 0 {
        t.common.logf("%s", out)
    }
    if err != nil {
        t.common.fatal(err)
    }
}

function run_signal_forwarding_test(mutable t: &testing::T, arg: string) -> Error {
    t.common.logf("%v %s", bin, arg)
    let mutable cmd = exec::command(bin[0], bin[1..].appending(arg)...)
    let mutable out = strings::Builder {}
    cmd.stdout = &out
    let (stderr, mutable err) = cmd.stderr_pipe()
    if err != nil {
        t.common.fatal(err)
    }
    defer stderr.close()
    let mutable r = bufio::new_reader(stderr)
    err = cmd.start()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable ok: string = ""
    (ok, err) = r.read_string('\n')
    if err != nil or ok != "OK\n" {
        t.common.fatal("Did not receive OK signal")
    }
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    let mutable errsb = strings::Builder {}
    concurrently { function() {
        defer wg.done()
        io::copy(&errsb, r)
    }() }
    time::sleep(time::MILLISECOND)
    cmd.process.signal(syscall::SIGSEGV)
    err = cmd.wait()
    let mutable s = out.string()
    if s.length() > 0 {
        t.common.log(s)
    }
    wg.wait()
    s = errsb.string()
    if s.length() > 0 {
        t.common.log(s)
    }
    return err
}

// expect_signal checks that err, the exit status of a test program,
// shows a failure due to a specific signal or two. Returns whether we
// found an expected signal.
function expect_signal(mutable t: &testing::T, err: Error, sig1: syscall::Signal, sig2: syscall::Signal) -> boolean {
    t.common.helper()
    if err == nil {
        t.common.error("test program succeeded unexpectedly")
    } else {
        {
            let (mutable ee, ok) = try_as<&exec::ExitError>(err)
            if not ok {
                t.common.errorf("error (%v) has type %T; expected exec.ExitError", err, err)
            } else {
                {
                    let (ws, ok) = try_as<syscall::WaitStatus>(ee.process_state.sys())
                    if not ok {
                        t.common.errorf("error.Sys (%v) has type %T; expected syscall.WaitStatus", ee.process_state.sys(), ee.process_state.sys())
                    } else if not ws.signaled() or (ws.signal() != sig1 and ws.signal() != sig2) {
                        if sig2 == 0 {
                            t.common.errorf("got %q; expected signal %q", ee, sig1)
                        } else {
                            t.common.errorf("got %q; expected signal %q or %q", ee, sig1, sig2)
                        }
                    } else {
                        return true
                    }
                }
            }
        }
    }
    return false
}

export function test_os_signal(mutable t: &testing::T) {
    when goos is {
        "windows" => {
            t.common.skip("skipping signal test on Windows")
        }
    }
    global_skip(t)
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-archive")
    if not test_work {
        defer function() {
            os::remove("libgo3.a")
            os::remove("libgo3.h")
            os::remove("testp" + exe_suffix)
            os::remove_all(filepath::join(gopath, "pkg"))
        }()
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-buildmode=c-archive", "-o", "libgo3.a", "./libgo3")
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    check_line_comments(t, "libgo3.h")
    check_archive(t, "libgo3.a")
    let mutable cc_args = cc.appending_all(["-o", "testp" + exe_suffix, "main3.c", "libgo3.a"])
    if runtime::COMPILER == "gccgo" {
        cc_args = cc_args.appending("-lgo")
    }
    {
        let (out, err) = exec::command(cc_args[0], cc_args[1..]...).combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    {
        let (out, err) = exec::command(bin[0], bin[1..]...).combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
}

export function test_sigaltstack(mutable t: &testing::T) {
    when goos is {
        "windows" => {
            t.common.skip("skipping signal test on Windows")
        }
    }
    global_skip(t)
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-archive")
    if not test_work {
        defer function() {
            os::remove("libgo4.a")
            os::remove("libgo4.h")
            os::remove("testp" + exe_suffix)
            os::remove_all(filepath::join(gopath, "pkg"))
        }()
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-buildmode=c-archive", "-o", "libgo4.a", "./libgo4")
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    check_line_comments(t, "libgo4.h")
    check_archive(t, "libgo4.a")
    let mutable cc_args = cc.appending_all(["-o", "testp" + exe_suffix, "main4.c", "libgo4.a"])
    if runtime::COMPILER == "gccgo" {
        cc_args = cc_args.appending("-lgo")
    }
    {
        let (out, err) = exec::command(cc_args[0], cc_args[1..]...).combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    {
        let (out, err) = exec::command(bin[0], bin[1..]...).combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
}

const TESTAR = "#!/usr/bin/env bash\nwhile [[ $1 == -* ]] >/dev/null; do\n  shift\ndone\necho \"testar\" > $1\necho \"testar\" > PWD/testar.ran\n"

export function test_extar(mutable t: &testing::T) {
    when goos is {
        "windows" => {
            t.common.skip("skipping signal test on Windows")
        }
    }
    if runtime::COMPILER == "gccgo" {
        t.common.skip("skipping -extar test when using gccgo")
    }
    global_skip(t)
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-archive")
    testenv::must_have_exec_path(t, "bash")
    if not test_work {
        defer function() {
            os::remove("libgo4.a")
            os::remove("libgo4.h")
            os::remove("testar")
            os::remove("testar.ran")
            os::remove_all(filepath::join(gopath, "pkg"))
        }()
    }
    os::remove("testar")
    let (dir, err) = os::getwd()
    if err != nil {
        t.common.fatal(err)
    }
    let s = strings::replace(TESTAR, "PWD", dir, 1)
    {
        let err = os::write_file("testar", s as [byte], 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-buildmode=c-archive", "-ldflags=-extar=" + filepath::join(dir, "testar"), "-o", "libgo4.a", "./libgo4")
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    check_line_comments(t, "libgo4.h")
    {
        let (_, err) = os::stat("testar.ran")
        if err != nil {
            if os::is_not_exist(err) {
                t.common.error("testar does not exist after go build")
            } else {
                t.common.errorf("error checking testar: %v", err)
            }
        }
    }
}

export function test_pie(mutable t: &testing::T) {
    when goos is {
        "windows" | "darwin" | "ios" | "plan9" => {
            t.common.skipf("skipping PIE test on %s", goos)
        }
    }
    global_skip(t)
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-archive")
    let mutable libgoa = "libgo.a"
    if runtime::COMPILER == "gccgo" {
        libgoa = "liblibgo.a"
    }
    if not test_work {
        defer function() {
            os::remove("testp" + exe_suffix)
            os::remove(libgoa)
            os::remove_all(filepath::join(gopath, "pkg"))
        }()
    }
    gen_header(t, "p.h", "./p")
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-buildmode=c-archive", "./libgo")
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    let mutable cc_args = cc.appending_all(["-fPIE", "-pie", "-o", "testp" + exe_suffix, "main.c", "main_unix.c", libgoa])
    if runtime::COMPILER == "gccgo" {
        cc_args = cc_args.appending("-lgo")
    }
    {
        let (out, err) = exec::command(cc_args[0], cc_args[1..]...).combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    let bin_args = bin.appending_all(["arg1", "arg2"])
    cmd = exec::command(bin_args[0], bin_args[1..]...)
    if runtime::COMPILER == "gccgo" {
        cmd.env = os::environ().appending("GCCGO=1")
    }
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    if goos != "aix" {
        let (mutable f, err) = elf::open("testp" + exe_suffix)
        if err != nil {
            t.common.fatal("elf.Open failed: ", err)
        }
        defer f.close()
        if has_dyn_tag(t, f, elf::DT_TEXTREL) {
            t.common.errorf("%s has DT_TEXTREL flag", "testp" + exe_suffix)
        }
    }
}

function has_dyn_tag(mutable t: &testing::T, mutable f: &elf::File, tag: elf::DynTag) -> boolean {
    let mutable ds = f.section_by_type(elf::SHT_DYNAMIC)
    if ds == nil {
        t.common.error("no SHT_DYNAMIC section")
        return false
    }
    let (mutable d, err) = ds.data()
    if err != nil {
        t.common.errorf("can't read SHT_DYNAMIC contents: %v", err)
        return false
    }
    while d.length() > 0 {
        let mutable t: elf::DynTag = 0
        when f.file_header.class is {
            elf::ELFCLASS32 => {
                t = f.file_header.byte_order.uint32(d[..<4]) as elf::DynTag
                d = d[8..]
            }
            elf::ELFCLASS64 => {
                t = f.file_header.byte_order.uint64(d[..<8]) as elf::DynTag
                d = d[16..]
            }
        }
        if t == tag {
            return true
        }
    }
    return false
}

export function test_sigprof(mutable t: &testing::T) {
    when goos is {
        "windows" | "plan9" => {
            t.common.skipf("skipping SIGPROF test on %s", goos)
        }
        "darwin" | "ios" => {
            t.common.skipf("skipping SIGPROF test on %s; see https://golang.org/issue/19320", goos)
        }
    }
    global_skip(t)
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-archive")
    t.parallel()
    if not test_work {
        defer function() {
            os::remove("testp6" + exe_suffix)
            os::remove("libgo6.a")
            os::remove("libgo6.h")
        }()
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-buildmode=c-archive", "-o", "libgo6.a", "./libgo6")
    let (mutable out, mutable err) = cmd.combined_output()
    t.common.logf("%v\n%s", cmd.args, out)
    if err != nil {
        t.common.fatal(err)
    }
    check_line_comments(t, "libgo6.h")
    check_archive(t, "libgo6.a")
    let mutable cc_args = cc.appending_all(["-o", "testp6" + exe_suffix, "main6.c", "libgo6.a"])
    if runtime::COMPILER == "gccgo" {
        cc_args = cc_args.appending("-lgo")
    }
    (out, err) = exec::command(cc_args[0], cc_args[1..]...).combined_output()
    t.common.logf("%v\n%s", cc_args, out)
    if err != nil {
        t.common.fatal(err)
    }
    let argv = cmd_to_run("./testp6")
    cmd = exec::command(argv[0], argv[1..]...)
    (out, err) = cmd.combined_output()
    t.common.logf("%v\n%s", argv, out)
    if err != nil {
        t.common.fatal(err)
    }
}

// test_compile_without_shared tests that if we compile code without the
// -shared option, we can put it into an archive. When we use the go
// tool with -buildmode=c-archive, it passes -shared to the compiler,
// so we override that. The go tool doesn't work this way, but Bazel
// will likely do it in the future. And it ought to work. This test
// was added because at one time it did not work on PPC Linux.
export function test_compile_without_shared(mutable t: &testing::T) {
    global_skip(t)
    check_signal_forwarding_test(t)
    testenv::must_have_go_build(t)
    if not test_work {
        defer function() {
            os::remove("libgo2.a")
            os::remove("libgo2.h")
        }()
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-buildmode=c-archive", "-gcflags=-shared=false", "-o", "libgo2.a", "./libgo2")
    let (mutable out, mutable err) = cmd.combined_output()
    t.common.logf("%v\n%s", cmd.args, out)
    if err != nil {
        t.common.fatal(err)
    }
    check_line_comments(t, "libgo2.h")
    check_archive(t, "libgo2.a")
    let exe = "./testnoshared" + exe_suffix
    let mutable cc_args = cc.appending_all(["-o", exe, "-no-pie", "main5.c", "libgo2.a"])
    if runtime::COMPILER == "gccgo" {
        cc_args = cc_args.appending("-lgo")
    }
    (out, err) = exec::command(cc_args[0], cc_args[1..]...).combined_output()
    t.common.logf("%v\n%s", cc_args, out)
    if err != nil and bytes::contains(out, "unknown" as [byte]) and not strings::contains(cc[0], "gcc") {
        cc_args = cc.appending_all(["-o", exe, "-nopie", "main5.c", "libgo2.a"])
        (out, err) = exec::command(cc_args[0], cc_args[1..]...).combined_output()
        t.common.logf("%v\n%s", cc_args, out)
    }
    if err != nil and bytes::contains(out, "unrecognized" as [byte]) {
        cc_args = cc.appending_all(["-o", exe, "main5.c", "libgo2.a"])
        (out, err) = exec::command(cc_args[0], cc_args[1..]...).combined_output()
        t.common.logf("%v\n%s", cc_args, out)
    }
    if err != nil {
        t.common.fatal(err)
    }
    if not test_work {
        defer os::remove(exe)
    }
    let bin_args = cmd_to_run(exe).appending("1")
    (out, err) = exec::command(bin_args[0], bin_args[1..]...).combined_output()
    t.common.logf("%v\n%s", bin_args, out)
    expect_signal(t, err, syscall::SIGSEGV, 0)
    if runtime::GOOS != "darwin" and runtime::GOOS != "ios" {
        let bin_args = cmd_to_run(exe).appending("3")
        (out, err) = exec::command(bin_args[0], bin_args[1..]...).combined_output()
        t.common.logf("%v\n%s", bin_args, out)
        expect_signal(t, err, syscall::SIGPIPE, 0)
    }
}

// Test that installing a second time recreates the header file.
export function test_cached_install(mutable t: &testing::T) {
    global_skip(t)
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-archive")
    if not test_work {
        defer os::remove_all(filepath::join(gopath, "pkg"))
    }
    let h = filepath::join(libgodir, "libgo.h")
    let buildcmd = ["go", "install", "-buildmode=c-archive", "./libgo"]
    let mutable cmd = exec::command(buildcmd[0], buildcmd[1..]...)
    cmd.env = cmd.environ().appending("GO111MODULE=off")
    t.common.log(buildcmd)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    {
        let (_, err) = os::stat(h)
        if err != nil {
            t.common.errorf("libgo.h not installed: %v", err)
        }
    }
    {
        let err = os::remove(h)
        if err != nil {
            t.common.fatal(err)
        }
    }
    cmd = exec::command(buildcmd[0], buildcmd[1..]...)
    cmd.env = cmd.environ().appending("GO111MODULE=off")
    t.common.log(buildcmd)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatal(err)
        }
    }
    {
        let (_, err) = os::stat(h)
        if err != nil {
            t.common.errorf("libgo.h not installed in second run: %v", err)
        }
    }
}

// Issue 35294.
export function test_many_calls(mutable t: &testing::T) {
    global_skip(t)
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-archive")
    t.parallel()
    if not test_work {
        defer function() {
            os::remove("testp7" + exe_suffix)
            os::remove("libgo7.a")
            os::remove("libgo7.h")
        }()
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-buildmode=c-archive", "-o", "libgo7.a", "./libgo7")
    let (mutable out, mutable err) = cmd.combined_output()
    t.common.logf("%v\n%s", cmd.args, out)
    if err != nil {
        t.common.fatal(err)
    }
    check_line_comments(t, "libgo7.h")
    check_archive(t, "libgo7.a")
    let mutable cc_args = cc.appending_all(["-o", "testp7" + exe_suffix, "main7.c", "libgo7.a"])
    if runtime::COMPILER == "gccgo" {
        cc_args = cc_args.appending("-lgo")
    }
    (out, err) = exec::command(cc_args[0], cc_args[1..]...).combined_output()
    t.common.logf("%v\n%s", cc_args, out)
    if err != nil {
        t.common.fatal(err)
    }
    let argv = cmd_to_run("./testp7")
    cmd = testenv::command(t, argv[0], argv[1..]...)
    let sb = &strings::Builder {}
    cmd.stdout = sb
    cmd.stderr = sb
    {
        let err = cmd.start()
        if err != nil {
            t.common.fatal(err)
        }
    }
    err = cmd.wait()
    t.common.logf("%v\n%s", cmd.args, sb)
    if err != nil {
        t.common.error(err)
    }
}

// Issue 49288.
export function test_preemption(mutable t: &testing::T) {
    if runtime::COMPILER == "gccgo" {
        t.common.skip("skipping asynchronous preemption test with gccgo")
    }
    global_skip(t)
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-archive")
    t.parallel()
    if not test_work {
        defer function() {
            os::remove("testp8" + exe_suffix)
            os::remove("libgo8.a")
            os::remove("libgo8.h")
        }()
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-buildmode=c-archive", "-o", "libgo8.a", "./libgo8")
    let (mutable out, mutable err) = cmd.combined_output()
    t.common.logf("%v\n%s", cmd.args, out)
    if err != nil {
        t.common.fatal(err)
    }
    check_line_comments(t, "libgo8.h")
    check_archive(t, "libgo8.a")
    let cc_args = cc.appending_all(["-o", "testp8" + exe_suffix, "main8.c", "libgo8.a"])
    (out, err) = exec::command(cc_args[0], cc_args[1..]...).combined_output()
    t.common.logf("%v\n%s", cc_args, out)
    if err != nil {
        t.common.fatal(err)
    }
    let argv = cmd_to_run("./testp8")
    cmd = testenv::command(t, argv[0], argv[1..]...)
    let sb = &strings::Builder {}
    cmd.stdout = sb
    cmd.stderr = sb
    {
        let err = cmd.start()
        if err != nil {
            t.common.fatal(err)
        }
    }
    err = cmd.wait()
    t.common.logf("%v\n%s", cmd.args, sb)
    if err != nil {
        t.common.error(err)
    }
}

// Issue 59294 and 68285. Test calling Go function from C after with
// various stack space.
export function test_deep_stack(mutable t: &testing::T) {
    global_skip(t)
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-archive")
    t.parallel()
    if not test_work {
        defer function() {
            os::remove("testp9" + exe_suffix)
            os::remove("libgo9.a")
            os::remove("libgo9.h")
        }()
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-buildmode=c-archive", "-o", "libgo9.a", "./libgo9")
    let (mutable out, mutable err) = cmd.combined_output()
    t.common.logf("%v\n%s", cmd.args, out)
    if err != nil {
        t.common.fatal(err)
    }
    check_line_comments(t, "libgo9.h")
    check_archive(t, "libgo9.a")
    let cc_args = cc.appending_all(["-O0", "-o", "testp9" + exe_suffix, "main9.c", "libgo9.a"])
    (out, err) = exec::command(cc_args[0], cc_args[1..]...).combined_output()
    t.common.logf("%v\n%s", cc_args, out)
    if err != nil {
        t.common.fatal(err)
    }
    let argv = cmd_to_run("./testp9")
    cmd = exec::command(argv[0], argv[1..]...)
    let sb = &strings::Builder {}
    cmd.stdout = sb
    cmd.stderr = sb
    {
        let err = cmd.start()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable timer = time::after_func(time::MINUTE, function() {
        t.common.error("test program timed out")
        cmd.process.kill()
    })
    defer timer.stop()
    err = cmd.wait()
    t.common.logf("%v\n%s", cmd.args, sb)
    if err != nil {
        t.common.error(err)
    }
}

export function benchmark_cgo_callback_main_thread(mutable b: &testing::B) {
    global_skip(b)
    testenv::must_have_go_build(b)
    testenv::must_have_cgo(b)
    testenv::must_have_build_mode(b, "c-archive")
    if not test_work {
        defer function() {
            os::remove("testp10" + exe_suffix)
            os::remove("libgo10.a")
            os::remove("libgo10.h")
        }()
    }
    let mutable cmd = exec::command(testenv::go_tool_path(b), "build", "-buildmode=c-archive", "-o", "libgo10.a", "./libgo10")
    let (mutable out, mutable err) = cmd.combined_output()
    b.common.logf("%v\n%s", cmd.args, out)
    if err != nil {
        b.common.fatal(err)
    }
    let cc_args = cc.appending_all(["-o", "testp10" + exe_suffix, "main10.c", "libgo10.a"])
    (out, err) = exec::command(cc_args[0], cc_args[1..]...).combined_output()
    b.common.logf("%v\n%s", cc_args, out)
    if err != nil {
        b.common.fatal(err)
    }
    let mutable argv = cmd_to_run("./testp10")
    argv = argv.appending(fmt::sprint(b.n))
    cmd = exec::command(argv[0], argv[1..]...)
    b.reset_timer()
    err = cmd.run()
    if err != nil {
        b.common.fatal(err)
    }
}

export function test_shared_object(mutable t: &testing::T) {
    global_skip(t)
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    testenv::must_have_build_mode(t, "c-archive")
    t.parallel()
    if not test_work {
        defer function() {
            os::remove("libgo_s.a")
            os::remove("libgo_s.h")
            os::remove("libgo_s.so")
        }()
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-buildmode=c-archive", "-o", "libgo_s.a", "./libgo")
    let (mutable out, mutable err) = cmd.combined_output()
    t.common.logf("%v\n%s", cmd.args, out)
    if err != nil {
        t.common.fatal(err)
    }
    let cc_args = cc.appending_all(["-shared", "-o", "libgo_s.so", "libgo_s.a"])
    (out, err) = exec::command(cc_args[0], cc_args[1..]...).combined_output()
    t.common.logf("%v\n%s", cc_args, out)
    if err != nil {
        t.common.fatal(err)
    }
}
