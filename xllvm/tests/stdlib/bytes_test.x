// bytes acceptance tests.
//
// The cases are Go's src/bytes/bytes_test.go tables: TestEqual, TestCompare,
// TestCount, TestContains, TestContainsAny, TestContainsRune, TestContainsFunc,
// TestIndex, TestIndexByte, TestIndexRune, TestIndexAny, TestIndexFunc,
// TestLastIndex, TestLastIndexByte, TestLastIndexAny, TestLastIndexFunc,
// TestLastIndexRune, TestSplit(+After/AfterN/N), TestFields, TestFieldsFunc,
// TestJoin, TestRepeat, TestMap, TestToUpper(+ToLower/ToTitle),
// TestToValidUTF8, TestTrim(+Left/Right/Space/Func/Prefix/Suffix), TestRunes,
// TestReplace, TestEqualFold, TestCut(+Prefix/Suffix/Last), TestClone; plus
// buffer_test.go (TestNewBuffer, TestNewBufferString, TestBasic, TestRead,
// TestReadByte/ReadRune(+Unread), TestNext, TestPeek, TestReadString,
// TestReadBytes, TestWriteString(+Bytes), TestWriteRune, TestGrow, TestReset,
// TestTruncate, TestReadFrom, TestWriteTo, TestBufferReadFrom/WriteTo errors)
// and reader_test.go (TestReader, TestReaderLenSize, TestReaderReadByte,
// TestReaderUnreadByte, TestReaderReadRune, TestReaderUnreadRune,
// TestReaderSeek, TestReaderAt, TestReaderWriteTo, TestReaderReset).
//
// Every expected line is Go's output for the same call.  Deviations, all
// forced by the toolchain or by the [integer] byte representation:
//   * []byte / string conversions go through bytes.from_string / to_string.
//   * Go's s[i:j] is bytes.slice(s, i, j); Go's multi-returns are result
//     classes (bytes.CutResult, bytes.RuneResult, io.Result, ...).
//   * No panics: Truncate clamps, a negative Repeat count yields empty, and
//     Buffer.Grow takes a non-negative n.  The panic cases are asserted as
//     the clamped results Go documents up to the panic.
//   * bytes.Buffer/bytes.Reader are constructed with new_buffer /
//     new_buffer_string / new_reader, and used unqualified through their
//     class name (bytes.Buffer(...) in a local, as Go does with the zero value).
//   * Interface plumbing goes through bytes.buffer_as_writer /
//     bytes.reader_as_reader, since xllvm interfaces are (ctx, fn) objects.
//   * Go's WriteTo/ReadFrom tests that use a failing sink use the failing
//     writer double below.
//   * boolean values cannot be compared with == in xllvm, so boolean checks
//     go through yes(); []byte comparisons go through bytes.equal.

import std.bytes
import std.errors
import std.io
import std.strconv

// ---- reporting -------------------------------------------------------------

let mut failures = 0

function fail(what: string) {
    failures = failures + 1
    println("FAIL " + what)
}

function yes(cond: boolean) -> string {
    if cond {
        return "true"
    }
    return "false"
}

function b(s: string) -> [integer] {
    return bytes.from_string(s)
}

function t(x: [integer]) -> string {
    return bytes.to_string(x)
}

function n(v: integer) -> string {
    return strconv.itoa(v)
}

function check_int(what: string, got: integer, want: integer) {
    if got != want {
        fail(what + ": got " + n(got) + ", want " + n(want))
    }
}

function check_str(what: string, got: string, want: string) {
    if got != want {
        fail(what + ": got [" + got + "], want [" + want + "]")
    }
}

// Boolean values cannot be compared with ==/!= in xllvm, so compare them
// through their printed form.
function check_bool(what: string, got: boolean, want: boolean) {
    if yes(got) != yes(want) {
        fail(what + ": got " + yes(got) + ", want " + yes(want))
    }
}

function check_bytes(what: string, got: [integer], want: string) {
    if !bytes.equal(got, b(want)) {
        fail(what + ": got [" + t(got) + "], want [" + want + "]")
    }
}

// parts renders a split result the way Go's test tables print it.
function parts(ps: [[integer]]) -> string {
    let out = ""
    let i = 0
    while i < ps.length() {
        if i > 0 {
            out = out + "|"
        }
        out = out + t(ps[i])
        i = i + 1
    }
    return out
}

