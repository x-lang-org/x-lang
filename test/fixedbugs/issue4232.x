// errorcheck
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 4232
// issue 7200

// X 0.0.1 — test/fixedbugs/issue4232.x
module p

function f() {
    let a: [integer; 10] = ([integer; 10])::zero()
    _ = a[-1]
    _ = a[-1..]
    _ = a[..<-1]
    _ = a[10]
    _ = a[9..<10]
    _ = a[10..<10]
    _ = a[9..<12]
    _ = a[11..<12]
    _ = a[1 << 100..<1 << 110]
    let s: [integer] = nil
    _ = s[-1]
    _ = s[-1..]
    _ = s[..<-1]
    _ = s[10]
    _ = s[9..<10]
    _ = s[10..<10]
    _ = s[9..<12]
    _ = s[11..<12]
    _ = s[1 << 100..<1 << 110]
    const C = "foofoofoof"
    _ = C[-1]
    _ = C[-1..]
    _ = C[..<-1]
    _ = C[10]
    _ = C[9..<10]
    _ = C[10..<10]
    _ = C[9..<12]
    _ = C[11..<12]
    _ = C[1 << 100..<1 << 110]
    let t: string = ""
    _ = t[-1]
    _ = t[-1..]
    _ = t[..<-1]
    _ = t[10]
    _ = t[9..<10]
    _ = t[10..<10]
    _ = t[9..<12]
    _ = t[11..<12]
    _ = t[1 << 100..<1 << 110]
}
