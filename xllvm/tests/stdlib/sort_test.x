import std.sort
import std.math
import std.strconv

// sort_test.x exercises every entry point of std.sort with the tables from Go's
// src/sort/sort_test.go and src/sort/search_test.go.  Go's closures are not
// available in xllvm, so sort.search/sort.find take top-level functions that
// read a mutable global (the same capture-by-reference effect).

// ---- table data (sort_test.go:21-23) ---------------------------------------

let ints_data: [integer] = [74, 59, 238, -784, 9845, 959, 905, 0, 0, 42, 7586, -5467984, 7586]
let strings_data: [string] = ["", "Hello", "foo", "bar", "foo", "f00", "%*&^*&^&", "***"]

// ---- search predicates -----------------------------------------------------

// ge_991 mirrors Go's `func(i int) bool { return i >= 991 }`.
function ge_991(i: integer) -> boolean {
    return i >= 991
}

function always_true(i: integer) -> boolean {
    return true
}

function always_false(i: integer) -> boolean {
    return false
}

// ---- search table (search_test.go:25-38) -----------------------------------

let search_data = [-10, -5, 0, 1, 2, 3, 5, 7, 11, 100, 100, 100, 1000, 10000]
let target = 0

function ge_target(i: integer) -> boolean {
    return search_data[i] >= target
}

// ---- find table (search_test.go TestFind) ----------------------------------

let find_data: [string] = []
let find_target = ""

function cmp_find(i: integer) -> integer {
    // strings.Compare(target, data[i]) without importing std.strings.
    let a = find_target
    let b = find_data[i]
    let n = string_length(a)
    let m = string_length(b)
    let limit = if n < m { n } else { m }
    let k = 0
    while k < limit {
        let ca = (a[k] as integer) & 0xFF
        let cb = (b[k] as integer) & 0xFF
        if ca < cb {
            return -1
        }
        if ca > cb {
            return 1
        }
        k = k + 1
    }
    if n < m {
        return -1
    }
    if n > m {
        return 1
    }
    return 0
}

function print_ints(x: [integer]) -> unit {
    let out = ""
    let i = 0
    while i < x.length() {
        if i > 0 {
            out = out + " "
        }
        out = out + to_string(x[i])
        i = i + 1
    }
    println("[" + out + "]")
}

function print_float(x: float) -> string {
    // Go's %v prints +Inf, -Inf, NaN.
    if math.is_nan(x) {
        return "NaN"
    }
    if math.is_inf(x, 1) {
        return "+Inf"
    }
    if math.is_inf(x, -1) {
        return "-Inf"
    }
    return strconv.format_float(x, 103, -1, 64)
}

function print_floats(x: [float]) -> unit {
    let out = ""
    let i = 0
    while i < x.length() {
        if i > 0 {
            out = out + " "
        }
        out = out + print_float(x[i])
        i = i + 1
    }
    println("[" + out + "]")
}

function print_strings(x: [string]) -> unit {
    let out = ""
    let i = 0
    while i < x.length() {
        if i > 0 {
            out = out + " "
        }
        out = out + x[i]
        i = i + 1
    }
    println("[" + out + "]")
}

function search_ints_case(label: string, x: integer, want: integer) -> unit {
    target = x
    let got = sort.search(search_data.length(), ge_target)
    if got != want {
        println("FAIL " + label + ": got " + to_string(got) + " want " + to_string(want))
    }
}

// bool_same avoids `a != b` on booleans: xllvm emits icmp ne on i1 with an
// i64 result, which fails LLVM verification.
function bool_same(a: boolean, b: boolean) -> boolean {
    if a {
        return b
    }
    return !b
}

function find_case(data: [string], t: string, want_pos: integer, want_found: boolean) -> unit {
    find_data = data
    find_target = t
    let r = sort.find(find_data.length(), cmp_find)
    if r.index != want_pos || !bool_same(r.found, want_found) {
        println("FAIL find " + t + ": got (" + to_string(r.index) + ", " + to_string(r.found) + ") want (" + to_string(want_pos) + ", " + to_string(want_found) + ")")
    }
}

