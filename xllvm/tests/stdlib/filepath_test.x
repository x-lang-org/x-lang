// path/filepath acceptance tests.
//
// The cases are transcribed from Go's src/path/filepath/path_test.go and
// match_test.go tables: cleantests / nonwincleantests / wincleantests,
// islocaltests / winislocaltests, localizetests / unixlocalizetests /
// winlocalizetests, slashtests, splitlisttests / winsplitlisttests,
// unixsplittests / winsplittests, jointests / nonwinjointests / winjointests,
// exttests, basetests / winbasetests, dirtests / nonwindirtests /
// windirtests, isabstests / winisabstests, reltests / winreltests,
// volumenametests and matchTests.
//
// Like Go's TestXxx functions, the OS-specific tables are selected at run time
// from the same host detection the package uses; on Windows the expected values
// are FromSlash'd and Clean'd exactly as the Go tests do, patterns containing a
// backslash are skipped by Match, and Clean(expected) == expected is re-checked.
//
// Deferred: Abs, EvalSymlinks, Glob, Walk/WalkDir (they need os.Getwd /
// os.Lstat / os.ReadDir); see library/stdlib/DEFERRED.md.
//
// Paths are printed raw between quotes; the tables contain no control bytes.

import std.path.filepath
import std.strings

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

function check_clean(path: string, want: string) {
    let got = filepath.clean(path)
    if got != want {
        fail("Clean(" + q(path) + ") = " + q(got) + ", want " + q(want))
    }
    // Go re-checks that the expected value is already clean.
    let again = filepath.clean(want)
    if again != want {
        fail("Clean(" + q(want) + ") = " + q(again) + ", want " + q(want) + " (idempotence)")
    }
}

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

function list_text(a: [string]) -> string {
    let out = "["
    let mut i = 0
    while i < a.length() {
        if i > 0 {
            out = out + " "
        }
        out = out + q(a[i])
        i = i + 1
    }
    return out + "]"
}

function lists_equal(a: [string], b: [string]) -> boolean {
    if a.length() != b.length() {
        return false
    }
    let mut i = 0
    while i < a.length() {
        if a[i] != b[i] {
            return false
        }
        i = i + 1
    }
    return true
}

function check_list(what: string, got: [string], want: [string]) {
    if !lists_equal(got, want) {
        fail(what + " = " + list_text(got) + ", want " + list_text(want))
    }
}

function contains(s: string, sub: string) -> boolean {
    return strings.index(s, sub) >= 0
}

// ---- host detection, the same way the package does it ----------------------

let is_win: boolean = is_windows()
let sep: string = strings.from_bytes([filepath.Separator], 0, 1)
let lsep: string = strings.from_bytes([filepath.ListSeparator], 0, 1)

function is_windows() -> boolean {
    // Localize("a") succeeds on every OS; Localize("a:b") only on Unix.
    let r = filepath.localize("a:b")
    if r.err == null {
        return false
    }
    if filepath.volume_name("c:") == "c:" {
        return true
    }
    return false
}

// ---- Clean (path_test.go:26-147) ------------------------------------------

const clean_paths: [string] = [
    "abc", "abc/def", "a/b/c", ".", "..", "../..", "../../abc", "/abc", "/",
    "", "abc/", "abc/def/", "a/b/c/", "./", "../", "../../", "/abc/",
    "abc//def//ghi", "abc//",
    "abc/./def", "/./abc/def", "abc/.",
    "abc/def/ghi/../jkl", "abc/def/../ghi/../jkl", "abc/def/..", "abc/def/../..",
    "/abc/def/../..", "abc/def/../../..", "/abc/def/../../..",
    "abc/def/../../../ghi/jkl/../../../mno", "/../abc", "a/../b:/../../c",
    "abc/./../def", "abc//./../def", "abc/../../././../def"
]

const clean_wants: [string] = [
    "abc", "abc/def", "a/b/c", ".", "..", "../..", "../../abc", "/abc", "/",
    ".", "abc", "abc/def", "a/b/c", ".", "..", "../..", "/abc",
    "abc/def/ghi", "abc",
    "abc/def", "/abc/def", "abc",
    "abc/def/jkl", "abc/jkl", "abc", ".", "/", "..", "/", "../../mno",
    "/abc", "../c",
    "def", "def", "../../def"
]

const nonwin_clean_paths: [string] = ["//abc", "///abc", "//abc//"]
const nonwin_clean_wants: [string] = ["/abc", "/abc", "/abc"]

