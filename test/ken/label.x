// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test goto and labels.

// X 0.0.1 — test/ken/label.x
module main

function main() {
    let mutable i = 0
    if false {
        jump 'gogoloop
    }
    if false {
        jump 'gogoloop
    }
    if false {
        jump 'gogoloop
    }
    jump 'gogoloop
    label 'loop:
    i = i + 1
    if i < 100 {
        jump 'loop
    }
    return
    label 'gogoloop:
    jump 'loop
}
