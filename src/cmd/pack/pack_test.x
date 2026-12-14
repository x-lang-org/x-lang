// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/pack/pack_test.go
module main

import bufio
import bytes
import cmd.internal.archive
import fmt
import internal.testenv
import io
import io.fs
import os
import path.filepath
import runtime
import strings
import testing
import time

// test_main executes the test binary as the pack command if
// GO_PACKTEST_IS_PACK is set, and runs the tests otherwise.
export function test_main(mutable m: &testing::M) {
    if os::getenv("GO_PACKTEST_IS_PACK") != "" {
        main()
        os::exit(0)
    }
    os::setenv("GO_PACKTEST_IS_PACK", "1")
    os::exit(m.run())
}

// pack_path returns the path to the "pack" binary to run.
function pack_path(t: testing::TB) -> string {
    return testenv::executable(t)
}

// test_create_inner creates an archive in the specified directory.
function test_create_inner(mutable t: &testing::T, dir: string) {
    let name = filepath::join(dir, "pack.a")
    let mutable ar = open_archive(name, os::O_RDWR | os::O_CREATE, nil)
    ar.add_file(hello_file.reset())
    ar.a.file().close()
    ar = open_archive(name, os::O_RDONLY, [hello_file.name_field])
    let mutable buf = strings::Builder {}
    stdout = &buf
    verbose = true
    defer function() {
        stdout = os::stdout
        verbose = false
    }()
    ar.scan(ar.print_contents)
    ar.a.file().close()
    let result = buf.string()
    let expect = fmt::sprintf("%s\n%s", hello_file.name_field, hello_file.contents)
    if result != expect {
        t.common.fatalf("expected %q got %q", expect, result)
    }
}

// Test that we can create an archive, write to it, and get the same contents back.
// Tests the rv and then the pv command on a new archive.
export function test_create(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    test_create_inner(t, dir)
}

// Test that we can create an archive twice with the same name (Issue 8369).
export function test_create_twice(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    test_create_inner(t, dir)
    test_create_inner(t, dir)
}

// Test that we can create an archive, put some files in it, and get back a correct listing.
// Tests the tv command.
export function test_table_of_contents(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    let name = filepath::join(dir, "pack.a")
    let mutable ar = open_archive(name, os::O_RDWR | os::O_CREATE, nil)
    ar.add_file(hello_file.reset())
    ar.add_file(goodbye_file.reset())
    ar.a.file().close()
    let mutable buf = strings::Builder {}
    stdout = &buf
    verbose = true
    defer function() {
        stdout = os::stdout
        verbose = false
    }()
    ar = open_archive(name, os::O_RDONLY, nil)
    ar.scan(ar.table_of_contents)
    ar.a.file().close()
    let mutable result = buf.string()
    let mutable expect = fmt::sprintf("%s\n%s\n", hello_file.entry(), goodbye_file.entry())
    if result != expect {
        t.common.fatalf("expected %q got %q", expect, result)
    }
    verbose = false
    buf.reset()
    ar = open_archive(name, os::O_RDONLY, nil)
    ar.scan(ar.table_of_contents)
    ar.a.file().close()
    result = buf.string()
    expect = fmt::sprintf("%s\n%s\n", hello_file.name_field, goodbye_file.name_field)
    if result != expect {
        t.common.fatalf("expected %q got %q", expect, result)
    }
    verbose = false
    buf.reset()
    ar = open_archive(name, os::O_RDONLY, [hello_file.name_field])
    ar.scan(ar.table_of_contents)
    ar.a.file().close()
    result = buf.string()
    expect = fmt::sprintf("%s\n", hello_file.name_field)
    if result != expect {
        t.common.fatalf("expected %q got %q", expect, result)
    }
}

