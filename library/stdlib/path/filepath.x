module std.path.filepath

import std.strings
import std.errors
import std.unicode.utf8
import std.platform.c

// Package filepath implements utility routines for manipulating filename paths
// in a way compatible with the target operating system-defined file paths.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/path/filepath/{path.go, match.go, path_unix.go, path_windows.go}
//         src/internal/filepathlite/{path.go, path_unix.go, path_windows.go}
// API map:
//   Separator, ListSeparator        -> filepath.Separator, filepath.ListSeparator
//   Clean                           -> filepath.clean
//   IsLocal                         -> filepath.is_local
//   Localize                        -> filepath.localize       (returns StringResult)
//   ToSlash                         -> filepath.to_slash
//   FromSlash                       -> filepath.from_slash
//   SplitList                       -> filepath.split_list
//   Split                           -> filepath.split          (returns SplitResult)
//   Join                            -> filepath.join           (takes [string]: no variadics)
//   Ext                             -> filepath.ext
//   IsAbs                           -> filepath.is_abs
//   Rel                             -> filepath.rel            (returns StringResult)
//   Base                            -> filepath.base
//   Dir                             -> filepath.dir
//   VolumeName                      -> filepath.volume_name
//   Match                           -> filepath.match_name       (returns MatchResult)
//   ErrBadPattern                   -> filepath.ErrBadPattern
//   HasPrefix                       -> filepath.has_prefix     (deprecated in Go)
//   Abs, Glob, Walk, WalkDir, EvalSymlinks, SkipDir, SkipAll, WalkFunc
//                                   -> deferred: they need os.Getwd / os.Lstat /
//                                      os.ReadDir (the os package is Wave B) and
//                                      symlink resolution (see DEFERRED.md).
//
// Deviations:
//   * Go picks the OS variant at build time (build tags).  X has no build tags,
//     so the separator, list separator and every volume-name / reserved-name /
//     quoting rule are selected once at load time from the host environment
//     (`OS`, read through std.platform.c.getenv_string).  Both variants are
//     always compiled; the unused one costs nothing but is still verified by
//     the compiler.
//   * Separator and ListSeparator are run-time globals, not constants.
//   * Go's (T, error) returns become result classes (filepath_StringResult,
//     filepath_SplitResult, filepath_MatchResult); `err` is null on success.
//   * Join and SplitList work on [string] arrays: X has no variadics.
//   * A Windows reserved name carrying an extension ("NUL.txt", "nul : a") is
//     always reported reserved.  Go asks RtlIsDosDeviceName_U, which the C
//     bridge cannot reach; the conservative answer agrees with Go's Windows 11
//     test table (see DEFERRED.md).
//   * fs.ValidPath is implemented here as filepath_valid_path until io/fs lands.
//   * Errors are std.errors.errors_Error values; ErrBadPattern compares by
//     identity with `==`, exactly like Go's sentinel.
//   * A NUL byte cannot be represented in an X string (C strings truncate), so
//     Localize's NUL rejection is structurally present but untestable.

// ---- host detection --------------------------------------------------------

let filepath_host_os: string = c.getenv_string("OS", "")
let filepath_host_code: integer = filepath_detect_host_code()

export let filepath_Separator: integer = filepath_pick_separator()
export let filepath_ListSeparator: integer = filepath_pick_list_separator()

let filepath_separator_text_value: string = strings.from_bytes([filepath_Separator], 0, 1)
let filepath_list_separator_text_value: string = strings.from_bytes([filepath_ListSeparator], 0, 1)

function filepath_detect_host_code() -> integer {
    if strings.equal_fold(filepath_host_os, "Windows_NT") {
        return 1
    }
    return 0
}

function filepath_pick_separator() -> integer {
    if filepath_host_code == 1 {
        return 92
    }
    return 47
}

function filepath_pick_list_separator() -> integer {
    if filepath_host_code == 1 {
        return 59
    }
    return 58
}

// ---- byte helpers ----------------------------------------------------------

function filepath_byte(s: string, i: integer) -> integer {
    return (s[i] as integer) & 0xFF
}

function filepath_bytes_to_string(bytes: [integer], offset: integer, count: integer) -> string {
    return strings.from_bytes(bytes, offset, count)
}

function filepath_upper_byte(c: integer) -> integer {
    if c >= 97 && c <= 122 {
        return c - 32
    }
    return c
}

function filepath_is_path_sep_byte(c: integer) -> boolean {
    if filepath_host_code == 1 {
        if c == 92 || c == 47 {
            return true
        }
        return false
    }
    return c == 47
}

function filepath_sep_text() -> string {
    return filepath_separator_text_value
}

function filepath_replace_byte(s: string, old: integer, repl: integer) -> string {
    if strings.index_byte(s, old) < 0 {
        return s
    }
    let out: [integer] = []
    let mut i = 0
    let n = string_length(s)
    while i < n {
        let c = filepath_byte(s, i)
        if c == old {
            out.push(repl)
        } else {
            out.push(c)
        }
        i = i + 1
    }
    return filepath_bytes_to_string(out, 0, out.length())
}

// ---- result classes --------------------------------------------------------

export class filepath_StringResult {
    public let mutable value: string
    public let mutable err: errors_Error
    public new(v: string, e: errors_Error) {
        this.value = v
        this.err = e
    }
}

