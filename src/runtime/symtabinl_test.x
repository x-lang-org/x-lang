// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/symtabinl_test.x
module runtime

import internal.abi
import internal.runtime.sys
import internal.stringslite
import unsafe as _

//x:linkname x_test_inline_unwinder runtime.XTestInlineUnwinder
export function x_test_inline_unwinder(t: TestingT) {
    if testenv_optimization_off() {
        t.skip("skipping test with inlining optimizations disabled")
    }
    let pc1 = abi::func_pcabi_internal(tiu_test)
    let f = findfunc(pc1)
    if not f.valid() {
        t.fatalf("failed to resolve tiuTest at PC %#x", pc1)
    }
    let mutable want: {string: integer} = {
        "tiuInlined1:8 tiuTest:19": 0,
        "tiuInlined1:8 tiuInlined2:13 tiuTest:20": 0,
        "tiuInlined2:13 tiuTest:20": 0,
        "tiuTest:21": 0,
    }
    let want_start: {string: integer} = { "tiuInlined1": 7, "tiuInlined2": 12, "tiuTest": 18 }
    let mutable prev_stack = "x"
    {
        let mutable pc = pc1
        while pc < pc1 + 1024 and findfunc(pc) == f {
            let mutable stack = ""
            let (mutable u, mutable uf) = new_inline_unwinder(f, pc)
            {
                let (file, _) = u.file_line(uf)
                if file == "?" {
                    pc += sys::PC_QUANTUM
                    continue
                }
            }
            while uf.valid() {
                let (file, line) = u.file_line(uf)
                const WANT_FILE = "symtabinl_test.x"
                if not stringslite::has_suffix(file, WANT_FILE) {
                    t.errorf("tiuTest+%#x: want file ...%s, got %s", pc - pc1, WANT_FILE, file)
                }
                let sf = u.src_func(uf)
                let mutable name = sf.name()
                const NAME_PREFIX = "runtime."
                if stringslite::has_prefix(name, NAME_PREFIX) {
                    name = name[NAME_PREFIX.length()..]
                }
                if not stringslite::has_prefix(name, "tiu") {
                    t.errorf("tiuTest+%#x: unexpected function %s", pc - pc1, name)
                }
                let start = (sf.start_line as integer) - tiu_start
                if start != want_start[name] {
                    t.errorf("tiuTest+%#x: want startLine %d, got %d", pc - pc1, want_start[name], start)
                }
                if sf.func_id != abi::FUNC_ID_NORMAL {
                    t.errorf("tiuTest+%#x: bad funcID %v", pc - pc1, sf.func_id)
                }
                if stack.length() > 0 {
                    stack += " "
                }
                stack += fmt_sprintf("%s:%d", name, line - tiu_start)
                uf = u.next(uf)
            }
            if stack != prev_stack {
                prev_stack = stack
                t.logf("tiuTest+%#x: %s", pc - pc1, stack)
                {
                    let (_, ok) = want[stack]
                    if ok {
                        want[stack] += 1
                    }
                }
            }
            pc += sys::PC_QUANTUM
        }
    }
    for (stack, count) in want {
        if count == 0 {
            t.errorf("missing stack %s", stack)
        }
    }
}

//x:linkname line_number runtime.lineNumber
function line_number() -> integer {
    let (_, _, line, _) = caller(1)
    return line
}

//x:linkname tiu_start runtime.tiuStart
let tiu_start = line_number()

let mutable tiu2: integer

let mutable tiu3: integer

//x:linkname tiu_inlined1 runtime.tiuInlined1
function tiu_inlined1(i: integer) {
    tiu1[i] += 1
}

//x:linkname tiu_inlined2 runtime.tiuInlined2
function tiu_inlined2() {
    tiu_inlined1(1)
    tiu2 += 1
}

//x:linkname tiu_test runtime.tiuTest
function tiu_test() {
    tiu_inlined1(0)
    tiu_inlined2()
    tiu3 += 1
}

let mutable tiu1: [integer; 2]
