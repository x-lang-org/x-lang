// Project Euler 7: 10001st prime (sieve).
let p7_sieve = array_filled_int(200000, 0)

function main() -> integer {
    let n = 200000
    let mutable i = 2
    while i < n {
        if p7_sieve[i] == 0 {
            let mutable j = i + i
            while j < n {
                p7_sieve[j] = 1
                j = j + i
            }
        }
        i = i + 1
    }
    let mutable count = 0
    let mutable answer = 0
    i = 2
    while i < n {
        if p7_sieve[i] == 0 {
            count = count + 1
            if count == 10001 {
                answer = i
            }
        }
        i = i + 1
    }
    println(to_string(answer))
    return 0
}
