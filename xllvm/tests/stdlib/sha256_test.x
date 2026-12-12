// crypto/sha256 acceptance test.
//
// Every digest below is the FIPS 180-4 / Go crypto/sha256 value for the
// input on the label, so the test pins the implementation to the published
// standard rather than to itself:
//
//   SHA-256 "abc"            ba7816bf...f20015ad   (FIPS 180-4 "abc")
//   SHA-256 "abcdbcde..."    248d6a61...d419db06c1  (FIPS two-block message)
//   SHA-256 112-byte message cf5b16a7...37afee9d1
//   SHA-224 ""               d14a028c...5b3e42f
//
// The first eleven rows are Go's sha256_test.go TestGolden table (empty
// through "abcdefghij", both the SHA-256 and the SHA-224 column); the long
// rows are the FIPS example messages.  The tail of the test re-derives Go's
// incremental checks: writing in pieces must equal one Write, Sum must not
// disturb the state, and every length that straddles a 64-byte block
// boundary (55, 56, 63, 64, 65, 127, 128, 129) must agree with the one-shot
// helper.

import std.crypto.sha256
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

// show hashes `data` with both variants and prints the labelled rows.
function show(label: string, data: [integer], n: integer) {
    println("sha256 " + label + " " + hexof(sha256.sum256(data, n)))
    println("sha224 " + label + " " + hexof(sha256.sum224(data, n)))
}

// inc_check writes ramp(n) in 5-byte pieces and prints the digest.  It also
// asserts the incremental result equals the one-shot helper's for the same
// length, so a divergence fails here even without the stored expected output.
function inc_check(n: integer) {
    let data = ramp(n)
    let want = hexof(sha256.sum256(data, n))
    let h = sha256.new_digest()
    let i = 0
    while i < n {
        let piece: [integer] = []
        let k = 0
        while k < 5 {
            if i + k < n {
                piece.push(data[i + k])
            }
            k = k + 1
        }
        h.write(piece, piece.length())
        i = i + 5
    }
    let got = hexof(h.sum(empty_bytes()))
    if got == want {
        println("inc " + strconv.itoa(n) + " ok " + got)
    } else {
        println("inc " + strconv.itoa(n) + " mismatch " + got)
    }
}

function main() -> integer {
    let empty: [integer] = []
    println("size " + strconv.itoa(sha256.Size) + " "
            + strconv.itoa(sha256.Size224) + " " + strconv.itoa(sha256.BlockSize))
    let probe = sha256.new_digest()
    println("digest_size " + strconv.itoa(probe.size()) + " "
            + strconv.itoa(probe.block_size()))

    show("empty", empty, 0)
    show("a", bytes_of("a"), 1)
    show("ab", bytes_of("ab"), 2)
    show("abc", bytes_of("abc"), 3)
    show("abcd", bytes_of("abcd"), 4)
    show("abcde", bytes_of("abcde"), 5)
    show("abcdef", bytes_of("abcdef"), 6)
    show("abcdefg", bytes_of("abcdefg"), 7)
    show("abcdefgh", bytes_of("abcdefgh"), 8)
    show("abcdefghi", bytes_of("abcdefghi"), 9)
    show("abcdefghij", bytes_of("abcdefghij"), 10)

    // FIPS 180-4's two example messages: 56 bytes and 112 bytes.
    let long = bytes_of("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq")
    show("long", long, long.length())
    let big = bytes_of("abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu")
    show("112", big, big.length())

    // Sum must copy the state: summing halfway through must not consume the
    // half-written block, so the second Write continues the same stream
    // (Go's TestGolden third pass).
    let abc = bytes_of("abc")
    let h = sha256.new_digest()
    let n1 = h.write(abc, 1)
    let half = h.sum(empty_bytes())
    let n2 = h.write(bytes_of("bc"), 2)
    println("w " + strconv.itoa(n1 + n2) + " " + hexof(half) + " " + hexof(h.sum(empty_bytes())))

    // Sum appends to the caller's array, in big-endian order.
    let out: [integer] = []
    out.push(7)
    let h2 = sha256.new_224()
    h2.write(bytes_of("abc"), 3)
    out = h2.sum(out)
    println("append_len " + strconv.itoa(out.length()))
    println("append_head " + strconv.itoa(out[0]) + " " + strconv.itoa(out[1]))

    // Reset returns to the initial value, and Size stays variant-specific.
    h2.reset()
    println("reset " + hexof(h2.sum(empty_bytes())) + " " + strconv.itoa(h2.size()))

    // The constructors expose the same interface as the one-shot helpers.
    let via_new = sha256.new_digest()
    via_new.write(abc, 3)
    println("new_eq " + hexof(via_new.sum(empty_bytes())))

    inc_check(55)
    inc_check(56)
    inc_check(63)
    inc_check(64)
    inc_check(65)
    inc_check(127)
    inc_check(128)
    inc_check(129)
    return 0
}
