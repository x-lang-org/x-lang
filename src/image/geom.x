// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/geom.go
module image

import image.color
import math.bits
import strconv

// A Point is an X, Y coordinate pair. The axes increase right and down.
export struct Point {
    export x: integer,
    export y: integer,
}

// Point.string returns a string representation of p like "(3,4)".
export function (p: Point).string() -> string {
    return "(" + strconv::itoa(p.x) + "," + strconv::itoa(p.y) + ")"
}

// Point.add returns the vector p+q.
export function (p: Point).add(q: Point) -> Point {
    return Point { x: p.x + q.x, y: p.y + q.y }
}

// Point.sub returns the vector p-q.
export function (p: Point).sub(q: Point) -> Point {
    return Point { x: p.x - q.x, y: p.y - q.y }
}

// Point.mul returns the vector p*k.
export function (p: Point).mul(k: integer) -> Point {
    return Point { x: p.x * k, y: p.y * k }
}

// Point.div returns the vector p/k.
export function (p: Point).div(k: integer) -> Point {
    return Point { x: p.x / k, y: p.y / k }
}

// Point.in reports whether p is in r.
export function (p: Point).in(r: Rectangle) -> boolean {
    return r.min.x <= p.x and p.x < r.max.x and r.min.y <= p.y and p.y < r.max.y
}

// Point.mod returns the point q in r such that p.X-q.X is a multiple of r's width
// and p.Y-q.Y is a multiple of r's height.
export function (mutable p: Point).mod(r: Rectangle) -> Point {
    let w = r.dx()
    let h = r.dy()
    p = p.sub(r.min)
    p.x = p.x % w
    if p.x < 0 {
        p.x += w
    }
    p.y = p.y % h
    if p.y < 0 {
        p.y += h
    }
    return p.add(r.min)
}

// Point.eq reports whether p and q are equal.
export function (p: Point).eq(q: Point) -> boolean {
    return p == q
}

// zp is the zero `Point`.
// Deprecated: Use a literal [image.Point] instead.
export let mutable zp = Point {}

// pt is shorthand for `Point`{X, Y}.
export function pt(x: integer, y: integer) -> Point {
    return Point { x: x, y: y }
}

// A Rectangle contains the points with Min.X <= X < Max.X, Min.Y <= Y < Max.Y.
// It is well-formed if Min.X <= Max.X and likewise for Y. Points are always
// well-formed. A rectangle's methods always return well-formed outputs for
// well-formed inputs.
// A Rectangle is also an `Image` whose bounds are the rectangle itself. At
// returns color.Opaque for points in the rectangle and color.Transparent
// otherwise.
export struct Rectangle {
    export min: Point,
    export max: Point,
}

// Rectangle.string returns a string representation of r like "(3,4)-(6,5)".
export function (r: Rectangle).string() -> string {
    return r.min.string() + "-" + r.max.string()
}

// Rectangle.dx returns r's width.
export function (r: Rectangle).dx() -> integer {
    return r.max.x - r.min.x
}

// Rectangle.dy returns r's height.
export function (r: Rectangle).dy() -> integer {
    return r.max.y - r.min.y
}

// Rectangle.size returns r's width and height.
export function (r: Rectangle).size() -> Point {
    return Point { x: r.max.x - r.min.x, y: r.max.y - r.min.y }
}

// Rectangle.add returns the rectangle r translated by p.
export function (r: Rectangle).add(p: Point) -> Rectangle {
    return Rectangle { min: Point { x: r.min.x + p.x, y: r.min.y + p.y }, max: Point { x: r.max.x + p.x, y: r.max.y + p.y } }
}

// Rectangle.sub returns the rectangle r translated by -p.
export function (r: Rectangle).sub(p: Point) -> Rectangle {
    return Rectangle { min: Point { x: r.min.x - p.x, y: r.min.y - p.y }, max: Point { x: r.max.x - p.x, y: r.max.y - p.y } }
}

// Rectangle.inset returns the rectangle r inset by n, which may be negative. If either
// of r's dimensions is less than 2*n then an empty rectangle near the center
// of r will be returned.
export function (mutable r: Rectangle).inset(n: integer) -> Rectangle {
    if r.dx() < 2 * n {
        r.min.x = (r.min.x + r.max.x) / 2
        r.max.x = r.min.x
    } else {
        r.min.x += n
        r.max.x -= n
    }
    if r.dy() < 2 * n {
        r.min.y = (r.min.y + r.max.y) / 2
        r.max.y = r.min.y
    } else {
        r.min.y += n
        r.max.y -= n
    }
    return r
}

// Rectangle.intersect returns the largest rectangle contained by both r and s. If the
// two rectangles do not overlap then the zero rectangle will be returned.
export function (mutable r: Rectangle).intersect(s: Rectangle) -> Rectangle {
    if r.min.x < s.min.x {
        r.min.x = s.min.x
    }
    if r.min.y < s.min.y {
        r.min.y = s.min.y
    }
    if r.max.x > s.max.x {
        r.max.x = s.max.x
    }
    if r.max.y > s.max.y {
        r.max.y = s.max.y
    }
    if r.empty() {
        return Rectangle {}
    }
    return r
}

