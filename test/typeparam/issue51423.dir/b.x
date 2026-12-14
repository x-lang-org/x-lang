// X 0.0.1 — test/typeparam/issue51423.dir/b.x
module b

import "./a"

export function c() -> a::Comparator<integer> {
    return a::compare_int<integer>
}

function main() {
    _ = c()(1, 2)
}
