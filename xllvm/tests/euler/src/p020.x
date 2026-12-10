// Project Euler 20: Sum of the digits of 100! (base-10 digit array).
let p20_digits = array_filled_int(400, 0)

function main() -> integer {
    p20_digits[0] = 1
    let mutable len = 1
    let mutable k = 2
    while k <= 100 {
        let mutable carry = 0
        let mutable i = 0
        while i < len {
            let v = p20_digits[i] * k + carry
            p20_digits[i] = v % 10
            carry = v / 10
            i = i + 1
        }
        while carry > 0 {
            p20_digits[len] = carry % 10
            carry = carry / 10
            len = len + 1
        }
        k = k + 1
    }
    let mutable sum = 0
    let mutable i2 = 0
    while i2 < len {
        sum = sum + p20_digits[i2]
        i2 = i2 + 1
    }
    println(to_string(sum))
    return 0
}
