// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/dwarf_test.go
module ld

import debug.dwarf
import debug.pe
import fmt
import internal.platform
import internal.testenv
import io
import os
import path.filepath
import reflect
import runtime
import sort
import strconv
import strings
import testing
import cmd.internal.dwarf as intdwarf
import cmd.internal.objfile as objfilepkg
import cmd.link.internal.dwtest

function must_have_dwarf(t: testing::TB) {
    if not platform::executable_has_dwarf(runtime::GOOS, runtime::GOARCH) {
        t.helper()
        t.skipf("skipping on %s/%s: no DWARF symbol table in executables", runtime::GOOS, runtime::GOARCH)
    }
}

export const DEFAULT_OPT = "-gcflags="

export const NO_OPT = "-gcflags=-l -N"

export const OPT_INL4 = "-gcflags=-l=4"

export const OPT_ALL_INL4 = "-gcflags=all=-l=4"

export function test_runtime_types_present(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    must_have_dwarf(t)
    let dir = t.common.temp_dir()
    let mutable f = gobuild(t, dir, "package main; func main() { }", NO_OPT)
    defer f.file.close()
    let (dwarf, err) = f.file.dwarf()
    if err != nil {
        t.common.fatalf("error reading DWARF: %v", err)
    }
    let want = {
        "internal/abi.Type": true,
        "internal/abi.ArrayType": true,
        "internal/abi.ChanType": true,
        "internal/abi.FuncType": true,
        "internal/abi.MapType": true,
        "internal/abi.PtrType": true,
        "internal/abi.SliceType": true,
        "internal/abi.StructType": true,
        "internal/abi.InterfaceType": true,
        "internal/abi.ITab": true,
    }
    let found = find_types(t, dwarf, want)
    if found.length() != want.length() {
        t.common.errorf("found %v, want %v", found, want)
    }
}

function find_types(mutable t: &testing::T, mutable dw: &dwarf::Data, want: {string: boolean}) -> {string: boolean} {
    let mutable found: {string: boolean} = nil
    found = ({string: boolean})::new()
    let mutable rdr = dw.reader()
    {
        let (mutable entry, mutable err) = rdr.next()
        while entry != nil {
            if err != nil {
                t.common.fatalf("error reading DWARF: %v", err)
            }
            when entry.tag is {
                dwarf::TAG_TYPEDEF => {
                    {
                        let (name, ok) = try_as<string>(entry.val(dwarf::ATTR_NAME))
                        if ok and want[name] {
                            found[name] = true
                        }
                    }
                }
            }
            (entry, err) = rdr.next()
        }
    }
    return found
}

struct BuiltFile {
    export file: &objfilepkg::File,
    path: string,
}

export function (self_recv: BuiltFile).close() -> Error {
    return self_recv.file.close()
}

export function (self_recv: BuiltFile).dwarf() -> (&dwarf::Data, Error) {
    return self_recv.file.dwarf()
}

export function (self_recv: BuiltFile).entries() -> [&objfilepkg::Entry] {
    return self_recv.file.entries()
}

export function (self_recv: BuiltFile).goarch() -> string {
    return self_recv.file.goarch()
}

export function (self_recv: BuiltFile).load_address() -> (uint64, Error) {
    return self_recv.file.load_address()
}

export function (self_recv: BuiltFile).pc_line_table() -> (objfilepkg::Liner, Error) {
    return self_recv.file.pc_line_table()
}

export function (self_recv: BuiltFile).symbols() -> ([objfilepkg::Sym], Error) {
    return self_recv.file.symbols()
}

export function (self_recv: BuiltFile).text() -> (uint64, [byte], Error) {
    return self_recv.file.text()
}

