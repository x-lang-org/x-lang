// Project Euler 5: Smallest positive number divisible by 1..20.
function gcd(a0: integer, b0: integer) -> integer {
    let mutable a = a0
    let mutable b = b0
    while b != 0 {
        let t = a % b
        a = b
        b = t
    }
    return a
}

function main() -> integer {
    let mutable l = 1
    let mutable i = 2
    while i <= 20 {
        l = l / gcd(l, i) * i
        i = i + 1
    }
    println(to_string(l))
    return 0
}
