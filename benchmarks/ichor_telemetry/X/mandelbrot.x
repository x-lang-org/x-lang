function main() {
    let size = 2000
    let max_iter = 200
    let inv = 2.0 / (size as float)
    let mutable total_iters = 0
    let mutable y = 0
    while y < size {
        let ci = (y as float) * inv - 1.0
        let mutable x = 0
        while x < size {
            let cr = (x as float) * inv - 1.5
            let mutable zr = 0.0
            let mutable zi = 0.0
            let mutable it = 0
            while it < max_iter {
                let zr2 = zr * zr
                let zi2 = zi * zi
                if zr2 + zi2 > 4.0 then { break }
                zi = 2.0 * zr * zi + ci
                zr = zr2 - zi2 + cr
                it += 1
            }
            total_iters += it
            x += 1
        }
        y += 1
    }
    print(total_iters)
}