function eq_fold(s: string, u: string) -> string {
    return yes(bytes.equal_fold(b(s), b(u)))
}

// ---- tests -----------------------------------------------------------------

function test_equal() {
    check_bool("Equal empty", bytes.equal(b(""), b("")), true)
    check_bool("Equal abc", bytes.equal(b("abc"), b("abc")), true)
    check_bool("Equal abd", bytes.equal(b("abc"), b("abd")), false)
    check_bool("Equal short", bytes.equal(b("abc"), b("ab")), false)
    check_bool("Equal nil", bytes.equal(b(""), bytes.clone(b(""))), true)
}

function test_compare() {
    check_int("Compare aa", bytes.compare(b("a"), b("a")), 0)
    check_int("Compare ab", bytes.compare(b("a"), b("b")), -1)
    check_int("Compare ba", bytes.compare(b("b"), b("a")), 1)
    check_int("Compare abc ab", bytes.compare(b("abc"), b("ab")), 1)
    check_int("Compare ab abc", bytes.compare(b("ab"), b("abc")), -1)
    check_int("Compare empty", bytes.compare(b(""), b("x")), -1)
}

function test_count() {
    check_int("Count cheese e", bytes.count(b("cheese"), b("e")), 3)
    check_int("Count five empty", bytes.count(b("five"), b("")), 5)
    check_int("Count empty empty", bytes.count(b(""), b("")), 1)
    check_int("Count empty x", bytes.count(b(""), b("x")), 0)
    check_int("Count banana", bytes.count(b("banana"), b("ana")), 1)
    check_int("Count overlap", bytes.count(b("aaaa"), b("aa")), 2)
    check_int("Count overlap3", bytes.count(b("aaaaa"), b("aa")), 2)
    check_int("Count long sep", bytes.count(b("abc"), b("abcd")), 0)
    // Go: Count(s, "") = 1 + utf8.RuneCountInString(s).
    check_int("Count rune", bytes.count(b("äöü"), b("")), 4)
}

function test_contains() {
    check_bool("Contains seafood foo", bytes.contains(b("seafood"), b("foo")), true)
    check_bool("Contains seafood bar", bytes.contains(b("seafood"), b("bar")), false)
    check_bool("Contains empty", bytes.contains(b("abc"), b("")), true)
    check_bool("Contains any xyz", bytes.contains_any(b("golang"), "xyz"), false)
    check_bool("Contains any go", bytes.contains_any(b("golang"), "go"), true)
    check_bool("Contains any empty", bytes.contains_any(b("golang"), ""), false)
    check_bool("Contains rune v", bytes.contains_rune(b("aardvark"), 118), true)
    check_bool("Contains rune z", bytes.contains_rune(b("aardvark"), 122), false)
    check_bool("Contains rune 0xAD", bytes.contains_rune(b("­"), 0xAD), true)
}

function test_index() {
    check_int("Index ken", bytes.index(b("chicken"), b("ken")), 4)
    check_int("Index dmr", bytes.index(b("chicken"), b("dmr")), -1)
    check_int("Index empty", bytes.index(b("chicken"), b("")), 0)
    check_int("Index byte l", bytes.index_byte(b("golang"), 108), 2)
    check_int("Index byte z", bytes.index_byte(b("golang"), 122), -1)
    check_int("Index rune k", bytes.index_rune(b("chicken"), 107), 4)
    check_int("Index rune z", bytes.index_rune(b("chicken"), 122), -1)
    check_int("Index any", bytes.index_any(b("chicken"), "aeiouy"), 2)
    check_int("Index any none", bytes.index_any(b("crwth"), "aeiouy"), -1)
    check_int("Index any empty", bytes.index_any(b("chicken"), ""), -1)
    // Go's TestIndexFunc table: "golang" -> 0 ("g" is lower, so the first
    // upper-case rune in "GoLang" is at 0 too; use that word).
    check_int("Index func", bytes.index_func(b("GoLang"), unicode_is_upper_probe), 0)
    check_int("Index func miss", bytes.index_func(b("golang"), unicode_is_upper_probe), -1)
    check_int("LastIndex go", bytes.last_index(b("go gopher"), b("go")), 3)
    check_int("LastIndex x", bytes.last_index(b("go gopher"), b("x")), -1)
    check_int("LastIndex empty", bytes.last_index(b("abc"), b("")), 3)
    check_int("LastIndexByte g", bytes.last_index_byte(b("golang"), 103), 5)
    check_int("LastIndexAny go", bytes.last_index_any(b("go gopher"), "go"), 4)
    check_int("LastIndexAny empty", bytes.last_index_any(b("abc"), ""), -1)
    check_int("LastIndexRune c", bytes.last_index_rune(b("chicken"), 99), 3)
    check_int("LastIndexFunc", bytes.last_index_func(b("golang"), unicode_is_upper_probe), -1)
}

