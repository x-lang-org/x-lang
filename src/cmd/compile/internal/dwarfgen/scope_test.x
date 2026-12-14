// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/dwarfgen/scope_test.go
module dwarfgen

import cmp
import debug.dwarf
import fmt
import internal.platform
import internal.testenv
import os
import path.filepath
import runtime
import slices
import strconv
import strings
import testing
import cmd.internal.objfile

struct Testline {
    line: string,
    scopes: [integer],
    vars: [string],
    decl: [string],
    decl_before: [string],
}

let testfile: [Testline] = [Testline { line: "package main" }, Testline { line: "var sink any" }, Testline { line: "func f1(x int) { }" }, Testline { line: "func f2(x int) { }" }, Testline { line: "func f3(x int) { }" }, Testline { line: "func f4(x int) { }" }, Testline { line: "func f5(x int) { }" }, Testline { line: "func f6(x int) { }" }, Testline { line: "func leak(x interface{}) { sink = x }" }, Testline { line: "func gret1() int { return 2 }" }, Testline { line: "func gretbool() bool { return true }" }, Testline { line: "func gret3() (int, int, int) { return 0, 1, 2 }" }, Testline { line: "var v = []int{ 0, 1, 2 }" }, Testline { line: "var ch = make(chan int)" }, Testline { line: "var floatch = make(chan float64)" }, Testline { line: "var iface interface{}" }, Testline { line: "func TestNestedFor() {", vars: ["var a int"] }, Testline { line: "	a := 0", decl: ["a"] }, Testline { line: "	f1(a)" }, Testline { line: "	for i := 0; i < 5; i++ {", scopes: [1], vars: ["var i int"], decl: ["i"] }, Testline { line: "		f2(i)", scopes: [1] }, Testline { line: "		for i := 0; i < 5; i++ {", scopes: [1, 2], vars: ["var i int"], decl: ["i"] }, Testline { line: "			f3(i)", scopes: [1, 2] }, Testline { line: "		}" }, Testline { line: "		f4(i)", scopes: [1] }, Testline { line: "	}" }, Testline { line: "	f5(a)" }, Testline { line: "}" }, Testline { line: "func TestOas2() {", vars: [] }, Testline { line: "	if a, b, c := gret3(); a != 1 {", scopes: [1], vars: ["var a int", "var b int", "var c int"] }, Testline { line: "		f1(a)", scopes: [1] }, Testline { line: "		f1(b)", scopes: [1] }, Testline { line: "		f1(c)", scopes: [1] }, Testline { line: "	}" }, Testline { line: "	for i, x := range v {", scopes: [2], vars: ["var i int", "var x int"] }, Testline { line: "		f1(i)", scopes: [2] }, Testline { line: "		f1(x)", scopes: [2] }, Testline { line: "	}" }, Testline { line: "	if a, ok := <- ch; ok {", scopes: [3], vars: ["var a int", "var ok bool"] }, Testline { line: "		f1(a)", scopes: [3] }, Testline { line: "	}" }, Testline { line: "	if a, ok := iface.(int); ok {", scopes: [4], vars: ["var a int", "var ok bool"] }, Testline { line: "		f1(a)", scopes: [4] }, Testline { line: "	}" }, Testline { line: "}" }, Testline { line: "func TestIfElse() {" }, Testline { line: "	if x := gret1(); x != 0 {", scopes: [1], vars: ["var x int"] }, Testline { line: "		a := 0", scopes: [1, 2], vars: ["var a int"] }, Testline { line: "		f1(a); f1(x)", scopes: [1, 2] }, Testline { line: "	} else {" }, Testline { line: "		b := 1", scopes: [1, 3], vars: ["var b int"] }, Testline { line: "		f1(b); f1(x+1)", scopes: [1, 3] }, Testline { line: "	}" }, Testline { line: "}" }, Testline { line: "func TestSwitch() {", vars: [] }, Testline { line: "	switch x := gret1(); x {", scopes: [1], vars: ["var x int"] }, Testline { line: "	case 0:", scopes: [1, 2] }, Testline { line: "		i := x + 5", scopes: [1, 2], vars: ["var i int"] }, Testline { line: "		f1(x); f1(i)", scopes: [1, 2] }, Testline { line: "	case 1:", scopes: [1, 3] }, Testline { line: "		j := x + 10", scopes: [1, 3], vars: ["var j int"] }, Testline { line: "		f1(x); f1(j)", scopes: [1, 3] }, Testline { line: "	case 2:", scopes: [1, 4] }, Testline { line: "		k := x + 2", scopes: [1, 4], vars: ["var k int"] }, Testline { line: "		f1(x); f1(k)", scopes: [1, 4] }, Testline { line: "	}" }, Testline { line: "}" }, Testline { line: "func TestTypeSwitch() {", vars: [] }, Testline { line: "	switch x := iface.(type) {" }, Testline { line: "	case int:", scopes: [1] }, Testline { line: "		f1(x)", scopes: [1], vars: ["var x int"] }, Testline { line: "	case uint8:", scopes: [2] }, Testline { line: "		f1(int(x))", scopes: [2], vars: ["var x uint8"] }, Testline { line: "	case float64:", scopes: [3] }, Testline { line: "		f1(int(x)+1)", scopes: [3], vars: ["var x float64"] }, Testline { line: "	}" }, Testline { line: "}" }, Testline { line: "func TestSelectScope() {" }, Testline { line: "	select {" }, Testline { line: "	case i := <- ch:", scopes: [1] }, Testline { line: "		f1(i)", scopes: [1], vars: ["var i int"] }, Testline { line: "	case f := <- floatch:", scopes: [2] }, Testline { line: "		f1(int(f))", scopes: [2], vars: ["var f float64"] }, Testline { line: "	}" }, Testline { line: "}" }, Testline { line: "func TestBlock() {", vars: ["var a int"] }, Testline { line: "	a := 1" }, Testline { line: "	{" }, Testline { line: "		b := 2", scopes: [1], vars: ["var b int"] }, Testline { line: "		f1(b)", scopes: [1] }, Testline { line: "		f1(a)", scopes: [1] }, Testline { line: "	}" }, Testline { line: "}" }, Testline { line: "func TestDiscontiguousRanges() {", vars: ["var a int"] }, Testline { line: "	a := 0" }, Testline { line: "	f1(a)" }, Testline { line: "	{" }, Testline { line: "		b := 0", scopes: [1], vars: ["var b int"] }, Testline { line: "		f2(b)", scopes: [1] }, Testline { line: "		if gretbool() {", scopes: [1] }, Testline { line: "			c := 0", scopes: [1, 2], vars: ["var c int"] }, Testline { line: "			f3(c)", scopes: [1, 2] }, Testline { line: "		} else {" }, Testline { line: "			c := 1.1", scopes: [1, 3], vars: ["var c float64"] }, Testline { line: "			f4(int(c))", scopes: [1, 3] }, Testline { line: "		}" }, Testline { line: "		f5(b)", scopes: [1] }, Testline { line: "	}" }, Testline { line: "	f6(a)" }, Testline { line: "}" }, Testline { line: "func TestClosureScope() {", vars: ["var a int", "var b int", "var f func(int)"] }, Testline { line: "	a := 1; b := 1" }, Testline {
    line: "	f := func(c int) {",
    scopes: [0],
    vars: ["arg c int", "var &b *int", "var a int", "var d int"],
    decl_before: ["&b", "a"],
}, Testline { line: "		d := 3" }, Testline { line: "		f1(c); f1(d)" }, Testline { line: "		if e := 3; e != 0 {", scopes: [1], vars: ["var e int"] }, Testline { line: "			f1(e)", scopes: [1] }, Testline { line: "			f1(a)", scopes: [1] }, Testline { line: "			b = 2", scopes: [1] }, Testline { line: "		}" }, Testline { line: "	}" }, Testline { line: "	f(3); f1(b)" }, Testline { line: "}" }, Testline { line: "func TestEscape() {" }, Testline { line: "	a := 1", vars: ["var a int"] }, Testline { line: "	{" }, Testline { line: "		b := 2", scopes: [1], vars: ["var &b *int", "var p *int"] }, Testline { line: "		p := &b", scopes: [1] }, Testline { line: "		f1(a)", scopes: [1] }, Testline { line: "		leak(p)", scopes: [1] }, Testline { line: "	}" }, Testline { line: "}" }, Testline { line: "var fglob func() int" }, Testline { line: "func TestCaptureVar(flag bool) {" }, Testline { line: "	a := 1", vars: ["arg flag bool", "var a int"] }, Testline { line: "	if flag {" }, Testline { line: "		b := 2", scopes: [1], vars: ["var b int", "var f func() int"] }, Testline { line: "		f := func() int {", scopes: [1, 0] }, Testline { line: "			return b + 1" }, Testline { line: "		}" }, Testline { line: "		fglob = f", scopes: [1] }, Testline { line: "	}" }, Testline { line: "	f1(a)" }, Testline { line: "}" }, Testline { line: "func main() {" }, Testline { line: "	TestNestedFor()" }, Testline { line: "	TestOas2()" }, Testline { line: "	TestIfElse()" }, Testline { line: "	TestSwitch()" }, Testline { line: "	TestTypeSwitch()" }, Testline { line: "	TestSelectScope()" }, Testline { line: "	TestBlock()" }, Testline { line: "	TestDiscontiguousRanges()" }, Testline { line: "	TestClosureScope()" }, Testline { line: "	TestEscape()" }, Testline { line: "	TestCaptureVar(true)" }, Testline { line: "}" }]

