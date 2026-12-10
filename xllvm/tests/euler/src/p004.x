// Project Euler 4: Largest palindromic product of two 3-digit numbers.
function is_pal(v: integer) -> boolean {
    let mutable x = v
    let mutable r = 0
    while x > 0 {
        r = r * 10 + x % 10
        x = x / 10
    }
    return r == v
}

function main() -> integer {
    let mutable best = 0
    let mutable i = 100
    while i <= 999 {
        let mutable j = 100
        while j <= 999 {
            let p = i * j
            if is_pal(p) && p > best {
                best = p
            }
            j = j + 1
        }
        i = i + 1
    }
    println(to_string(best))
    return 0
}
