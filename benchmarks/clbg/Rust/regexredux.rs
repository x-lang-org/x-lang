// CLBG benchmark: regex-redux (Rust, single-threaded)
//
// Uses the self-contained general byte-oriented regex engine in
// regex_engine.rs for pattern compilation, counting and replacement.

mod regex_engine;

use std::io::{self, Read, Write};

fn main() {
    let mut raw = Vec::new();
    io::stdin().read_to_end(&mut raw).unwrap();
    let raw_length = raw.len();

    let mut sequence = regex_engine::replace_all(b">[^\n]*\n|\n", &raw, b"");
    let sequence_length = sequence.len();

    let patterns: [&str; 9] = [
        "agggtaaa|tttaccct",
        "[cgt]gggtaaa|tttaccc[acg]",
        "a[act]ggtaaa|tttacc[agt]t",
        "ag[act]gtaaa|tttac[agt]ct",
        "agg[act]taaa|ttta[agt]cct",
        "aggg[acg]aaa|ttt[cgt]ccct",
        "agggt[cgt]aa|tt[acg]accct",
        "agggta[cgt]a|t[acg]taccct",
        "agggtaa[cgt]|[acg]ttaccct",
    ];
    let steps: [(&str, &str); 5] = [
        ("tHa[Nt]", "<4>"),
        ("aND|caN|Ha[DS]|WaS", "<3>"),
        ("a[NSt]|BY", "<2>"),
        ("<[^>]*>", "|"),
        (r"\|[^|][^|]*\|", "-"),
    ];

    let stdout = io::stdout();
    let mut out = io::BufWriter::with_capacity(1 << 16, stdout.lock());

    for pattern in patterns {
        let count = regex_engine::count_matches(pattern.as_bytes(), &sequence);
        writeln!(out, "{} {}", pattern, count).unwrap();
    }

    for (pattern, replacement) in steps {
        let next = regex_engine::replace_all(
            pattern.as_bytes(),
            &sequence,
            replacement.as_bytes(),
        );
        sequence = next;
    }

    writeln!(out, "\n{}\n{}\n{}", raw_length, sequence_length, sequence.len()).unwrap();
}
