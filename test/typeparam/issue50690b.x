// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50690b.x
module main

import fmt

export struct Printer<T: string> {
    export print_fn: (T) -> unit,
}

export function print<T: string>(s: T) {
    fmt::println(s)
}

export function print_with_printer<T: string, S: interface { function print_fn() -> (T) -> unit }>(message: T, obj: S) {
    obj.print_fn()(message)
}

export struct PrintShop<T: string> {
    export id: T,
    export print_fn_: (T) -> unit,
}

export function (s: PrintShop<T>).print_fn() -> (T) -> unit {
    return s.print_fn_
}

function main() {
    print_with_printer("Hello, world.", PrintShop<string> { id: "fake", print_fn_: print<string> })
}
