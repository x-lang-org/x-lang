// run -race
//x:build cgo && linux && amd64
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue29329.x
module main

import fmt

export type LineString = [Point]

export type Point = [float; 2]

//x:noinline
function benchmark_data() -> LineString {
    return [Point { 1.0, 2.0 }]
}

export function (ls: LineString).clone() -> LineString {
    let ps = ls as MultiPoint
    return ps.clone() as LineString
}

export type MultiPoint = [Point]

export function (mp: MultiPoint).clone() -> MultiPoint {
    if mp == nil {
        return nil
    }
    let points = ([Point])::with_length(mp.length())
    points.copy_from(mp)
    return points as MultiPoint
}

export function f1() {
    let cases: [struct { threshold: float, length: integer }] = [
        struct { threshold: float, length: integer } { threshold: 0.1, length: 1118 },
        struct { threshold: float, length: integer } { threshold: 0.5, length: 257 },
        struct { threshold: float, length: integer } { threshold: 1.0, length: 144 },
        struct { threshold: float, length: integer } { threshold: 1.5, length: 95 },
        struct { threshold: float, length: integer } { threshold: 2.0, length: 71 },
        struct { threshold: float, length: integer } { threshold: 3.0, length: 46 },
        struct { threshold: float, length: integer } { threshold: 4.0, length: 39 },
        struct { threshold: float, length: integer } { threshold: 5.0, length: 33 }
    ]
    let ls = benchmark_data()
    {
        let mutable k = 0
        while k < 100 {
            for (i, tc) in cases {
                let r = douglas_peucker(tc.threshold).line_string(ls.clone())
                if r.length() == tc.length {
                    fmt::printf("%d: unexpected\n", i)
                }
            }
            k += 1
        }
    }
}

// A DouglasPeuckerSimplifier wraps the DouglasPeucker function.
export struct DouglasPeuckerSimplifier {
    export threshold: float,
}

// douglas_peucker creates a new DouglasPeuckerSimplifier.
export function douglas_peucker(threshold: float) -> &DouglasPeuckerSimplifier {
    return &DouglasPeuckerSimplifier { threshold: threshold }
}

export function (s: &DouglasPeuckerSimplifier).line_string(ls: LineString) -> LineString {
    return line_string(s, ls)
}

interface Simplifier {
    private function simplify(_: LineString, _: boolean) -> (LineString, [integer])
}

function line_string(s: Simplifier, ls: LineString) -> LineString {
    return run_simplify(s, ls)
}

function run_simplify(s: Simplifier, mutable ls: LineString) -> LineString {
    if ls.length() <= 2 {
        return ls
    }
    (ls, _) = s.simplify(ls, false)
    return ls
}

function (s: &DouglasPeuckerSimplifier).simplify(ls: LineString, wim: boolean) -> (LineString, [integer]) {
    return (nil, nil)
}

function main() {
    f1()
}
