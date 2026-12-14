// runoutput
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Torture test for range-over-func.
//
// cmd/internal/testdir runs this like
//
//	go run rangegen.go >x.go
//	go run x.go
//
// but a longer version can be run using
//
//	go run rangegen.go long
//
// In that second form, rangegen takes care of compiling
// and running the code it generates, in batches.
// That form takes 10-20 minutes to run.

// X 0.0.1 — test/rangegen.x
module main

import bytes
import fmt
import log
import math.bits
import os
import os.exec
import strings

const VERBOSE = false

function main() {
    let long = os::args.length() > 1 and os::args[1] == "long"
    log::set_flags(0)
    log::set_prefix("rangegen: ")
    if not long and bits::UINT_SIZE == 32 {
        skip()
        return
    }
    let mutable b = &bytes::Buffer {}
    let mutable tests = ""
    let flush = function(force: boolean) {
        if not long or (strings::count(tests, "\n") < 1000 and not force) {
            return
        }
        p(b, main_code, tests)
        let mutable err = os::write_file("tmp.go", b.bytes(), 0o666)
        if err != nil {
            log::fatal(err)
        }
        let mutable out: [byte] = nil
        (out, err) = exec::command("go", "run", "tmp.go").combined_output()
        if err != nil {
            log::fatalf("go run tmp.go: %v\n%s", err, out)
        }
        print(".")
        if force {
            print("\nPASS\n")
        }
        b.reset()
        tests = ""
        p(b, "package main\n\n")
        p(b, "const verbose = %v\n\n", VERBOSE)
    }
    p(b, "package main\n\n")
    p(b, "const verbose = %v\n\n", VERBOSE)
    let mutable max = 2
    if not long {
        max = 5
    }
    {
        let mutable i = 1
        while i <= max {
            let mutable max_double = -1
            if long {
                max_double = i
            }
            {
                let mutable double = -1
                while double <= max_double {
                    let code = gen(&bytes::Buffer {}, "", "", "", i, double, function(c: integer) -> boolean {
                        return true
                    })
                    {
                        let mutable j = 0
                        while j < code {
                            let mutable hi = j + 1
                            if long {
                                hi = code
                            }
                            {
                                let mutable k = j
                                while k < hi and k < code {
                                    let s = fmt::sprintf("%d_%d_%d_%d", i, double + 1, j, k)
                                    let code0 = gen(b, "testFunc" + s, "", "yield2", i, double, function(c: integer) -> boolean {
                                        return c == j or c == k
                                    })
                                    let code1 = gen(b, "testSlice" + s, "_, ", "slice2", i, double, function(c: integer) -> boolean {
                                        return c == j or c == k
                                    })
                                    if code0 != code1 {
                                        panic("bad generator")
                                    }
                                    tests += "test" + s + "()\n"
                                    p(b, test_code, "test" + s, ([integer]) { j, k }, "testFunc" + s, "testSlice" + s)
                                    flush(false)
                                    k += 1
                                }
                            }
                            j += 1
                        }
                    }
                    double += 1
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 1
        while i <= max {
            let mutable max_double = -1
            if long {
                max_double = i
            }
            {
                let mutable double = -1
                while double <= max_double {
                    let s = fmt::sprintf("%d_%d", i, double + 1)
                    let code = gen(b, "testFunc" + s, "", "yield2", i, double, function(c: integer) -> boolean {
                        return true
                    })
                    let code1 = gen(b, "testSlice" + s, "_, ", "slice2", i, double, function(c: integer) -> boolean {
                        return true
                    })
                    if code != code1 {
                        panic("bad generator")
                    }
                    tests += "test" + s + "()\n"
                    let mutable all: [integer] = nil
                    {
                        let mutable j = 0
                        while j < code {
                            all = all.appending(j)
                            j += 1
                        }
                    }
                    p(b, test_code, "test" + s, all, "testFunc" + s, "testSlice" + s)
                    flush(false)
                    double += 1
                }
            }
            i += 1
        }
    }
    if long {
        flush(true)
        os::remove("tmp.go")
        return
    }
    p(b, main_code, tests)
    os::stdout.write(b.bytes())
}

function p(b: &bytes::Buffer, format: string, args: [any]...) {
    fmt::fprintf(b, format, args...)
}

function gen(b: &bytes::Buffer, name: string, prefix: string, range_expr: string, depth: integer, double: integer, allowed: (integer) -> boolean) -> integer {
    p(b, "func %s(o *output, code int) int {\n", name)
    p(b, "	dfr := 0; _ = dfr\n")
    let code = gen_loop(b, 0, prefix, range_expr, depth, double, 0, "", allowed)
    p(b, "	return 0\n")
    p(b, "}\n\n")
    return code
}

function gen_loop(b: &bytes::Buffer, d: integer, prefix: string, range_expr: string, depth: integer, mutable double: integer, mutable code: integer, mutable label_suffix: string, allowed: (integer) -> boolean) -> integer {
    let mutable limit = 1
    if d == double {
        limit = 2
    }
    {
        let mutable rep = 0
        while rep < limit {
            if rep == 1 {
                label_suffix = "R"
            }
            let s = fmt::sprintf("%d%s", d, label_suffix)
            p(b, "	o.log(`top%s`)\n", s)
            p(b, "	l%sa := 0\n", s)
            p(b, "goto L%sa; L%sa:	o.log(`L%sa`)\n", s, s, s)
            p(b, "	if l%sa++; l%sa >= 2 { o.log(`loop L%sa`); return -1 }\n", s, s, s)
            p(b, "	l%sfor := 0\n", s)
            p(b, "goto L%sfor; L%sfor: for f := 0; f < 1; f++ { o.log(`L%sfor`)\n", s, s, s)
            p(b, "	if l%sfor++; l%sfor >= 2 { o.log(`loop L%sfor`); return -1 }\n", s, s, s)
            p(b, "	l%ssw := 0\n", s)
            p(b, "goto L%ssw; L%ssw: switch { default: o.log(`L%ssw`)\n", s, s, s)
            p(b, "	if l%ssw++; l%ssw >= 2 { o.log(`loop L%ssw`); return -1 }\n", s, s, s)
            p(b, "	l%ssel := 0\n", s)
            p(b, "goto L%ssel; L%ssel: select { default: o.log(`L%ssel`)\n", s, s, s)
            p(b, "	if l%ssel++; l%ssel >= 2 { o.log(`loop L%ssel`); return -1 }\n", s, s, s)
            p(b, "	l%s := 0\n", s)
            p(b, "goto L%s; L%s:	for %s i%s := range %s {\n", s, s, prefix, s, range_expr)
            p(b, "	o.log1(`L%s top`, i%s)\n", s, s)
            p(b, "	if l%s++; l%s >= 4 { o.log(`loop L%s`); return -1 }\n", s, s, s)
            let print_tests = function() {
                {
                    code += 1
                    if allowed(code) {
                        p(b, "	if code == %v { break }\n", code)
                    }
                }
                {
                    code += 1
                    if allowed(code) {
                        p(b, "	if code == %v { continue }\n", code)
                    }
                }
                {
                    code += 1
                    if allowed(code) {
                        p(b, "	switch { case code == %v: continue }\n", code)
                    }
                }
                {
                    code += 1
                    if allowed(code) {
                        p(b, "	if code == %v { return %[1]v }\n", code)
                    }
                }
                {
                    code += 1
                    if allowed(code) {
                        p(b, "	if code == %v { select { default: break } }\n", code)
                    }
                }
                {
                    code += 1
                    if allowed(code) {
                        p(b, "	if code == %v { switch { default: break } }\n", code)
                    }
                }
                {
                    code += 1
                    if allowed(code) {
                        p(b, "	if code == %v { dfr++; defer o.log1(`defer %d`, dfr) }\n", code, code)
                    }
                }
                {
                    let mutable i = d
                    while i > 0 {
                        let mutable suffix = label_suffix
                        if i < double {
                            suffix = ""
                        }
                        {
                            code += 1
                            if allowed(code) {
                                p(b, "	if code == %v { break L%d%s }\n", code, i, suffix)
                            }
                        }
                        {
                            code += 1
                            if allowed(code) {
                                p(b, "	if code == %v { select { default: break L%d%s } }\n", code, i, suffix)
                            }
                        }
                        {
                            code += 1
                            if allowed(code) {
                                p(b, "	if code == %v { break L%d%s }\n", code, i, suffix)
                            }
                        }
                        {
                            code += 1
                            if allowed(code) {
                                p(b, "	if code == %v { break L%d%ssw }\n", code, i, suffix)
                            }
                        }
                        {
                            code += 1
                            if allowed(code) {
                                p(b, "	if code == %v { break L%d%ssel }\n", code, i, suffix)
                            }
                        }
                        {
                            code += 1
                            if allowed(code) {
                                p(b, "	if code == %v { break L%d%sfor }\n", code, i, suffix)
                            }
                        }
                        {
                            code += 1
                            if allowed(code) {
                                p(b, "	if code == %v { continue L%d%sfor }\n", code, i, suffix)
                            }
                        }
                        {
                            code += 1
                            if allowed(code) {
                                p(b, "	if code == %v { goto L%d%sa }\n", code, i, suffix)
                            }
                        }
                        {
                            code += 1
                            if allowed(code) {
                                p(b, "	if code == %v { goto L%d%s }\n", code, i, suffix)
                            }
                        }
                        {
                            code += 1
                            if allowed(code) {
                                p(b, "	if code == %v { goto L%d%sb }\n", code, i, suffix)
                            }
                        }
                        i -= 1
                    }
                }
            }
            print_tests()
            if d < depth {
                if rep == 1 {
                    double = d
                }
                code = gen_loop(b, d + 1, prefix, range_expr, depth, double, code, label_suffix, allowed)
                print_tests()
            }
            p(b, "	o.log(`L%s bot`)\n", s)
            p(b, "	}\n")
            p(b, "	o.log(`L%ssel bot`)\n", s)
            p(b, "	}\n")
            p(b, "	o.log(`L%ssw bot`)\n", s)
            p(b, "	}\n")
            p(b, "	o.log(`L%sfor bot`)\n", s)
            p(b, "	}\n")
            p(b, "	o.log(`done%s`)\n", s)
            p(b, "goto L%sb; L%sb: o.log(`L%sb`)\n", s, s, s)
            rep += 1
        }
    }
    return code
}

let test_code = "\nfunc %s() {\n\tall := %#v\n\tfor i := 0; i < len(all); i++ {\n\t\tc := all[i]\n\t\toutFunc := run(%s, c)\n\t\toutSlice := run(%s, c)\n\t\tif !outFunc.eq(outSlice) {\n\t\t\tprintln(\"mismatch\", \"%[3]s\", \"%[4]s\", c)\n\t\t\tprintln()\n\t\t\tprintln(\"func:\")\n\t\t\toutFunc.print()\n\t\t\tprintln()\n\t\t\tprintln(\"slice:\")\n\t\t\toutSlice.print()\n\t\t\tpanic(\"mismatch\")\n\t\t}\n\t}\n\tif verbose {\n\t\tprintln(\"did\", \"%[3]s\", \"%[4]s\", len(all))\n\t}\n}\n"

let main_code = "\n\nfunc main() {\n\tif verbose {\n\t\tprintln(\"main\")\n\t}\n\t%s\n}\n\nfunc yield2(yield func(int)bool) { _ = yield(1) && yield(2) }\nvar slice2 = []int{1,2}\n\ntype output struct {\n\tret int\n\ttrace []any\n}\n\nfunc (o *output) log(x any) {\n\to.trace = append(o.trace, x)\n}\n\nfunc (o *output) log1(x, y any) {\n\to.trace = append(o.trace, x, y)\n}\n\nfunc (o *output) eq(p *output) bool{\n\tif o.ret != p.ret  || len(o.trace) != len(p.trace) {\n\t\treturn false\n\t}\n\tfor i ,x := range o.trace {\n\t\tif x != p.trace[i] {\n\t\t\treturn false\n\t\t}\n\t}\n\treturn true\n}\n\nfunc (o *output) print() {\n\tprintln(\"ret\", o.ret, \"trace-len\", len(o.trace))\n\tfor i := 0; i < len(o.trace); i++ {\n\t\tprint(\"#\", i, \" \")\n\t\tswitch x := o.trace[i].(type) {\n\t\tcase int:\n\t\t\tprint(x)\n\t\tcase string:\n\t\t\tprint(x)\n\t\tdefault:\n\t\t\tprint(x)\n\t\t}\n\t\tprint(\"\\n\")\n\t}\n}\n\nfunc run(f func(*output, int)int, i int) *output {\n\to := &output{}\n\to.ret = f(o, i)\n\treturn o\n}\n\n"

function skip() {
    const CODE = "\npackage main\nfunc main() {\n}\n"
    fmt::printf("%s\n", CODE)
}