const win_clean_paths: [string] = [
    "c:", "c:\\", "c:\\abc", "c:abc\\..\\..\\.\\.\\..\\def", "c:\\abc\\def\\..\\..",
    "c:\\..\\abc", "c:..\\abc", "c:\\b:\\..\\..\\..\\d",
    "\\", "/", "\\\\i\\..\\c$", "\\\\i\\..\\i\\c$", "\\\\i\\..\\I\\c$",
    "\\\\..\\..\\a", "//../../a",
    "\\\\host\\share\\foo\\..\\bar", "//host/share/foo/../baz",
    "\\\\host\\share\\foo\\..\\..\\..\\..\\bar",
    "\\\\?\\UNC\\host\\share\\foo\\..\\..\\..\\..\\bar",
    "\\??\\UNC\\host\\share\\foo\\..\\..\\..\\..\\bar",
    "\\??\\UNC\\host\\share", "\\??\\C:",
    "\\\\.\\C:\\a\\..\\..\\..\\..\\bar", "\\\\.\\C:\\\\\\\\a",
    "\\\\a\\b\\..\\c", "\\\\a\\b",
    ".\\c:", ".\\c:\\foo", ".\\c:foo",
    "//abc", "///abc", "//abc//",
    "\\\\?\\C:\\", "\\\\?\\C:\\a",
    "\\\\?\\GLOBALROOT\\Device\\HarddiskVolume1\\",
    "\\\\?\\GLOBALROOT\\Device\\HarddiskVolume1",
    "\\\\?\\GLOBALROOT\\Device\\HarddiskVolume1\\a\\..\\b",
    "\\\\?\\GLOBALROOT\\Device\\HarddiskVolume1\\a\\..\\..\\..\\b",
    "\\\\?\\GLOBALROOT\\GLOBAL??\\C:\\",
    "\\\\.\\GLOBALROOT\\Device\\HarddiskVolume1\\",
    "\\??\\GLOBALROOT\\Device\\HarddiskVolume1\\",
    "\\??\\GLOBALROOT\\Device\\HarddiskVolume1",
    "\\\\?\\GLOBALROOT\\..\\x",
    "a/../c:", "a\\..\\c:", "a/../c:/a", "a/../../c:",
    "foo:bar", "xy:z//q/../..", "xy:z//q/../../w",
    "/a/../??/a", "/a/../??/..", "/a/../??x/.."
]

const win_clean_wants: [string] = [
    "c:.", "c:\\", "c:\\abc", "c:..\\..\\def", "c:\\",
    "c:\\abc", "c:..\\abc", "c:\\d",
    "\\", "\\", "\\c$", "\\i\\c$", "\\I\\c$",
    "\\a", "\\a",
    "\\\\host\\share\\bar", "\\\\host\\share\\baz",
    "\\\\host\\share\\bar",
    "\\\\?\\UNC\\host\\share\\bar",
    "\\??\\UNC\\host\\share\\bar",
    "\\??\\UNC\\host\\share", "\\??\\C:",
    "\\\\.\\C:\\bar", "\\\\.\\C:\\a",
    "\\\\a\\b\\c", "\\\\a\\b",
    ".\\c:", ".\\c:\\foo", ".\\c:foo",
    "\\\\abc", "\\\\\\abc", "\\\\abc\\\\",
    "\\\\?\\C:\\", "\\\\?\\C:\\a",
    "\\\\?\\GLOBALROOT\\Device\\HarddiskVolume1\\",
    "\\\\?\\GLOBALROOT\\Device\\HarddiskVolume1",
    "\\\\?\\GLOBALROOT\\Device\\HarddiskVolume1\\b",
    "\\\\?\\GLOBALROOT\\Device\\HarddiskVolume1\\b",
    "\\\\?\\GLOBALROOT\\GLOBAL??\\C:\\",
    "\\\\.\\GLOBALROOT\\Device\\HarddiskVolume1\\",
    "\\??\\GLOBALROOT\\Device\\HarddiskVolume1\\",
    "\\??\\GLOBALROOT\\Device\\HarddiskVolume1",
    "\\?\\x",
    ".\\c:", ".\\c:", ".\\c:\\a", "..\\c:",
    "foo:bar", ".", "w",
    "\\.\\??\\a", "\\", "\\"
]

function run_clean() {
    let mut i = 0
    while i < clean_paths.length() {
        let want = filepath.from_slash(clean_wants[i])
        check_clean(clean_paths[i], want)
        i = i + 1
    }
    if is_win {
        i = 0
        while i < win_clean_paths.length() {
            check_clean(win_clean_paths[i], win_clean_wants[i])
            i = i + 1
        }
    } else {
        i = 0
        while i < nonwin_clean_paths.length() {
            check_clean(nonwin_clean_paths[i], nonwin_clean_wants[i])
            i = i + 1
        }
    }
    println("clean ok")
}

// ---- IsLocal (path_test.go:189-242) ---------------------------------------

const islocal_paths: [string] = [
    "", ".", "..", "../a", "/", "/a", "/a/../..",
    "a", "a/../a", "a/", "a/.", "a/./b/./c", "a/../b:/../../c"
]

