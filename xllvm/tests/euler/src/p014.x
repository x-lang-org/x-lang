// Project Euler 14: Longest Collatz chain starting below one million.
function main() -> integer {
    let mutable best_len = 0
    let mutable best_n = 0
    let mutable n = 1
    while n < 1000000 {
        let mutable x = n
        let mutable len = 1
        while x != 1 {
            if x % 2 == 0 {
                x = x / 2
            } else {
                x = 3 * x + 1
            }
            len = len + 1
        }
        if len > best_len {
            best_len = len
            best_n = n
        }
        n = n + 1
    }
    println(to_string(best_n))
    return 0
}
