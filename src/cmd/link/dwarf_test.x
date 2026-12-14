// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/dwarf_test.go
module main

import bytes
import cmd.internal.dwarf as cmddwarf
import cmd.internal.objfile
import cmd.internal.quoted
import debug.dwarf
import internal.platform
import internal.testenv
import os
import os.exec
import path
import path.filepath
import runtime
import strings
import testing

function test_dwarf_inner(mutable t: &testing::T, buildmode: string, expect_dwarf: boolean, env: [string]...) {
    testenv::must_have_cgo(t)
    testenv::must_have_go_build(t)
    if not platform::executable_has_dwarf(runtime::GOOS, runtime::GOARCH) {
        t.common.skipf("skipping on %s/%s: no DWARF symbol table in executables", runtime::GOOS, runtime::GOARCH)
    }
    t.parallel()
    for prog in ["testprog", "testprogcgo"] {
        let mutable expect_dwarf = expect_dwarf
        if runtime::GOOS == "aix" and prog == "testprogcgo" {
            let mutable extld = os::getenv("CC")
            if extld == "" {
                extld = "gcc"
            }
            let (extld_args, mutable err) = quoted::split(extld)
            if err != nil {
                t.common.fatal(err)
            }
            (expect_dwarf, err) = cmddwarf::is_dwarf_enabled_on_aix_ld(extld_args)
            if err != nil {
                t.common.fatal(err)
            }
        }
        t.run(prog, function(mutable t: &testing::T) {
            t.parallel()
            let tmp_dir = t.common.temp_dir()
            let mutable exe = filepath::join(tmp_dir, prog + ".exe")
            let dir = "../../runtime/testdata/" + prog
            let mutable cmd = go_cmd(t, "build", "-o", exe)
            if buildmode != "" {
                cmd.args = cmd.args.appending_all(["-buildmode", buildmode])
            }
            cmd.args = cmd.args.appending(dir)
            cmd.env = cmd.env.extend(env)
            cmd.env = cmd.env.appending("CGO_CFLAGS=")
            let (mutable out, mutable err) = cmd.combined_output()
            if err != nil {
                t.common.fatalf("go build -o %v %v: %v\n%s", exe, dir, err, out)
            }
            if buildmode == "c-archive" {
                let mutable ar = os::getenv("AR")
                if ar == "" {
                    ar = "ar"
                }
                let mutable cmd = testenv::command(t, ar, "-x", exe)
                cmd.dir = tmp_dir
                {
                    let (out, err) = cmd.combined_output()
                    if err != nil {
                        t.common.fatalf("%s -x %s: %v\n%s", ar, exe, err, out)
                    }
                }
                exe = filepath::join(tmp_dir, "go.o")
            }
            let darwin_symbol_test_is_too_flaky = true
            if runtime::GOOS == "darwin" and not darwin_symbol_test_is_too_flaky {
                {
                    (_, err) = exec::look_path("symbols")
                    if err == nil {
                        (out, err) = testenv::command(t, "symbols", exe).combined_output()
                        if err != nil {
                            t.common.fatalf("symbols %v: %v: %s", filepath::base(exe), err, out)
                        } else {
                            if bytes::has_prefix(out, "Unable to find file" as [byte]) {
                                t.common.fatalf("symbols %v: failed to parse file", filepath::base(exe))
                            } else if bytes::contains(out, ", Empty]" as [byte]) {
                                t.common.fatalf("symbols %v: parsed as empty", filepath::base(exe))
                            }
                        }
                    }
                }
            }
            let mutable f: &objfile::File = nil
            (f, err) = objfile::open(exe)
            if err != nil {
                t.common.fatal(err)
            }
            defer f.close()
            let mutable syms: [objfile::Sym] = nil
            (syms, err) = f.symbols()
            if err != nil {
                t.common.fatal(err)
            }
            let mutable addr: uint64 = 0
            for sym in syms {
                if sym.name == "main.main" {
                    addr = sym.addr
                    break
                }
            }
            if addr == 0 {
                t.common.fatal("cannot find main.main in symbols")
            }
            let mutable d: &dwarf::Data = nil
            (d, err) = f.dwarf()
            if err != nil {
                if expect_dwarf {
                    t.common.fatal(err)
                }
                return
            } else {
                if not expect_dwarf {
                    t.common.fatal("unexpected DWARF section")
                }
            }
            let want_file = path::join(prog, "main.go")
            let want_line = 24
            let mutable r = d.reader()
            let mutable entry: &dwarf::Entry = nil
            (entry, err) = r.seek_pc(addr)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable lr: &dwarf::LineReader = nil
            (lr, err) = d.line_reader(entry)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable line = dwarf::LineEntry {}
            {
                let err = lr.seek_pc(addr, &line)
                if err == dwarf::err_unknown_pc {
                    t.common.fatalf("did not find file:line for %#x (main.main)", addr)
                } else if err != nil {
                    t.common.fatal(err)
                }
            }
            if not strings::has_suffix(line.file.name, want_file) or line.line != want_line {
                t.common.errorf("%#x is %s:%d, want %s:%d", addr, line.file.name, line.line, filepath::join("...", want_file), want_line)
            }
            if buildmode != "c-archive" {
                test_moduledata(t, d)
            }
        })
    }
}

