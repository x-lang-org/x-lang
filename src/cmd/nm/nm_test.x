// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/nm/nm_test.go
module main

import internal.obscuretestdata
import internal.platform
import internal.testenv
import os
import path.filepath
import runtime
import strings
import testing
import text.template

// test_main executes the test binary as the nm command if
// GO_NMTEST_IS_NM is set, and runs the tests otherwise.
export function test_main(mutable m: &testing::M) {
    if os::getenv("GO_NMTEST_IS_NM") != "" {
        main()
        os::exit(0)
    }
    os::setenv("GO_NMTEST_IS_NM", "1")
    os::exit(m.run())
}

export function test_non_go_execs(mutable t: &testing::T) {
    t.parallel()
    let testfiles = [
        "debug/elf/testdata/gcc-386-freebsd-exec", "debug/elf/testdata/gcc-amd64-linux-exec",
        "debug/macho/testdata/gcc-386-darwin-exec.base64",
        "debug/macho/testdata/gcc-amd64-darwin-exec.base64",
        "debug/pe/testdata/gcc-386-mingw-exec", "debug/plan9obj/testdata/amd64-plan9-exec",
        "debug/plan9obj/testdata/386-plan9-exec",
        "internal/xcoff/testdata/gcc-ppc64-aix-dwarf2-exec"
    ]
    for f in testfiles {
        let mutable exepath = filepath::join(testenv::goroot(t), "src", f)
        if strings::has_suffix(f, ".base64") {
            let (tf, err) = obscuretestdata::decode_to_temp_file(exepath)
            if err != nil {
                t.common.errorf("obscuretestdata.DecodeToTempFile(%s): %v", exepath, err)
                continue
            }
            defer os::remove(tf)
            exepath = tf
        }
        let mutable cmd = testenv::command(t, testenv::executable(t), exepath)
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.errorf("go tool nm %v: %v\n%s", exepath, err, out as string)
        }
    }
}

function test_go_exec_inner(mutable t: &testing::T, iscgo: boolean, isexternallinker: boolean) {
    t.parallel()
    let tmpdir = t.common.temp_dir()
    let src = filepath::join(tmpdir, "a.go")
    let (mutable file, mutable err) = os::create(src)
    if err != nil {
        t.common.fatal(err)
    }
    err = template::must(template::new("main").parse(TESTEXEC)).execute(file, iscgo)
    {
        let e = file.close()
        if err == nil {
            err = e
        }
    }
    if err != nil {
        t.common.fatal(err)
    }
    let exe = filepath::join(tmpdir, "a.exe")
    let mutable args = ["build", "-o", exe]
    if iscgo {
        let mutable linkmode = "internal"
        if isexternallinker {
            linkmode = "external"
        }
        args = args.appending_all(["-ldflags", "-linkmode=" + linkmode])
    }
    args = args.appending(src)
    let mutable out: [byte] = nil
    (out, err) = testenv::command(t, testenv::go_tool_path(t), args...).combined_output()
    if err != nil {
        t.common.fatalf("building test executable failed: %s %s", err, out)
    }
    (out, err) = testenv::command(t, exe).combined_output()
    if err != nil {
        t.common.fatalf("running test executable failed: %s %s", err, out)
    }
    let mutable names = ({string: string})::new()
    for line in strings::split(out as string, "\n") {
        if line == "" {
            continue
        }
        let f = strings::split(line, "=")
        if f.length() != 2 {
            t.common.fatalf("unexpected output line: %q", line)
        }
        names["main." + f[0]] = f[1]
    }
    let runtime_syms = {
        "runtime.text": "T",
        "runtime.etext": "T",
        "runtime.rodata": "R",
        "runtime.erodata": "R",
        "runtime.epclntab": "R",
        "runtime.noptrdata": "D",
        "runtime.bss": "B",
        "runtime.noptrbss": "B",
    }
    (out, err) = testenv::command(t, testenv::executable(t), exe).combined_output()
    if err != nil {
        t.common.fatalf("go tool nm: %v\n%s", err, out as string)
    }
    let relocated = function(code: string) -> boolean {
        if runtime::GOOS == "aix" {
            when code is {
                "T" | "t" | "R" | "r" => {
                    return iscgo
                }
                "D" | "d" | "B" | "b" => {
                    return true
                }
            }
        }
        if platform::default_pie(runtime::GOOS, runtime::GOARCH, false) {
            return true
        }
        return false
    }
    let dups = ({string: boolean})::new()
    for line in strings::split(out as string, "\n") {
        let f = strings::fields(line)
        if f.length() < 3 {
            continue
        }
        let name = f[2]
        {
            let (addr, found) = names[name]
            if found {
                {
                    let want = addr
                    let have = "0x" + f[0]
                    if have != want {
                        if not relocated(f[1]) {
                            t.common.errorf("want %s address for %s symbol, but have %s", want, name, have)
                        }
                    }
                }
                names.remove(name)
            }
        }
        {
            let (_, found) = dups[name]
            if found {
                t.common.errorf("duplicate name of %q is found", name)
            }
        }
        {
            let (mutable stype, found) = runtime_syms[name]
            if found {
                if runtime::GOOS == "plan9" and stype == "R" {
                    stype = "D"
                }
                {
                    let want = stype
                    let have = strings::to_upper(f[1])
                    if have != want {
                        if runtime::GOOS == "android" and name == "runtime.epclntab" and have == "D" {
                            t.common.logf("(ignoring on %s) want %s type for %s symbol, but have %s", runtime::GOOS, want, name, have)
                        } else {
                            t.common.errorf("want %s type for %s symbol, but have %s", want, name, have)
                        }
                    }
                }
                runtime_syms.remove(name)
            }
        }
    }
    if names.length() > 0 {
        t.common.errorf("executable is missing %v symbols", names)
    }
    if runtime_syms.length() > 0 {
        t.common.errorf("executable is missing %v symbols", runtime_syms)
    }
}

