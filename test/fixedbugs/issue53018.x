// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue53018.x
module p

export let mutable v: [integer]

function f(i: integer, c: Channel<integer>) -> integer {
    let mutable arr = [0, 1]
    for _ in c {
        for a2 in 0..<arr.length() {
            let mutable a: [integer] = nil
            v = v[..<1 / a2]
            a[i] = 0
        }
        return function() -> integer {
            arr = []
            return function() -> integer {
                return function() -> integer {
                    return function() -> integer {
                        return 4
                    }()
                }()
            }()
        }()
    }
    return 0
}
