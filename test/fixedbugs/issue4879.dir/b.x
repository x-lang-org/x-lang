// X 0.0.1 — test/fixedbugs/issue4879.dir/b.x
module b

import "./a"

export function f() {
    a::make_private_collection()
    a::make_private_collection2()
    a::make_private_collection3()
}