function gobuild(mutable t: &testing::T, dir: string, testfile: string, gcflags: string) -> &BuiltFile {
    let src = filepath::join(dir, "test.go")
    let dst = filepath::join(dir, "out.exe")
    {
        let err = os::write_file(src, testfile as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", gcflags, "-o", dst, src)
    let (b, mutable err) = cmd.combined_output()
    if b.length() != 0 {
        t.common.logf("## build output:\n%s", b)
    }
    if err != nil {
        t.common.fatalf("build error: %v", err)
    }
    let mutable f: &objfilepkg::File = nil
    (f, err) = objfilepkg::open(dst)
    if err != nil {
        t.common.fatal(err)
    }
    return &BuiltFile { file: f, path: dst }
}

function gobuild_testdata(mutable t: &testing::T, pkg_dir: string, gcflags: string) -> &BuiltFile {
    let dst = filepath::join(t.common.temp_dir(), "out.exe")
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", gcflags, "-o", dst)
    cmd.dir = pkg_dir
    {
        let (b, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("build: %s\n", b)
            t.common.fatalf("build error: %v", err)
        }
    }
    let (f, err) = objfilepkg::open(dst)
    if err != nil {
        t.common.fatal(err)
    }
    return &BuiltFile { file: f, path: dst }
}

// Helper to build a snippet of source for examination with dwtest.Examiner.
function gobuild_and_examine(mutable t: &testing::T, source: string, gcflags: string) -> (&dwarf::Data, &dwtest::Examiner) {
    let dir = t.common.temp_dir()
    let mutable f = gobuild(t, dir, source, gcflags)
    defer f.file.close()
    let (mutable d, err) = f.file.dwarf()
    if err != nil {
        t.common.fatalf("error reading DWARF in program %q: %v", source, err)
    }
    let rdr = d.reader()
    let mutable ex = &dwtest::Examiner {}
    {
        let err = ex.populate(rdr)
        if err != nil {
            t.common.fatalf("error populating DWARF examiner for program %q: %v", source, err)
        }
    }
    return (d, ex)
}

function find_subprogram_die(mutable t: &testing::T, mutable ex: &dwtest::Examiner, sym: string) -> &dwarf::Entry {
    let dies = ex.named(sym)
    if dies.length() == 0 {
        t.common.fatalf("unable to locate DIE for %s", sym)
    }
    if dies.length() != 1 {
        t.common.fatalf("more than one %s DIE: %+v", sym, dies)
    }
    let die = dies[0]
    if die.tag != dwarf::TAG_SUBPROGRAM {
        t.common.fatalf("unexpected tag %v on %s DIE", die.tag, sym)
    }
    return die
}

export function test_embedded_struct_marker(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    must_have_dwarf(t)
    const PROG = "\npackage main\n\nimport \"fmt\"\n\ntype Foo struct { v int }\ntype Bar struct {\n\tFoo\n\tname string\n}\ntype Baz struct {\n\t*Foo\n\tname string\n}\n\nfunc main() {\n\tbar := Bar{ Foo: Foo{v: 123}, name: \"onetwothree\"}\n\tbaz := Baz{ Foo: &bar.Foo, name: \"123\" }\n\tfmt.Println(bar, baz)\n}"
    let want = {
        "main.Foo": { "v": false },
        "main.Bar": { "Foo": true, "name": false },
        "main.Baz": { "Foo": true, "name": false },
    }
    let dir = t.common.temp_dir()
    let mutable f = gobuild(t, dir, PROG, NO_OPT)
    defer f.file.close()
    let (mutable d, err) = f.file.dwarf()
    if err != nil {
        t.common.fatalf("error reading DWARF: %v", err)
    }
    let mutable rdr = d.reader()
    {
        let (mutable entry, mutable err) = rdr.next()
        while entry != nil {
            if err != nil {
                t.common.fatalf("error reading DWARF: %v", err)
            }
            when entry.tag is {
                dwarf::TAG_STRUCT_TYPE => {
                    let (name, ok) = try_as<string>(entry.val(dwarf::ATTR_NAME))
                    if not ok {
                        (entry, err) = rdr.next()
                        continue
                    }
                    let want_members = want[name]
                    if want_members == nil {
                        (entry, err) = rdr.next()
                        continue
                    }
                    let (got_members, err) = find_members(rdr)
                    if err != nil {
                        t.common.fatalf("error reading DWARF: %v", err)
                    }
                    if not reflect::deep_equal(got_members, want_members) {
                        t.common.errorf("type %v: got map[member]embedded = %+v, want %+v", name, want_members, got_members)
                    }
                    want.remove(name)
                }
            }
            (entry, err) = rdr.next()
        }
    }
    if want.length() != 0 {
        t.common.errorf("failed to check all expected types: missing types = %+v", want)
    }
}

function find_members(mutable rdr: &dwarf::Reader) -> ({string: boolean}, Error) {
    let mutable member_embedded = ({string: boolean})::new()
    // TODO(hyangah): define in debug/dwarf package
    const GO_EMBEDDED_STRUCT = intdwarf::DW_AT_GO_EMBEDDED_FIELD as dwarf::Attr
    {
        let (mutable entry, mutable err) = rdr.next()
        while entry != nil {
            if err != nil {
                return (nil, err)
            }
            when entry.tag is {
                dwarf::TAG_MEMBER => {
                    let name = assert_as<string>(entry.val(dwarf::ATTR_NAME))
                    let embedded = assert_as<boolean>(entry.val(GO_EMBEDDED_STRUCT))
                    member_embedded[name] = embedded
                }
                0 => {
                    return (member_embedded, nil)
                }
            }
            (entry, err) = rdr.next()
        }
    }
    return (member_embedded, nil)
}

export function test_sizes(mutable t: &testing::T) {
    must_have_dwarf(t)
    testenv::must_internal_link(t, testenv::no_special_build_types)
    t.parallel()
    // DWARF sizes should never be -1.
    // See issue #21097
    const PROG = "\npackage main\nvar x func()\nvar y [4]func()\nfunc main() {\n\tx = nil\n\ty[0] = nil\n}\n"
    let dir = t.common.temp_dir()
    let mutable f = gobuild(t, dir, PROG, NO_OPT)
    defer f.file.close()
    let (mutable d, err) = f.file.dwarf()
    if err != nil {
        t.common.fatalf("error reading DWARF: %v", err)
    }
    let mutable rdr = d.reader()
    {
        let (mutable entry, mutable err) = rdr.next()
        while entry != nil {
            if err != nil {
                t.common.fatalf("error reading DWARF: %v", err)
            }
            when entry.tag is {
                dwarf::TAG_ARRAY_TYPE | dwarf::TAG_POINTER_TYPE | dwarf::TAG_STRUCT_TYPE | dwarf::TAG_BASE_TYPE | dwarf::TAG_SUBROUTINE_TYPE | dwarf::TAG_TYPEDEF => {
                }
                _ => {
                    (entry, err) = rdr.next()
                    continue
                }
            }
            let (typ, err) = d.type(entry.offset)
            if err != nil {
                t.common.fatalf("can't read type: %v", err)
            }
            if typ.size() < 0 {
                t.common.errorf("subzero size %s %s %T", typ, entry.tag, typ)
            }
            (entry, err) = rdr.next()
        }
    }
}

export function test_field_overlap(mutable t: &testing::T) {
    must_have_dwarf(t)
    t.parallel()
    // This test grew out of issue 21094, where specific sudog<T> DWARF types
    // had elem fields set to values instead of pointers.
    const PROG = "\npackage main\n\nvar c chan string\n\nfunc main() {\n\tc <- \"foo\"\n}\n"
    let dir = t.common.temp_dir()
    let mutable f = gobuild(t, dir, PROG, NO_OPT)
    defer f.file.close()
    let (mutable d, err) = f.file.dwarf()
    if err != nil {
        t.common.fatalf("error reading DWARF: %v", err)
    }
    let mutable rdr = d.reader()
    {
        let (mutable entry, mutable err) = rdr.next()
        while entry != nil {
            if err != nil {
                t.common.fatalf("error reading DWARF: %v", err)
            }
            if entry.tag != dwarf::TAG_STRUCT_TYPE {
                (entry, err) = rdr.next()
                continue
            }
            let (typ, err) = d.type(entry.offset)
            if err != nil {
                t.common.fatalf("can't read type: %v", err)
            }
            let mutable s = assert_as<&dwarf::StructType>(typ)
            {
                let mutable i = 0
                while i < s.field.length() {
                    let end = s.field[i].byte_offset + s.field[i].type.size()
                    let mutable limit: int64 = 0
                    if i == s.field.length() - 1 {
                        limit = s.common_type.size()
                    } else {
                        limit = s.field[i + 1].byte_offset
                    }
                    if end > limit {
                        let name = assert_as<string>(entry.val(dwarf::ATTR_NAME))
                        t.common.fatalf("field %s.%s overlaps next field", name, s.field[i].name)
                    }
                    i += 1
                }
            }
            (entry, err) = rdr.next()
        }
    }
}

export function test_subprogram_decl_file_line(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    must_have_dwarf(t)
    const PROG = "package main\n%s\nfunc main() {}\n"
    let tests: [struct { name: string, prog: string, file: string, line: int64 }] = [struct { name: string, prog: string, file: string, line: int64 } {
        name: "normal",
        prog: fmt::sprintf(PROG, ""),
        file: "test.go",
        line: 3,
    }, struct { name: string, prog: string, file: string, line: int64 } {
        name: "line-directive",
        prog: fmt::sprintf(PROG, "//line /foobar.go:200"),
        file: "foobar.go",
        line: 200,
    }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            let (d, mutable ex) = gobuild_and_examine(t, tc.prog, NO_OPT)
            let mutable maindie = find_subprogram_die(t, ex, "main.main")
            let main_idx = ex.idx_from_offset(maindie.offset)
            let (file_idx, file_idx_ok) = try_as<int64>(maindie.val(dwarf::ATTR_DECL_FILE))
            if not file_idx_ok {
                t.common.errorf("missing or invalid DW_AT_decl_file for main")
            }
            let (file, err) = ex.file_ref(d, main_idx, file_idx)
            if err != nil {
                t.common.fatalf("FileRef: %v", err)
            }
            let base = filepath::base(file)
            if base != tc.file {
                t.common.errorf("DW_AT_decl_file for main is %v, want %v", base, tc.file)
            }
            let (line, line_ok) = try_as<int64>(maindie.val(dwarf::ATTR_DECL_LINE))
            if not line_ok {
                t.common.errorf("missing or invalid DW_AT_decl_line for main")
            }
            if line != tc.line {
                t.common.errorf("DW_AT_decl_line for main is %v, want %d", line, tc.line)
            }
        })
    }
}

