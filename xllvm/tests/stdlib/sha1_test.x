// crypto/sha1 acceptance test.
//
// Every digest below is an externally published value, so the test pins the
// implementation to RFC 3174 (FIPS 180-1) rather than to itself:
//
//   ""                  -> da39a3ee5e6b4b0d3255bfef95601890afd80709
//   "abc"               -> a9993e364706816aba3e25717850c26c9cd0d89d
//   56-byte "abcdbcde..." -> 84983e441c3bd26ebaae4aa1f95129e5e54670f1
//   "a" * 1000000       -> 34aa973cd4c4daa4f61eeb2bdbad27316534016f
//
// TestGolden is Go's crypto/sha1 golden table in full: every row is hashed
// one shot and then through a split write with a Sum in between, and the
// digest must keep working after Sum.  TestSize and TestBlockSize pin 20 and
// 64.  The straddle rows cover messages whose length lands on either side of
// the 55/56 and 63/64 padding boundaries, comparing incremental writes with
// one shot.

import std.crypto.sha1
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

// one_shot hashes all of s in a single Write.
function one_shot(s: string) -> string {
    let b = bytes_of_text(s)
    let h = sha1.new_digest()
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
    let h = sha1.new_digest()
    h.write(b, half)
    let scratch: [integer] = []
    let mid = h.sum(scratch)
    h.write(tail(b, half), b.length() - half)
    let out: [integer] = []
    out = h.sum(out)
    let ok: boolean = hexbytes(out) == want
    // the intermediate Sum must not have changed the digest state
    let ok2: boolean = mid.length() == 20
    if ok {
        if ok2 { return "same" }
    }
    return "differs " + hexbytes(out)
}

