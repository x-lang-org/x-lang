// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/importer/gcimporter_test.go
module importer

import bytes
import cmd.compile.internal.syntax
import cmd.compile.internal.types2
import fmt
import go.build
import internal.exportdata
import internal.testenv
import os
import os.exec
import path
import path.filepath
import runtime
import strings
import sync
import testing
import time

export function test_main(mutable m: &testing::M) {
    build::default.goroot = testenv::goroot(nil)
    os::exit(m.run())
}

// compile runs the compiler on filename, with dirname as the working directory,
// and writes the output file to outdirname.
// compile gives the resulting package a packagepath of testdata/<filebasename>.
function compile(mutable t: &testing::T, dirname: string, filename: string, outdirname: string, packagefiles: {string: string}) -> string {
    let (basename, ok) = strings::cut_suffix(filepath::base(filename), ".go")
    if not ok {
        t.common.helper()
        t.common.fatalf("filename doesn't end in .go: %s", filename)
    }
    let objname = basename + ".o"
    let outname = filepath::join(outdirname, objname)
    let pkgpath = path::join("testdata", basename)
    let mutable importcfgfile = os::DEV_NULL
    if packagefiles.length() > 0 {
        importcfgfile = filepath::join(outdirname, basename) + ".importcfg"
        let mutable importcfg = &bytes::Buffer {}
        for (k, v) in packagefiles {
            fmt::fprintf(importcfg, "packagefile %s=%s\n", k, v)
        }
        {
            let err = os::write_file(importcfgfile, importcfg.bytes(), 0o655)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-p", pkgpath, "-D", "testdata", "-importcfg", importcfgfile, "-o", outname, filename)
    cmd.dir = dirname
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.helper()
        t.common.logf("%s", out)
        t.common.fatalf("go tool compile %s failed: %s", filename, err)
    }
    return outname
}

function test_path(mutable t: &testing::T, path: string, src_dir: string) -> &types2::Package {
    let t0 = time::now()
    let (pkg, err) = import_item(({string: &types2::Package})::new(), path, src_dir, nil)
    if err != nil {
        t.common.errorf("testPath(%s): %s", path, err)
        return nil
    }
    t.common.logf("testPath(%s): %v", path, time::since(t0))
    return pkg
}

function mktmpdir(mutable t: &testing::T) -> string {
    let tmpdir = t.common.temp_dir()
    {
        let err = os::mkdir(filepath::join(tmpdir, "testdata"), 0o700)
        if err != nil {
            t.common.fatal("mktmpdir:", err)
        }
    }
    return tmpdir
}

export function test_import_testdata(mutable t: &testing::T) {
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    testenv::must_have_go_build(t)
    let testfiles = { "exports.go": ["go/ast"], "generics.go": nil }
    for (testfile, want_imports) in testfiles {
        let tmpdir = mktmpdir(t)
        let mutable import_map = ({string: string})::new()
        for pkg in want_imports {
            let (export_item, _, err) = exportdata::find_pkg(pkg, "testdata")
            if export_item == "" {
                t.common.fatalf("no export data found for %s: %v", pkg, err)
            }
            import_map[pkg] = export_item
        }
        compile(t, "testdata", testfile, filepath::join(tmpdir, "testdata"), import_map)
        let path = "./testdata/" + strings::trim_suffix(testfile, ".go")
        {
            let mutable pkg = test_path(t, path, tmpdir)
            if pkg != nil {
                let got = fmt::sprint(pkg.imports())
                for want in want_imports {
                    if not strings::contains(got, want) {
                        t.common.errorf("Package(\"exports\").Imports() = %s, does not contain %s", got, want)
                    }
                }
            }
        }
    }
}

export function test_version_handling(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    const DIR = "./testdata/versions"
    let (list, err) = os::read_dir(DIR)
    if err != nil {
        t.common.fatal(err)
    }
    let tmpdir = mktmpdir(t)
    let corruptdir = filepath::join(tmpdir, "testdata", "versions")
    {
        let err = os::mkdir(corruptdir, 0o700)
        if err != nil {
            t.common.fatal(err)
        }
    }
    for f in list {
        let name = f.name()
        if not strings::has_suffix(name, ".a") {
            continue
        }
        if strings::contains(name, "corrupted") {
            continue
        }
        let mutable pkgpath = "./" + name[..<name.length() - 2]
        if testing::verbose() {
            t.common.logf("importing %s", name)
        }
        let (_, mutable err) = import_item(({string: &types2::Package})::new(), pkgpath, DIR, nil)
        if err != nil {
            if strings::contains(err.error(), "not the start of an archive file") {
                when name is {
                    "test_go1.8_4.a" | "test_go1.8_5.a" => {
                        continue
                    }
                }
            }
            if strings::contains(err.error(), "no longer supported") {
                when name is {
                    "test_go1.7_0.a" | "test_go1.7_1.a" | "test_go1.8_4.a" | "test_go1.8_5.a" | "test_go1.11_6b.a" | "test_go1.11_999b.a" => {
                        continue
                    }
                }
            }
            if strings::contains(err.error(), "newer version") {
                when name is {
                    "test_go1.11_999i.a" => {
                        continue
                    }
                }
            }
            t.common.errorf("import %q failed: %v", pkgpath, err)
            continue
        }
        let mutable data: [byte] = nil
        (data, err) = os::read_file(filepath::join(DIR, name))
        if err != nil {
            t.common.fatal(err)
        }
        let i = bytes::index(data, "\n$$B\n" as [byte]) + 5
        let j = bytes::index(data[i..], "\n$$\n" as [byte]) + i
        if i < 0 or j < 0 or i > j {
            t.common.fatalf("export data section not found (i = %d, j = %d)", i, j)
        }
        {
            let mutable k = j - 13
            while k >= i {
                data[k] += 1
                k -= 7
            }
        }
        pkgpath += "_corrupted"
        let filename = filepath::join(corruptdir, pkgpath) + ".a"
        os::write_file(filename, data, 0o666)
        (_, err) = import_item(({string: &types2::Package})::new(), pkgpath, corruptdir, nil)
        if err == nil {
            t.common.errorf("import corrupted %q succeeded", pkgpath)
        } else {
            {
                let msg = err.error()
                if not strings::contains(msg, "version skew") {
                    t.common.errorf("import %q error incorrect (%s)", pkgpath, msg)
                }
            }
        }
    }
}

export function test_import_std_lib(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("the imports can be expensive, and this test is especially slow when the build cache is empty")
    }
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    let mutable stderr = bytes::Buffer {}
    let mutable cmd = exec::command(testenv::go_tool_path(t), "list", "-f", "{{if .GoFiles}}{{.ImportPath}}{{end}}", "std")
    cmd.stderr = &stderr
    let (out, err) = cmd.output()
    if err != nil {
        t.common.fatalf("failed to run go list to determine stdlib packages: %v\nstderr:\n%v", err, stderr.string())
    }
    let pkgs = strings::fields(out as string)
    let mutable nimports: integer = 0
    for pkg in pkgs {
        t.run(pkg, function(t: &testing::T) {
            if test_path(t, pkg, filepath::join(testenv::goroot(t), "src", path::dir(pkg))) != nil {
                nimports += 1
            }
        })
    }
    const MIN_PKGS = 225
    if pkgs.length() < MIN_PKGS {
        t.common.fatalf("too few packages (%d) were imported", nimports)
    }
    t.common.logf("tested %d imports", nimports)
}

