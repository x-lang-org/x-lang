// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/strings/replace_test.x
module strings_test

import bytes
import fmt
import strings as .
import testing
import strings as strings_pkg

let mutable html_escaper = new_replacer("&", "&amp;", "<", "&lt;", ">", "&gt;", "\"", "&quot;", "'", "&apos;")

let mutable html_unescaper = new_replacer("&amp;", "&", "&lt;", "<", "&gt;", ">", "&quot;", "\"", "&apos;", "'")

// The http package's old HTML escaping function.
function old_html_escape(mutable s: string) -> string {
    s = replace(s, "&", "&amp;", -1)
    s = replace(s, "<", "&lt;", -1)
    s = replace(s, ">", "&gt;", -1)
    s = replace(s, "\"", "&quot;", -1)
    s = replace(s, "'", "&apos;", -1)
    return s
}

let mutable capital_letters = new_replacer("a", "A", "b", "B")

// test_replacer tests the replacer implementations.
export function test_replacer(mutable t: &testing::T) {
    struct TestCase {
        r: &Replacer,
        in: string,
        out: string,
    }
    let mutable test_cases: [TestCase] = nil
    let str = function(b: byte) -> string {
        return ([byte]) { b } as string
    }
    let mutable s: [string] = nil
    s = nil
    {
        let mutable i = 0
        while i < 256 {
            s = s.appending_all([str(i as byte), str((i + 1) as byte)])
            i += 1
        }
    }
    let inc = new_replacer(s...)
    test_cases = test_cases.appending_all([
        TestCase { r: capital_letters, in: "brad", out: "BrAd" },
        TestCase { r: capital_letters, in: repeat("a", (32 << 10) + 123), out: repeat("A", (32 << 10) + 123) },
        TestCase { r: capital_letters, in: "", out: "" },
        TestCase { r: inc, in: "brad", out: "csbe" },
        TestCase { r: inc, in: "\x00\xff", out: "\x01\x00" }, TestCase { r: inc, in: "", out: "" },
        TestCase { r: new_replacer("a", "1", "a", "2"), in: "brad", out: "br1d" }
    ])
    s = nil
    {
        let mutable i = 0
        while i < 256 {
            let mutable n = i + 1 - 'a'
            if n < 1 {
                n = 1
            }
            s = s.appending_all([str(i as byte), repeat(str(i as byte), n)])
            i += 1
        }
    }
    let repeat_1 = new_replacer(s...)
    test_cases = test_cases.appending_all([
        TestCase { r: html_escaper, in: "No changes", out: "No changes" },
        TestCase { r: html_escaper, in: "I <3 escaping & stuff", out: "I &lt;3 escaping &amp; stuff" },
        TestCase { r: html_escaper, in: "&&&", out: "&amp;&amp;&amp;" },
        TestCase { r: html_escaper, in: "", out: "" },
        TestCase { r: repeat_1, in: "brad", out: "bbrrrrrrrrrrrrrrrrrradddd" },
        TestCase { r: repeat_1, in: "abba", out: "abbbba" },
        TestCase { r: repeat_1, in: "", out: "" },
        TestCase { r: new_replacer("a", "11", "a", "22"), in: "brad", out: "br11d" }
    ])
    test_cases = test_cases.appending_all([
        TestCase { r: html_unescaper, in: "&amp;amp;", out: "&amp;" },
        TestCase { r: html_unescaper, in: "&lt;b&gt;HTML&apos;s neat&lt;/b&gt;", out: "<b>HTML's neat</b>" },
        TestCase { r: html_unescaper, in: "", out: "" },
        TestCase { r: new_replacer("a", "1", "a", "2", "xxx", "xxx"), in: "brad", out: "br1d" },
        TestCase { r: new_replacer("a", "1", "aa", "2", "aaa", "3"), in: "aaaa", out: "1111" },
        TestCase { r: new_replacer("aaa", "3", "aa", "2", "a", "1"), in: "aaaa", out: "31" }
    ])
    let gen1 = new_replacer("aaa", "3[aaa]", "aa", "2[aa]", "a", "1[a]", "i", "i", "longerst", "most long", "longer", "medium", "long", "short", "xx", "xx", "x", "X", "X", "Y", "Y", "Z")
    test_cases = test_cases.appending_all([
        TestCase { r: gen1, in: "fooaaabar", out: "foo3[aaa]b1[a]r" },
        TestCase { r: gen1, in: "long, longerst, longer", out: "short, most long, medium" },
        TestCase { r: gen1, in: "xxxxx", out: "xxxxX" },
        TestCase { r: gen1, in: "XiX", out: "YiY" }, TestCase { r: gen1, in: "", out: "" }
    ])
    let gen2 = new_replacer("roses", "red", "violets", "blue", "sugar", "sweet")
    test_cases = test_cases.appending_all([TestCase { r: gen2, in: "roses are red, violets are blue...", out: "red are red, blue are blue..." }, TestCase { r: gen2, in: "", out: "" }])
    let gen3 = new_replacer("abracadabra", "poof", "abracadabrakazam", "splat", "abraham", "lincoln", "abrasion", "scrape", "abraham", "isaac")
    test_cases = test_cases.appending_all([TestCase { r: gen3, in: "abracadabrakazam abraham", out: "poofkazam lincoln" }, TestCase { r: gen3, in: "abrasion abracad", out: "scrape abracad" }, TestCase { r: gen3, in: "abba abram abrasive", out: "abba abram abrasive" }, TestCase { r: gen3, in: "", out: "" }])
    let foo1 = new_replacer("foo1", "A", "foo2", "B", "foo3", "C")
    let foo2 = new_replacer("foo1", "A", "foo2", "B", "foo31", "C", "foo32", "D")
    let foo3 = new_replacer("foo11", "A", "foo12", "B", "foo31", "C", "foo32", "D")
    let foo4 = new_replacer("foo12", "B", "foo32", "D")
    test_cases = test_cases.appending_all([
        TestCase { r: foo1, in: "fofoofoo12foo32oo", out: "fofooA2C2oo" },
        TestCase { r: foo1, in: "", out: "" },
        TestCase { r: foo2, in: "fofoofoo12foo32oo", out: "fofooA2Doo" },
        TestCase { r: foo2, in: "", out: "" },
        TestCase { r: foo3, in: "fofoofoo12foo32oo", out: "fofooBDoo" },
        TestCase { r: foo3, in: "", out: "" },
        TestCase { r: foo4, in: "fofoofoo12foo32oo", out: "fofooBDoo" },
        TestCase { r: foo4, in: "", out: "" }
    ])
    let mutable all_bytes = ([byte])::with_length(256)
    for i in 0..<all_bytes.length() {
        all_bytes[i] = i as byte
    }
    let all_string = all_bytes as string
    let gen_all = new_replacer(all_string, "[all]", "\xff", "[ff]", "\x00", "[00]")
    test_cases = test_cases.appending_all([TestCase { r: gen_all, in: all_string, out: "[all]" }, TestCase { r: gen_all, in: "a\xff" + all_string + "\x00", out: "a[ff][all][00]" }, TestCase { r: gen_all, in: "", out: "" }])
    let blank_to_x1 = new_replacer("", "X")
    let blank_to_x2 = new_replacer("", "X", "", "")
    let blank_high_priority = new_replacer("", "X", "o", "O")
    let blank_low_priority = new_replacer("o", "O", "", "X")
    let blank_no_op1 = new_replacer("", "")
    let blank_no_op2 = new_replacer("", "", "", "A")
    let blank_foo = new_replacer("", "X", "foobar", "R", "foobaz", "Z")
    test_cases = test_cases.appending_all([
        TestCase { r: blank_to_x1, in: "foo", out: "XfXoXoX" },
        TestCase { r: blank_to_x1, in: "", out: "X" },
        TestCase { r: blank_to_x2, in: "foo", out: "XfXoXoX" },
        TestCase { r: blank_to_x2, in: "", out: "X" },
        TestCase { r: blank_high_priority, in: "oo", out: "XOXOX" },
        TestCase { r: blank_high_priority, in: "ii", out: "XiXiX" },
        TestCase { r: blank_high_priority, in: "oiio", out: "XOXiXiXOX" },
        TestCase { r: blank_high_priority, in: "iooi", out: "XiXOXOXiX" },
        TestCase { r: blank_high_priority, in: "", out: "X" },
        TestCase { r: blank_low_priority, in: "oo", out: "OOX" },
        TestCase { r: blank_low_priority, in: "ii", out: "XiXiX" },
        TestCase { r: blank_low_priority, in: "oiio", out: "OXiXiOX" },
        TestCase { r: blank_low_priority, in: "iooi", out: "XiOOXiX" },
        TestCase { r: blank_low_priority, in: "", out: "X" },
        TestCase { r: blank_no_op1, in: "foo", out: "foo" },
        TestCase { r: blank_no_op1, in: "", out: "" },
        TestCase { r: blank_no_op2, in: "foo", out: "foo" },
        TestCase { r: blank_no_op2, in: "", out: "" },
        TestCase { r: blank_foo, in: "foobarfoobaz", out: "XRXZX" },
        TestCase { r: blank_foo, in: "foobar-foobaz", out: "XRX-XZX" },
        TestCase { r: blank_foo, in: "", out: "X" }
    ])
    let abc_matcher = new_replacer("abc", "[match]")
    test_cases = test_cases.appending_all([
        TestCase { r: abc_matcher, in: "", out: "" },
        TestCase { r: abc_matcher, in: "ab", out: "ab" },
        TestCase { r: abc_matcher, in: "abc", out: "[match]" },
        TestCase { r: abc_matcher, in: "abcd", out: "[match]d" },
        TestCase { r: abc_matcher, in: "cabcabcdabca", out: "c[match][match]d[match]a" }
    ])
    let no_hello = new_replacer("Hello", "")
    test_cases = test_cases.appending_all([TestCase { r: no_hello, in: "Hello", out: "" }, TestCase { r: no_hello, in: "Hellox", out: "x" }, TestCase { r: no_hello, in: "xHello", out: "x" }, TestCase { r: no_hello, in: "xHellox", out: "xx" }])
    let nop = new_replacer()
    test_cases = test_cases.appending_all([TestCase { r: nop, in: "abc", out: "abc" }, TestCase { r: nop, in: "", out: "" }])
    for (i, tc) in test_cases {
        {
            let s = tc.r.replace(tc.in)
            if s != tc.out {
                t.errorf("%d. Replace(%q) = %q, want %q", i, tc.in, s, tc.out)
            }
        }
        let mutable buf = bytes::Buffer {}
        let (n, err) = tc.r.write_string(&buf, tc.in)
        if err != nil {
            t.errorf("%d. WriteString: %v", i, err)
            continue
        }
        let got = buf.string()
        if got != tc.out {
            t.errorf("%d. WriteString(%q) wrote %q, want %q", i, tc.in, got, tc.out)
            continue
        }
        if n != tc.out.length() {
            t.errorf("%d. WriteString(%q) wrote correct string but reported %d bytes; want %d (%q)", i, tc.in, n, tc.out.length(), tc.out)
        }
    }
}