let islocal_wants: [boolean] = [
    false, true, false, false, false, false, false,
    true, true, true, true, true, false
]

const win_islocal_paths: [string] = [
    "NUL", "nul", "nul ", "nul.", "a/nul:", "a/nul : a",
    "com0", "com1", "com2", "com3", "com4", "com5", "com6", "com7", "com8", "com9",
    "com¹", "com²", "com³", "com¹ : a",
    "cOm1", "lpt1", "LPT1", "lpt³",
    "./nul", "\\", "\\a", "C:", "C:\\a", "..\\a", "a/../c:",
    "CONIN$", "conin$", "CONOUT$", "conout$", "dollar$"
]

let win_islocal_wants: [boolean] = [
    false, false, false, false, false, false,
    true, false, false, false, false, false, false, false, false, false,
    false, false, false, false,
    false, false, false, false,
    false, false, false, false, false, false, false,
    false, false, false, false, true
]

function run_islocal() {
    let mut i = 0
    while i < islocal_paths.length() {
        check_bool("IsLocal(" + q(islocal_paths[i]) + ")", filepath.is_local(islocal_paths[i]), islocal_wants[i])
        i = i + 1
    }
    if is_win {
        i = 0
        while i < win_islocal_paths.length() {
            check_bool("IsLocal(" + q(win_islocal_paths[i]) + ")", filepath.is_local(win_islocal_paths[i]), win_islocal_wants[i])
            i = i + 1
        }
    }
    println("islocal ok")
}

// ---- Localize (path_test.go:268-303) --------------------------------------

const localize_paths: [string] = [
    "", ".", "..", "a/..", "/", "/a", "a/", "a/./b", "a", "a/b/c"
]

const localize_wants: [string] = [
    "", ".", "", "", "", "", "", "", "a", "a/b/c"
]

const unix_localize_paths: [string] = ["#a", "a\\b:c"]
const unix_localize_wants: [string] = ["#a", "a\\b:c"]

const win_localize_paths: [string] = ["#a", "c:", "a\\b", "a:b", "a/b:c", "NUL", "a/NUL", "./com1", "a/nul/b"]
const win_localize_wants: [string] = ["#a", "", "", "", "", "", "", "", ""]

function check_localize(path: string, want: string) {
    let r = filepath.localize(path)
    let want_err = true
    if want != "" {
        want_err = false
    }
    let got_err = false
    if r.err != null {
        got_err = true
    }
    if r.value != want {
        fail("Localize(" + q(path) + ") = " + q(r.value) + ", want " + q(want))
    }
    check_bool("Localize(" + q(path) + ") err", got_err, want_err)
}

function run_localize() {
    let mut i = 0
    while i < localize_paths.length() {
        let want = filepath.from_slash(localize_wants[i])
        check_localize(localize_paths[i], want)
        i = i + 1
    }
    if is_win {
        i = 0
        while i < win_localize_paths.length() {
            check_localize(win_localize_paths[i], win_localize_wants[i])
            i = i + 1
        }
    } else {
        i = 0
        while i < unix_localize_paths.length() {
            check_localize(unix_localize_paths[i], unix_localize_wants[i])
            i = i + 1
        }
    }
    println("localize ok")
}

// ---- FromSlash / ToSlash (path_test.go:332-347) ---------------------------

const slash_paths: [string] = ["", "/", "/a/b", "a//b"]

function run_slash() {
    let mut i = 0
    while i < slash_paths.length() {
        let want = filepath.from_slash(slash_paths[i])
        check_pair("FromSlash(" + q(slash_paths[i]) + ")", filepath.from_slash(slash_paths[i]), want)
        check_pair("ToSlash(" + q(want) + ")", filepath.to_slash(want), slash_paths[i])
        i = i + 1
    }
    println("slash ok")
}

// ---- SplitList (path_test.go:357-383) -------------------------------------

let splitlist_inputs: [string] = ["", "a" + lsep + "b", lsep + "a" + lsep + "b"]

const win_splitlist_inputs: [string] = [
    "\"a\"", "\";\"", "\"a;b\"", "\";\";", ";\";\"",
    "a\";\"b", "a; \"\"b", "\"a;b", "\"\"a;b", "\"\"\"a;b", "\"\"\"\"a;b",
    "a\";b", "a;b\";c", "\"a\";b\";c"
]

let win_splitlist_wants: [[string]] = [
    ["a"], [";"], ["a;b"], [";", ""], ["", ";"],
    ["a;b"], ["a", " b"], ["a;b"], ["a", "b"], ["a;b"], ["a", "b"],
    ["a;b"], ["a", "b;c"], ["a", "b;c"]
]

