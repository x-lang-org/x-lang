// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47514b.x
module main

export function do<T>(do: () -> (T, string)) {
    _ = function() -> (T, string) {
        return do()
    }
}

function main() {
    do<integer>(function() -> (integer, string) {
        return (3, "3")
    })
}