export function test_var_decl_line(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    must_have_dwarf(t)
    const PROG = "package main\n%s\nfunc main() {\n\n\tvar i int\n\ti = i\n}\n"
    let tests: [struct { name: string, prog: string, line: int64 }] = [struct { name: string, prog: string, line: int64 } { name: "normal", prog: fmt::sprintf(PROG, ""), line: 5 }, struct { name: string, prog: string, line: int64 } { name: "line-directive", prog: fmt::sprintf(PROG, "//line /foobar.go:200"), line: 202 }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            let (_, mutable ex) = gobuild_and_examine(t, tc.prog, NO_OPT)
            let maindie = find_subprogram_die(t, ex, "main.main")
            let main_idx = ex.idx_from_offset(maindie.offset)
            let child_dies = ex.children(main_idx)
            let mutable i_entry: &dwarf::Entry = nil
            for child in child_dies {
                if child.tag == dwarf::TAG_VARIABLE and assert_as<string>(child.val(dwarf::ATTR_NAME)) == "i" {
                    i_entry = child
                    break
                }
            }
            if i_entry == nil {
                t.common.fatalf("didn't find DW_TAG_variable for i in main.main")
            }
            let (line, line_ok) = try_as<int64>(i_entry.val(dwarf::ATTR_DECL_LINE))
            if not line_ok {
                t.common.errorf("missing or invalid DW_AT_decl_line for i")
            }
            if line != tc.line {
                t.common.errorf("DW_AT_decl_line for i is %v, want %d", line, tc.line)
            }
        })
    }
}

// test_inlined_routine_call_file_line tests the call file and line records for an
// inlined subroutine.
export function test_inlined_routine_call_file_line(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    must_have_dwarf(t)
    t.parallel()
    const PROG = "\npackage main\n\nvar G int\n\n//go:noinline\nfunc notinlined() int {\n\treturn 42\n}\n\nfunc inlined() int {\n\treturn notinlined()\n}\n\n%s\nfunc main() {\n\tx := inlined()\n\tG = x\n}\n"
    let tests: [struct { name: string, prog: string, file: string, line: int64 }] = [struct { name: string, prog: string, file: string, line: int64 } {
        name: "normal",
        prog: fmt::sprintf(PROG, ""),
        file: "test.go",
        line: 17,
    }, struct { name: string, prog: string, file: string, line: int64 } {
        name: "line-directive",
        prog: fmt::sprintf(PROG, "//line /foobar.go:200"),
        file: "foobar.go",
        line: 201,
    }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            let (d, mutable ex) = gobuild_and_examine(t, tc.prog, OPT_INL4)
            let maindie = find_subprogram_die(t, ex, "main.main")
            let main_idx = ex.idx_from_offset(maindie.offset)
            let child_dies = ex.children(main_idx)
            let mutable found = false
            for child in child_dies {
                if child.tag != dwarf::TAG_INLINED_SUBROUTINE {
                    continue
                }
                if found {
                    t.common.fatalf("Found multiple inlined subroutines, expect only one")
                }
                found = true
                let (ooff, origin_ok) = try_as<dwarf::Offset>(child.val(dwarf::ATTR_ABSTRACT_ORIGIN))
                if not origin_ok {
                    t.common.fatalf("no abstract origin attr for inlined subroutine at offset %v", child.offset)
                }
                let mutable origin_die = ex.entry_from_offset(ooff)
                if origin_die == nil {
                    t.common.fatalf("can't locate origin DIE at off %v", ooff)
                }
                let (name, ok) = try_as<string>(origin_die.val(dwarf::ATTR_NAME))
                if not ok {
                    t.common.fatalf("no name attr for inlined subroutine at offset %v", child.offset)
                }
                if name != "main.inlined" {
                    t.common.fatalf("expected inlined routine %s got %s", "main.cand", name)
                }
                let (cf, cf_ok) = try_as<int64>(child.val(dwarf::ATTR_CALL_FILE))
                if not cf_ok {
                    t.common.fatalf("no call_file attr for inlined subroutine at offset %v", child.offset)
                }
                let (file, err) = ex.file_ref(d, main_idx, cf)
                if err != nil {
                    t.common.errorf("FileRef: %v", err)
                    continue
                }
                let base = filepath::base(file)
                if base != tc.file {
                    t.common.errorf("bad call_file attribute, found '%s', want '%s'", file, tc.file)
                }
                let (cl, cl_ok) = try_as<int64>(child.val(dwarf::ATTR_CALL_LINE))
                if not cl_ok {
                    t.common.fatalf("no call_line attr for inlined subroutine at offset %v", child.offset)
                }
                if cl != tc.line {
                    t.common.errorf("bad call_line attribute, found %d, want %d", cl, tc.line)
                }
            }
            if not found {
                t.common.fatalf("not enough inlined subroutines found in main.main")
            }
        })
    }
}

// test_inlined_routine_args_vars tests the argument and variable records for an inlined subroutine.
export function test_inlined_routine_args_vars(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    must_have_dwarf(t)
    t.parallel()
    const PROG = "\npackage main\n\nvar G int\n\nfunc noinline(x int) int {\n\tdefer func() { G += x }()\n\treturn x\n}\n\nfunc cand(x, y int) int {\n\treturn noinline(x+y) ^ (y - x)\n}\n\nfunc main() {\n\tx := cand(G*G,G|7%G)\n\tG = x\n}\n"
    let (_, mutable ex) = gobuild_and_examine(t, PROG, OPT_INL4)
    let maindie = find_subprogram_die(t, ex, "main.main")
    let main_idx = ex.idx_from_offset(maindie.offset)
    let child_dies = ex.children(main_idx)
    let mutable found = false
    for child in child_dies {
        if child.tag != dwarf::TAG_INLINED_SUBROUTINE {
            continue
        }
        if found {
            t.common.fatalf("Found multiple inlined subroutines, expect only one")
        }
        found = true
        let (ooff, origin_ok) = try_as<dwarf::Offset>(child.val(dwarf::ATTR_ABSTRACT_ORIGIN))
        if not origin_ok {
            t.common.fatalf("no abstract origin attr for inlined subroutine at offset %v", child.offset)
        }
        let mutable origin_die = ex.entry_from_offset(ooff)
        if origin_die == nil {
            t.common.fatalf("can't locate origin DIE at off %v", ooff)
        }
        let (name, ok) = try_as<string>(origin_die.val(dwarf::ATTR_NAME))
        if not ok {
            t.common.fatalf("no name attr for inlined subroutine at offset %v", child.offset)
        }
        if name != "main.cand" {
            t.common.fatalf("expected inlined routine %s got %s", "main.cand", name)
        }
        let abs_fcn_idx = ex.idx_from_offset(ooff)
        let abs_fcn_child_dies = ex.children(abs_fcn_idx)
        if abs_fcn_child_dies.length() != 2 {
            t.common.fatalf("expected abstract function: expected 2 children, got %d children", abs_fcn_child_dies.length())
        }
        let mutable formal_count = 0
        for abs_child in abs_fcn_child_dies {
            if abs_child.tag == dwarf::TAG_FORMAL_PARAMETER {
                formal_count += 1
                continue
            }
            t.common.fatalf("abstract function child DIE: expected formal, got %v", abs_child.tag)
        }
        if formal_count != 2 {
            t.common.fatalf("abstract function DIE: expected 2 formals, got %d", formal_count)
        }
        let mutable omap = ({dwarf::Offset: boolean})::new()
        let inl_idx = ex.idx_from_offset(child.offset)
        let inl_child_dies = ex.children(inl_idx)
        for k in inl_child_dies {
            let (ooff, origin_ok) = try_as<dwarf::Offset>(k.val(dwarf::ATTR_ABSTRACT_ORIGIN))
            if not origin_ok {
                t.common.fatalf("no abstract origin attr for child of inlined subroutine at offset %v", k.offset)
            }
            {
                let (_, found) = omap[ooff]
                if found {
                    t.common.fatalf("duplicate abstract origin at child of inlined subroutine at offset %v", k.offset)
                }
            }
            omap[ooff] = true
        }
    }
    if not found {
        t.common.fatalf("not enough inlined subroutines found in main.main")
    }
}

