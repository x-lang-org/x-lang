// X 0.0.1 — test/fixedbugs/bug467.dir/p2.x
module p2

import "./p1"

export function sock_unix() -> Error {
    let s: &p1::SockaddrUnix = any::zero()
    return s
}
