// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package regexp implements regular expression search.
//
// The syntax of the regular expressions accepted is the same
// general syntax used by Perl, Python, and other languages.
// More precisely, it is the syntax accepted by RE2 and described at
// https://golang.org/s/re2syntax, except for \C.
// For an overview of the syntax, see the [regexp/syntax] package.
//
// The regexp implementation provided by this package is
// guaranteed to run in time linear in the size of the input.
// (This is a property not guaranteed by most open source
// implementations of regular expressions.) For more information
// about this property, see https://swtch.com/~rsc/regexp/regexp1.html
// or any book about automata theory.
//
// All characters are UTF-8-encoded code points.
// Following [utf8.DecodeRune], each byte of an invalid UTF-8 sequence
// is treated as if it encoded utf8.RuneError (U+FFFD).
//
// There are 24 methods of [Regexp] that match a regular expression and identify
// the matched text. Their names are matched by this regular expression:
//
//	(All|Find|FindAll)(String)?(Submatch)?(Index)?
//
// The ‘All’ variants return an iterator over successive non-overlapping
// matches of the entire expression. The ‘FindAll’ variants return a slice
// of those matches instead. Empty matches abutting a preceding
// match are ignored. The ‘FindAll’ variants take an extra integer argument, n.
// If n >= 0, the function returns at most n matches/submatches;
// otherwise, it returns all of them.
//
// The ‘Find’ variants return only the first match that All or FindAll would return.
//
// If ‘String’ is present, the argument is a string; otherwise it is a []byte.
//
// By default, each returned match is denoted by the substring matching the
// regular expression, of type string or []byte according to the type of the argument.
// If ‘Submatch’ is present, each match is represented instead by a slice of
// the substrings matching the regular expression's parenthesized subexpressions
// (also known as capturing groups), numbered from left to right in order of opening
// parenthesis. Submatch 0 is the match of the entire expression, submatch 1 is
// the match of the first parenthesized subexpression, and so on.
// If ‘Index’ is present, each substring is instead denoted by a pair of byte indexes
// within the input string. If an index is negative or substring is nil, it means that
// the subexpression did not match any string in the input. For ‘String’ versions,
// an empty string means either no match or an empty match.
//
// There is also a subset of the methods that can be applied to text read from
// an [io.RuneReader]: [Regexp.MatchReader], [Regexp.FindReaderIndex],
// [Regexp.FindReaderSubmatchIndex].
// Note that regular expression matches may need to
// examine text beyond the text returned by a match, so the methods that
// match text from an [io.RuneReader] may read arbitrarily far into the input
// before returning.
//
// (There are a few other methods that do not match this pattern.)

// Translated from go1.27.5 src/regexp/regexp.go
module regexp

import bytes
import io
import iter
import regexp.syntax
import slices
import strconv
import strings
import sync
import unicode
import unicode.utf8

// Regexp is the representation of a compiled regular expression.
// A Regexp is safe for concurrent use by multiple tasks,
// except for configuration methods, such as `Regexp.longest`.
export struct Regexp {
    expr: string,
    prog: &syntax::Prog,
    onepass: &OnePassProg,
    num_subexp_field: integer,
    max_bit_state_len: integer,
    subexp_names_field: [string],
    prefix: string,
    prefix_bytes: [byte],
    prefix_rune: character,
    prefix_end: uint32,
    mpool: integer,
    matchcap: integer,
    prefix_complete: boolean,
    cond: syntax::EmptyOp,
    min_input_len: integer,
    longest_field: boolean,
}

// Regexp.string returns the source text used to compile the regular expression.
export function (re: &Regexp).string() -> string {
    return re.expr
}

// Regexp.copy returns a new `Regexp` object copied from re.
// Calling `Regexp.longest` on one copy does not affect another.
// Deprecated: In earlier releases, when using a `Regexp` in multiple tasks,
// giving each task its own copy helped to avoid lock contention.
// As of Go 1.12, using Copy is no longer necessary to avoid lock contention.
// Copy may still be appropriate if the reason for its use is to make
// two copies with different `Regexp.longest` settings.
export function (re: &Regexp).copy() -> &Regexp {
    let mutable re2 = *re
    return &re2
}

// compile parses a regular expression and returns, if successful,
// a `Regexp` object that can be used to match against text.
// When matching against text, the regexp returns a match that
// begins as early as possible in the input (leftmost), and among those
// it chooses the one that a backtracking search would have found first.
// This so-called leftmost-first matching is the same semantics
// that Perl, Python, and other implementations use, although this
// package implements it without the expense of backtracking.
// For POSIX leftmost-longest matching, see `compile_posix`.
export function compile(expr: string) -> (&Regexp, Error) {
    return compile_inner(expr, syntax::PERL, false)
}

// compile_posix is like `compile` but restricts the regular expression
// to POSIX ERE (egrep) syntax and changes the match semantics to
// leftmost-longest.
// That is, when matching against text, the regexp returns a match that
// begins as early as possible in the input (leftmost), and among those
// it chooses a match that is as long as possible.
// This so-called leftmost-longest matching is the same semantics
// that early regular expression implementations used and that POSIX
// specifies.
// However, there can be multiple leftmost-longest matches, with different
// submatch choices, and here this package diverges from POSIX.
// Among the possible leftmost-longest matches, this package chooses
// the one that a backtracking search would have found first, while POSIX
// specifies that the match be chosen to maximize the length of the first
// subexpression, then the second, and so on from left to right.
// The POSIX rule is computationally prohibitive and not even well-defined.
// See https://swtch.com/~rsc/regexp/regexp2.html#posix for details.
export function compile_posix(expr: string) -> (&Regexp, Error) {
    return compile_inner(expr, syntax::POSIX, true)
}

// Regexp.longest makes future searches prefer the leftmost-longest match.
// That is, when matching against text, the regexp returns a match that
// begins as early as possible in the input (leftmost), and among those
// it chooses a match that is as long as possible.
// This method modifies the `Regexp` and may not be called concurrently
// with any other methods.
export function (mutable re: &Regexp).longest() {
    re.longest_field = true
}