function abstract_origin_sanity(mutable t: &testing::T, pkg_dir: string, flags: string) {
    t.parallel()
    let mutable f = gobuild_testdata(t, filepath::join(pkg_dir, "main"), flags)
    defer f.file.close()
    let (mutable d, err) = f.file.dwarf()
    if err != nil {
        t.common.fatalf("error reading DWARF: %v", err)
    }
    let rdr = d.reader()
    let mutable ex = dwtest::Examiner {}
    {
        let err = ex.populate(rdr)
        if err != nil {
            t.common.fatalf("error reading DWARF: %v", err)
        }
    }
    let mutable abscount = 0
    for (i, die) in ex.di_es() {
        let (ooff, origin_ok) = try_as<dwarf::Offset>(die.val(dwarf::ATTR_ABSTRACT_ORIGIN))
        if not origin_ok {
            continue
        }
        abscount += 1
        let origin_die = ex.entry_from_offset(ooff)
        if origin_die == nil {
            ex.dump_entry(i, false, 0)
            t.common.fatalf("unresolved abstract origin ref in DIE at offset 0x%x\n", die.offset)
        }
        let pidx = ex.idx_from_offset(die.offset)
        if pidx < 0 {
            t.common.fatalf("can't locate DIE id")
        }
        let kids = ex.children(pidx)
        for kid in kids {
            if kid.tag != dwarf::TAG_VARIABLE and kid.tag != dwarf::TAG_FORMAL_PARAMETER {
                continue
            }
            let (kooff, origin_ok) = try_as<dwarf::Offset>(kid.val(dwarf::ATTR_ABSTRACT_ORIGIN))
            if not origin_ok {
                continue
            }
            let child_origin_die = ex.entry_from_offset(kooff)
            if child_origin_die == nil {
                ex.dump_entry(i, false, 0)
                t.common.fatalf("unresolved abstract origin ref in DIE at offset %x", kid.offset)
            }
            let coidx = ex.idx_from_offset(child_origin_die.offset)
            let child_origin_parent = ex.parent(coidx)
            if child_origin_parent != origin_die {
                ex.dump_entry(i, false, 0)
                t.common.fatalf("unexpected parent of abstract origin DIE at offset %v", child_origin_die.offset)
            }
        }
    }
    if abscount == 0 {
        t.common.fatalf("no abstract origin refs found, something is wrong")
    }
}

export function test_abstract_origin_sanity(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if testing::short() {
        t.common.skip("skipping test in short mode.")
    }
    must_have_dwarf(t)
    abstract_origin_sanity(t, "testdata/httptest", OPT_ALL_INL4)
}

export function test_abstract_origin_sanity_issue25459(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    must_have_dwarf(t)
    if runtime::GOARCH != "amd64" and runtime::GOARCH != "386" {
        t.common.skip("skipping on not-amd64 not-386; location lists not supported")
    }
    abstract_origin_sanity(t, "testdata/issue25459", DEFAULT_OPT)
}

export function test_abstract_origin_sanity_issue26237(t: &testing::T) {
    testenv::must_have_go_build(t)
    must_have_dwarf(t)
    abstract_origin_sanity(t, "testdata/issue26237", DEFAULT_OPT)
}

export function test_runtime_type_attr_internal(t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_internal_link(t, testenv::no_special_build_types)
    must_have_dwarf(t)
    test_runtime_type_attr(t, "-ldflags=-linkmode=internal")
}

// External linking requires a host linker (https://golang.org/src/cmd/cgo/doc.go l.732)
export function test_runtime_type_attr_external(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    must_have_dwarf(t)
    if runtime::GOOS == "aix" {
        t.common.skip("-linkmode=external not supported on aix")
    }
    test_runtime_type_attr(t, "-ldflags=-linkmode=external")
}

function test_runtime_type_attr(mutable t: &testing::T, flags: string) {
    t.parallel()
    const PROG = "\npackage main\n\nimport \"unsafe\"\n\ntype X struct{ _ int }\n\nfunc main() {\n\tvar x interface{} = &X{}\n\tp := *(*uintptr)(unsafe.Pointer(&x))\n\tprint(p)\n\tf(nil)\n}\n//go:noinline\nfunc f(x *X) { // Make sure that there is dwarf recorded for *X.\n}\n"
    let dir = t.common.temp_dir()
    let mutable f = gobuild(t, dir, PROG, flags)
    defer f.file.close()
    let (out, mutable err) = testenv::command(t, f.path).combined_output()
    if err != nil {
        t.common.fatalf("could not run test program: %v", err)
    }
    let mutable addr: uint64 = 0
    (addr, err) = strconv::parse_uint(out as string, 10, 64)
    if err != nil {
        t.common.fatalf("could not parse type address from program output %q: %v", out, err)
    }
    let mutable symbols: [objfilepkg::Sym] = nil
    (symbols, err) = f.file.symbols()
    if err != nil {
        t.common.fatalf("error reading symbols: %v", err)
    }
    let mutable types: &objfilepkg::Sym = nil
    for sym in symbols {
        if sym.name == "runtime.types" {
            types = &sym
            break
        }
    }
    if types == nil {
        t.common.fatal("couldn't find runtime.types in symbols")
    }
    let mutable d: &dwarf::Data = nil
    (d, err) = f.file.dwarf()
    if err != nil {
        t.common.fatalf("error reading DWARF: %v", err)
    }
    let rdr = d.reader()
    let mutable ex = dwtest::Examiner {}
    {
        let err = ex.populate(rdr)
        if err != nil {
            t.common.fatalf("error reading DWARF: %v", err)
        }
    }
    let mutable dies = ex.named("*main.X")
    if dies.length() != 1 {
        t.common.fatalf("wanted 1 DIE named *main.X, found %v", dies.length())
    }
    let rt_attr = dies[0].val(intdwarf::DW_AT_GO_RUNTIME_TYPE)
    if rt_attr == nil {
        t.common.fatalf("*main.X DIE had no runtime type attr. DIE: %v", dies[0])
    }
    if platform::default_pie(runtime::GOOS, runtime::GOARCH, false) {
        return
    }
    if assert_as<uint64>(rt_attr) + types.addr != addr {
        t.common.errorf("DWARF type offset was %#x+%#x, but test program said %#x", assert_as<uint64>(rt_attr), types.addr, addr)
    }
}

