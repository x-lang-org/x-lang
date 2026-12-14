// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// https://golang.org/issue/807

// X 0.0.1 — test/fixedbugs/bug281.x
module main

export struct Point {
    export x: int64,
    export y: int64,
}

export struct Rect {
    export min: Point,
    export max: Point,
}

export function (p: Point).sub(q: Point) -> Point {
    return Point { x: p.x - q.x, y: p.y - q.y }
}

export struct Obj {
    bbox_field: Rect,
}

export function (o: &Obj).bbox() -> Rect {
    return o.bbox_field
}

export function (o: &Obj).points() -> [Point; 2] {
    return ([Point; 2]) { o.bbox_field.min, o.bbox_field.max }
}

let x = 0

function main() {
    let mutable o = &Obj { bbox_field: Rect { min: Point { x: 800, y: 0 }, max: Point {} } }
    let p = Point { x: 800, y: 300 }
    let mutable q = p.sub(o.bbox().min)
    if q.x != 0 or q.y != 300 {
        println("BUG dot: ", q.x, q.y)
        return
    }
    q = p.sub(o.points()[0])
    if q.x != 0 or q.y != 300 {
        println("BUG index const: ", q.x, q.y)
    }
    q = p.sub(o.points()[x])
    if q.x != 0 or q.y != 300 {
        println("BUG index var: ", q.x, q.y)
    }
}