// Rectangle.union returns the smallest rectangle that contains both r and s.
export function (mutable r: Rectangle).union(s: Rectangle) -> Rectangle {
    if r.empty() {
        return s
    }
    if s.empty() {
        return r
    }
    if r.min.x > s.min.x {
        r.min.x = s.min.x
    }
    if r.min.y > s.min.y {
        r.min.y = s.min.y
    }
    if r.max.x < s.max.x {
        r.max.x = s.max.x
    }
    if r.max.y < s.max.y {
        r.max.y = s.max.y
    }
    return r
}

// Rectangle.empty reports whether the rectangle contains no points.
export function (r: Rectangle).empty() -> boolean {
    return r.min.x >= r.max.x or r.min.y >= r.max.y
}

// Rectangle.eq reports whether r and s contain the same set of points. All empty
// rectangles are considered equal.
export function (r: Rectangle).eq(s: Rectangle) -> boolean {
    return r == s or (r.empty() and s.empty())
}

// Rectangle.overlaps reports whether r and s have a non-empty intersection.
export function (r: Rectangle).overlaps(s: Rectangle) -> boolean {
    return not r.empty() and not s.empty() and r.min.x < s.max.x and s.min.x < r.max.x and r.min.y < s.max.y and s.min.y < r.max.y
}

// Rectangle.in reports whether every point in r is in s.
export function (r: Rectangle).in(s: Rectangle) -> boolean {
    if r.empty() {
        return true
    }
    return s.min.x <= r.min.x and r.max.x <= s.max.x and s.min.y <= r.min.y and r.max.y <= s.max.y
}

// Rectangle.canon returns the canonical version of r. The returned rectangle has minimum
// and maximum coordinates swapped if necessary so that it is well-formed.
export function (mutable r: Rectangle).canon() -> Rectangle {
    if r.max.x < r.min.x {
        (r.min.x, r.max.x) = (r.max.x, r.min.x)
    }
    if r.max.y < r.min.y {
        (r.min.y, r.max.y) = (r.max.y, r.min.y)
    }
    return r
}

// Rectangle.at implements the `Image` interface.
export function (r: Rectangle).at(x: integer, y: integer) -> color::Color {
    if Point { x: x, y: y }.in(r) {
        return color::opaque
    }
    return color::transparent
}

// Rectangle.rgba64_at implements the `RGBA64Image` interface.
export function (r: Rectangle).rgba64_at(x: integer, y: integer) -> color::RGBA64 {
    if Point { x: x, y: y }.in(r) {
        return color::RGBA64 { r: 0xffff, g: 0xffff, b: 0xffff, a: 0xffff }
    }
    return color::RGBA64 {}
}

// Rectangle.bounds implements the `Image` interface.
export function (r: Rectangle).bounds() -> Rectangle {
    return r
}

// Rectangle.color_model implements the `Image` interface.
export function (r: Rectangle).color_model() -> color::Model {
    return color::alpha16_model
}

// zr is the zero `Rectangle`.
// Deprecated: Use a literal [image.Rectangle] instead.
export let mutable zr = Rectangle {}

// rect is shorthand for `Rectangle`{Pt(x0, y0), [Pt](x1, y1)}. The returned
// rectangle has minimum and maximum coordinates swapped if necessary so that
// it is well-formed.
export function rect(mutable x0: integer, mutable y0: integer, mutable x1: integer, mutable y1: integer) -> Rectangle {
    if x0 > x1 {
        (x0, x1) = (x1, x0)
    }
    if y0 > y1 {
        (y0, y1) = (y1, y0)
    }
    return Rectangle { min: Point { x: x0, y: y0 }, max: Point { x: x1, y: y1 } }
}

// mul3_non_neg returns (x * y * z), unless at least one argument is negative or
// if the computation overflows the int type, in which case it returns -1.
function mul3_non_neg(x: integer, y: integer, z: integer) -> integer {
    if x < 0 or y < 0 or z < 0 {
        return -1
    }
    let (mutable hi, mutable lo) = bits::mul64(x as uint64, y as uint64)
    if hi != 0 {
        return -1
    }
    (hi, lo) = bits::mul64(lo, z as uint64)
    if hi != 0 {
        return -1
    }
    let a = lo as integer
    if a < 0 or a as uint64 != lo {
        return -1
    }
    return a
}

// add2_non_neg returns (x + y), unless at least one argument is negative or if
// the computation overflows the int type, in which case it returns -1.
function add2_non_neg(x: integer, y: integer) -> integer {
    if x < 0 or y < 0 {
        return -1
    }
    let a = x + y
    if a < 0 {
        return -1
    }
    return a
}
