module std.path

import std.errors
import std.strings
import std.unicode.utf8

// Package path implements utility routines for manipulating slash-separated
// paths, such as the paths in URLs.  It is a 1:1 port of Go's path package,
// which is OS-independent: '/' is the only separator here.  For paths with
// drive letters or backslashes use std.path.filepath.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c src/path/path.go
//         (test tables: src/path/path_test.go)
//         matching: src/path/match.go      (test tables: src/path/match_test.go)
// API map:
//   Base                            -> path.base
//   Clean                           -> path.clean
//   Dir                             -> path.dir
//   Ext                             -> path.ext
//   IsAbs                           -> path.is_abs
//   Join                            -> path.join            (takes [string]: no variadics)
//   Match                           -> path.match_name      (returns MatchResult)
//   Split                           -> path.split           (returns SplitResult)
//   ErrBadPattern                   -> path.ErrBadPattern
//
// Deviations:
//   * Go's Match returns (bool, error); X has no tuples, so it is
//     path_MatchResult(matched, err): err is null unless the pattern is
//     malformed, in which case matched is false and err == path.ErrBadPattern.
//   * Go's Split returns (dir, file); it is path_SplitResult(dir, file).
//   * Go's variadic Join(elem ...string) takes one [string].
//   * Match is named match_name because `match` is a reserved word in X
//     (`path.match(...)` does not parse).  Its path-specific semantics are
//     kept: '/' is matched literally, never skipped by '*' or '?', and '\\'
//     escapes on every host (Go's path, unlike filepath, has no OS variant).
//   * path.is_local is a package extension, not a Go `path` export: Go has no
//     IsLocal in src/path, only in path/filepath, where it is OS-dependent
//     (internal/filepathlite).  std.path is slash-separated by definition, so
//     this is the Unix rule (filepathlite's unixIsLocal), i.e. the same rule
//     std.path.filepath applies on a non-Windows host.  Windows-only checks
//     (reserved device names, drive/volume parsing) belong to
//     std.path.filepath and are deliberately not applied here.  It is not part
//     of Go's path API map.
//   * Match needs UTF-8 decoding for '?' and character classes.  X strings may
//     hold arbitrary bytes and have no rune type; invalid UTF-8 is decoded the
//     way Go's utf8.DecodeRuneInString does, so paths.Match's
//     `r == utf8.RuneError && n == 1` check is preserved.
//   * No path is ever copied in Clean's fast path: the lazy buffer only
//     materializes when the output diverges from the input, exactly as Go's.

// ---- result classes --------------------------------------------------------

export class path_SplitResult {
    public let mutable dir: string
    public let mutable file: string
    public new(d: string, f: string) {
        this.dir = d
        this.file = f
    }
}

export class path_MatchResult {
    public let mutable matched: boolean
    public let mutable err: errors_Error
    public new(m: boolean, e: errors_Error) {
        this.matched = m
        this.err = e
    }
}

class path_ScanResult {
    public let mutable star: boolean
    public let mutable chunk: string
    public let mutable rest: string
    public new(s: boolean, c: string, r: string) {
        this.star = s
        this.chunk = c
        this.rest = r
    }
}

class path_ChunkResult {
    public let mutable rest: string
    public let mutable ok: boolean
    public let mutable err: errors_Error
    public new(r: string, o: boolean, e: errors_Error) {
        this.rest = r
        this.ok = o
        this.err = e
    }
}

class path_EscResult {
    public let mutable rune: integer
    public let mutable rest: string
    public let mutable err: errors_Error
    public new(r: integer, s: string, e: errors_Error) {
        this.rune = r
        this.rest = s
        this.err = e
    }
}

/// ErrBadPattern indicates a pattern was malformed.
export let path_ErrBadPattern = errors_Error("syntax error in pattern")

// ---- byte helpers ----------------------------------------------------------

// path_byte reads byte i as an unsigned value (string indexing sign-extends).
function path_byte(s: string, i: integer) -> integer {
    return (s[i] as integer) & 0xFF
}

// ---- lazybuf (Clean's output buffer) --------------------------------------

// path_lazybuf is a lazily constructed path buffer.  It supports append,
// reading previously appended bytes, and retrieving the final string; it does
// not allocate a buffer to hold the output until that output diverges from s.
class path_lazybuf {
    public let mutable s: string
    public let mutable buf: [integer]
    public let mutable w: integer
    public let mutable materialized: boolean