// Test that we can create an archive, put some files in it, and get back a file.
// Tests the x command.
export function test_extract(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    let name = filepath::join(dir, "pack.a")
    let mutable ar = open_archive(name, os::O_RDWR | os::O_CREATE, nil)
    ar.add_file(hello_file.reset())
    ar.add_file(goodbye_file.reset())
    ar.a.file().close()
    t.chdir(dir)
    ar = open_archive(name, os::O_RDONLY, [goodbye_file.name_field])
    ar.scan(ar.extract_contents)
    ar.a.file().close()
    let (data, err) = os::read_file(goodbye_file.name_field)
    if err != nil {
        t.common.fatal(err)
    }
    let result = data as string
    let expect = goodbye_file.contents
    if result != expect {
        t.common.fatalf("expected %q got %q", expect, result)
    }
}

// Test that pack-created archives can be understood by the tools.
export function test_hello(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_internal_link(t, testenv::no_special_build_types)
    let dir = t.common.temp_dir()
    let hello = filepath::join(dir, "hello.go")
    let prog = "\n\t\tpackage main\n\t\tfunc main() {\n\t\t\tprintln(\"hello world\")\n\t\t}\n\t"
    let err = os::write_file(hello, prog as [byte], 0o666)
    if err != nil {
        t.common.fatal(err)
    }
    let run = function(args: [string]...) -> string {
        return do_run(t, dir, args...)
    }
    let importcfgfile = filepath::join(dir, "hello.importcfg")
    testenv::write_importcfg(t, importcfgfile, nil, hello)
    let go_bin = testenv::go_tool_path(t)
    run(go_bin, "tool", "compile", "-importcfg=" + importcfgfile, "-p=main", "hello.go")
    run(pack_path(t), "grc", "hello.a", "hello.o")
    run(go_bin, "tool", "link", "-importcfg=" + importcfgfile, "-o", "a.out", "hello.a")
    let out = run("./a.out")
    if out != "hello world\n" {
        t.common.fatalf("incorrect output: %q, want %q", out, "hello world\n")
    }
}

// Test that pack works with very long lines in PKGDEF.
export function test_large_defs(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in -short mode")
    }
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    let large = filepath::join(dir, "large.go")
    let (mutable f, mutable err) = os::create(large)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable b = bufio::new_writer(f)
    let printf = function(format: string, args: [any]...) {
        let (_, err) = fmt::fprintf(b, format, args...)
        if err != nil {
            t.common.fatalf("Writing to %s: %v", large, err)
        }
    }
    printf("package large\n\ntype T struct {\n")
    {
        let mutable i = 0
        while i < 1000 {
            printf("f%d int `tag:\"", i)
            {
                let mutable j = 0
                while j < 100 {
                    printf("t%d=%d,", j, j)
                    j += 1
                }
            }
            printf("\"`\n")
            i += 1
        }
    }
    printf("}\n")
    {
        err = b.flush()
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        err = f.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let main = filepath::join(dir, "main.go")
    let prog = "\n\t\tpackage main\n\t\timport \"large\"\n\t\tvar V large.T\n\t\tfunc main() {\n\t\t\tprintln(\"ok\")\n\t\t}\n\t"
    err = os::write_file(main, prog as [byte], 0o666)
    if err != nil {
        t.common.fatal(err)
    }
    let run = function(args: [string]...) -> string {
        return do_run(t, dir, args...)
    }
    let importcfgfile = filepath::join(dir, "hello.importcfg")
    testenv::write_importcfg(t, importcfgfile, nil)
    let go_bin = testenv::go_tool_path(t)
    run(go_bin, "tool", "compile", "-importcfg=" + importcfgfile, "-p=large", "large.go")
    run(pack_path(t), "grc", "large.a", "large.o")
    testenv::write_importcfg(t, importcfgfile, { "large": filepath::join(dir, "large.o") }, "runtime")
    run(go_bin, "tool", "compile", "-importcfg=" + importcfgfile, "-p=main", "main.go")
    run(go_bin, "tool", "link", "-importcfg=" + importcfgfile, "-L", ".", "-o", "a.out", "main.o")
    let out = run("./a.out")
    if out != "ok\n" {
        t.common.fatalf("incorrect output: %q, want %q", out, "ok\n")
    }
}

