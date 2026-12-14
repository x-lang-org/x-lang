// X 0.0.1 — test/fixedbugs/bug467.dir/p1.x
module p1

export type SockaddrUnix = integer

export function (s: SockaddrUnix).error() -> string {
    return "blah"
}
