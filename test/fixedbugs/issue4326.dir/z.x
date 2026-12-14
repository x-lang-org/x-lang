// X 0.0.1 — test/fixedbugs/issue4326.dir/z.x
module z

import "./p2"

function main() {
    p2::new_o().remove_option("hello", "world")
}