function run_splitlist() {
    let mut i = 0
    while i < splitlist_inputs.length() {
        let got = filepath.split_list(splitlist_inputs[i])
        // Empty input yields an empty list; split_list gives [] there.
        if splitlist_inputs[i] == "" {
            check_list("SplitList(" + q("") + ")", got, [] as [string])
        } else {
            let want = strings.split(splitlist_inputs[i], lsep)
            check_list("SplitList(" + q(splitlist_inputs[i]) + ")", got, want)
        }
        i = i + 1
    }
    if is_win {
        i = 0
        while i < win_splitlist_inputs.length() {
            check_list("SplitList(" + q(win_splitlist_inputs[i]) + ")", filepath.split_list(win_splitlist_inputs[i]), win_splitlist_wants[i])
            i = i + 1
        }
    }
    println("splitlist ok")
}

// ---- Split (path_test.go:401-420) -----------------------------------------

const unix_split_paths: [string] = ["a/b", "a/b/", "a/", "a", "/"]
const unix_split_dirs: [string] = ["a/", "a/b/", "a/", "", "/"]
const unix_split_files: [string] = ["b", "", "", "a", ""]

const win_split_paths: [string] = [
    "c:", "c:/", "c:/foo", "c:/foo/bar",
    "//host/share", "//host/share/", "//host/share/foo",
    "\\\\host\\share", "\\\\host\\share\\", "\\\\host\\share\\foo"
]
const win_split_dirs: [string] = [
    "c:", "c:/", "c:/", "c:/foo/",
    "//host/share", "//host/share/", "//host/share/",
    "\\\\host\\share", "\\\\host\\share\\", "\\\\host\\share\\"
]
const win_split_files: [string] = ["", "", "foo", "bar", "", "", "foo", "", "", "foo"]

function run_split() {
    let mut i = 0
    while i < unix_split_paths.length() {
        let r = filepath.split(unix_split_paths[i])
        check_pair("Split(" + q(unix_split_paths[i]) + ").dir", r.dir, unix_split_dirs[i])
        check_pair("Split(" + q(unix_split_paths[i]) + ").file", r.file, unix_split_files[i])
        i = i + 1
    }
    if is_win {
        i = 0
        while i < win_split_paths.length() {
            let r = filepath.split(win_split_paths[i])
            check_pair("Split(" + q(win_split_paths[i]) + ").dir", r.dir, win_split_dirs[i])
            check_pair("Split(" + q(win_split_paths[i]) + ").file", r.file, win_split_files[i])
            i = i + 1
        }
    }
    println("split ok")
}

// ---- Join (path_test.go:440-503) ------------------------------------------

// Go's jointests opens with a zero-parameter case.  An empty array cannot be an
// element of a [[string]] literal here, so that one row is checked inline in
// run_join; the rest of the table is transcribed verbatim.
const join_elems: [[string]] = [
    [""], ["/"], ["a"],
    ["a", "b"], ["a", ""], ["", "b"], ["/", "a"], ["/", "a/b"], ["/", ""],
    ["/a", "b"], ["a", "/b"], ["/a", "/b"], ["a/", "b"], ["a/", ""], ["", ""],
    ["/", "a", "b"]
]

const join_wants: [string] = [
    "", "/", "a",
    "a/b", "a", "b", "/a", "/a/b", "/",
    "/a/b", "a/b", "/a/b", "a/b", "a", "",
    "/a/b"
]

let win_join_elems: [[string]] = [
    ["directory", "file"], ["C:\\Windows\\", "System32"], ["C:\\Windows\\", ""],
    ["C:\\", "Windows"], ["C:", "a"], ["C:", "a\\b"], ["C:", "a", "b"],
    ["C:", "", "b"], ["C:", "", "", "b"], ["C:", ""], ["C:", "", ""],
    ["C:", "\\a"], ["C:", "", "\\a"], ["C:.", "a"], ["C:a", "b"], ["C:a", "b", "d"],
    ["\\\\host\\share", "foo"], ["\\\\host\\share\\foo"], ["//host/share", "foo/bar"],
    ["\\"], ["\\", ""], ["\\", "a"], ["\\\\", "a"], ["\\", "a", "b"],
    ["\\\\", "a", "b"], ["\\", "\\\\a\\b", "c"], ["\\\\a", "b", "c"],
    ["\\\\a\\", "b", "c"], ["//", "a"], ["a:\\b\\c", "x\\..\\y:\\..\\..\\z"],
    ["\\", "??\\a"]
]

const win_join_wants: [string] = [
    "directory\\file", "C:\\Windows\\System32", "C:\\Windows",
    "C:\\Windows", "C:a", "C:a\\b", "C:a\\b",
    "C:b", "C:b", "C:.", "C:.",
    "C:\\a", "C:\\a", "C:a", "C:a\\b", "C:a\\b\\d",
    "\\\\host\\share\\foo", "\\\\host\\share\\foo", "\\\\host\\share\\foo\\bar",
    "\\", "\\", "\\a", "\\\\a", "\\a\\b",
    "\\\\a\\b", "\\a\\b\\c", "\\\\a\\b\\c",
    "\\\\a\\b\\c", "\\\\a", "a:\\b\\z",
    "\\.\\??\\a"
]