// test_moduledata makes sure that runtime.firstmoduledata exists
// and has a type. Issue #76731.
function test_moduledata(mutable t: &testing::T, mutable d: &dwarf::Data) {
    const SYM_NAME = "runtime.firstmoduledata"
    let mutable r = d.reader()
    loop {
        let (mutable e, mutable err) = r.next()
        if err != nil {
            t.common.error(err)
            return
        }
        if e == nil {
            t.common.errorf("did not find DWARF entry for %s", SYM_NAME)
            return
        }
        when e.tag is {
            dwarf::TAG_VARIABLE => {
            }
            dwarf::TAG_COMPILE_UNIT | dwarf::TAG_SUBPROGRAM => {
                continue
            }
            _ => {
                r.skip_children()
                continue
            }
        }
        let mutable name_idx = -1
        let mutable type_idx = -1
        for i in 0..<e.field.length() {
            let f = &e.field[i]
            when f.attr is {
                dwarf::ATTR_NAME => {
                    name_idx = i
                }
                dwarf::ATTR_TYPE => {
                    type_idx = i
                }
            }
        }
        if name_idx == -1 {
            r.skip_children()
            continue
        }
        let (name_str, mutable ok) = try_as<string>(e.field[name_idx].val)
        if not ok {
            r.skip_children()
            continue
        }
        if name_str != SYM_NAME {
            r.skip_children()
            continue
        }
        if type_idx == -1 {
            t.common.errorf("%s has no DWARF type", SYM_NAME)
            return
        }
        let mutable off: dwarf::Offset = 0
        (off, ok) = try_as<dwarf::Offset>(e.field[type_idx].val)
        if not ok {
            t.common.errorf("unexpected Go type %T for DWARF type for %s; expected %T", e.field[type_idx].val, SYM_NAME, 0 as dwarf::Offset)
            return
        }
        let mutable type_info: dwarf::Type = nil
        (type_info, err) = d.type(off)
        if err != nil {
            t.common.error(err)
            return
        }
        let type_name = type_info.common().name
        {
            let want = "runtime.moduledata"
            if type_name != want {
                t.common.errorf("type of %s is %s, expected %s", SYM_NAME, type_name, want)
            }
        }
        loop {
            let (typedef, ok) = try_as<&dwarf::TypedefType>(type_info)
            if not ok {
                break
            }
            type_info = typedef.type
        }
        {
            let (_, ok) = try_as<&dwarf::StructType>(type_info)
            if not ok {
                t.common.errorf("type of %s is %T, expected %T", SYM_NAME, type_info, dwarf::StructType {})
            }
        }
        return
    }
}

export function test_dwarf(mutable t: &testing::T) {
    test_dwarf_inner(t, "", true)
    if not testing::short() {
        if runtime::GOOS == "windows" {
            t.common.skip("skipping Windows/c-archive; see Issue 35512 for more.")
        }
        if not platform::build_mode_supported(runtime::COMPILER, "c-archive", runtime::GOOS, runtime::GOARCH) {
            t.common.skipf("skipping c-archive test on unsupported platform %s-%s", runtime::GOOS, runtime::GOARCH)
        }
        t.run("c-archive", function(t: &testing::T) {
            test_dwarf_inner(t, "c-archive", true)
        })
    }
}

export function test_dwar_fi_os(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    if runtime::GOARCH != "amd64" or runtime::GOOS != "darwin" {
        t.common.skip("skipping on non-darwin/amd64 platform")
    }
    {
        let err = testenv::command(t, "xcrun", "--help").run()
        if err != nil {
            t.common.skipf("error running xcrun, required for iOS cross build: %v", err)
        }
    }
    {
        let (output, err) = testenv::command(t, "xcodebuild", "-showsdks").combined_output()
        if err != nil {
            t.common.skipf("error running xcodebuild, required for iOS cross build: %v", err)
        } else if not strings::contains(output as string, "iOS SDK") {
            t.common.skipf("iOS SDK not detected.")
        }
    }
    let cc = "CC=" + runtime::goroot() + "/misc/ios/clangwrap.sh"
    t.run("exe", function(t: &testing::T) {
        test_dwarf_inner(t, "", false, cc, "CGO_ENABLED=1", "GOOS=ios", "GOARCH=arm64")
    })
    t.run("c-archive", function(t: &testing::T) {
        test_dwarf_inner(t, "c-archive", true, cc, "CGO_ENABLED=1", "GOOS=ios", "GOARCH=arm64")
    })
}

