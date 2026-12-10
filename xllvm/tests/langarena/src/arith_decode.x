// LangArena: Compress::ArithDecode
// Prepare encodes the buffer once; every warm-up/measured iteration decodes
// it (the symbol count comes from the saved frequencies) and adds the decoded
// size.  A byte-identical final decode adds 100000 once.
import arith

function main() -> integer {
    let n = 100005
    ar_generate(n)
    ar_count_freq(n)
    let encsz = ar_encode(n)
    let iterations = 350
    let warmup = (iterations * 2) / 10
    let mutable checksum = 0
    let mutable run = 0
    while run < warmup + iterations {
        let dsz = ar_decode()
        checksum = (checksum + dsz) & 4294967295
        run = run + 1
    }
    let mutable eq = 1
    let mutable i = 0
    while i < n {
        if ar_dec[i] != ar_data[i] { eq = 0 }
        i = i + 1
    }
    if eq == 1 { checksum = (checksum + 100000) & 4294967295 }
    print_checksum(checksum)
    return 0
}