export class filepath_SplitResult {
    public let mutable dir: string
    public let mutable file: string
    public new(d: string, f: string) {
        this.dir = d
        this.file = f
    }
}

export class filepath_MatchResult {
    public let mutable matched: boolean
    public let mutable err: errors_Error
    public new(m: boolean, e: errors_Error) {
        this.matched = m
        this.err = e
    }
}

class filepath_CutPathResult {
    public let mutable before: string
    public let mutable after: string
    public let mutable found: boolean
    public new(b: string, a: string, f: boolean) {
        this.before = b
        this.after = a
        this.found = f
    }
}

class filepath_ScanResult {
    public let mutable star: boolean
    public let mutable chunk: string
    public let mutable rest: string
    public new(s: boolean, c: string, r: string) {
        this.star = s
        this.chunk = c
        this.rest = r
    }
}

class filepath_ChunkResult {
    public let mutable rest: string
    public let mutable ok: boolean
    public let mutable err: errors_Error
    public new(r: string, o: boolean, e: errors_Error) {
        this.rest = r
        this.ok = o
        this.err = e
    }
}

class filepath_EscResult {
    public let mutable rune: integer
    public let mutable rest: string
    public let mutable err: errors_Error
    public new(r: integer, s: string, e: errors_Error) {
        this.rune = r
        this.rest = s
        this.err = e
    }
}

/// ErrBadPattern indicates a malformed pattern.
export let filepath_ErrBadPattern = errors_Error("syntax error in pattern")

let filepath_ErrInvalidPath = errors_Error("invalid path")

// ---- lazybuf (Clean's output buffer) --------------------------------------

// filepath_lazybuf is a lazily constructed path buffer.  It supports append,
// reading previously appended bytes, and retrieving the final string; it does
// not allocate a buffer until the output diverges from the source path.
class filepath_lazybuf {
    public let mutable source: string
    public let mutable buf: [integer]
    public let mutable w: integer
    public let mutable vol_and_path: string
    public let mutable vol_len: integer
    public let mutable materialized: boolean

    public new(source: string, vol_and_path: string, vol_len: integer) {
        this.source = source
        this.buf = [] as [integer]
        this.w = 0
        this.vol_and_path = vol_and_path
        this.vol_len = vol_len
        this.materialized = false
    }

    function index(i: integer) -> integer {
        if this.materialized {
            return this.buf[i]
        }
        return filepath_byte(this.source, i)
    }

    function append(c: integer) {
        if !this.materialized {
            if this.w < string_length(this.source) && filepath_byte(this.source, this.w) == c {
                this.w = this.w + 1
                return
            }
            // Go allocates a buffer the size of the source and writes at w;
            // index writes are what make backtracking reuse the space.
            let next: [integer] = []
            let mut i = 0
            let n = string_length(this.source)
            while i < n {
                if i < this.w {
                    next.push(filepath_byte(this.source, i))
                } else {
                    next.push(0)
                }
                i = i + 1
            }
            this.buf = next
            this.materialized = true
        }
        if this.w >= this.buf.length() {
            this.buf.push(c & 0xFF)
        } else {
            this.buf[this.w] = c & 0xFF
        }
        this.w = this.w + 1
    }

    function prepend(prefix: [integer]) {
        let next: [integer] = []
        let mut i = 0
        while i < prefix.length() {
            next.push(prefix[i] & 0xFF)
            i = i + 1
        }
        i = 0
        while i < this.w {
            next.push(this.buf[i])
            i = i + 1
        }
        this.buf = next
        this.w = this.w + prefix.length()
    }

    function path_string() -> string {
        if !this.materialized {
            return this.vol_and_path.substring(0, this.vol_len + this.w)
        }
        let head = this.vol_and_path.substring(0, this.vol_len)
        return head + filepath_bytes_to_string(this.buf, 0, this.w)
    }
}

// ---- volume names (Windows) ------------------------------------------------

function filepath_cut_path(path: string) -> filepath_CutPathResult {
    let n = string_length(path)
    let mut i = 0
    while i < n {
        if filepath_is_path_sep_byte(filepath_byte(path, i)) {
            return filepath_CutPathResult(path.substring(0, i), path.substring(i + 1, n), true)
        }
        i = i + 1
    }
    return filepath_CutPathResult(path, "", false)
}

function filepath_is_device_prefix(path: string) -> boolean {
    let n = string_length(path)
    if n < 3 {
        return false
    }
    let b0 = filepath_byte(path, 0)
    let b1 = filepath_byte(path, 1)
    let b2 = filepath_byte(path, 2)
    let hit = false
    // \\.  and  \\?  (two separators, then '.' or '?')
    if filepath_is_path_sep_byte(b0) && filepath_is_path_sep_byte(b1) && (b2 == 46 || b2 == 63) {
        hit = true
    }
    // \??  (one separator, then "??")
    if filepath_is_path_sep_byte(b0) && b1 == 63 && b2 == 63 {
        hit = true
    }
    if !hit {
        return false
    }
    if n > 3 && !filepath_is_path_sep_byte(filepath_byte(path, 3)) {
        return false
    }
    return true
}

