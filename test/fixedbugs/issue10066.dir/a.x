// X 0.0.1 — test/fixedbugs/issue10066.dir/a.x
module a

import log

export function do() {
    do2()
}

export function do2() {
    println(log::LDATE | log::LTIME | log::LSHORTFILE)
}