    public new(source: string) {
        this.s = source
        this.buf = [] as [integer]
        this.w = 0
        this.materialized = false
    }

    function index(i: integer) -> integer {
        if this.materialized {
            return this.buf[i]
        }
        return path_byte(this.s, i)
    }

    function append(c: integer) {
        let value = c & 0xFF
        if !this.materialized {
            if this.w < string_length(this.s) && path_byte(this.s, this.w) == value {
                this.w = this.w + 1
                return
            }
            // Go: b.buf = make([]byte, len(b.s)); copy(b.buf, b.s[:b.w]).
            // X has no index writes past length(), so copy the same prefix
            // and keep the tail implicit: buf[w] may be beyond length and is
            // written with push, never with b.buf[w] = c.
            let next: [integer] = []
            let mut i = 0
            while i < this.w {
                next.push(path_byte(this.s, i))
                i = i + 1
            }
            this.buf = next
            this.materialized = true
        }
        if this.w >= this.buf.length() {
            this.buf.push(value)
        } else {
            this.buf[this.w] = value
        }
        this.w = this.w + 1
    }

    function path_string() -> string {
        if !this.materialized {
            return this.s.substring(0, this.w)
        }
        let mut out: [integer] = []
        let mut i = 0
        while i < this.w {
            out.push(this.buf[i])
            i = i + 1
        }
        return path_bytes_to_string(out, 0, out.length())
    }
}

function path_bytes_to_string(bytes: [integer], offset: integer, count: integer) -> string {
    return strings.from_bytes(bytes, offset, count)
}

// ---- Clean ----------------------------------------------------------------

/// Clean returns the shortest path name equivalent to path by purely lexical
/// processing.  It applies the following rules iteratively until no further
/// processing can be done:
///
///  1. Replace multiple slashes with a single slash.
///  2. Eliminate each . path name element (the current directory).
///  3. Eliminate each inner .. path name element (the parent directory) along
///     with the non-.. element that precedes it.
///  4. Eliminate .. elements that begin a rooted path: that is, replace "/.."
///     by "/" at the beginning of a path.
///
/// The returned path ends in a slash only if it is the root "/".
/// If the result of this process is an empty string, Clean returns ".".
export function path_clean(src: string) -> string {
    if string_length(src) == 0 {
        return "."
    }

    let rooted = path_byte(src, 0) == 47
    let n = string_length(src)

    // Invariants:
    //   reading from src; r is index of next byte to process.
    //   writing to buf; w is index of next byte to write.
    //   dotdot is index in buf where .. must stop, either because it is the
    //   leading slash or it is a leading ../../.. prefix.
    let out = path_lazybuf(src)
    let mut r = 0
    let mut dotdot = 0
    if rooted {
        out.append(47)
        r = 1
        dotdot = 1
    }

    while r < n {
        let c0 = path_byte(src, r)
        if c0 == 47 {
            // empty path element
            r = r + 1
        } else if c0 == 46 && (r + 1 == n || path_byte(src, r + 1) == 47) {
            // . element
            r = r + 1
        } else if c0 == 46 && path_byte(src, r + 1) == 46 && (r + 2 == n || path_byte(src, r + 2) == 47) {
            // .. element: remove to last /
            r = r + 2
            if out.w > dotdot {
                // can backtrack
                out.w = out.w - 1
                while out.w > dotdot && out.index(out.w) != 47 {
                    out.w = out.w - 1
                }
            } else if !rooted {
                // cannot backtrack, but not rooted, so append .. element.
                if out.w > 0 {
                    out.append(47)
                }
                out.append(46)
                out.append(46)
                dotdot = out.w
            }
        } else {
            // real path element.
            // add slash if needed
            if (rooted && out.w != 1) || (!rooted && out.w != 0) {
                out.append(47)
            }
            // copy element
            while r < n && path_byte(src, r) != 47 {
                out.append(path_byte(src, r))
                r = r + 1
            }
        }
    }

    // Turn empty string into "."
    if out.w == 0 {
        out.append(46)
    }

    return out.path_string()
}

// ---- Split ----------------------------------------------------------------

