// Mandelbrot benchmark (Computer Language Benchmarks Game).
// Same parameters as tests/benchmarks_game/c/mandelbrot.c (SIZE 40).

function main() -> integer {
    let size = 40
    let max_iter = 50
    let div = ((size - 1) as float)

    let mutable y = 0
    while y < size {
        let ci = -1.25 + ((y as float) * 2.5 / div)
        let mutable line = ""
        let mutable x = 0
        while x < size {
            let cr = -2.0 + ((x as float) * 2.5 / div)
            let mutable zr = 0.0
            let mutable zi = 0.0
            let mutable is_in = 1
            let mutable iter = 0
            while iter < max_iter && is_in == 1 {
                let zr_new = zr * zr - zi * zi + cr
                let zi_new = 2.0 * zr * zi + ci
                zr = zr_new
                zi = zi_new
                if zr * zr + zi * zi > 4.0 {
                    is_in = 0
                }
                iter = iter + 1
            }
            if is_in == 1 {
                line = line + "*"
            } else {
                line = line + " "
            }
            x = x + 1
        }
        println(line)
        y = y + 1
    }
    0
}