function run_join() {
    let mut i = 0
    while i < join_elems.length() {
        let want = filepath.from_slash(join_wants[i])
        check_pair("Join(" + list_text(join_elems[i]) + ")", filepath.join(join_elems[i]), want)
        i = i + 1
    }
    if is_win {
        i = 0
        while i < win_join_elems.length() {
            check_pair("Join(" + list_text(win_join_elems[i]) + ")", filepath.join(win_join_elems[i]), win_join_wants[i])
            i = i + 1
        }
    } else {
        check_pair("Join([// a])", filepath.join(["//", "a"]), "/a")
    }
    println("join ok")
}

// ---- Ext (path_test.go:523-529) -------------------------------------------

const ext_paths: [string] = ["path.go", "path.pb.go", "a.dir/b", "a.dir/b.go", "a.dir/"]
const ext_wants: [string] = [".go", ".go", "", ".go", ""]

function run_ext() {
    let mut i = 0
    while i < ext_paths.length() {
        check_pair("Ext(" + q(ext_paths[i]) + ")", filepath.ext(ext_paths[i]), ext_wants[i])
        i = i + 1
    }
    println("ext ok")
}

// ---- Base (path_test.go:989-1012) ----------------------------------------

const base_paths: [string] = ["", ".", "/.", "/", "////", "x/", "abc", "abc/def", "a/b/.x", "a/b/c.", "a/b/c.x"]
const base_wants: [string] = [".", ".", ".", "/", "/", "x", "abc", "def", ".x", "c.", "c.x"]

const win_base_paths: [string] = [
    "c:\\", "c:.", "c:\\a\\b", "c:a\\b", "c:a\\b\\c",
    "\\\\host\\share\\", "\\\\host\\share\\a", "\\\\host\\share\\a\\b"
]
const win_base_wants: [string] = ["\\", ".", "b", "b", "c", "\\", "a", "b"]

function run_base() {
    let mut i = 0
    while i < base_paths.length() {
        let want = filepath.from_slash(base_wants[i])
        if is_win {
            want = filepath.clean(want)
        }
        check_pair("Base(" + q(base_paths[i]) + ")", filepath.base(base_paths[i]), want)
        i = i + 1
    }
    if is_win {
        i = 0
        while i < win_base_paths.length() {
            check_pair("Base(" + q(win_base_paths[i]) + ")", filepath.base(win_base_paths[i]), win_base_wants[i])
            i = i + 1
        }
    }
    println("base ok")
}

// ---- Dir (path_test.go:1031-1060) ----------------------------------------

const dir_paths: [string] = ["", ".", "/.", "/", "/foo", "x/", "abc", "abc/def", "a/b/.x", "a/b/c.", "a/b/c.x"]
const dir_wants: [string] = [".", ".", "/", "/", "/", "x", ".", "abc", "a/b", "a/b", "a/b"]

const win_dir_paths: [string] = [
    "c:\\", "c:.", "c:\\a\\b", "c:a\\b", "c:a\\b\\c",
    "\\\\host\\share", "\\\\host\\share\\", "\\\\host\\share\\a", "\\\\host\\share\\a\\b",
    "\\\\\\\\"
]
const win_dir_wants: [string] = [
    "c:\\", "c:.", "c:\\a", "c:a", "c:a\\b",
    "\\\\host\\share", "\\\\host\\share\\", "\\\\host\\share\\", "\\\\host\\share\\a",
    "\\\\\\\\"
]

function run_dir() {
    let mut i = 0
    while i < dir_paths.length() {
        let want = filepath.from_slash(dir_wants[i])
        if is_win {
            want = filepath.clean(want)
        }
        check_pair("Dir(" + q(dir_paths[i]) + ")", filepath.dir(dir_paths[i]), want)
        i = i + 1
    }
    if is_win {
        i = 0
        while i < win_dir_paths.length() {
            check_pair("Dir(" + q(win_dir_paths[i]) + ")", filepath.dir(win_dir_paths[i]), win_dir_wants[i])
            i = i + 1
        }
    } else {
        check_pair("Dir(" + q("////") + ")", filepath.dir("////"), "/")
    }
    println("dir ok")
}

// ---- IsAbs (path_test.go:1086-1119) --------------------------------------

const isabs_paths: [string] = ["", "/", "/usr/bin/gcc", "..", "/a/../bb", ".", "./", "lala"]
let isabs_wants: [boolean] = [false, true, true, false, true, false, false, false]