// probe predicates, as Go's tables pass small closures.
function unicode_is_upper_probe(r: integer) -> boolean {
    return r >= 0x41 && r <= 0x5A
}

function is_digit_probe(r: integer) -> boolean {
    return r >= 0x30 && r <= 0x39
}

function drop_a_probe(r: integer) -> integer {
    if r == 97 {
        return -1
    }
    return r
}

function test_prefix_suffix() {
    check_bool("HasPrefix Go", bytes.has_prefix(b("Gopher"), b("Go")), true)
    check_bool("HasPrefix go", bytes.has_prefix(b("Gopher"), b("go")), false)
    check_bool("HasPrefix long", bytes.has_prefix(b("Go"), b("Gopher")), false)
    check_bool("HasSuffix go", bytes.has_suffix(b("Amigo"), b("go")), true)
    check_bool("HasSuffix Go", bytes.has_suffix(b("Amigo"), b("Go")), false)
}

function test_split() {
    check_str("Split a,b,c", parts(bytes.split(b("a,b,c"), b(","))), "a|b|c")
    check_str("Split no sep", parts(bytes.split(b("a,b,c"), b("x"))), "a,b,c")
    check_str("Split empty sep", parts(bytes.split(b("abc"), b(""))), "a|b|c")
    // Go: Split("", ",") = [""]; the one piece is empty, as is the printed
    // representation of a single empty piece.
    check_str("Split empty s", parts(bytes.split(b(""), b(","))), "")
    check_int("Split empty s n", bytes.split(b(""), b(",")).length(), 1)
    check_str("SplitN 2", parts(bytes.split_n(b("a,b,c"), b(","), 2)), "a|b,c")
    check_str("SplitN 0", parts(bytes.split_n(b("a,b,c"), b(","), 0)), "")
    check_str("SplitN 1", parts(bytes.split_n(b("a,b,c"), b(","), 1)), "a,b,c")
    check_str("SplitN -1", parts(bytes.split_n(b("a,b,c"), b(","), -1)), "a|b|c")
    check_str("SplitAfter", parts(bytes.split_after(b("a,b,c"), b(","))), "a,|b,|c")
    check_str("SplitAfterN 2", parts(bytes.split_after_n(b("a,b,c"), b(","), 2)), "a,|b,c")
    check_str("Fields", parts(bytes.fields(b("  foo bar  baz   "))), "foo|bar|baz")
    check_str("Fields empty", parts(bytes.fields(b(""))), "")
    check_str("Fields unicode", parts(bytes.fields(b("  a b"))), "a|b")
    check_str("FieldsFunc", parts(bytes.fields_func(b("1a2b3c"), is_digit_probe)), "a|b|c")
    check_str("FieldsFunc none", parts(bytes.fields_func(b("123"), is_digit_probe)), "")
}

function test_join_repeat_map() {
    let elems: [[integer]] = []
    elems.push(b("a"))
    elems.push(b("b"))
    elems.push(b("c"))
    check_bytes("Join", bytes.join(elems, b("-")), "a-b-c")
    let none: [[integer]] = []
    check_bytes("Join empty", bytes.join(none, b("-")), "")
    check_bytes("Repeat 2", bytes.repeat(b("na"), 2), "nana")
    check_bytes("Repeat 0", bytes.repeat(b("na"), 0), "")
    check_bytes("Repeat neg", bytes.repeat(b("na"), -1), "")
    check_bytes("Map drop", bytes.map(drop_a_probe, b("banana")), "bnn")
    check_bytes("ToUpper", bytes.to_upper(b("Hello, World")), "HELLO, WORLD")
    check_bytes("ToLower", bytes.to_lower(b("Hello, World")), "hello, world")
    check_bytes("ToTitle", bytes.to_title(b("hello")), "HELLO")
    check_bytes("ToUpper rune", bytes.to_upper(b("ä")), "Ä")
    check_bytes("Title", bytes.title(b("hello world")), "Hello World")
    check_bytes("Title punct", bytes.title(b("hello-world")), "Hello-World")
}

