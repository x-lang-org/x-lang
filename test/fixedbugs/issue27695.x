// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure return values are always scanned, when
// calling methods (+functions, TODO) with reflect.

// X 0.0.1 — test/fixedbugs/issue27695.x
module main

import reflect
import runtime.debug
import sync

function main() {
    debug::set_gc_percent(1)
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 20 {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                {
                    let mutable i = 0
                    while i < 2000 {
                        test()
                        i += 1
                    }
                }
            }() }
            i += 1
        }
    }
    wg.wait()
}

export struct Stt {
    export data: any,
}

export struct My {
    b: byte,
}

export function (this: &My).run(raw_data: [byte]) -> (Stt, Error) {
    let data: string = "hello"
    let stt = Stt { data: data }
    return (stt, nil)
}

function test() -> (any, Error) {
    let f = reflect::value_of(&My {}).method_by_name("Run")
    {
        let (method, ok) = try_as<([byte]) -> (Stt, Error)>(f.interface())
        if ok {
            let (s, e) = method(nil)
            let i = s as any
            return (i, e)
        }
    }
    return (nil, nil)
}
