// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/internal/gcimporter/gcimporter_test.go
module gcimporter_test

import bytes
import fmt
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
import go.ast
import go.build
import go.importer
import go.parser
import go.token
import go.types
import go.internal.gcimporter as .

export function test_main(mutable m: &testing::M) {
    build::default.goroot = testenv::goroot(nil)
    os::exit(m.run())
}

// compile runs the compiler on filename, with dirname as the working directory,
// and writes the output file to outdirname.
// compile gives the resulting package a packagepath of testdata/<filebasename>.
function compile(mutable t: &testing::T, dirname: string, filename: string, outdirname: string, package_files: {string: string}, pkg_imports: [string]...) -> string {
    let (basename, ok) = strings::cut_suffix(filepath::base(filename), ".go")
    if not ok {
        t.common.fatalf("filename doesn't end in .go: %s", filename)
    }
    let objname = basename + ".o"
    let outname = filepath::join(outdirname, objname)
    let mutable importcfgfile = os::DEV_NULL
    if package_files.length() > 0 or pkg_imports.length() > 0 {
        importcfgfile = filepath::join(outdirname, basename) + ".importcfg"
        testenv::write_importcfg(t, importcfgfile, package_files, pkg_imports...)
    }
    let pkgpath = path::join("testdata", basename)
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-p", pkgpath, "-D", "testdata", "-importcfg", importcfgfile, "-o", outname, filename)
    cmd.dir = dirname
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.logf("%s", out)
        t.common.fatalf("go tool compile %s failed: %s", filename, err)
    }
    return outname
}

function test_path(mutable t: &testing::T, path: string, src_dir: string) -> &types::Package {
    let t0 = time::now()
    let fset = token::new_file_set()
    let (pkg, err) = import_item(fset, ({string: &types::Package})::new(), path, src_dir, nil)
    if err != nil {
        t.common.errorf("testPath(%s): %s", path, err)
        return nil
    }
    t.common.logf("testPath(%s): %v", path, time::since(t0))
    return pkg
}

let pkg_exts: [string; 2] = [".a", ".o"]