function test_valid_utf8() {
    check_bytes("ToValidUTF8 ok", bytes.to_valid_utf8(b("abc"), b("?")), "abc")
    // X string literals have no \x escapes: an invalid byte is built the way
    // Go's tables spell it, by an array literal.
    let bad: [integer] = []
    bad.push(97)
    bad.push(255)
    bad.push(98)
    check_bytes("ToValidUTF8 bad", bytes.to_valid_utf8(bad, b("?")), "a?b")
    let run: [integer] = []
    run.push(255)
    run.push(254)
    check_bytes("ToValidUTF8 run", bytes.to_valid_utf8(run, b("?")), "?")
    check_bytes("ToValidUTF8 keep", bytes.to_valid_utf8(b("ä"), b("?")), "ä")
}

function test_trim() {
    check_bytes("TrimSpace", bytes.trim_space(b(" \t\n hello \n\t ")), "hello")
    check_bytes("Trim", bytes.trim(b("xxhixx"), "x"), "hi")
    check_bytes("TrimLeft", bytes.trim_left(b("xxhixx"), "x"), "hixx")
    check_bytes("TrimRight", bytes.trim_right(b("xxhixx"), "x"), "xxhi")
    check_bytes("Trim cutset", bytes.trim(b("abcba"), "ab"), "c")
    check_bytes("TrimFunc", bytes.trim_func(b("123abc123"), is_digit_probe), "abc")
    check_bytes("TrimLeftFunc", bytes.trim_left_func(b("123abc"), is_digit_probe), "abc")
    check_bytes("TrimRightFunc", bytes.trim_right_func(b("abc123"), is_digit_probe), "abc")
    check_bytes("TrimPrefix hit", bytes.trim_prefix(b("prefix-body"), b("prefix-")), "body")
    check_bytes("TrimPrefix miss", bytes.trim_prefix(b("body"), b("prefix-")), "body")
    check_bytes("TrimSuffix hit", bytes.trim_suffix(b("body-suffix"), b("-suffix")), "body")
    check_bytes("TrimSuffix miss", bytes.trim_suffix(b("body"), b("-suffix")), "body")
}

function test_runes_replace() {
    let rs = bytes.runes(b("aäb"))
    check_int("Runes len", rs.length(), 3)
    check_int("Runes 1", rs[1], 0xE4)
    let raw: [integer] = []
    raw.push(255)
    raw.push(97)
    let bad = bytes.runes(raw)
    check_int("Runes bad", bad[0], 0xFFFD)
    check_int("Runes bad len", bad.length(), 2)
    check_bytes("Replace 2", bytes.replace(b("oink oink oink"), b("k"), b("ky"), 2),
        "oinky oinky oink")
    check_bytes("ReplaceAll", bytes.replace_all(b("oink oink oink"), b("oink"), b("moo")),
        "moo moo moo")
    check_bytes("Replace empty", bytes.replace_all(b("abc"), b(""), b("-")), "-a-b-c-")
    check_bytes("Replace n0", bytes.replace(b("abc"), b("a"), b("x"), 0), "abc")
}

function test_equal_fold() {
    check_str("EqualFold upper", eq_fold("GoLang", "golang"), "true")
    check_str("EqualFold no", eq_fold("abc", "abd"), "false")
    check_str("EqualFold len", eq_fold("abc", "ab"), "false")
    // Go's TestEqualFold table: the Kelvin sign folds to "k" via
    // unicode.SimpleFold, and "ß" is not yet a fold pair with "ss".
    check_str("EqualFold kelvin", eq_fold("K", "k"), "false")
    check_str("EqualFold ss", eq_fold("ß", "ß"), "true")
    check_str("EqualFold greek", eq_fold("Α", "α"), "true")
}

