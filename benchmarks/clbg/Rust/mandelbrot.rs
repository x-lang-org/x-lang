// CLBG benchmark: mandelbrot (Rust, single-threaded, standard library only)

use std::io::{BufWriter, Write};

fn main() {
    let n: i32 = std::env::args()
        .nth(1)
        .and_then(|s| s.parse().ok())
        .unwrap_or(2000);
    let w = n;
    let h = n;
    let max_iter = 50;
    let limit2 = 4.0f64;

    let stdout = std::io::stdout();
    let mut out = BufWriter::with_capacity(1 << 16, stdout.lock());
    write!(out, "P4\n{} {}\n", w, h).unwrap();

    let mut bit_num = 0;
    let mut byte_acc: u8 = 0;
    for y in 0..h {
        let ci = 2.0 * (y as f64) / (h as f64) - 1.0;
        for x in 0..w {
            let cr = 2.0 * (x as f64) / (w as f64) - 1.5;
            let mut zr = 0.0f64;
            let mut zi = 0.0f64;
            let mut tr = 0.0f64;
            let mut ti = 0.0f64;
            let mut i = 0;
            while i < max_iter && tr + ti <= limit2 {
                zi = 2.0 * zr * zi + ci;
                zr = tr - ti + cr;
                tr = zr * zr;
                ti = zi * zi;
                i += 1;
            }
            byte_acc <<= 1;
            if tr + ti <= limit2 {
                byte_acc |= 1;
            }
            bit_num += 1;
            if bit_num == 8 {
                out.write_all(&[byte_acc]).unwrap();
                byte_acc = 0;
                bit_num = 0;
            } else if x == w - 1 {
                byte_acc <<= 8 - (w % 8);
                out.write_all(&[byte_acc]).unwrap();
                byte_acc = 0;
                bit_num = 0;
            }
        }
    }
    out.flush().unwrap();
}
