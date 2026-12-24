// CLBG benchmark: fannkuch-redux (Rust, single-threaded, standard library only)

fn fannkuch(n: usize) -> (i64, i64) {
    let mut perm = vec![0i32; n];
    let mut perm1: Vec<i32> = (0..n as i32).collect();
    let mut count = vec![0i32; n];
    let mut max_flips_count = 0i64;
    let mut perm_count = 0i64;
    let mut checksum = 0i64;
    let mut r = n;

    loop {
        while r != 1 {
            count[r - 1] = r as i32;
            r -= 1;
        }
        perm.copy_from_slice(&perm1);
        let mut flips_count = 0i64;
        let mut k = perm[0];
        while k != 0 {
            let k2 = ((k + 1) >> 1) as usize;
            for i in 0..k2 {
                let (a, b) = (i, k as usize - i);
                if a < b {
                    perm.swap(a, b);
                }
            }
            flips_count += 1;
            k = perm[0];
        }
        if flips_count > max_flips_count {
            max_flips_count = flips_count;
        }
        if perm_count % 2 == 0 {
            checksum += flips_count;
        } else {
            checksum -= flips_count;
        }

        loop {
            if r == n {
                return (checksum, max_flips_count);
            }
            let perm0 = perm1[0];
            for i in 0..r {
                perm1[i] = perm1[i + 1];
            }
            perm1[r] = perm0;
            count[r] -= 1;
            if count[r] > 0 {
                break;
            }
            r += 1;
        }
        perm_count += 1;
    }
}

fn main() {
    let n: usize = std::env::args()
        .nth(1)
        .and_then(|s| s.parse().ok())
        .unwrap_or(10);
    let (checksum, max_flips) = fannkuch(n);
    println!("{}", checksum);
    println!("Pfannkuchen({}) = {}", n, max_flips);
}
