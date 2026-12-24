// CLBG benchmark: reverse-complement (Rust, single-threaded, standard library only)

use std::io::{self, BufRead, BufWriter, Write};

fn complement_table() -> [u8; 256] {
    let mut table = [0u8; 256];
    for i in 0..256 {
        table[i] = i as u8;
    }
    let from = b"ACGTUMRWSYKVHDBNacgtumrwsykvhdbn";
    let to = b"TGCAAKYWSRMBDHVNTGCAAKYWSRMBDHVN";
    for i in 0..from.len() {
        table[from[i] as usize] = to[i];
    }
    table
}

fn write_sequence<W: Write>(out: &mut W, seq: &[u8], table: &[u8; 256]) {
    let mut buf: Vec<u8> = Vec::with_capacity(1 << 16);
    let mut i = seq.len();
    while i > 0 {
        let mut col = 0;
        while i > 0 && col < 60 {
            i -= 1;
            buf.push(table[seq[i] as usize]);
            col += 1;
        }
        buf.push(b'\n');
        if buf.len() >= (1 << 16) - 64 {
            out.write_all(&buf).unwrap();
            buf.clear();
        }
    }
    if !buf.is_empty() {
        out.write_all(&buf).unwrap();
    }
}

fn main() {
    let table = complement_table();
    let stdin = io::stdin();
    let mut reader = stdin.lock();
    let stdout = io::stdout();
    let mut out = BufWriter::with_capacity(1 << 20, stdout.lock());

    let mut line: Vec<u8> = Vec::with_capacity(128);
    let mut seq: Vec<u8> = Vec::with_capacity(1 << 20);
    let mut have_seq = false;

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
            if have_seq {
                write_sequence(&mut out, &seq, &table);
                seq.clear();
            }
            out.write_all(&line).unwrap();
            out.write_all(b"\n").unwrap();
            have_seq = true;
        } else if have_seq {
            seq.extend_from_slice(&line);
        }
    }
    if have_seq {
        write_sequence(&mut out, &seq, &table);
    }
    out.flush().unwrap();
}
