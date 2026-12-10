// LangArena: Compress::BWTEncode
// Port of the LangArena C reference (MIT).  The transform runs once per
// warm-up/measured iteration and contributes its output size (always n) to
// the checksum, exactly like the reference benchmark.
import bwt

function main() -> integer {
    let n = 100000
    bw_generate(n)
    let iterations = 30
    let warmup = (iterations * 2) / 10
    let mutable checksum = 0
    let mutable run = 0
    while run < warmup + iterations {
        bw_transform(n)
        checksum = (checksum + n) & 4294967295
        run = run + 1
    }
    print_checksum(checksum)
    return 0
}
