function libx_pi_write(buffer: *(), index: integer, digit: integer) -> unit {
    let digits = "0123456789"
    memcpy(libx_offset(buffer, index), libx_offset(digits as *(), digit), 1)
}

// Rabinowitz-Wagon spigot. The first emitted digit is a placeholder.
export function compute_pi_digits(n: integer) -> string {
    if n <= 0 {
        return x_str_concat("", "")
    }
    let want = n + 1
    let size = (10 * want) / 3 + 2
    let work = array_filled_int(size, 2)
    let buffer = calloc(want + 1, 1)
    let mut produced = 0
    let mut nines = 0
    let mut predigit = 0

    while produced < want {
        let mut q = 0
        let mut i = size - 1
        while i >= 0 {
            let divisor = 2 * i + 1
            let x = 10 * work[i] + q * (i + 1)
            work[i] = x % divisor
            q = x / divisor
            i = i - 1
        }
        work[0] = q % 10
        q = q / 10
        if q == 9 {
            nines = nines + 1
        } else {
            let carry = if q == 10 { 1 } else { 0 }
            libx_pi_write(buffer, produced, predigit + carry)
            produced = produced + 1
            predigit = if q == 10 { 0 } else { q }
            let fill = if q == 10 { 0 } else { 9 }
            while nines > 0 && produced < want {
                libx_pi_write(buffer, produced, fill)
                produced = produced + 1
                nines = nines - 1
            }
            nines = 0
        }
    }

    let ptr = work as *()
    free((ptr as LibxArray).data)
    free(ptr)
    let result = calloc(n + 1, 1)
    memcpy(result, libx_offset(buffer, 1), n)
    free(buffer)
    return result as string
}
