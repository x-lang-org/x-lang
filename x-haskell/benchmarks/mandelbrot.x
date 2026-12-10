// mandelbrot -- The Computer Language Benchmarks Game
// P4 bitmap output, 50 iterations, |z| < 2 escape test.

function inside(cr: float, ci: float) -> boolean {
    let mutable zr: float = 0.0
    let mutable zi: float = 0.0
    let mutable iter: integer = 0
    let mutable escaped: boolean = false
    while iter < 50 && !escaped {
        let nzr: float = zr * zr - zi * zi + cr
        let nzi: float = 2.0 * zr * zi + ci
        zr = nzr
        zi = nzi
        if zr * zr + zi * zi >= 4.0 {
            escaped = true
        }
        iter += 1
    }
    !escaped
}

let size: integer = if arg_count() > 0 { parse_int(arg_at(1)) } else { 16000 }
let fsize: float = size

// The canonical program prints the header with the requested size even
// though the historic default (16000) is only ever combined with the
// scaled 256-row-wide bitmap in some ports; here size is the true
// width and height, matching the P4 header semantics.
write_string("P4\n" + size + " " + size + "\n")

let mutable y: integer = 0
while y < size {
    let ci: float = 2.0 * y / fsize - 1.0
    let mutable byte_acc: integer = 0
    let mutable bit_num: integer = 7
    let mutable x: integer = 0
    while x < size {
        let cr: float = 2.0 * x / fsize - 1.5
        if inside(cr, ci) {
            byte_acc = byte_acc + (1 << bit_num)
        }
        if bit_num == 0 {
            print_byte(byte_acc)
            byte_acc = 0
            bit_num = 7
        } else {
            bit_num -= 1
        }
        x += 1
    }
    if bit_num != 7 {
        print_byte(byte_acc)
    }
    y += 1
}