// Test that "\n!\n" inside export data doesn't result in a truncated
// package definition when creating a .a archive from a .o Go object.
export function test_issue21703(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    const A_SRC = "package a; const X = \"\\n!\\n\""
    let mutable err = os::write_file(filepath::join(dir, "a.go"), A_SRC as [byte], 0o666)
    if err != nil {
        t.common.fatal(err)
    }
    const B_SRC = "package b; import _ \"a\""
    err = os::write_file(filepath::join(dir, "b.go"), B_SRC as [byte], 0o666)
    if err != nil {
        t.common.fatal(err)
    }
    let run = function(args: [string]...) -> string {
        return do_run(t, dir, args...)
    }
    let go_bin = testenv::go_tool_path(t)
    run(go_bin, "tool", "compile", "-p=a", "a.go")
    run(pack_path(t), "c", "a.a", "a.o")
    run(go_bin, "tool", "compile", "-p=b", "-I", ".", "b.go")
}

// Test the "c" command can "see through" the archive generated by the compiler.
// This is peculiar. (See issue #43271)
export function test_create_with_compiler_obj(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    let src = filepath::join(dir, "p.go")
    let prog = "package p; var X = 42\n"
    let mutable err = os::write_file(src, prog as [byte], 0o666)
    if err != nil {
        t.common.fatal(err)
    }
    let run = function(args: [string]...) -> string {
        return do_run(t, dir, args...)
    }
    let go_bin = testenv::go_tool_path(t)
    run(go_bin, "tool", "compile", "-pack", "-p=p", "-o", "p.a", "p.go")
    run(pack_path(t), "c", "packed.a", "p.a")
    let mutable fi: os::FileInfo = nil
    (fi, err) = os::stat(filepath::join(dir, "p.a"))
    if err != nil {
        t.common.fatalf("stat p.a failed: %v", err)
    }
    let mutable fi2: os::FileInfo = nil
    (fi2, err) = os::stat(filepath::join(dir, "packed.a"))
    if err != nil {
        t.common.fatalf("stat packed.a failed: %v", err)
    }
    {
        let want = fi.size()
        let got = fi2.size()
        if want != got {
            t.common.errorf("packed file with different size: want %d, got %d", want, got)
        }
    }
    run(go_bin, "tool", "compile", "-p=p", "-linkobj", "p2.a", "-o", "p.x", "p.go")
    run(pack_path(t), "c", "packed2.a", "p2.a")
    (fi, err) = os::stat(filepath::join(dir, "p2.a"))
    if err != nil {
        t.common.fatalf("stat p2.a failed: %v", err)
    }
    (fi2, err) = os::stat(filepath::join(dir, "packed2.a"))
    if err != nil {
        t.common.fatalf("stat packed2.a failed: %v", err)
    }
    {
        let want = fi.size()
        let got = fi2.size()
        if want != got {
            t.common.errorf("packed file with different size: want %d, got %d", want, got)
        }
    }
    run(pack_path(t), "c", "packed3.a", "p.x")
    (fi, err) = os::stat(filepath::join(dir, "p.x"))
    if err != nil {
        t.common.fatalf("stat p.x failed: %v", err)
    }
    (fi2, err) = os::stat(filepath::join(dir, "packed3.a"))
    if err != nil {
        t.common.fatalf("stat packed3.a failed: %v", err)
    }
    {
        let want = fi.size()
        let got = fi2.size()
        if want != got {
            t.common.errorf("packed file with different size: want %d, got %d", want, got)
        }
    }
}

// Test the "r" command creates the output file if it does not exist.
export function test_r_with_nonexistent_file(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    let src = filepath::join(dir, "p.go")
    let prog = "package p; var X = 42\n"
    let err = os::write_file(src, prog as [byte], 0o666)
    if err != nil {
        t.common.fatal(err)
    }
    let run = function(args: [string]...) -> string {
        return do_run(t, dir, args...)
    }
    let go_bin = testenv::go_tool_path(t)
    run(go_bin, "tool", "compile", "-p=p", "-o", "p.o", "p.go")
    run(pack_path(t), "r", "p.a", "p.o")
}