function compile_inner(expr: string, mode: syntax::Flags, longest: boolean) -> (&Regexp, Error) {
    let (mutable re, mutable err) = syntax::parse(expr, mode)
    if err != nil {
        return (nil, err)
    }
    let max_cap = re.max_cap()
    let cap_names = re.cap_names()
    re = re.simplify()
    let mutable prog: &syntax::Prog = nil
    (prog, err) = syntax::compile(re)
    if err != nil {
        return (nil, err)
    }
    let mutable matchcap = prog.num_cap
    if matchcap < 2 {
        matchcap = 2
    }
    let mutable regexp = &Regexp {
        expr: expr,
        prog: prog,
        onepass: compile_one_pass(prog),
        num_subexp_field: max_cap,
        subexp_names_field: cap_names,
        cond: prog.start_cond(),
        longest_field: longest,
        matchcap: matchcap,
        min_input_len: min_input_len(re),
    }
    if regexp.onepass == nil {
        (regexp.prefix, regexp.prefix_complete) = prog.prefix()
        regexp.max_bit_state_len = max_bit_state_len(prog)
    } else {
        (regexp.prefix, regexp.prefix_complete, regexp.prefix_end) = one_pass_prefix(prog)
    }
    if regexp.prefix != "" {
        regexp.prefix_bytes = regexp.prefix as [byte]
        (regexp.prefix_rune, _) = utf8::decode_rune_in_string(regexp.prefix)
    }
    let n = prog.inst.length()
    let mutable i = 0
    while match_size[i] != 0 and match_size[i] < n {
        i += 1
    }
    regexp.mpool = i
    return (regexp, nil)
}

let match_size = ([integer; 5]) { 128, 512, 2048, 16384, 0 }

let mutable match_pool: [sync::Pool; match_size.length()]

// Regexp.get returns a machine to use for matching re.
// It uses the re's machine cache if possible, to avoid
// unnecessary allocation.
function (re: &Regexp).get() -> &Machine {
    let (mutable m, ok) = try_as<&Machine>(match_pool[re.mpool].get())
    if not ok {
        m = &Machine {}
    }
    m.re = re
    m.p = re.prog
    if m.matchcap.capacity() < re.matchcap {
        m.matchcap = ([integer])::with_length(re.matchcap)
        for t in m.pool {
            t.cap = ([integer])::with_length(re.matchcap)
        }
    }
    let mutable n = match_size[re.mpool]
    if n == 0 {
        n = re.prog.inst.length()
    }
    if m.q0.sparse.length() < n {
        m.q0 = Queue { sparse: ([uint32])::with_length(n), dense: ([Entry])::with_capacity(n) }
        m.q1 = Queue { sparse: ([uint32])::with_length(n), dense: ([Entry])::with_capacity(n) }
    }
    return m
}

// Regexp.put returns a machine to the correct machine pool.
function (re: &Regexp).put(mutable m: &Machine) {
    m.re = nil
    m.p = nil
    m.inputs.clear()
    match_pool[re.mpool].put(m)
}

// min_input_len walks the regexp to find the minimum length of any matchable input.
function min_input_len(re: &syntax::Regexp) -> integer {
    when re.op is {
        syntax::OP_ANY_CHAR | syntax::OP_ANY_CHAR_NOT_NL | syntax::OP_CHAR_CLASS => {
            return 1
        }
        syntax::OP_LITERAL => {
            let mutable l = 0
            for r in re.rune {
                if r == utf8::RUNE_ERROR {
                    l += 1
                } else {
                    l += utf8::rune_len(r)
                }
            }
            return l
        }
        syntax::OP_CAPTURE | syntax::OP_PLUS => {
            return min_input_len(re.sub[0])
        }
        syntax::OP_REPEAT => {
            return re.min * min_input_len(re.sub[0])
        }
        syntax::OP_CONCAT => {
            let mutable l = 0
            for sub in re.sub {
                l += min_input_len(sub)
            }
            return l
        }
        syntax::OP_ALTERNATE => {
            let mutable l = min_input_len(re.sub[0])
            let mutable lnext: integer = 0
            for sub in re.sub[1..] {
                lnext = min_input_len(sub)
                if lnext < l {
                    l = lnext
                }
            }
            return l
        }
        _ => {
            return 0
        }
    }
}

// must_compile is like `compile` but panics if the expression cannot be parsed.
// It simplifies safe initialization of global variables holding compiled regular
// expressions.
export function must_compile(str: string) -> &Regexp {
    let (regexp, err) = compile(str)
    if err != nil {
        panic("regexp: Compile(" + quote(str) + "): " + err.error())
    }
    return regexp
}

// must_compile_posix is like `compile_posix` but panics if the expression cannot be parsed.
// It simplifies safe initialization of global variables holding compiled regular
// expressions.
export function must_compile_posix(str: string) -> &Regexp {
    let (regexp, err) = compile_posix(str)
    if err != nil {
        panic("regexp: CompilePOSIX(" + quote(str) + "): " + err.error())
    }
    return regexp
}

function quote(s: string) -> string {
    if strconv::can_backquote(s) {
        return "`" + s + "`"
    }
    return strconv::quote(s)
}

// Regexp.num_subexp returns the number of parenthesized subexpressions in this `Regexp`.
export function (re: &Regexp).num_subexp() -> integer {
    return re.num_subexp_field
}

// Regexp.subexp_names returns the names of the parenthesized subexpressions
// in this `Regexp`. The name for the first sub-expression is names[1],
// so that if m is a match slice, the name for m[i] is SubexpNames()[i].
// Since the Regexp as a whole cannot be named, names[0] is always
// the empty string. The slice should not be modified.
export function (re: &Regexp).subexp_names() -> [string] {
    return re.subexp_names_field
}

