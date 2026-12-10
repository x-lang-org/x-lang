// Benchmarks Game: mandelbrot.
// Prints '*' for points inside the set (50 iterations), ' ' otherwise.
let mutable size = 256
if argument_count() > 1 {
    size = atoi(argument(1))
}
let mutable y = 0
while y < size {
    let mutable x = 0
    while x < size {
        let cr = (x * 2.0 / size) - 1.5
        let ci = (y * 2.0 / size) - 1.0
        let mutable zr = 0.0
        let mutable zi = 0.0
        let mutable iter = 0
        while iter < 50 {
            let nzr = zr * zr - zi * zi + cr
            zi = 2.0 * zr * zi + ci
            zr = nzr
            if zr * zr + zi * zi > 4.0 {
                break
            }
            iter += 1
        }
        if iter == 50 {
            put_char(42)
        } else {
            put_char(32)
        }
        x += 1
    }
    put_char(10)
    y += 1
}
