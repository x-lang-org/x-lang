// hash/crc32 acceptance test.
//
// Every checksum below is an externally published value, so the test pins
// the implementation to the published CRC-32 standards rather than to itself:
//
//   IEEE      "123456789" -> CBF43926  ("check" value of CRC-32/ISO-HDLC)
//   Castagnoli"123456789" -> E3069283  (CRC-32C, iSCSI/ext4)
//   Koopman   "123456789" -> 2D3DD0AE  (CRC-32K)
//
// The remaining rows are the Incremental and Table checks from Go's own
// crc32_test.go, re-derived through this API: empty input, one byte, the
// all-zeros / all-ones patterns, and writing in pieces must equal writing the
// concatenation at once.

import std.hash.crc32
import std.strconv

function digits() -> [integer] {
    let d: [integer] = []
    let i = 0
    while i < 9 {
        d.push(49 + i)
        i = i + 1
    }
    return d
}

function tail(d: [integer], from: integer) -> [integer] {
    let r: [integer] = []
    let i = from
    while i < d.length() {
        r.push(d[i])
        i = i + 1
    }
    return r
}

function bytes_of(value: integer, count: integer) -> [integer] {
    let b: [integer] = []
    let i = 0
    while i < count {
        b.push(value)
        i = i + 1
    }
    return b
}

function hex32(v: integer) -> string {
    let s = strconv.format_uint(v, 16)
    while string_length(s) < 8 {
        s = "0" + s
    }
    return s
}

function main() -> integer {
    let d = digits()

    println("ieee " + hex32(crc32.checksum_ieee(d, 9)))
    println("castagnoli " + hex32(crc32.checksum(d, 9, crc32.make_table(crc32.Castagnoli))))
    println("koopman " + hex32(crc32.checksum(d, 9, crc32.make_table(crc32.Koopman))))

    let empty: [integer] = []
    println("empty " + hex32(crc32.checksum_ieee(empty, 0)))

    let zero = bytes_of(0, 32)
    println("zeros32 " + hex32(crc32.checksum_ieee(zero, 32)))

    let ff = bytes_of(255, 32)
    println("ones32 " + hex32(crc32.checksum_ieee(ff, 32)))

    // Incremental: the first 4 bytes then the last 5 must equal one
    // 9-byte pass.  The API has no offset (Go passes p[off:]), so the tail is
    // materialised as its own array.
    let h = crc32.new_ieee()
    println("w4 " + strconv.itoa(h.write(d, 4)))
    let first = h.sum32()
    println("crc4 " + hex32(first))
    println("w5 " + strconv.itoa(h.write(tail(d, 4), 5)))
    println("crc9 " + hex32(h.sum32()))

    // Sum appends four big-endian bytes and leaves the state alone.
    let out: [integer] = []
    out = h.sum(out)
    println("sum_len " + strconv.itoa(out.length()))
    println("sum_be " + strconv.itoa(out[0]) + " " + strconv.itoa(out[1]) + " "
            + strconv.itoa(out[2]) + " " + strconv.itoa(out[3]))

    h.reset()
    println("reset " + hex32(h.sum32()))
    println("size " + strconv.itoa(h.size()) + " " + strconv.itoa(h.block_size()))

    // New(poly) and NewIEEE agree.
    let a = crc32.new_digest(crc32.IEEE)
    let b = crc32.new_ieee()
    a.write(d, 9)
    b.write(d, 9)
    println("new_eq " + hex32(a.sum32()) + " " + hex32(b.sum32()))
    return 0
}