// Regexp.subexp_index returns the index of the first subexpression with the given name,
// or -1 if there is no subexpression with that name.
// Note that multiple subexpressions can be written using the same name, as in
// (?P<bob>a+)(?P<bob>b+), which declares two subexpressions named "bob".
// In this case, SubexpIndex returns the index of the leftmost such subexpression
// in the regular expression.
export function (re: &Regexp).subexp_index(name: string) -> integer {
    if name != "" {
        for (i, s) in re.subexp_names_field {
            if name == s {
                return i
            }
        }
    }
    return -1
}

const END_OF_TEXT: character = -1

// Input abstracts different representations of the input text. It provides
// one-character lookahead.
interface Input {
    private function step(pos: integer) -> (character, integer)
    private function can_check_prefix() -> boolean
    private function has_prefix(re: &Regexp) -> boolean
    private function index(re: &Regexp, pos: integer) -> integer
    private function context(pos: integer) -> LazyFlag
}

// InputString scans a string.
struct InputString {
    str: string,
}

function (i: &InputString).step(pos: integer) -> (character, integer) {
    if pos < i.str.length() {
        return utf8::decode_rune_in_string(i.str[pos..])
    }
    return (END_OF_TEXT, 0)
}

function (i: &InputString).can_check_prefix() -> boolean {
    return true
}

function (i: &InputString).has_prefix(re: &Regexp) -> boolean {
    return strings::has_prefix(i.str, re.prefix)
}

function (i: &InputString).index(re: &Regexp, pos: integer) -> integer {
    return strings::index(i.str[pos..], re.prefix)
}

function (i: &InputString).context(pos: integer) -> LazyFlag {
    let mutable r1 = END_OF_TEXT
    let mutable r2 = END_OF_TEXT
    if (pos - 1) as uint < i.str.length() as uint {
        (r1, _) = utf8::decode_last_rune_in_string(i.str[..<pos])
    }
    if pos as uint < i.str.length() as uint {
        (r2, _) = utf8::decode_rune_in_string(i.str[pos..])
    }
    return new_lazy_flag(r1, r2)
}

// InputBytes scans a byte slice.
struct InputBytes {
    str: [byte],
}

function (i: &InputBytes).step(pos: integer) -> (character, integer) {
    if pos < i.str.length() {
        return utf8::decode_rune(i.str[pos..])
    }
    return (END_OF_TEXT, 0)
}

function (i: &InputBytes).can_check_prefix() -> boolean {
    return true
}

function (i: &InputBytes).has_prefix(re: &Regexp) -> boolean {
    return bytes::has_prefix(i.str, re.prefix_bytes)
}

function (i: &InputBytes).index(re: &Regexp, pos: integer) -> integer {
    return bytes::index(i.str[pos..], re.prefix_bytes)
}

function (i: &InputBytes).context(pos: integer) -> LazyFlag {
    let mutable r1 = END_OF_TEXT
    let mutable r2 = END_OF_TEXT
    if (pos - 1) as uint < i.str.length() as uint {
        (r1, _) = utf8::decode_last_rune(i.str[..<pos])
    }
    if pos as uint < i.str.length() as uint {
        (r2, _) = utf8::decode_rune(i.str[pos..])
    }
    return new_lazy_flag(r1, r2)
}

// InputReader scans a RuneReader.
struct InputReader {
    r: io::RuneReader,
    at_eot: boolean,
    pos: integer,
}

function (mutable i: &InputReader).step(pos: integer) -> (character, integer) {
    if not i.at_eot and pos != i.pos {
        return (END_OF_TEXT, 0)
    }
    let (r, w, err) = i.r.read_rune()
    if err != nil {
        i.at_eot = true
        return (END_OF_TEXT, 0)
    }
    i.pos += w
    return (r, w)
}

function (i: &InputReader).can_check_prefix() -> boolean {
    return false
}

function (i: &InputReader).has_prefix(re: &Regexp) -> boolean {
    return false
}

function (i: &InputReader).index(re: &Regexp, pos: integer) -> integer {
    return -1
}

function (i: &InputReader).context(pos: integer) -> LazyFlag {
    return 0
}

// Regexp.literal_prefix returns a literal string that must begin any match
// of the regular expression re. It returns the boolean true if the
// literal string comprises the entire regular expression.
export function (re: &Regexp).literal_prefix() -> (string, boolean) {
    return (re.prefix, re.prefix_complete)
}

// Regexp.match_reader reports whether the text returned by the `io::RuneReader`
// contains any match of the regular expression re.
export function (mutable re: &Regexp).match_reader(r: io::RuneReader) -> boolean {
    return re.do_match(r, nil, "")
}

// Regexp.match_string reports whether the string s
// contains any match of the regular expression re.
export function (mutable re: &Regexp).match_string(s: string) -> boolean {
    return re.do_match(nil, nil, s)
}

// Regexp.match reports whether the byte slice b
// contains any match of the regular expression re.
export function (mutable re: &Regexp).match(b: [byte]) -> boolean {
    return re.do_match(nil, b, "")
}

// match_reader reports whether the text returned by the `io::RuneReader`
// contains any match of the regular expression pattern.
// More complicated queries need to use `compile` and the full `Regexp` interface.
export function match_reader(pattern: string, r: io::RuneReader) -> (boolean, Error) {
    let mutable err: Error = nil
    let mutable re: &Regexp = nil
    (re, err) = compile(pattern)
    if err != nil {
        return (false, err)
    }
    return (re.match_reader(r), nil)
}

// match_string reports whether the string s
// contains any match of the regular expression pattern.
// More complicated queries need to use `compile` and the full `Regexp` interface.
export function match_string(pattern: string, s: string) -> (boolean, Error) {
    let mutable err: Error = nil
    let mutable re: &Regexp = nil
    (re, err) = compile(pattern)
    if err != nil {
        return (false, err)
    }
    return (re.match_string(s), nil)
}

