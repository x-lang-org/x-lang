// X 0.0.1 — test/fixedbugs/issue36085.dir/b.x
module main

import "./a"

let mutable w: a::W

export let x: any = &w

function main() {
}