// This test ensures that variables promoted to the heap, specifically
// function return parameters, have correct location lists generated.
// TODO(deparker): This test is intentionally limited to GOOS=="linux"
// and scoped to net.sendFile, which was the function reported originally in
// issue #65405. There is relevant discussion in https://go-review.googlesource.com/c/go/+/684377
// pertaining to these limitations. There are other missing location lists which must be fixed
// particularly in functions where `linkname` is involved.
export function test_dwarf_location_list(mutable t: &testing::T) {
    if runtime::GOOS != "linux" {
        t.common.skip("skipping test on non-linux OS")
    }
    testenv::must_have_cgo(t)
    testenv::must_have_go_build(t)
    if not platform::executable_has_dwarf(runtime::GOOS, runtime::GOARCH) {
        t.common.skipf("skipping on %s/%s: no DWARF symbol table in executables", runtime::GOOS, runtime::GOARCH)
    }
    t.parallel()
    let tmp_dir = t.common.temp_dir()
    let exe = filepath::join(tmp_dir, "issue65405.exe")
    let dir = "./testdata/dwarf/issue65405"
    let mutable cmd = go_cmd(t, "build", "-gcflags=all=-N -l", "-o", exe, dir)
    cmd.env = cmd.env.appending("CGO_CFLAGS=")
    let (out, mutable err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("go build -o %v %v: %v\n%s", exe, dir, err, out)
    }
    let mutable f: &objfile::File = nil
    (f, err) = objfile::open(exe)
    if err != nil {
        t.common.fatal(err)
    }
    defer f.close()
    let mutable d: &dwarf::Data = nil
    (d, err) = f.dwarf()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable reader = d.reader()
    loop {
        let (mutable entry, err) = reader.next()
        if err != nil {
            t.common.fatal(err)
        }
        if entry == nil {
            break
        }
        if entry.tag == dwarf::TAG_SUBPROGRAM {
            let (fn_name, ok) = try_as<string>(entry.val(dwarf::ATTR_NAME))
            if not ok or fn_name != "net.sendFile" {
                reader.skip_children()
                continue
            }
            loop {
                let (mutable param_entry, err) = reader.next()
                if err != nil {
                    t.common.fatal(err)
                }
                if param_entry == nil or param_entry.tag == 0 {
                    break
                }
                if param_entry.tag == dwarf::TAG_FORMAL_PARAMETER {
                    let (param_name, _) = try_as<string>(param_entry.val(dwarf::ATTR_NAME))
                    {
                        let loc = param_entry.val(dwarf::ATTR_LOCATION)
                        if loc != nil {
                            when loc is {
                                [byte] as loc_data => {
                                    if loc_data.length() == 0 {
                                        t.common.errorf("%s return parameter %q has empty location list", fn_name, param_name)
                                        return
                                    }
                                }
                                int64 as loc_data => {
                                    if loc_data == 0 {
                                        t.common.errorf("%s return parameter %q has zero location list offset", fn_name, param_name)
                                        return
                                    }
                                }
                                _ => {
                                    t.common.errorf("%s return parameter %q has unexpected location type %T: %v", fn_name, param_name, loc_data, loc_data)
                                }
                            }
                        } else {
                            t.common.errorf("%s return parameter %q has no location attribute", fn_name, param_name)
                        }
                    }
                }
            }
        }
    }
}

export function test_flag_w(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::GOOS == "aix" {
        t.common.skip("internal/xcoff cannot parse file without symbol table")
    }
    if not platform::executable_has_dwarf(runtime::GOOS, runtime::GOARCH) {
        t.common.skipf("skipping on %s/%s: no DWARF symbol table in executables", runtime::GOOS, runtime::GOARCH)
    }
    t.parallel()
    let tmpdir = t.common.temp_dir()
    let src = filepath::join(tmpdir, "a.go")
    let err = os::write_file(src, HELLO_SRC as [byte], 0o666)
    if err != nil {
        t.common.fatal(err)
    }
    struct TestCase {
        flag: string,
        want_dwarf: boolean,
    }
    let mutable tests: [TestCase] = [TestCase { flag: "-w", want_dwarf: false }, TestCase { flag: "-s", want_dwarf: false }, TestCase { flag: "-s -w=0", want_dwarf: true }]
    if testenv::has_cgo() and runtime::GOOS != "solaris" and runtime::GOOS != "illumos" {
        tests = tests.appending_all([TestCase { flag: "-w -linkmode=external", want_dwarf: false }, TestCase { flag: "-s -linkmode=external", want_dwarf: false }])
    }
    for test in tests {
        let name = strings::replace_all(test.flag, " ", "_")
        t.run(name, function(mutable t: &testing::T) {
            let ldflags = "-ldflags=" + test.flag
            let exe = filepath::join(t.common.temp_dir(), "a.exe")
            let mutable cmd = go_cmd(t, "build", ldflags, "-o", exe, src)
            let (out, mutable err) = cmd.combined_output()
            if err != nil {
                t.common.fatalf("build failed: %v\n%s", err, out)
            }
            let mutable f: &objfile::File = nil
            (f, err) = objfile::open(exe)
            if err != nil {
                t.common.fatal(err)
            }
            defer f.close()
            let mutable d: &dwarf::Data = nil
            (d, err) = f.dwarf()
            if test.want_dwarf {
                if err != nil {
                    t.common.errorf("want binary with DWARF, got error %v", err)
                }
            } else {
                if d != nil {
                    t.common.errorf("want binary with no DWARF, got DWARF")
                }
            }
        })
    }
}