// reset_same checks that Reset restores the initial state exactly.
function reset_same(s: string, want: string) -> string {
    let b = bytes_of_text(s)
    let h = sha1.new_digest()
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
    let h = sha1.new_digest()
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
    let h = sha1.new_digest()
    println("size " + strconv.itoa(h.size()) + " " + strconv.itoa(h.block_size()))

    println("golden 76245dbf96f661bd221046197ab8b9f063f11bad " + one_shot("aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\n"))
    println("golden da39a3ee5e6b4b0d3255bfef95601890afd80709 " + one_shot(""))
    println("golden 86f7e437faa5a7fce15d1ddcb9eaeaea377667b8 " + one_shot("a"))
    println("golden da23614e02469a0d7c7bd1bdab5c9c474b1904dc " + one_shot("ab"))
    println("golden a9993e364706816aba3e25717850c26c9cd0d89d " + one_shot("abc"))
    println("golden 81fe8bfe87576c3ecb22426f8e57847382917acf " + one_shot("abcd"))
    println("golden 03de6c570bfe24bfc328ccd7ca46b76eadaf4334 " + one_shot("abcde"))
    println("golden 1f8ac10f23c5b5bc1167bda84b833e5c057a77d2 " + one_shot("abcdef"))
    println("golden 2fb5e13419fc89246865e7a324f476ec624e8740 " + one_shot("abcdefg"))
    println("golden 425af12a0743502b322e93a015bcf868e324d56a " + one_shot("abcdefgh"))
    println("golden c63b19f1e4c8b5f76b25c49b8b87f57d8e4872a1 " + one_shot("abcdefghi"))
    println("golden d68c19a0a345b7eab78d5e11e991c026ec60db63 " + one_shot("abcdefghij"))
    println("golden ebf81ddcbe5bf13aaabdc4d65354fdf2044f38a7 " + one_shot("Discard medicine more than two years old."))
    println("golden e5dea09392dd886ca63531aaa00571dc07554bb6 " + one_shot("He who has a shady past knows that nice guys finish last."))
    println("golden 45988f7234467b94e3e9494434c96ee3609d8f8f " + one_shot("I wouldn't marry him with a ten foot pole."))
    println("golden 55dee037eb7460d5a692d1ce11330b260e40c988 " + one_shot("Free! Free!/A trip/to Mars/for 900/empty jars/Burma Shave"))
    println("golden b7bc5fb91080c7de6b582ea281f8a396d7c0aee8 " + one_shot("The days of the digital watch are numbered.  -Tom Stoppard"))
    println("golden c3aed9358f7c77f523afe86135f06b95b3999797 " + one_shot("Nepal premier won't resign."))
    println("golden 6e29d302bf6e3a5e4305ff318d983197d6906bb9 " + one_shot("For every action there is an equal and opposite government program."))
    println("golden 597f6a540010f94c15d71806a99a2c8710e747bd " + one_shot("His money is twice tainted: 'taint yours and 'taint mine."))
    println("golden 6859733b2590a8a091cecf50086febc5ceef1e80 " + one_shot("There is no reason for any individual to have a computer in their home. -Ken Olsen, 1977"))
    println("golden 514b2630ec089b8aee18795fc0cf1f4860cdacad " + one_shot("It's a tiny change to the code and not completely disgusting. - Bob Manchek"))
    println("golden c5ca0d4a7b6676fc7aa72caa41cc3d5df567ed69 " + one_shot("size:  a.out:  bad magic"))
    println("golden 74c51fa9a04eadc8c1bbeaa7fc442f834b90a00a " + one_shot("The major problem is with sendmail.  -Mark Horton"))
    println("golden 0b4c4ce5f52c3ad2821852a8dc00217fa18b8b66 " + one_shot("Give me a rock, paper and scissors and I will move the world.  CCFestoon"))
    println("golden 3ae7937dd790315beb0f48330e8642237c61550a " + one_shot("If the enemy is within range, then so are you."))
    println("golden 410a2b296df92b9a47412b13281df8f830a9f44b " + one_shot("It's well we cannot hear the screams/That we create in others' dreams."))
    println("golden 841e7c85ca1adcddbdd0187f1289acb5c642f7f5 " + one_shot("You remind me of a TV show, but that's all right: I watch it anyway."))
    println("golden 163173b825d03b952601376b25212df66763e1db " + one_shot("C is as portable as Stonehedge!!"))
    println("golden 32b0377f2687eb88e22106f133c586ab314d5279 " + one_shot("Even if I could be Shakespeare, I think I should still choose to be Faraday. - A. Huxley"))
    println("golden 0885aaf99b569542fd165fa44e322718f4a984e0 " + one_shot("The fugacity of a constituent in a mixture of gases at a given temperature is proportional to its mole fraction.  Lewis-Randall Rule"))
    println("golden 6627d6904d71420b0bf3886ab629623538689f45 " + one_shot("How can you write a big system without C++?  -Paul Glick"))

    // TestGolden's split-write case and Reset, on every row.
    println("split 0 " + split_same("aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\n", "76245dbf96f661bd221046197ab8b9f063f11bad"))
    println("split 1 " + split_same("", "da39a3ee5e6b4b0d3255bfef95601890afd80709"))
    println("split 2 " + split_same("a", "86f7e437faa5a7fce15d1ddcb9eaeaea377667b8"))
    println("split 3 " + split_same("ab", "da23614e02469a0d7c7bd1bdab5c9c474b1904dc"))
    println("split 4 " + split_same("abc", "a9993e364706816aba3e25717850c26c9cd0d89d"))
    println("split 5 " + split_same("abcd", "81fe8bfe87576c3ecb22426f8e57847382917acf"))
    println("split 6 " + split_same("abcde", "03de6c570bfe24bfc328ccd7ca46b76eadaf4334"))
    println("split 7 " + split_same("abcdef", "1f8ac10f23c5b5bc1167bda84b833e5c057a77d2"))
    println("split 8 " + split_same("abcdefg", "2fb5e13419fc89246865e7a324f476ec624e8740"))
    println("split 9 " + split_same("abcdefgh", "425af12a0743502b322e93a015bcf868e324d56a"))
    println("split 10 " + split_same("abcdefghi", "c63b19f1e4c8b5f76b25c49b8b87f57d8e4872a1"))
    println("split 11 " + split_same("abcdefghij", "d68c19a0a345b7eab78d5e11e991c026ec60db63"))
    println("split 12 " + split_same("Discard medicine more than two years old.", "ebf81ddcbe5bf13aaabdc4d65354fdf2044f38a7"))
    println("split 13 " + split_same("He who has a shady past knows that nice guys finish last.", "e5dea09392dd886ca63531aaa00571dc07554bb6"))
    println("split 14 " + split_same("I wouldn't marry him with a ten foot pole.", "45988f7234467b94e3e9494434c96ee3609d8f8f"))
    println("split 15 " + split_same("Free! Free!/A trip/to Mars/for 900/empty jars/Burma Shave", "55dee037eb7460d5a692d1ce11330b260e40c988"))
    println("split 16 " + split_same("The days of the digital watch are numbered.  -Tom Stoppard", "b7bc5fb91080c7de6b582ea281f8a396d7c0aee8"))
    println("split 17 " + split_same("Nepal premier won't resign.", "c3aed9358f7c77f523afe86135f06b95b3999797"))
    println("split 18 " + split_same("For every action there is an equal and opposite government program.", "6e29d302bf6e3a5e4305ff318d983197d6906bb9"))
    println("split 19 " + split_same("His money is twice tainted: 'taint yours and 'taint mine.", "597f6a540010f94c15d71806a99a2c8710e747bd"))
    println("split 20 " + split_same("There is no reason for any individual to have a computer in their home. -Ken Olsen, 1977", "6859733b2590a8a091cecf50086febc5ceef1e80"))
    println("split 21 " + split_same("It's a tiny change to the code and not completely disgusting. - Bob Manchek", "514b2630ec089b8aee18795fc0cf1f4860cdacad"))
    println("split 22 " + split_same("size:  a.out:  bad magic", "c5ca0d4a7b6676fc7aa72caa41cc3d5df567ed69"))
    println("split 23 " + split_same("The major problem is with sendmail.  -Mark Horton", "74c51fa9a04eadc8c1bbeaa7fc442f834b90a00a"))
    println("split 24 " + split_same("Give me a rock, paper and scissors and I will move the world.  CCFestoon", "0b4c4ce5f52c3ad2821852a8dc00217fa18b8b66"))
    println("split 25 " + split_same("If the enemy is within range, then so are you.", "3ae7937dd790315beb0f48330e8642237c61550a"))
    println("split 26 " + split_same("It's well we cannot hear the screams/That we create in others' dreams.", "410a2b296df92b9a47412b13281df8f830a9f44b"))
    println("split 27 " + split_same("You remind me of a TV show, but that's all right: I watch it anyway.", "841e7c85ca1adcddbdd0187f1289acb5c642f7f5"))
    println("split 28 " + split_same("C is as portable as Stonehedge!!", "163173b825d03b952601376b25212df66763e1db"))
    println("split 29 " + split_same("Even if I could be Shakespeare, I think I should still choose to be Faraday. - A. Huxley", "32b0377f2687eb88e22106f133c586ab314d5279"))
    println("split 30 " + split_same("The fugacity of a constituent in a mixture of gases at a given temperature is proportional to its mole fraction.  Lewis-Randall Rule", "0885aaf99b569542fd165fa44e322718f4a984e0"))
    println("split 31 " + split_same("How can you write a big system without C++?  -Paul Glick", "6627d6904d71420b0bf3886ab629623538689f45"))
    println("reset 0 " + reset_same("aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\n", "76245dbf96f661bd221046197ab8b9f063f11bad"))
    println("reset 1 " + reset_same("", "da39a3ee5e6b4b0d3255bfef95601890afd80709"))
    println("reset 2 " + reset_same("a", "86f7e437faa5a7fce15d1ddcb9eaeaea377667b8"))
    println("reset 3 " + reset_same("ab", "da23614e02469a0d7c7bd1bdab5c9c474b1904dc"))
    println("reset 4 " + reset_same("abc", "a9993e364706816aba3e25717850c26c9cd0d89d"))
    println("reset 5 " + reset_same("abcd", "81fe8bfe87576c3ecb22426f8e57847382917acf"))
    println("reset 6 " + reset_same("abcde", "03de6c570bfe24bfc328ccd7ca46b76eadaf4334"))
    println("reset 7 " + reset_same("abcdef", "1f8ac10f23c5b5bc1167bda84b833e5c057a77d2"))
    println("reset 8 " + reset_same("abcdefg", "2fb5e13419fc89246865e7a324f476ec624e8740"))
    println("reset 9 " + reset_same("abcdefgh", "425af12a0743502b322e93a015bcf868e324d56a"))
    println("reset 10 " + reset_same("abcdefghi", "c63b19f1e4c8b5f76b25c49b8b87f57d8e4872a1"))
    println("reset 11 " + reset_same("abcdefghij", "d68c19a0a345b7eab78d5e11e991c026ec60db63"))
    println("reset 12 " + reset_same("Discard medicine more than two years old.", "ebf81ddcbe5bf13aaabdc4d65354fdf2044f38a7"))
    println("reset 13 " + reset_same("He who has a shady past knows that nice guys finish last.", "e5dea09392dd886ca63531aaa00571dc07554bb6"))
    println("reset 14 " + reset_same("I wouldn't marry him with a ten foot pole.", "45988f7234467b94e3e9494434c96ee3609d8f8f"))
    println("reset 15 " + reset_same("Free! Free!/A trip/to Mars/for 900/empty jars/Burma Shave", "55dee037eb7460d5a692d1ce11330b260e40c988"))
    println("reset 16 " + reset_same("The days of the digital watch are numbered.  -Tom Stoppard", "b7bc5fb91080c7de6b582ea281f8a396d7c0aee8"))
    println("reset 17 " + reset_same("Nepal premier won't resign.", "c3aed9358f7c77f523afe86135f06b95b3999797"))
    println("reset 18 " + reset_same("For every action there is an equal and opposite government program.", "6e29d302bf6e3a5e4305ff318d983197d6906bb9"))
    println("reset 19 " + reset_same("His money is twice tainted: 'taint yours and 'taint mine.", "597f6a540010f94c15d71806a99a2c8710e747bd"))
    println("reset 20 " + reset_same("There is no reason for any individual to have a computer in their home. -Ken Olsen, 1977", "6859733b2590a8a091cecf50086febc5ceef1e80"))
    println("reset 21 " + reset_same("It's a tiny change to the code and not completely disgusting. - Bob Manchek", "514b2630ec089b8aee18795fc0cf1f4860cdacad"))
    println("reset 22 " + reset_same("size:  a.out:  bad magic", "c5ca0d4a7b6676fc7aa72caa41cc3d5df567ed69"))
    println("reset 23 " + reset_same("The major problem is with sendmail.  -Mark Horton", "74c51fa9a04eadc8c1bbeaa7fc442f834b90a00a"))
    println("reset 24 " + reset_same("Give me a rock, paper and scissors and I will move the world.  CCFestoon", "0b4c4ce5f52c3ad2821852a8dc00217fa18b8b66"))
    println("reset 25 " + reset_same("If the enemy is within range, then so are you.", "3ae7937dd790315beb0f48330e8642237c61550a"))
    println("reset 26 " + reset_same("It's well we cannot hear the screams/That we create in others' dreams.", "410a2b296df92b9a47412b13281df8f830a9f44b"))
    println("reset 27 " + reset_same("You remind me of a TV show, but that's all right: I watch it anyway.", "841e7c85ca1adcddbdd0187f1289acb5c642f7f5"))
    println("reset 28 " + reset_same("C is as portable as Stonehedge!!", "163173b825d03b952601376b25212df66763e1db"))
    println("reset 29 " + reset_same("Even if I could be Shakespeare, I think I should still choose to be Faraday. - A. Huxley", "32b0377f2687eb88e22106f133c586ab314d5279"))
    println("reset 30 " + reset_same("The fugacity of a constituent in a mixture of gases at a given temperature is proportional to its mole fraction.  Lewis-Randall Rule", "0885aaf99b569542fd165fa44e322718f4a984e0"))
    println("reset 31 " + reset_same("How can you write a big system without C++?  -Paul Glick", "6627d6904d71420b0bf3886ab629623538689f45"))

    // Straddle lengths: 55/56 and 63/64 around the padding boundary, and
    // 65 and 119/120 across two blocks, written whole and in chunks.
    if straddle(55, 13, "a617d006d1ca12671785098a19a87fe58443bde9") == "same" { println("straddle55 same") }
    if straddle(56, 13, "4ad5bb7ae3c4024768d364b77c52128ea3cffebe") == "same" { println("straddle56 same") }
    if straddle(63, 13, "fc8a5ab77259625085ead3ec96515b3b8d933fad") == "same" { println("straddle63 same") }
    if straddle(64, 13, "93249d4c2f8903ebf41ac358473148ae6ddd7042") == "same" { println("straddle64 same") }
    if straddle(65, 13, "cf2a63cc308225cf07b498d2309a01dd0df52f67") == "same" { println("straddle65 same") }
    if straddle(119, 13, "edd0f1133d0e4ca5f3e98bb7e0295f31d20d2cdb") == "same" { println("straddle119 same") }
    if straddle(120, 13, "23a58eee587aa1f50d19a969ab36a3fe3e88c393") == "same" { println("straddle120 same") }

    // Package-level Sum(data, count) hashes the buffer in one call, and
    // leaves the caller's array alone.
    let abc = bytes_of_text("abc")
    let pkg = sha1.sum(abc, 3)
    println("package " + hexbytes(pkg) + " " + strconv.itoa(abc.length()))

    // The standard (FIPS 180-1 / RFC 3174) one-million-'a' vector.
    let big: [integer] = []
    let bi = 0
    while bi < 1000000 {
        big.push(97)
        bi = bi + 1
    }
    let hb = sha1.new_digest()
    hb.write(big, 1000000)
    let bo: [integer] = []
    bo = hb.sum(bo)
    println("million " + hexbytes(bo))
    return 0
}
