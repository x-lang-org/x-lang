// LangArena: Base64::Decode (port of the LangArena C reference, MIT).
// The input is the 666,668-char base64 encoding of 500,000 'a' bytes;
// each of 4,800 runs decodes it and accumulates the decoded length.
import helper

let bd_enc_len = 666668
let bd_enc = array_filled_int(666700, 0)
let bd_out = array_filled_int(500000, 0)
let bd_alpha = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

function bd_val(c: integer) -> integer {
    if c >= 65 && c <= 90 { return c - 65 }
    if c >= 97 && c <= 122 { return c - 97 + 26 }
    if c >= 48 && c <= 57 { return c - 48 + 52 }
    if c == 43 { return 62 }
    if c == 47 { return 63 }
    return -1
}

function bd_decode(src: [integer], srclen: integer, dst: [integer]) -> integer {
    let mutable i = 0
    let mutable o = 0
    while i + 3 < srclen {
        let c0 = bd_val(src[i])
        let c1 = bd_val(src[i + 1])
        let c2 = bd_val(src[i + 2])
        let c3 = bd_val(src[i + 3])
        if c0 < 0 || c1 < 0 { return o }
        dst[o] = (c0 << 2) | (c1 >> 4)
        let mutable produced = 1
        if c2 >= 0 {
            dst[o + 1] = ((c1 & 15) << 4) | (c2 >> 2)
            produced = 2
            if c3 >= 0 {
                dst[o + 2] = ((c2 & 3) << 6) | c3
                produced = 3
            }
        }
        o = o + produced
        i = i + 4
    }
    return o
}

function bd_preview(buf: [integer], len: integer) -> string {
    if len > 4 {
        return bd_char(buf[0]) + bd_char(buf[1]) + bd_char(buf[2]) + bd_char(buf[3]) + "..."
    }
    let mutable s = ""
    let mutable i = 0
    while i < len {
        s = s + bd_char(buf[i])
        i = i + 1
    }
    return s
}

function bd_char(c: integer) -> string {
    if c >= 65 && c <= 90 { return bd_alpha.substring(c - 65, c - 64) }
    if c >= 97 && c <= 122 { return bd_alpha.substring(c - 97 + 26, c - 97 + 27) }
    if c >= 48 && c <= 57 { return bd_alpha.substring(c - 48 + 52, c - 48 + 53) }
    if c == 43 { return "+" }
    if c == 47 { return "/" }
    return "="
}

function main() -> integer {
    let mutable i = 0
    while i < bd_enc_len {
        bd_enc[i] = 97
        i = i + 1
    }
    // Build the actual encoding of 500,000 'a' bytes so the decoder input
    // is real data ("YWFh..." repeated, with '=' padding).
    let mutable o = 0
    let mutable k = 0
    while k < 500000 {
        bd_enc[o] = 89
        bd_enc[o + 1] = 87
        bd_enc[o + 2] = 70
        bd_enc[o + 3] = 104
        o = o + 4
        k = k + 3
    }
    bd_enc[666664] = 89
    bd_enc[666665] = 87
    bd_enc[666666] = 70
    bd_enc[666667] = 104
    // The final quantum of two input bytes encodes as "YWE="; fix it.
    bd_enc[666664] = 89
    bd_enc[666665] = 87
    bd_enc[666666] = 69
    bd_enc[666667] = 61
    let iterations = 4000
    let warmup = (iterations * 2) / 10
    let mutable result = 0
    let mutable run = 0
    while run < warmup + iterations {
        let n = bd_decode(bd_enc, bd_enc_len, bd_out)
        result = (result + n) & 4294967295
        run = run + 1
    }
    let text = "decode " + bd_preview(bd_enc, bd_enc_len) + " to " +
               bd_preview(bd_out, 500000) + ": " + to_string_u32(result)
    print_checksum(checksum_string(text))
    return 0
}
