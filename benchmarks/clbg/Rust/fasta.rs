// CLBG benchmark: fasta (Rust, single-threaded, standard library only)

use std::io::{BufWriter, Write};

const IM: i64 = 139968;
const IA: i64 = 3877;
const IC: i64 = 29573;
const LINE_LENGTH: usize = 60;

struct Rng {
    last: i64,
}

impl Rng {
    fn new() -> Self {
        Rng { last: 42 }
    }

    fn gen_random(&mut self, max: f64) -> f64 {
        self.last = (self.last * IA + IC) % IM;
        max * (self.last as f64) / (IM as f64)
    }
}

struct AminoAcid {
    c: u8,
    p: f64,
}

fn make_cumulative(genelist: &mut [AminoAcid]) {
    let mut cp = 0.0f64;
    for a in genelist.iter_mut() {
        cp += a.p;
        a.p = cp;
    }
}

fn select_random(genelist: &[AminoAcid], rng: &mut Rng) -> u8 {
    let r = rng.gen_random(1.0);
    if r < genelist[0].p {
        return genelist[0].c;
    }
    let mut lo = 0usize;
    let mut hi = genelist.len() - 1;
    while hi > lo + 1 {
        let i = (hi + lo) / 2;
        if r < genelist[i].p {
            hi = i;
        } else {
            lo = i;
        }
    }
    genelist[hi].c
}

fn make_random_fasta<W: Write>(
    id: &str,
    desc: &str,
    genelist: &[AminoAcid],
    n: usize,
    rng: &mut Rng,
    out: &mut W,
) {
    writeln!(out, ">{} {}", id, desc).unwrap();
    let mut todo = n;
    let mut line = [0u8; LINE_LENGTH];
    while todo > 0 {
        let m = if todo < LINE_LENGTH { todo } else { LINE_LENGTH };
        for i in 0..m {
            line[i] = select_random(genelist, rng);
        }
        out.write_all(&line[..m]).unwrap();
        out.write_all(b"\n").unwrap();
        todo -= LINE_LENGTH.min(todo);
    }
}

fn make_repeat_fasta<W: Write>(id: &str, desc: &str, s: &[u8], n: usize, out: &mut W) {
    writeln!(out, ">{} {}", id, desc).unwrap();
    let mut line = [0u8; LINE_LENGTH];
    let mut pos = 0usize;
    let mut produced = 0usize;
    while produced < n {
        let m = if n - produced < LINE_LENGTH {
            n - produced
        } else {
            LINE_LENGTH
        };
        for i in 0..m {
            line[i] = s[pos];
            pos += 1;
            if pos == s.len() {
                pos = 0;
            }
        }
        out.write_all(&line[..m]).unwrap();
        out.write_all(b"\n").unwrap();
        produced += m;
    }
}

const ALU: &[u8] = b"GGCCGGGCGCGGTGGCTCACGCCTGTAATCCCAGCACTTTGGGAGGCCGAGGCGGGCGGATCACCTGAGGTCAGGAGTTCGAGACCAGCCTGGCCAACATGGTGAAACCCCGTCTCTACTAAAAATACAAAAATTAGCCGGGCGTGGTGGCGCGCGCCTGTAATCCCAGCTACTCGGGAGGCTGAGGCAGGAGAATCGCTTGAACCCGGGAGGCGGAGGTTGCAGTGAGCCGAGATCGCGCCACTGCACTCCAGCCTGGGCGACAGAGCGAGACTCCGTCTCAAAAA";

fn main() {
    let n: usize = std::env::args()
        .nth(1)
        .and_then(|s| s.parse().ok())
        .unwrap_or(1000000);

    let mut iub = vec![
        AminoAcid { c: b'a', p: 0.27 },
        AminoAcid { c: b'c', p: 0.12 },
        AminoAcid { c: b'g', p: 0.12 },
        AminoAcid { c: b't', p: 0.27 },
        AminoAcid { c: b'B', p: 0.02 },
        AminoAcid { c: b'D', p: 0.02 },
        AminoAcid { c: b'H', p: 0.02 },
        AminoAcid { c: b'K', p: 0.02 },
        AminoAcid { c: b'M', p: 0.02 },
        AminoAcid { c: b'N', p: 0.02 },
        AminoAcid { c: b'R', p: 0.02 },
        AminoAcid { c: b'S', p: 0.02 },
        AminoAcid { c: b'V', p: 0.02 },
        AminoAcid { c: b'W', p: 0.02 },
        AminoAcid { c: b'Y', p: 0.02 },
    ];
    let mut homo = vec![
        AminoAcid { c: b'a', p: 0.3029549426680 },
        AminoAcid { c: b'c', p: 0.1979883004921 },
        AminoAcid { c: b'g', p: 0.1975473066391 },
        AminoAcid { c: b't', p: 0.3015094502008 },
    ];
    make_cumulative(&mut iub);
    make_cumulative(&mut homo);

    let stdout = std::io::stdout();
    let mut out = BufWriter::with_capacity(1 << 16, stdout.lock());
    let mut rng = Rng::new();
    make_repeat_fasta("ONE", "Homo sapiens alu", ALU, n * 2, &mut out);
    make_random_fasta("TWO", "IUB ambiguity codes", &iub, n * 3, &mut rng, &mut out);
    make_random_fasta("THREE", "Homo sapiens frequency", &homo, n * 5, &mut rng, &mut out);
    out.flush().unwrap();
}
