// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/closure_test.go
module runtime_test

import testing
import unsafe as _

let mutable s: integer

//go:linkname benchmark_call_closure runtime.BenchmarkCallClosure
export function benchmark_call_closure(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            s += function(ii: integer) -> integer {
                return 2 * ii
            }(i)
            i += 1
        }
    }
}

//go:linkname benchmark_call_closure1 runtime.BenchmarkCallClosure1
export function benchmark_call_closure1(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            let j = i
            s += function(ii: integer) -> integer {
                return 2 * ii + j
            }(i)
            i += 1
        }
    }
}

let mutable ss: &integer

//go:linkname benchmark_call_closure2 runtime.BenchmarkCallClosure2
export function benchmark_call_closure2(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            let mutable j = i
            s += function() -> integer {
                ss = &j
                return 2
            }()
            i += 1
        }
    }
}

function addr1(mutable x: integer) -> &integer {
    return function() -> &integer {
        return &x
    }()
}

//go:linkname benchmark_call_closure3 runtime.BenchmarkCallClosure3
export function benchmark_call_closure3(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            ss = addr1(i)
            i += 1
        }
    }
}

function addr2() -> (integer, &integer) {
    let mutable x: integer = 0
    return (0, function() -> &integer {
        return &x
    }())
}

//go:linkname benchmark_call_closure4 runtime.BenchmarkCallClosure4
export function benchmark_call_closure4(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            (_, ss) = addr2()
            i += 1
        }
    }
}
