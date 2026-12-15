// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/regexp/example_test.x
module regexp_test

import fmt
import regexp
import strings

export function example() {
    let mutable valid_id = regexp::must_compile("^[a-z]+\\[[0-9]+\\]$")
    fmt::println(valid_id.match_string("adam[23]"))
    fmt::println(valid_id.match_string("eve[7]"))
    fmt::println(valid_id.match_string("Job[48]"))
    fmt::println(valid_id.match_string("snakey"))
}

export function example_match() {
    let (mutable matched, mutable err) = regexp::match("foo.*", "seafood" as [byte])
    fmt::println(matched, err)
    (matched, err) = regexp::match("bar.*", "seafood" as [byte])
    fmt::println(matched, err)
    (matched, err) = regexp::match("a(b", "seafood" as [byte])
    fmt::println(matched, err)
}

export function example_match_string() {
    let (mutable matched, mutable err) = regexp::match_string("foo.*", "seafood")
    fmt::println(matched, err)
    (matched, err) = regexp::match_string("bar.*", "seafood")
    fmt::println(matched, err)
    (matched, err) = regexp::match_string("a(b", "seafood")
    fmt::println(matched, err)
}

export function example_quote_meta() {
    fmt::println(regexp::quote_meta("Escaping symbols like: .+*?()|[]{}^$"))
}

export function example_regexp_find() {
    let mutable re = regexp::must_compile("foo.?")
    fmt::printf("%q\n", re.find("seafood fool" as [byte]))
}

export function example_regexp_find_all() {
    let mutable re = regexp::must_compile("foo.?")
    fmt::printf("%q\n", re.find_all("seafood fool" as [byte], -1))
}

export function example_regexp_find_all_submatch() {
    let mutable re = regexp::must_compile("foo(.?)")
    fmt::printf("%q\n", re.find_all_submatch("seafood fool" as [byte], -1))
}

export function example_regexp_find_submatch() {
    let mutable re = regexp::must_compile("foo(.?)")
    fmt::printf("%q\n", re.find_submatch("seafood fool" as [byte]))
}

export function example_regexp_match() {
    let mutable re = regexp::must_compile("foo.?")
    fmt::println(re.match("seafood fool" as [byte]))
    fmt::println(re.match("something else" as [byte]))
}

export function example_regexp_find_string() {
    let mutable re = regexp::must_compile("foo.?")
    fmt::printf("%q\n", re.find_string("seafood fool"))
    fmt::printf("%q\n", re.find_string("meat"))
}

export function example_regexp_find_string_index() {
    let mutable re = regexp::must_compile("ab?")
    fmt::println(re.find_string_index("tablett"))
    fmt::println(re.find_string_index("foo") == nil)
}

export function example_regexp_find_string_submatch() {
    let mutable re = regexp::must_compile("a(x*)b(y|z)c")
    fmt::printf("%q\n", re.find_string_submatch("-axxxbyc-"))
    fmt::printf("%q\n", re.find_string_submatch("-abzc-"))
}

export function example_regexp_find_all_string() {
    let mutable re = regexp::must_compile("a.")
    fmt::println(re.find_all_string("paranormal", -1))
    fmt::println(re.find_all_string("paranormal", 2))
    fmt::println(re.find_all_string("graal", -1))
    fmt::println(re.find_all_string("none", -1))
}

export function example_regexp_find_all_string_submatch() {
    let mutable re = regexp::must_compile("a(x*)b")
    fmt::printf("%q\n", re.find_all_string_submatch("-ab-", -1))
    fmt::printf("%q\n", re.find_all_string_submatch("-axxb-", -1))
    fmt::printf("%q\n", re.find_all_string_submatch("-ab-axb-", -1))
    fmt::printf("%q\n", re.find_all_string_submatch("-axxb-ab-", -1))
}

export function example_regexp_find_all_string_submatch_index() {
    let mutable re = regexp::must_compile("a(x*)b")
    fmt::println(re.find_all_string_submatch_index("-ab-", -1))
    fmt::println(re.find_all_string_submatch_index("-axxb-", -1))
    fmt::println(re.find_all_string_submatch_index("-ab-axb-", -1))
    fmt::println(re.find_all_string_submatch_index("-axxb-ab-", -1))
    fmt::println(re.find_all_string_submatch_index("-foo-", -1))
}

export function example_regexp_find_submatch_index() {
    let mutable re = regexp::must_compile("a(x*)b")
    fmt::println(re.find_submatch_index("-ab-" as [byte]))
    fmt::println(re.find_submatch_index("-axxb-" as [byte]))
    fmt::println(re.find_submatch_index("-ab-axb-" as [byte]))
    fmt::println(re.find_submatch_index("-axxb-ab-" as [byte]))
    fmt::println(re.find_submatch_index("-foo-" as [byte]))
}

export function example_regexp_longest() {
    let mutable re = regexp::must_compile("a(|b)")
    fmt::println(re.find_string("ab"))
    re.longest()
    fmt::println(re.find_string("ab"))
}

export function example_regexp_match_string() {
    let mutable re = regexp::must_compile("(gopher){2}")
    fmt::println(re.match_string("gopher"))
    fmt::println(re.match_string("gophergopher"))
    fmt::println(re.match_string("gophergophergopher"))
}

export function example_regexp_num_subexp() {
    let mutable re0 = regexp::must_compile("a.")
    fmt::printf("%d\n", re0.num_subexp())
    let mutable re = regexp::must_compile("(.*)((a)b)(.*)a")
    fmt::println(re.num_subexp())
}

