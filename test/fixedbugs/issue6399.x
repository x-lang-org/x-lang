// compile

// X 0.0.1 — test/fixedbugs/issue6399.x
module main

export interface Foo {
    function print()
}

export struct Bar {}

export function (b: Bar).print() {
}

function main() {
    let b = ([Bar])::with_length(20)
    let mutable f = ([Foo])::with_length(20)
    for i in 0..<f.length() {
        f[i] = b[i]
    }
    t(f)
    _ = ([struct {}])::with_length(1)
}

export function t(f: [Foo]) {
    for i in 0..<f.length() {
        f[i].print()
    }
}
