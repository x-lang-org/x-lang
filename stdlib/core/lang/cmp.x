// X standard library: ordered comparison helpers (module cmp)
//
// Generic three-way comparison for the built-in ordered types (integers,
// floats and strings), mirroring the Go cmp package.  For floats, NaN
// compares greater than every non-NaN value and equal to another NaN so the
// ordering is total.

module cmp

function cmp_compare<T>(a: T, b: T) -> integer {
    if a < b then {
        return -1
    }
    if a > b then {
        return 1
    }
    // For floats, NaN is unordered under </>: NaN != NaN detects it.
    // Match the documented total order: NaN > non-NaN, NaN == NaN.
    let a_nan = a != a
    let b_nan = b != b
    if a_nan  then {
        if b_nan  then {
            return 0
        }
        return 1
    }
    if b_nan  then {
        return -1
    }
    return 0
}

function cmp_less<T>(a: T, b: T) -> boolean {
    return a < b
}

function cmp_or_integers(values: [integer]) -> integer {
    let mutable index = 0
    while index < values.length() {
        if values[index] != 0 then {
            return values[index]
        }
        index += 1
    }
    return 0
}

function cmp_or_strings(values: [string]) -> string {
    let mutable index = 0
    while index < values.length() {
        if values[index].length() > 0 then {
            return values[index]
        }
        index += 1
    }
    return ""
}

function cmp_or_floats(values: [float]) -> float {
    let mutable index = 0
    while index < values.length() {
        if values[index] != 0.0 then {
            return values[index]
        }
        index += 1
    }
    return 0.0
}
