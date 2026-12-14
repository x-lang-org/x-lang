// compile
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// https://golang.org/issue/806
// triggered out of registers on 8g

// X 0.0.1 — test/fixedbugs/bug283.x
module bug283

export struct Point {
    x: integer,
    y: integer,
}

function dist(p0: Point, p1: Point) -> float {
    return ((p0.x - p1.x) * (p0.x - p1.x) + (p0.y - p1.y) * (p0.y - p1.y)) as float
}
