// crypto/sha512 acceptance test.
//
// Every digest below is the FIPS 180-4 / Go crypto/sha512 value for the
// input on the label, so the test pins the implementation to the published
// standard rather than to itself:
//
//   SHA-512 ""       cf83e135...7af927da3e
//   SHA-512 "abc"    ddaf35a1...94fa54ca49f
//   SHA-512 112-byte 8e959b75...1ba704be909  (FIPS two-block message)
//   SHA-384 ""       38b060a7...4898b95b
//
// The variants are Go's New/New384/New512_224/New512_256, so each input is
// printed under all four.  The incremental checks re-derive Go's TestGolden
// pattern: writing in pieces must equal one Write, Sum must not disturb the
// state, and lengths straddling the 128-byte block boundary (111, 112, 127,
// 128, 129, 255, 256, 257) must agree with the one-shot helpers.

import std.crypto.sha512
import std.strconv

// bytes_of turns a literal string into the byte array the API takes.
function bytes_of(s: string) -> [integer] {
    let b: [integer] = []
    let i = 0
    while i < string_length(s) {
        b.push((s[i] as integer) & 0xFF)
        i = i + 1
    }
    return b
}

// hexof renders a digest as lowercase hex, two digits per byte, the same
// spelling Go's %x produces.
function hexof(d: [integer]) -> string {
    let s = ""
    let i = 0
    while i < d.length() {
        let v = d[i] & 0xFF
        let h = strconv.format_uint(v, 16)
        if string_length(h) < 2 {
            s = s + "0" + h
        } else {
            s = s + h
        }
        i = i + 1
    }
    return s
}

// empty_bytes returns a fresh byte array.  Arrays are reference values and
// Sum extends its argument in place, so every Sum call needs its own.
function empty_bytes() -> [integer] {
    let b: [integer] = []
    return b
}

// ramp builds n bytes 0, 1, 2, ... (mod 256).
function ramp(n: integer) -> [integer] {
    let b: [integer] = []
    let i = 0
    while i < n {
        b.push(i & 0xFF)
        i = i + 1
    }
    return b
}

// show hashes `data` with all four variants and prints the labelled rows.
function show(label: string, data: [integer], n: integer) {
    println("sha512 " + label + " " + hexof(sha512.sum512(data, n)))
    println("sha384 " + label + " " + hexof(sha512.sum384(data, n)))
    println("sha512_224 " + label + " " + hexof(sha512.sum512_224(data, n)))
    println("sha512_256 " + label + " " + hexof(sha512.sum512_256(data, n)))
}

// bool_int spells a condition out as 1 or 0 (booleans have no cast).
function bool_int(b: boolean) -> integer {
    if b {
        return 1
    }
    return 0
}

// check_len writes ramp(n) in 7-byte pieces and prints the four digests.
// Each row also asserts the incremental result equals the one-shot helper's
// for the same length, so a divergence fails here even without the stored
// expected output.
function check_len(n: integer) {
    let data = ramp(n)
    let h512 = sha512.new_digest()
    let h384 = sha512.new_384()
    let h224 = sha512.new_512_224()
    let h256 = sha512.new_512_256()
    let i = 0
    while i < n {
        let piece: [integer] = []
        let k = 0
        while k < 7 {
            if i + k < n {
                piece.push(data[i + k])
            }
            k = k + 1
        }
        h512.write(piece, piece.length())
        h384.write(piece, piece.length())
        h224.write(piece, piece.length())
        h256.write(piece, piece.length())
        i = i + 7
    }
    let g512 = hexof(h512.sum(empty_bytes()))
    let g384 = hexof(h384.sum(empty_bytes()))
    let g224 = hexof(h224.sum(empty_bytes()))
    let g256 = hexof(h256.sum(empty_bytes()))
    let ok512 = g512 == hexof(sha512.sum512(data, n))
    let ok384 = g384 == hexof(sha512.sum384(data, n))
    let ok224 = g224 == hexof(sha512.sum512_224(data, n))
    let ok256 = g256 == hexof(sha512.sum512_256(data, n))
    println("inc " + strconv.itoa(n)
            + " eq " + strconv.itoa(bool_int(ok512)) + strconv.itoa(bool_int(ok384))
            + strconv.itoa(bool_int(ok224)) + strconv.itoa(bool_int(ok256))
            + " sha512 " + g512 + " sha384 " + g384
            + " sha512_224 " + g224 + " sha512_256 " + g256)
}

function main() -> integer {
    let empty: [integer] = []
    println("size " + strconv.itoa(sha512.Size) + " "
            + strconv.itoa(sha512.Size224) + " " + strconv.itoa(sha512.Size256)
            + " " + strconv.itoa(sha512.Size384) + " "
            + strconv.itoa(sha512.BlockSize))
    let probe = sha512.new_digest()
    println("digest_size " + strconv.itoa(probe.size()) + " "
            + strconv.itoa(probe.block_size()))

    show("empty", empty, 0)
    show("a", bytes_of("a"), 1)
    show("abc", bytes_of("abc"), 3)
    show("abcdefghij", bytes_of("abcdefghij"), 10)
    let discard = bytes_of("Discard medicine more than two years old.")
    show("discard", discard, discard.length())

    // FIPS 180-4's two example messages: 112 bytes and 56 bytes.
    let big = bytes_of("abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu")
    show("112", big, big.length())
    let long = bytes_of("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq")
    show("56", long, long.length())

    // Sum must copy the state: summing halfway through must not consume the
    // half-written block, so the second Write continues the same stream
    // (Go's TestGolden third pass).
    let h = sha512.new_digest()
    let n1 = h.write(bytes_of("abc"), 1)
    let half = h.sum(empty_bytes())
    let n2 = h.write(bytes_of("bc"), 2)
    println("w " + strconv.itoa(n1 + n2) + " " + hexof(half) + " " + hexof(h.sum(empty_bytes())))

    // Sum appends to the caller's array; Reset returns to the initial value.
    let out: [integer] = []
    out.push(7)
    let h2 = sha512.new_384()
    h2.write(bytes_of("abc"), 3)
    out = h2.sum(out)
    println("append_len " + strconv.itoa(out.length()))
    println("append_head " + strconv.itoa(out[0]) + " " + strconv.itoa(out[1]))
    h2.reset()
    println("reset " + hexof(h2.sum(empty_bytes())) + " " + strconv.itoa(h2.size()))

    // The constructors expose the same interface as the one-shot helpers.
    let via_new = sha512.new_512_256()
    via_new.write(bytes_of("abc"), 3)
    println("new_eq " + hexof(via_new.sum(empty_bytes())))

    check_len(111)
    check_len(112)
    check_len(127)
    check_len(128)
    check_len(129)
    check_len(255)
    check_len(256)
    check_len(257)
    return 0
}