/// Split splits path immediately following the final slash, separating it into
/// a directory and file name component.  If there is no slash in path, Split
/// returns an empty dir and file set to path.  The returned values have the
/// property that path = dir+file.
export function path_split(src: string) -> path_SplitResult {
    let mut i = string_length(src) - 1
    while i >= 0 && path_byte(src, i) != 47 {
        i = i - 1
    }
    return path_SplitResult(src.substring(0, i + 1), src.substring(i + 1, string_length(src)))
}

// ---- Join -----------------------------------------------------------------

/// Join joins any number of path elements into a single path, separating them
/// with slashes.  Empty elements are ignored.  The result is Cleaned.
/// However, if the argument list is empty or all its elements are empty, Join
/// returns an empty string.
export function path_join(elems: [string]) -> string {
    let mut size = 0
    let mut i = 0
    while i < elems.length() {
        size = size + string_length(elems[i])
        i = i + 1
    }
    if size == 0 {
        return ""
    }
    let buf: [integer] = []
    i = 0
    while i < elems.length() {
        let e = elems[i]
        let start = buf.length() > 0
        if start || string_length(e) > 0 {
            if start {
                buf.push(47)
            }
            let mut k = 0
            while k < string_length(e) {
                buf.push(path_byte(e, k))
                k = k + 1
            }
        }
        i = i + 1
    }
    return path_clean(path_bytes_to_string(buf, 0, buf.length()))
}

// ---- Ext / Base / IsAbs / Dir ---------------------------------------------

/// Ext returns the file name extension used by path.  The extension is the
/// suffix beginning at the final dot in the final slash-separated element of
/// path; it is empty if there is no dot.
export function path_ext(src: string) -> string {
    let mut i = string_length(src) - 1
    while i >= 0 && path_byte(src, i) != 47 {
        if path_byte(src, i) == 46 {
            return src.substring(i, string_length(src))
        }
        i = i - 1
    }
    return ""
}

/// Base returns the last element of path.  Trailing slashes are removed before
/// extracting the last element.  If the path is empty, Base returns ".".
/// If the path consists entirely of slashes, Base returns "/".
export function path_base(src: string) -> string {
    let mut p = src
    if string_length(p) == 0 {
        return "."
    }
    // Strip trailing slashes.
    while string_length(p) > 0 && path_byte(p, string_length(p) - 1) == 47 {
        p = p.substring(0, string_length(p) - 1)
    }
    // Find the last element
    let mut i = string_length(p) - 1
    while i >= 0 && path_byte(p, i) != 47 {
        i = i - 1
    }
    if i >= 0 {
        p = p.substring(i + 1, string_length(p))
    }
    // If empty now, it had only slashes.
    if string_length(p) == 0 {
        return "/"
    }
    return p
}

/// IsAbs reports whether the path is absolute.
export function path_is_abs(src: string) -> boolean {
    if string_length(src) == 0 {
        return false
    }
    return path_byte(src, 0) == 47
}

/// Dir returns all but the last element of path, typically the path's
/// directory.  After dropping the final element using Split, the path is
/// Cleaned and trailing slashes are removed.  If the path is empty, Dir
/// returns ".".  If the path consists entirely of slashes followed by
/// non-slash bytes, Dir returns a single slash.  In any other case, the
/// returned path does not end in a slash.
export function path_dir(src: string) -> string {
    let s = path_split(src)
    return path_clean(s.dir)
}

// ---- IsLocal (extension; see the header) ----------------------------------

function path_has_prefix(s: string, prefix: string) -> boolean {
    let n = string_length(prefix)
    if string_length(s) < n {
        return false
    }
    let mut i = 0
    while i < n {
        if path_byte(s, i) != path_byte(prefix, i) {
            return false
        }
        i = i + 1
    }
    return true
}

