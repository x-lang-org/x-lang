// std.path acceptance tests.
//
// The cases are transcribed from Go's src/path/path_test.go (cleantests,
// splittests, jointests, exttests, basetests, dirtests, isAbsTests),
// src/path/match_test.go (matchTests, all 56 rows) and every example in
// src/path/example_test.go (ExampleClean/Base/Dir/Ext/IsAbs/Join/Match/Split).
// Go's TestClean re-checks Clean(result) == result, and TestCleanMallocs is an
// allocation-count check that X cannot observe; both are reproduced here as far
// as the language allows (the idempotence half is checked, the malloc count is
// not observable and is skipped, consistent with the other stdlib ports).
//
// path.is_local is a package extension, not Go `path` API.  Go has no IsLocal
// in src/path; only path/filepath exports it, OS-dependently.  The first
// thirteen rows are Go's islocaltests (the Unix rule) exactly; the rest pin the
// same rule for slash-separated input that looks Windows-shaped (drive letter
// or UNC).  Under this rule such names are ordinary relative names, because
// '\\' is not a separator and 'C:' is not a volume here; Windows-specific
// reserved-name and volume checks live in std.path.filepath instead.
//
// Every helper prints only on failure; the per-group "ok" lines and the final
// failure count are deterministic.  The match table contains literal UTF-8
// (a☺b, α, ζ); X has no \u escapes, so those characters are written raw.

import std.path

// ---- small helpers ---------------------------------------------------------

let mut failures = 0

function bool_text(b: boolean) -> string {
    if b {
        return "true"
    }
    return "false"
}

function q(s: string) -> string {
    return "\"" + s + "\""
}

function fail(what: string) {
    failures = failures + 1
    println("FAIL " + what)
}

// check_pair compares two strings; an empty result prints as "" like Go's %q.
function check_pair(what: string, got: string, want: string) {
    if got != want {
        fail(what + " = " + q(got) + ", want " + q(want))
    }
}

function check_bool(what: string, got: boolean, want: boolean) {
    // X cannot compare booleans with !=; branch instead.
    let differ = true
    if got {
        if want {
            differ = false
        }
    } else {
        if !want {
            differ = false
        }
    }
    if differ {
        fail(what + " = " + bool_text(got) + ", want " + bool_text(want))
    }
}

function check_clean(path: string, want: string) {
    check_pair("Clean(" + q(path) + ")", path.clean(path), want)
    // Go's TestClean re-checks that the expected value is already clean.
    check_pair("Clean(" + q(want) + ") [idempotence]", path.clean(want), want)
}

// ---- Clean (path_test.go:26-79) -------------------------------------------

const clean_paths: [string] = [
    // Already clean
    "", "abc", "abc/def", "a/b/c", ".", "..", "../..", "../../abc", "/abc", "/",
    // Remove trailing slash
    "abc/", "abc/def/", "a/b/c/", "./", "../", "../../", "/abc/",
    // Remove doubled slash
    "abc//def//ghi", "//abc", "///abc", "//abc//", "abc//",
    // Remove . elements
    "abc/./def", "/./abc/def", "abc/.",
    // Remove .. elements
    "abc/def/ghi/../jkl", "abc/def/../ghi/../jkl", "abc/def/..", "abc/def/../..",
    "/abc/def/../..", "abc/def/../../..", "/abc/def/../../..",
    "abc/def/../../../ghi/jkl/../../../mno",
    // Combinations
    "abc/./../def", "abc//./../def", "abc/../../././../def",
    // URL-shaped inputs from example_test.go
    "a/c", "a//c", "a/c/.", "a/c/b/..", "../a/c", "../a/b/../././/c",
    "/../a/c", "/../a/b/../././/c"
]

const clean_wants: [string] = [
    ".", "abc", "abc/def", "a/b/c", ".", "..", "../..", "../../abc", "/abc", "/",
    "abc", "abc/def", "a/b/c", ".", "..", "../..", "/abc",
    "abc/def/ghi", "/abc", "/abc", "/abc", "abc",
    "abc/def", "/abc/def", "abc",
    "abc/def/jkl", "abc/jkl", "abc", ".", "/", "..", "/",
    "../../mno",
    "def", "def", "../../def",
    "a/c", "a/c", "a/c", "a/c", "../a/c", "../a/c",
    "/a/c", "/a/c"
]

function run_clean() {
    let mut i = 0
    while i < clean_paths.length() {
        check_clean(clean_paths[i], clean_wants[i])
        i = i + 1
    }
    println("clean ok")
}

// ---- Split (path_test.go:151-172) -----------------------------------------

const split_paths: [string] = ["a/b", "a/b/", "a/", "a", "/", "static/myfile.css", "myfile.css", ""]
const split_dirs: [string] = ["a/", "a/b/", "a/", "", "/", "static/", "", ""]
const split_files: [string] = ["b", "", "", "a", "", "myfile.css", "myfile.css", ""]