export function test_go_exec(t: &testing::T) {
    test_go_exec_inner(t, false, false)
}

function test_go_lib_inner(mutable t: &testing::T, iscgo: boolean) {
    t.parallel()
    let tmpdir = t.common.temp_dir()
    let gopath = filepath::join(tmpdir, "gopath")
    let libpath = filepath::join(gopath, "src", "mylib")
    let mutable err = os::mkdir_all(libpath, 0o777)
    if err != nil {
        t.common.fatal(err)
    }
    let src = filepath::join(libpath, "a.go")
    let mutable file: &os::File = nil
    (file, err) = os::create(src)
    if err != nil {
        t.common.fatal(err)
    }
    err = template::must(template::new("mylib").parse(TESTLIB)).execute(file, iscgo)
    {
        let e = file.close()
        if err == nil {
            err = e
        }
    }
    if err == nil {
        err = os::write_file(filepath::join(libpath, "go.mod"), "module mylib\n" as [byte], 0o666)
    }
    if err != nil {
        t.common.fatal(err)
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-buildmode=archive", "-o", "mylib.a", ".")
    cmd.dir = libpath
    cmd.env = os::environ().appending("GOPATH=" + gopath)
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("building test lib failed: %s %s", err, out)
    }
    let mylib = filepath::join(libpath, "mylib.a")
    (out, err) = testenv::command(t, testenv::executable(t), mylib).combined_output()
    if err != nil {
        t.common.fatalf("go tool nm: %v\n%s", err, out as string)
    }
    struct SymType {
        export type: string,
        export name: string,
        export c_sym: boolean,
        export found: boolean,
    }
    let mutable syms: [SymType] = [SymType { type: "B", name: "mylib.Testdata", c_sym: false, found: false }, SymType { type: "T", name: "mylib.Testfunc", c_sym: false, found: false }]
    if iscgo {
        syms = syms.appending(SymType { type: "B", name: "mylib.TestCgodata", c_sym: false, found: false })
        syms = syms.appending(SymType { type: "T", name: "mylib.TestCgofunc", c_sym: false, found: false })
        if runtime::GOOS == "darwin" or runtime::GOOS == "ios" or (runtime::GOOS == "windows" and runtime::GOARCH == "386") {
            syms = syms.appending(SymType { type: "D", name: "_cgodata", c_sym: true, found: false })
            syms = syms.appending(SymType { type: "T", name: "_cgofunc", c_sym: true, found: false })
        } else if runtime::GOOS == "aix" {
            syms = syms.appending(SymType { type: "D", name: "cgodata", c_sym: true, found: false })
            syms = syms.appending(SymType { type: "T", name: ".cgofunc", c_sym: true, found: false })
        } else {
            syms = syms.appending(SymType { type: "D", name: "cgodata", c_sym: true, found: false })
            syms = syms.appending(SymType { type: "T", name: "cgofunc", c_sym: true, found: false })
        }
    }
    for line in strings::split(out as string, "\n") {
        let f = strings::fields(line)
        let mutable typ: string = ""
        let mutable name: string = ""
        let mutable csym: boolean = false
        if iscgo {
            if f.length() < 4 {
                continue
            }
            csym = not strings::contains(f[0], "_go_.o")
            typ = f[2]
            name = f[3]
        } else {
            if f.length() < 3 {
                continue
            }
            typ = f[1]
            name = f[2]
        }
        for i in 0..<syms.length() {
            let mutable sym = &syms[i]
            if sym.type == typ and sym.name == name and sym.c_sym == csym {
                if sym.found {
                    t.common.fatalf("duplicate symbol %s %s", sym.type, sym.name)
                }
                sym.found = true
            }
        }
    }
    for sym in syms {
        if not sym.found {
            t.common.errorf("cannot found symbol %s %s", sym.type, sym.name)
        }
    }
}

export function test_go_lib(t: &testing::T) {
    test_go_lib_inner(t, false)
}

const TESTEXEC = "\npackage main\n\nimport \"fmt\"\n{{if .}}import \"C\"\n{{end}}\n\nfunc main() {\n\ttestfunc()\n}\n\nvar testdata uint32\n\nfunc testfunc() {\n\tfmt.Printf(\"main=%p\\n\", main)\n\tfmt.Printf(\"testfunc=%p\\n\", testfunc)\n\tfmt.Printf(\"testdata=%p\\n\", &testdata)\n}\n"

const TESTLIB = "\npackage mylib\n\n{{if .}}\n// int cgodata = 5;\n// void cgofunc(void) {}\nimport \"C\"\n\nvar TestCgodata = C.cgodata\n\nfunc TestCgofunc() {\n\tC.cgofunc()\n}\n{{end}}\n\nvar Testdata uint32\n\nfunc Testfunc() {}\n"
