// Project Euler 17: Number letter counts for 1..1000.
let p17_ones = array_filled_int(20, 0)
let p17_tens = array_filled_int(10, 0)

function p17_init() -> unit {
    p17_ones[0] = 0
    p17_ones[1] = 3
    p17_ones[2] = 3
    p17_ones[3] = 5
    p17_ones[4] = 4
    p17_ones[5] = 4
    p17_ones[6] = 3
    p17_ones[7] = 5
    p17_ones[8] = 5
    p17_ones[9] = 4
    p17_ones[10] = 3
    p17_ones[11] = 6
    p17_ones[12] = 6
    p17_ones[13] = 8
    p17_ones[14] = 8
    p17_ones[15] = 7
    p17_ones[16] = 7
    p17_ones[17] = 9
    p17_ones[18] = 8
    p17_ones[19] = 8
    p17_tens[2] = 6
    p17_tens[3] = 6
    p17_tens[4] = 5
    p17_tens[5] = 5
    p17_tens[6] = 5
    p17_tens[7] = 7
    p17_tens[8] = 6
    p17_tens[9] = 6
    return
}

function p17_below100(n: integer) -> integer {
    if n < 20 {
        return p17_ones[n]
    }
    return p17_tens[n / 10] + p17_ones[n % 10]
}

function p17_letters(n: integer) -> integer {
    if n < 100 {
        return p17_below100(n)
    }
    let h = n / 100
    let rem = n % 100
    let mutable total = p17_ones[h] + 7
    if rem > 0 {
        total = total + 3 + p17_below100(rem)
    }
    return total
}

function main() -> integer {
    p17_init()
    let mutable sum = 0
    let mutable n = 1
    while n <= 999 {
        sum = sum + p17_letters(n)
        n = n + 1
    }
    sum = sum + 11
    println(to_string(sum))
    return 0
}
