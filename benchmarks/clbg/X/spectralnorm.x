// CLBG benchmark: spectral-norm (X language)

function eval_a(i: integer, j: integer) -> integer {
    return ((i + j) * (i + j + 1) / 2 + i + 1)
}

function make_vec(n: integer, value: float) -> [float] {
    let mutable out = []
    let mutable i = 0
    while i < n {
        out.push(value)
        i += 1
    }
    return out
}

function mult_av(v: [float], mutable out: [float], n: integer) {
    let mutable i = 0
    while i < n {
        let mutable sum = 0.0
        let mutable j = 0
        while j < n {
            sum += v[j] / (eval_a(i, j) as float)
            j += 1
        }
        out[i] = sum
        i += 1
    }
}

function mult_atv(v: [float], mutable out: [float], n: integer) {
    let mutable i = 0
    while i < n {
        let mutable sum = 0.0
        let mutable j = 0
        while j < n {
            sum += v[j] / (eval_a(j, i) as float)
            j += 1
        }
        out[i] = sum
        i += 1
    }
}

function mult_ata_v(v: [float], mutable out: [float], mutable tmp: [float], n: integer) {
    mult_av(v, tmp, n)
    mult_atv(tmp, out, n)
}

function dot(v: [float], u: [float], n: integer) -> float {
    let mutable sum = 0.0
    let mutable i = 0
    while i < n {
        sum += v[i] * u[i]
        i += 1
    }
    return sum
}

function main() {
    let n = argument_integer(1, 1000)
    let mutable u = make_vec(n, 1.0)
    let mutable v = make_vec(n, 0.0)
    let mutable tmp = make_vec(n, 0.0)
    let mutable i = 0
    while i < 10 {
        mult_ata_v(u, v, tmp, n)
        mult_ata_v(v, u, tmp, n)
        i += 1
    }
    print(format_fixed(sqrt(dot(u, v, n) / dot(v, v, n)), 9))
}