function main() -> integer {
    // ---- sort_ints (TestSortIntSlice) -------------------------------------
    let a: [integer] = []
    let i = 0
    while i < ints_data.length() {
        a.push(ints_data[i])
        i = i + 1
    }
    sort.ints(a)
    print_ints(a)
    println(sort.ints_are_sorted(a))
    println(sort.ints_are_sorted(ints_data))

    // ---- empty and singleton ----------------------------------------------
    let empty: [integer] = []
    sort.ints(empty)
    println(sort.ints_are_sorted(empty))
    let one: [integer] = [7]
    sort.ints(one)
    print_ints(one)
    let two: [integer] = [2, 1]
    sort.ints(two)
    print_ints(two)
    let equal: [integer] = [5, 5, 5, 5]
    sort.ints(equal)
    print_ints(equal)
    let dups: [integer] = [3, 1, 3, 1, 3, 1, 3, 1, 3]
    sort.ints(dups)
    print_ints(dups)

    // ---- sort_float64s (TestSortFloat64Slice) -----------------------------
    let f: [float] = []
    f.push(74.3)
    f.push(59.0)
    f.push(math.inf(1))
    f.push(238.2)
    f.push(-784.0)
    f.push(2.3)
    f.push(math.nan())
    f.push(math.nan())
    f.push(math.inf(-1))
    f.push(9845.768)
    f.push(-959.7485)
    f.push(905.0)
    f.push(7.8)
    f.push(7.8)
    sort.float64s(f)
    print_floats(f)
    println(sort.float64s_are_sorted(f))
    // A NaN anywhere makes the slice unsorted until sort moves all NaNs first.
    let g: [float] = [1.0, math.nan(), 2.0]
    println(sort.float64s_are_sorted(g))
    sort.float64s(g)
    println(sort.float64s_are_sorted(g))
    // Two NaNs keep the NaN-before-everything ordering.
    let h: [float] = [math.nan(), math.nan(), -1.0, 3.0]
    sort.float64s(h)
    println(sort.float64s_are_sorted(h))
    println(math.is_nan(h[0]) && math.is_nan(h[1]))
    println(math.is_nan(h[2]) || h[2] == -1.0)

    // ---- sort_strings (TestSortStringSlice) -------------------------------
    let s: [string] = []
    i = 0
    while i < strings_data.length() {
        s.push(strings_data[i])
        i = i + 1
    }
    sort.strings(s)
    print_strings(s)
    println(sort.strings_are_sorted(s))
    println(sort.strings_are_sorted(strings_data))

    // ---- sort_search (TestSearch) -----------------------------------------
    // The Go table's n/f pairs become a target in the search_data slice.
    search_ints_case("-20", -20, 0)
    search_ints_case("-10", -10, 0)
    search_ints_case("-9", -9, 1)
    search_ints_case("-6", -6, 1)
    search_ints_case("-5", -5, 1)
    search_ints_case("3", 3, 5)
    search_ints_case("11", 11, 8)
    search_ints_case("99", 99, 9)
    search_ints_case("100", 100, 9)
    search_ints_case("101", 101, 12)
    search_ints_case("10000", 10000, 13)
    search_ints_case("10001", 10001, 14)
    println("search ok")

    // Constant predicates: always false returns n, always true returns 0.
    println(sort.search(0, always_false))
    println(sort.search(5, always_false))
    println(sort.search(5, always_true))
    println(sort.search(1000, ge_991))

    // ---- sort_search_ints / floats / strings (TestSearchWrappers) ---------
    println(sort.search_ints(search_data, 11))
    let fdata: [float] = [-3.14, 0.0, 1.0, 2.0, 1000.7]
    println(sort.search_float64s(fdata, 2.1))
    println(sort.search_float64s(fdata, 2.0))
    let sdata: [string] = ["f", "foo", "foobar", "x"]
    println(sort.search_strings(sdata, ""))
    println(sort.search_strings(sdata, "x"))
    println(sort.search_strings(sdata, "foob"))
    // Examples from example_search_test.go.
    let ex: [integer] = [1, 3, 6, 10, 15, 21, 28, 36, 45, 55]
    println(sort.search_ints(ex, 6))
    println(sort.search_ints(ex, 7))
    let exf: [float] = [1.0, 2.0, 3.3, 4.6, 6.1, 7.2, 8.0]
    println(sort.search_float64s(exf, 2.0))
    println(sort.search_float64s(exf, 0.5))
    let exs: [string] = ["apple", "banana", "cherry", "date", "fig", "grape"]
    println(sort.search_strings(exs, "banana"))
    println(sort.search_strings(exs, "coconut"))

    // ---- sort_find (TestFind) ---------------------------------------------
    let str1: [string] = ["foo"]
    let str2: [string] = ["ab", "ca"]
    let str3: [string] = ["mo", "qo", "vo"]
    let str4: [string] = ["ab", "ad", "ca", "xy"]
    let str_repeats: [string] = ["ba", "ca", "da", "da", "da", "ka", "ma", "ma", "ta"]
    let str_same: [string] = ["xx", "xx", "xx"]
    let no_strings: [string] = []

    find_case(no_strings, "foo", 0, false)
    find_case(no_strings, "", 0, false)
    find_case(str1, "foo", 0, true)
    find_case(str1, "bar", 0, false)
    find_case(str1, "zx", 1, false)
    find_case(str2, "aa", 0, false)
    find_case(str2, "ab", 0, true)
    find_case(str2, "ad", 1, false)
    find_case(str2, "ca", 1, true)
    find_case(str2, "ra", 2, false)
    find_case(str3, "bb", 0, false)
    find_case(str3, "mo", 0, true)
    find_case(str3, "nb", 1, false)
    find_case(str3, "qo", 1, true)
    find_case(str3, "tr", 2, false)
    find_case(str3, "vo", 2, true)
    find_case(str3, "xr", 3, false)
    find_case(str4, "aa", 0, false)
    find_case(str4, "ab", 0, true)
    find_case(str4, "ac", 1, false)
    find_case(str4, "ad", 1, true)
    find_case(str4, "ax", 2, false)
    find_case(str4, "ca", 2, true)
    find_case(str4, "cc", 3, false)
    find_case(str4, "dd", 3, false)
    find_case(str4, "xy", 3, true)
    find_case(str4, "zz", 4, false)
    find_case(str_repeats, "da", 2, true)
    find_case(str_repeats, "db", 5, false)
    find_case(str_repeats, "ma", 6, true)
    find_case(str_repeats, "mb", 8, false)
    find_case(str_same, "xx", 0, true)
    find_case(str_same, "ab", 0, false)
    find_case(str_same, "zz", 3, false)
    println("find ok")

    // ExampleFind output.
    let example: [string] = ["apple", "banana", "lemon", "mango", "pear", "strawberry"]
    find_data = example
    find_target = "banana"
    let r1 = sort.find(find_data.length(), cmp_find)
    println("banana " + to_string(r1.index) + " " + to_string(r1.found))
    find_target = "orange"
    let r2 = sort.find(find_data.length(), cmp_find)
    println("orange " + to_string(r2.index) + " " + to_string(r2.found))

    0
}
