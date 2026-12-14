// X 0.0.1 — test/fixedbugs/issue7995b.dir/x1.x
module x1

import fmt

export let mutable p: integer

//x:noinline
export function f(mutable x: &integer) -> string {
    p = 50
    *x = 100
    return fmt::sprintln(p, *x)
}
