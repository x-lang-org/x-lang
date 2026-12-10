// Shared LZW encoder/decoder for the LangArena Compress::LZW* tasks (port
// of compress.c from LangArena's C reference, MIT).  The reference keys its
// dictionary by strings; the equivalent prefix-code + next-byte key is used
// here, which produces exactly the same codes and output size.
import helper

let lz_data = array_filled_int(1000010, 0)
let lz_dec = array_filled_int(1000010, 0)
let lz_enc = array_filled_int(40000, 0)
let lz_scratch = array_filled_int(200000, 0)
let lz_keys = array_filled_int(32768, 0)
let lz_vals = array_filled_int(32768, 0)
let lz_pprefix = array_filled_int(40000, 0)
let lz_plast = array_filled_int(40000, 0)
let lz_pfirst = array_filled_int(40000, 0)
let lz_plen = array_filled_int(40000, 0)
let mutable lz_encsize = 0

function lz_generate(n: integer) -> unit {
    let pattern = "ABRACADABRA"
    let mutable i = 0
    while i < n {
        lz_data[i] = pattern[i % 11]
        i = i + 1
    }
    return
}

function lz_encode(n: integer) -> integer {
    let cap = 32768
    let mutable i = 0
    while i < cap {
        lz_keys[i] = -1
        i = i + 1
    }
    let mutable next_code = 256
    let mutable outn = 0
    let mutable cur = lz_data[0]
    let mutable i2 = 1
    while i2 < n {
        let c = lz_data[i2]
        let key = cur * 256 + c
        let mutable slot = (key * 2654435761) & (cap - 1)
        while lz_keys[slot] != -1 && lz_keys[slot] != key {
            slot = (slot + 1) & (cap - 1)
        }
        if lz_keys[slot] == key {
            cur = lz_vals[slot]
        } else {
            lz_enc[outn] = (cur >> 8) & 255
            lz_enc[outn + 1] = cur & 255
            outn = outn + 2
            lz_keys[slot] = key
            lz_vals[slot] = next_code
            next_code = next_code + 1
            cur = c
        }
        i2 = i2 + 1
    }
    lz_enc[outn] = (cur >> 8) & 255
    lz_enc[outn + 1] = cur & 255
    outn = outn + 2
    lz_encsize = outn
    return outn
}

function lz_first(code: integer) -> integer {
    if code < 256 { return code }
    return lz_pfirst[code]
}

function lz_len_of(code: integer) -> integer {
    if code < 256 { return 1 }
    return lz_plen[code]
}

function lz_emit(code: integer, outn: integer) -> integer {
    let mutable c = code
    let mutable l = 0
    while c >= 256 {
        lz_scratch[l] = lz_plast[c]
        l = l + 1
        c = lz_pprefix[c]
    }
    lz_scratch[l] = c
    l = l + 1
    let mutable i = l - 1
    while i >= 0 {
        lz_dec[outn] = lz_scratch[i]
        outn = outn + 1
        i = i - 1
    }
    return outn
}

function lz_decode() -> integer {
    let encsize = lz_encsize
    if encsize < 2 { return 0 }
    let old0 = (lz_enc[0] << 8) | lz_enc[1]
    if old0 < 0 || old0 >= 256 { return 0 }
    let mutable next_code = 256
    let mutable old = old0
    lz_dec[0] = old0
    let mutable outn = 1
    let mutable pos = 2
    while pos + 1 < encsize {
        let new_code = (lz_enc[pos] << 8) | lz_enc[pos + 1]
        pos = pos + 2
        if new_code >= 0 && new_code < next_code {
            outn = lz_emit(new_code, outn)
        } else if new_code == next_code {
            outn = lz_emit(old, outn)
            lz_dec[outn] = lz_first(old)
            outn = outn + 1
        } else {
            return 0
        }
        if new_code == next_code {
            let fb = lz_first(old)
            lz_pprefix[next_code] = old
            lz_plast[next_code] = fb
            lz_pfirst[next_code] = fb
            lz_plen[next_code] = lz_len_of(old) + 1
        } else {
            lz_pprefix[next_code] = old
            lz_plast[next_code] = lz_first(new_code)
            lz_pfirst[next_code] = lz_first(old)
            lz_plen[next_code] = lz_len_of(old) + 1
        }
        next_code = next_code + 1
        old = new_code
    }
    return outn
}
