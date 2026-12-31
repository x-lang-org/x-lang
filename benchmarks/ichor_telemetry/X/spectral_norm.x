import math

function eval_a(i: integer, j: integer) -> float {
    let ij = i + j
    let denom = (ij * (ij + 1)) / 2 + i + 1
    return 1.0 / (denom as float)
}

function mult_av(v: [float], mutable out: [float]) {
    let n = out.length()
    let mutable i = 0
    while i < n {
        let mutable sum = 0.0
        let mutable j = 0
        while j < v.length() {
            sum += eval_a(i, j) * v[j]
            j += 1
        }
        out[i] = sum
        i += 1
    }
}

function mult_atv(v: [float], mutable out: [float]) {
    let n = out.length()
    let mutable i = 0
    while i < n {
        let mutable sum = 0.0
        let mutable j = 0
        while j < v.length() {
            sum += eval_a(j, i) * v[j]
            j += 1
        }
        out[i] = sum
        i += 1
    }
}

function main() {
    let n = 2000
    let mutable u: [float] = []
    let mutable v: [float] = []
    let mutable tmp: [float] = []
    let mutable i = 0
    while i < n {
        u.push(1.0)
        v.push(0.0)
        tmp.push(0.0)
        i += 1
    }
    let mutable iter = 0
    while iter < 10 {
        mult_av(u, tmp)
        mult_atv(tmp, v)
        mult_av(v, tmp)
        mult_atv(tmp, u)
        iter += 1
    }
    let mutable vbv = 0.0
    let mutable vv = 0.0
    i = 0
    while i < u.length() {
        vbv += u[i] * v[i]
        vv += v[i] * v[i]
        i += 1
    }
    let ans = math.sqrt(vbv / vv)
    print((ans * 1000000000.0) as integer)
}
