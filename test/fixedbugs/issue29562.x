// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Triggers a double walk of the (inlined) switch in il

// X 0.0.1 — test/fixedbugs/issue29562.x
module p

function il(s: string) -> string {
    when s.length() is {
        0 => {
            return "zero"
        }
        1 => {
            return "one"
        }
    }
    return s
}

function f() {
    let s: string = ""
    let as: [string] = nil
    when false and s + "a" + as[0] + il(s) + as[0] + s == "" is {
    }
}
