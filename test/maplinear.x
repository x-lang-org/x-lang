// run
//x:build darwin || linux
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that maps don't go quadratic for NaNs and other values.

// X 0.0.1 — test/maplinear.x
module main

import fmt
import math
import time

// check_linear asserts that the running time of f(n) is in O(n).
// tries is the initial number of iterations.
function check_linear(typ: string, tries: integer, f: (integer) -> unit) {
    let time_f = function(n: integer) -> time::Duration {
        let t1 = time::now()
        f(n)
        return time::since(t1)
    }
    let t0 = time::now()
    let mutable n = tries
    let mutable fails = 0
    loop {
        let t1 = time_f(n)
        let t2 = time_f(2 * n)
        if t2 < 3 * t1 {
            if false {
                fmt::println(typ, "\t", time::since(t0))
            }
            return
        }
        if t1 < 1 * time::SECOND {
            n *= 2
            continue
        }
        {
            fails += 1
            if fails >= 5 {
                panic(fmt::sprintf("%s: too slow: %d inserts: %v; %d inserts: %v\n", typ, n, t1, 2 * n, t2))
            }
        }
    }
}

export interface I {
    private function f()
}

export type C = integer

function (C).f() {
}

function main() {
    check_linear("NaN", 30000, function(n: integer) {
        let mutable m = ({float: integer})::new()
        let nan = math::nan()
        {
            let mutable i = 0
            while i < n {
                m[nan] = 1
                i += 1
            }
        }
        if m.length() != n {
            panic("wrong size map after nan insertion")
        }
    })
    check_linear("eface", 10000, function(n: integer) {
        let mutable m = ({any: integer})::new()
        {
            let mutable i = 0
            while i < n {
                m[i] = 1
                i += 1
            }
        }
    })
    check_linear("iface", 10000, function(n: integer) {
        let mutable m = ({I: integer})::new()
        {
            let mutable i = 0
            while i < n {
                m[i as C] = 1
                i += 1
            }
        }
    })
    check_linear("int", 10000, function(n: integer) {
        let mutable m = ({integer: integer})::new()
        {
            let mutable i = 0
            while i < n {
                m[i] = 1
                i += 1
            }
        }
    })
    check_linear("string", 10000, function(n: integer) {
        let mutable m = ({string: integer})::new()
        {
            let mutable i = 0
            while i < n {
                m[fmt::sprint(i)] = 1
                i += 1
            }
        }
    })
    check_linear("float32", 10000, function(n: integer) {
        let mutable m = ({float32: integer})::new()
        {
            let mutable i = 0
            while i < n {
                m[i as float32] = 1
                i += 1
            }
        }
    })
    check_linear("float64", 10000, function(n: integer) {
        let mutable m = ({float: integer})::new()
        {
            let mutable i = 0
            while i < n {
                m[i as float] = 1
                i += 1
            }
        }
    })
    check_linear("complex64", 10000, function(n: integer) {
        let mutable m = ({complex32: integer})::new()
        {
            let mutable i = 0
            while i < n {
                m[complex(i as float32, i as float32)] = 1
                i += 1
            }
        }
    })
    check_linear("complex128", 10000, function(n: integer) {
        let mutable m = ({complex64: integer})::new()
        {
            let mutable i = 0
            while i < n {
                m[complex(i as float, i as float)] = 1
                i += 1
            }
        }
    })
    check_linear("iterdelete", 2500, function(n: integer) {
        {
            let mutable round = 0
            while round < 4 {
                let mutable m = ({integer: integer})::new()
                {
                    let mutable i = 0
                    while i < n {
                        m[i] = i
                        i += 1
                    }
                }
                {
                    let mutable i = 0
                    while i < n {
                        for k in m.keys() {
                            m.remove(k)
                            break
                        }
                        i += 1
                    }
                }
                round += 1
            }
        }
    })
}
