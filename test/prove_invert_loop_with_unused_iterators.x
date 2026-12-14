// errorcheck -0 -d=ssa/prove/debug=1
//x:build amd64 || arm64

// X 0.0.1 — test/prove_invert_loop_with_unused_iterators.x
module main

function invert(b: () -> unit, n: integer) {
    {
        let mutable i = 0
        while i < n {
            b()
            i += 1
        }
    }
}
