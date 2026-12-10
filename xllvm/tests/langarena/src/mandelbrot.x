// LangArena: CLBG::Mandelbrot (port of the LangArena C reference, MIT).
// Each of the 120 runs (20 warm-up + 100 measured) appends one PBM image
// to the reference's result buffer; its checksum is djb2 over the whole
// concatenation, so we hash bytes as they are appended instead of storing
// 2.4 MB of image data.
import helper

let mf_w = 400
let mf_h = 400
let mutable mf_hash = 5381

function mf_byte(b: integer) -> unit {
    mf_hash = (mf_hash * 33 + (b & 255)) & 4294967295
    return
}

function mf_str(s: string) -> unit {
    let n = s.length()
    let mutable i = 0
    while i < n {
        mf_byte(s[i])
        i = i + 1
    }
    return
}

function mf_num(v: integer) -> unit {
    mf_str(to_string_u32(v))
    return
}

function mf_run(w: integer, h: integer) -> unit {
    mf_str("P4\n")
    mf_num(w)
    mf_str(" ")
    mf_num(h)
    mf_str("\n")
    let mutable byte_acc = 0
    let mutable bit_num = 0
    let mutable y = 0
    while y < h {
        let ci = 2.0 * (y as Float) / (h as Float) - 1.0
        let mutable x = 0
        while x < w {
            let cr = 2.0 * (x as Float) / (w as Float) - 1.5
            let mutable zr = 0.0
            let mutable zi = 0.0
            let mutable tr = 0.0
            let mutable ti = 0.0
            let mutable it = 0
            while it < 50 && tr + ti <= 4.0 {
                zi = 2.0 * zr * zi + ci
                zr = tr - ti + cr
                tr = zr * zr
                ti = zi * zi
                it = it + 1
            }
            byte_acc = (byte_acc << 1) & 255
            if tr + ti <= 4.0 {
                byte_acc = byte_acc | 1
            }
            bit_num = bit_num + 1
            if bit_num == 8 {
                mf_byte(byte_acc)
                byte_acc = 0
                bit_num = 0
            } else if x == w - 1 {
                byte_acc = (byte_acc << (8 - (w % 8))) & 255
                mf_byte(byte_acc)
                byte_acc = 0
                bit_num = 0
            }
            x = x + 1
        }
        y = y + 1
    }
    return
}

function main() -> integer {
    let iterations = 100
    let warmup = (iterations * 2) / 10
    let mutable run = 0
    while run < warmup + iterations {
        mf_run(mf_w, mf_h)
        run = run + 1
    }
    print_checksum(mf_hash)
    return 0
}
