// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/archive/archive_test.go
module archive

import bytes
import debug.elf
import debug.macho
import debug.pe
import fmt
import internal.testenv
import internal.xcoff
import io
import os
import path.filepath
import runtime
import strings
import sync
import testing
import unicode.utf8

let mutable build_dir: string = ""

export function test_main(mutable m: &testing::M) {
    if not testenv::has_go_build() {
        return
    }
    let exit = m.run()
    if build_dir != "" {
        os::remove_all(build_dir)
    }
    os::exit(exit)
}

function copy_dir(dst: string, src: string) -> Error {
    let mutable err = os::mkdir_all(dst, 0o777)
    if err != nil {
        return err
    }
    let mutable entries: [os::DirEntry] = nil
    (entries, err) = os::read_dir(src)
    if err != nil {
        return err
    }
    for entry in entries {
        err = copy_file(filepath::join(dst, entry.name()), filepath::join(src, entry.name()))
        if err != nil {
            return err
        }
    }
    return nil
}

function copy_file(dst: string, src: string) -> Error {
    let mutable err: Error = nil
    let mutable s: &os::File = nil
    let mutable d: &os::File = nil
    (s, err) = os::open(src)
    if err != nil {
        return err
    }
    defer s.close()
    (d, err) = os::create(dst)
    if err != nil {
        return err
    }
    defer function() {
        let e = d.close()
        if err == nil {
            err = e
        }
    }()
    (_, err) = io::copy(d, s)
    if err != nil {
        return err
    }
    return nil
}

let mutable build_once = sync::Once {}

let mutable built_goobjs = GoobjPaths {}

let mutable build_err: Error = nil

struct GoobjPaths {
    go1obj: string,
    go2obj: string,
    goarchive: string,
    cgoarchive: string,
}

function build_goobj(mutable t: &testing::T) -> GoobjPaths {
    build_once.do(function() {
        build_err = function() -> Error {
            let mutable err: Error = nil
            (build_dir, err) = os::mkdir_temp("", "TestGoobj")
            if err != nil {
                return err
            }
            let go1obj = filepath::join(build_dir, "go1.o")
            let go2obj = filepath::join(build_dir, "go2.o")
            let goarchive = filepath::join(build_dir, "go.a")
            let mutable cgoarchive = ""
            let mutable gotool: string = ""
            (gotool, err) = testenv::go_tool()
            if err != nil {
                return err
            }
            let go1src = filepath::join("testdata", "go1.go")
            let go2src = filepath::join("testdata", "go2.go")
            let importcfgfile = filepath::join(build_dir, "importcfg")
            testenv::write_importcfg(t, importcfgfile, nil, go1src, go2src)
            let mutable out: [byte] = nil
            (out, err) = testenv::command(t, gotool, "tool", "compile", "-importcfg=" + importcfgfile, "-p=p", "-o", go1obj, go1src).combined_output()
            if err != nil {
                return fmt::errorf("go tool compile -o %s %s: %v\n%s", go1obj, go1src, err, out)
            }
            (out, err) = testenv::command(t, gotool, "tool", "compile", "-importcfg=" + importcfgfile, "-p=p", "-o", go2obj, go2src).combined_output()
            if err != nil {
                return fmt::errorf("go tool compile -o %s %s: %v\n%s", go2obj, go2src, err, out)
            }
            (out, err) = testenv::command(t, gotool, "tool", "pack", "c", goarchive, go1obj, go2obj).combined_output()
            if err != nil {
                return fmt::errorf("go tool pack c %s %s %s: %v\n%s", goarchive, go1obj, go2obj, err, out)
            }
            if testenv::has_cgo() {
                cgoarchive = filepath::join(build_dir, "mycgo.a")
                let gopath = filepath::join(build_dir, "gopath")
                err = copy_dir(filepath::join(gopath, "src", "mycgo"), filepath::join("testdata", "mycgo"))
                if err == nil {
                    err = os::write_file(filepath::join(gopath, "src", "mycgo", "go.mod"), "module mycgo\n" as [byte], 0o666)
                }
                if err != nil {
                    return err
                }
                let mutable cmd = testenv::command(t, gotool, "build", "-buildmode=archive", "-o", cgoarchive, "-gcflags=all=" + os::getenv("GO_GCFLAGS"), "mycgo")
                cmd.dir = filepath::join(gopath, "src", "mycgo")
                cmd.env = os::environ().appending("GOPATH=" + gopath)
                (out, err) = cmd.combined_output()
                if err != nil {
                    return fmt::errorf("go install mycgo: %v\n%s", err, out)
                }
            }
            built_goobjs = GoobjPaths { go1obj: go1obj, go2obj: go2obj, goarchive: goarchive, cgoarchive: cgoarchive }
            return nil
        }()
    })
    if build_err != nil {
        t.common.helper()
        t.common.fatal(build_err)
    }
    return built_goobjs
}

export function test_parse_goobj(mutable t: &testing::T) {
    let path = build_goobj(t).go1obj
    let (mutable f, mutable err) = os::open(path)
    if err != nil {
        t.common.fatal(err)
    }
    defer f.close()
    let mutable a: &Archive = nil
    (a, err) = parse(f, false)
    if err != nil {
        t.common.fatal(err)
    }
    if a.entries.length() != 2 {
        t.common.errorf("expect 2 entry, found %d", a.entries.length())
    }
    for e in a.entries {
        if e.type == ENTRY_PKG_DEF {
            continue
        }
        if e.type != ENTRY_GO_OBJ {
            t.common.errorf("wrong type of object: want EntryGoObj, got %v", e.type)
        }
        if not bytes::contains(e.obj.text_header, runtime::GOARCH as [byte]) {
            t.common.errorf("text header does not contain GOARCH %s: %q", runtime::GOARCH, e.obj.text_header)
        }
    }
}

