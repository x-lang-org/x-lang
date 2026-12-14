// build -race
//x:build race
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue64606.x
module main

function main() {
    let o: any = 5 as uint64
    when o is {
        integer => {
            jump 'ret
        }
        int8 => {
            jump 'ret
        }
        int16 => {
            jump 'ret
        }
        int32 => {
            jump 'ret
        }
        int64 => {
            jump 'ret
        }
        float32 => {
            jump 'ret
        }
        float => {
            jump 'ret
        }
        _ => {
            jump 'ret
        }
    }
    label 'ret:
}
