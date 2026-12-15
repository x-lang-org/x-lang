module main

import fmt

export function f<T>(mutable n: T) {
    fmt::printf("called\n")
}

export function g<T>(mutable n: T) {
    f(n)
    fmt::printf("after\n")
}

function main() {
    g(3)
}
