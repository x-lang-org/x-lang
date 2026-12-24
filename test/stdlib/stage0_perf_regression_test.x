import bigint
import regex
import strings
import testing

function expect_bigint(result: Result<BigInt, Error>, expected: string, label: string) {
    when result is {
        Result.ok(value: v) => { testing.equal(bigint.to_string(v), expected, label) }
        Result.error(problem: e) => { testing.fail(label + ": unexpected error " + e.message) }
    }
}

function expect_text(result: Result<string, Error>, expected: string, label: string) {
    when result is {
        Result.ok(value: v) => { testing.equal(v, expected, label) }
        Result.error(problem: e) => { testing.fail(label + ": unexpected error " + e.message) }
    }
}

function reverse_complement(text: string) -> string {
    let mutable mut_out = new_string_builder()
    let mutable i = text.length() - 1
    while i >= 0 {
        let code = text[i] as integer
        let mutable mut_c = code
        if code == 65 or code == 97 then { mut_c = 84 }
        else if code == 84 or code == 116 or code == 85 or code == 117 then { mut_c = 65 }
        else if code == 67 or code == 99 then { mut_c = 71 }
        else if code == 71 or code == 103 then { mut_c = 67 }
        else if code == 82 or code == 114 then { mut_c = 89 }
        else if code == 89 or code == 121 then { mut_c = 82 }
        else if code == 75 or code == 107 then { mut_c = 77 }
        else if code == 77 or code == 109 then { mut_c = 75 }
        else if code == 66 or code == 98 then { mut_c = 86 }
        else if code == 68 or code == 100 then { mut_c = 72 }
        else if code == 72 or code == 104 then { mut_c = 68 }
        else if code == 86 or code == 118 then { mut_c = 66 }
        mut_out.append_char(mut_c as character)
        i -= 1
    }
    return mut_out.to_string()
}

