// X 0.0.1 — test/typeparam/issue47514c.dir/main.x
module main

import "./a"

export function do<T>(doer: a::Doer<T>) {
    doer.do()
}

function main() {
}