// match reports whether the byte slice b
// contains any match of the regular expression pattern.
// More complicated queries need to use `compile` and the full `Regexp` interface.
export function match(pattern: string, b: [byte]) -> (boolean, Error) {
    let mutable err: Error = nil
    let mutable re: &Regexp = nil
    (re, err) = compile(pattern)
    if err != nil {
        return (false, err)
    }
    return (re.match(b), nil)
}

// Regexp.replace_all_string returns a copy of src, replacing matches of the `Regexp`
// with the replacement string repl.
// Inside repl, $ signs are interpreted as in `Regexp.expand`.
export function (mutable re: &Regexp).replace_all_string(src: string, repl: string) -> string {
    let mutable n = 2
    if strings::contains(repl, "$") {
        n = 2 * (re.num_subexp_field + 1)
    }
    let b = re.replace_all_inner(nil, src, n, function(dst: [byte], match: [integer]) -> [byte] {
        return re.expand_inner(dst, repl, nil, src, match)
    })
    return b as string
}

// Regexp.replace_all_literal_string returns a copy of src, replacing matches of the `Regexp`
// with the replacement string repl. The replacement repl is substituted directly,
// without using `Regexp.expand`.
export function (mutable re: &Regexp).replace_all_literal_string(src: string, repl: string) -> string {
    return re.replace_all_inner(nil, src, 2, function(dst: [byte], match: [integer]) -> [byte] {
        return dst.extend(repl)
    }) as string
}

// Regexp.replace_all_string_func returns a copy of src in which all matches of the
// `Regexp` have been replaced by the return value of function repl applied
// to the matched substring. The replacement returned by repl is substituted
// directly, without using `Regexp.expand`.
export function (mutable re: &Regexp).replace_all_string_func(src: string, repl: (string) -> string) -> string {
    let b = re.replace_all_inner(nil, src, 2, function(dst: [byte], match: [integer]) -> [byte] {
        return dst.extend(repl(src[match[0]..<match[1]]))
    })
    return b as string
}

function (mutable re: &Regexp).replace_all_inner(bsrc: [byte], src: string, mutable nmatch: integer, repl: ([byte], [integer]) -> [byte]) -> [byte] {
    let mutable last_match_end = 0
    let mutable search_pos = 0
    let mutable buf: [byte] = nil
    let mutable end_pos: integer = 0
    if bsrc != nil {
        end_pos = bsrc.length()
    } else {
        end_pos = src.length()
    }
    if nmatch > re.prog.num_cap {
        nmatch = re.prog.num_cap
    }
    let dst_cap: [integer; 2] = ([integer; 2])::zero()
    while search_pos <= end_pos {
        let a = re.find_inner(nil, bsrc, src, search_pos, nmatch, dst_cap[..<0])
        if a.length() == 0 {
            break
        }
        if bsrc != nil {
            buf = buf.extend(bsrc[last_match_end..<a[0]])
        } else {
            buf = buf.extend(src[last_match_end..<a[0]])
        }
        if a[1] > last_match_end or a[0] == 0 {
            buf = repl(buf, a)
        }
        last_match_end = a[1]
        let mutable width: integer = 0
        if bsrc != nil {
            (_, width) = utf8::decode_rune(bsrc[search_pos..])
        } else {
            (_, width) = utf8::decode_rune_in_string(src[search_pos..])
        }
        if search_pos + width > a[1] {
            search_pos += width
        } else if search_pos + 1 > a[1] {
            search_pos += 1
        } else {
            search_pos = a[1]
        }
    }
    if bsrc != nil {
        buf = buf.extend(bsrc[last_match_end..])
    } else {
        buf = buf.extend(src[last_match_end..])
    }
    return buf
}

// Regexp.replace_all returns a copy of src, replacing matches of the `Regexp`
// with the replacement text repl.
// Inside repl, $ signs are interpreted as in `Regexp.expand`.
export function (mutable re: &Regexp).replace_all(src: [byte], repl: [byte]) -> [byte] {
    let mutable n = 2
    if bytes::index_byte(repl, '$') >= 0 {
        n = 2 * (re.num_subexp_field + 1)
    }
    let mutable srepl = ""
    let b = re.replace_all_inner(src, "", n, function(dst: [byte], match: [integer]) -> [byte] {
        if srepl.length() != repl.length() {
            srepl = repl as string
        }
        return re.expand_inner(dst, srepl, src, "", match)
    })
    return b
}

// Regexp.replace_all_literal returns a copy of src, replacing matches of the `Regexp`
// with the replacement bytes repl. The replacement repl is substituted directly,
// without using `Regexp.expand`.
export function (mutable re: &Regexp).replace_all_literal(src: [byte], repl: [byte]) -> [byte] {
    return re.replace_all_inner(src, "", 2, function(dst: [byte], match: [integer]) -> [byte] {
        return dst.extend(repl)
    })
}

// Regexp.replace_all_func returns a copy of src in which all matches of the
// `Regexp` have been replaced by the return value of function repl applied
// to the matched byte slice. The replacement returned by repl is substituted
// directly, without using `Regexp.expand`.
export function (mutable re: &Regexp).replace_all_func(src: [byte], repl: ([byte]) -> [byte]) -> [byte] {
    return re.replace_all_inner(src, "", 2, function(dst: [byte], match: [integer]) -> [byte] {
        return dst.extend(repl(src[match[0]..<match[1]]))
    })
}

// Bitmap used by func special to check whether a character needs to be escaped.
let mutable special_bytes: [byte; 16]

// special reports whether byte b needs to be escaped by QuoteMeta.
function special(b: byte) -> boolean {
    return b < utf8::RUNE_SELF and special_bytes[b % 16] & (1 << (b / 16)) != 0
}

function init() {
    for b in "\\.+*?()|[]{}^$" as [byte] {
        special_bytes[b % 16] |= 1 << (b / 16)
    }
}

