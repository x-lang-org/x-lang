// Project Euler 2: Sum of even Fibonacci terms not exceeding 4000000.
function main() -> integer {
    let mutable a = 1
    let mutable b = 2
    let mutable sum = 0
    while a <= 4000000 {
        if a % 2 == 0 {
            sum = sum + a
        }
        let c = a + b
        a = b
        b = c
    }
    println(to_string(sum))
    return 0
}
