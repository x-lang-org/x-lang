module yesFuncsNoTests

export function f1() {
    println("hi")
}

export function f2(mutable x: integer) -> integer {
    if x < 0 {
        return 9
    } else {
        return 10
    }
}