export function test_issue27614(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    must_have_dwarf(t)
    t.parallel()
    let dir = t.common.temp_dir()
    const PROG = "package main\n\nimport \"fmt\"\n\ntype astruct struct {\n\tX int\n}\n\ntype bstruct struct {\n\tX float32\n}\n\nvar globalptr *astruct\nvar globalvar astruct\nvar bvar0, bvar1, bvar2 bstruct\n\nfunc main() {\n\tfmt.Println(globalptr, globalvar, bvar0, bvar1, bvar2)\n}\n"
    let mutable f = gobuild(t, dir, PROG, NO_OPT)
    defer f.file.close()
    let (mutable data, err) = f.file.dwarf()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable rdr = data.reader()
    let mutable astruct_type_die: &dwarf::Entry = nil
    let mutable bstruct_type_die: &dwarf::Entry = nil
    let mutable ptrastruct_type_die: &dwarf::Entry = nil
    let mutable globalptr_die: &dwarf::Entry = nil
    let mutable globalvar_die: &dwarf::Entry = nil
    let mutable bvar_die: [&dwarf::Entry; 3] = ([&dwarf::Entry; 3])::zero()
    loop {
        let (mutable e, err) = rdr.next()
        if err != nil {
            t.common.fatal(err)
        }
        if e == nil {
            break
        }
        let (name, _) = try_as<string>(e.val(dwarf::ATTR_NAME))
        when e.tag is {
            dwarf::TAG_TYPEDEF => {
                when name is {
                    "main.astruct" => {
                        astruct_type_die = e
                    }
                    "main.bstruct" => {
                        bstruct_type_die = e
                    }
                }
            }
            dwarf::TAG_POINTER_TYPE => {
                if name == "*main.astruct" {
                    ptrastruct_type_die = e
                }
            }
            dwarf::TAG_VARIABLE => {
                when name is {
                    "main.globalptr" => {
                        globalptr_die = e
                    }
                    "main.globalvar" => {
                        globalvar_die = e
                    }
                    _ => {
                        const BVARPREFIX = "main.bvar"
                        if strings::has_prefix(name, BVARPREFIX) {
                            let (i, _) = strconv::atoi(name[BVARPREFIX.length()..])
                            bvar_die[i] = e
                        }
                    }
                }
            }
        }
    }
    let typedieof = function(mutable e: &dwarf::Entry) -> dwarf::Offset {
        return assert_as<dwarf::Offset>(e.val(dwarf::ATTR_TYPE))
    }
    {
        let off = typedieof(ptrastruct_type_die)
        if off != astruct_type_die.offset {
            t.common.errorf("type attribute of *main.astruct references %#x, not main.astruct DIE at %#x\n", off, astruct_type_die.offset)
        }
    }
    {
        let off = typedieof(globalptr_die)
        if off != ptrastruct_type_die.offset {
            t.common.errorf("type attribute of main.globalptr references %#x, not *main.astruct DIE at %#x\n", off, ptrastruct_type_die.offset)
        }
    }
    {
        let off = typedieof(globalvar_die)
        if off != astruct_type_die.offset {
            t.common.errorf("type attribute of main.globalvar1 references %#x, not main.astruct DIE at %#x\n", off, astruct_type_die.offset)
        }
    }
    for i in 0..<bvar_die.length() {
        {
            let off = typedieof(bvar_die[i])
            if off != bstruct_type_die.offset {
                t.common.errorf("type attribute of main.bvar%d references %#x, not main.bstruct DIE at %#x\n", i, off, bstruct_type_die.offset)
            }
        }
    }
}

export function test_static_tmp(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    must_have_dwarf(t)
    t.parallel()
    let dir = t.common.temp_dir()
    const PROG = "package main\n\nvar stmp_0 string\nvar a []int\n\nfunc init() {\n\ta = []int{ 7 }\n}\n\nfunc main() {\n\tprintln(a[0])\n}\n"
    let mutable f = gobuild(t, dir, PROG, NO_OPT)
    defer f.file.close()
    let (mutable d, mutable err) = f.file.dwarf()
    if err != nil {
        t.common.fatalf("error reading DWARF: %v", err)
    }
    let mutable rdr = d.reader()
    loop {
        let (mutable e, err) = rdr.next()
        if err != nil {
            t.common.fatal(err)
        }
        if e == nil {
            break
        }
        if e.tag != dwarf::TAG_VARIABLE {
            continue
        }
        let (name, ok) = try_as<string>(e.val(dwarf::ATTR_NAME))
        if not ok {
            continue
        }
        if strings::contains(name, "stmp") {
            t.common.errorf("statictmp variable found in debug_info: %s at %x", name, e.offset)
        }
    }
    if not testenv::can_internal_link(false) {
        return
    }
    let mutable syms: [objfilepkg::Sym] = nil
    (syms, err) = f.file.symbols()
    if err != nil {
        t.common.fatalf("error reading symbols: %v", err)
    }
    for sym in syms {
        if strings::contains(sym.name, "stmp") {
            t.common.errorf("statictmp variable found in symbol table: %s", sym.name)
        }
    }
}

export function test_package_name_attr(mutable t: &testing::T) {
    const DWARF_ATTR_GO_PACKAGE_NAME = 0x2905 as dwarf::Attr
    const DWARF_GO_LANGUAGE = 22
    testenv::must_have_go_build(t)
    must_have_dwarf(t)
    t.parallel()
    let dir = t.common.temp_dir()
    const PROG = "package main\nfunc main() {\nprintln(\"hello world\")\n}\n"
    let mutable f = gobuild(t, dir, PROG, NO_OPT)
    defer f.file.close()
    let (mutable d, err) = f.file.dwarf()
    if err != nil {
        t.common.fatalf("error reading DWARF: %v", err)
    }
    let mutable rdr = d.reader()
    let mutable runtime_unit_seen = false
    loop {
        let (mutable e, err) = rdr.next()
        if err != nil {
            t.common.fatal(err)
        }
        if e == nil {
            break
        }
        if e.tag != dwarf::TAG_COMPILE_UNIT {
            continue
        }
        {
            let (lang, _) = try_as<int64>(e.val(dwarf::ATTR_LANGUAGE))
            if lang != DWARF_GO_LANGUAGE {
                continue
            }
        }
        let (pn, ok) = try_as<string>(e.val(DWARF_ATTR_GO_PACKAGE_NAME))
        if not ok {
            let (name, _) = try_as<string>(e.val(dwarf::ATTR_NAME))
            t.common.errorf("found compile unit without package name: %s", name)
        }
        if pn == "" {
            let (name, _) = try_as<string>(e.val(dwarf::ATTR_NAME))
            t.common.errorf("found compile unit with empty package name: %s", name)
        } else {
            if pn == "runtime" {
                runtime_unit_seen = true
            }
        }
    }
    if not runtime_unit_seen {
        t.common.errorf("no package name for runtime unit")
    }
}

export function test_macho_issue32233(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    if runtime::GOOS != "darwin" {
        t.common.skip("skipping; test only interesting on darwin")
    }
    let mutable f = gobuild_testdata(t, "testdata/issue32233/main", DEFAULT_OPT)
    f.file.close()
}