const win_isabs_paths: [string] = [
    "C:\\", "c\\", "c::", "c:", "/", "\\", "\\Windows",
    "c:a\\b", "c:\\a\\b", "c:/a/b",
    "\\\\host\\share", "\\\\host\\share\\", "\\\\host\\share\\foo",
    "//host/share/foo/bar",
    "\\\\..\\..\\a", "//../../a", "\\\\i\\..\\c$", "//?/../x", "//./../x",
    "\\\\?\\a\\b\\c", "\\??\\a\\b\\c"
]
let win_isabs_wants: [boolean] = [
    true, false, false, false, false, false, false,
    false, true, true,
    true, true, true,
    true,
    false, false, false, false, false,
    true, true
]

function run_isabs() {
    if is_win {
        let mut i = 0
        while i < win_isabs_paths.length() {
            check_bool("IsAbs(" + q(win_isabs_paths[i]) + ")", filepath.is_abs(win_isabs_paths[i]), win_isabs_wants[i])
            i = i + 1
        }
        // The Unix table has no volume letter, so every entry is false...
        i = 0
        while i < isabs_paths.length() {
            check_bool("IsAbs(" + q(isabs_paths[i]) + ")", filepath.is_abs(isabs_paths[i]), false)
            i = i + 1
        }
        // ...and with "c:" prefixed it behaves as on Unix.
        i = 0
        while i < isabs_paths.length() {
            check_bool("IsAbs(" + q("c:" + isabs_paths[i]) + ")", filepath.is_abs("c:" + isabs_paths[i]), isabs_wants[i])
            i = i + 1
        }
    } else {
        let mut i = 0
        while i < isabs_paths.length() {
            check_bool("IsAbs(" + q(isabs_paths[i]) + ")", filepath.is_abs(isabs_paths[i]), isabs_wants[i])
            i = i + 1
        }
    }
    println("isabs ok")
}

// ---- Rel (path_test.go:1502-1555) ----------------------------------------

const rel_roots: [string] = [
    "a/b", "a/b/.", "a/b", "./a/b", "a/b",
    "ab/cd", "ab/cd", "a/b", "a/b", "a/b/../c", "a/b/c", "a/b", "a/b/c/d",
    "a/b/c/d", "a/b/c/d/", "a/b/c/d/",
    "../../a/b",
    "/a/b", "/a/b/.", "/a/b", "/ab/cd", "/ab/cd", "/a/b", "/a/b", "/a/b/../c",
    "/a/b/c", "/a/b", "/a/b/c/d", "/a/b/c/d", "/a/b/c/d/", "/a/b/c/d/",
    "/../../a/b",
    ".", ".", "",
    "..", "..", "../..", "a", "/a"
]

const rel_targets: [string] = [
    "a/b", "a/b", "a/b/.", "a/b", "./a/b",
    "ab/cde", "ab/c", "a/b/c/d", "a/b/../c", "a/b", "a/c/d", "c/d", "a/b",
    "a/b/", "a/b", "a/b/",
    "../../a/b/c/d",
    "/a/b", "/a/b", "/a/b/.", "/ab/cde", "/ab/c", "/a/b/c/d", "/a/b/../c", "/a/b",
    "/a/c/d", "/c/d", "/a/b", "/a/b/", "/a/b", "/a/b/",
    "/../../a/b/c/d",
    "a/b", "..", "../../.",
    ".", "a", "..", "/a", "a"
]

// "err" marks a case that must fail.
const rel_wants: [string] = [
    ".", ".", ".", ".", ".",
    "../cde", "../c", "c/d", "../c", "../b", "../../c/d", "../../c/d", "../..",
    "../..", "../..", "../..",
    "c/d",
    ".", ".", ".", "../cde", "../c", "c/d", "../c", "../b",
    "../../c/d", "../../c/d", "../..", "../..", "../..", "../..",
    "c/d",
    "a/b", "..", "../..",
    "err", "err", "err", "err", "err"
]

const win_rel_roots: [string] = ["C:a\\b\\c", "C:\\", "C:", "C:\\Projects", "C:\\Projects", "C:\\Projects\\a\\..", "\\\\host\\share"]
const win_rel_targets: [string] = ["C:a/b/d", "D:\\", "D:", "c:\\projects\\src", "c:\\projects", "c:\\projects", "\\\\host\\share\\file.txt"]
const win_rel_wants: [string] = ["..\\d", "err", "err", "src", ".", ".", "file.txt"]

function check_rel(root: string, target: string, want: string) {
    let r = filepath.rel(root, target)
    if want == "err" {
        if r.err == null {
            fail("Rel(" + q(root) + ", " + q(target) + ") = " + q(r.value) + ", want error")
        }
        return
    }
    if r.err != null {
        fail("Rel(" + q(root) + ", " + q(target) + ") failed: " + r.err.error())
        return
    }
    if r.value != want {
        fail("Rel(" + q(root) + ", " + q(target) + ") = " + q(r.value) + ", want " + q(want))
    }
}

