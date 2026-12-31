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

function rotr(x: integer, n: integer) -> integer {
    return ((x >> n) | (x << (32 - n))) & 4294967295
}

function k_constants() -> [integer] {
    return [
        1116352408, 1899447441, 3049323471, 3921009573, 961987163, 1508970993, 2453635748, 2870763221,
        3624381080, 310598401, 607225278, 1426881987, 1925078388, 2162078206, 2614888103, 3248222580,
        3835390401, 4022224774, 264347078, 604807628, 770255983, 1249150122, 1555081692, 1996064986,
        2554220882, 2821834349, 2952996808, 3210313671, 3336571891, 3584528711, 113926993, 338241895,
        666307205, 773529912, 1294757372, 1396182291, 1695183700, 1986661051, 2177026350, 2456956037,
        2730485921, 2820302411, 3259730800, 3345764771, 3516065817, 3600352804, 4094571909, 275423344,
        430227734, 506948616, 659060556, 883997877, 958139571, 1322822218, 1537002063, 1747873779,
        1955562222, 2024104815, 2227730452, 2361852424, 2428436474, 2756734187, 3204031479, 3329325298
    ]
}

function init_h() -> [integer] {
    return [
        1779033703, 3144134277, 1013904242, 2773480762,
        1359893119, 2600822924, 528734635, 1541459225
    ]
}

function sha_block(mutable h: [integer], mutable w: [integer], block: [integer], ks: [integer]) {
    let mutable i = 0
    while i < 16 {
        let o = i * 4
        w[i] = block[o] * 16777216 + block[o + 1] * 65536 + block[o + 2] * 256 + block[o + 3]
        i += 1
    }
    while i < 64 {
        let x15 = w[i - 15]
        let x15r7 = ((x15 >> 7) | (x15 << 25)) & 4294967295
        let x15r18 = ((x15 >> 18) | (x15 << 14)) & 4294967295
        let s0 = x15r7 ^ x15r18 ^ (x15 >> 3)
        let x2 = w[i - 2]
        let x2r17 = ((x2 >> 17) | (x2 << 15)) & 4294967295
        let x2r19 = ((x2 >> 19) | (x2 << 13)) & 4294967295
        let s1 = x2r17 ^ x2r19 ^ (x2 >> 10)
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 4294967295
        i += 1
    }
    let mutable a = h[0]
    let mutable b = h[1]
    let mutable c = h[2]
    let mutable d = h[3]
    let mutable e = h[4]
    let mutable f = h[5]
    let mutable g = h[6]
    let mutable hh = h[7]
    i = 0
    while i < 64 {
        let er6 = ((e >> 6) | (e << 26)) & 4294967295
        let er11 = ((e >> 11) | (e << 21)) & 4294967295
        let er25 = ((e >> 25) | (e << 7)) & 4294967295
        let s1 = er6 ^ er11 ^ er25
        let ne = e ^ 4294967295
        let ch = (e & f) ^ (ne & g)
        let t1 = (hh + s1 + ch + ks[i] + w[i]) & 4294967295
        let ar2 = ((a >> 2) | (a << 30)) & 4294967295
        let ar13 = ((a >> 13) | (a << 19)) & 4294967295
        let ar22 = ((a >> 22) | (a << 10)) & 4294967295
        let s0 = ar2 ^ ar13 ^ ar22
        let maj = (a & b) ^ (a & c) ^ (b & c)
        let t2 = (s0 + maj) & 4294967295
        hh = g
        g = f
        f = e
        e = (d + t1) & 4294967295
        d = c
        c = b
        b = a
        a = (t1 + t2) & 4294967295
        i += 1
    }
    h[0] = (h[0] + a) & 4294967295
    h[1] = (h[1] + b) & 4294967295
    h[2] = (h[2] + c) & 4294967295
    h[3] = (h[3] + d) & 4294967295
    h[4] = (h[4] + e) & 4294967295
    h[5] = (h[5] + f) & 4294967295
    h[6] = (h[6] + g) & 4294967295
    h[7] = (h[7] + hh) & 4294967295
}

function main() {
    let n = 67108864
    let b = zero_bytes(n)
    let mutable i = 0
    while i < n {
        bytes.set(b, i, (i * 31 + 17) & 255)
        i += 4096
    }
    let h = init_h()
    let ks = k_constants()
    let mutable w: [integer] = []
    let mutable block: [integer] = []
    i = 0
    while i < 64 {
        w.push(0)
        block.push(0)
        i += 1
    }
    let mutable off = 0
    while off < n {
        i = 0
        while i < 64 {
            block[i] = bytes.at(b, off + i)
            i += 1
        }
        sha_block(h, w, block, ks)
        off += 64
    }
    i = 0
    while i < 64 {
        block[i] = 0
        i += 1
    }
    block[0] = 128
    block[60] = 32
    sha_block(h, w, block, ks)
    let mutable out = new_string_builder()
    let hexc = "0123456789abcdef"
    i = 0
    while i < 8 {
        let v = h[i]
        let mutable sh = 28
        while sh >= 0 {
            let nib = (v >> sh) & 15
            out.append_char(hexc[nib])
            sh -= 4
        }
        i += 1
    }
    print(out.to_string())
}
