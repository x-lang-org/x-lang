function maximum<T>(a: T, b: T) -> T where T: integer {
    if a >= b then { return a }
    return b
}
function main() { print(maximum("a", "b")) }
