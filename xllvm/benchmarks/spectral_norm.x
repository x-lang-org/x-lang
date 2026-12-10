// Benchmarks Game: spectral-norm.
// A(i,j) = 1 / (((i+j)*(i+j+1))/2 + 1); power iteration on A^T A.
function a(i: integer, j: integer) -> float {
    let n = (i + j) * (i + j + 1) / 2 + 1
    return 1.0 / n
}

function au_times(u: [float], x: [float], n: integer) {
    let mutable i = 0
    while i < n {
        let mutable sum = 0.0
        let mutable j = 0
        while j < n {
            sum += a(i, j) * u[j]
            j += 1
        }
        x[i] = sum
        i += 1
    }
}

function atv_times(v: [float], x: [float], n: integer) {
    let mutable i = 0
    while i < n {
        let mutable sum = 0.0
        let mutable j = 0
        while j < n {
            sum += a(j, i) * v[j]
            j += 1
        }
        x[i] = sum
        i += 1
    }
}

function dot(u: [float], v: [float], n: integer) -> float {
    let mutable sum = 0.0
    let mutable i = 0
    while i < n {
        sum += u[i] * v[i]
        i += 1
    }
    return sum
}

let mutable n = 2000
if argument_count() > 1 {
    n = atoi(argument(1))
}
let u: [float] = array_filled_double(n, 1.0)
let v: [float] = array_filled_double(n, 0.0)
let mutable repeat = 0
while repeat < 10 {
    au_times(u, v, n)
    atv_times(v, u, n)
    repeat += 1
}
au_times(u, v, n)
atv_times(v, u, n)
printf("%.9f\n", sqrt(dot(u, v, n) / dot(u, u, n)))
