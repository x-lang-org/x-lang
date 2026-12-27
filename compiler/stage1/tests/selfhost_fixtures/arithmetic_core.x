// Selfhost acceptance fixture: integer/float/char/bool scalar arithmetic,
// control flow, recursion, string concatenation and slicing.
// Expected output must be identical across every backend (C23, native
// x86-64, LLVM IR, interpreter), every optimization mode (debug/release) and
// every GC configuration; the harness compares the raw stdout bytes.

function fib(n: integer) -> integer {
    if n < 2 then {
        return n
    }
    return fib(n - 1) + fib(n - 2)
}

function gcd(a: integer, b: integer) -> integer {
    let mutable x = a
    let mutable y = b
    while y != 0 {
        let t = x % y
        x = y
        y = t
    }
    return x
}

function sum_to(n: integer) -> integer {
    let mutable total = 0
    let mutable i = 1
    while i <= n {
        total += i
        i += 1
    }
    return total
}

function fizzbuzz_code(i: integer) -> integer {
    if i % 15 == 0 then {
        return 0
    }
    if i % 3 == 0 then {
        return 1
    }
    if i % 5 == 0 then {
        return 2
    }
    return 3
}

function collatz_len(n: integer) -> integer {
    let mutable x = n
    let mutable steps = 0
    while x != 1 {
        if x % 2 == 0 then {
            x = x / 2
        } else {
            x = 3 * x + 1
        }
        steps += 1
    }
    return steps
}

function main() {
    print("fib30=" + string(fib(30)))
    print("gcd=" + string(gcd(1071, 462)))
    print("sum=" + string(sum_to(100000)))
    let mutable counts = [0, 1, 2, 3]
    let mutable i = 1
    while i <= 600 {
        let c = fizzbuzz_code(i)
        counts[c] = counts[c] + 1
        i += 1
    }
    print("fb=" + string(counts[0]) + "," + string(counts[1]) + "," + string(counts[2]) + "," + string(counts[3]))
    let mutable chain_peak = 0
    let mutable n = 1
    while n <= 10000 {
        let len = collatz_len(n)
        if len > chain_peak then {
            chain_peak = len
        }
        n += 1
    }
    print("collatz_peak=" + string(chain_peak))
    let text = "selfhost-x-acceptance 0123456789"
    print("slice=" + text[from 9 until 12] + "|" + text[from 25 through 28])
    print("len=" + string(text.length()))
    let code = 'A' as integer
    let letter = (code + 2) as character
    print("char=" + string(code) + ":" + string(letter))
    print("bool=" + string(true) + "/" + string(false))
}