function mktmpdir(mutable t: &testing::T) -> string {
    let (tmpdir, err) = os::mkdir_temp("", "gcimporter_test")
    if err != nil {
        t.common.fatal("mktmpdir:", err)
    }
    {
        let err = os::mkdir(filepath::join(tmpdir, "testdata"), 0o700)
        if err != nil {
            os::remove_all(tmpdir)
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
    let mutable testfiles = { "exports.go": ["go/ast", "go/token"], "generics.go": nil }
    testfiles["exports.go"] = ["go/ast"]
    for (testfile, want_imports) in testfiles {
        let tmpdir = mktmpdir(t)
        defer os::remove_all(tmpdir)
        compile(t, "testdata", testfile, filepath::join(tmpdir, "testdata"), nil, want_imports...)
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

export function test_import_typeparam_tests(mutable t: &testing::T) {
    if testing::short() {
        t.common.skipf("in short mode, skipping test that requires export data for all of std")
    }
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    let goroot_test = filepath::join(testenv::goroot(t), "test")
    {
        let (_, err) = os::stat(goroot_test)
        if os::is_not_exist(err) {
            {
                let (_, err) = os::stat(filepath::join(testenv::goroot(t), "VERSION"))
                if err == nil {
                    t.common.skipf("skipping: GOROOT/test not present")
                }
            }
        }
    }
    testenv::must_have_go_build(t)
    let tmpdir = mktmpdir(t)
    defer os::remove_all(tmpdir)
    let root_dir = filepath::join(goroot_test, "typeparam")
    let (list, err) = os::read_dir(root_dir)
    if err != nil {
        t.common.fatal(err)
    }
    for entry in list {
        if entry.is_dir() or not strings::has_suffix(entry.name(), ".go") {
            continue
        }
        t.run(entry.name(), function(mutable t: &testing::T) {
            let filename = filepath::join(root_dir, entry.name())
            let (src, err) = os::read_file(filename)
            if err != nil {
                t.common.fatal(err)
            }
            if not bytes::has_prefix(src, "// run" as [byte]) and not bytes::has_prefix(src, "// compile" as [byte]) {
                t.common.skipf("not detected as a run test")
            }
            compile(t, root_dir, entry.name(), filepath::join(tmpdir, "testdata"), nil, filename)
            let pkg_name = strings::trim_suffix(entry.name(), ".go")
            let mutable imported = import_pkg(t, "./testdata/" + pkg_name, tmpdir)
            let mutable checked = check_file(t, filename, src)
            let mutable seen = ({string: boolean})::new()
            for name in imported.scope().names() {
                if not token::is_exported(name) {
                    continue
                }
                seen[name] = true
                let imported_obj = imported.scope().lookup(name)
                let mutable got = types::object_string(imported_obj, types::relative_to(imported))
                got = sanitize_object_string(got)
                let checked_obj = checked.scope().lookup(name)
                if checked_obj == nil {
                    t.common.fatalf("imported object %q was not type-checked", name)
                }
                let mutable want = types::object_string(checked_obj, types::relative_to(checked))
                want = sanitize_object_string(want)
                if got != want {
                    t.common.errorf("imported %q as %q, want %q", name, got, want)
                }
            }
            for name in checked.scope().names() {
                if not token::is_exported(name) or seen[name] {
                    continue
                }
                t.common.errorf("did not import object %q", name)
            }
        })
    }
}

// sanitize_object_string removes type parameter debugging markers from an object
// string, to normalize it for comparison.
// TODO(rfindley): this should not be necessary.
function sanitize_object_string(s: string) -> string {
    let mutable runes: [character] = nil
    for r in s {
        if '₀' <= r and r < '₀' + 10 {
            continue
        }
        runes = runes.appending(r)
    }
    return runes as string
}

function check_file(mutable t: &testing::T, filename: string, src: [byte]) -> &types::Package {
    let fset = token::new_file_set()
    let (f, mutable err) = parser::parse_file(fset, filename, src, parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable config = types::Config { importer: importer::default() }
    let mutable pkg: &types::Package = nil
    (pkg, err) = config.check("", fset, [f], nil)
    if err != nil {
        t.common.fatal(err)
    }
    return pkg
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
    defer os::remove_all(tmpdir)
    let corruptdir = filepath::join(tmpdir, "testdata", "versions")
    {
        let err = os::mkdir(corruptdir, 0o700)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let fset = token::new_file_set()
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
        let (_, mutable err) = import_item(fset, ({string: &types::Package})::new(), pkgpath, DIR, nil)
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
                    "test_go1.7_0.a" | "test_go1.7_1.a" | "test_go1.8_4.a" | "test_go1.8_5.a" | "test_go1.11_0i.a" | "test_go1.11_6b.a" | "test_go1.11_999b.a" | "test_go1.11_999i.a" => {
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
        (_, err) = import_item(fset, ({string: &types::Package})::new(), pkgpath, corruptdir, nil)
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
    let mutable cmd = exec::command("go", "list", "-f", "{{if .GoFiles}}{{.ImportPath}}{{end}}", "std")
    cmd.stderr = &stderr
    let (out, err) = cmd.output()
    if err != nil {
        t.common.fatalf("failed to run go list to determine stdlib packages: %v\nstderr:\n%v", err, stderr.string())
    }
    let pkgs = strings::fields(out as string)
    let mutable nimports: integer = 0
    for pkg in pkgs {
        if pkg == "std" or strings::has_prefix(pkg, "std/") {
            continue
        }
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
    let fset = token::new_file_set()
    for test in imported_object_tests {
        let s = strings::split(test.name, ".")
        if s.length() != 2 {
            t.common.fatal("inconsistent test data")
        }
        let import_path = s[0]
        let obj_name = s[1]
        let (mutable pkg, err) = import_item(fset, ({string: &types::Package})::new(), import_path, ".", nil)
        if err != nil {
            t.common.error(err)
            continue
        }
        let obj = pkg.scope().lookup(obj_name)
        if obj == nil {
            t.common.errorf("%s: object not found", test.name)
            continue
        }
        let got = types::object_string(obj, types::relative_to(pkg))
        if got != test.want {
            t.common.errorf("%s: got %q; want %q", test.name, got, test.want)
        }
        {
            let (named, _) = try_as<&types::Named>(obj.type())
            if named != nil {
                verify_interface_method_recvs(t, named, 0)
            }
        }
    }
}

// verify_interface_method_recvs verifies that method receiver types
// are named if the methods belong to a named interface type.
function verify_interface_method_recvs(mutable t: &testing::T, mutable named: &types::Named, level: integer) {
    if level > 10 {
        t.common.errorf("%s: embeds itself", named)
        return
    }
    let (mutable iface, _) = try_as<&types::Interface>(named.underlying())
    if iface == nil {
        return
    }
    {
        let mutable i = 0
        while i < iface.num_explicit_methods() {
            let mutable m = iface.explicit_method(i)
            let mutable recv = m.signature().recv()
            if recv == nil {
                t.common.errorf("%s: missing receiver type", m)
                i += 1
                continue
            }
            if recv.object.type() != named {
                t.common.errorf("%s: got recv type %s; want %s", m, recv.object.type(), named)
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < iface.num_embeddeds() {
            {
                let (etype, _) = try_as<&types::Named>(iface.embedded_type(i))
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
            let (mutable tname, _) = try_as<&types::TypeName>(obj)
            if tname != nil {
                let mutable named = assert_as<&types::Named>(tname.object.type())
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
    let mutable imports = ({string: &types::Package})::new()
    let fset = token::new_file_set()
    let (_, err) = import_item(fset, imports, "net/http", ".", nil)
    if err != nil {
        t.common.fatal(err)
    }
    let mutex = (assert_as<&types::TypeName>(imports["sync"].scope().lookup("Mutex"))).object.type()
    let mutable mset = types::new_method_set(types::new_pointer(mutex))
    let mutable sel = mset.lookup(nil, "Lock")
    let mutable lock = assert_as<&types::Func>(sel.obj())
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
    defer os::remove_all(tmpdir)
    let testoutdir = filepath::join(tmpdir, "testdata")
    let (bpath, err) = filepath::abs(filepath::join("testdata", "b.go"))
    if err != nil {
        t.common.fatal(err)
    }
    compile(t, "testdata", "a.go", testoutdir, nil, "encoding/json")
    compile(t, testoutdir, bpath, testoutdir, { "testdata/a": filepath::join(testoutdir, "a.o") }, "encoding/json")
    let mutable pkg = import_pkg(t, "./testdata/b", tmpdir)
    for imp in pkg.imports() {
        if imp.name() == "" {
            t.common.errorf("no name for %s package", imp.path())
        }
    }
}

export function test_type_naming_order(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    let tmpdir = mktmpdir(t)
    defer os::remove_all(tmpdir)
    let testoutdir = filepath::join(tmpdir, "testdata")
    compile(t, "testdata", "g.go", testoutdir, nil)
    _ = import_pkg(t, "./testdata/g", tmpdir)
}

export function test_issue13898(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    let fset = token::new_file_set()
    let imports = ({string: &types::Package})::new()
    let (_, err) = import_item(fset, imports, "go/internal/gcimporter", ".", nil)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable go_types_pkg: &types::Package = nil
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
    let (typ, mutable ok) = try_as<&types::Named>(obj.type())
    if not ok {
        t.common.fatalf("go/types.Object type is %v; wanted named type", typ)
    }
    let mutable sel = types::Selection {}
    (sel, ok) = types::lookup_selection(typ, false, nil, "Pkg")
    if not ok {
        t.common.fatalf("go/types.Object.Pkg not found")
    }
    if sel.obj().pkg().path() != "go/types" {
        t.common.fatalf("found %v; want go/types", sel.obj().pkg())
    }
}

export function test_issue15517(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    let tmpdir = mktmpdir(t)
    defer os::remove_all(tmpdir)
    compile(t, "testdata", "p.go", filepath::join(tmpdir, "testdata"), nil)
    let imports = ({string: &types::Package})::new()
    let fset = token::new_file_set()
    {
        let mutable i = 0
        while i < 3 {
            {
                let (_, err) = import_item(fset, imports, "./././testdata/p", tmpdir, nil)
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
        let (_, ok) = types::lookup_selection(obj.type(), false, nil, "M")
        if not ok {
            t.common.fatalf("V.M not found")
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

export function test_issue57015(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::COMPILER != "gc" {
        t.common.skipf("gc-built packages not available (compiler = %s)", runtime::COMPILER)
    }
    compile_and_import_pkg(t, "issue57015")
}

function import_pkg(mutable t: &testing::T, path: string, src_dir: string) -> &types::Package {
    let fset = token::new_file_set()
    let (pkg, err) = import_item(fset, ({string: &types::Package})::new(), path, src_dir, nil)
    if err != nil {
        t.common.helper()
        t.common.fatal(err)
    }
    return pkg
}

function compile_and_import_pkg(mutable t: &testing::T, name: string) -> &types::Package {
    t.common.helper()
    let tmpdir = mktmpdir(t)
    defer os::remove_all(tmpdir)
    compile(t, "testdata", name + ".go", filepath::join(tmpdir, "testdata"), nil)
    return import_pkg(t, "./testdata/" + name, tmpdir)
}

function lookup_obj(mutable t: &testing::T, mutable scope: &types::Scope, name: string) -> types::Object {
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

// ImportMap implements the types.Importer interface.
type ImportMap = {string: &types::Package}

export function (m: ImportMap).import(path: string) -> (&types::Package, Error) {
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
    let fset = token::new_file_set()
    let (issue69912, err) = import_item(fset, ({string: &types::Package})::new(), "./testdata/issue69912", tmpdir, nil)
    if err != nil {
        t.common.fatal(err)
    }
    let check = function(pkgname: string, src: string, imports: ImportMap) -> (&types::Package, Error) {
        let (f, err) = parser::parse_file(fset, "a.go", src, parser::SKIP_OBJECT_RESOLUTION)
        if err != nil {
            return (nil, err)
        }
        let mutable config = &types::Config { importer: imports }
        return config.check(pkgname, fset, [f], nil)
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
    let fset = token::new_file_set()
    let (genmeth, err) = import_item(fset, ({string: &types::Package})::new(), "./testdata/genmeth", tmpdir, nil)
    if err != nil {
        t.common.fatal(err)
    }
    let check = function(pkgname: string, src: string, imports: ImportMap) -> (&types::Package, Error) {
        let (f, err) = parser::parse_file(fset, "genmeth.go", src, parser::SKIP_OBJECT_RESOLUTION)
        if err != nil {
            return (nil, err)
        }
        let mutable config = &types::Config { importer: imports }
        return config.check(pkgname, fset, [f], nil)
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