const DETAIL_OUTPUT = false

// Compiles testfile checks that the description of lexical blocks emitted
// by the linker in debug_info, for each function in the main package,
// corresponds to what we expect it to be.
export function test_scope_ranges(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    if not platform::executable_has_dwarf(runtime::GOOS, runtime::GOARCH) {
        t.common.skipf("skipping on %s/%s: no DWARF symbol table in executables", runtime::GOOS, runtime::GOARCH)
    }
    let (mutable src, mutable f) = gobuild(t, t.common.temp_dir(), false, testfile)
    defer f.close()
    src = strings::replace_all(src, "\\", "/")
    let (pcln, mutable err) = f.pc_line_table()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable dwarf_data: &dwarf::Data = nil
    (dwarf_data, err) = f.dwarf()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable dwarf_reader = dwarf_data.reader()
    let lines = ({Line: [&Lexblock]})::new()
    loop {
        let (mutable entry, err) = dwarf_reader.next()
        if err != nil {
            t.common.fatal(err)
        }
        if entry == nil {
            break
        }
        if entry.tag != dwarf::TAG_SUBPROGRAM {
            continue
        }
        let (name, ok) = try_as<string>(entry.val(dwarf::ATTR_NAME))
        if not ok or not strings::has_prefix(name, "main.Test") {
            continue
        }
        let mutable scope = Lexblock {}
        let mutable ctxt = ScopexplainContext { dwarf_data: dwarf_data, dwarf_reader: dwarf_reader, scopegen: 1 }
        read_scope(&ctxt, &scope, entry)
        scope.mark_lines(pcln, lines)
    }
    let mutable anyerror = false
    for i in 0..<testfile.length() {
        let tgt = testfile[i].scopes
        let out = lines[Line { file: src, lineno: i + 1 }]
        if DETAIL_OUTPUT {
            t.common.logf("%s // %v", testfile[i].line, out)
        }
        let scopesok = check_scopes(tgt, out)
        if not scopesok {
            t.common.logf("mismatch at line %d %q: expected: %v got: %v\n", i, testfile[i].line, tgt, scopes_to_string(out))
        }
        let mutable varsok = true
        if testfile[i].vars != nil {
            if out.length() > 0 {
                varsok = check_vars(testfile[i].vars, out[out.length() - 1].vars)
                if not varsok {
                    t.common.logf("variable mismatch at line %d %q for scope %d: expected: %v got: %v\n", i + 1, testfile[i].line, out[out.length() - 1].id, testfile[i].vars, out[out.length() - 1].vars)
                }
                for j in 0..<testfile[i].decl.length() {
                    {
                        let line = decl_line_for_var(out[out.length() - 1].vars, testfile[i].decl[j])
                        if line != i + 1 {
                            t.common.errorf("wrong declaration line for variable %s, expected %d got: %d", testfile[i].decl[j], i + 1, line)
                        }
                    }
                }
                for j in 0..<testfile[i].decl_before.length() {
                    {
                        let line = decl_line_for_var(out[out.length() - 1].vars, testfile[i].decl_before[j])
                        if line > i + 1 {
                            t.common.errorf("wrong declaration line for variable %s, expected %d (or less) got: %d", testfile[i].decl_before[j], i + 1, line)
                        }
                    }
                }
            }
        }
        anyerror = anyerror or not scopesok or not varsok
    }
    if anyerror {
        t.common.fatalf("mismatched output")
    }
}