/// IsLocal reports whether path, using lexical analysis only, has all of these
/// properties: it is within the subtree rooted at the directory in which it is
/// evaluated, it is not absolute, and it is not empty.
///
/// This is a path package extension (Go has no IsLocal in src/path; only
/// path/filepath exports it, OS-dependently).  Since this package is
/// slash-separated by definition, the Unix lexical rule is used; Windows-only
/// reserved-name and volume checks live in std.path.filepath.
export function path_is_local(src: string) -> boolean {
    if path_is_abs(src) || string_length(src) == 0 {
        return false
    }
    let has_dots = false
    let mut p = src
    while string_length(p) > 0 {
        let mut i = 0
        while i < string_length(p) && path_byte(p, i) != 47 {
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
    let mut cleaned = src
    if has_dots {
        cleaned = path_clean(src)
    }
    if cleaned == ".." || path_has_prefix(cleaned, "../") {
        return false
    }
    return true
}

// ---- Match ----------------------------------------------------------------

// path_scan_chunk gets the next segment of pattern, which is a non-star string
// possibly preceded by a star.
function path_scan_chunk(pattern: string) -> path_ScanResult {
    let mut star = false
    let mut pat = pattern
    while string_length(pat) > 0 && path_byte(pat, 0) == 42 {
        pat = pat.substring(1, string_length(pat))
        star = true
    }
    let mut inrange = false
    let n = string_length(pat)
    let mut i = 0
    while i < n {
        let c = path_byte(pat, i)
        if c == 92 {
            // error check handled in match_chunk: bad pattern.
            if i + 1 < n {
                i = i + 1
            }
        } else if c == 91 {
            inrange = true
        } else if c == 93 {
            inrange = false
        } else if c == 42 {
            if !inrange {
                return path_ScanResult(star, pat.substring(0, i), pat.substring(i, n))
            }
        }
        i = i + 1
    }
    return path_ScanResult(star, pat, "")
}

// path_get_esc gets a possibly-escaped character from chunk, for a character
// class.
function path_get_esc(chunk: string) -> path_EscResult {
    if string_length(chunk) == 0 || path_byte(chunk, 0) == 45 || path_byte(chunk, 0) == 93 {
        return path_EscResult(0, "", path_ErrBadPattern)
    }
    let mut ch = chunk
    if path_byte(ch, 0) == 92 {
        ch = ch.substring(1, string_length(ch))
        if string_length(ch) == 0 {
            return path_EscResult(0, "", path_ErrBadPattern)
        }
    }
    let width: [integer] = [0]
    let r = utf8.decode_at(ch, 0, width)
    let bad = false
    if r == utf8.RuneError && width[0] == 1 {
        bad = true
    }
    let nchunk = ch.substring(width[0], string_length(ch))
    if string_length(nchunk) == 0 {
        bad = true
    }
    if bad {
        return path_EscResult(r, nchunk, path_ErrBadPattern)
    }
    return path_EscResult(r, nchunk, null)
}

// path_match_chunk checks whether chunk matches the beginning of s.  If so, it
// returns the remainder of s (after the match).  Chunk is all single-character
// operators: literals, char classes, and ?.
function path_match_chunk(chunk: string, s: string) -> path_ChunkResult {
    // failed records whether the match has failed.  After the match fails the
    // loop continues on processing chunk, checking that the pattern is
    // well-formed but no longer reading s.
    let mut failed = false
    let mut ch = chunk
    let mut str = s
    while string_length(ch) > 0 {
        if string_length(str) == 0 {
            failed = true
        }
        let c0 = path_byte(ch, 0)
        if c0 == 91 {
            // character class
            let mut r = 0
            if !failed {
                let width: [integer] = [0]
                r = utf8.decode_at(str, 0, width)
                str = str.substring(width[0], string_length(str))
            }
            ch = ch.substring(1, string_length(ch))
            // possibly negated
            let mut negated = false
            if string_length(ch) > 0 && path_byte(ch, 0) == 94 {
                negated = true
                ch = ch.substring(1, string_length(ch))
            }
            // parse all ranges
            let mut matched = false
            let mut nrange = 0
            while true {
                if string_length(ch) > 0 && path_byte(ch, 0) == 93 && nrange > 0 {
                    ch = ch.substring(1, string_length(ch))
                    break
                }
                let lo_res = path_get_esc(ch)
                if lo_res.err != null {
                    return path_ChunkResult("", false, lo_res.err)
                }
                let lo = lo_res.rune
                let mut hi = lo
                ch = lo_res.rest
                if string_length(ch) > 0 && path_byte(ch, 0) == 45 {
                    let hi_res = path_get_esc(ch.substring(1, string_length(ch)))
                    if hi_res.err != null {
                        return path_ChunkResult("", false, hi_res.err)
                    }
                    hi = hi_res.rune
                    ch = hi_res.rest
                }
                if lo <= r && r <= hi {
                    matched = true
                }
                nrange = nrange + 1
            }
            // failed = failed || match == negated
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
                failed = path_byte(str, 0) == 47
                let width: [integer] = [0]
                utf8.decode_at(str, 0, width)
                str = str.substring(width[0], string_length(str))
            }
            ch = ch.substring(1, string_length(ch))
        } else if c0 == 92 {
            ch = ch.substring(1, string_length(ch))
            if string_length(ch) == 0 {
                return path_ChunkResult("", false, path_ErrBadPattern)
            }
            if !failed {
                if path_byte(ch, 0) != path_byte(str, 0) {
                    failed = true
                }
                str = str.substring(1, string_length(str))
            }
            ch = ch.substring(1, string_length(ch))
        } else {
            if !failed {
                if path_byte(ch, 0) != path_byte(str, 0) {
                    failed = true
                }
                str = str.substring(1, string_length(str))
            }
            ch = ch.substring(1, string_length(ch))
        }
    }
    if failed {
        return path_ChunkResult("", false, null)
    }
    return path_ChunkResult(str, true, null)
}

/// Match reports whether name matches the shell pattern.  The pattern syntax
/// is:
///
///	pattern:   { term }
///	term:      '*'         matches any sequence of non-/ characters
///	           '?'         matches any single non-/ character
///	           '[' [ '^' ] { character-range } ']'
///	                       character class (must be non-empty)
///	           c           matches character c (c != '*', '?', '\\', '[')
///	           '\\' c      matches character c
///	character-range:
///	           c           matches character c (c != '\\', '-', ']')
///	           '\\' c      matches character c
///	           lo '-' hi   matches character c for lo <= c <= hi
///
/// Match requires pattern to match all of name, not just a substring.  The
/// only possible returned error is ErrBadPattern, when pattern is malformed.
export function path_match_name(pattern: string, name: string) -> path_MatchResult {
    let mut pat = pattern
    let mut s = name
    while string_length(pat) > 0 {
        let scanned = path_scan_chunk(pat)
        let star = scanned.star
        let chunk = scanned.chunk
        pat = scanned.rest
        if star && string_length(chunk) == 0 {
            // Trailing * matches rest of string unless it has a /.
            return path_MatchResult(path_index_byte(s, 47) < 0, null)
        }
        // Look for match at current position.
        let head = path_match_chunk(chunk, s)
        // if we're the last chunk, make sure we've exhausted the name
        // otherwise we'll give a false result even if we could still match
        // using the star
        if head.ok && (string_length(head.rest) == 0 || string_length(pat) > 0) {
            s = head.rest
            continue
        }
        if head.err != null {
            return path_MatchResult(false, head.err)
        }
        if star {
            // Look for match skipping i+1 bytes.  Cannot skip /.
            let matched_rest = false
            let mut i = 0
            let n = string_length(s)
            while i < n && path_byte(s, i) != 47 {
                let tail = path_match_chunk(chunk, s.substring(i + 1, n))
                if tail.ok {
                    // if we're the last chunk, make sure we exhausted the name
                    if string_length(pat) == 0 && string_length(tail.rest) > 0 {
                        i = i + 1
                    } else {
                        s = tail.rest
                        matched_rest = true
                        i = n
                    }
                } else if tail.err != null {
                    return path_MatchResult(false, tail.err)
                } else {
                    i = i + 1
                }
            }
            if matched_rest {
                // `continue Pattern` in Go: restart the outer loop.
                continue
            }
        }
        // Before returning false with no error, check that the remainder of
        // the pattern is syntactically valid.
        while string_length(pat) > 0 {
            let rest_scan = path_scan_chunk(pat)
            pat = rest_scan.rest
            let check = path_match_chunk(rest_scan.chunk, "")
            if check.err != null {
                return path_MatchResult(false, check.err)
            }
        }
        return path_MatchResult(false, null)
    }
    return path_MatchResult(string_length(s) == 0, null)
}

// path_index_byte is strings.IndexByte for the one byte Match needs; it keeps
// path free of a std.strings dependency.
function path_index_byte(s: string, b: integer) -> integer {
    let mut i = 0
    while i < string_length(s) {
        if path_byte(s, i) == (b & 0xFF) {
            return i
        }
        i = i + 1
    }
    return -1
}
