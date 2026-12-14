// errorcheck
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that comparisons of slice/map/func values against converted nil
// values are properly rejected.

// X 0.0.1 — test/fixedbugs/issue13480.x
module p

function bug() {
    type S = [byte]
    type M = {integer: integer}
    type F = () -> unit
    let s: S = nil
    let m: M = nil
    let f: F = nil
    _ = s == nil as S
    _ = nil as S == s
    when s is {
        nil as S => {
        }
    }
    _ = m == nil as M
    _ = nil as M == m
    when m is {
        nil as M => {
        }
    }
    _ = f == nil as F
    _ = nil as F == f
    when f is {
        nil as F => {
        }
    }
}