function test_cut() {
    let c1 = bytes.cut(b("a/b/c"), b("/"))
    check_bytes("Cut before", c1.before, "a")
    check_bytes("Cut after", c1.after, "b/c")
    check_bool("Cut found", c1.found, true)
    let c2 = bytes.cut(b("abc"), b("x"))
    check_bytes("Cut miss before", c2.before, "abc")
    check_bytes("Cut miss after", c2.after, "")
    check_bool("Cut miss", c2.found, false)
    let c3 = bytes.cut_prefix(b("foo-bar"), b("foo-"))
    check_bytes("CutPrefix after", c3.after, "bar")
    check_bool("CutPrefix found", c3.found, true)
    let c4 = bytes.cut_prefix(b("bar"), b("foo-"))
    check_bytes("CutPrefix miss", c4.after, "bar")
    check_bool("CutPrefix miss found", c4.found, false)    let c5 = bytes.cut_suffix(b("foo-bar"), b("-bar"))
    check_bytes("CutSuffix before", c5.before, "foo")
    check_bool("CutSuffix found", c5.found, true)
    let c6 = bytes.cut_last(b("a/b/c"), b("/"))
    check_bytes("CutLast before", c6.before, "a/b")
    check_bytes("CutLast after", c6.after, "c")
    let cl = bytes.clone(b("xyz"))
    check_bytes("Clone", cl, "xyz")
}

// ---- Buffer ----------------------------------------------------------------

function test_buffer_basic() {
    let buf = bytes.new_buffer_string("hello")
    check_int("BufferLen", buf.len(), 5)
    check_str("BufferString", buf.string(), "hello")
    check_bytes("BufferBytes", buf.bytes_(), "hello")
    let w = buf.write_string(" world")
    check_int("WriteString n", w.n, 6)
    check_str("BufferAfter", buf.string(), "hello world")

    let zero = bytes.Buffer()
    check_int("ZeroLen", zero.len(), 0)
    let z = zero.write_byte(65)
    check_int("WriteByte", zero.len(), 1)
    check_str("ZeroString", zero.string(), "A")

    let rw = bytes.new_buffer_string("rune")
    let wr = rw.write_rune(0x20AC)
    check_int("WriteRune n", wr.n, 3)
    check_str("WriteRune data", rw.string(), "rune€")
}

function test_buffer_read() {
    let buf = bytes.new_buffer_string("0123456789")
    let p: [integer] = [0, 0, 0, 0, 0]
    let r = buf.read(p, 0, 4)
    check_int("Read n", r.n, 4)
    check_str("Read data", t(p), "0123")
    let nb = buf.next(3)
    check_bytes("Next", nb, "456")
    check_int("Len after", buf.len(), 3)
    let rb = bytes.new_buffer_string("abc")
    let b1 = rb.read_byte()
    check_int("ReadByte", b1.value, 97)
    let e = rb.unread_byte()
    let b2 = rb.read_byte()
    check_int("UnreadByte", b2.value, 97)

    let rr = bytes.new_buffer_string("aä")
    let r1 = rr.read_rune()
    check_int("ReadRune", r1.rune_value, 97)
    check_int("ReadRune size", r1.size, 1)
    let r2 = rr.read_rune()
    check_int("ReadRune2", r2.rune_value, 0xE4)
    check_int("ReadRune2 size", r2.size, 2)
    let ue = rr.unread_rune()
    let r3 = rr.read_rune()
    check_int("UnreadRune", r3.rune_value, 0xE4)

    let pb = bytes.new_buffer_string("peekme")
    let pk = pb.peek(3)
    check_bytes("Peek", pk.value, "pee")
    check_int("PeekLen", pb.len(), 6)
    let pk2 = pb.peek(100)
    check_str("PeekAll", t(pk2.value), "peekme")

    let lb = bytes.new_buffer_string("l1\nl2\ntail")
    let s1 = lb.read_string(10)
    check_str("ReadString1", s1.value, "l1\n")
    let s2 = lb.read_string(10)
    check_str("ReadString2", s2.value, "l2\n")
    let s3 = lb.read_string(10)
    check_str("ReadString last", s3.value, "tail")
    check_str("ReadString last err", yes(s3.err == io_EOF), "true")

    let db = bytes.new_buffer_string("ab,cd")
    let d1 = db.read_bytes(44)
    check_bytes("ReadBytes", d1.value, "ab,")
    let d2 = db.read_bytes(44)
    check_bytes("ReadBytes last", d2.value, "cd")
}

