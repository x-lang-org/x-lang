// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50690c.x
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

function main() {
    print_with_printer("Hello, world.", StructWithPrinter { id: "fake", print_fn_: print<string> })
}

export struct StructWithPrinter {
    export id: string,
    export print_fn_: (string) -> unit,
}

export function (s: StructWithPrinter).print_fn() -> (string) -> unit {
    return s.print_fn_
}
