// hash/adler32 acceptance test.
//
// The rows are Go's src/hash/adler32/adler32_test.go `golden` table, in order:
// 43 (input, expected checksum) pairs, including the 5548..5555-byte 0xFF
// boundaries around nmax = 5552, 100000 NUL bytes, 100000 'a' bytes and
// "ABCDEFGHIJKLMNOPQRSTUVWXYZ" repeated 10000 times.  Go has no TestAdler32
// or TestReset in any release checked (go1.2.2, go1.5.4, go1.12.17, current);
// the behavior those names imply is driven here on top of the golden rows:
//
//   * TestGolden: both the optimized Checksum and a straight port of the RFC
//     1950 section 9 reference (checksum, below) must produce the table value.
//   * TestGoldenMarshal's final assertion without the marshaling machinery
//     (AppendBinary/MarshalBinary/UnmarshalBinary are deferred): a digest that
//     receives the input in two halves must agree with the one-shot checksum,
//     and the half-way value printed in the `half` column is the checksum
//     Go's marshaled halfState encodes (e.g. row 11: adl\x01 NU\a\x87 ->
//     0x4e550787).  Go also checks the marshaled bytes themselves, which need
//     the encoding interfaces and are therefore not reproduced.
//   * TestReset: after any input, Reset returns the digest to s1=1, s2=0.
//   * Size/BlockSize/New/Sum: size 4, block size 4, a fresh digest sums to 1,
//     and Sum appends the four big-endian bytes without touching the state.
//
// 0xFF bytes cannot be written as \xff escapes (xllvm has no \x escapes), so
// the 5548..5555-byte inputs are [integer] arrays filled with 255.
//
// Every value printed below is Go's: the `want` column is the table, and
// `got`, `ref`, `half` and `join` must all equal it.

import std.hash.adler32
import std.strconv

function ascii(s: string) -> [integer] {
    let out: [integer] = []
    let i = 0
    while i < string_length(s) {
        out.push((s[i] as integer) & 0xFF)
        i = i + 1
    }
    return out
}

function repeat_byte(v: integer, n: integer) -> [integer] {
    let out: [integer] = []
    let i = 0
    while i < n {
        out.push(v)
        i = i + 1
    }
    return out
}

function repeat_text(s: string, n: integer) -> [integer] {
    let out: [integer] = []
    let k = 0
    while k < n {
        let part = ascii(s)
        let i = 0
        while i < part.length() {
            out.push(part[i])
            i = i + 1
        }
        k = k + 1
    }
    return out
}

function concat(a: [integer], b: [integer]) -> [integer] {
    let out: [integer] = a
    let i = 0
    while i < b.length() {
        out.push(b[i])
        i = i + 1
    }
    return out
}

function hex32(v: integer) -> string {
    let s = strconv.format_uint(v & 0xFFFFFFFF, 16)
    while string_length(s) < 8 {
        s = "0" + s
    }
    return s
}

// checksum is Go's adler32_test.go `checksum`: the RFC 1950 section 9 sample
// code, one modulo per byte.
function checksum(p: [integer]) -> integer {
    let s1 = 1
    let s2 = 0
    let i = 0
    while i < p.length() {
        s1 = (s1 + (p[i] & 0xFF)) % 65521
        s2 = (s2 + s1) % 65521
        i = i + 1
    }
    return (s2 << 16) | s1
}

function head_of(p: [integer], n: integer) -> [integer] {
    let out: [integer] = []
    let i = 0
    while i < n {
        out.push(p[i])
        i = i + 1
    }
    return out
}

function tail_from(p: [integer], from: integer) -> [integer] {
    let out: [integer] = []
    let i = from
    while i < p.length() {
        out.push(p[i])
        i = i + 1
    }
    return out
}

function golden_row(idx: integer, want: integer, data: [integer]) {
    let got = adler32.checksum(data, data.length())
    let ref = checksum(data)
    let half = data.length() / 2
    let d = adler32.new_digest()
    d.write(head_of(data, half), half)
    let mid = d.sum32()
    let rest = data.length() - half
    d.write(tail_from(data, half), rest)
    let joined = d.sum32()
    println("gold " + strconv.itoa(idx) + " n " + strconv.itoa(data.length())
            + " want " + hex32(want) + " got " + hex32(got)
            + " ref " + hex32(ref) + " half " + hex32(mid) + " join " + hex32(joined))
}

