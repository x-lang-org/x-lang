import bytes

function zero_bytes(n: integer) -> Bytes {
    let mutable chunk = "\0"
    let mutable size = 1
    while size < n {
        chunk = chunk + chunk
        size = size * 2
    }
    return bytes.from_string(chunk[from 0 until n])
}

function enc_val(v: integer) -> integer {
    if v < 26 then { return 65 + v }
    if v < 52 then { return 97 + v - 26 }
    if v < 62 then { return 48 + v - 52 }
    if v == 62 then { return 43 }
    return 47
}

function dec_val(c: integer) -> integer {
    if c >= 65 and c <= 90 then { return c - 65 }
    if c >= 97 and c <= 122 then { return c - 97 + 26 }
    if c >= 48 and c <= 57 then { return c - 48 + 52 }
    if c == 43 then { return 62 }
    if c == 47 then { return 63 }
    return -1
}

function main() {
    let n = 33554432
    let b = zero_bytes(n)
    let mutable i = 0
    while i < n {
        bytes.set(b, i, (i * 13 + 5) & 255)
        i += 4096
    }
    let enc_len = ((n + 2) / 3) * 4
    let enc = zero_bytes(enc_len)
    let mutable o = 0
    i = 0
    while i < n {
        let b0 = bytes.at(b, i)
        let mutable b1 = 0
        let mutable b2 = 0
        let mutable have1 = false
        let mutable have2 = false
        if i + 1 < n then { have1 = true; b1 = bytes.at(b, i + 1) }
        if i + 2 < n then { have2 = true; b2 = bytes.at(b, i + 2) }
        let v = b0 * 65536 + b1 * 256 + b2
        bytes.set(enc, o, enc_val((v >> 18) & 63))
        bytes.set(enc, o + 1, enc_val((v >> 12) & 63))
        if have1 then { bytes.set(enc, o + 2, enc_val((v >> 6) & 63)) } else { bytes.set(enc, o + 2, 61) }
        if have2 then { bytes.set(enc, o + 3, enc_val(v & 63)) } else { bytes.set(enc, o + 3, 61) }
        o += 4
        i += 3
    }
    let dec = zero_bytes(n)
    let mutable d = 0
    let mutable e = 0
    while e < enc_len {
        let v0 = dec_val(bytes.at(enc, e))
        let v1 = dec_val(bytes.at(enc, e + 1))
        let c2 = bytes.at(enc, e + 2)
        let c3 = bytes.at(enc, e + 3)
        let mutable v2 = -1
        let mutable v3 = -1
        if c2 != 61 then { v2 = dec_val(c2) }
        if c3 != 61 then { v3 = dec_val(c3) }
        if v0 < 0 or v1 < 0 then { print(-1); return }
        let mutable x2 = 0
        let mutable x3 = 0
        if v2 >= 0 then { x2 = v2 }
        if v3 >= 0 then { x3 = v3 }
        let v = v0 * 262144 + v1 * 4096 + x2 * 64 + x3
        bytes.set(dec, d, (v >> 16) & 255)
        d += 1
        if v2 >= 0 then {
            bytes.set(dec, d, (v >> 8) & 255)
            d += 1
        }
        if v3 >= 0 then {
            bytes.set(dec, d, v & 255)
            d += 1
        }
        e += 4
    }
    if d != n then { print(-2); return }
    let mutable sum = d
    let mutable j = 0
    while j < d {
        sum += bytes.at(dec, j)
        j += 4096
    }
    print(sum)
}
