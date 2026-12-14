// build -gcflags=-l=4
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue59638.x
module p

export interface Interface {
    function monitored_resource() -> (string, {string: string})
    function done()
}

export function autodetect(mutable x: integer) -> Interface {
    return function() -> Interface {
        function() -> Interface {
            x += 1
            do(function() {
                let mutable ad: Interface = nil
                let mutable gd: Interface = nil
                concurrently { function() {
                    defer gd.done()
                    ad = aad()
                }() }
                concurrently { function() {
                    defer ad.done()
                    gd = aad()
                    defer function() {
                        recover()
                    }()
                }() }
                auto_detected = ad
                if gd != nil {
                    auto_detected = gd
                }
            })
            return auto_detected
        }()
        return nil
    }()
}

let mutable auto_detected: Interface

export let mutable g: integer

export type If = integer

export function (x: If).monitored_resource() -> (string, {string: string}) {
    return ("", nil)
}

//x:noinline
export function (x: If).done() {
    g += 1
}

//x:noinline
export function do(fn: () -> unit) {
    fn()
}

//x:noinline
function aad() -> Interface {
    let x: If = 0
    return x
}