// quote_meta returns a string that escapes all regular expression metacharacters
// inside the argument text; the returned string is a regular expression matching
// the literal text.
export function quote_meta(s: string) -> string {
    let mutable i: integer = 0
    {
        i = 0
        while i < s.length() {
            if special(s[i]) {
                break
            }
            i += 1
        }
    }
    if i >= s.length() {
        return s
    }
    let mutable b = ([byte])::with_length(2 * s.length() - i)
    b.copy_from(s[..<i])
    let mutable j = i
    while i < s.length() {
        if special(s[i]) {
            b[j] = '\\'
            j += 1
        }
        b[j] = s[i]
        j += 1
        i += 1
    }
    return b[..<j] as string
}

// The number of capture values in the program may correspond
// to fewer capturing expressions than are in the regexp.
// For example, "(a){0}" turns into an empty program, so the
// maximum capture in the program is 0 but we need to return
// an expression for \1.  Pad appends -1s to the slice a as needed.
function (re: &Regexp).pad(mutable a: [integer]) -> [integer] {
    if a == nil {
        return nil
    }
    let n = (1 + re.num_subexp_field) * 2
    while a.length() < n {
        a = a.appending(-1)
    }
    return a
}

// Regexp.matches yields the location of successive matches in the input text.
// The input text is b if non-nil, otherwise s.
function (mutable re: &Regexp).matches(s: string, b: [byte], mutable max: integer, ncap: integer) -> iter::Seq<[integer]> {
    return function(yield: ([integer]) -> boolean) {
        if max == 0 {
            return
        }
        let mutable end: integer = 0
        if b == nil {
            end = s.length()
        } else {
            end = b.length()
        }
        let mutable matches: [integer] = nil
        {
            let mutable pos = 0
            let mutable prev_match_end = -1
            while pos <= end {
                matches = re.find_inner(nil, b, s, pos, ncap, matches[..<0])
                if matches.length() == 0 {
                    break
                }
                let mutable accept = true
                if matches[1] == pos {
                    if matches[0] == prev_match_end {
                        accept = false
                    }
                    let mutable width: integer = 0
                    if b == nil {
                        let mutable is = InputString { str: s }
                        (_, width) = is.step(pos)
                    } else {
                        let mutable ib = InputBytes { str: b }
                        (_, width) = ib.step(pos)
                    }
                    if width > 0 {
                        pos += width
                    } else {
                        pos = end + 1
                    }
                } else {
                    pos = matches[1]
                }
                prev_match_end = matches[1]
                if accept {
                    if not yield(re.pad(matches)) {
                        return
                    }
                    if max > 0 {
                        {
                            max -= 1
                            if max == 0 {
                                return
                            }
                        }
                    }
                }
            }
        }
    }
}

// Regexp.find returns the text of the leftmost match for re in b.
// The return value is nil for no match.
export function (mutable re: &Regexp).find(b: [byte]) -> [byte] {
    let dst_cap: [integer; 2] = ([integer; 2])::zero()
    let a = re.find_inner(nil, b, "", 0, 2, dst_cap[..<0])
    if a == nil {
        return nil
    }
    return b[a[0]..<a[1]].clip()
}

// Regexp.find_string returns the text of the leftmost match for re in s.
// The return value is the empty string both for an empty match and for no match.
// To distinguish those two cases, use `Regexp.find_string_index` or `Regexp.find_string_submatch`.
export function (mutable re: &Regexp).find_string(s: string) -> string {
    let dst_cap: [integer; 2] = ([integer; 2])::zero()
    let a = re.find_inner(nil, nil, s, 0, 2, dst_cap[..<0])
    if a == nil {
        return ""
    }
    return s[a[0]..<a[1]]
}

// Regexp.find_index returns the location of the leftmost match for re in b.
// The match itself is at b[m[0]:m[1]].
// The return value is nil for no match.
export function (mutable re: &Regexp).find_index(b: [byte]) -> [integer] {
    let mutable m: [integer] = nil
    m = re.find_inner(nil, b, "", 0, 2, nil)
    if m == nil {
        return nil
    }
    return m[0..<2]
}

// Regexp.find_string_index returns the location of the leftmost match for re in s.
// The match itself is at s[m[0]:m[1]].
// The return value is nil for no match.
export function (mutable re: &Regexp).find_string_index(s: string) -> [integer] {
    let mutable m: [integer] = nil
    m = re.find_inner(nil, nil, s, 0, 2, nil)
    if m == nil {
        return nil
    }
    return m[0..<2]
}

// Regexp.find_reader_index returns the location of the leftmost match for re in r.
// The match starts at byte index m[0] and ends just before byte index m[1].
// The return value is nil for no match.
// FindReaderIndex may read arbitrarily far from r,
// including reading beyond the returned match.
export function (mutable re: &Regexp).find_reader_index(r: io::RuneReader) -> [integer] {
    let mutable m: [integer] = nil
    m = re.find_inner(r, nil, "", 0, 2, nil)
    if m == nil {
        return nil
    }
    return m[0..<2]
}

// Regexp.find_submatch returns the first match for re in b, including submatches.
// The overall match is m[0], the first submatch is m[1], and so on.
// The return value is nil for no match.
export function (mutable re: &Regexp).find_submatch(b: [byte]) -> [[byte]] {
    let dst_cap: [integer; 4] = ([integer; 4])::zero()
    let m = re.find_inner(nil, b, "", 0, re.prog.num_cap, dst_cap[..<0])
    if m == nil {
        return nil
    }
    let mutable sub = ([[byte]])::with_length(1 + re.num_subexp_field)
    for i in 0..<sub.length() {
        if 2 * i < m.length() and m[2 * i] >= 0 {
            sub[i] = b[m[2 * i]..<m[2 * i + 1]].clip()
        }
    }
    return sub
}