let imported_object_tests: [struct { name: string, want: string }] = [
    struct { name: string, want: string } { name: "crypto.Hash", want: "type Hash uint" },
    struct { name: string, want: string } { name: "go/ast.ObjKind", want: "type ObjKind int" },
    struct { name: string, want: string } { name: "go/types.Qualifier", want: "type Qualifier func(*Package) string" },
    struct { name: string, want: string } { name: "go/types.Comparable", want: "func Comparable(T Type) bool" },
    struct { name: string, want: string } { name: "math.Pi", want: "const Pi untyped float" },
    struct { name: string, want: string } { name: "math.Sin", want: "func Sin(x float64) float64" },
    struct { name: string, want: string } { name: "go/ast.NotNilFilter", want: "func NotNilFilter(_ string, v reflect.Value) bool" },
    struct { name: string, want: string } { name: "internal/exportdata.FindPkg", want: "func FindPkg(path string, srcDir string) (filename string, id string, err error)" },
    struct { name: string, want: string } { name: "context.Context", want: "type Context interface{Deadline() (deadline time.Time, ok bool); Done() <-chan struct{}; Err() error; Value(key any) any}" },
    struct { name: string, want: string } { name: "crypto.Decrypter", want: "type Decrypter interface{Decrypt(rand io.Reader, msg []byte, opts DecrypterOpts) (plaintext []byte, err error); Public() PublicKey}" },
    struct { name: string, want: string } { name: "encoding.BinaryMarshaler", want: "type BinaryMarshaler interface{MarshalBinary() (data []byte, err error)}" },
    struct { name: string, want: string } { name: "io.Reader", want: "type Reader interface{Read(p []byte) (n int, err error)}" },
    struct { name: string, want: string } { name: "io.ReadWriter", want: "type ReadWriter interface{Reader; Writer}" },
    struct { name: string, want: string } { name: "go/ast.Node", want: "type Node interface{End() go/token.Pos; Pos() go/token.Pos}" },
    struct { name: string, want: string } { name: "go/types.Type", want: "type Type interface{String() string; Underlying() Type}" }
]

