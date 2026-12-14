// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/internal/gccgoimporter/importer_test.go
module gccgoimporter

import go.types
import internal.testenv
import os
import os.exec
import path.filepath
import regexp
import strconv
import testing

struct ImporterTest {
    pkgpath: string,
    name: string,
    want: string,
    wantval: string,
    wantinits: [string],
    gccgo_version: integer,
}

function run_importer_test(mutable t: &testing::T, imp: Importer, initmap: {&types::Package: InitData}, test: &ImporterTest) {
    let (mutable pkg, err) = imp(({string: &types::Package})::new(), test.pkgpath, ".", nil)
    if err != nil {
        t.common.error(err)
        return
    }
    if test.name != "" {
        let obj = pkg.scope().lookup(test.name)
        if obj == nil {
            t.common.errorf("%s: object not found", test.name)
            return
        }
        let got = types::object_string(obj, types::relative_to(pkg))
        if got != test.want {
            t.common.errorf("%s: got %q; want %q", test.name, got, test.want)
        }
        if test.wantval != "" {
            let gotval = (assert_as<&types::Const>(obj)).val().string()
            if gotval != test.wantval {
                t.common.errorf("%s: got val %q; want val %q", test.name, gotval, test.wantval)
            }
        }
    }
    if test.wantinits.length() > 0 {
        let initdata = initmap[pkg]
        let mutable found = false
        for pkginit in initdata.inits {
            if pkginit.init_func == test.wantinits[0] {
                found = true
                break
            }
        }
        if not found {
            t.common.errorf("%s: could not find expected function %q", test.pkgpath, test.wantinits[0])
        }
    }
}

// When adding tests to this list, be sure to set the 'gccgoVersion'
// field if the testcases uses a "recent" Go addition (ex: aliases).
let importer_tests: [ImporterTest; 23] = [ImporterTest { pkgpath: "pointer", name: "Int8Ptr", want: "type Int8Ptr *int8" }, ImporterTest { pkgpath: "complexnums", name: "NN", want: "const NN untyped complex", wantval: "(-1 + -1i)" }, ImporterTest { pkgpath: "complexnums", name: "NP", want: "const NP untyped complex", wantval: "(-1 + 1i)" }, ImporterTest { pkgpath: "complexnums", name: "PN", want: "const PN untyped complex", wantval: "(1 + -1i)" }, ImporterTest { pkgpath: "complexnums", name: "PP", want: "const PP untyped complex", wantval: "(1 + 1i)" }, ImporterTest { pkgpath: "conversions", name: "Bits", want: "const Bits Units", wantval: "\"bits\"" }, ImporterTest { pkgpath: "time", name: "Duration", want: "type Duration int64" }, ImporterTest { pkgpath: "time", name: "Nanosecond", want: "const Nanosecond Duration", wantval: "1" }, ImporterTest { pkgpath: "unicode", name: "IsUpper", want: "func IsUpper(r rune) bool" }, ImporterTest { pkgpath: "unicode", name: "MaxRune", want: "const MaxRune untyped rune", wantval: "1114111" }, ImporterTest { pkgpath: "imports", wantinits: ["imports..import", "fmt..import"] }, ImporterTest { pkgpath: "importsar", name: "Hello", want: "var Hello string" }, ImporterTest { pkgpath: "aliases", name: "A14", gccgo_version: 7, want: "type A14 = func(int, T0) chan T2" }, ImporterTest { pkgpath: "aliases", name: "C0", gccgo_version: 7, want: "type C0 struct{f1 C1; f2 C1}" }, ImporterTest { pkgpath: "escapeinfo", name: "NewT", want: "func NewT(data []byte) *T" }, ImporterTest { pkgpath: "issue27856", name: "M", gccgo_version: 7, want: "type M struct{E F}" }, ImporterTest { pkgpath: "v1reflect", name: "Type", want: "type Type interface{Align() int; AssignableTo(u Type) bool; Bits() int; ChanDir() ChanDir; Elem() Type; Field(i int) StructField; FieldAlign() int; FieldByIndex(index []int) StructField; FieldByName(name string) (StructField, bool); FieldByNameFunc(match func(string) bool) (StructField, bool); Implements(u Type) bool; In(i int) Type; IsVariadic() bool; Key() Type; Kind() Kind; Len() int; Method(int) Method; MethodByName(string) (Method, bool); Name() string; NumField() int; NumIn() int; NumMethod() int; NumOut() int; Out(i int) Type; PkgPath() string; Size() uintptr; String() string; common() *commonType; rawString() string; runtimeType() *runtimeType; uncommon() *uncommonType}" }, ImporterTest { pkgpath: "nointerface", name: "I", want: "type I int" }, ImporterTest {
    pkgpath: "issue29198",
    name: "FooServer",
    gccgo_version: 7,
    want: "type FooServer struct{FooServer *FooServer; user string; ctx context.Context}",
}, ImporterTest { pkgpath: "issue30628", name: "Apple", want: "type Apple struct{hey sync.RWMutex; x int; RQ [517]struct{Count uintptr; NumBytes uintptr; Last uintptr}}" }, ImporterTest { pkgpath: "issue31540", name: "S", gccgo_version: 7, want: "type S struct{b int; map[Y]Z}" }, ImporterTest { pkgpath: "issue34182", name: "T1", want: "type T1 struct{f *T2}" }, ImporterTest { pkgpath: "notinheap", name: "S", want: "type S struct{}" }]