export function test_windows_issue36495(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if runtime::GOOS != "windows" {
        t.common.skip("skipping: test only on windows")
    }
    let dir = t.common.temp_dir()
    let prog = "\npackage main\n\nimport \"fmt\"\n\nfunc main() {\n  fmt.Println(\"Hello World\")\n}"
    let mutable f = gobuild(t, dir, prog, NO_OPT)
    defer f.file.close()
    let (mutable exe, mutable err) = pe::open(f.path)
    if err != nil {
        t.common.fatalf("error opening pe file: %v", err)
    }
    defer exe.close()
    let mutable dw: &dwarf::Data = nil
    (dw, err) = exe.dwarf()
    if err != nil {
        t.common.fatalf("error parsing DWARF: %v", err)
    }
    let mutable rdr = dw.reader()
    loop {
        let (e, mutable err) = rdr.next()
        if err != nil {
            t.common.fatalf("error reading DWARF: %v", err)
        }
        if e == nil {
            break
        }
        if e.tag != dwarf::TAG_COMPILE_UNIT {
            continue
        }
        let mutable lnrdr: &dwarf::LineReader = nil
        (lnrdr, err) = dw.line_reader(e)
        if err != nil {
            t.common.fatalf("error creating DWARF line reader: %v", err)
        }
        if lnrdr != nil {
            let mutable lne = dwarf::LineEntry {}
            loop {
                let err = lnrdr.next(&lne)
                if err == io::eof {
                    break
                }
                if err != nil {
                    t.common.fatalf("error reading next DWARF line: %v", err)
                }
                if strings::contains(lne.file.name, "\\") {
                    t.common.errorf("filename should not contain backslash: %v", lne.file.name)
                }
            }
        }
        rdr.skip_children()
    }
}

export function test_issue38192(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    must_have_dwarf(t)
    t.parallel()
    let mutable f = gobuild_testdata(t, "testdata/issue38192", DEFAULT_OPT)
    defer f.file.close()
    let mutable rows = []
    let (mutable dw, err) = f.file.dwarf()
    if err != nil {
        t.common.fatalf("error parsing DWARF: %v", err)
    }
    let mutable rdr = dw.reader()
    loop {
        let (mutable e, mutable err) = rdr.next()
        if err != nil {
            t.common.fatalf("error reading DWARF: %v", err)
        }
        if e == nil {
            break
        }
        if e.tag != dwarf::TAG_COMPILE_UNIT {
            continue
        }
        let name = assert_as<string>(e.val(dwarf::ATTR_NAME))
        if name != "main" {
            continue
        }
        let mutable lnrdr: &dwarf::LineReader = nil
        (lnrdr, err) = dw.line_reader(e)
        if err != nil {
            t.common.fatalf("error creating DWARF line reader: %v", err)
        }
        if lnrdr != nil {
            let mutable lne = dwarf::LineEntry {}
            loop {
                let err = lnrdr.next(&lne)
                if err == io::eof {
                    break
                }
                if err != nil {
                    t.common.fatalf("error reading next DWARF line: %v", err)
                }
                if not strings::has_suffix(lne.file.name, "ld/testdata/issue38192/oneline.s") {
                    continue
                }
                rows = rows.appending(lne)
            }
        }
        rdr.skip_children()
    }
    f.file.close()
    let mutable pcs = ({uint64: boolean})::new()
    let mutable line8seen = false
    for r in rows {
        pcs[r.address] = true
        if r.line == 8 {
            line8seen = true
        }
    }
    let mutable failed = false
    if pcs.length() < 2 {
        failed = true
        t.common.errorf("not enough line table rows for main.singleInstruction (got %d, wanted > 1", pcs.length())
    }
    if not line8seen {
        failed = true
        t.common.errorf("line table does not contain correct line for main.singleInstruction")
    }
    if not failed {
        return
    }
    for (i, r) in rows {
        t.common.logf("row %d: A=%x F=%s L=%d\n", i, r.address, r.file.name, r.line)
    }
}

export function test_issue39757(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    must_have_dwarf(t)
    t.parallel()
    let mutable f = gobuild_testdata(t, "testdata/issue39757", DEFAULT_OPT)
    defer f.file.close()
    let (syms, mutable err) = f.file.symbols()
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
    let mutable dw: &dwarf::Data = nil
    (dw, err) = f.file.dwarf()
    if err != nil {
        t.common.fatalf("error parsing DWARF: %v", err)
    }
    let rdr = dw.reader()
    let mutable ex = &dwtest::Examiner {}
    {
        let err = ex.populate(rdr)
        if err != nil {
            t.common.fatalf("error reading DWARF: %v", err)
        }
    }
    let maindie = find_subprogram_die(t, ex, "main.main")
    let (lowpc, highpc, perr) = dwtest::subprog_lo_and_high_pc(maindie)
    if perr != nil {
        t.common.fatalf("main.main DIE malformed: %v", perr)
    }
    t.common.logf("lo=0x%x hi=0x%x\n", lowpc, highpc)
    let main_idx = ex.idx_from_offset(maindie.offset)
    let cuentry = ex.parent(main_idx)
    if cuentry == nil {
        t.common.fatalf("main.main DIE appears orphaned")
    }
    let (mutable lnrdr, lerr) = dw.line_reader(cuentry)
    if lerr != nil {
        t.common.fatalf("error creating DWARF line reader: %v", err)
    }
    if lnrdr == nil {
        t.common.fatalf("no line table for main.main compilation unit")
    }
    let mutable rows = []
    let mutable mainrows = 0
    let mutable lne = dwarf::LineEntry {}
    loop {
        let err = lnrdr.next(&lne)
        if err == io::eof {
            break
        }
        rows = rows.appending(lne)
        if err != nil {
            t.common.fatalf("error reading next DWARF line: %v", err)
        }
        if lne.address < lowpc or lne.address > highpc {
            continue
        }
        if not strings::has_suffix(lne.file.name, "issue39757main.go") {
            t.common.errorf("found row with file=%s (not issue39757main.go)", lne.file.name)
        }
        mainrows += 1
    }
    f.file.close()
    if mainrows < 3 {
        t.common.errorf("not enough line table rows for main.main (got %d, wanted > 3", mainrows)
        for (i, r) in rows {
            t.common.logf("row %d: A=%x F=%s L=%d\n", i, r.address, r.file.name, r.line)
        }
    }
}

export function test_issue42484(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_internal_link(t, testenv::no_special_build_types)
    must_have_dwarf(t)
    t.parallel()
    let mutable f = gobuild_testdata(t, "testdata/issue42484", NO_OPT)
    let mutable last_addr: uint64 = 0
    let mutable last_file: string = ""
    let mutable last_line: integer = 0
    let (mutable dw, err) = f.file.dwarf()
    if err != nil {
        t.common.fatalf("error parsing DWARF: %v", err)
    }
    let mutable rdr = dw.reader()
    loop {
        let (e, mutable err) = rdr.next()
        if err != nil {
            t.common.fatalf("error reading DWARF: %v", err)
        }
        if e == nil {
            break
        }
        if e.tag != dwarf::TAG_COMPILE_UNIT {
            continue
        }
        let mutable lnrdr: &dwarf::LineReader = nil
        (lnrdr, err) = dw.line_reader(e)
        if err != nil {
            t.common.fatalf("error creating DWARF line reader: %v", err)
        }
        if lnrdr != nil {
            let mutable lne = dwarf::LineEntry {}
            loop {
                let err = lnrdr.next(&lne)
                if err == io::eof {
                    break
                }
                if err != nil {
                    t.common.fatalf("error reading next DWARF line: %v", err)
                }
                if lne.end_sequence {
                    continue
                }
                if lne.address == last_addr and (lne.file.name != last_file or lne.line != last_line) {
                    t.common.errorf("address %#x is assigned to both %s:%d and %s:%d", last_addr, last_file, last_line, lne.file.name, lne.line)
                }
                last_addr = lne.address
                last_file = lne.file.name
                last_line = lne.line
            }
        }
        rdr.skip_children()
    }
    f.file.close()
}

