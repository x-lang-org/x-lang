// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47925.x
module main

interface Myifacer<T> {
    private function do(_: T) -> Error
}

struct Stuff<T> {}

function (s: Stuff<T>).run() -> any {
    let i: Myifacer<T> = nil
    return i
}

function main() {
    Stuff<integer> {}.run()
}