// filepath_word_prefix tests whether s begins with word, ignoring ASCII case,
// and requires a separator after the word when s is longer (pathHasPrefixFold).
function filepath_word_prefix(s: string, word: string) -> boolean {
    let wl = string_length(word)
    if string_length(s) < wl {
        return false
    }
    let mut i = 0
    while i < wl {
        if filepath_upper_byte(filepath_byte(s, i)) != filepath_upper_byte(filepath_byte(word, i)) {
            return false
        }
        i = i + 1
    }
    if string_length(s) > wl && !filepath_is_path_sep_byte(filepath_byte(s, wl)) {
        return false
    }
    return true
}

function filepath_unc_len(path: string, prefix_len: integer) -> integer {
    let n = string_length(path)
    let count = 0
    let mut i = prefix_len
    while i < n {
        if filepath_is_path_sep_byte(filepath_byte(path, i)) {
            count = count + 1
            if count == 2 {
                return i
            }
        }
        i = i + 1
    }
    return n
}

function filepath_valid_volume_name_len(path: string, n: integer) -> integer {
    let mut p = path.substring(0, n)
    while string_length(p) > 0 {
        let cut = filepath_cut_path(p)
        if cut.before == ".." {
            return 0
        }
        p = cut.after
        if !cut.found {
            break
        }
    }
    return n
}

function filepath_volume_name_len(path: string) -> integer {
    if filepath_host_code != 1 {
        return 0
    }
    let n = string_length(path)
    if n >= 2 && filepath_byte(path, 1) == 58 {
        return 2
    }
    if n == 0 || !filepath_is_path_sep_byte(filepath_byte(path, 0)) {
        return 0
    }
    if filepath_is_device_prefix(path) {
        if n == 3 {
            return 3
        }
        let rest = path.substring(4, n)
        if filepath_word_prefix(rest, "UNC") {
            return filepath_valid_volume_name_len(path, filepath_unc_len(path, 8))
        }
        if filepath_word_prefix(rest, "GLOBALROOT") {
            return filepath_valid_volume_name_len(path, filepath_unc_len(path, 15))
        }
        let cut = filepath_cut_path(rest)
        if !cut.found {
            return filepath_valid_volume_name_len(path, n)
        }
        return filepath_valid_volume_name_len(path, n - string_length(cut.after) - 1)
    }
    if n >= 2 && filepath_is_path_sep_byte(filepath_byte(path, 1)) {
        return filepath_valid_volume_name_len(path, filepath_unc_len(path, 2))
    }
    return 0
}

// ---- Clean ----------------------------------------------------------------

// filepath_post_clean adjusts Clean's result so a relative path never turns
// into a rooted or absolute one (Windows only; a no-op elsewhere).
function filepath_post_clean(out: filepath_lazybuf) {
    if out.vol_len != 0 || !out.materialized {
        return
    }
    let mut i = 0
    while i < out.w {
        let b = out.buf[i]
        if filepath_is_path_sep_byte(b) {
            break
        }
        if b == 58 {
            let prefix: [integer] = [46, filepath_Separator]
            out.prepend(prefix)
            return
        }
        i = i + 1
    }
    if out.w >= 3 && filepath_is_path_sep_byte(out.buf[0]) && out.buf[1] == 63 && out.buf[2] == 63 {
        let prefix: [integer] = [filepath_Separator, 46]
        out.prepend(prefix)
    }
}

/// Clean returns the shortest path name equivalent to path by purely lexical
/// processing: it collapses separators, removes "." elements, resolves ".."
/// against the preceding element, and replaces slashes with Separator.
export function filepath_clean(path: string) -> string {
    let original = path
    let vol_len = filepath_volume_name_len(path)
    let src = path.substring(vol_len, string_length(path))
    if string_length(src) == 0 {
        if vol_len > 1 && filepath_is_path_sep_byte(filepath_byte(original, 0)) {
            // should be UNC or a device path
            return filepath_from_slash(original)
        }
        return original + "."
    }
    let rooted = filepath_is_path_sep_byte(filepath_byte(src, 0))

    // Invariants:
    //   reading from src; r is index of next byte to process.
    //   writing to out; out.w is index of next byte to write.
    //   dotdot is index in out where ".." must stop, either because it is the
    //   leading slash or because it is a leading ../../.. prefix.
    let n = string_length(src)
    let out = filepath_lazybuf(src, original, vol_len)
    let mut r = 0
    let mut dotdot = 0
    if rooted {
        out.append(filepath_Separator)
        r = 1
        dotdot = 1
    }

    while r < n {
        if filepath_is_path_sep_byte(filepath_byte(src, r)) {
            // empty path element
            r = r + 1
        } else if filepath_byte(src, r) == 46 && (r + 1 == n || filepath_is_path_sep_byte(filepath_byte(src, r + 1))) {
            // . element
            r = r + 1
        } else if filepath_byte(src, r) == 46 && filepath_byte(src, r + 1) == 46 && (r + 2 == n || filepath_is_path_sep_byte(filepath_byte(src, r + 2))) {
            // .. element: remove to last separator
            r = r + 2
            if out.w > dotdot {
                // can backtrack
                out.w = out.w - 1
                while out.w > dotdot && !filepath_is_path_sep_byte(out.index(out.w)) {
                    out.w = out.w - 1
                }
            } else if !rooted {
                // cannot backtrack, but not rooted, so append .. element
                if out.w > 0 {
                    out.append(filepath_Separator)
                }
                out.append(46)
                out.append(46)
                dotdot = out.w
            }
        } else {
            // real path element; add a separator if needed
            if (rooted && out.w != 1) || (!rooted && out.w != 0) {
                out.append(filepath_Separator)
            }
            while r < n && !filepath_is_path_sep_byte(filepath_byte(src, r)) {
                out.append(filepath_byte(src, r))
                r = r + 1
            }
        }
    }

    // Turn an empty string into "."
    if out.w == 0 {
        out.append(46)
    }

    if filepath_host_code == 1 {
        filepath_post_clean(out)
    }
    return filepath_from_slash(out.path_string())
}

