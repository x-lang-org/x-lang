// X 0.0.1 — test/fixedbugs/issue15609.dir/main.x
module main

let mutable called: boolean

function target() {
    called = true
}

function main() {
    jump()
    if not called {
        panic("target not called")
    }
}
