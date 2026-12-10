// Shared Huffman encoder/decoder for the LangArena Compress::Huff* tasks
// (port of compress.c from LangArena's C reference, MIT).  Each run
// rebuilds the tree from the byte frequencies; the encoded size (and hence
// the checksum) depends only on the optimal weighted code length, which is
// independent of how equal-frequency nodes are ordered.
import helper

let hf_data = array_filled_int(1000010, 0)
let hf_dec = array_filled_int(1000010, 0)
let hf_enc = array_filled_int(400000, 0)
let hf_freq = array_filled_int(256, 0)
let hf_codelen = array_filled_int(256, 0)
let hf_code = array_filled_int(256, 0)
let hf_nfreq = array_filled_int(512, 0)
let hf_nbyte = array_filled_int(512, 0)
let hf_nleaf = array_filled_int(512, 0)
let hf_nleft = array_filled_int(512, 0)
let hf_nright = array_filled_int(512, 0)
let hf_ord = array_filled_int(512, 0)
let mutable hf_ncount = 0
let mutable hf_root = -1
let mutable hf_encbits = 0
let mutable hf_encsize = 0

function hf_generate(n: integer) -> unit {
    let pattern = "ABRACADABRA"
    let mutable i = 0
    while i < n {
        hf_data[i] = pattern[i % 11]
        i = i + 1
    }
    return
}

function hf_count_freq(n: integer) -> unit {
    let mutable i = 0
    while i < 256 {
        hf_freq[i] = 0
        i = i + 1
    }
    i = 0
    while i < n {
        hf_freq[hf_data[i]] = hf_freq[hf_data[i]] + 1
        i = i + 1
    }
    return
}

function hf_new_node(f: integer, b: integer, leaf: integer, l: integer,
                     r: integer) -> integer {
    let id = hf_ncount
    hf_ncount = id + 1
    hf_nfreq[id] = f
    hf_nbyte[id] = b
    hf_nleaf[id] = leaf
    hf_nleft[id] = l
    hf_nright[id] = r
    return id
}

function hf_sort(cnt: integer) -> unit {
    let mutable i = 1
    while i < cnt {
        let v = hf_ord[i]
        let fv = hf_nfreq[v]
        let mutable j = i - 1
        while j >= 0 && (hf_nfreq[hf_ord[j]] > fv ||
                         (hf_nfreq[hf_ord[j]] == fv && hf_ord[j] > v)) {
            hf_ord[j + 1] = hf_ord[j]
            j = j - 1
        }
        hf_ord[j + 1] = v
        i = i + 1
    }
    return
}

function hf_build() -> integer {
    hf_ncount = 0
    let mutable cnt = 0
    let mutable i = 0
    while i < 256 {
        if hf_freq[i] > 0 {
            let id = hf_new_node(hf_freq[i], i, 1, -1, -1)
            hf_ord[cnt] = id
            cnt = cnt + 1
        }
        i = i + 1
    }
    if cnt == 0 { return -1 }
    if cnt == 1 {
        let leaf = hf_ord[0]
        let rf = hf_new_node(0, 0, 1, -1, -1)
        return hf_new_node(hf_nfreq[leaf], 0, 0, leaf, rf)
    }
    hf_sort(cnt)
    while cnt > 1 {
        let l = hf_ord[0]
        let r = hf_ord[1]
        let parent = hf_new_node(hf_nfreq[l] + hf_nfreq[r], 0, 0, l, r)
        hf_ord[0] = parent
        let mutable k = 1
        while k < cnt - 1 {
            hf_ord[k] = hf_ord[k + 1]
            k = k + 1
        }
        cnt = cnt - 1
        hf_sort(cnt)
    }
    return hf_ord[0]
}

function hf_make_codes(node: integer, code: integer, length: integer) -> unit {
    if node < 0 { return }
    if hf_nleaf[node] == 1 {
        let idx = hf_nbyte[node]
        hf_codelen[idx] = length
        hf_code[idx] = code
        return
    }
    hf_make_codes(hf_nleft[node], code << 1, length + 1)
    hf_make_codes(hf_nright[node], (code << 1) | 1, length + 1)
    return
}

function hf_encode(n: integer) -> integer {
    let mutable bits = 0
    let mutable cur = 0
    let mutable bpos = 0
    let mutable outn = 0
    let mutable i = 0
    while i < n {
        let idx = hf_data[i]
        let code = hf_code[idx]
        let len = hf_codelen[idx]
        if len > 0 {
            let mutable j = len - 1
            while j >= 0 {
                if ((code >> j) & 1) != 0 {
                    cur = cur | (1 << (7 - bpos))
                }
                bpos = bpos + 1
                bits = bits + 1
                if bpos == 8 {
                    hf_enc[outn] = cur
                    outn = outn + 1
                    cur = 0
                    bpos = 0
                }
                j = j - 1
            }
        }
        i = i + 1
    }
    if bpos > 0 {
        hf_enc[outn] = cur
        outn = outn + 1
    }
    hf_encbits = bits
    hf_encsize = outn
    return outn
}

function hf_decode(encsize: integer, bitcount: integer) -> integer {
    let mutable outn = 0
    let mutable cur = hf_root
    let mutable bits_processed = 0
    let mutable bi = 0
    while bits_processed < bitcount && bi < encsize {
        let byte_val = hf_enc[bi]
        bi = bi + 1
        let mutable bit_pos = 7
        while bit_pos >= 0 && bits_processed < bitcount {
            let bit = (byte_val >> bit_pos) & 1
            bits_processed = bits_processed + 1
            if bit != 0 { cur = hf_nright[cur] } else { cur = hf_nleft[cur] }
            if cur == -1 {
                bit_pos = -1
            } else {
                if hf_nleaf[cur] == 1 {
                    hf_dec[outn] = hf_nbyte[cur]
                    outn = outn + 1
                    cur = hf_root
                }
                bit_pos = bit_pos - 1
            }
        }
    }
    return outn
}
