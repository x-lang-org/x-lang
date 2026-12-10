// spectralnorm -- The Computer Language Benchmarks Game

function eval_a(i: integer, j: integer) -> float {
    1.0 / ((i + j) * (i + j + 1) / 2 + i + 1)
}

// v = u * A^T   where (u * A^T)[i] = sum_j u[j] * A(i, j)
function mul_transpose(u: [float], v: [float], n: integer) -> unit {
    let mutable i: integer = 0
    while i < n {
        let mutable sum: float = 0.0
        let mutable j: integer = 0
        while j < n {
            sum += u[j] * eval_a(i, j)
            j += 1
        }
        v[i] = sum
        i += 1
    }
}

// w = v * A     where (v * A)[j] = sum_i v[i] * A(i, j)
function mul(v: [float], w: [float], n: integer) -> unit {
    let mutable j: integer = 0
    while j < n {
        let mutable sum: float = 0.0
        let mutable i: integer = 0
        while i < n {
            sum += v[i] * eval_a(i, j)
            i += 1
        }
        w[j] = sum
        j += 1
    }
}

let n: integer = if arg_count() > 0 { parse_int(arg_at(1)) } else { 5500 }
let mutable u: [float] = array_filled_double(n, 1.0)
let mutable v: [float] = array_filled_double(n, 0.0)
let mutable w: [float] = array_filled_double(n, 0.0)

let mutable iter: integer = 0
while iter < 10 {
    // v_canonical = (u * A^T) * A, accumulated into w
    mul_transpose(u, v, n)
    mul(v, w, n)
    // u_new = (v_canonical * A^T) * A, accumulated into u
    mul_transpose(w, v, n)
    mul(v, u, n)
    iter += 1
}

let mutable numerator: float = 0.0
let mutable denominator: float = 0.0
let mutable i: integer = 0
while i < n {
    numerator += u[i] * w[i]
    denominator += w[i] * w[i]
    i += 1
}
println_float_prec(sqrt(numerator / denominator), 9)