// ---- IsLocal / Localize ---------------------------------------------------

function filepath_ascii_equal_fold(a: string, b: string) -> boolean {
    if string_length(a) != string_length(b) {
        return false
    }
    let mut i = 0
    while i < string_length(a) {
        if filepath_upper_byte(filepath_byte(a, i)) != filepath_upper_byte(filepath_byte(b, i)) {
            return false
        }
        i = i + 1
    }
    return true
}

function filepath_reserved_base_name(name: string) -> boolean {
    let n = string_length(name)
    if n == 3 {
        let u0 = filepath_upper_byte(filepath_byte(name, 0))
        let u1 = filepath_upper_byte(filepath_byte(name, 1))
        let u2 = filepath_upper_byte(filepath_byte(name, 2))
        if u0 == 67 && u1 == 79 && u2 == 78 {
            return true
        }
        if u0 == 80 && u1 == 82 && u2 == 78 {
            return true
        }
        if u0 == 65 && u1 == 85 && u2 == 88 {
            return true
        }
        if u0 == 78 && u1 == 85 && u2 == 76 {
            return true
        }
    }
    if n >= 4 {
        let u0 = filepath_upper_byte(filepath_byte(name, 0))
        let u1 = filepath_upper_byte(filepath_byte(name, 1))
        let u2 = filepath_upper_byte(filepath_byte(name, 2))
        if (u0 == 67 && u1 == 79 && u2 == 77) || (u0 == 76 && u1 == 80 && u2 == 84) {
            if n == 4 && filepath_byte(name, 3) >= 49 && filepath_byte(name, 3) <= 57 {
                return true
            }
            // Superscript ¹, ², ³ are considered numbers as well.
            if n == 5 && filepath_byte(name, 3) == 0xC2 {
                let b4 = filepath_byte(name, 4)
                if b4 == 0xB2 || b4 == 0xB3 || b4 == 0xB9 {
                    return true
                }
            }
            return false
        }
    }
    // CONIN$ / CONOUT$ open console handles.
    if n == 6 && filepath_byte(name, 5) == 36 && filepath_ascii_equal_fold(name, "CONIN$") {
        return true
    }
    if n == 7 && filepath_byte(name, 6) == 36 && filepath_ascii_equal_fold(name, "CONOUT$") {
        return true
    }
    return false
}

// filepath_reserved_name reports whether name is a Windows reserved device
// name.  Deviation: a reserved base name with a trailing extension is reported
// reserved without consulting RtlIsDosDeviceName_U (unreachable here).
function filepath_reserved_name(name: string) -> boolean {
    let n = string_length(name)
    let mut base_len = n
    let mut i = 0
    while i < n {
        let b = filepath_byte(name, i)
        if b == 58 || b == 46 {
            base_len = i
            break
        }
        i = i + 1
    }
    while base_len > 0 && filepath_byte(name, base_len - 1) == 32 {
        base_len = base_len - 1
    }
    if !filepath_reserved_base_name(name.substring(0, base_len)) {
        return false
    }
    if base_len == n {
        return true
    }
    // The path element is a reserved name with an extension; conservative.
    return true
}

function filepath_is_abs_value(path: string) -> boolean {
    if filepath_host_code != 1 {
        return string_length(path) > 0 && filepath_byte(path, 0) == 47
    }
    let l = filepath_volume_name_len(path)
    if l == 0 {
        return false
    }
    // A volume name starting with a double separator is absolute.
    if filepath_is_path_sep_byte(filepath_byte(path, 0)) && filepath_is_path_sep_byte(filepath_byte(path, 1)) {
        return true
    }
    let rest = path.substring(l, string_length(path))
    if string_length(rest) == 0 {
        return false
    }
    return filepath_is_path_sep_byte(filepath_byte(rest, 0))
}

/// IsAbs reports whether the path is absolute.
export function filepath_is_abs(path: string) -> boolean {
    return filepath_is_abs_value(path)
}

function filepath_is_local_unix(path: string) -> boolean {
    if filepath_is_abs_value(path) || string_length(path) == 0 {
        return false
    }
    let has_dots = false
    let mut p = path
    while string_length(p) > 0 {
        let mut i = 0
        while i < string_length(p) && filepath_byte(p, i) != 47 {
            i = i + 1
        }
        let part = p.substring(0, i)
        if part == "." || part == ".." {
            has_dots = true
            break
        }
        if i >= string_length(p) {
            p = ""
        } else {
            p = p.substring(i + 1, string_length(p))
        }
    }
    let mut cleaned = path
    if has_dots {
        cleaned = filepath_clean(path)
    }
    if cleaned == ".." || strings.has_prefix(cleaned, "../") {
        return false
    }
    return true
}