export function test_parse_archive(mutable t: &testing::T) {
    let path = build_goobj(t).goarchive
    let (mutable f, mutable err) = os::open(path)
    if err != nil {
        t.common.fatal(err)
    }
    defer f.close()
    let mutable a: &Archive = nil
    (a, err) = parse(f, false)
    if err != nil {
        t.common.fatal(err)
    }
    if a.entries.length() != 3 {
        t.common.errorf("expect 3 entry, found %d", a.entries.length())
    }
    let mutable found1: boolean = false
    let mutable found2: boolean = false
    for e in a.entries {
        if e.type == ENTRY_PKG_DEF {
            continue
        }
        if e.type != ENTRY_GO_OBJ {
            t.common.errorf("wrong type of object: want EntryGoObj, got %v", e.type)
        }
        if not bytes::contains(e.obj.text_header, runtime::GOARCH as [byte]) {
            t.common.errorf("text header does not contain GOARCH %s: %q", runtime::GOARCH, e.obj.text_header)
        }
        if e.name == "go1.o" {
            found1 = true
        }
        if e.name == "go2.o" {
            found2 = true
        }
    }
    if not found1 {
        t.common.errorf("object \"go1.o\" not found")
    }
    if not found2 {
        t.common.errorf("object \"go2.o\" not found")
    }
}

export function test_parse_cgo_archive(mutable t: &testing::T) {
    testenv::must_have_cgo(t)
    let path = build_goobj(t).cgoarchive
    let (mutable f, mutable err) = os::open(path)
    if err != nil {
        t.common.fatal(err)
    }
    defer f.close()
    let mutable a: &Archive = nil
    (a, err) = parse(f, false)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable c1 = "c1"
    let mutable c2 = "c2"
    when runtime::GOOS is {
        "darwin" | "ios" => {
            c1 = "_" + c1
            c2 = "_" + c2
        }
        "windows" => {
            if runtime::GOARCH == "386" {
                c1 = "_" + c1
                c2 = "_" + c2
            }
        }
        "aix" => {
            c1 = "." + c1
            c2 = "." + c2
        }
    }
    let mutable foundgo: boolean = false
    let mutable found1: boolean = false
    let mutable found2: boolean = false
    for e in a.entries {
        when e.type is {
            ENTRY_PKG_DEF => {
                continue
            }
            ENTRY_GO_OBJ => {
                foundgo = true
                if not bytes::contains(e.obj.text_header, runtime::GOARCH as [byte]) {
                    t.common.errorf("text header does not contain GOARCH %s: %q", runtime::GOARCH, e.obj.text_header)
                }
                continue
            }
            ENTRY_NATIVE_OBJ => {
            }
            _ => {
                t.common.errorf("unknown object type")
            }
        }
        let obj = io::new_section_reader(f, e.data.offset, e.data.size)
        when runtime::GOOS is {
            "darwin" | "ios" => {
                let (mf, err) = macho::new_file(obj)
                if err != nil {
                    t.common.fatal(err)
                }
                if mf.symtab == nil {
                    continue
                }
                for s in mf.symtab.syms {
                    when s.name is {
                        c1 => {
                            found1 = true
                        }
                        c2 => {
                            found2 = true
                        }
                    }
                }
            }
            "windows" => {
                let (pf, err) = pe::new_file(obj)
                if err != nil {
                    t.common.fatal(err)
                }
                for s in pf.symbols {
                    when s.name is {
                        c1 => {
                            found1 = true
                        }
                        c2 => {
                            found2 = true
                        }
                    }
                }
            }
            "aix" => {
                let (xf, err) = xcoff::new_file(obj)
                if err != nil {
                    t.common.fatal(err)
                }
                for s in xf.symbols {
                    when s.name is {
                        c1 => {
                            found1 = true
                        }
                        c2 => {
                            found2 = true
                        }
                    }
                }
            }
            _ => {
                let (mutable ef, mutable err) = elf::new_file(obj)
                if err != nil {
                    t.common.fatal(err)
                }
                let mutable syms: [elf::Symbol] = nil
                (syms, err) = ef.symbols()
                if err != nil {
                    t.common.fatal(err)
                }
                for s in syms {
                    when s.name is {
                        c1 => {
                            found1 = true
                        }
                        c2 => {
                            found2 = true
                        }
                    }
                }
            }
        }
    }
    if not foundgo {
        t.common.errorf("go object not found")
    }
    if not found1 {
        t.common.errorf("symbol %q not found", c1)
    }
    if not found2 {
        t.common.errorf("symbol %q not found", c2)
    }
}

export function test_exactly16_bytes(mutable t: &testing::T) {
    let tests = [
        "", "a", "日本語", "1234567890123456", "12345678901234567890",
        "1234567890123本語4567890", "12345678901234日本語567890",
        "123456789012345日本語67890", "1234567890123456日本語7890",
        "1234567890123456日本語7日本語890", "12345678901234567890.syso",
        "1234567890日本語.syso"
    ]
    for str in tests {
        let got = exactly16_bytes(str)
        if got.length() != 16 {
            t.common.errorf("exactly16Bytes(%q) is %q, length %d", str, got, got.length())
        }
        for c in got {
            if c == utf8::RUNE_ERROR {
                t.common.errorf("exactly16Bytes(%q) is %q, has partial rune", str, got)
            }
        }
        if strings::has_suffix(str, ".syso") and not strings::has_suffix(strings::trim_right(got, " "), ".syso") {
            t.common.errorf("exactly16Bytes(%q) is %q, did not preserve .syso suffix", str, got)
        }
    }
}
