// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/oncefunc.go
module sync

import unsafe as _

//go:linkname once_func sync.OnceFunc
// once_func returns a function that invokes f only once. The returned function
// may be called concurrently.
// If f panics, the returned function will panic with the same value on every call.
export function once_func(f: () -> unit) -> () -> unit {
    let mutable d = struct { f: () -> unit, once: Once, valid: boolean, p: any } { f: f }
    return function() {
        d.once.do(function() {
            defer function() {
                d.f = nil
                d.p = recover()
                if not d.valid {
                    panic(d.p)
                }
            }()
            d.f()
            d.valid = true
        })
        if not d.valid {
            panic(d.p)
        }
    }
}

// once_value returns a function that invokes f only once and returns the value
// returned by f. The returned function may be called concurrently.
// If f panics, the returned function will panic with the same value on every call.
export function once_value<T>(f: () -> T) -> () -> T {
    let mutable d = struct { f: () -> T, once: Once, valid: boolean, p: any, result: T } { f: f }
    return function() -> T {
        d.once.do(function() {
            defer function() {
                d.f = nil
                d.p = recover()
                if not d.valid {
                    panic(d.p)
                }
            }()
            d.result = d.f()
            d.valid = true
        })
        if not d.valid {
            panic(d.p)
        }
        return d.result
    }
}

// once_values returns a function that invokes f only once and returns the values
// returned by f. The returned function may be called concurrently.
// If f panics, the returned function will panic with the same value on every call.
export function once_values<T1, T2>(f: () -> (T1, T2)) -> () -> (T1, T2) {
    let mutable d = struct { f: () -> (T1, T2), once: Once, valid: boolean, p: any, r1: T1, r2: T2 } { f: f }
    return function() -> (T1, T2) {
        d.once.do(function() {
            defer function() {
                d.f = nil
                d.p = recover()
                if not d.valid {
                    panic(d.p)
                }
            }()
            (d.r1, d.r2) = d.f()
            d.valid = true
        })
        if not d.valid {
            panic(d.p)
        }
        return (d.r1, d.r2)
    }
}