// Regexp.find_string_submatch returns the first match for re in s, including submatches.
// The overall match is s[0], the first submatch is s[1], and so on.
// The return value is nil for no match.
export function (mutable re: &Regexp).find_string_submatch(s: string) -> [string] {
    let dst_cap: [integer; 4] = ([integer; 4])::zero()
    let a = re.find_inner(nil, nil, s, 0, re.prog.num_cap, dst_cap[..<0])
    if a == nil {
        return nil
    }
    let mutable ret = ([string])::with_length(1 + re.num_subexp_field)
    for i in 0..<ret.length() {
        if 2 * i < a.length() and a[2 * i] >= 0 {
            ret[i] = s[a[2 * i]..<a[2 * i + 1]]
        }
    }
    return ret
}

// Regexp.find_submatch_index returns the first match for re in b, including submatches.
// The overall match is b[m[0]:m[1]], the first submatch is b[m[2]:m[3]], and so on.
// The return value is nil for no match.
export function (mutable re: &Regexp).find_submatch_index(b: [byte]) -> [integer] {
    return re.pad(re.find_inner(nil, b, "", 0, re.prog.num_cap, nil))
}

// Regexp.find_string_submatch_index returns the first match for re in s, including submatches.
// The overall match is s[m[0]:m[1]], the first submatch is s[m[2]:m[3]], and so on.
// The return value is nil for no match.
export function (mutable re: &Regexp).find_string_submatch_index(s: string) -> [integer] {
    return re.pad(re.find_inner(nil, nil, s, 0, re.prog.num_cap, nil))
}

// Regexp.find_reader_submatch_index returns the first match for re in r, including submatches.
// The overall match is at byte index m[0] up to m[1],
// the first submatch is at byte index m[2] up to m[3], and so on.
// The return value is nil for no match.
// FindReaderSubmatchIndex may read arbitrarily far from r,
// including reading beyond the returned match.
export function (mutable re: &Regexp).find_reader_submatch_index(r: io::RuneReader) -> [integer] {
    return re.pad(re.find_inner(r, nil, "", 0, re.prog.num_cap, nil))
}

// Regexp.all_inner returns at most n matches for re in b.
function (mutable re: &Regexp).all_inner(b: [byte], n: integer) -> iter::Seq<[byte]> {
    return function(yield: ([byte]) -> boolean) {
        for m in re.matches("", b, n, 2) {
            if not yield(b[m[0]..<m[1]].clip()) {
                break
            }
        }
    }
}

// Regexp.all_string_inner returns at most n matches for re in s.
function (mutable re: &Regexp).all_string_inner(s: string, n: integer) -> iter::Seq<string> {
    return function(yield: (string) -> boolean) {
        for m in re.matches(s, nil, n, 2) {
            if not yield(s[m[0]..<m[1]]) {
                break
            }
        }
    }
}

// Regexp.all_index_inner returns the locations of at most n matches for re in b.
function (mutable re: &Regexp).all_index_inner(b: [byte], n: integer) -> iter::Seq<[integer]> {
    return function(yield: ([integer]) -> boolean) {
        for m in re.matches("", b, n, 2) {
            if not yield([m[0], m[1]]) {
                break
            }
        }
    }
}

// Regexp.all_string_index_inner returns the locations of at most n matches for re in s.
function (mutable re: &Regexp).all_string_index_inner(s: string, n: integer) -> iter::Seq<[integer]> {
    return function(yield: ([integer]) -> boolean) {
        for m in re.matches(s, nil, n, 2) {
            if not yield([m[0], m[1]]) {
                break
            }
        }
    }
}

// Regexp.all_submatch_inner returns the locations of at most n matches for re in b,
// including submatch locations.
function (mutable re: &Regexp).all_submatch_inner(b: [byte], n: integer) -> iter::Seq<[[byte]]> {
    return function(yield: ([[byte]]) -> boolean) {
        for m in re.matches("", b, n, re.prog.num_cap) {
            let mutable sub = ([[byte]])::with_length(m.length() / 2)
            for i in 0..<sub.length() {
                if m[2 * i] >= 0 {
                    sub[i] = b[m[2 * i]..<m[2 * i + 1]].clip()
                }
            }
            if not yield(sub) {
                break
            }
        }
    }
}

// Regexp.all_string_submatch_inner returns the locations of at most n matches for re in s,
// including submatch locations.
function (mutable re: &Regexp).all_string_submatch_inner(s: string, n: integer) -> iter::Seq<[string]> {
    return function(yield: ([string]) -> boolean) {
        for m in re.matches(s, nil, n, re.prog.num_cap) {
            let mutable sub = ([string])::with_length(m.length() / 2)
            for i in 0..<sub.length() {
                if m[2 * i] >= 0 {
                    sub[i] = s[m[2 * i]..<m[2 * i + 1]]
                }
            }
            if not yield(sub) {
                break
            }
        }
    }
}

// Regexp.all_submatch_index_inner returns the locations of at most n matches for re in b,
// including submatch locations.
function (mutable re: &Regexp).all_submatch_index_inner(b: [byte], n: integer) -> iter::Seq<[integer]> {
    return function(yield: ([integer]) -> boolean) {
        for m in re.matches("", b, n, re.prog.num_cap) {
            if not yield(slices::clone(m)) {
                break
            }
        }
    }
}

// Regexp.all_string_submatch_index_inner returns the locations of at most n matches for re in s,
// including submatch locations.
function (mutable re: &Regexp).all_string_submatch_index_inner(s: string, n: integer) -> iter::Seq<[integer]> {
    return function(yield: ([integer]) -> boolean) {
        for m in re.matches(s, nil, n, re.prog.num_cap) {
            if not yield(slices::clone(m)) {
                break
            }
        }
    }
}

// All returns all the matches for re in b.
function (mutable re: &Regexp).all(b: [byte]) -> iter::Seq<[byte]> {
    return re.all_inner(b, -1)
}

// AllString returns all the matches for re in s.
function (mutable re: &Regexp).all_string(s: string) -> iter::Seq<string> {
    return re.all_string_inner(s, -1)
}

// AllIndex returns the locations of all matches for re in b.
function (mutable re: &Regexp).all_index(b: [byte]) -> iter::Seq<[integer]> {
    return re.all_index_inner(b, -1)
}

