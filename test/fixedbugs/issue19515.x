// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 19515: compiler panics on spilling int128 constant.

// X 0.0.1 — test/fixedbugs/issue19515.x
module x

export struct VScrollPanel {
    x: integer,
    y: integer,
}

export struct Color {
    export r: float32,
    export g: float32,
    export b: float32,
    export a: float32,
}

function max_f(a: float32, b: float32) -> float32 {
    if a > b {
        return 0
    }
    return 1
}

export type TransformMatrix = [float32; 6]

export struct Paint {
    xform: TransformMatrix,
    feather: float32,
    inner_color: Color,
    outer_color: Color,
}

export function box_gradient(x: float32, y: float32, w: float32, h: float32, f: float32, i_color: Color, o_color: Color) -> Paint {
    return Paint {
        xform: TransformMatrix { 9, 0, 0, 0, x, y },
        feather: max_f(1.0, f),
        inner_color: i_color,
        outer_color: o_color,
    }
}

export function (v: &VScrollPanel).draw() {
    let x = v.x as float32
    let y = v.y as float32
    box_gradient(x + x - 2, y - 1, 0, 0, 0, Color {}, Color {})
    box_gradient(x + y - 2, y - 1, 0, 0, 0, Color {}, Color {})
}
