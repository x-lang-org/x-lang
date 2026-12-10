// Project Euler 16: Sum of the digits of 2^1000 (base-10 digit array).
let p16_digits = array_filled_int(400, 0)

function main() -> integer {
    p16_digits[0] = 1
    let mutable len = 1
    let mutable e = 0
    while e < 1000 {
        let mutable carry = 0
        let mutable i = 0
        while i < len {
            let v = p16_digits[i] * 2 + carry
            p16_digits[i] = v % 10
            carry = v / 10
            i = i + 1
        }
        while carry > 0 {
            p16_digits[len] = carry % 10
            carry = carry / 10
            len = len + 1
        }
        e = e + 1
    }
    let mutable sum = 0
    let mutable i2 = 0
    while i2 < len {
        sum = sum + p16_digits[i2]
        i2 = i2 + 1
    }
    println(to_string(sum))
    return 0
}
