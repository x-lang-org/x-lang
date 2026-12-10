// LangArena: CLBG::Spectralnorm (port of the LangArena C reference, MIT).
// The u/v vectors carry across 158 runs; each run replaces them with
// AtA(u), AtA(new_v).  Sums are accumulated in the reference order.
import helper

let sp_size = 1200
let sp_u = array_filled_double(1200, 0.0)
let sp_v = array_filled_double(1200, 0.0)
let sp_u2 = array_filled_double(1200, 0.0)
let sp_v2 = array_filled_double(1200, 0.0)
let sp_t1 = array_filled_double(1200, 0.0)
let sp_t2 = array_filled_double(1200, 0.0)

function sp_eval_A(i: integer, j: integer) -> Float {
    let s = (i + j) as Float
    return 1.0 / (s * (s + 1.0) / 2.0 + (i as Float) + 1.0)
}

function sp_A_times_u(input: [Float], out: [Float], n: integer) -> unit {
    let mutable i = 0
    while i < n {
        let mutable sum = 0.0
        let mutable j = 0
        while j < n {
            sum = sum + sp_eval_A(i, j) * input[j]
            j = j + 1
        }
        out[i] = sum
        i = i + 1
    }
    return
}

function sp_At_times_u(input: [Float], out: [Float], n: integer) -> unit {
    let mutable i = 0
    while i < n {
        let mutable sum = 0.0
        let mutable j = 0
        while j < n {
            sum = sum + sp_eval_A(j, i) * input[j]
            j = j + 1
        }
        out[i] = sum
        i = i + 1
    }
    return
}

function sp_AtA(input: [Float], out: [Float], temp: [Float], n: integer) -> unit {
    sp_A_times_u(input, temp, n)
    sp_At_times_u(temp, out, n)
    return
}

function sp_run(n: integer) -> unit {
    sp_AtA(sp_u, sp_v2, sp_t1, n)
    sp_AtA(sp_v2, sp_u2, sp_t2, n)
    let mutable i = 0
    while i < n {
        sp_u[i] = sp_u2[i]
        sp_v[i] = sp_v2[i]
        i = i + 1
    }
    return
}

function main() -> integer {
    let n = 1200
    let mutable i = 0
    while i < n {
        sp_u[i] = 1.0
        sp_v[i] = 1.0
        i = i + 1
    }
    let iterations = 132
    let warmup = (iterations * 2) / 10
    let mutable run = 0
    while run < warmup + iterations {
        sp_run(n)
        run = run + 1
    }
    let mutable vBv = 0.0
    let mutable vv = 0.0
    i = 0
    while i < n {
        vBv = vBv + sp_u[i] * sp_v[i]
        vv = vv + sp_v[i] * sp_v[i]
        i = i + 1
    }
    let result = sqrt(vBv / vv)
    print_checksum(checksum_f64(result))
    return 0
}
