// strings acceptance tests.
//
// Every expected line is Go's output for the same strings.* call (package
// doc examples and strings_test.go tables), printed in X's naming:
//   strings.Count("cheese", "e") -> 3, strings.Count("five", "") -> 5
//   strings.Split("a,b,c", ",")  -> ["a" "b" "c"]   (printed joined by '|')
// Return classes stand in for Go's multi-returns.

import std.strings

function main() -> integer {
    // ---- Count / Contains ------------------------------------------------
    println(strings.count("cheese", "e"))
    println(strings.count("five", ""))
    println(strings.count("", "x"))
    println(strings.contains("seafood", "foo"))
    println(strings.contains("seafood", "bar"))
    println(strings.contains_any("golang", "xyz"))
    println(strings.contains_any("golang", "go"))
    println(strings.contains_rune("aardvark", 118))
    println(strings.has_prefix("Gopher", "Go"))
    println(strings.has_prefix("Gopher", "go"))
    println(strings.has_suffix("Amigo", "go"))
    println(strings.has_suffix("Amigo", "Go"))

    // ---- Index family ------------------------------------------------------
    println(strings.index("chicken", "ken"))
    println(strings.index("chicken", "dmr"))
    println(strings.index("chicken", ""))
    println(strings.index_byte("golang", 108))
    println(strings.index_any("chicken", "aeiouy"))
    println(strings.index_rune("chicken", 107))
    println(strings.last_index("go gopher", "go"))
    println(strings.last_index_byte("golang", 103))
    println(strings.last_index_any("go gopher", "go"))
    println(strings.last_index_rune("chicken", 99))

    // ---- Split / SplitN / SplitAfter / Fields ------------------------------
    println(strings.join(strings.split("a,b,c", ","), "|"))
    println(strings.join(strings.split("a,b,c", "x"), "|"))
    println(strings.join(strings.split_n("a,b,c", ",", 2), "|"))
    println(strings.join(strings.split_n("a,b,c", ",", 0), "|"))
    println(strings.join(strings.split_after("a,b,c", ","), "|"))
    println(strings.join(strings.split_after_n("a,b,c", ",", 2), "|"))
    println(strings.join(strings.fields("  foo bar  baz   "), "|"))
    println(strings.join(strings.fields(""), "|"))

    // ---- Join / Repeat -----------------------------------------------------
    let elems: [string] = []
    elems.push("a")
    elems.push("b")
    elems.push("c")
    println(strings.join(elems, "-"))
    let none: [string] = []
    println(strings.join(none, "-"))
    println(strings.repeat("na", 2))
    println(strings.repeat("na", 0))
    // Deviation: Go's Repeat panics on a negative count; X has no panic, so
    // repeat returns "".  Not compared here.
    println("[" + strings.repeat("x", 3) + "]")

    // ---- Trimming ----------------------------------------------------------
    println(strings.trim_space(" \t\n hello \n\t "))
    println(strings.trim("xxhixx", "x"))
    println(strings.trim_left("xxhixx", "x"))
    println(strings.trim_right("xxhixx", "x"))
    println(strings.trim_prefix("prefix-body", "prefix-"))
    println(strings.trim_prefix("body", "prefix-"))
    println(strings.trim_suffix("body-suffix", "-suffix"))
    println(strings.trim_suffix("body", "-suffix"))

    // ---- Case / comparison -------------------------------------------------
    println(strings.to_upper("Hello, World"))
    println(strings.to_lower("Hello, World"))
    println(strings.to_title("hello"))
    println(strings.compare("a", "b"))
    println(strings.compare("b", "a"))
    println(strings.compare("a", "a"))
    println(strings.compare("abc", "ab"))
    println(strings.equal_fold("GoLang", "golang"))
    println(strings.equal_fold("abc", "abd"))
    println(strings.clone("abc"))

    // ---- Replace -----------------------------------------------------------
    println(strings.replace("oink oink oink", "k", "ky", 2))
    println(strings.replace("oink oink oink", "oink", "moo", -1))
    println(strings.replace_all("oink oink oink", "oink", "moo"))
    println(strings.replace_all("abc", "", "-"))

    // ---- Cut ---------------------------------------------------------------
    let c1 = strings.cut("a/b/c", "/")
    println(c1.before)
    println(c1.after)
    println(c1.found)
    let c2 = strings.cut("abc", "x")
    println(c2.before)
    println("[" + c2.after + "]")
    println(c2.found)
    let c3 = strings.cut_prefix("foo-bar", "foo-")
    println(c3.after)
    println(c3.found)
    let c4 = strings.cut_suffix("foo-bar", "-bar")
    println(c4.before)
    println(c4.found)

    // ---- Bytes plumbing ----------------------------------------------------
    let bytes: [integer] = []
    bytes.push(104)
    bytes.push(105)
    bytes.push(0)
    println(strings.from_bytes(bytes, 0, 2))

    0
}