let algorithm_test_cases: [struct { r: &Replacer, want: string }] = [
    struct { r: &strings_pkg::Replacer, want: string } { r: capital_letters, want: "*strings.ByteReplacer" },
    struct { r: &strings_pkg::Replacer, want: string } { r: html_escaper, want: "*strings.ByteStringReplacer" },
    struct { r: &strings_pkg::Replacer, want: string } { r: new_replacer("12", "123"), want: "*strings.SingleStringReplacer" },
    struct { r: &strings_pkg::Replacer, want: string } { r: new_replacer("1", "12"), want: "*strings.ByteStringReplacer" },
    struct { r: &strings_pkg::Replacer, want: string } { r: new_replacer("", "X"), want: "*strings.GenericReplacer" },
    struct { r: &strings_pkg::Replacer, want: string } { r: new_replacer("a", "1", "b", "12", "cde", "123"), want: "*strings.GenericReplacer" }
]

// test_pick_algorithm tests that NewReplacer picks the correct algorithm.
export function test_pick_algorithm(mutable t: &testing::T) {
    for (i, tc) in algorithm_test_cases {
        let got = fmt::sprintf("%T", tc.r.replacer())
        if got != tc.want {
            t.errorf("%d. algorithm = %s, want %s", i, got, tc.want)
        }
    }
}