function run_split() {
    let mut i = 0
    while i < split_paths.length() {
        let r = path.split(split_paths[i])
        check_pair("Split(" + q(split_paths[i]) + ") dir", r.dir, split_dirs[i])
        check_pair("Split(" + q(split_paths[i]) + ") file", r.file, split_files[i])
        // Go's documented invariant: path == dir+file.
        check_pair("Split(" + q(split_paths[i]) + ") dir+file", r.dir + r.file, split_paths[i])
        i = i + 1
    }
    println("split ok")
}

// ---- Join (path_test.go:184-216) ------------------------------------------

// Row kinds for the variadic table: X cannot dispatch on array length via a
// function value, so every row is padded to four elements and `join_n` says
// how many are real.
const join_elems: [[string]] = [
    // zero parameters
    ["", "", "", ""],
    // one parameter
    ["", "", "", ""], ["a", "", "", ""],
    // two parameters
    ["a", "b", "", ""], ["a", "", "", ""], ["", "b", "", ""],
    ["/", "a", "", ""], ["/", "", "", ""], ["a/", "b", "", ""],
    ["a/", "", "", ""], ["", "", "", ""],
    // Go's path_test row for a root plus one element, and the URL example.
    ["a", "b", "c", ""], ["../xyz", "", "", ""],
    // example_test.go ExampleJoin: Join("a", "b/c") and Join("a/b", "c")
    ["a", "b/c", "", ""], ["a/b", "c", "", ""]
]

const join_counts: [integer] = [0, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2, 3, 1, 2, 2]
const join_wants: [string] = [
    "", "", "a",
    "a/b", "a", "b", "/a", "/", "a/b", "a", "",
    "a/b/c", "../xyz",
    "a/b/c", "a/b/c"
]

function join_prefix(elems: [string], count: integer) -> [string] {
    let out: [string] = []
    let mut i = 0
    while i < count {
        out.push(elems[i])
        i = i + 1
    }
    return out
}

function list_text(a: [string], count: integer) -> string {
    let out = "["
    let mut i = 0
    while i < count {
        if i > 0 {
            out = out + " "
        }
        out = out + q(a[i])
        i = i + 1
    }
    return out + "]"
}

function run_join() {
    let mut i = 0
    while i < join_elems.length() {
        let elems = join_prefix(join_elems[i], join_counts[i])
        check_pair("Join(" + list_text(join_elems[i], join_counts[i]) + ")", path.join(elems), join_wants[i])
        i = i + 1
    }
    // The empty list is its own case (Go: []string{} -> "").
    let none: [string] = []
    check_pair("Join([])", path.join(none), "")
    println("join ok")
}

// ---- Ext (path_test.go:218-238) -------------------------------------------

const ext_paths: [string] = [
    "path.go", "path.pb.go", "a.dir/b", "a.dir/b.go", "a.dir/",
    // extra URL-shaped rows exercising dots that are not extensions
    "a.dir/b.", ".", "..", "/", "/.", "/a/.."
]
const ext_wants: [string] = [".go", ".go", "", ".go", "", ".", ".", ".", "", ".", "."]

function run_ext() {
    let mut i = 0
    while i < ext_paths.length() {
        check_pair("Ext(" + q(ext_paths[i]) + ")", path.ext(ext_paths[i]), ext_wants[i])
        i = i + 1
    }
    println("ext ok")
}

// ---- Base (path_test.go:240-264) ------------------------------------------

const base_paths: [string] = [
    "", ".", "/.", "/", "////", "x/", "abc", "abc/def", "a/b/.x", "a/b/c.",
    "a/b/c.x",
    // trailing-slash and dot edge cases
    "a/b/", "a/b//", "//x", "a/..", "..", "../",
    // example_test.go ExampleBase
    "/a/b"
]
const base_wants: [string] = [
    ".", ".", ".", "/", "/", "x", "abc", "def", ".x", "c.", "c.x",
    "b", "b", "x", "..", "..", "..",
    "b"
]

function run_base() {
    let mut i = 0
    while i < base_paths.length() {
        check_pair("Base(" + q(base_paths[i]) + ")", path.base(base_paths[i]), base_wants[i])
        i = i + 1
    }
    println("base ok")
}

// ---- Dir (path_test.go:266-289) -------------------------------------------

const dir_paths: [string] = [
    "", ".", "/.", "/", "////", "/foo", "x/", "abc", "abc/def", "abc////def",
    "a/b/.x", "a/b/c.", "a/b/c.x",
    // URL-shaped and dot-dot rows
    "a//b", "a/../..", "static/myfile.css", "myfile.css", "a/./b",
    // example_test.go ExampleDir
    "/a/b/c", "a/b/c", "/a/", "a/"
]
const dir_wants: [string] = [
    ".", ".", "/", "/", "/", "/", "x", ".", "abc", "abc", "a/b", "a/b", "a/b",
    "a", ".", "static", ".", "a",
    "/a/b", "a/b", "/a", "a"
]

function run_dir() {
    let mut i = 0
    while i < dir_paths.length() {
        check_pair("Dir(" + q(dir_paths[i]) + ")", path.dir(dir_paths[i]), dir_wants[i])
        i = i + 1
    }
    println("dir ok")
}