function filepath_is_local_windows(path: string) -> boolean {
    if string_length(path) == 0 {
        return false
    }
    if filepath_is_path_sep_byte(filepath_byte(path, 0)) {
        // Path rooted in the current drive.
        return false
    }
    if strings.index_byte(path, 58) >= 0 {
        // Colons are only valid when marking a drive letter ("C:foo").
        return false
    }
    let has_dots = false
    let mut p = path
    while string_length(p) > 0 {
        let cut = filepath_cut_path(p)
        if cut.before == "." || cut.before == ".." {
            has_dots = true
        }
        if filepath_reserved_name(cut.before) {
            return false
        }
        p = cut.after
        if !cut.found {
            break
        }
    }
    let mut cleaned = path
    if has_dots {
        cleaned = filepath_clean(path)
    }
    if cleaned == ".." || strings.has_prefix(cleaned, ".." + filepath_sep_text()) {
        return false
    }
    return true
}

/// IsLocal reports whether path, using lexical analysis only, is within the
/// subtree rooted at the directory in which it is evaluated.
export function filepath_is_local(path: string) -> boolean {
    if filepath_host_code == 1 {
        return filepath_is_local_windows(path)
    }
    return filepath_is_local_unix(path)
}

// filepath_valid_path is io/fs.ValidPath, inlined until that package exists.
function filepath_valid_path(name: string) -> boolean {
    if !utf8.valid_string(name) {
        return false
    }
    if name == "." {
        return true
    }
    if string_length(name) == 0 {
        return false
    }
    let mut s = name
    while true {
        let n = string_length(s)
        let mut i = 0
        while i < n && filepath_byte(s, i) != 47 {
            i = i + 1
        }
        let elem = s.substring(0, i)
        if string_length(elem) == 0 || elem == "." || elem == ".." {
            return false
        }
        if i >= n {
            break
        }
        s = s.substring(i + 1, n)
    }
    return true
}

/// Localize converts a slash-separated path into an operating system path.
/// The input must be a valid path as reported by io/fs.ValidPath.
export function filepath_localize(path: string) -> filepath_StringResult {
    if !filepath_valid_path(path) {
        return filepath_StringResult("", filepath_ErrInvalidPath)
    }
    if filepath_host_code != 1 {
        if strings.index_byte(path, 0) >= 0 {
            return filepath_StringResult("", filepath_ErrInvalidPath)
        }
        return filepath_StringResult(path, null)
    }
    // Reject bytes a Windows name cannot contain.
    let n = string_length(path)
    let mut i = 0
    while i < n {
        let b = filepath_byte(path, i)
        if b == 58 || b == 92 || b == 0 {
            return filepath_StringResult("", filepath_ErrInvalidPath)
        }
        i = i + 1
    }
    let contains_slash = strings.index_byte(path, 47) >= 0
    let mut p = path
    while string_length(p) > 0 {
        let mut j = 0
        while j < string_length(p) && filepath_byte(p, j) != 47 {
            j = j + 1
        }
        let element = p.substring(0, j)
        if filepath_reserved_name(element) {
            return filepath_StringResult("", filepath_ErrInvalidPath)
        }
        if j < string_length(p) {
            p = p.substring(j + 1, string_length(p))
        } else {
            p = ""
        }
    }
    if contains_slash {
        return filepath_StringResult(filepath_replace_byte(path, 47, 92), null)
    }
    return filepath_StringResult(path, null)
}

// ---- slashes ---------------------------------------------------------------

/// ToSlash replaces each separator with '/'.
export function filepath_to_slash(path: string) -> string {
    if filepath_host_code != 1 {
        return path
    }
    return filepath_replace_byte(path, 92, 47)
}

/// FromSlash replaces each '/' with the OS separator.
export function filepath_from_slash(path: string) -> string {
    if filepath_host_code != 1 {
        return path
    }
    return filepath_replace_byte(path, 47, 92)
}

// ---- SplitList -------------------------------------------------------------

function filepath_split_list_windows(path: string) -> [string] {
    let list: [string] = []
    let mut start = 0
    let mut quo = false
    let n = string_length(path)
    let mut i = 0
    while i < n {
        let ch = filepath_byte(path, i)
        if ch == 34 {
            quo = !quo
        } else if ch == 59 && !quo {
            list.push(path.substring(start, i))
            start = i + 1
        }
        i = i + 1
    }
    list.push(path.substring(start, n))
    // Remove quotes.
    let mut j = 0
    while j < list.length() {
        list[j] = filepath_remove_quotes(list[j])
        j = j + 1
    }
    return list
}

function filepath_remove_quotes(s: string) -> string {
    if strings.index_byte(s, 34) < 0 {
        return s
    }
    let out: [integer] = []
    let mut i = 0
    while i < string_length(s) {
        let c = filepath_byte(s, i)
        if c != 34 {
            out.push(c)
        }
        i = i + 1
    }
    return filepath_bytes_to_string(out, 0, out.length())
}

/// SplitList splits a list of paths joined by the OS-specific ListSeparator.
/// Unlike strings.Split, SplitList returns an empty slice for an empty string.
export function filepath_split_list(path: string) -> [string] {
    let empty: [string] = []
    if string_length(path) == 0 {
        return empty
    }
    if filepath_host_code == 1 {
        return filepath_split_list_windows(path)
    }
    return strings.split(path, filepath_list_separator_text_value)
}

// ---- Split / Ext / Base / Dir / VolumeName / Join -------------------------