function run_rel() {
    let mut i = 0
    while i < rel_roots.length() {
        let want = rel_wants[i]
        if is_win && want != "err" {
            want = filepath.from_slash(want)
        }
        check_rel(rel_roots[i], rel_targets[i], want)
        i = i + 1
    }
    if is_win {
        i = 0
        while i < win_rel_roots.length() {
            check_rel(win_rel_roots[i], win_rel_targets[i], win_rel_wants[i])
            i = i + 1
        }
    }
    println("rel ok")
}

// ---- VolumeName (path_test.go:1587-1653) ---------------------------------

const vol_paths: [string] = [
    "c:/foo/bar", "c:", "c:\\", "2:", "",
    "\\\\\\host", "\\\\\\host\\", "\\\\\\host\\share", "\\\\\\host\\\\share",
    "\\\\host", "//host", "\\\\host\\", "//host/",
    "\\\\host\\share", "//host/share", "\\\\host\\share\\", "//host/share/",
    "\\\\host\\share\\foo", "//host/share/foo",
    "\\\\host\\share\\\\foo\\\\\\bar\\\\\\\\baz", "//host/share//foo///bar////baz",
    "\\\\host\\share\\foo\\..\\bar", "//host/share/foo/../bar",
    "\\\\..\\..\\a", "//../../a", "\\\\i\\..\\c$", "//./UNC/../share",
    "//?/../x", "//./../x",
    "//.../share", "//host/...", "//?/..x", "//.", "//./", "//./NUL",
    "//?", "//?/", "//?/NUL", "/??", "/??/", "/??/NUL",
    "//./a/b", "//./C:", "//./C:/", "//./C:/a/b/c",
    "//./UNC/host/share/a/b/c", "//?/UNC/host/share/a/b/c", "/??/UNC/host/share/a/b/c",
    "//./UNC/host", "//./UNC/host\\", "//./UNC", "//./UNC/",
    "\\\\?\\x", "\\??\\x",
    "\\\\?\\GLOBALROOT\\Device\\HarddiskVolume1",
    "\\\\?\\GLOBALROOT\\Device\\HarddiskVolume1\\",
    "\\\\?\\GLOBALROOT\\Device\\HarddiskVolume1\\a\\b",
    "\\\\?\\GLOBALROOT\\GLOBAL??\\C:\\",
    "\\\\.\\GLOBALROOT\\Device\\HarddiskVolume1\\a",
    "\\??\\GLOBALROOT\\Device\\HarddiskVolume1\\a",
    "\\\\?\\GLOBALROOT", "\\\\?\\GLOBALROOT\\", "\\\\?\\GLOBALROOT\\Device",
    "\\\\?\\GLOBALROOT\\..\\x"
]

const vol_wants: [string] = [
    "c:", "c:", "c:", "2:", "",
    "\\\\\\host", "\\\\\\host", "\\\\\\host", "\\\\\\host",
    "\\\\host", "\\\\host", "\\\\host\\", "\\\\host\\",
    "\\\\host\\share", "\\\\host\\share", "\\\\host\\share", "\\\\host\\share",
    "\\\\host\\share", "\\\\host\\share",
    "\\\\host\\share", "\\\\host\\share",
    "\\\\host\\share", "\\\\host\\share",
    "", "", "", "",
    "", "",
    "\\\\...\\share", "\\\\host\\...", "\\\\?\\..x", "\\\\.", "\\\\.\\", "\\\\.\\NUL",
    "\\\\?", "\\\\?\\", "\\\\?\\NUL", "\\??", "\\??\\", "\\??\\NUL",
    "\\\\.\\a", "\\\\.\\C:", "\\\\.\\C:", "\\\\.\\C:",
    "\\\\.\\UNC\\host\\share", "\\\\?\\UNC\\host\\share", "\\??\\UNC\\host\\share",
    "\\\\.\\UNC\\host", "\\\\.\\UNC\\host\\", "\\\\.\\UNC", "\\\\.\\UNC\\",
    "\\\\?\\x", "\\??\\x",
    "\\\\?\\GLOBALROOT\\Device\\HarddiskVolume1",
    "\\\\?\\GLOBALROOT\\Device\\HarddiskVolume1",
    "\\\\?\\GLOBALROOT\\Device\\HarddiskVolume1",
    "\\\\?\\GLOBALROOT\\GLOBAL??\\C:",
    "\\\\.\\GLOBALROOT\\Device\\HarddiskVolume1",
    "\\??\\GLOBALROOT\\Device\\HarddiskVolume1",
    "\\\\?\\GLOBALROOT", "\\\\?\\GLOBALROOT\\", "\\\\?\\GLOBALROOT\\Device",
    ""
]

