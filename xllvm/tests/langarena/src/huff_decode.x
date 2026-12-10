// LangArena: Compress::HuffDecode
// Prepare encodes the buffer once; every warm-up/measured iteration rebuilds
// the tree from the saved frequencies, decodes, and adds the decoded size.
// A byte-identical final decode adds 100000 once.
import huffman

function main() -> integer {
    let n = 1000003
    hf_generate(n)
    hf_count_freq(n)
    hf_root = hf_build()
    hf_make_codes(hf_root, 0, 0)
    let encsz = hf_encode(n)
    let bitcnt = hf_encbits
    let iterations = 350
    let warmup = (iterations * 2) / 10
    let mutable checksum = 0
    let mutable run = 0
    while run < warmup + iterations {
        hf_root = hf_build()
        let dsz = hf_decode(encsz, bitcnt)
        checksum = (checksum + dsz) & 4294967295
        run = run + 1
    }
    let mutable eq = 1
    let mutable i = 0
    while i < n {
        if hf_dec[i] != hf_data[i] { eq = 0 }
        i = i + 1
    }
    if eq == 1 { checksum = (checksum + 100000) & 4294967295 }
    print_checksum(checksum)
    return 0
}