/// Split splits path immediately following the final Separator, returning the
/// directory and file components (dir+file == path).
export function filepath_split(path: string) -> filepath_SplitResult {
    let vol = filepath_volume_name(path)
    let mut i = string_length(path) - 1
    while i >= string_length(vol) && !filepath_is_path_sep_byte(filepath_byte(path, i)) {
        i = i - 1
    }
    return filepath_SplitResult(path.substring(0, i + 1), path.substring(i + 1, string_length(path)))
}

/// Ext returns the file name extension of path (the suffix from the final dot
/// in the final element), or "".
export function filepath_ext(path: string) -> string {
    let mut i = string_length(path) - 1
    while i >= 0 && !filepath_is_path_sep_byte(filepath_byte(path, i)) {
        if filepath_byte(path, i) == 46 {
            return path.substring(i, string_length(path))
        }
        i = i - 1
    }
    return ""
}

/// Base returns the last element of path, stripped of trailing separators.
export function filepath_base(path: string) -> string {
    if string_length(path) == 0 {
        return "."
    }
    let mut p = path
    while string_length(p) > 0 && filepath_is_path_sep_byte(filepath_byte(p, string_length(p) - 1)) {
        p = p.substring(0, string_length(p) - 1)
    }
    let vol_len = filepath_volume_name_len(p)
    p = p.substring(vol_len, string_length(p))
    let mut i = string_length(p) - 1
    while i >= 0 && !filepath_is_path_sep_byte(filepath_byte(p, i)) {
        i = i - 1
    }
    if i >= 0 {
        p = p.substring(i + 1, string_length(p))
    }
    if string_length(p) == 0 {
        return filepath_sep_text()
    }
    return p
}

/// Dir returns all but the last element of path, Cleaned.
export function filepath_dir(path: string) -> string {
    let vol = filepath_volume_name(path)
    let mut i = string_length(path) - 1
    while i >= string_length(vol) && !filepath_is_path_sep_byte(filepath_byte(path, i)) {
        i = i - 1
    }
    let dir = filepath_clean(path.substring(string_length(vol), i + 1))
    if dir == "." && string_length(vol) > 2 {
        // must be UNC
        return vol
    }
    return vol + dir
}

/// VolumeName returns the leading volume name, or "".
export function filepath_volume_name(path: string) -> string {
    return filepath_from_slash(path.substring(0, filepath_volume_name_len(path)))
}

function filepath_join_unix(elems: [string]) -> string {
    let mut i = 0
    let n = elems.length()
    while i < n {
        if string_length(elems[i]) > 0 {
            let acc = ""
            let mut k = i
            let mut first = true
            while k < n {
                if !first {
                    acc = acc + filepath_sep_text()
                }
                acc = acc + elems[k]
                first = false
                k = k + 1
            }
            return filepath_clean(acc)
        }
        i = i + 1
    }
    return ""
}

function filepath_join_windows(elems: [string]) -> string {
    let b: [integer] = []
    let mut last = 0
    let mut i = 0
    while i < elems.length() {
        let mut e = elems[i]
        if b.length() == 0 {
            // Add the first non-empty path element unchanged.
        } else if filepath_is_path_sep_byte(last) {
            // Strip leading separators so non-UNC elements cannot create "\\\\".
            while string_length(e) > 0 && filepath_is_path_sep_byte(filepath_byte(e, 0)) {
                e = e.substring(1, string_length(e))
            }
            // If the path is "\" and the next element is "??", insert ".\"
            // so the result is "\.\??" rather than a Root Local Device path.
            if b.length() == 1 && strings.has_prefix(e, "??") && (string_length(e) == 2 || filepath_is_path_sep_byte(filepath_byte(e, 2))) {
                b.push(46)
                b.push(92)
                last = 92
            }
        } else if last == 58 {
            // Keep the path relative to the current directory on a drive.
        } else {
            b.push(92)
            last = 92
        }
        if string_length(e) > 0 {
            let mut k = 0
            while k < string_length(e) {
                b.push(filepath_byte(e, k))
                k = k + 1
            }
            last = filepath_byte(e, string_length(e) - 1)
        }
        i = i + 1
    }
    if b.length() == 0 {
        return ""
    }
    return filepath_clean(filepath_bytes_to_string(b, 0, b.length()))
}

/// Join joins any number of path elements into a single Cleaned path,
/// separating them with Separator.  Empty elements are ignored; an empty list
/// returns "".
export function filepath_join(elems: [string]) -> string {
    if filepath_host_code == 1 {
        return filepath_join_windows(elems)
    }
    return filepath_join_unix(elems)
}

// ---- Rel -------------------------------------------------------------------

function filepath_same_word(a: string, b: string) -> boolean {
    if filepath_host_code == 1 {
        return strings.equal_fold(a, b)
    }
    return a == b
}

