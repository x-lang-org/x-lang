// Project Euler 12: First triangular number with over 500 divisors.
function divisor_count(v: integer) -> integer {
    let mutable count = 0
    let mutable d = 1
    while d * d <= v {
        if v % d == 0 {
            if d * d == v {
                count = count + 1
            } else {
                count = count + 2
            }
        }
        d = d + 1
    }
    return count
}

function main() -> integer {
    let mutable i = 1
    let mutable t = 0
    let mutable answer = 0
    while answer == 0 {
        t = t + i
        if divisor_count(t) > 500 {
            answer = t
        }
        i = i + 1
    }
    println(to_string(answer))
    return 0
}