export function test_imported_types(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    for test in imported_object_tests {
        let s = strings::split(test.name, ".")
        if s.length() != 2 {
            t.common.fatal("inconsistent test data")
        }
        let import_path = s[0]
        let obj_name = s[1]
        let (mutable pkg, err) = import_item(({string: &types2::Package})::new(), import_path, ".", nil)
        if err != nil {
            t.common.error(err)
            continue
        }
        let obj = pkg.scope().lookup(obj_name)
        if obj == nil {
            t.common.errorf("%s: object not found", test.name)
            continue
        }
        let got = types2::object_string(obj, types2::relative_to(pkg))
        if got != test.want {
            t.common.errorf("%s: got %q; want %q", test.name, got, test.want)
        }
        {
            let (named, _) = try_as<&types2::Named>(obj.type())
            if named != nil {
                verify_interface_method_recvs(t, named, 0)
            }
        }
    }
}

// verify_interface_method_recvs verifies that method receiver types
// are named if the methods belong to a named interface type.
function verify_interface_method_recvs(mutable t: &testing::T, mutable named: &types2::Named, level: integer) {
    if level > 10 {
        t.common.errorf("%s: embeds itself", named)
        return
    }
    let (mutable iface, _) = try_as<&types2::Interface>(named.underlying())
    if iface == nil {
        return
    }
    let want: types2::Type = iface
    {
        let mutable i = 0
        while i < iface.num_explicit_methods() {
            let mutable m = iface.explicit_method(i)
            let mutable recv = (assert_as<&types2::Signature>(m.object.type())).recv()
            if recv == nil {
                t.common.errorf("%s: missing receiver type", m)
                i += 1
                continue
            }
            if recv.object.type() != want {
                t.common.errorf("%s: got recv type %s; want %s", m, recv.object.type(), named)
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < iface.num_embeddeds() {
            {
                let (etype, _) = try_as<&types2::Named>(iface.embedded_type(i))
                if etype != nil {
                    verify_interface_method_recvs(t, etype, level + 1)
                }
            }
            i += 1
        }
    }
}

export function test_issue5815(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    let mutable pkg = import_pkg(t, "strings", ".")
    let mutable scope = pkg.scope()
    for name in scope.names() {
        let obj = scope.lookup(name)
        if obj.pkg() == nil {
            t.common.errorf("no pkg for %s", obj)
        }
        {
            let (mutable tname, _) = try_as<&types2::TypeName>(obj)
            if tname != nil {
                let mutable named = assert_as<&types2::Named>(tname.object.type())
                {
                    let mutable i = 0
                    while i < named.num_methods() {
                        let mutable m = named.method(i)
                        if m.pkg() == nil {
                            t.common.errorf("no pkg for %s", m)
                        }
                        i += 1
                    }
                }
            }
        }
    }
}

// Smoke test to ensure that imported methods get the correct package.
export function test_correct_method_package(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    let mutable imports = ({string: &types2::Package})::new()
    let (_, err) = import_item(imports, "net/http", ".", nil)
    if err != nil {
        t.common.fatal(err)
    }
    let mutex = (assert_as<&types2::TypeName>(imports["sync"].scope().lookup("Mutex"))).object.type()
    let (obj, _, _) = types2::lookup_field_or_method(types2::new_pointer(mutex), false, nil, "Lock")
    let mutable lock = assert_as<&types2::Func>(obj)
    {
        let got = lock.pkg().path()
        let want = "sync"
        if got != want {
            t.common.errorf("got package path %q; want %q", got, want)
        }
    }
}

export function test_issue13566(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    let tmpdir = mktmpdir(t)
    let testoutdir = filepath::join(tmpdir, "testdata")
    let (bpath, mutable err) = filepath::abs(filepath::join("testdata", "b.go"))
    if err != nil {
        t.common.fatal(err)
    }
    let mutable json_export: string = ""
    (json_export, _, err) = exportdata::find_pkg("encoding/json", "testdata")
    if json_export == "" {
        t.common.fatalf("no export data found for encoding/json: %v", err)
    }
    compile(t, "testdata", "a.go", testoutdir, { "encoding/json": json_export })
    compile(t, testoutdir, bpath, testoutdir, { "testdata/a": filepath::join(testoutdir, "a.o") })
    let mutable pkg = import_pkg(t, "./testdata/b", tmpdir)
    for imp in pkg.imports() {
        if imp.name() == "" {
            t.common.errorf("no name for %s package", imp.path())
        }
    }
}

export function test_issue13898(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    let imports = ({string: &types2::Package})::new()
    let (_, err) = import_item(imports, "go/internal/gcimporter", ".", nil)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable go_types_pkg: &types2::Package = nil
    for (path, pkg) in imports {
        if path == "go/types" {
            go_types_pkg = pkg
            break
        }
    }
    if go_types_pkg == nil {
        t.common.fatal("go/types not found")
    }
    let obj = lookup_obj(t, go_types_pkg.scope(), "Object")
    let (typ, ok) = try_as<&types2::Named>(obj.type())
    if not ok {
        t.common.fatalf("go/types.Object type is %v; wanted named type", typ)
    }
    let (m, index, indirect) = types2::lookup_field_or_method(typ, false, nil, "Pkg")
    if m == nil {
        t.common.fatalf("go/types.Object.Pkg not found (index = %v, indirect = %v)", index, indirect)
    }
    if m.pkg().path() != "go/types" {
        t.common.fatalf("found %v; want go/types", m.pkg())
    }
}

export function test_issue15517(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    let tmpdir = mktmpdir(t)
    compile(t, "testdata", "p.go", filepath::join(tmpdir, "testdata"), nil)
    let imports = ({string: &types2::Package})::new()
    {
        let mutable i = 0
        while i < 3 {
            {
                let (_, err) = import_item(imports, "./././testdata/p", tmpdir, nil)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            i += 1
        }
    }
}

export function test_issue15920(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    compile_and_import_pkg(t, "issue15920")
}

export function test_issue20046(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    let mutable pkg = compile_and_import_pkg(t, "issue20046")
    let obj = lookup_obj(t, pkg.scope(), "V")
    {
        let (m, index, indirect) = types2::lookup_field_or_method(obj.type(), false, nil, "M")
        if m == nil {
            t.common.fatalf("V.M not found (index = %v, indirect = %v)", index, indirect)
        }
    }
}

export function test_issue25301(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    compile_and_import_pkg(t, "issue25301")
}

export function test_issue25596(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    compile_and_import_pkg(t, "issue25596")
}

function import_pkg(mutable t: &testing::T, path: string, src_dir: string) -> &types2::Package {
    let (pkg, err) = import_item(({string: &types2::Package})::new(), path, src_dir, nil)
    if err != nil {
        t.common.helper()
        t.common.fatal(err)
    }
    return pkg
}

function compile_and_import_pkg(mutable t: &testing::T, name: string) -> &types2::Package {
    t.common.helper()
    let tmpdir = mktmpdir(t)
    compile(t, "testdata", name + ".go", filepath::join(tmpdir, "testdata"), nil)
    return import_pkg(t, "./testdata/" + name, tmpdir)
}

function lookup_obj(mutable t: &testing::T, mutable scope: &types2::Scope, name: string) -> types2::Object {
    {
        let obj = scope.lookup(name)
        if obj != nil {
            return obj
        }
    }
    t.common.helper()
    t.common.fatalf("%s not found", name)
    return nil
}

// ImportMap implements the types2.Importer interface.
type ImportMap = {string: &types2::Package}

export function (m: ImportMap).import(path: string) -> (&types2::Package, Error) {
    return (m[path], nil)
}

export function test_issue69912(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    let tmpdir = t.common.temp_dir()
    let testoutdir = filepath::join(tmpdir, "testdata")
    {
        let err = os::mkdir(testoutdir, 0o700)
        if err != nil {
            t.common.fatalf("making output dir: %v", err)
        }
    }
    compile(t, "testdata", "issue69912.go", testoutdir, nil)
    let (issue69912, err) = import_item(({string: &types2::Package})::new(), "./testdata/issue69912", tmpdir, nil)
    if err != nil {
        t.common.fatal(err)
    }
    let check = function(pkgname: string, src: string, imports: ImportMap) -> (&types2::Package, Error) {
        let (f, err) = syntax::parse(syntax::new_file_base(pkgname), strings::new_reader(src), nil, nil, 0)
        if err != nil {
            return (nil, err)
        }
        let mutable config = &types2::Config { importer: imports }
        return config.check(pkgname, [f], nil)
    }
    // Use the resulting package concurrently, via dot-imports, to exercise the
    // race of issue #69912.
    const P_SRC = "package p\n\nimport . \"issue69912\"\n\ntype S struct {\n\tf T\n}\n"
    let importer = { "issue69912": issue69912 }
    let mutable wg = sync::WaitGroup {}
    for _ in 0..<10 {
        wg.add(1)
        concurrently { function() {
            defer wg.done()
            {
                let (_, err) = check("p", P_SRC, importer)
                if err != nil {
                    t.common.errorf("Check failed: %v", err)
                }
            }
        }() }
    }
    wg.wait()
}

export function test_issue63285(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    let tmpdir = t.common.temp_dir()
    let testoutdir = filepath::join(tmpdir, "testdata")
    {
        let err = os::mkdir(testoutdir, 0o700)
        if err != nil {
            t.common.fatalf("making output dir: %v", err)
        }
    }
    compile(t, "testdata", "issue63285.go", testoutdir, nil)
    let (issue63285, err) = import_item(({string: &types2::Package})::new(), "./testdata/issue63285", tmpdir, nil)
    if err != nil {
        t.common.fatal(err)
    }
    let check = function(pkgname: string, src: string, imports: ImportMap) -> (&types2::Package, Error) {
        let (f, err) = syntax::parse(syntax::new_file_base(pkgname), strings::new_reader(src), nil, nil, 0)
        if err != nil {
            return (nil, err)
        }
        let mutable config = &types2::Config { importer: imports }
        return config.check(pkgname, [f], nil)
    }
    const P_SRC = "package p\n\nimport \"issue63285\"\n\nvar _ issue63285.A[issue63285.B[any]]\n"
    let importer = { "issue63285": issue63285 }
    {
        let (_, err) = check("p", P_SRC, importer)
        if err != nil {
            t.common.errorf("Check failed: %v", err)
        }
    }
}

export function test_gen_meth(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    let tmpdir = t.common.temp_dir()
    let testoutdir = filepath::join(tmpdir, "testdata")
    {
        let err = os::mkdir(testoutdir, 0o700)
        if err != nil {
            t.common.fatalf("making output dir: %v", err)
        }
    }
    compile(t, "testdata", "genmeth.go", testoutdir, nil)
    let (genmeth, err) = import_item(({string: &types2::Package})::new(), "./testdata/genmeth", tmpdir, nil)
    if err != nil {
        t.common.fatal(err)
    }
    let check = function(pkgname: string, src: string, imports: ImportMap) -> (&types2::Package, Error) {
        let (f, err) = syntax::parse(syntax::new_file_base(pkgname), strings::new_reader(src), nil, nil, 0)
        if err != nil {
            return (nil, err)
        }
        let mutable config = &types2::Config { importer: imports }
        return config.check(pkgname, [f], nil)
    }
    const P_SRC = "package p\n\nimport \"genmeth\"\n\nfunc _() {\n\tvar ex func(int) genmeth.List[int]\n\tvar fl func(genmeth.List[int]) genmeth.List[int]\n\n\tvar l genmeth.List[int]\n\tl = l.Map(ex).FlatMap(fl)\n\n\tvar bl genmeth.BiList[int, any]\n\tbl = bl.MapKeys(ex).Flip().FlatMapValues(fl).Flip()\n\n\tvar id func(int) int\n\n\tvar op genmeth.Option[int]\n\tvar _ int = op.MapIfPresent(id).Get()\n\n\tvar ol genmeth.OrderedList[int]\n\tvar _ int = ol.Min().Get()\n\n\tvar b genmeth.Box[int]\n\tb.Set(42)\n\tvar _ int = b.Get()\n}\n"
    let importer = { "genmeth": genmeth }
    {
        let (_, err) = check("p", P_SRC, importer)
        if err != nil {
            t.common.errorf("Check failed: %v", err)
        }
    }
}