// process_params examines the formal parameter children of subprogram
// DIE "die" using the explorer "ex" and returns a string that
// captures the name, order, and classification of the subprogram's
// input and output parameters. For example, for the go function
// func foo(i1 int, f1 float64) (string, bool) {
// this function would return a string something like
// i1:0:1 f1:1:1 ~r0:2:2 ~r1:3:2
// where each chunk above is of the form NAME:ORDER:INOUTCLASSIFICATION
function process_params(die: &dwarf::Entry, mutable ex: &dwtest::Examiner) -> string {
    let mutable found_params = ({string: string})::new()
    let p_idx = ex.idx_from_offset(die.offset)
    let child_dies = ex.children(p_idx)
    let mutable idx = 0
    for child in child_dies {
        if child.tag == dwarf::TAG_FORMAL_PARAMETER {
            let mutable st = -1
            {
                let (vp, ok) = try_as<boolean>(child.val(dwarf::ATTR_VAR_PARAM))
                if ok {
                    if vp {
                        st = 2
                    } else {
                        st = 1
                    }
                }
            }
            {
                let (name, ok) = try_as<string>(child.val(dwarf::ATTR_NAME))
                if ok {
                    found_params[name] = fmt::sprintf("%d:%d", idx, st)
                    idx += 1
                }
            }
        }
    }
    let mutable found = ([string])::with_capacity(found_params.length())
    for (k, v) in found_params {
        found = found.appending(fmt::sprintf("%s:%s", k, v))
    }
    sort::strings(found)
    return fmt::sprintf("%+v", found)
}

export function test_output_param_abbrev_and_attr(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    must_have_dwarf(t)
    t.parallel()
    const PROG = "\npackage main\n\n//go:noinline\nfunc ABC(c1, c2, c3 int, d1, d2, d3, d4 string, f1, f2, f3 float32, g1 [1024]int) (r1 int, r2 int, r3 [1024]int, r4 byte, r5 string, r6 float32) {\n\tg1[0] = 6\n\tr1, r2, r3, r4, r5, r6 = c3, c2+c1, g1, 'a', d1+d2+d3+d4, f1+f2+f3\n\treturn\n}\n\nfunc main() {\n\ta := [1024]int{}\n\tv1, v2, v3, v4, v5, v6 := ABC(1, 2, 3, \"a\", \"b\", \"c\", \"d\", 1.0, 2.0, 1.0, a)\n\tprintln(v1, v2, v3[0], v4, v5, v6)\n}\n"
    let (_, ex) = gobuild_and_examine(t, PROG, NO_OPT)
    let abcdie = find_subprogram_die(t, ex, "main.ABC")
    let found = process_params(abcdie, ex)
    let expected = "[c1:0:1 c2:1:1 c3:2:1 d1:3:1 d2:4:1 d3:5:1 d4:6:1 f1:7:1 f2:8:1 f3:9:1 g1:10:1 r1:11:2 r2:12:2 r3:13:2 r4:14:2 r5:15:2 r6:16:2]"
    if found != expected {
        t.common.errorf("param check failed, wanted:\n%s\ngot:\n%s\n", expected, found)
    }
}

export function test_dict_index(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    must_have_dwarf(t)
    t.parallel()
    const PROG = "\npackage main\n\nimport \"fmt\"\n\ntype CustomInt int\n\nfunc testfn[T any](arg T) {\n\tvar mapvar = make(map[int]T)\n\tmapvar[0] = arg\n\tfmt.Println(arg, mapvar)\n}\n\nfunc main() {\n\ttestfn(CustomInt(3))\n}\n"
    let dir = t.common.temp_dir()
    let mutable f = gobuild(t, dir, PROG, NO_OPT)
    defer f.file.close()
    let (mutable d, err) = f.file.dwarf()
    if err != nil {
        t.common.fatalf("error reading DWARF: %v", err)
    }
    let mutable rdr = d.reader()
    let mutable found = false
    {
        let (mutable entry, mutable err) = rdr.next()
        while entry != nil {
            if err != nil {
                t.common.fatalf("error reading DWARF: %v", err)
            }
            let (name, _) = try_as<string>(entry.val(dwarf::ATTR_NAME))
            if strings::has_prefix(name, "main.testfn") {
                found = true
                break
            }
            (entry, err) = rdr.next()
        }
    }
    if not found {
        t.common.fatalf("could not find main.testfn")
    }
    let mutable offs = []
    {
        let (mutable entry, mutable err) = rdr.next()
        while entry != nil {
            if err != nil {
                t.common.fatalf("error reading DWARF: %v", err)
            }
            if entry.tag == 0 {
                break
            }
            let (name, _) = try_as<string>(entry.val(dwarf::ATTR_NAME))
            when name is {
                "arg" | "mapvar" => {
                    offs = offs.appending(assert_as<dwarf::Offset>(entry.val(dwarf::ATTR_TYPE)))
                }
            }
            (entry, err) = rdr.next()
        }
    }
    if offs.length() != 2 {
        t.common.errorf("wrong number of variables found in main.testfn %d", offs.length())
    }
    for off in offs {
        rdr.seek(off)
        let (mutable entry, err) = rdr.next()
        if err != nil {
            t.common.fatalf("error reading DWARF: %v", err)
        }
        {
            let (_, ok) = try_as<int64>(entry.val(intdwarf::DW_AT_GO_DICT_INDEX))
            if not ok {
                t.common.errorf("could not find DW_AT_go_dict_index attribute offset %#x (%T)", off, entry.val(intdwarf::DW_AT_GO_DICT_INDEX))
            }
        }
    }
    rdr.seek(0)
    let mutable ex = dwtest::Examiner {}
    {
        let err = ex.populate(rdr)
        if err != nil {
            t.common.fatalf("error reading DWARF: %v", err)
        }
    }
    for type_name in ["main.CustomInt", "map[int]main.CustomInt"] {
        let mutable dies = ex.named(type_name)
        if dies.length() != 1 {
            t.common.errorf("wanted 1 DIE named %s, found %v", type_name, dies.length())
        }
        if assert_as<uint64>(dies[0].val(intdwarf::DW_AT_GO_RUNTIME_TYPE)) == 0 {
            t.common.errorf("type %s does not have DW_AT_go_runtime_type", type_name)
        }
    }
}