function main() -> integer {
    // Letters, Go's first 11 rows.
    golden_row(0, 0x00000001, ascii(""))
    golden_row(1, 0x00620062, ascii("a"))
    golden_row(2, 0x012600c4, ascii("ab"))
    golden_row(3, 0x024d0127, ascii("abc"))
    golden_row(4, 0x03d8018b, ascii("abcd"))
    golden_row(5, 0x05c801f0, ascii("abcde"))
    golden_row(6, 0x081e0256, ascii("abcdef"))
    golden_row(7, 0x0adb02bd, ascii("abcdefg"))
    golden_row(8, 0x0e000325, ascii("abcdefgh"))
    golden_row(9, 0x118e038e, ascii("abcdefghi"))
    golden_row(10, 0x158603f8, ascii("abcdefghij"))

    // Prose rows.
    golden_row(11, 0x3f090f02, ascii("Discard medicine more than two years old."))
    golden_row(12, 0x46d81477, ascii("He who has a shady past knows that nice guys finish last."))
    golden_row(13, 0x40ee0ee1, ascii("I wouldn't marry him with a ten foot pole."))
    golden_row(14, 0x16661315, ascii("Free! Free!/A trip/to Mars/for 900/empty jars/Burma Shave"))
    golden_row(15, 0x5b2e1480, ascii("The days of the digital watch are numbered.  -Tom Stoppard"))
    golden_row(16, 0x8c3c09ea, ascii("Nepal premier won't resign."))
    golden_row(17, 0x45ac18fd, ascii("For every action there is an equal and opposite government program."))
    golden_row(18, 0x53c61462, ascii("His money is twice tainted: 'taint yours and 'taint mine."))
    golden_row(19, 0x7e511e63, ascii("There is no reason for any individual to have a computer in their home. -Ken Olsen, 1977"))
    golden_row(20, 0xe4801a6a, ascii("It's a tiny change to the code and not completely disgusting. - Bob Manchek"))
    golden_row(21, 0x61b507df, ascii("size:  a.out:  bad magic"))
    golden_row(22, 0xb8631171, ascii("The major problem is with sendmail.  -Mark Horton"))
    golden_row(23, 0x8b5e1904, ascii("Give me a rock, paper and scissors and I will move the world.  CCFestoon"))
    golden_row(24, 0x7cc6102b, ascii("If the enemy is within range, then so are you."))
    golden_row(25, 0x700318e7, ascii("It's well we cannot hear the screams/That we create in others' dreams."))
    golden_row(26, 0x1e601747, ascii("You remind me of a TV show, but that's all right: I watch it anyway."))
    golden_row(27, 0xb55b0b09, ascii("C is as portable as Stonehedge!!"))
    golden_row(28, 0x39111dd0, ascii("Even if I could be Shakespeare, I think I should still choose to be Faraday. - A. Huxley"))
    golden_row(29, 0x91dd304f, ascii("The fugacity of a constituent in a mixture of gases at a given temperature is proportional to its mole fraction.  Lewis-Randall Rule"))
    golden_row(30, 0x2e5d1316, ascii("How can you write a big system without C++?  -Paul Glick"))
    golden_row(31, 0xd0201df6, ascii("'Invariant assertions' is the most elegant programming technique!  -Tom Szymanski"))

    // strings.Repeat("\xff", 5548..5555) + "8".."5".
    golden_row(32, 0x211297c8, concat(repeat_byte(255, 5548), ascii("8")))
    golden_row(33, 0xbaa198c8, concat(repeat_byte(255, 5549), ascii("9")))
    golden_row(34, 0x553499be, concat(repeat_byte(255, 5550), ascii("0")))
    golden_row(35, 0xf0c19abe, concat(repeat_byte(255, 5551), ascii("1")))
    golden_row(36, 0x8d5c9bbe, concat(repeat_byte(255, 5552), ascii("2")))
    golden_row(37, 0x2af69cbe, concat(repeat_byte(255, 5553), ascii("3")))
    golden_row(38, 0xc9809dbe, concat(repeat_byte(255, 5554), ascii("4")))
    golden_row(39, 0x69189ebe, concat(repeat_byte(255, 5555), ascii("5")))

    // Long repeats.
    golden_row(40, 0x86af0001, repeat_byte(0, 100000))
    golden_row(41, 0x79660b4d, repeat_byte(97, 100000))
    golden_row(42, 0x110588ee, repeat_text("ABCDEFGHIJKLMNOPQRSTUVWXYZ", 10000))

    // New/Size/BlockSize and a fresh digest's initial value.
    let d = adler32.new_digest()
    println("new " + hex32(d.sum32()) + " size " + strconv.itoa(d.size())
            + " " + strconv.itoa(d.block_size()))
    println("size_const " + strconv.itoa(adler32.Size))

    // TestReset: write, check, reset, write again; both starts are 1.
    let abc = ascii("abc")
    println("write " + strconv.itoa(d.write(abc, abc.length())))
    println("after_write " + hex32(d.sum32()))
    d.reset()
    println("after_reset " + hex32(d.sum32()))
    d.write(abc, abc.length())
    println("after_rewrite " + hex32(d.sum32()))
    d.reset()
    println("after_reset2 " + hex32(d.sum32()))

    // Sum appends four big-endian bytes and leaves the state alone.
    let e = adler32.new_digest()
    e.write(abc, abc.length())
    let out: [integer] = []
    out = e.sum(out)
    println("sum_len " + strconv.itoa(out.length()))
    println("sum_be " + strconv.itoa(out[0]) + " " + strconv.itoa(out[1]) + " "
            + strconv.itoa(out[2]) + " " + strconv.itoa(out[3]))
    println("sum_state " + hex32(e.sum32()))

    // Empty input, and a one-byte input through a split write (0 + 1 bytes).
    let empty: [integer] = []
    println("empty " + hex32(adler32.checksum(empty, 0)))
    let z = adler32.new_digest()
    z.write(empty, 0)
    let one = ascii("a")
    z.write(one, 1)
    println("split01 " + hex32(z.sum32()))

    // nmax boundary through the public API: 5552 + 1 bytes of 0xFF.
    let nm = concat(repeat_byte(255, 5552), ascii("2"))
    println("nmax " + hex32(adler32.checksum(nm, nm.length())))
    return 0
}
