// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This tickles a stack-allocation bug when the register ABI is enabled.
// The original report was from cue, internal/core/adt/equality.go,
// function equalVertex.
// In the failing case, something bad gets passed to equalTerminal.

// X 0.0.1 — test/fixedbugs/issue45851.x
module main

import fmt

export type Kind = uint16

export type Flag = uint16

const ALL_KINDS: Kind = 1

export const TOP_KIND: Kind = ALL_KINDS - 1

export interface Value {
    function kind() -> Kind
}

export struct Vertex {
    export base_value: Value,
    name: string,
}

export function (v: &Vertex).kind() -> Kind {
    return TOP_KIND
}

function main() {
    let mutable v_a = &Vertex { name: "vA" }
    let mutable v_b = &Vertex { name: "vB" }
    let v_x = &Vertex { name: "vX" }
    v_a.base_value = v_x
    v_b.base_value = v_x
    _ = equal_vertex(v_a, v_b, 1 as Flag)
}

let mutable foo: string

//x:noinline
export function (v: &Vertex).is_closed_struct() -> boolean {
    return true
}

function equal_vertex(x: &Vertex, mutable v: Value, flags: Flag) -> boolean {
    let (y, ok) = try_as<&Vertex>(v)
    if not ok {
        return false
    }
    let mutable ok1: boolean = false
    (v, ok1) = try_as<Value>(x.base_value)
    let (w, ok2) = try_as<Value>(y.base_value)
    if not ok1 and not ok2 {
        return true
    }
    return equal_terminal(v, w, flags)
}

//x:noinline
function equal_terminal(x: Value, y: Value, flags: Flag) -> boolean {
    foo = fmt::sprintf("EQclosed %s %s %d\n", (assert_as<&Vertex>(x)).name, (assert_as<&Vertex>(y)).name, flags)
    return true
}
