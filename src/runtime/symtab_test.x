// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/symtab_test.go
module runtime_test

import runtime
import strings
import testing
import unsafe

//go:linkname test_caller runtime.TestCaller
export function test_caller(t: &testing::T) {
    let procs = runtime::gomaxprocs(-1)
    let c = Channel<boolean>::new(procs)
    {
        let mutable p = 0
        while p < procs {
            concurrently { function() {
                {
                    let mutable i = 0
                    while i < 1000 {
                        test_caller_foo(t)
                        i += 1
                    }
                }
                c.send(true)
            }() }
            defer function() {
                c.receive()
            }()
            p += 1
        }
    }
}

//go:linkname test_caller_foo runtime.testCallerFoo
// These are marked noinline so that we can use FuncForPC
// in testCallerBar.
//go:noinline
function test_caller_foo(t: &testing::T) {
    test_caller_bar(t)
}

//go:linkname test_caller_bar runtime.testCallerBar
//go:noinline
function test_caller_bar(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 2 {
            let (pc, file, line, ok) = runtime::caller(i)
            let mutable f = runtime::func_for_pc(pc)
            if not ok or not strings::has_suffix(file, "symtab_test.go") or (i == 0 and not strings::has_suffix(f.name(), "testCallerBar")) or (i == 1 and not strings::has_suffix(f.name(), "testCallerFoo")) or line < 5 or line > 1000 or f.entry() >= pc {
                t.errorf("incorrect symbol info %d: %t %d %d %s %s %d", i, ok, f.entry(), pc, f.name(), file, line)
            }
            i += 1
        }
    }
}

//go:linkname line_number runtime.lineNumber
function line_number() -> integer {
    let (_, _, line, _) = runtime::caller(1)
    return line
}

//go:linkname first_line runtime.firstLine
// Do not add/remove lines in this block without updating the line numbers.
let first_line = line_number()

//go:linkname line_var1 runtime.lineVar1
let line_var1 = line_number()

//go:linkname line_var2a runtime.lineVar2a
let line_var2a = line_number()

//go:linkname line_var2b runtime.lineVar2b
let line_var2b = line_number()

//go:linkname comp_lit runtime.compLit
let comp_lit: [struct { line_a: integer, line_b: integer }] = [struct { line_a: integer, line_b: integer } { line_a: line_number(), line_b: line_number() }, struct { line_a: integer, line_b: integer } { line_a: line_number(), line_b: line_number() }, struct { line_a: integer, line_b: integer } { line_b: line_number(), line_a: line_number() }]

//go:linkname array_lit runtime.arrayLit
let array_lit = ([integer; 4]) { line_number(), line_number(), line_number(), line_number() }

//go:linkname slice_lit runtime.sliceLit
let slice_lit = [line_number(), line_number(), line_number(), line_number()]

//go:linkname map_lit runtime.mapLit
let map_lit = { 29: line_number(), 30: line_number(), line_number(): 31, line_number(): 32 }

//go:linkname int_lit runtime.intLit
let int_lit = line_number() + line_number() + line_number()

function trythis() {
    record_lines(line_number(), line_number(), line_number())
}

let mutable l38: integer

let mutable l39: integer

let mutable l40: integer

//go:linkname record_lines runtime.recordLines
function record_lines(a: integer, b: integer, c: integer) {
    l38 = a
    l39 = b
    l40 = c
}

//go:linkname test_line_number runtime.TestLineNumber
export function test_line_number(mutable t: &testing::T) {
    trythis()
    for test in [
        struct { name: string, val: integer, want: integer } { name: "firstLine", val: first_line, want: 0 },
        struct { name: string, val: integer, want: integer } { name: "lineVar1", val: line_var1, want: 2 },
        struct { name: string, val: integer, want: integer } { name: "lineVar2a", val: line_var2a, want: 3 },
        struct { name: string, val: integer, want: integer } { name: "lineVar2b", val: line_var2b, want: 3 },
        struct { name: string, val: integer, want: integer } { name: "compLit[0].lineA", val: comp_lit[0].line_a, want: 9 },
        struct { name: string, val: integer, want: integer } { name: "compLit[0].lineB", val: comp_lit[0].line_b, want: 9 },
        struct { name: string, val: integer, want: integer } { name: "compLit[1].lineA", val: comp_lit[1].line_a, want: 12 },
        struct { name: string, val: integer, want: integer } { name: "compLit[1].lineB", val: comp_lit[1].line_b, want: 13 },
        struct { name: string, val: integer, want: integer } { name: "compLit[2].lineA", val: comp_lit[2].line_a, want: 17 },
        struct { name: string, val: integer, want: integer } { name: "compLit[2].lineB", val: comp_lit[2].line_b, want: 16 },
        struct { name: string, val: integer, want: integer } { name: "arrayLit[0]", val: array_lit[0], want: 20 },
        struct { name: string, val: integer, want: integer } { name: "arrayLit[1]", val: array_lit[1], want: 21 },
        struct { name: string, val: integer, want: integer } { name: "arrayLit[2]", val: array_lit[2], want: 21 },
        struct { name: string, val: integer, want: integer } { name: "arrayLit[3]", val: array_lit[3], want: 22 },
        struct { name: string, val: integer, want: integer } { name: "sliceLit[0]", val: slice_lit[0], want: 24 },
        struct { name: string, val: integer, want: integer } { name: "sliceLit[1]", val: slice_lit[1], want: 25 },
        struct { name: string, val: integer, want: integer } { name: "sliceLit[2]", val: slice_lit[2], want: 25 },
        struct { name: string, val: integer, want: integer } { name: "sliceLit[3]", val: slice_lit[3], want: 26 },
        struct { name: string, val: integer, want: integer } { name: "mapLit[29]", val: map_lit[29], want: 29 },
        struct { name: string, val: integer, want: integer } { name: "mapLit[30]", val: map_lit[30], want: 30 },
        struct { name: string, val: integer, want: integer } { name: "mapLit[31]", val: map_lit[31 + first_line] + first_line, want: 31 },
        struct { name: string, val: integer, want: integer } { name: "mapLit[32]", val: map_lit[32 + first_line] + first_line, want: 32 },
        struct { name: string, val: integer, want: integer } { name: "intLit", val: int_lit - 2 * first_line, want: 34 + 35 + 36 },
        struct { name: string, val: integer, want: integer } { name: "l38", val: l38, want: 38 },
        struct { name: string, val: integer, want: integer } { name: "l39", val: l39, want: 39 },
        struct { name: string, val: integer, want: integer } { name: "l40", val: l40, want: 40 }
    ] {
        {
            let got = test.val - first_line
            if got != test.want {
                t.errorf("%s on firstLine+%d want firstLine+%d (firstLine=%d, val=%d)", test.name, got, test.want, first_line, test.val)
            }
        }
    }
}

