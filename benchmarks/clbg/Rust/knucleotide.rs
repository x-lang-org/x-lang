// CLBG benchmark: k-nucleotide (Rust, single-threaded, standard library only)

use std::collections::HashMap;
use std::fmt::Write as FmtWrite;
use std::io::{self, BufRead, BufReader, Write};

fn base_table() -> [u8; 256] {
    let mut table = [3u8; 256];
    table[b'A' as usize] = 0;
    table[b'a' as usize] = 0;
    table[b'C' as usize] = 1;
    table[b'c' as usize] = 1;
    table[b'G' as usize] = 2;
    table[b'g' as usize] = 2;
    table[b'T' as usize] = 3;
    table[b't' as usize] = 3;
    table
}

fn encode_target(target: &[u8], table: &[u8; 256]) -> u64 {
    let mut key = 0u64;
    for &ch in target {
        key = (key << 2) | table[ch as usize] as u64;
    }
    key
}

fn build_counts(seq: &[u8], k: usize) -> HashMap<u64, u32> {
    let mut counts: HashMap<u64, u32> = HashMap::new();
    let mask: u64 = (1u64 << (2 * k)) - 1;
    let mut key = 0u64;
    for (i, &b) in seq.iter().enumerate() {
        key = ((key << 2) & mask) | b as u64;
        if i + 1 >= k {
            *counts.entry(key).or_insert(0) += 1;
        }
    }
    counts
}

fn frequencies_output(counts: &HashMap<u64, u32>, k: usize, total: usize) -> String {
    let mut entries: Vec<(u64, u32)> = counts.iter().map(|(&key, &count)| (key, count)).collect();
    entries.sort_unstable_by(|a, b| {
        if a.1 != b.1 {
            b.1.cmp(&a.1)
        } else {
            a.0.cmp(&b.0)
        }
    });
    let mut out = String::new();
    let bases = b"ACGT";
    let mut oligo = vec![0u8; k];
    for (key, count) in entries {
        let mut x = key;
        for j in (0..k).rev() {
            oligo[j] = bases[(x & 3) as usize];
            x >>= 2;
        }
        let name = std::str::from_utf8(&oligo).unwrap();
        let pct = 100.0 * count as f64 / (total - k + 1) as f64;
        writeln!(out, "{} {:.3}", name, pct).unwrap();
    }
    out
}

fn main() {
    let table = base_table();
    let stdin = io::stdin();
    let mut reader = BufReader::with_capacity(1 << 20, stdin.lock());
    let mut line: Vec<u8> = Vec::with_capacity(128);
    let mut seq: Vec<u8> = Vec::with_capacity(1 << 20);
    let mut in_three = false;

    loop {
        line.clear();
        let n = reader.read_until(b'\n', &mut line).unwrap();
        if n == 0 {
            break;
        }
        while line.last() == Some(&b'\n') || line.last() == Some(&b'\r') {
            line.pop();
        }
        if line.first() == Some(&b'>') {
            if in_three {
                break;
            }
            if line.starts_with(b">THREE") {
                in_three = true;
            }
            continue;
        }
        if in_three {
            for &ch in &line {
                seq.push(table[ch as usize]);
            }
        }
    }

    let stdout = io::stdout();
    let mut out = io::BufWriter::with_capacity(1 << 16, stdout.lock());
    let mut text = String::new();

    let count1 = build_counts(&seq, 1);
    text.push_str(&frequencies_output(&count1, 1, seq.len()));
    text.push('\n');
    let count2 = build_counts(&seq, 2);
    text.push_str(&frequencies_output(&count2, 2, seq.len()));
    text.push('\n');

    let targets: [&[u8]; 5] = [b"GGT", b"GGTA", b"GGTATT", b"GGTATTTTAATT", b"GGTATTTTAATTTATAGT"];
    let lengths: [usize; 5] = [3, 4, 6, 12, 18];
    for i in 0..5 {
        let counts = build_counts(&seq, lengths[i]);
        let count = counts.get(&encode_target(targets[i], &table)).copied().unwrap_or(0);
        writeln!(text, "{}\t{}", count, std::str::from_utf8(targets[i]).unwrap()).unwrap();
    }
    out.write_all(text.as_bytes()).unwrap();
    out.flush().unwrap();
}
