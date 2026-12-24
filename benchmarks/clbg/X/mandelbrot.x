// CLBG benchmark: mandelbrot (X language)

function main() {
    let w = argument_integer(1, 2000)
    let h = w
    let max_iter = 50
    let limit2 = 4.0

    print("P4")
    print("{w} {h}")

    let mutable out = new_string_builder()
    let mutable bit_num = 0
    let mutable byte_acc = 0
    let mutable y = 0
    while y < h {
        let ci = 2.0 * (y as float) / (h as float) - 1.0
        let mutable x = 0
        while x < w {
            let cr = 2.0 * (x as float) / (w as float) - 1.5
            let mutable zr = 0.0
            let mutable zi = 0.0
            let mutable tr = 0.0
            let mutable ti = 0.0
            let mutable i = 0
            while i < max_iter and tr + ti <= limit2 {
                zi = 2.0 * zr * zi + ci
                zr = tr - ti + cr
                tr = zr * zr
                ti = zi * zi
                i += 1
            }
            byte_acc = byte_acc << 1
            if tr + ti <= limit2 then {
                byte_acc = byte_acc | 1
            }
            bit_num += 1
            if bit_num == 8 then {
                out.append_byte(byte_acc)
                byte_acc = 0
                bit_num = 0
            } else if x == w - 1 then {
                byte_acc = byte_acc << (8 - w % 8)
                out.append_byte(byte_acc)
                byte_acc = 0
                bit_num = 0
            }
            x += 1
        }
        y += 1
    }
    write_string(out.to_string())
}