/// Rel returns a relative path that is lexically equivalent to targ_path when
/// joined to base_path with an intervening separator.
export function filepath_rel(base_path: string, targ_path: string) -> filepath_StringResult {
    let base_vol = filepath_volume_name(base_path)
    let targ_vol = filepath_volume_name(targ_path)
    let mut base = filepath_clean(base_path)
    let mut targ = filepath_clean(targ_path)
    if filepath_same_word(targ, base) {
        return filepath_StringResult(".", null)
    }
    base = base.substring(string_length(base_vol), string_length(base))
    targ = targ.substring(string_length(targ_vol), string_length(targ))
    if base == "." {
        base = ""
    } else if string_length(base) == 0 && filepath_volume_name_len(base_vol) > 2 {
        // Treat a bare UNC volume like \\host\share as its root directory.
        base = filepath_sep_text()
    }
    if string_length(targ) == 0 && filepath_volume_name_len(targ_vol) > 2 {
        targ = filepath_sep_text()
    }

    // Can't use IsAbs: "\a" and "a" are both relative on Windows.
    let base_slashed = string_length(base) > 0 && filepath_is_path_sep_byte(filepath_byte(base, 0))
    let targ_slashed = string_length(targ) > 0 && filepath_is_path_sep_byte(filepath_byte(targ, 0))
    let slashes_differ = false
    if base_slashed {
        if !targ_slashed {
            slashes_differ = true
        }
    } else {
        if targ_slashed {
            slashes_differ = true
        }
    }
    if slashes_differ || !filepath_same_word(base_vol, targ_vol) {
        return filepath_StringResult("", errors_Error("Rel: can't make " + targ_path + " relative to " + base_path))
    }

    let bl = string_length(base)
    let tl = string_length(targ)
    let mut b0 = 0
    let mut bi = 0
    let mut t0 = 0
    let mut ti = 0
    while true {
        while bi < bl && !filepath_is_path_sep_byte(filepath_byte(base, bi)) {
            bi = bi + 1
        }
        while ti < tl && !filepath_is_path_sep_byte(filepath_byte(targ, ti)) {
            ti = ti + 1
        }
        if !filepath_same_word(targ.substring(t0, ti), base.substring(b0, bi)) {
            break
        }
        if bi < bl {
            bi = bi + 1
        }
        if ti < tl {
            ti = ti + 1
        }
        // Both paths exhausted after matching the last elements: equivalent.
        if bi == bl && ti == tl {
            return filepath_StringResult(".", null)
        }
        b0 = bi
        t0 = ti
    }
    if base.substring(b0, bi) == ".." {
        return filepath_StringResult("", errors_Error("Rel: can't make " + targ_path + " relative to " + base_path))
    }
    if b0 != bl {
        // Base elements left: go up before going down.
        let seps = filepath_count_sep(base.substring(b0, bl))
        let mut out = ".."
        let mut k = 0
        while k < seps {
            out = out + filepath_sep_text() + ".."
            k = k + 1
        }
        if t0 != tl {
            out = out + filepath_sep_text() + targ.substring(t0, tl)
        }
        return filepath_StringResult(filepath_clean(out), null)
    }
    return filepath_StringResult(targ.substring(t0, tl), null)
}

function filepath_count_sep(s: string) -> integer {
    let count = 0
    let mut i = 0
    while i < string_length(s) {
        if filepath_is_path_sep_byte(filepath_byte(s, i)) {
            count = count + 1
        }
        i = i + 1
    }
    return count
}

// ---- HasPrefix (deprecated in Go) -----------------------------------------

/// HasPrefix exists for historical compatibility and should not be used.
export function filepath_has_prefix(p: string, prefix: string) -> boolean {
    if strings.has_prefix(p, prefix) {
        return true
    }
    if filepath_host_code != 1 {
        return false
    }
    return strings.has_prefix(strings.to_lower(p), strings.to_lower(prefix))
}

// ---- Match ----------------------------------------------------------------

function filepath_scan_chunk(pattern: string) -> filepath_ScanResult {
    let mut star = false
    let mut pat = pattern
    while string_length(pat) > 0 && filepath_byte(pat, 0) == 42 {
        pat = pat.substring(1, string_length(pat))
        star = true
    }
    let inrange = false
    let n = string_length(pat)
    let mut i = 0
    while i < n {
        let c = filepath_byte(pat, i)
        if c == 92 {
            // Error check handled in match_chunk: bad pattern.
            if filepath_host_code != 1 && i + 1 < n {
                i = i + 1
            }
        } else if c == 91 {
            inrange = true
        } else if c == 93 {
            inrange = false
        } else if c == 42 {
            if !inrange {
                return filepath_ScanResult(star, pat.substring(0, i), pat.substring(i, n))
            }
        }
        i = i + 1
    }
    return filepath_ScanResult(star, pat, "")
}

function filepath_get_esc(chunk: string) -> filepath_EscResult {
    let n = string_length(chunk)
    if n == 0 {
        return filepath_EscResult(0, "", filepath_ErrBadPattern)
    }
    let c0 = filepath_byte(chunk, 0)
    if c0 == 45 || c0 == 93 {
        return filepath_EscResult(0, "", filepath_ErrBadPattern)
    }
    let mut ch = chunk
    if c0 == 92 && filepath_host_code != 1 {
        ch = ch.substring(1, string_length(ch))
        if string_length(ch) == 0 {
            return filepath_EscResult(0, "", filepath_ErrBadPattern)
        }
    }
    let width: [integer] = [0]
    let r = utf8.decode_at(ch, 0, width)
    let rest = ch.substring(width[0], string_length(ch))
    if r == utf8.RuneError && width[0] == 1 {
        return filepath_EscResult(r, rest, filepath_ErrBadPattern)
    }
    if string_length(rest) == 0 {
        return filepath_EscResult(r, rest, filepath_ErrBadPattern)
    }
    return filepath_EscResult(r, rest, null)
}