// ---- IsAbs (path_test.go:291-315) -----------------------------------------

const isabs_paths: [string] = ["", "/", "/usr/bin/gcc", "..", "/a/../bb", ".", "./", "lala"]
const isabs_wants: [boolean] = [false, true, true, false, true, false, false, false]

function run_isabs() {
    let mut i = 0
    while i < isabs_paths.length() {
        check_bool("IsAbs(" + q(isabs_paths[i]) + ")", path.is_abs(isabs_paths[i]), isabs_wants[i])
        i = i + 1
    }
    println("isabs ok")
}

// ---- IsLocal (path extension; see the header) -----------------------------

const islocal_paths: [string] = [
    // Go's islocaltests (path/filepath/path_test.go)
    "", ".", "..", "../a", "/", "/a", "/a/../..", "a", "a/../a", "a/", "a/.",
    "a/./b/./c", "a/../b:/../../c",
    // Windows-looking names under the slash-separated rule
    "C:/x", "C:", "\\\\server\\share", "a\\..\\b", "//server/share",
    "a/b/../../c", "..."
]
const islocal_wants: [boolean] = [
    false, true, false, false, false, false, false, true, true, true, true,
    true, false,
    true, true, true, true, false,
    true, true
]

function run_islocal() {
    let mut i = 0
    while i < islocal_paths.length() {
        check_bool("IsLocal(" + q(islocal_paths[i]) + ")", path.is_local(islocal_paths[i]), islocal_wants[i])
        i = i + 1
    }
    println("islocal ok")
}

// ---- Match (match_test.go:15-71) ------------------------------------------

const match_patterns: [string] = [
    "abc", "*", "*c", "a*", "a*", "a*", "a*/b", "a*/b",
    "a*b*c*d*e*/f", "a*b*c*d*e*/f", "a*b*c*d*e*/f", "a*b*c*d*e*/f",
    "a*b?c*x", "a*b?c*x",
    "ab[c]", "ab[b-d]", "ab[e-g]", "ab[^c]", "ab[^b-d]", "ab[^e-g]",
    "a\\*b", "a\\*b",
    "a?b", "a[^a]b", "a???b", "a[^a][^a][^a]b",
    "[a-ζ]*", "*[a-ζ]",
    "a?b", "a*b",
    "[\\]a]", "[\\-]", "[x\\-]", "[x\\-]", "[x\\-]",
    "[\\-x]", "[\\-x]", "[\\-x]",
    "[]a]", "[-]", "[x-]", "[x-]", "[x-]", "[-x]", "[-x]", "[-x]",
    "\\", "[a-b-c]", "[", "[^", "[^bc", "a[", "a[", "a[", "a/b[",
    "*x"
]

const match_names: [string] = [
    "abc", "abc", "abc", "a", "abc", "ab/c", "abc/b", "a/c/b",
    "axbxcxdxe/f", "axbxcxdxexxx/f", "axbxcxdxe/xxx/f", "axbxcxdxexxx/fff",
    "abxbbxdbxebxczzx", "abxbbxdbxebxczzy",
    "abc", "abc", "abc", "abc", "abc", "abc",
    "a*b", "ab",
    "a☺b", "a☺b", "a☺b", "a☺b",
    "α", "A",
    "a/b", "a/b",
    "]", "-", "x", "-", "z",
    "x", "-", "a",
    "]", "-", "x", "-", "z", "x", "-", "a",
    "a", "a", "a", "a", "a", "a", "ab", "x", "x",
    "xxx"
]

const match_wants: [boolean] = [
    true, true, true, true, true, false, true, false,
    true, true, false, false,
    true, false,
    true, true, false, false, false, true,
    true, false,
    true, true, false, false,
    true, false,
    false, false,
    true, true, true, true, false,
    true, true, false,
    false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false,
    true
]

// 1 where Go's test expects ErrBadPattern.
const match_bad: [integer] = [
    0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0,
    0, 0,
    0, 0, 0, 0, 0, 0,
    0, 0,
    0, 0, 0, 0,
    0, 0,
    0, 0,
    0, 0, 0, 0, 0,
    0, 0, 0,
    1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1,
    0
]

function run_match() {
    let mut i = 0
    while i < match_patterns.length() {
        let r = path.match_name(match_patterns[i], match_names[i])
        check_bool("Match(" + q(match_patterns[i]) + ", " + q(match_names[i]) + ") matched", r.matched, match_wants[i])
        let got_bad = false
        if r.err != null {
            got_bad = true
        }
        let want_bad = false
        if match_bad[i] == 1 {
            want_bad = true
        }
        check_bool("Match(" + q(match_patterns[i]) + ", " + q(match_names[i]) + ") ErrBadPattern", got_bad, want_bad)
        i = i + 1
    }
    println("match ok")
}

// ---- main -----------------------------------------------------------------

function main() -> integer {
    run_clean()
    run_split()
    run_join()
    run_ext()
    run_base()
    run_dir()
    run_isabs()
    run_islocal()
    run_match()
    println("failures=" + to_string(failures))
    0
}