//go:linkname test_nil_name runtime.TestNilName
export function test_nil_name(mutable t: &testing::T) {
    defer function() {
        {
            let ex = recover()
            if ex != nil {
                t.fatalf("expected no nil panic, got=%v", ex)
            }
        }
    }()
    {
        let got = (nil as &runtime::Func).name()
        if got != "" {
            t.errorf("Name() = %q, want %q", got, "")
        }
    }
}

let mutable dummy: integer

function inlined() {
    dummy = 42
}

//go:linkname traceback_func runtime.tracebackFunc
// A function with an InlTree. Returns a PC within the function body.
// No inline to ensure this complete function appears in output.
//go:noinline
function traceback_func(mutable t: &testing::T) -> uintptr {
    inlined()
    inlined()
    let (pc, _, _, ok) = runtime::caller(0)
    if not ok {
        t.fatalf("Caller(0) got ok false, want true")
    }
    return pc
}

//go:linkname test_function_alignment_traceback runtime.TestFunctionAlignmentTraceback
// Test that CallersFrames handles PCs in the alignment region between
// functions (int 3 on amd64) without crashing.
// Go will never generate a stack trace containing such an address, as it is
// not a valid call site. However, the cgo traceback function passed to
// runtime.SetCgoTraceback may not be completely accurate and may incorrect
// provide PCs in Go code or the alignment region between functions.
// Go obviously doesn't easily expose the problematic PCs to running programs,
// so this test is a bit fragile. Some details:
// - tracebackFunc is our target function. We want to get a PC in the
// alignment region following this function. This function also has other
// functions inlined into it to ensure it has an InlTree (this was the source
// of the bug in issue 44971).
// - We acquire a PC in tracebackFunc, walking forwards until FuncForPC says
// we're in a new function. The last PC of the function according to FuncForPC
// should be in the alignment region (assuming the function isn't already
// perfectly aligned).
// This is a regression test for issue 44971.
export function test_function_alignment_traceback(mutable t: &testing::T) {
    let mutable pc = traceback_func(t)
    let mutable f = runtime::func_for_pc(pc)
    if not strings::has_suffix(f.name(), "tracebackFunc") {
        t.fatalf("Caller(0) = %+v, want tracebackFunc", f)
    }
    while runtime::func_for_pc(pc) == f {
        pc += 1
    }
    pc -= 1
    if runtime::GOARCH == "amd64" {
        let code = *(pc as unsafe::Pointer as &uint8)
        if code != 0xcc {
            t.errorf("PC %v code got %#x want 0xcc", pc, code)
        }
    }
    let mutable frames = runtime::callers_frames([pc])
    let (frame, _) = frames.next()
    if frame.func != f {
        t.errorf("frames.Next() got %+v want %+v", frame.func, f)
    }
}

//go:linkname benchmark_func runtime.BenchmarkFunc
export function benchmark_func(mutable b: &testing::B) {
    let (pc, _, _, ok) = runtime::caller(0)
    if not ok {
        b.fatal("failed to look up PC")
    }
    let mutable f = runtime::func_for_pc(pc)
    b.run("Name", function(mutable b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                let name = f.name()
                if name != "runtime_test.BenchmarkFunc" {
                    b.fatalf("unexpected name %q", name)
                }
                i += 1
            }
        }
    })
    b.run("Entry", function(mutable b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                let pc = f.entry()
                if pc == 0 {
                    b.fatal("zero PC")
                }
                i += 1
            }
        }
    })
    b.run("FileLine", function(mutable b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                let (file, line) = f.file_line(pc)
                if not strings::has_suffix(file, "symtab_test.go") or line == 0 {
                    b.fatalf("unexpected file/line %q:%d", file, line)
                }
                i += 1
            }
        }
    })
}