function scopes_to_string(v: [&Lexblock]) -> string {
    let mutable r = ([string])::with_length(v.length())
    for (i, s) in v {
        r[i] = strconv::itoa(s.id)
    }
    return "[ " + strings::join(r, ", ") + " ]"
}

function check_scopes(tgt: [integer], mutable out: [&Lexblock]) -> boolean {
    if out.length() > 0 {
        out = out[1..]
    }
    if tgt.length() != out.length() {
        return false
    }
    for i in 0..<tgt.length() {
        if tgt[i] != out[i].id {
            return false
        }
    }
    return true
}

function check_vars(tgt: [string], out: [Variable]) -> boolean {
    if tgt.length() != out.length() {
        return false
    }
    for i in 0..<tgt.length() {
        if tgt[i] != out[i].expr {
            return false
        }
    }
    return true
}

function decl_line_for_var(mutable scope: [Variable], name: string) -> integer {
    for i in 0..<scope.length() {
        if scope[i].name() == name {
            return scope[i].decl_line
        }
    }
    return -1
}

struct Lexblock {
    id: integer,
    ranges: [[uint64; 2]],
    vars: [Variable],
    scopes: [Lexblock],
}

struct Variable {
    expr: string,
    decl_line: integer,
}

function (v: &Variable).name() -> string {
    return strings::split(v.expr, " ")[1]
}

