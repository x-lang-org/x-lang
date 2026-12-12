// hash/crc64 acceptance test.
//
// The tables and rows below are Go's crc64_test.go (TestGolden) verbatim:
// 32 inputs, each with its ISO and ECMA checksum.  The two "123456789"
// check values are the published CRC-64/ISO (b90956c775a41001) and
// CRC-64/ECMA-182 (995dc9bbdf1939fa) catalogue values, so the implementation
// is pinned to the standards and not only to its own tables.
//
// 64-bit checksums are unsigned in Go but `integer` here, so values at or
// above 2^63 are printed through strconv.format_uint (which formats the
// bit pattern as unsigned).

import std.hash.crc64
import std.strconv

function bytes_of(s: string) -> [integer] {
    let out: [integer] = []
    let i = 0
    while i < string_length(s) {
        out.push((s[i] as integer) & 0xFF)
        i = i + 1
    }
    return out
}

function hex16(v: integer) -> string {
    let s = strconv.format_uint(v, 16)
    while string_length(s) < 16 {
        s = "0" + s
    }
    return s
}

// crc64_row prints one golden row: the ISO and ECMA checksums of `text`.
function crc64_row(label: integer, text: string, iso: [integer], ecma: [integer]) {
    let data = bytes_of(text)
    let a = crc64.checksum(data, data.length(), iso)
    let b = crc64.checksum(data, data.length(), ecma)
    println("row " + strconv.itoa(label) + " " + hex16(a) + " " + hex16(b))
}

function main() -> integer {
    let iso = crc64.make_table(crc64.ISO)
    let ecma = crc64.make_table(crc64.ECMA)
    println("size " + strconv.itoa(crc64.Size))

    // Table spot values (makeTable is deterministic and fully defined by the
    // polynomial, so these pin its construction).
    println("tab_iso0 " + hex16(iso[0]))
    println("tab_iso1 " + hex16(iso[1]))
    println("tab_iso2 " + hex16(iso[2]))
    println("tab_iso255 " + hex16(iso[255]))
    println("tab_ecma1 " + hex16(ecma[1]))
    println("tab_ecma255 " + hex16(ecma[255]))

    // Published check values for the two standard polynomials.
    let check = bytes_of("123456789")
    println("check_iso " + hex16(crc64.checksum(check, check.length(), iso)))
    println("check_ecma " + hex16(crc64.checksum(check, check.length(), ecma)))

    // TestGolden: 32 rows, in Go's order.
    crc64_row(0, "", iso, ecma)
    crc64_row(1, "a", iso, ecma)
    crc64_row(2, "ab", iso, ecma)
    crc64_row(3, "abc", iso, ecma)
    crc64_row(4, "abcd", iso, ecma)
    crc64_row(5, "abcde", iso, ecma)
    crc64_row(6, "abcdef", iso, ecma)
    crc64_row(7, "abcdefg", iso, ecma)
    crc64_row(8, "abcdefgh", iso, ecma)
    crc64_row(9, "abcdefghi", iso, ecma)
    crc64_row(10, "abcdefghij", iso, ecma)
    crc64_row(11, "Discard medicine more than two years old.", iso, ecma)
    crc64_row(12, "He who has a shady past knows that nice guys finish last.", iso, ecma)
    crc64_row(13, "I wouldn't marry him with a ten foot pole.", iso, ecma)
    crc64_row(14, "Free! Free!/A trip/to Mars/for 900/empty jars/Burma Shave", iso, ecma)
    crc64_row(15, "The days of the digital watch are numbered.  -Tom Stoppard", iso, ecma)
    crc64_row(16, "Nepal premier won't resign.", iso, ecma)
    crc64_row(17, "For every action there is an equal and opposite government program.", iso, ecma)
    crc64_row(18, "His money is twice tainted: 'taint yours and 'taint mine.", iso, ecma)
    crc64_row(19, "There is no reason for any individual to have a computer in their home. -Ken Olsen, 1977", iso, ecma)
    crc64_row(20, "It's a tiny change to the code and not completely disgusting. - Bob Manchek", iso, ecma)
    crc64_row(21, "size:  a.out:  bad magic", iso, ecma)
    crc64_row(22, "The major problem is with sendmail.  -Mark Horton", iso, ecma)
    crc64_row(23, "Give me a rock, paper and scissors and I will move the world.  CCFestoon", iso, ecma)
    crc64_row(24, "If the enemy is within range, then so are you.", iso, ecma)
    crc64_row(25, "It's well we cannot hear the screams/That we create in others' dreams.", iso, ecma)
    crc64_row(26, "You remind me of a TV show, but that's all right: I watch it anyway.", iso, ecma)
    crc64_row(27, "C is as portable as Stonehedge!!", iso, ecma)
    crc64_row(28, "Even if I could be Shakespeare, I think I should still choose to be Faraday. - A. Huxley", iso, ecma)
    crc64_row(29, "The fugacity of a constituent in a mixture of gases at a given temperature is proportional to its mole fraction.  Lewis-Randall Rule", iso, ecma)
    crc64_row(30, "How can you write a big system without C++?  -Paul Glick", iso, ecma)
    crc64_row(31, "This is a test of the emergency broadcast system.", iso, ecma)

    // Digest: writing in pieces equals writing the concatenation, as Go's
    // TestGolden does with io.WriteString in one and two halves.
    let text = "This is a test of the emergency broadcast system."
    let all = bytes_of(text)
    let half = all.length() / 2
    let head: [integer] = []
    let tail: [integer] = []
    let i = 0
    while i < half {
        head.push(all[i])
        i = i + 1
    }
    while i < all.length() {
        tail.push(all[i])
        i = i + 1
    }
    let d = crc64.new_digest(iso)
    println("write_head " + strconv.itoa(d.write(head, head.length())))
    let mid = d.sum64()
    println("mid " + hex16(mid))
    println("write_tail " + strconv.itoa(d.write(tail, tail.length())))
    println("joined " + hex16(d.sum64()))
    println("oneshot " + hex16(crc64.checksum(all, all.length(), iso)))

    // Sum appends eight big-endian bytes and leaves the state alone.
    let out: [integer] = []
    out = d.sum(out)
    println("sum_len " + strconv.itoa(out.length()))
    let s = ""
    let j = 0
    while j < out.length() {
        s = s + hex16(out[j]).substring(14, 16)
        j = j + 1
    }
    println("sum_be " + s)

    d.reset()
    println("reset " + hex16(d.sum64()))
    println("digest_size " + strconv.itoa(d.size()) + " " + strconv.itoa(d.block_size()))

    // ECMA digest on the same input.
    let e = crc64.new_digest(ecma)
    e.write(all, all.length())
    println("ecma_digest " + hex16(e.sum64()))
    return 0
}
