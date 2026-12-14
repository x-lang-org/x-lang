// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue39505.x
module p

function f() {
    if (nil as [integer]).length() - 1 < (nil as [integer]).length() {
    }
    let mutable st = struct { i: integer } {}
    let g = function() -> string {
        return ""
    }
    let h = function(_: string) -> string {
        return g() + g()
    }
    let mutable s = ""
    let mutable i = 0
    st.i = s.length()
    i = h(s[i + 0..<i + 1]).length() + s[s.length() + 1..<i + 1].length()
    s = s[s[i + 1..<s.length() + 1].length() + 1..<h("").length() + 1] + s[i + 1..<(nil as [integer]).length() + i]
    i = 1 + [[s[i + (nil as [integer]).length()..<s.length() + i]].length()].length()
    let ch: Channel<integer> = nil
    ch.send(h("").length() - s.length())
}