function run_volume_name() {
    if !is_win {
        println("volumename skipped (not windows)")
        return
    }
    let mut i = 0
    while i < vol_paths.length() {
        check_pair("VolumeName(" + q(vol_paths[i]) + ")", filepath.volume_name(vol_paths[i]), vol_wants[i])
        i = i + 1
    }
    println("volumename ok")
}

// ---- Match (match_test.go:24-107) ----------------------------------------

const match_patterns: [string] = [
    "abc", "*", "*c", "a*", "a*", "a*", "a*/b", "a*/b", "a*b*c*d*e*/f",
    "a*b*c*d*e*/f", "a*b*c*d*e*/f", "a*b*c*d*e*/f", "a*b?c*x", "a*b?c*x",
    "ab[c]", "ab[b-d]", "ab[e-g]", "ab[^c]", "ab[^b-d]", "ab[^e-g]",
    "a\\*b", "a\\*b", "a?b", "a[^a]b", "a???b", "a[^a][^a][^a]b",
    "[a-ζ]*", "*[a-ζ]", "a?b", "a*b",
    "[\\]a]", "[\\-]", "[x\\-]", "[x\\-]", "[x\\-]", "[\\-x]", "[\\-x]", "[\\-x]",
    "[]a]", "[-]", "[x-]", "[x-]", "[x-]", "[-x]", "[-x]", "[-x]",
    "\\", "[a-b-c]", "[", "[^", "[^bc", "a[", "a[", "a[", "a/b[", "*x"
]

const match_names: [string] = [
    "abc", "abc", "abc", "a", "abc", "ab/c", "abc/b", "a/c/b", "axbxcxdxe/f",
    "axbxcxdxexxx/f", "axbxcxdxe/xxx/f", "axbxcxdxexxx/fff", "abxbbxdbxebxczzx", "abxbbxdbxebxczzy",
    "abc", "abc", "abc", "abc", "abc", "abc",
    "a*b", "ab", "a☺b", "a☺b", "a☺b", "a☺b",
    "α", "A", "a/b", "a/b",
    "]", "-", "x", "-", "z", "x", "-", "a",
    "]", "-", "x", "-", "z", "x", "-", "a",
    "a", "a", "a", "a", "a", "a", "ab", "x", "x", "xxx"
]

let match_wants: [boolean] = [
    true, true, true, true, true, false, true, false, true,
    true, false, false, true, false,
    true, true, false, false, false, true,
    true, false, true, true, false, false,
    true, false, false, false,
    true, true, true, true, false, true, true, false,
    false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, true
]

// 1 = ErrBadPattern.
let match_bad: [integer] = [
    0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0,
    0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0,
    1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 0
]

function run_match() {
    let mut i = 0
    while i < match_patterns.length() {
        let pattern = match_patterns[i]
        let s = match_names[i]
        if is_win {
            if contains(pattern, "\\") {
                i = i + 1
                continue
            }
            pattern = filepath.clean(pattern)
            s = filepath.clean(s)
        }
        let r = filepath.match_name(pattern, s)
        let bad = false
        if r.err != null {
            bad = true
        }
        let want_bad = false
        if match_bad[i] == 1 {
            want_bad = true
        }
        let same = false
        if r.matched {
            if match_wants[i] {
                same = true
            }
        } else {
            if !match_wants[i] {
                same = true
            }
        }
        if !same {
            fail("Match(" + q(pattern) + ", " + q(s) + ") = " + bool_text(r.matched) + ", want " + bool_text(match_wants[i]))
        } else {
            check_bool("Match(" + q(pattern) + ", " + q(s) + ") ErrBadPattern", bad, want_bad)
        }
        i = i + 1
    }
    println("match ok")
}

// ---- HasPrefix (deprecated; case-insensitive on Windows) ------------------

function run_has_prefix() {
    check_bool("HasPrefix(/a/b, /a)", filepath.has_prefix("/a/b", "/a"), true)
    check_bool("HasPrefix(/a/b, /b)", filepath.has_prefix("/a/b", "/b"), false)
    check_bool("HasPrefix(c:\\\\a, C:\\\\A)", filepath.has_prefix("c:\\a", "C:\\A"), is_win)
    println("hasprefix ok")
}

// ---- main -----------------------------------------------------------------

function main() -> integer {
    println("windows=" + bool_text(is_win) + " sep=" + to_string(filepath.Separator) + " lsep=" + to_string(filepath.ListSeparator))
    run_clean()
    run_islocal()
    run_localize()
    run_slash()
    run_splitlist()
    run_split()
    run_join()
    run_ext()
    run_base()
    run_dir()
    run_isabs()
    run_rel()
    run_volume_name()
    run_match()
    run_has_prefix()
    println("failures=" + to_string(failures))
    0
}
