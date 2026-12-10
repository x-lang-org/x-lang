// Pidigits benchmark (Computer Language Benchmarks Game).
// Rabinowitz-Wagon spigot, same algorithm and N=27 output as
// tests/benchmarks_game/c/pidigits.c.

function main() -> integer {
    let n = 27
    let want = n + 1
    let len = (10 * want) / 3 + 2

    let mutable a = []
    let mutable i0 = 0
    while i0 < len {
        a.push(2)
        i0 = i0 + 1
    }

    let mutable buf = ""
    let mutable produced = 0
    let mutable nines = 0
    let mutable predigit = 0

    while produced < want {
        let mutable q = 0
        let mutable i = len - 1
        while i >= 0 {
            let x = 10 * a[i] + q * (i + 1)
            a[i] = x % (2 * i + 1)
            q = x / (2 * i + 1)
            i = i - 1
        }
        a[0] = q % 10
        q = q / 10
        if q == 9 {
            nines = nines + 1
        } else if q == 10 {
            buf = buf + (((49 + predigit) as character) as string)
            produced = produced + 1
            let mutable k = 0
            while k < nines && produced < want {
                buf = buf + "0"
                produced = produced + 1
                k = k + 1
            }
            predigit = 0
            nines = 0
        } else {
            buf = buf + (((48 + predigit) as character) as string)
            produced = produced + 1
            predigit = q
            let mutable k = 0
            while k < nines && produced < want {
                buf = buf + "9"
                produced = produced + 1
                k = k + 1
            }
            nines = 0
        }
    }

    // buf holds a leading guard digit followed by the wanted digits;
    // skip it, then print 10-digit chunks with padding and the
    // cumulative column position.
    let mutable start = 0
    while start < n {
        let chunk = if start + 10 <= n { 10 } else { n - start }
        let mutable line = ""
        let mutable k = 0
        while k < chunk {
            line = line + (buf[start + 1 + k] as string)
            k = k + 1
        }
        let mutable pad = chunk
        while pad < 10 {
            line = line + " "
            pad = pad + 1
        }
        println(line + "\t:" + (start + chunk))
        start = start + 10
    }
    0
}