function main() {
    // --------------------------------------------------------- bigint
    let huge_text = "1234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890"
    let huge = bigint.parse(huge_text)
    testing.equal(bigint.to_string(huge), huge_text, "bigint decimal roundtrip 100 digits")
    testing.equal(bigint.to_string(bigint.negate(huge)), "-" + huge_text, "bigint negative roundtrip")
    testing.equal(bigint.to_string(bigint.from_integer(-123456789)), "-123456789", "from_integer large negative")
    testing.equal(bigint.to_string(bigint.from_integer(1000000000000)), "1000000000000", "from_integer multi-limb")
    testing.equal(bigint.to_string(bigint.parse("000000000000000000000000000000000000000000000000000000000000")), "0", "parse leading zeros")
    testing.equal(bigint.to_string(bigint.parse("-0")), "0", "parse negative zero")

    let big_a = bigint.parse("100000000000000000000000000000000000000000000000000000000000")
    let big_b = bigint.parse("99999999999999999999999999999999999999999999999999")
    testing.equal(bigint.to_string(bigint.add(big_a, big_b)), "100000000099999999999999999999999999999999999999999999999999")
    testing.equal(bigint.to_string(bigint.sub(big_a, big_b)), "99999999900000000000000000000000000000000000000000000000001")
    testing.equal(bigint.to_string(bigint.sub(big_b, big_a)), "-99999999900000000000000000000000000000000000000000000000001")
    testing.equal(bigint.to_string(bigint.mul(big_a, big_a)), "10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000")
    testing.equal(bigint.to_string(bigint.mul(big_b, bigint.from_integer(-1))), "-99999999999999999999999999999999999999999999999999")

    let dividend = bigint.parse("123456789012345678901234567890123456789012345678901234567890")
    let divisor = bigint.parse("987654321098765432109876543210")
    testing.equal(bigint.to_string(bigint.div(dividend, divisor)), "124999998860937500014238281249")
    testing.equal(bigint.to_string(bigint.mod(dividend, divisor)), "935329860093532986009353298600")
    testing.equal(bigint.to_string(bigint.div(bigint.from_integer(-100), bigint.from_integer(7))), "-14")
    testing.equal(bigint.to_string(bigint.mod(bigint.from_integer(-100), bigint.from_integer(7))), "-2")

    let mutable q = bigint.from_integer(0)
    let mutable r = bigint.from_integer(0)
    bigint.divmod_into(q, r, dividend, divisor)
    testing.equal(bigint.to_string(q), "124999998860937500014238281249")
    testing.equal(bigint.to_string(r), "935329860093532986009353298600")

    testing.equal(bigint.bit_length(huge), 330)
    testing.equal(bigint.trailing_zero_bits(bigint.parse("100000000000000000000000000000000000000000000000000000000000")), 59)
    testing.equal(bigint.bit(bigint.from_integer(255), 7), 1)
    testing.equal(bigint.bit(bigint.from_integer(255), 8), 0)
    testing.equal(bigint.bit(bigint.parse("18446744073709551616"), 64), 1)
    testing.equal(bigint.trailing_zero_bits(bigint.from_integer(0)), 0)
    testing.equal(bigint.bit_length(bigint.from_integer(0)), 0)
    testing.equal(bigint.to_string(bigint.pow(bigint.from_integer(2), 100)), "1267650600228229401496703205376")
    testing.equal(bigint.to_string(bigint.gcd(bigint.parse("12345678901234567890"), bigint.parse("9876543210987654321"))), "90000000009")
    testing.equal(bigint.to_string(bigint.sqrt(bigint.parse("152415787532388367501905199875019052100"))), "12345678901234567890")
    expect_text(bigint.to_string_base(huge, 16), "241fc1742fe8d29593a6afe52b31741cfe5a7f8e67e477381be47851641ef7bf14baccff196ce3f0ad2", "bigint to_string_base 16")
    expect_bigint(bigint.parse_base("241fc1742fe8d29593a6afe52b31741cfe5a7f8e67e477381be47851641ef7bf14baccff196ce3f0ad2", 16), huge_text, "bigint parse_base 16")

    // --------------------------------------------------------- regex
    let raw = ">header\n" +
        "agggtaaa\n" +
        "tttaccct\n" +
        ">second\n" +
        "aaggtaaa\n" +
        "tttaccgt\n" +
        ">third\n" +
        "cgggtaaa\n" +
        "tttacccacg\n"
    let sequence = regex.replace(">[^\\n]*\\n|\\n", raw, "")
    testing.equal(sequence, "agggtaaatttaccctaaggtaaatttaccgtcgggtaaatttacccacg", "regex replace strip headers")
    testing.equal(regex.count("agggtaaa|tttaccct", sequence), 2, "regex count alternation")
    testing.equal(regex.count("[cgt]gggtaaa|tttaccc[acg]", sequence), 2, "regex count class alternating")
    testing.equal(regex.count("a[act]ggtaaa|tttacc[agt]t", sequence), 2, "regex count alternation with classes")
    testing.equal(regex.count("a*", "baaab"), 4, "regex count zero-length matches")
    testing.is_true(regex.contains("b+", "abbc"), "regex contains")
    testing.is_false(regex.contains("b+", "ac"), "regex not contains")
    testing.is_true(regex.full_match("[0-9]+", "12345"), "regex full match")
    testing.is_false(regex.full_match("[0-9]+", "123a"), "regex full match rejects")
    let found = regex.find("a(b|c)+d", "xxabcbcdyy", 0)
    testing.is_true(found.found, "regex find group")
    testing.equal(found.start, 2, "regex find start")
    testing.equal(found.end, 8, "regex find end")
    let missing = regex.find("z+", "abc", 0)
    testing.is_false(missing.found, "regex find missing")
    testing.equal(regex.replace("a(\\d+)b", "a12b a345b", "<X>"), "<X> <X>", "regex replace global")
    testing.equal(regex.replace("^", "abc", "#"), "#abc", "regex replace zero-length at start")
    let parts = regex.split("[,;]+", "a,,b;c")
    testing.equal(parts.length(), 3, "regex split length")
    testing.equal(parts[0], "a", "regex split 0")
    testing.equal(parts[1], "b", "regex split 1")
    testing.equal(parts[2], "c", "regex split 2")
    let all = regex.find_all("ab", "ababab")
    testing.equal(all.length(), 3, "regex find_all")
    testing.equal(all[2].start, 4, "regex find_all offset")
    testing.equal(regex.quote("a.b*c"), "a\\.b\\*c", "regex quote")

    // --------------------------------------------------------- strings
    let text = "ACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGT"
    testing.equal(strings.reverse("abcdef"), "fedcba", "strings reverse")
    testing.equal(strings.reverse(text), "TGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCATGCA", "strings reverse sequence")
    testing.equal(reverse_complement(text), "ACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGTACGT", "reverse complement palindrome")
    testing.equal(reverse_complement("AAAAACCCCCGGGGGTTTTT"), "AAAAACCCCCGGGGGTTTTT", "reverse complement generic")
    testing.equal(reverse_complement("AaCcGgTtRrYyKkMmBbDdHhVvNn"), "nNBBDDHHVVKKMMRRYYAACCGGTT", "reverse complement IUB")
    testing.equal(strings.count("banana", "na"), 2, "strings count overlaps")
    testing.equal(strings.count("abc", ""), 4, "strings count empty needle")
    testing.equal(strings.replace("ababab", "ab", "X"), "XXX", "strings replace")
    testing.equal(strings.contains("hello world", "lo wo"), true, "strings contains")
    testing.equal(strings.repeat("ab", 3), "ababab", "strings repeat")
    testing.equal(strings.join(["a", "b", "c"], ","), "a,b,c", "strings join")
    testing.equal(strings.to_upper("abc"), "ABC", "strings to_upper")
    testing.equal(strings.to_lower("ABC"), "abc", "strings to_lower")
    testing.equal(strings.trim("  hi  "), "hi", "strings trim")
    testing.equal(strings.compare("abc", "abd"), -1, "strings compare")
    print("stage0 perf regression ok")
}
