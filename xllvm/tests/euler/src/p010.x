// Project Euler 10: Sum of all primes below two million.
let p10_sieve = array_filled_int(2000000, 0)

function main() -> integer {
    let n = 2000000
    let mutable i = 2
    while i < n {
        if p10_sieve[i] == 0 {
            let mutable j = i + i
            while j < n {
                p10_sieve[j] = 1
                j = j + i
            }
        }
        i = i + 1
    }
    let mutable sum = 0
    i = 2
    while i < n {
        if p10_sieve[i] == 0 {
            sum = sum + i
        }
        i = i + 1
    }
    println(to_string(sum))
    return 0
}