struct Line {
    file: string,
    lineno: integer,
}

struct ScopexplainContext {
    dwarf_data: &dwarf::Data,
    dwarf_reader: &dwarf::Reader,
    scopegen: integer,
}

// read_scope reads the DW_TAG_lexical_block or the DW_TAG_subprogram in
// entry and writes a description in scope.
// Nested DW_TAG_lexical_block entries are read recursively.
function read_scope(mutable ctxt: &ScopexplainContext, mutable scope: &Lexblock, entry: &dwarf::Entry) {
    let mutable err: Error = nil
    (scope.ranges, err) = ctxt.dwarf_data.ranges(entry)
    if err != nil {
        panic(err)
    }
    loop {
        let (mutable e, err) = ctxt.dwarf_reader.next()
        if err != nil {
            panic(err)
        }
        when e.tag is {
            0 => {
                slices::sort_func(scope.vars, function(a: Variable, b: Variable) -> integer {
                    return cmp::compare(a.expr, b.expr)
                })
                return
            }
            dwarf::TAG_FORMAL_PARAMETER => {
                let (typ, err) = ctxt.dwarf_data.type(assert_as<dwarf::Offset>(e.val(dwarf::ATTR_TYPE)))
                if err != nil {
                    panic(err)
                }
                scope.vars = scope.vars.appending(entry_to_var(e, "arg", typ))
            }
            dwarf::TAG_VARIABLE => {
                let (typ, err) = ctxt.dwarf_data.type(assert_as<dwarf::Offset>(e.val(dwarf::ATTR_TYPE)))
                if err != nil {
                    panic(err)
                }
                scope.vars = scope.vars.appending(entry_to_var(e, "var", typ))
            }
            dwarf::TAG_LEX_DWARF_BLOCK => {
                scope.scopes = scope.scopes.appending(Lexblock { id: ctxt.scopegen })
                ctxt.scopegen += 1
                read_scope(ctxt, &scope.scopes[scope.scopes.length() - 1], e)
            }
        }
    }
}

