// CLBG benchmark: pidigits (X language)
//
// Implements Gibbons' unbounded spigot algorithm (the sequential extract(3) /
// extract(4) version from pages 4, 6 and 7 of "Unbounded Spigot Algorithms
// for the Digits of Pi") using the X standard library bigint module.

import bigint

function extract_digit(
    multiplier: BigInt,
    num: BigInt,
    acc: BigInt,
    den: BigInt,
    mutable tmp1: BigInt,
    mutable tmp2: BigInt,
    mutable quotient: BigInt,
    mutable remainder: BigInt,
) -> integer {
    bigint.mul_into(tmp1, num, multiplier)
    bigint.add_into(tmp2, acc, tmp1)
    bigint.divmod_into(quotient, remainder, tmp2, den)
    return bigint.to_integer(quotient)
}

function main() {
    let n = argument_integer(1, 30)
    let two = bigint.from_integer(2)
    let three = bigint.from_integer(3)
    let four = bigint.from_integer(4)
    let ten = bigint.from_integer(10)

    let mutable acc = bigint.from_integer(0)
    let mutable den = bigint.from_integer(1)
    let mutable num = bigint.from_integer(1)
    let mutable tmp1 = bigint.from_integer(0)
    let mutable tmp2 = bigint.from_integer(0)
    let mutable quotient = bigint.from_integer(0)
    let mutable remainder = bigint.from_integer(0)
    let mutable k_big = bigint.from_integer(0)
    let mutable k2_big = bigint.from_integer(0)
    let mutable digit_big = bigint.from_integer(0)
    let mutable line = new_string_builder()

    let mutable i = 0
    let mutable k = 0
    while i < n {
        k += 1
        let k2 = k * 2 + 1

        bigint.mul_into(tmp1, num, two)
        bigint.add_into(acc, acc, tmp1)
        bigint.set_integer(k2_big, k2)
        bigint.mul_into(acc, acc, k2_big)
        bigint.mul_into(den, den, k2_big)
        bigint.set_integer(k_big, k)
        bigint.mul_into(num, num, k_big)

        if bigint.compare(num, acc) <= 0 then {
            let d3 = extract_digit(three, num, acc, den, tmp1, tmp2, quotient, remainder)
            let d4 = extract_digit(four, num, acc, den, tmp1, tmp2, quotient, remainder)
            if d3 == d4 then {
                line.append_integer(d3)
                i += 1
                if i % 10 == 0 then {
                    line.append_char('\t')
                    line.append_char(':')
                    line.append_integer(i)
                    print(line.to_string())
                    line.clear()
                }
                bigint.set_integer(digit_big, d3)
                bigint.mul_into(tmp1, den, digit_big)
                bigint.sub_into(acc, acc, tmp1)
                bigint.mul_into(acc, acc, ten)
                bigint.mul_into(num, num, ten)
            }
        }
    }
    if line.length() > 0 then {
        line.append_char('\t')
        line.append_char(':')
        line.append_integer(i)
        print(line.to_string())
    }
}
