// Project Euler 9: Special Pythagorean triplet with a + b + c = 1000.
function main() -> integer {
    let mutable answer = 0
    let mutable a = 1
    while a < 1000 {
        let mutable b = a + 1
        while a + b < 1000 {
            let c = 1000 - a - b
            if a * a + b * b == c * c {
                answer = a * b * c
            }
            b = b + 1
        }
        a = a + 1
    }
    println(to_string(answer))
    return 0
}
