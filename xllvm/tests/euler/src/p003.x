// Project Euler 3: Largest prime factor of 600851475143.
function main() -> integer {
    let mutable n = 600851475143
    let mutable f = 2
    while f * f <= n {
        while n % f == 0 {
            n = n / f
        }
        f = f + 1
    }
    println(to_string(n))
    return 0
}
