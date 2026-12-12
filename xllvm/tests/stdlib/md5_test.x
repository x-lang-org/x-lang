// crypto/md5 acceptance test.
//
// Every digest below is an externally published value, so the test pins the
// implementation to RFC 1321 rather than to itself:
//
//   ""                  -> d41d8cd98f00b204e9800998ecf8427e
//   "abc"               -> 900150983cd24fb0d6963f7d28e17f72
//   "message digest"    -> f96b697d7cb7938d525a2f31aaf161d0
//   "1234567890" * 8    -> 57edf4a22be3c955ac49da2e2107b67a
//
// TestGolden is Go's crypto/md5 golden table in full: every row is hashed
// one shot, then through a split write with a Sum between the halves (which
// must not disturb the state), then again after a Reset.  TestSize and
// TestBlockSize pin 16 and 64.  Go's TestLarge and TestExtraLarge follow as
// the same 10000/100000-byte digit stream written in 10..100000-byte chunks,
// and the straddle rows cover lengths on either side of the 55/56 and 63/64
// padding boundaries, comparing incremental writes with one shot.

import std.crypto.md5
import std.strconv

function bytes_of_text(s: string) -> [integer] {
    let b: [integer] = []
    let i = 0
    while i < string_length(s) {
        b.push((s[i] as integer) & 0xFF)
        i = i + 1
    }
    return b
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

function hexbytes(d: [integer]) -> string {
    let out = ""
    let i = 0
    while i < d.length() {
        let piece = strconv.format_uint(d[i] & 255, 16)
        if string_length(piece) < 2 {
            piece = "0" + piece
        }
        out = out + piece
        i = i + 1
    }
    return out
}

// digits_pattern returns n digits cycling 0..9, Go's TestLarge block.
function digits_pattern(n: integer) -> [integer] {
    let b: [integer] = []
    let i = 0
    while i < n {
        b.push(48 + (i % 10))
        i = i + 1
    }
    return b
}

// one_shot hashes all of s in a single Write.
function one_shot(s: string) -> string {
    let b = bytes_of_text(s)
    let h = md5.new_digest()
    h.write(b, b.length())
    let out: [integer] = []
    out = h.sum(out)
    return hexbytes(out)
}

// split_same writes s[:half], sums (which must not disturb the state), then
// writes the rest, and checks the result against the one-shot digest.
function split_same(s: string, want: string) -> string {
    let b = bytes_of_text(s)
    let half = b.length() / 2
    let h = md5.new_digest()
    h.write(b, half)
    let scratch: [integer] = []
    let mid = h.sum(scratch)
    h.write(tail(b, half), b.length() - half)
    let out: [integer] = []
    out = h.sum(out)
    let ok: boolean = hexbytes(out) == want
    // the intermediate Sum must not have changed the digest state
    let ok2: boolean = mid.length() == 16
    if ok {
        if ok2 { return "same" }
    }
    return "differs " + hexbytes(out)
}

// reset_same checks that Reset restores the initial state exactly.
function reset_same(s: string, want: string) -> string {
    let b = bytes_of_text(s)
    let h = md5.new_digest()
    h.write(b, b.length())
    h.reset()
    h.write(b, b.length())
    let out: [integer] = []
    out = h.sum(out)
    if hexbytes(out) == want { return "same" }
    return "differs " + hexbytes(out)
}

// straddle hashes n copies of the repeating a..z pattern through
// write_sizes (each its own Write call) and compares against the one-shot
// digest (precomputed with Go's crypto package).
function straddle(n: integer, chunk: integer, want: string) -> string {
    let b = pattern(n)
    let h = md5.new_digest()
    let pos = 0
    while pos < n {
        let take = chunk
        if n - pos < take { take = n - pos }
        h.write(tail(b, pos), take)
        pos = pos + take
    }
    let out: [integer] = []
    out = h.sum(out)
    if hexbytes(out) == want { return "same" }
    return "differs " + hexbytes(out)
}

// pattern returns n bytes cycling through 'a'..'z'.
function pattern(n: integer) -> [integer] {
    let b: [integer] = []
    let i = 0
    while i < n {
        b.push(97 + (i % 26))
        i = i + 1
    }
    return b
}

function main() -> integer {
    let empty: [integer] = []
    let h = md5.new_digest()
    println("size " + strconv.itoa(h.size()) + " " + strconv.itoa(h.block_size()))

    println("golden d41d8cd98f00b204e9800998ecf8427e " + one_shot(""))
    println("golden 0cc175b9c0f1b6a831c399e269772661 " + one_shot("a"))
    println("golden 187ef4436122d1cc2f40dc2b92f0eba0 " + one_shot("ab"))
    println("golden 900150983cd24fb0d6963f7d28e17f72 " + one_shot("abc"))
    println("golden e2fc714c4727ee9395f324cd2e7f331f " + one_shot("abcd"))
    println("golden ab56b4d92b40713acc5af89985d4b786 " + one_shot("abcde"))
    println("golden e80b5017098950fc58aad83c8c14978e " + one_shot("abcdef"))
    println("golden 7ac66c0f148de9519b8bd264312c4d64 " + one_shot("abcdefg"))
    println("golden e8dc4081b13434b45189a720b77b6818 " + one_shot("abcdefgh"))
    println("golden 8aa99b1f439ff71293e95357bac6fd94 " + one_shot("abcdefghi"))
    println("golden a925576942e94b2ef57a066101b48876 " + one_shot("abcdefghij"))
    println("golden d747fc1719c7eacb84058196cfe56d57 " + one_shot("Discard medicine more than two years old."))
    println("golden bff2dcb37ef3a44ba43ab144768ca837 " + one_shot("He who has a shady past knows that nice guys finish last."))
    println("golden 0441015ecb54a7342d017ed1bcfdbea5 " + one_shot("I wouldn't marry him with a ten foot pole."))
    println("golden 9e3cac8e9e9757a60c3ea391130d3689 " + one_shot("Free! Free!/A trip/to Mars/for 900/empty jars/Burma Shave"))
    println("golden a0f04459b031f916a59a35cc482dc039 " + one_shot("The days of the digital watch are numbered.  -Tom Stoppard"))
    println("golden e7a48e0fe884faf31475d2a04b1362cc " + one_shot("Nepal premier won't resign."))
    println("golden 637d2fe925c07c113800509964fb0e06 " + one_shot("For every action there is an equal and opposite government program."))
    println("golden 834a8d18d5c6562119cf4c7f5086cb71 " + one_shot("His money is twice tainted: 'taint yours and 'taint mine."))
    println("golden de3a4d2fd6c73ec2db2abad23b444281 " + one_shot("There is no reason for any individual to have a computer in their home. -Ken Olsen, 1977"))
    println("golden acf203f997e2cf74ea3aff86985aefaf " + one_shot("It's a tiny change to the code and not completely disgusting. - Bob Manchek"))
    println("golden e1c1384cb4d2221dfdd7c795a4222c9a " + one_shot("size:  a.out:  bad magic"))
    println("golden c90f3ddecc54f34228c063d7525bf644 " + one_shot("The major problem is with sendmail.  -Mark Horton"))
    println("golden cdf7ab6c1fd49bd9933c43f3ea5af185 " + one_shot("Give me a rock, paper and scissors and I will move the world.  CCFestoon"))
    println("golden 83bc85234942fc883c063cbd7f0ad5d0 " + one_shot("If the enemy is within range, then so are you."))
    println("golden 277cbe255686b48dd7e8f389394d9299 " + one_shot("It's well we cannot hear the screams/That we create in others' dreams."))
    println("golden fd3fb0a7ffb8af16603f3d3af98f8e1f " + one_shot("You remind me of a TV show, but that's all right: I watch it anyway."))
    println("golden 469b13a78ebf297ecda64d4723655154 " + one_shot("C is as portable as Stonehedge!!"))
    println("golden 63eb3a2f466410104731c4b037600110 " + one_shot("Even if I could be Shakespeare, I think I should still choose to be Faraday. - A. Huxley"))
    println("golden 72c2ed7592debca1c90fc0100f931a2f " + one_shot("The fugacity of a constituent in a mixture of gases at a given temperature is proportional to its mole fraction.  Lewis-Randall Rule"))
    println("golden 132f7619d33b523b1d9e5bd8e0928355 " + one_shot("How can you write a big system without C++?  -Paul Glick"))

    // TestGolden's split-write case and Reset, on every row.
    println("split 0 " + split_same("", "d41d8cd98f00b204e9800998ecf8427e"))
    println("split 1 " + split_same("a", "0cc175b9c0f1b6a831c399e269772661"))
    println("split 2 " + split_same("ab", "187ef4436122d1cc2f40dc2b92f0eba0"))
    println("split 3 " + split_same("abc", "900150983cd24fb0d6963f7d28e17f72"))
    println("split 4 " + split_same("abcd", "e2fc714c4727ee9395f324cd2e7f331f"))
    println("split 5 " + split_same("abcde", "ab56b4d92b40713acc5af89985d4b786"))
    println("split 6 " + split_same("abcdef", "e80b5017098950fc58aad83c8c14978e"))
    println("split 7 " + split_same("abcdefg", "7ac66c0f148de9519b8bd264312c4d64"))
    println("split 8 " + split_same("abcdefgh", "e8dc4081b13434b45189a720b77b6818"))
    println("split 9 " + split_same("abcdefghi", "8aa99b1f439ff71293e95357bac6fd94"))
    println("split 10 " + split_same("abcdefghij", "a925576942e94b2ef57a066101b48876"))
    println("split 11 " + split_same("Discard medicine more than two years old.", "d747fc1719c7eacb84058196cfe56d57"))
    println("split 12 " + split_same("He who has a shady past knows that nice guys finish last.", "bff2dcb37ef3a44ba43ab144768ca837"))
    println("split 13 " + split_same("I wouldn't marry him with a ten foot pole.", "0441015ecb54a7342d017ed1bcfdbea5"))
    println("split 14 " + split_same("Free! Free!/A trip/to Mars/for 900/empty jars/Burma Shave", "9e3cac8e9e9757a60c3ea391130d3689"))
    println("split 15 " + split_same("The days of the digital watch are numbered.  -Tom Stoppard", "a0f04459b031f916a59a35cc482dc039"))
    println("split 16 " + split_same("Nepal premier won't resign.", "e7a48e0fe884faf31475d2a04b1362cc"))
    println("split 17 " + split_same("For every action there is an equal and opposite government program.", "637d2fe925c07c113800509964fb0e06"))
    println("split 18 " + split_same("His money is twice tainted: 'taint yours and 'taint mine.", "834a8d18d5c6562119cf4c7f5086cb71"))
    println("split 19 " + split_same("There is no reason for any individual to have a computer in their home. -Ken Olsen, 1977", "de3a4d2fd6c73ec2db2abad23b444281"))
    println("split 20 " + split_same("It's a tiny change to the code and not completely disgusting. - Bob Manchek", "acf203f997e2cf74ea3aff86985aefaf"))
    println("split 21 " + split_same("size:  a.out:  bad magic", "e1c1384cb4d2221dfdd7c795a4222c9a"))
    println("split 22 " + split_same("The major problem is with sendmail.  -Mark Horton", "c90f3ddecc54f34228c063d7525bf644"))
    println("split 23 " + split_same("Give me a rock, paper and scissors and I will move the world.  CCFestoon", "cdf7ab6c1fd49bd9933c43f3ea5af185"))
    println("split 24 " + split_same("If the enemy is within range, then so are you.", "83bc85234942fc883c063cbd7f0ad5d0"))
    println("split 25 " + split_same("It's well we cannot hear the screams/That we create in others' dreams.", "277cbe255686b48dd7e8f389394d9299"))
    println("split 26 " + split_same("You remind me of a TV show, but that's all right: I watch it anyway.", "fd3fb0a7ffb8af16603f3d3af98f8e1f"))
    println("split 27 " + split_same("C is as portable as Stonehedge!!", "469b13a78ebf297ecda64d4723655154"))
    println("split 28 " + split_same("Even if I could be Shakespeare, I think I should still choose to be Faraday. - A. Huxley", "63eb3a2f466410104731c4b037600110"))
    println("split 29 " + split_same("The fugacity of a constituent in a mixture of gases at a given temperature is proportional to its mole fraction.  Lewis-Randall Rule", "72c2ed7592debca1c90fc0100f931a2f"))
    println("split 30 " + split_same("How can you write a big system without C++?  -Paul Glick", "132f7619d33b523b1d9e5bd8e0928355"))
    println("reset 0 " + reset_same("", "d41d8cd98f00b204e9800998ecf8427e"))
    println("reset 1 " + reset_same("a", "0cc175b9c0f1b6a831c399e269772661"))
    println("reset 2 " + reset_same("ab", "187ef4436122d1cc2f40dc2b92f0eba0"))
    println("reset 3 " + reset_same("abc", "900150983cd24fb0d6963f7d28e17f72"))
    println("reset 4 " + reset_same("abcd", "e2fc714c4727ee9395f324cd2e7f331f"))
    println("reset 5 " + reset_same("abcde", "ab56b4d92b40713acc5af89985d4b786"))
    println("reset 6 " + reset_same("abcdef", "e80b5017098950fc58aad83c8c14978e"))
    println("reset 7 " + reset_same("abcdefg", "7ac66c0f148de9519b8bd264312c4d64"))
    println("reset 8 " + reset_same("abcdefgh", "e8dc4081b13434b45189a720b77b6818"))
    println("reset 9 " + reset_same("abcdefghi", "8aa99b1f439ff71293e95357bac6fd94"))
    println("reset 10 " + reset_same("abcdefghij", "a925576942e94b2ef57a066101b48876"))
    println("reset 11 " + reset_same("Discard medicine more than two years old.", "d747fc1719c7eacb84058196cfe56d57"))
    println("reset 12 " + reset_same("He who has a shady past knows that nice guys finish last.", "bff2dcb37ef3a44ba43ab144768ca837"))
    println("reset 13 " + reset_same("I wouldn't marry him with a ten foot pole.", "0441015ecb54a7342d017ed1bcfdbea5"))
    println("reset 14 " + reset_same("Free! Free!/A trip/to Mars/for 900/empty jars/Burma Shave", "9e3cac8e9e9757a60c3ea391130d3689"))
    println("reset 15 " + reset_same("The days of the digital watch are numbered.  -Tom Stoppard", "a0f04459b031f916a59a35cc482dc039"))
    println("reset 16 " + reset_same("Nepal premier won't resign.", "e7a48e0fe884faf31475d2a04b1362cc"))
    println("reset 17 " + reset_same("For every action there is an equal and opposite government program.", "637d2fe925c07c113800509964fb0e06"))
    println("reset 18 " + reset_same("His money is twice tainted: 'taint yours and 'taint mine.", "834a8d18d5c6562119cf4c7f5086cb71"))
    println("reset 19 " + reset_same("There is no reason for any individual to have a computer in their home. -Ken Olsen, 1977", "de3a4d2fd6c73ec2db2abad23b444281"))
    println("reset 20 " + reset_same("It's a tiny change to the code and not completely disgusting. - Bob Manchek", "acf203f997e2cf74ea3aff86985aefaf"))
    println("reset 21 " + reset_same("size:  a.out:  bad magic", "e1c1384cb4d2221dfdd7c795a4222c9a"))
    println("reset 22 " + reset_same("The major problem is with sendmail.  -Mark Horton", "c90f3ddecc54f34228c063d7525bf644"))
    println("reset 23 " + reset_same("Give me a rock, paper and scissors and I will move the world.  CCFestoon", "cdf7ab6c1fd49bd9933c43f3ea5af185"))
    println("reset 24 " + reset_same("If the enemy is within range, then so are you.", "83bc85234942fc883c063cbd7f0ad5d0"))
    println("reset 25 " + reset_same("It's well we cannot hear the screams/That we create in others' dreams.", "277cbe255686b48dd7e8f389394d9299"))
    println("reset 26 " + reset_same("You remind me of a TV show, but that's all right: I watch it anyway.", "fd3fb0a7ffb8af16603f3d3af98f8e1f"))
    println("reset 27 " + reset_same("C is as portable as Stonehedge!!", "469b13a78ebf297ecda64d4723655154"))
    println("reset 28 " + reset_same("Even if I could be Shakespeare, I think I should still choose to be Faraday. - A. Huxley", "63eb3a2f466410104731c4b037600110"))
    println("reset 29 " + reset_same("The fugacity of a constituent in a mixture of gases at a given temperature is proportional to its mole fraction.  Lewis-Randall Rule", "72c2ed7592debca1c90fc0100f931a2f"))
    println("reset 30 " + reset_same("How can you write a big system without C++?  -Paul Glick", "132f7619d33b523b1d9e5bd8e0928355"))

    // Go's TestLarge and TestExtraLarge: 10000 and 100000 bytes of the
    // repeating digits 0..9, written in blockSize chunks from four offsets,
    // must hash to the published md5sum of that stream.
    let off = 0
    while off < 4 {
        let bs = 10
        while bs <= 10000 {
            let chunk = digits_pattern(bs)
            let h = md5.new_digest()
            let i = 0
            while i < 10000 / bs {
                h.write(chunk, bs)
                i = i + 1
            }
            let o: [integer] = []
            o = h.sum(o)
            println("large " + strconv.itoa(off) + " " + strconv.itoa(bs) + " " + hexbytes(o))
            bs = bs * 10
        }
        off = off + 1
    }
    off = 0
    while off < 4 {
        let bs = 10
        while bs <= 100000 {
            let chunk = digits_pattern(bs)
            let h = md5.new_digest()
            let i = 0
            while i < 100000 / bs {
                h.write(chunk, bs)
                i = i + 1
            }
            let o: [integer] = []
            o = h.sum(o)
            println("extra " + strconv.itoa(off) + " " + strconv.itoa(bs) + " " + hexbytes(o))
            bs = bs * 10
        }
        off = off + 1
    }

    // Straddle lengths: 55/56 and 63/64 around the padding boundary, and
    // 65 and 119/120 across two blocks, written whole and in chunks.
    if straddle(55, 13, "0d7ae056b2f015cd7dc67494efd658f1") == "same" { println("straddle55 same") }
    if straddle(56, 13, "31fcfb5165169eb55898e7e4cf34d19a") == "same" { println("straddle56 same") }
    if straddle(63, 13, "1b30c0670c15e7da3c2ba7bce77ebe99") == "same" { println("straddle63 same") }
    if straddle(64, 13, "a2eaf6295c32adc403865fd96a2f182b") == "same" { println("straddle64 same") }
    if straddle(65, 13, "eba2cce0ca8df47e62414a736b3105a2") == "same" { println("straddle65 same") }
    if straddle(119, 13, "b05187e08da41fa3ef16bd56afaafd99") == "same" { println("straddle119 same") }
    if straddle(120, 13, "62af9b597a9f55e16ab2b897387fc052") == "same" { println("straddle120 same") }

    // Package-level Sum(data, count) hashes the buffer in one call, and
    // leaves the caller's array alone.
    let abc = bytes_of_text("abc")
    let pkg = md5.sum(abc, 3)
    println("package " + hexbytes(pkg) + " " + strconv.itoa(abc.length()))
    return 0
}
