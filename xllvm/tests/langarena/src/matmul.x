// LangArena: Matmul::Single / T4 / T8 / T16
// Port of the LangArena C reference (MIT).  Matrices are flat row-major
// double arrays; matgen uses the reference expression exactly (left to
// right: tmp * (i-j) * (i+j)).  The checksum is djb2 of "%.7f" of the
// centre element, identical for every thread count.
import helper

let mm_n = 900
let mm_area = 900 * 900
let mm_a = array_filled_double(900 * 900, 0.0)
let mm_b = array_filled_double(900 * 900, 0.0)
let mm_c = array_filled_double(900 * 900, 0.0)

function mm_gen(m: [Float], n: integer) -> unit {
    let tmp = 1.0 / (n as Float) / (n as Float)
    let mutable i = 0
    while i < n {
        let d1 = i as Float
        let mutable j = 0
        while j < n {
            let d2 = j as Float
            m[i * n + j] = tmp * (d1 - d2) * (d1 + d2)
            j = j + 1
        }
        i = i + 1
    }
    return
}

function mm_run(n: integer) -> integer {
    let mutable i = 0
    while i < n {
        let ai = i * n
        let ci = i * n
        let mutable j = 0
        while j < n {
            let mutable s = 0.0
            let mutable k = 0
            while k < n {
                s = s + mm_a[ai + k] * mm_b[k * n + j]
                k = k + 1
            }
            mm_c[ci + j] = s
            j = j + 1
        }
        i = i + 1
    }
    let center = mm_c[(n >> 1) * n + (n >> 1)]
    return checksum_f64(center)
}

function main() -> integer {
    let n = 900
    mm_gen(mm_a, n)
    mm_gen(mm_b, n)
    let iterations = 10
    let warmup = (iterations * 2) / 10
    let mutable checksum = 0
    let mutable run = 0
    while run < warmup + iterations {
        checksum = (checksum + mm_run(n)) & 4294967295
        run = run + 1
    }
    print_checksum(checksum)
    return 0
}