export function test_optimized_out_param_handling(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    must_have_dwarf(t)
    t.parallel()
    const PROG = "\npackage main\n\n// First testcase. All input params in registers, all params used.\n\n//go:noinline\nfunc tc1(p1, p2 int, p3 string) (int, string) {\n\treturn p1 + p2, p3 + \"foo\"\n}\n\n// Second testcase. Some params in registers, some on stack.\n\n//go:noinline\nfunc tc2(p1 int, p2 [128]int, p3 string) (int, string, [128]int) {\n\treturn p1 + p2[p1], p3 + \"foo\", [128]int{p1}\n}\n\n// Third testcase. Named return params.\n\n//go:noinline\nfunc tc3(p1 int, p2 [128]int, p3 string) (r1 int, r2 bool, r3 string, r4 [128]int) {\n\tif p1 == 101 {\n\t\tr1 = p1 + p2[p1]\n\t\tr2 = p3 == \"foo\"\n\t\tr4 = [128]int{p1}\n\t\treturn\n\t} else {\n\t\treturn p1 - p2[p1+3], false, \"bar\", [128]int{p1 + 2}\n\t}\n}\n\n// Fourth testcase. Some thing are used, some are unused.\n\n//go:noinline\nfunc tc4(p1, p1un int, p2, p2un [128]int, p3, p3un string) (r1 int, r1un int, r2 bool, r3 string, r4, r4un [128]int) {\n\tif p1 == 101 {\n\t\tr1 = p1 + p2[p2[0]]\n\t\tr2 = p3 == \"foo\"\n\t\tr4 = [128]int{p1}\n\t\treturn\n\t} else {\n\t\treturn p1, -1, true, \"plex\", [128]int{p1 + 2}, [128]int{-1}\n\t}\n}\n\nfunc main() {\n\t{\n\t\tr1, r2 := tc1(3, 4, \"five\")\n\t\tprintln(r1, r2)\n\t}\n\t{\n\t\tx := [128]int{9}\n\t\tr1, r2, r3 := tc2(3, x, \"five\")\n\t\tprintln(r1, r2, r3[0])\n\t}\n\t{\n\t\tx := [128]int{9}\n\t\tr1, r2, r3, r4 := tc3(3, x, \"five\")\n\t\tprintln(r1, r2, r3, r4[0])\n\t}\n\t{\n\t\tx := [128]int{3}\n\t\ty := [128]int{7}\n\t\tr1, r1u, r2, r3, r4, r4u := tc4(0, 1, x, y, \"a\", \"b\")\n\t\tprintln(r1, r1u, r2, r3, r4[0], r4u[1])\n\t}\n\n}\n"
    let (_, ex) = gobuild_and_examine(t, PROG, DEFAULT_OPT)
    let testcases: [struct { tag: string, expected: string }] = [struct { tag: string, expected: string } { tag: "tc1", expected: "[p1:0:1 p2:1:1 p3:2:1 ~r0:3:2 ~r1:4:2]" }, struct { tag: string, expected: string } { tag: "tc2", expected: "[p1:0:1 p2:1:1 p3:2:1 ~r0:3:2 ~r1:4:2 ~r2:5:2]" }, struct { tag: string, expected: string } { tag: "tc3", expected: "[p1:0:1 p2:1:1 p3:2:1 r1:3:2 r2:4:2 r3:5:2 r4:6:2]" }, struct { tag: string, expected: string } { tag: "tc4", expected: "[p1:0:1 p1un:1:1 p2:2:1 p2un:3:1 p3:4:1 p3un:5:1 r1:6:2 r1un:7:2 r2:8:2 r3:9:2 r4:10:2 r4un:11:2]" }]
    for tc in testcases {
        let which = fmt::sprintf("main.%s", tc.tag)
        let die = find_subprogram_die(t, ex, which)
        let found_params = process_params(die, ex)
        if found_params != tc.expected {
            t.common.errorf("check failed for testcase %s -- wanted:\n%s\ngot:%s\n", tc.tag, tc.expected, found_params)
        }
    }
}

export function test_issue54320(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    must_have_dwarf(t)
    t.parallel()
    const PROG = "\npackage main\n\nimport \"fmt\"\n\nfunc main() {\n\tfmt.Printf(\"Hello world\\n\");\n}\n"
    let dir = t.common.temp_dir()
    let mutable f = gobuild(t, dir, PROG, "-ldflags=-debugtramp=2")
    defer f.file.close()
    let (mutable d, mutable err) = f.file.dwarf()
    if err != nil {
        t.common.fatalf("error reading DWARF: %v", err)
    }
    let mutable rdr = d.reader()
    let mutable found = false
    let mutable entry: &dwarf::Entry = nil
    {
        (entry, err) = rdr.next()
        while entry != nil {
            if err != nil {
                t.common.fatalf("error reading DWARF: %v", err)
            }
            if entry.tag != dwarf::TAG_COMPILE_UNIT {
                (entry, err) = rdr.next()
                continue
            }
            let (name, _) = try_as<string>(entry.val(dwarf::ATTR_NAME))
            if name == "main" {
                found = true
                break
            }
            rdr.skip_children()
            (entry, err) = rdr.next()
        }
    }
    if not found {
        t.common.fatalf("could not find main compile unit")
    }
    let mutable lr: &dwarf::LineReader = nil
    (lr, err) = d.line_reader(entry)
    if err != nil {
        t.common.fatalf("error obtaining linereader: %v", err)
    }
    let mutable le = dwarf::LineEntry {}
    found = false
    loop {
        {
            let err = lr.next(&le)
            if err != nil {
                if err == io::eof {
                    break
                }
                t.common.fatalf("error reading linentry: %v", err)
            }
        }
        if le.file == nil {
            continue
        }
        let file = filepath::base(le.file.name)
        if file == "test.go" {
            found = true
            break
        }
    }
    if not found {
        t.common.errorf("no LPT entries for test.go")
    }
}

const ZERO_SIZED_VAR_PROG = "\npackage main\n\nimport (\n\t\"fmt\"\n)\n\nfunc main() {\n\tzeroSizedVariable := struct{}{}\n\tfmt.Println(zeroSizedVariable)\n}\n"

export function test_zero_sized_variable(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    must_have_dwarf(t)
    t.parallel()
    if testing::short() {
        t.common.skip("skipping test in short mode.")
    }
    for opt in [NO_OPT, DEFAULT_OPT] {
        t.run(opt, function(mutable t: &testing::T) {
            let (_, mutable ex) = gobuild_and_examine(t, ZERO_SIZED_VAR_PROG, opt)
            let abcs = ex.named("zeroSizedVariable")
            if abcs.length() == 0 {
                t.common.fatalf("unable to locate DIE for zeroSizedVariable")
            }
            if abcs.length() != 1 {
                t.common.fatalf("more than one zeroSizedVariable DIE")
            }
        })
    }
}

export function test_consistent_go_kind_and_runtime_type(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    must_have_dwarf(t)
    t.parallel()
    if testing::short() {
        t.common.skip("skipping test in short mode.")
    }
    let (_, mutable ex) = gobuild_and_examine(t, ZERO_SIZED_VAR_PROG, DEFAULT_OPT)
    let mutable types_checked = 0
    let mutable failures = 0
    for die in ex.di_es() {
        let (rtt, has_rt) = try_as<uint64>(die.val(intdwarf::DW_AT_GO_RUNTIME_TYPE))
        if not has_rt or rtt == 0 {
            continue
        }
        {
            let (name, _) = try_as<string>(die.val(intdwarf::DW_AT_NAME))
            if name == "unsafe.Pointer" {
                continue
            }
        }
        types_checked += 1
        {
            let (val, ok) = try_as<int64>(die.val(intdwarf::DW_AT_GO_KIND))
            if not ok or val == 0 {
                failures += 1
                if failures <= 10 {
                    let idx = ex.idx_from_offset(die.offset)
                    t.common.logf("type DIE has DW_AT_go_runtime_type but invalid DW_AT_go_kind:\n")
                    ex.dump_entry(idx, false, 0)
                }
                t.common.errorf("bad type DIE at offset %d\n", die.offset)
            }
        }
    }
    if types_checked == 0 {
        t.common.fatalf("something went wrong, 0 types checked")
    } else {
        t.common.logf("%d types checked\n", types_checked)
    }
}
