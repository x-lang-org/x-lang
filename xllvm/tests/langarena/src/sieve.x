// LangArena: Etc::Sieve (port of the LangArena C reference, MIT).
// Sieve of Eratosthenes to 3,000,000; each run adds last_prime + count
// to a uint32 checksum.  270 measured + 54 warm-up runs, expected 1042248060.
import helper

let sieve_flags = array_filled_int(3000001, 1)

function sieve_run(limit: integer) -> integer {
    let mutable i = 0
    while i <= limit {
        sieve_flags[i] = 1
        i = i + 1
    }
    sieve_flags[0] = 0
    sieve_flags[1] = 0
    let mutable p = 2
    while p * p <= limit {
        if sieve_flags[p] == 1 {
            let mutable multiple = p * p
            while multiple <= limit {
                sieve_flags[multiple] = 0
                multiple = multiple + p
            }
        }
        p = p + 1
    }
    let mutable last_prime = 2
    let mutable count_primes = 1
    let mutable n = 3
    while n <= limit {
        if sieve_flags[n] == 1 {
            last_prime = n
            count_primes = count_primes + 1
        }
        n = n + 2
    }
    return last_prime + count_primes
}

function main() -> integer {
    let limit = 3000000
    let iterations = 270
    let warmup = (iterations * 2) / 10
    let mutable checksum = 0
    let mutable run = 0
    while run < warmup + iterations {
        if run == warmup { helper_reset() }
        checksum = (checksum + sieve_run(limit)) & 4294967295
        run = run + 1
    }
    print_checksum(checksum)
    return 0
}
