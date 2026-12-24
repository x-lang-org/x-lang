// CLBG benchmark: pidigits (Rust, single-threaded)
//
// Implements Gibbons' unbounded spigot algorithm (extract(3) / extract(4))
// using the self-contained general arbitrary-precision integers in bigint.rs.

mod bigint;

use bigint::BigInt;
use std::io::{self, BufWriter, Write};

fn extract_digit(multiplier: &BigInt, num: &BigInt, acc: &BigInt, den: &BigInt) -> i64 {
    let numerator = num.mul(multiplier).add(acc);
    let quotient = numerator.div(den);
    quotient.to_i64().unwrap()
}

fn main() {
    let n = std::env::args()
        .nth(1)
        .and_then(|value| value.parse::<usize>().ok())
        .unwrap_or(30);

    let two = BigInt::from_i64(2);
    let three = BigInt::from_i64(3);
    let four = BigInt::from_i64(4);
    let ten = BigInt::from_i64(10);
    let mut acc = BigInt::zero();
    let mut den = BigInt::from_i64(1);
    let mut num = BigInt::from_i64(1);

    let stdout = io::stdout();
    let mut out = BufWriter::with_capacity(1 << 16, stdout.lock());

    let mut i: usize = 0;
    let mut k: i64 = 0;
    while i < n {
        k += 1;
        let k2 = 2 * k + 1;
        let k_big = BigInt::from_i64(k);
        let k2_big = BigInt::from_i64(k2);

        let product = num.mul(&two);
        let sum = acc.add(&product);
        acc = sum.mul(&k2_big);
        den = den.mul(&k2_big);
        num = num.mul(&k_big);

        if num <= acc {
            let d3 = extract_digit(&three, &num, &acc, &den);
            let d4 = extract_digit(&four, &num, &acc, &den);
            if d3 == d4 {
                out.write_all(&[b'0' + d3 as u8]).unwrap();
                i += 1;
                if i % 10 == 0 || i == n {
                    writeln!(out, "\t:{}", i).unwrap();
                }
                let digit_big = BigInt::from_i64(d3);
                let tmp = den.mul(&digit_big);
                let difference = acc.sub(&tmp);
                acc = difference.mul(&ten);
                num = num.mul(&ten);
            }
        }
    }
    out.flush().unwrap();
}
