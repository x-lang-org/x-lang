// Spectral-norm benchmark (Computer Language Benchmarks Game).
// Same matrix definition and iteration count as
// tests/benchmarks_game/c/spectral-norm.c (N = 100).

function print_fixed(x: float, digits: integer) -> unit {
    let sign = if x < 0.0 { "-" } else { "" }
    let ax = if x < 0.0 { -x } else { x }
    let mutable scale_f = 1.0
    let mutable i = 0
    while i < digits {
        scale_f = scale_f * 10.0
        i = i + 1
    }
    let scaled = (floor(ax * scale_f + 0.5)) as integer
    let scale_i = scale_f as integer
    print(sign)
    let ip = scaled / scale_i
    print(ip)
    print(".")
    let mutable frac = scaled % scale_i
    let mutable divisor = scale_i
    let mutable d = digits
    while d > 0 {
        divisor = divisor / 10
        print(frac / divisor)
        frac = frac % divisor
        d = d - 1
    }
    println("")
}

function eval_A(i: integer, j: integer) -> float {
    let ij = i + j
    1.0 / ((((ij * (ij + 1)) / 2 + i + 1)) as float)
}

function make_list(n: integer, v: float) {
    let mutable xs = []
    let mutable i = 0
    while i < n {
        xs.push(v)
        i = i + 1
    }
    xs
}

function A_times_u(u, au) -> unit {
    let n = u.length
    let mutable i = 0
    while i < n {
        let mutable s = 0.0
        let mutable j = 0
        while j < n {
            s = s + eval_A(i, j) * u[j]
            j = j + 1
        }
        au[i] = s
        i = i + 1
    }
}

function At_times_u(u, atu) -> unit {
    let n = u.length
    let mutable i = 0
    while i < n {
        let mutable s = 0.0
        let mutable j = 0
        while j < n {
            s = s + eval_A(j, i) * u[j]
            j = j + 1
        }
        atu[i] = s
        i = i + 1
    }
}

function AtA_times_u(u, atu, temp) -> unit {
    A_times_u(u, temp)
    At_times_u(temp, atu)
}

function main() -> integer {
    let n = 100
    let u = make_list(n, 1.0)
    let v = make_list(n, 0.0)
    let temp = make_list(n, 0.0)

    let mutable i = 0
    while i < 10 {
        AtA_times_u(u, v, temp)
        AtA_times_u(v, u, temp)
        i = i + 1
    }

    AtA_times_u(u, v, temp)

    let mutable numerator = 0.0
    let mutable denominator = 0.0
    let mutable k = 0
    while k < n {
        numerator = numerator + u[k] * v[k]
        denominator = denominator + u[k] * u[k]
        k = k + 1
    }

    print_fixed(sqrt(numerator / denominator), 9)
    0
}
