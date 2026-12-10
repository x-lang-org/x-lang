// Project Euler 1: Multiples of 3 or 5 below 1000.
function main() -> integer {
    let mutable sum = 0
    let mutable i = 0
    while i < 1000 {
        if i % 3 == 0 || i % 5 == 0 {
            sum = sum + i
        }
        i = i + 1
    }
    println(to_string(sum))
    return 0
}