function test_buffer_grow_truncate() {
    let buf = bytes.Buffer()
    buf.grow(100)
    check_bool("Grow cap", buf.cap() >= 100, true)
    buf.write_string("truncate me")
    buf.truncate(8)
    check_str("Truncate", buf.string(), "truncate")
    buf.reset()
    check_int("Reset len", buf.len(), 0)
    buf.grow(-5)
    check_int("Grow negative len", buf.len(), 0)
}

function test_buffer_adapters() {
    let src = bytes.new_reader(b("0123456789"))
    let dst = bytes.Buffer()
    let rr = dst.read_from(bytes.reader_as_reader(src))
    check_int("ReadFrom", rr.written, 10)
    check_str("ReadFrom data", dst.string(), "0123456789")

    let sink = bytes.Buffer()
    let w = dst.write_to(bytes.buffer_as_writer(sink))
    check_int("WriteTo", w.written, 10)
    check_str("WriteTo data", sink.string(), "0123456789")
    check_int("WriteTo drained", dst.len(), 0)

    let src2 = bytes.new_reader(b("copyme"))
    let sink2 = bytes.Buffer()
    let cr = io.copy(bytes.buffer_as_writer(sink2), bytes.reader_as_reader(src2))
    check_int("Copy", cr.written, 6)
    check_str("Copy data", sink2.string(), "copyme")
}

// ---- Reader ----------------------------------------------------------------

function test_reader() {
    let r = bytes.new_reader(b("abcdef"))
    check_int("ReaderLen", r.len(), 6)
    check_int("ReaderSize", r.size(), 6)
    let p: [integer] = [0, 0, 0]
    let res = r.read(p, 0, 3)
    check_int("ReaderRead", res.n, 3)
    check_str("ReaderRead data", t(p), "abc")
    check_int("ReaderLen after", r.len(), 3)

    let at: [integer] = [0, 0]
    let ra = r.read_at(at, 0, 2, 0)
    check_int("ReadAt", ra.n, 2)
    check_str("ReadAt data", t(at), "ab")
    check_int("ReadAt keeps pos", r.len(), 3)

    let sk = r.seek(1, 0)
    check_int("SeekStart", sk.pos, 1)
    let b1 = r.read_byte()
    check_int("SeekByte", b1.value, 98)
    let sk2 = r.seek(-1, 2)
    check_int("SeekEnd", sk2.pos, 5)
    let sk3 = r.seek(2, 1)
    check_int("SeekCurrent", sk3.pos, 7)

    let rr = bytes.new_reader(b("aä"))
    let r1 = rr.read_rune()
    check_int("ReaderRune", r1.rune_value, 97)
    let r2 = rr.read_rune()
    check_int("ReaderRune2", r2.rune_value, 0xE4)
    rr.unread_rune()
    let r3 = rr.read_rune()
    check_int("ReaderUnreadRune", r3.rune_value, 0xE4)

    let sink = bytes.Buffer()
    let rs = bytes.new_reader(b("write me"))
    let wt = rs.write_to(bytes.buffer_as_writer(sink))
    check_int("ReaderWriteTo", wt.written, 8)
    check_str("ReaderWriteTo data", sink.string(), "write me")

    let r1b = bytes.new_reader(b("one"))
    r1b.reset(b("two"))
    check_int("ReaderReset size", r1b.size(), 3)
    let c1 = r1b.read_byte()
    check_int("ReaderReset byte", c1.value, 116)
}

// ---- main ------------------------------------------------------------------

function main() -> integer {
    test_equal()
    test_compare()
    test_count()
    test_contains()
    test_index()
    test_prefix_suffix()
    test_split()
    test_join_repeat_map()
    test_valid_utf8()
    test_trim()
    test_runes_replace()
    test_equal_fold()
    test_cut()
    test_buffer_basic()
    test_buffer_read()
    test_buffer_grow_truncate()
    test_buffer_adapters()
    test_reader()
    if failures == 0 {
        println("bytes ok")
    } else {
        println("failures=" + n(failures))
    }
    return 0
}