struct ErrWriter {}

export function (ErrWriter).write(p: [byte]) -> (integer, Error) {
    return (0, fmt::errorf("unwritable"))
}

// test_write_string_error tests that WriteString returns an error
// received from the underlying io.Writer.
export function test_write_string_error(mutable t: &testing::T) {
    for (i, tc) in algorithm_test_cases {
        let (n, err) = tc.r.write_string(ErrWriter {}, "abc")
        if n != 0 or err == nil or err.error() != "unwritable" {
            t.errorf("%d. WriteStringError = %d, %v, want 0, unwritable", i, n, err)
        }
    }
}

// test_generic_trie_building verifies the structure of the generated trie. There
// is one node per line, and the key ending with the current line is in the
// trie if it ends with a "+".
export function test_generic_trie_building(mutable t: &testing::T) {
    let test_cases: [struct { in: string, out: string }] = [struct { in: string, out: string } { in: "abc;abdef;abdefgh;xx;xy;z", out: "-\n\t\t\ta-\n\t\t\t.b-\n\t\t\t..c+\n\t\t\t..d-\n\t\t\t...ef+\n\t\t\t.....gh+\n\t\t\tx-\n\t\t\t.x+\n\t\t\t.y+\n\t\t\tz+\n\t\t\t" }, struct { in: string, out: string } { in: "abracadabra;abracadabrakazam;abraham;abrasion", out: "-\n\t\t\ta-\n\t\t\t.bra-\n\t\t\t....c-\n\t\t\t.....adabra+\n\t\t\t...........kazam+\n\t\t\t....h-\n\t\t\t.....am+\n\t\t\t....s-\n\t\t\t.....ion+\n\t\t\t" }, struct { in: string, out: string } { in: "aaa;aa;a;i;longerst;longer;long;xx;x;X;Y", out: "-\n\t\t\tX+\n\t\t\tY+\n\t\t\ta+\n\t\t\t.a+\n\t\t\t..a+\n\t\t\ti+\n\t\t\tl-\n\t\t\t.ong+\n\t\t\t....er+\n\t\t\t......st+\n\t\t\tx+\n\t\t\t.x+\n\t\t\t" }, struct { in: string, out: string } { in: "foo;;foo;foo1", out: "+\n\t\t\tf-\n\t\t\t.oo+\n\t\t\t...1+\n\t\t\t" }]
    for tc in test_cases {
        let keys = split(tc.in, ";")
        let mutable args = ([string])::with_length(keys.length() * 2)
        for (i, key) in keys {
            args[i * 2] = key
        }
        let got = new_replacer(args...).print_trie()
        let mutable wantbuf = ([byte])::with_capacity(tc.out.length())
        {
            let mutable i = 0
            while i < tc.out.length() {
                if tc.out[i] != '\t' {
                    wantbuf = wantbuf.appending(tc.out[i])
                }
                i += 1
            }
        }
        let want = wantbuf as string
        if got != want {
            t.errorf("PrintTrie(%q)\ngot\n%swant\n%s", tc.in, got, want)
        }
    }
}

