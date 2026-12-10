// Project Euler 19: Sundays falling on the first of a month, 1901..2000.
function p19_leap(y: integer) -> boolean {
    if y % 400 == 0 {
        return true
    }
    if y % 100 == 0 {
        return false
    }
    return y % 4 == 0
}

function main() -> integer {
    // 1900-01-01 was a Monday; 0 = Sunday.
    let mutable dow = 1
    let mutable count = 0
    let mutable y = 1900
    while y <= 2000 {
        let mutable m = 1
        while m <= 12 {
            if y >= 1901 && dow == 0 {
                count = count + 1
            }
            let mutable dim = 31
            if m == 4 || m == 6 || m == 9 || m == 11 {
                dim = 30
            }
            if m == 2 {
                if p19_leap(y) {
                    dim = 29
                } else {
                    dim = 28
                }
            }
            dow = (dow + dim) % 7
            m = m + 1
        }
        y = y + 1
    }
    println(to_string(count))
    return 0
}