function entry_to_var(mutable e: &dwarf::Entry, kind: string, typ: dwarf::Type) -> Variable {
    return Variable { expr: fmt::sprintf("%s %s %s", kind, assert_as<string>(e.val(dwarf::ATTR_NAME)), typ.string()), decl_line: assert_as<int64>(e.val(dwarf::ATTR_DECL_LINE)) as integer }
}

// Lexblock.mark_lines marks all lines that belong to this scope with this scope
// Recursively calls markLines for all children scopes.
function (mutable scope: &Lexblock).mark_lines(pcln: objfile::Liner, mutable lines: {Line: [&Lexblock]}) {
    for r in scope.ranges {
        {
            let mutable pc = r[0]
            while pc < r[1] {
                let (file, lineno, _) = pcln.pc_to_line(pc)
                let l = Line { file: file, lineno: lineno }
                if lines[l].length() == 0 or lines[l][lines[l].length() - 1] != scope {
                    lines[l] = lines[l].appending(scope)
                }
                pc += 1
            }
        }
    }
    for i in 0..<scope.scopes.length() {
        scope.scopes[i].mark_lines(pcln, lines)
    }
}

function gobuild(mutable t: &testing::T, dir: string, optimized: boolean, testfile: [Testline]) -> (string, &objfile::File) {
    let src = filepath::join(dir, "test.go")
    let dst = filepath::join(dir, "out.o")
    let (mutable f, mutable err) = os::create(src)
    if err != nil {
        t.common.fatal(err)
    }
    for i in 0..<testfile.length() {
        f.write(testfile[i].line as [byte])
        f.write(['\n'])
    }
    f.close()
    let mutable args = ["build"]
    if not optimized {
        args = args.appending("-gcflags=-N -l")
    }
    args = args.appending_all(["-o", dst, src])
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), args...)
    {
        let (b, err) = cmd.combined_output()
        if err != nil {
            t.common.logf("build: %s\n", b as string)
            t.common.fatal(err)
        }
    }
    let mutable pkg: &objfile::File = nil
    (pkg, err) = objfile::open(dst)
    if err != nil {
        t.common.fatal(err)
    }
    return (src, pkg)
}

// test_empty_dwarf_ranges tests that no list entry in debug_ranges has start == end.
// See issue #23928.
export function test_empty_dwarf_ranges(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    t.parallel()
    if not platform::executable_has_dwarf(runtime::GOOS, runtime::GOARCH) {
        t.common.skipf("skipping on %s/%s: no DWARF symbol table in executables", runtime::GOOS, runtime::GOARCH)
    }
    let (_, mutable f) = gobuild(t, t.common.temp_dir(), true, [Testline { line: "package main" }, Testline { line: "func main(){ println(\"hello\") }" }])
    defer f.close()
    let (mutable dwarf_data, err) = f.dwarf()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable dwarf_reader = dwarf_data.reader()
    loop {
        let (entry, mutable err) = dwarf_reader.next()
        if err != nil {
            t.common.fatal(err)
        }
        if entry == nil {
            break
        }
        let mutable ranges: [[uint64; 2]] = nil
        (ranges, err) = dwarf_data.ranges(entry)
        if err != nil {
            t.common.fatal(err)
        }
        if ranges == nil {
            continue
        }
        for rng in ranges {
            if rng[0] == rng[1] {
                t.common.errorf("range entry with start == end: %v", rng)
            }
        }
    }
}
