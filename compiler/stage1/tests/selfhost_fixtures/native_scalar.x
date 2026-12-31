// Selfhost acceptance fixture: pure scalar/string subset that the native
// x86-64 and LLVM IR backend prototypes accept (integer/bool/char/float
// scalars, control flow, calls, string constants, print/write_string/length/
// slice/concatenation).  The checksum-style constant strings encode the
// expected results; any backend producing them has the same execution trace.

function add(a: integer, b: integer) -> integer {
    return a + b
}

function square(x: integer) -> integer {
    return x * x
}

function fib(n: integer) -> integer {
    if n < 2 then {
        return n
    }
    return fib(n - 1) + fib(n - 2)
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

function is_armstrong3(n: integer) -> boolean {
    let a = n / 100
    let b = (n / 10) % 10
    let c = n % 10
    return a * a * a + b * b * b + c * c * c == n
}

function main() {
    let mutable sum = 0
    let mutable i = 1
    while i <= 1000 {
        sum = add(sum, square(i))
        i += 1
    }
    if sum == 333833500 then { print("sum:ok") } else { print("sum:bad") }
    print("fib:" + (if_string(fib(20) == 6765)))
    print("collatz:" + (if_string(collatz_len(97) == 118)))
    let mutable armstrong_count = 0
    let mutable n = 100
    while n <= 999 {
        if is_armstrong3(n) then {
            armstrong_count += 1
        }
        n += 1
    }
    if armstrong_count == 4 then { print("armstrong:ok") } else { print("armstrong:bad") }
    let text = "native-scalar-subset-0123456789"
    print(text[from 15 until 21])
    print(string(text.length()))
    write_string("joined=")
    write_string(text[from 0 until 6] + "-" + text[from 22 through 25])
    write_string("\n")
    let ascii = 'A' as integer
    if ascii == 65 then { print("char:ok") } else { print("char:bad") }
    let ratio = 3.0 / 2.0
    if ratio == 1.5 then { print("float:ok") } else { print("float:bad") }
    let mutable sign = 0
    let probe = 0 - 42
    if probe < 0 then { sign = 0 - 1 } else if probe == 0 then { sign = 0 } else { sign = 1 }
    if sign == 0 - 1 then { print("branch:ok") } else { print("branch:bad") }
}

function if_string(ok: boolean) -> string {
    if ok then { return "ok" }
    return "bad"
}
