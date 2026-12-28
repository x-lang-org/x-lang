// Selfhost acceptance fixture: strict scalar subset for the pure-X XIR
// interpreter (`--interp` / `interp`) and for the native x86-64 backend.
// Only integer/bool arithmetic, comparisons, control flow, calls, string
// constants, `print`, `write_string`, `length` and string concatenation are
// used so every backend that accepts the scalar XIR subset can compile it.
// Exit status 0 plus the exact stdout digest must agree across backends.

function add(a: integer, b: integer) -> integer {
    return a + b
}

function mul(a: integer, b: integer) -> integer {
    return a * b
}

function is_even(n: integer) -> boolean {
    return n % 2 == 0
}

function sign(x: integer) -> integer {
    if x < 0 then {
        return 0 - 1
    } else if x == 0 then {
        return 0
    } else {
        return 1
    }
}

function count_evens(limit: integer) -> integer {
    let mutable total = 0
    let mutable i = 0
    while i < limit {
        if is_even(i) then {
            total += 1
        }
        i += 1
    }
    return total
}

function classify(n: integer) -> string {
    when n is {
        0 => { return "zero" }
        1, 2, 3 => { return "small" }
        _ => { return "large" }
    }
    return "?"
}

function main() {
    let mutable sum = 0
    let mutable i = 1
    while i <= 1000 {
        sum = add(sum, mul(i, i))
        i += 1
    }
    print("squares=" + string(sum))
    print("evens=" + string(count_evens(100)))
    print("sign=" + string(sign(0 - 5)) + "," + string(sign(0)) + "," + string(sign(7)))
    let mutable bits = 0
    let mutable n = 0
    while n < 64 {
        if (n & 1) != 0 then {
            bits += 1
        }
        n += 1
    }
    print("bits=" + string(bits))
    print("shifts=" + string(1 << 10) + "," + string(1024 >> 3))
    write_string("partial")
    write_string("\n")
    let base = "scalar"
    let suffix = "-ok"
    let joined = base + suffix
    print(joined + ":" + string(joined.length()))
}
