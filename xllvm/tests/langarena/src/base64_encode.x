// LangArena: Base64::Encode (port of the LangArena C reference, MIT).
// Input is 500,000 'a' bytes; each of 6,000 runs (1,000 warm-up) encodes
// the whole buffer and accumulates the encoded length.  The checksum is
// djb2 over "encode aaaa... to YWFh...: <result>".
import helper

let be_size = 500000
let be_in = array_filled_int(500000, 0)
let be_out = array_filled_int(666700, 0)
let be_alpha = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

function be_encode(src: [integer], srclen: integer, dst: [integer]) -> integer {
    let mutable i = 0
    let mutable o = 0
    while i < srclen {
        let b0 = src[i]
        let mutable b1 = 0
        let mutable b2 = 0
        if i + 1 < srclen { b1 = src[i + 1] }
        if i + 2 < srclen { b2 = src[i + 2] }
        dst[o] = be_alpha[b0 >> 2]
        dst[o + 1] = be_alpha[((b0 & 3) << 4) | (b1 >> 4)]
        if i + 2 < srclen {
            dst[o + 2] = be_alpha[((b1 & 15) << 2) | (b2 >> 6)]
        } else {
            dst[o + 2] = 61
        }
        if i + 1 < srclen {
            dst[o + 3] = be_alpha[b2 & 63]
        } else {
            dst[o + 3] = 61
        }
        o = o + 4
        i = i + 3
    }
    return o
}

function be_preview(buf: [integer], len: integer) -> string {
    if len > 4 {
        return be_char(buf[0]) + be_char(buf[1]) + be_char(buf[2]) + be_char(buf[3]) + "..."
    }
    let mutable s = ""
    let mutable i = 0
    while i < len {
        s = s + be_char(buf[i])
        i = i + 1
    }
    return s
}

function be_char(c: integer) -> string {
    if c >= 65 && c <= 90 { return be_alpha.substring(c - 65, c - 64) }
    if c >= 97 && c <= 122 { return be_alpha.substring(c - 97 + 26, c - 97 + 27) }
    if c >= 48 && c <= 57 { return be_alpha.substring(c - 48 + 52, c - 48 + 53) }
    if c == 43 { return "+" }
    if c == 47 { return "/" }
    return "="
}

function main() -> integer {
    let mutable i = 0
    while i < be_size {
        be_in[i] = 97
        i = i + 1
    }
    let iterations = 5000
    let warmup = (iterations * 2) / 10
    let mutable result = 0
    let mutable run = 0
    while run < warmup + iterations {
        let n = be_encode(be_in, be_size, be_out)
        result = (result + n) & 4294967295
        run = run + 1
    }
    let text = "encode " + be_preview(be_in, be_size) + " to " +
               be_preview(be_out, 666668) + ": " + to_string_u32(result)
    print_checksum(checksum_string(text))
    return 0
}
