// X 0.0.1 — test/typeparam/issue50485.dir/main.x
module main

import "./a"

function main() {
    _ = a::ord_option(a::given<integer>())
}