export function test_gox_importer(t: &testing::T) {
    testenv::must_have_exec(t)
    let initmap = ({&types::Package: InitData})::new()
    let imp = get_importer(["testdata"], initmap)
    for test in importer_tests {
        run_importer_test(t, imp, initmap, &test)
    }
}

// gccgo_path returns a path to gccgo if it is present (either in
// path or specified via GCCGO environment variable), or an
// empty string if no gccgo is available.
function gccgo_path() -> string {
    let mutable gccgoname = os::getenv("GCCGO")
    if gccgoname == "" {
        gccgoname = "gccgo"
    }
    {
        let (gpath, gerr) = exec::look_path(gccgoname)
        if gerr == nil {
            return gpath
        }
    }
    return ""
}

export function test_obj_importer(mutable t: &testing::T) {
    let gpath = gccgo_path()
    if gpath == "" {
        t.common.skip("This test needs gccgo")
    }
    let (verout, mutable err) = testenv::command(t, gpath, "--version").combined_output()
    if err != nil {
        t.common.logf("%s", verout)
        t.common.fatal(err)
    }
    let vers = regexp::must_compile("(\\d+)\\.(\\d+)").find_submatch(verout)
    if vers.length() == 0 {
        t.common.fatalf("could not find version number in %s", verout)
    }
    let mutable major: integer = 0
    (major, err) = strconv::atoi(vers[1] as string)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable minor: integer = 0
    (minor, err) = strconv::atoi(vers[2] as string)
    if err != nil {
        t.common.fatal(err)
    }
    t.common.logf("gccgo version %d.%d", major, minor)
    let tmpdir = t.common.temp_dir()
    let initmap = ({&types::Package: InitData})::new()
    let imp = get_importer([tmpdir], initmap)
    let artmpdir = t.common.temp_dir()
    let arinitmap = ({&types::Package: InitData})::new()
    let arimp = get_importer([artmpdir], arinitmap)
    for test in importer_tests {
        if major < test.gccgo_version {
            t.common.logf("skipping %q: not supported before gccgo version %d", test.pkgpath, test.gccgo_version)
            continue
        }
        let gofile = filepath::join("testdata", test.pkgpath + ".go")
        {
            let (_, err) = os::stat(gofile)
            if os::is_not_exist(err) {
                continue
            }
        }
        let ofile = filepath::join(tmpdir, test.pkgpath + ".o")
        let afile = filepath::join(artmpdir, "lib" + test.pkgpath + ".a")
        let mutable cmd = testenv::command(t, gpath, "-fgo-pkgpath=" + test.pkgpath, "-c", "-o", ofile, gofile)
        let (mutable out, mutable err) = cmd.combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatalf("gccgo %s failed: %s", gofile, err)
        }
        run_importer_test(t, imp, initmap, &test)
        let mutable ar = os::getenv("AR")
        if ar == "" {
            ar = "ar"
        }
        cmd = testenv::command(t, ar, "cr", afile, ofile)
        (out, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("%s", out)
            t.common.fatalf("%s cr %s %s failed: %s", ar, afile, ofile, err)
        }
        run_importer_test(t, arimp, arinitmap, &test)
        {
            err = os::remove(ofile)
            if err != nil {
                t.common.fatal(err)
            }
        }
        {
            err = os::remove(afile)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
}