export function benchmark_generic_no_match(b: &testing::B) {
    let str = repeat("A", 100) + repeat("B", 100)
    let mutable generic = new_replacer("a", "A", "b", "B", "12", "123")
    {
        let mutable i = 0
        while i < b.n {
            generic.replace(str)
            i += 1
        }
    }
}

export function benchmark_generic_match1(b: &testing::B) {
    let str = repeat("a", 100) + repeat("b", 100)
    let mutable generic = new_replacer("a", "A", "b", "B", "12", "123")
    {
        let mutable i = 0
        while i < b.n {
            generic.replace(str)
            i += 1
        }
    }
}

export function benchmark_generic_match2(b: &testing::B) {
    let str = repeat("It&apos;s &lt;b&gt;HTML&lt;/b&gt;!", 100)
    {
        let mutable i = 0
        while i < b.n {
            html_unescaper.replace(str)
            i += 1
        }
    }
}

function benchmark_single_string(mutable b: &testing::B, pattern: string, text: string) {
    let mutable r = new_replacer(pattern, "[match]")
    b.set_bytes(text.length() as int64)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            r.replace(text)
            i += 1
        }
    }
}

export function benchmark_single_max_skipping(b: &testing::B) {
    benchmark_single_string(b, repeat("b", 25), repeat("a", 10000))
}

export function benchmark_single_long_suffix_fail(b: &testing::B) {
    benchmark_single_string(b, "b" + repeat("a", 500), repeat("a", 1002))
}

