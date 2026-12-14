// run

// X 0.0.1 — test/fixedbugs/issue43444.x
module main

let sp = ""

function f(name: string, _: [any]...) -> integer {
    print(sp, name)
    sp = " "
    return 0
}

let a = f("a", x)

let b = f("b", y)

let c = f("c", z)

let d = function() -> integer {
    if false {
        _ = z
    }
    return f("d")
}()

let e = f("e")

let mutable x: integer

let y: integer = 42

let z: integer = function() -> integer {
    return 42
}()

function main() {
    println()
}