// filepath_match_chunk checks whether chunk matches the beginning of s.  If
// so, it returns the remainder of s (after the match).
function filepath_match_chunk(chunk: string, s: string) -> filepath_ChunkResult {
    // failed records whether the match has failed.  After the match fails the
    // loop keeps processing chunk, checking that the pattern is well-formed
    // but no longer reading s.
    let failed = false
    let mut ch = chunk
    let mut str = s
    while string_length(ch) > 0 {
        if string_length(str) == 0 {
            failed = true
        }
        let c0 = filepath_byte(ch, 0)
        if c0 == 91 {
            // character class
            let mut r = 0
            if !failed {
                let width: [integer] = [0]
                r = utf8.decode_at(str, 0, width)
                str = str.substring(width[0], string_length(str))
            }
            ch = ch.substring(1, string_length(ch))
            let negated = false
            if string_length(ch) > 0 && filepath_byte(ch, 0) == 94 {
                negated = true
                ch = ch.substring(1, string_length(ch))
            }
            let matched = false
            let nrange = 0
            let parsing = true
            while parsing {
                if string_length(ch) > 0 && filepath_byte(ch, 0) == 93 && nrange > 0 {
                    ch = ch.substring(1, string_length(ch))
                    parsing = false
                } else {
                    let lo_res = filepath_get_esc(ch)
                    if lo_res.err != null {
                        return filepath_ChunkResult("", false, lo_res.err)
                    }
                    let lo = lo_res.rune
                    let mut hi = lo
                    ch = lo_res.rest
                    if filepath_byte(ch, 0) == 45 {
                        let hi_res = filepath_get_esc(ch.substring(1, string_length(ch)))
                        if hi_res.err != null {
                            return filepath_ChunkResult("", false, hi_res.err)
                        }
                        hi = hi_res.rune
                        ch = hi_res.rest
                    }
                    if lo <= r && r <= hi {
                        matched = true
                    }
                    nrange = nrange + 1
                }
            }
            // X cannot compare booleans with ==, so spell out the XOR.
            if matched {
                if negated {
                    failed = true
                }
            } else {
                if !negated {
                    failed = true
                }
            }
        } else if c0 == 63 {
            if !failed {
                failed = filepath_is_path_sep_byte(filepath_byte(str, 0))
                let width: [integer] = [0]
                utf8.decode_at(str, 0, width)
                str = str.substring(width[0], string_length(str))
            }
            ch = ch.substring(1, string_length(ch))
        } else if c0 == 92 && filepath_host_code != 1 {
            ch = ch.substring(1, string_length(ch))
            if string_length(ch) == 0 {
                return filepath_ChunkResult("", false, filepath_ErrBadPattern)
            }
            if !failed {
                if filepath_byte(ch, 0) != filepath_byte(str, 0) {
                    failed = true
                }
                str = str.substring(1, string_length(str))
            }
            ch = ch.substring(1, string_length(ch))
        } else {
            if !failed {
                if filepath_byte(ch, 0) != filepath_byte(str, 0) {
                    failed = true
                }
                str = str.substring(1, string_length(str))
            }
            ch = ch.substring(1, string_length(ch))
        }
    }
    if failed {
        return filepath_ChunkResult("", false, null)
    }
    return filepath_ChunkResult(str, true, null)
}

/// Match reports whether name matches the shell file name pattern.  Path
/// segments in the pattern must be separated by Separator; '*' and '?' never
/// match a separator.  On Windows, '\' is a separator and cannot escape.
export function filepath_match_name(pattern: string, name: string) -> filepath_MatchResult {
    let mut pat = pattern
    let mut s = name
    let sep = filepath_sep_text()
    while string_length(pat) > 0 {
        let scanned = filepath_scan_chunk(pat)
        let star = scanned.star
        let chunk = scanned.chunk
        pat = scanned.rest
        if star && string_length(chunk) == 0 {
            // Trailing * matches the rest unless it contains a separator.
            return filepath_MatchResult(strings.index(s, sep) < 0, null)
        }
        // Look for a match at the current position.
        let head = filepath_match_chunk(chunk, s)
        // If this is the last chunk, make sure we exhausted the name.
        if head.ok && (string_length(head.rest) == 0 || string_length(pat) > 0) {
            s = head.rest
            continue
        }
        if head.err != null {
            return filepath_MatchResult(false, head.err)
        }
        if star {
            // Look for a match skipping i+1 bytes; cannot skip a separator.
            let matched_rest = false
            let mut i = 0
            let n = string_length(s)
            while i < n && !filepath_is_path_sep_byte(filepath_byte(s, i)) {
                let tail = filepath_match_chunk(chunk, s.substring(i + 1, n))
                if tail.ok {
                    if string_length(pat) == 0 && string_length(tail.rest) > 0 {
                        i = i + 1
                        // keep scanning
                    } else {
                        s = tail.rest
                        matched_rest = true
                        i = n
                    }
                } else if tail.err != null {
                    return filepath_MatchResult(false, tail.err)
                } else {
                    i = i + 1
                }
            }
            if matched_rest {
                continue
            }
        }
        return filepath_MatchResult(false, null)
    }
    return filepath_MatchResult(string_length(s) == 0, null)
}