export function benchmark_single_match(b: &testing::B) {
    benchmark_single_string(b, "abcdef", repeat("abcdefghijklmno", 1000))
}

export function benchmark_byte_byte_no_match(b: &testing::B) {
    let str = repeat("A", 100) + repeat("B", 100)
    {
        let mutable i = 0
        while i < b.n {
            capital_letters.replace(str)
            i += 1
        }
    }
}

export function benchmark_byte_byte_match(b: &testing::B) {
    let str = repeat("a", 100) + repeat("b", 100)
    {
        let mutable i = 0
        while i < b.n {
            capital_letters.replace(str)
            i += 1
        }
    }
}

export function benchmark_byte_string_match(b: &testing::B) {
    let str = "<" + repeat("a", 99) + repeat("b", 99) + ">"
    {
        let mutable i = 0
        while i < b.n {
            html_escaper.replace(str)
            i += 1
        }
    }
}

export function benchmark_html_escape_new(b: &testing::B) {
    let str = "I <3 to escape HTML & other text too."
    {
        let mutable i = 0
        while i < b.n {
            html_escaper.replace(str)
            i += 1
        }
    }
}

export function benchmark_html_escape_old(b: &testing::B) {
    let str = "I <3 to escape HTML & other text too."
    {
        let mutable i = 0
        while i < b.n {
            old_html_escape(str)
            i += 1
        }
    }
}

export function benchmark_byte_string_replacer_write_string(b: &testing::B) {
    let str = repeat("I <3 to escape HTML & other text too.", 100)
    let mutable buf = &bytes::Buffer {}
    {
        let mutable i = 0
        while i < b.n {
            html_escaper.write_string(buf, str)
            buf.reset()
            i += 1
        }
    }
}

export function benchmark_byte_replacer_write_string(b: &testing::B) {
    let str = repeat("abcdefghijklmnopqrstuvwxyz", 100)
    let mutable buf = &bytes::Buffer {}
    {
        let mutable i = 0
        while i < b.n {
            capital_letters.write_string(buf, str)
            buf.reset()
            i += 1
        }
    }
}

// benchmark_byte_byte_replaces compares byteByteImpl against multiple Replaces.
export function benchmark_byte_byte_replaces(b: &testing::B) {
    let str = repeat("a", 100) + repeat("b", 100)
    {
        let mutable i = 0
        while i < b.n {
            replace(replace(str, "a", "A", -1), "b", "B", -1)
            i += 1
        }
    }
}

// benchmark_byte_byte_map compares byteByteImpl against Map.
export function benchmark_byte_byte_map(b: &testing::B) {
    let str = repeat("a", 100) + repeat("b", 100)
    let fn = function(r: character) -> character {
        when r is {
            'a' => {
                return 'A'
            }
            'b' => {
                return 'B'
            }
        }
        return r
    }
    {
        let mutable i = 0
        while i < b.n {
            map(fn, str)
            i += 1
        }
    }
}

let mapdata: [struct { name: string, data: string }] = [struct { name: string, data: string } { name: "ASCII", data: "a b c d e f g h i j k l m n o p q r s t u v w x y z" }, struct { name: string, data: string } { name: "Greek", data: "α β γ δ ε ζ η θ ι κ λ μ ν ξ ο π ρ ς σ τ υ φ χ ψ ω" }]

export function benchmark_map(mutable b: &testing::B) {
    let mapidentity = function(r: character) -> character {
        return r
    }
    b.run("identity", function(mutable b: &testing::B) {
        for md in mapdata {
            b.run(md.name, function(b: &testing::B) {
                {
                    let mutable i = 0
                    while i < b.n {
                        map(mapidentity, md.data)
                        i += 1
                    }
                }
            })
        }
    })
    let mapchange = function(r: character) -> character {
        if 'a' <= r and r <= 'z' {
            return r + 'A' - 'a'
        }
        if 'α' <= r and r <= 'ω' {
            return r + 'Α' - 'α'
        }
        return r
    }
    b.run("change", function(mutable b: &testing::B) {
        for md in mapdata {
            b.run(md.name, function(b: &testing::B) {
                {
                    let mutable i = 0
                    while i < b.n {
                        map(mapchange, md.data)
                        i += 1
                    }
                }
            })
        }
    })
}
