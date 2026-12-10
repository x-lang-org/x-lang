// LangArena: Compress::BWTDecode
// The reference generates and transforms the buffer once in prepare, then
// each warm-up/measured iteration inverts the transform and adds the decoded
// size to the checksum.  A byte-identical final decode adds 100000 once.
import bwt

function main() -> integer {
    let n = 1000001
    bw_generate(n)
    bw_transform(n)
    let iterations = 180
    let warmup = (iterations * 2) / 10
    let mutable checksum = 0
    let mutable run = 0
    while run < warmup + iterations {
        bw_inverse(n)
        checksum = (checksum + n) & 4294967295
        run = run + 1
    }
    let mutable eq = 1
    let mutable i = 0
    while i < n {
        if bw_dec[i] != bw_in[i] { eq = 0 }
        i = i + 1
    }
    if eq == 1 { checksum = (checksum + 100000) & 4294967295 }
    print_checksum(checksum)
    return 0
}