// AllStringIndex returns the locations of all matches for re in s.
function (mutable re: &Regexp).all_string_index(s: string) -> iter::Seq<[integer]> {
    return re.all_string_index_inner(s, -1)
}

// AllSubmatch returns the locations of all matches for re in b,
// including submatch locations.
// In each returned match m, the overall match is m[0],
// the first submatch is m[1], and so on.
function (mutable re: &Regexp).all_submatch(b: [byte]) -> iter::Seq<[[byte]]> {
    return re.all_submatch_inner(b, -1)
}

// AllStringSubmatch returns the locations of all matches for re in s,
// including submatch locations.
// In each returned match m, m[0] is the overall match,
// m[1] is the first submatch, and so on.
function (mutable re: &Regexp).all_string_submatch(s: string) -> iter::Seq<[string]> {
    return re.all_string_submatch_inner(s, -1)
}

// AllSubmatchIndex returns the locations of all matches for re in b,
// including submatch locations.
// In each returned match m, the overall match is b[m[0]:m[1]],
// the first submatch is b[m[2]:m[3]], and so on.
function (mutable re: &Regexp).all_submatch_index(b: [byte]) -> iter::Seq<[integer]> {
    return re.all_submatch_index_inner(b, -1)
}

// AllStringSubmatchIndex returns the locations of all matches for re in s,
// including submatch locations.
// In each returned match m, the overall match is s[m[0]:m[1]],
// the first submatch is s[m[2]:m[3]], and so on.
function (mutable re: &Regexp).all_string_submatch_index(s: string) -> iter::Seq<[integer]> {
    return re.all_string_submatch_index_inner(s, -1)
}

// Regexp.find_all returns all the matches for re in b.
// If n >= 0, FindAll returns no more than n matches.
// See `Regexp.all` for the equivalent iterator form.
export function (mutable re: &Regexp).find_all(b: [byte], n: integer) -> [[byte]] {
    return slices::collect(re.all_inner(b, n))
}

// Regexp.find_all_string returns all the matches for re in s.
// If n >= 0, FindAllString returns no more than n matches.
// See `Regexp.all_string` for the equivalent iterator form.
export function (mutable re: &Regexp).find_all_string(s: string, n: integer) -> [string] {
    return slices::collect(re.all_string_inner(s, n))
}

// Regexp.find_all_index returns the locations of all matches for re in b.
// If n >= 0, FindAllIndex returns no more than n matches.
// See `Regexp.all_index` for the equivalent iterator form.
export function (mutable re: &Regexp).find_all_index(b: [byte], n: integer) -> [[integer]] {
    return slices::collect(re.all_index_inner(b, n))
}

// Regexp.find_all_string_index returns the locations of all matches for re in s.
// If n >= 0, FindAllStringIndex returns no more than n matches.
// See `Regexp.all_string_index` for the equivalent iterator form.
export function (mutable re: &Regexp).find_all_string_index(s: string, n: integer) -> [[integer]] {
    return slices::collect(re.all_string_index_inner(s, n))
}

// Regexp.find_all_submatch returns the locations of all matches for re in b,
// including submatch locations.
// In each returned match m, the overall match is m[0],
// the first submatch is m[1], and so on.
// If n >= 0, FindAllSubmatch returns no more than n matches.
// See `Regexp.all_submatch` for the equivalent iterator form.
export function (mutable re: &Regexp).find_all_submatch(b: [byte], n: integer) -> [[[byte]]] {
    return slices::collect(re.all_submatch_inner(b, n))
}

// Regexp.find_all_string_submatch returns the locations of all matches for re in s,
// including submatch locations.
// In each returned match m, m[0] is the overall match,
// m[1] is the first submatch, and so on.
// If n >= 0, FindAllStringSubmatch returns no more than n matches.
// See `Regexp.all_string_submatch` for the equivalent iterator form.
export function (mutable re: &Regexp).find_all_string_submatch(s: string, n: integer) -> [[string]] {
    return slices::collect(re.all_string_submatch_inner(s, n))
}

// Regexp.find_all_submatch_index returns the locations of all matches for re in b,
// including submatch locations.
// In each returned match m, the overall match is b[m[0]:m[1]],
// the first submatch is b[m[2]:m[3]], and so on.
// If n >= 0, FindAllSubmatchIndex returns no more than n matches.
// See `Regexp.all_submatch_index` for the equivalent iterator form.
export function (mutable re: &Regexp).find_all_submatch_index(b: [byte], n: integer) -> [[integer]] {
    return slices::collect(re.all_submatch_index_inner(b, n))
}

// Regexp.find_all_string_submatch_index returns the locations of all matches for re in s,
// including submatch locations.
// In each returned match m, the overall match is s[m[0]:m[1]],
// the first submatch is s[m[2]:m[3]], and so on.
// If n >= 0, FindAllStringSubmatchIndex returns no more than n matches.
// See `Regexp.all_string_submatch_index` for the equivalent iterator form.
export function (mutable re: &Regexp).find_all_string_submatch_index(s: string, n: integer) -> [[integer]] {
    return slices::collect(re.all_string_submatch_index_inner(s, n))
}

// Regexp.expand appends template to dst and returns the result; during the
// append, Expand replaces variables in the template with corresponding
// matches drawn from src. The match slice should have been returned by
// `Regexp.find_submatch_index`.
// In the template, a variable is denoted by a substring of the form
// $name or ${name}, where name is a non-empty sequence of letters,
// digits, and underscores. A purely numeric name like $1 refers to
// the submatch with the corresponding index; other names refer to
// capturing parentheses named with the (?P<name>...) syntax. A
// reference to an out of range or unmatched index or a name that is not
// present in the regular expression is replaced with an empty slice.
// In the $name form, name is taken to be as long as possible: $1x is
// equivalent to ${1x}, not ${1}x, and, $10 is equivalent to ${10}, not ${1}0.
// To insert a literal $ in the output, use $$ in the template.
export function (mutable re: &Regexp).expand(dst: [byte], template: [byte], src: [byte], match: [integer]) -> [byte] {
    return re.expand_inner(dst, template as string, src, "", match)
}