export function example_regexp_replace_all() {
    let mutable re = regexp::must_compile("a(x*)b")
    fmt::printf("%s\n", re.replace_all("-ab-axxb-" as [byte], "T" as [byte]))
    fmt::printf("%s\n", re.replace_all("-ab-axxb-" as [byte], "$1" as [byte]))
    fmt::printf("%s\n", re.replace_all("-ab-axxb-" as [byte], "$1W" as [byte]))
    fmt::printf("%s\n", re.replace_all("-ab-axxb-" as [byte], "${1}W" as [byte]))
    let mutable re2 = regexp::must_compile("a(?P<1W>x*)b")
    fmt::printf("%s\n", re2.replace_all("-ab-axxb-" as [byte], "$1W" as [byte]))
    fmt::printf("%s\n", re2.replace_all("-ab-axxb-" as [byte], "${1}W" as [byte]))
}

export function example_regexp_replace_all_literal_string() {
    let mutable re = regexp::must_compile("a(x*)b")
    fmt::println(re.replace_all_literal_string("-ab-axxb-", "T"))
    fmt::println(re.replace_all_literal_string("-ab-axxb-", "$1"))
    fmt::println(re.replace_all_literal_string("-ab-axxb-", "${1}"))
}

export function example_regexp_replace_all_string() {
    let mutable re = regexp::must_compile("a(x*)b")
    fmt::println(re.replace_all_string("-ab-axxb-", "T"))
    fmt::println(re.replace_all_string("-ab-axxb-", "$1"))
    fmt::println(re.replace_all_string("-ab-axxb-", "$1W"))
    fmt::println(re.replace_all_string("-ab-axxb-", "${1}W"))
    let mutable re2 = regexp::must_compile("a(?P<1W>x*)b")
    fmt::printf("%s\n", re2.replace_all_string("-ab-axxb-", "$1W"))
    fmt::println(re.replace_all_string("-ab-axxb-", "${1}W"))
}

export function example_regexp_replace_all_string_func() {
    let mutable re = regexp::must_compile("[^aeiou]")
    fmt::println(re.replace_all_string_func("seafood fool", strings::to_upper))
}

export function example_regexp_subexp_names() {
    let mutable re = regexp::must_compile("(?P<first>[a-zA-Z]+) (?P<last>[a-zA-Z]+)")
    fmt::println(re.match_string("Alan Turing"))
    fmt::printf("%q\n", re.subexp_names())
    let reversed = fmt::sprintf("${%s} ${%s}", re.subexp_names()[2], re.subexp_names()[1])
    fmt::println(reversed)
    fmt::println(re.replace_all_string("Alan Turing", reversed))
}

export function example_regexp_subexp_index() {
    let mutable re = regexp::must_compile("(?P<first>[a-zA-Z]+) (?P<last>[a-zA-Z]+)")
    fmt::println(re.match_string("Alan Turing"))
    let matches = re.find_string_submatch("Alan Turing")
    let last_index = re.subexp_index("last")
    fmt::printf("last => %d\n", last_index)
    fmt::println(matches[last_index])
}

export function example_regexp_split() {
    let mutable a = regexp::must_compile("a")
    fmt::println(a.split("banana", -1))
    fmt::println(a.split("banana", 0))
    fmt::println(a.split("banana", 1))
    fmt::println(a.split("banana", 2))
    let mutable zp = regexp::must_compile("z+")
    fmt::println(zp.split("pizza", -1))
    fmt::println(zp.split("pizza", 0))
    fmt::println(zp.split("pizza", 1))
    fmt::println(zp.split("pizza", 2))
}

export function example_regexp_expand() {
    let content = "\n\t# comment line\n\toption1: value1\n\toption2: value2\n\n\t# another comment line\n\toption3: value3\n" as [byte]
    let mutable pattern = regexp::must_compile("(?m)(?P<key>\\w+):\\s+(?P<value>\\w+)$")
    let template = "$key=$value\n" as [byte]
    let mutable result = ([byte])::with_length(0)
    for submatches in pattern.find_all_submatch_index(content, -1) {
        result = pattern.expand(result, template, content, submatches)
    }
    fmt::println(result as string)
}

export function example_regexp_expand_string() {
    let content = "\n\t# comment line\n\toption1: value1\n\toption2: value2\n\n\t# another comment line\n\toption3: value3\n"
    let mutable pattern = regexp::must_compile("(?m)(?P<key>\\w+):\\s+(?P<value>\\w+)$")
    let template = "$key=$value\n"
    let mutable result = ([byte])::with_length(0)
    for submatches in pattern.find_all_string_submatch_index(content, -1) {
        result = pattern.expand_string(result, template, content, submatches)
    }
    fmt::println(result as string)
}

export function example_regexp_find_index() {
    let content = "\n\t# comment line\n\toption1: value1\n\toption2: value2\n" as [byte]
    let mutable pattern = regexp::must_compile("(?m)(?P<key>\\w+):\\s+(?P<value>\\w+)$")
    let loc = pattern.find_index(content)
    fmt::println(loc)
    fmt::println(content[loc[0]..<loc[1]] as string)
}

export function example_regexp_find_all_submatch_index() {
    let content = "\n\t# comment line\n\toption1: value1\n\toption2: value2\n" as [byte]
    let mutable pattern = regexp::must_compile("(?m)(?P<key>\\w+):\\s+(?P<value>\\w+)$")
    let all_indexes = pattern.find_all_submatch_index(content, -1)
    for loc in all_indexes {
        fmt::println(loc)
        fmt::println(content[loc[0]..<loc[1]] as string)
        fmt::println(content[loc[2]..<loc[3]] as string)
        fmt::println(content[loc[4]..<loc[5]] as string)
    }
}

export function example_regexp_find_all_index() {
    let content = "London" as [byte]
    let mutable re = regexp::must_compile("o.")
    fmt::println(re.find_all_index(content, 1))
    fmt::println(re.find_all_index(content, -1))
}