export function test_output_path_sanitization(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    // Create pack.a containing a file named "longpathname".
    // Note that "go tool pack" requires that all files be at least 8 bytes long.
    const VALID_PATH_NAME = "longpathname"
    {
        let err = os::write_file(dir + "/" + VALID_PATH_NAME, ([byte])::with_length(8), 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    do_run(t, dir, pack_path(t), "grc", "pack.a", VALID_PATH_NAME)
    let (b, mutable err) = os::read_file(dir + "/pack.a")
    if err != nil {
        t.common.fatal(err)
    }
    let idx = bytes::index(b, VALID_PATH_NAME as [byte])
    if idx < 0 {
        t.common.fatalf("%v not found in pack.a", VALID_PATH_NAME)
    }
    b[idx..].copy_from("out/")
    os::write_file(dir + "/evil.a", b, 0o666)
    os::mkdir(dir + "/out", 0o777)
    let mutable cmd = testenv::command(t, pack_path(t), "x", "evil.a")
    cmd.dir = dir
    (_, err) = cmd.combined_output()
    if err == nil {
        t.common.errorf("pack x evil.a: unexpected success")
    }
    let mutable ents: [os::DirEntry] = nil
    (ents, err) = os::read_dir(dir + "/out")
    if err != nil {
        t.common.error(err)
    }
    for e in ents {
        t.common.errorf("unexpected file in /out: %q", e.name())
    }
}

// do_run runs a program in a directory and returns the output.
function do_run(mutable t: &testing::T, dir: string, args: [string]...) -> string {
    let mutable cmd = testenv::command(t, args[0], args[1..]...)
    cmd.dir = dir
    let (out, err) = cmd.combined_output()
    if err != nil {
        if t.common.name() == "TestHello" and runtime::GOOS == "android" and runtime::GOARCH == "arm64" {
            testenv::skip_flaky(t, 58806)
        }
        t.common.fatalf("%v: %v\n%s", args, err, out as string)
    }
    return out as string
}

let mutable hello_file = &FakeFile { name_field: "hello", contents: "hello world", mode_field: 0o644 }

let mutable goodbye_file = &FakeFile { name_field: "goodbye", contents: "Sayonara, Jim", mode_field: 0o644 }

// FakeFile implements FileLike and also fs.FileInfo.
export struct FakeFile {
    name_field: string,
    contents: string,
    mode_field: fs::FileMode,
    offset: integer,
}

// FakeFile.reset prepares a FakeFile for reuse.
export function (mutable f: &FakeFile).reset() -> &FakeFile {
    f.offset = 0
    return f
}

export function (f: &FakeFile).name() -> string {
    return f.name_field
}

export function (f: &FakeFile).stat() -> (fs::FileInfo, Error) {
    return (f, nil)
}

export function (mutable f: &FakeFile).read(p: [byte]) -> (integer, Error) {
    if f.offset >= f.contents.length() {
        return (0, io::eof)
    }
    let n = p.copy_from(f.contents[f.offset..])
    f.offset += n
    return (n, nil)
}

export function (f: &FakeFile).close() -> Error {
    return nil
}

export function (f: &FakeFile).size() -> int64 {
    return f.contents.length() as int64
}

export function (f: &FakeFile).mode() -> fs::FileMode {
    return f.mode_field
}

export function (f: &FakeFile).mod_time() -> time::Time {
    return time::Time {}
}

export function (f: &FakeFile).is_dir() -> boolean {
    return false
}

export function (f: &FakeFile).sys() -> any {
    return nil
}

export function (f: &FakeFile).string() -> string {
    return fs::format_file_info(f)
}

export function (f: &FakeFile).entry() -> &archive::Entry {
    return &archive::Entry {
        name: f.name_field,
        mtime: 0,
        uid: 0,
        gid: 0,
        mode: f.mode_field,
        data: archive::Data { size: f.contents.length() as int64 },
    }
}
