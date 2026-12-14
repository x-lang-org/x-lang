// X 0.0.1 — test/fixedbugs/issue15470.dir/a.x
module a

import io

export interface T {
    function m0(_: integer)
    function m1(x: integer, _: integer)
    function m2() -> (integer, integer)
}

export struct S {}

export function (S).m0(_: integer) {
}

export function (S).m1(x: integer, _: integer) {
}

export function (S).m2() -> (integer, integer) {
    let x: integer = 0
    return (x, 0)
}

export function (S).m3() {
}

// Snippet from x/tools/godoc/analysis/analysis.go.
// Offending code from #5470.
export interface Link {
    function start() -> integer
    function end() -> integer
    function write(w: io::Writer, _: integer, start: boolean)
}