// Regexp.expand_string is like `Regexp.expand` but the template and source are strings.
// It appends to and returns a byte slice in order to give the calling
// code control over allocation.
export function (mutable re: &Regexp).expand_string(dst: [byte], template: string, src: string, match: [integer]) -> [byte] {
    return re.expand_inner(dst, template, nil, src, match)
}

function (re: &Regexp).expand_inner(mutable dst: [byte], mutable template: string, bsrc: [byte], src: string, match: [integer]) -> [byte] {
    while template.length() > 0 {
        let (before, after, mutable ok) = strings::cut(template, "$")
        if not ok {
            break
        }
        dst = dst.extend(before)
        template = after
        if template != "" and template[0] == '$' {
            dst = dst.appending('$')
            template = template[1..]
            continue
        }
        let mutable name: string = ""
        let mutable num: integer = 0
        let mutable rest: string = ""
        (name, num, rest, ok) = extract(template)
        if not ok {
            dst = dst.appending('$')
            continue
        }
        template = rest
        if num >= 0 {
            if 2 * num + 1 < match.length() and match[2 * num] >= 0 {
                if bsrc != nil {
                    dst = dst.extend(bsrc[match[2 * num]..<match[2 * num + 1]])
                } else {
                    dst = dst.extend(src[match[2 * num]..<match[2 * num + 1]])
                }
            }
        } else {
            for (i, namei) in re.subexp_names_field {
                if name == namei and 2 * i + 1 < match.length() and match[2 * i] >= 0 {
                    if bsrc != nil {
                        dst = dst.extend(bsrc[match[2 * i]..<match[2 * i + 1]])
                    } else {
                        dst = dst.extend(src[match[2 * i]..<match[2 * i + 1]])
                    }
                    break
                }
            }
        }
    }
    dst = dst.extend(template)
    return dst
}

// extract returns the name from a leading "name" or "{name}" in str.
// (The $ has already been removed by the caller.)
// If it is a number, extract returns num set to that number; otherwise num = -1.
function extract(mutable str: string) -> (string, integer, string, boolean) {
    let mutable name: string = ""
    let mutable num: integer = 0
    let mutable rest: string = ""
    let mutable ok: boolean = false
    if str == "" {
        return (name, num, rest, ok)
    }
    let mutable brace = false
    if str[0] == '{' {
        brace = true
        str = str[1..]
    }
    let mutable i = 0
    while i < str.length() {
        let (rune_val, size) = utf8::decode_rune_in_string(str[i..])
        if not unicode::is_letter(rune_val) and not unicode::is_digit(rune_val) and rune_val != '_' {
            break
        }
        i += size
    }
    if i == 0 {
        return (name, num, rest, ok)
    }
    name = str[..<i]
    if brace {
        if i >= str.length() or str[i] != '}' {
            return (name, num, rest, ok)
        }
        i += 1
    }
    num = 0
    {
        let mutable i = 0
        while i < name.length() {
            if name[i] < '0' or '9' < name[i] or num >= 1e8 {
                num = -1
                break
            }
            num = num * 10 + (name[i] as integer) - '0'
            i += 1
        }
    }
    if name[0] == '0' and name.length() > 1 {
        num = -1
    }
    rest = str[i..]
    ok = true
    return (name, num, rest, ok)
}

// Regexp.split slices s into substrings separated by the expression and returns a slice of
// the substrings between those expression matches.
// The slice returned by this method consists of all the substrings of s
// not contained in the slice returned by `Regexp.find_all_string`. When called on an expression
// that contains no metacharacters, it is equivalent to `strings::split_n`.
// Example:
// s := regexp.MustCompile("a*").Split("abaabaccadaaae", 5)
// // s: ["", "b", "b", "c", "cadaaae"]
// The count determines the number of substrings to return:
// - n > 0: at most n substrings; the last substring will be the unsplit remainder;
// - n == 0: the result is nil (zero substrings);
// - n < 0: all substrings.
export function (mutable re: &Regexp).split(s: string, n: integer) -> [string] {
    if n == 0 {
        return nil
    }
    if re.expr.length() > 0 and s.length() == 0 {
        return [""]
    }
    let matches = re.find_all_string_index(s, n)
    let mutable strings = ([string])::with_capacity(matches.length())
    let mutable beg = 0
    let mutable end = 0
    for match in matches {
        if n > 0 and strings.length() >= n - 1 {
            break
        }
        end = match[0]
        if match[1] != 0 {
            strings = strings.appending(s[beg..<end])
        }
        beg = match[1]
    }
    if end != s.length() {
        strings = strings.appending(s[beg..])
    }
    return strings
}

// Regexp.append_text implements [encoding.TextAppender]. The output
// matches that of calling the `Regexp.string` method.
// Note that the output is lossy in some cases: This method does not indicate
// POSIX regular expressions (i.e. those compiled by calling `compile_posix`), or
// those for which the `Regexp.longest` method has been called.
export function (mutable re: &Regexp).append_text(b: [byte]) -> ([byte], Error) {
    return (b.extend(re.string()), nil)
}

// Regexp.marshal_text implements [encoding.TextMarshaler]. The output
// matches that of calling the `Regexp.append_text` method.
// See `Regexp.append_text` for more information.
export function (mutable re: &Regexp).marshal_text() -> ([byte], Error) {
    return re.append_text(nil)
}

// Regexp.unmarshal_text implements [encoding.TextUnmarshaler] by calling
// `compile` on the encoded value.
export function (mutable re: &Regexp).unmarshal_text(text: [byte]) -> Error {
    let (new_re, err) = compile(text as string)
    if err != nil {
        return err
    }
    *re = *new_re
    return nil
}
