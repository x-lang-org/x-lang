// CLBG benchmark: spectral-norm (Rust, single-threaded, standard library only)

fn eval_a(i: usize, j: usize) -> usize {
    ((i + j) * (i + j + 1) / 2 + i + 1) as usize
}

fn mult_av(v: &[f64], out: &mut [f64], n: usize) {
    for i in 0..n {
        let mut sum = 0.0f64;
        for j in 0..n {
            sum += v[j] / (eval_a(i, j) as f64);
        }
        out[i] = sum;
    }
}

fn mult_atv(v: &[f64], out: &mut [f64], n: usize) {
    for i in 0..n {
        let mut sum = 0.0f64;
        for j in 0..n {
            sum += v[j] / (eval_a(j, i) as f64);
        }
        out[i] = sum;
    }
}

fn mult_ata_v(v: &[f64], out: &mut [f64], tmp: &mut [f64], n: usize) {
    mult_av(v, tmp, n);
    mult_atv(tmp, out, n);
}

fn dot(a: &[f64], b: &[f64], n: usize) -> f64 {
    let mut sum = 0.0f64;
    for i in 0..n {
        sum += a[i] * b[i];
    }
    sum
}

fn main() {
    let n: usize = std::env::args()
        .nth(1)
        .and_then(|s| s.parse().ok())
        .unwrap_or(1000);
    let mut u = vec![1.0f64; n];
    let mut v = vec![0.0f64; n];
    let mut tmp = vec![0.0f64; n];
    for _ in 0..10 {
        mult_ata_v(&u, &mut v, &mut tmp, n);
        mult_ata_v(&v, &mut u, &mut tmp, n);
    }
    println!("{:.9}", (dot(&u, &v, n) / dot(&v, &v, n)).sqrt());
}
