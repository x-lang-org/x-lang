// bufio acceptance tests.
//
// The cases are Go's src/bufio/bufio_test.go and src/bufio/scan_test.go
// tables: TestReaderSimple, TestReader, TestZeroReader, TestReadRune,
// TestUnreadRune, TestNoUnreadRune/Byte after Peek/Discard/WriteTo,
// TestUnreadByte(+Multiple/Others/Error/AfterEmptyRead/AtEOF),
// TestReadWriteRune, TestWriteInvalidRune, TestWriter,
// errorWriterTests/TestWriteErrors, TestNewReaderSizeIdempotent,
// TestNewWriterSizeIdempotent, TestWriteString(+StringWriter),
// TestBufferFull, TestPeek, TestPeekThenUnreadRune, TestReadLine
// (+Newlines), TestLineTooLong, TestReadAfterLines, TestReadEmptyBuffer,
// TestLinesAfterRead, TestReadLineUnreadByte, TestReadLineNonNilLineOrError,
// TestReaderWriteTo(+Errors), TestWriterReadFrom(+Errors/Counts/WhileFull/
// UntilEOF/ErrNoProgress/WithBufferedData/MustSet- and -ReturnUnderlyingError),
// TestNegativeRead, TestReaderClearError, TestReadZero, TestReaderReset,
// TestWriterReset, TestReaderDiscard, TestReaderSize, TestWriterSize,
// TestPartialReadEOF; scan_test.go: TestSpace (all code points),
// TestScanByte, TestScanRune, TestScanWords, TestScanLongLines,
// TestScanAfterError, TestScanLineTooLong, TestScanLineNoNewline,
// TestScanLineReturnButNoNewline, TestScanLineEmptyFinalLine(+WithCR),
// TestSplitError, TestErrAtEOF, TestNonEOFWithEmptyRead, TestBadReader,
// TestScanWordsExcessiveWhiteSpace, TestEmptyTokens, TestWithNoEmptyTokens,
// TestDontLoopForever, TestBlankLines, TestEmptyLinesOK, TestHugeBuffer,
// TestNegativeEOFReader, TestLargeReader.
//
// Deviations from the Go tests, all forced by the toolchain or by the
// interface emulation in io.x:
//   * bytes.Buffer / strings.Reader / strings.Builder / os.File are replaced
//     by in-memory doubles (bytes_holder, bin, test_stride_reader, ...).
//   * Interface values are io_Reader / io_Writer objects built as
//     (ctx, fn) pairs; "onlyReader"/"onlyWriter" are the plain classes that
//     do not advertise the optional methods.
//   * Read/Write take (buf, off, n) instead of a subslice.
//   * Panics do not exist in xllvm.  Go's "reader returned negative count",
//     "writer returned negative count", "tried to fill full buffer" and "too
//     many empty tokens" panic sites return package-private sentinel errors
//     instead.  They carry no `export`, so they are not reachable as
//     bufio.ErrNegativeRead and the like; the tests assert their message
//     text through check_err_text.
//   * iotest.TimeoutReader is re-created by hand: it raises ErrTimeout once,
//     after the first data-bearing read (Go's raises it on the second
//     data-less read).
//   * iotest.DataErrReader is re-created by hand: the final error is returned
//     with the final data.
//   * TestSpace sweeps every code point like Go, but against a literal copy of
//     Go's unicode.White_Space range table written into this file, since
//     bufio.is_space delegates to unicode.is_space.
//   * TestWriterAppend (AvailableBuffer), TestReadStringAllocs, the -race /
//     allocation-observation tests, and the benchmarks are deferred; see
//     library/stdlib/DEFERRED.md.
//   * boolean values cannot be compared with == in xllvm, so every boolean
//     check goes through check_bool/check_flag, and []byte comparisons go
//     through bytes_eq.

import std.io
import std.errors
import std.strings
import std.unicode.utf8
import std.bufio

// ---- reporting -------------------------------------------------------------

let mut failures = 0

function fail(what: string) {
    failures = failures + 1
    println("FAIL " + what)
}

function q(s: string) -> string {
    return "\"" + s + "\""
}

function short(s: string) -> string {
    if string_length(s) > 40 {
        return s.substring(0, 40) + "..."
    }
    return s
}

function err_text(e: errors_Error) -> string {
    if e == null {
        return "nil"
    }
    return e.error()
}

function check_int(what: string, got: integer, want: integer) {
    if got != want {
        fail(what + " = " + got + ", want " + want)
    }
}

function check_text(what: string, got: string, want: string) {
    if got != want {
        fail(what + " = " + q(short(got)) + ", want " + q(short(want)))
    }
}

function check_bool(what: string, got: boolean) {
    if !got {
        fail(what)
    }
}

function check_flag(what: string, got: boolean, want: boolean) {
    if want {
        if !got {
            fail(what + " = false, want true")
        }
    } else {
        if got {
            fail(what + " = true, want false")
        }
    }
}

function check_bytes(what: string, got: [integer], want: [integer]) {
    if !bytes_eq(got, want) {
        fail(what + " = " + q(short(bytes_text(got))) + ", want " + q(short(bytes_text(want))))
    }
}

// Identity comparison of two error sentinels (null counts as equal only to null).
function check_err(what: string, got: errors_Error, want: errors_Error) {
    let same = false
    if got == null {
        if want == null {
            same = true
        }
    } else {
        if want != null {
            if got == want {
                same = true
            }
        }
    }
    if !same {
        fail(what + " err = " + err_text(got) + ", want " + err_text(want))
    }
}

function check_err_text(what: string, got: errors_Error, want: string) {
    let t = err_text(got)
    if t != want {
        fail(what + " err = " + t + ", want " + want)
    }
}

// ---- byte helpers ----------------------------------------------------------

function bytes_eq(a: [integer], b: [integer]) -> boolean {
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

function slice_range(a: [integer], start: integer, end: integer) -> [integer] {
    let out: [integer] = []
    let mut i = start
    while i < end {
        out.push(a[i])
        i = i + 1
    }
    return out
}

function bytes_of(s: string) -> [integer] {
    let b: [integer] = []
    let i = 0
    while i < string_length(s) {
        b.push(strings.byte(s, i))
        i = i + 1
    }
    return b
}

function bytes_text(b: [integer]) -> string {
    return strings.from_bytes(b, 0, b.length())
}

function zeros(n: integer) -> [integer] {
    let b: [integer] = []
    let i = 0
    while i < n {
        b.push(0)
        i = i + 1
    }
    return b
}

function char_text(c: integer) -> string {
    let b: [integer] = []
    b.push(c & 0xFF)
    return bytes_text(b)
}

function repeat_bytes(c: integer, n: integer) -> string {
    let b: [integer] = []
    let i = 0
    while i < n {
        b.push(c & 0xFF)
        i = i + 1
    }
    return bytes_text(b)
}

function join_strings(parts: [string]) -> string {
    let mut s = ""
    let mut i = 0
    while i < parts.length() {
        s = s + parts[i]
        i = i + 1
    }
    return s
}

function rune_text(r: integer) -> string {
    let b = zeros(4)
    let n = utf8.encode_rune(b, 0, r)
    return bytes_text(slice_range(b, 0, n))
}

function create_test_input(n: integer) -> [integer] {
    let input = zeros(n)
    let mut i = 0
    while i < n {
        // 101 and 251 are arbitrary primes, so the sequence does not repeat.
        let mut v = i % 251
        if i % 101 == 0 {
            v = v ^ (i / 101)
        }
        input[i] = v & 0xFF
        i = i + 1
    }
    return input
}

// ---- shared sentinels used by the tests -----------------------------------

let io_timeout = errors_Error("timeout")
let err_fake = errors_Error("fake error")
let cp_err = errors_Error("closed pipe")
let err_five = errors_Error("5-then-error")
let err_split = errors_Error("testError")
let err_late = errors_Error("late")

// ---- reader doubles --------------------------------------------------------

class bytes_holder {
    public let mutable data: [integer]
    public let mutable pos: integer
    public new(d: [integer]) {
        this.data = d
        this.pos = 0
    }
    public function read_into(p: [integer], o: integer, n: integer) -> integer {
        let mut k = 0
        while k < n && this.pos < this.data.length() {
            p[o + k] = this.data[this.pos]
            this.pos = this.pos + 1
            k = k + 1
        }
        return k
    }
    public function remaining() -> integer {
        return this.data.length() - this.pos
    }
}

function bh_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let h = ctx as bytes_holder
    let k = h.read_into(p, o, n)
    if k == 0 && h.pos >= h.data.length() {
        return io_Result(0, io.EOF)
    }
    return io_Result(k, null)
}

function byte_reader(d: [integer]) -> io_Reader {
    return io_Reader(bytes_holder(d) as *(), bh_read)
}

function plain_reader(s: string) -> io_Reader {
    return byte_reader(bytes_of(s))
}

// iotest.OneByteReader
class one_byte_reader {
    public let mutable inner: io_Reader
    public new(r: io_Reader) {
        this.inner = r
    }
}

function ob_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let w = ctx as one_byte_reader
    let mut want = n
    if want > 1 {
        want = 1
    }
    return w.inner.read(p, o, want)
}

// iotest.HalfReader
class half_reader {
    public let mutable inner: io_Reader
    public new(r: io_Reader) {
        this.inner = r
    }
}

function hf_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let w = ctx as half_reader
    let mut want = n / 2
    if want == 0 {
        want = 1
    }
    return w.inner.read(p, o, want)
}

// iotest.DataErrReader: the final error is returned with the final data.
class data_err_reader {
    public let mutable inner: io_Reader
    public let mutable pending: [integer]
    public let mutable perr: errors_Error
    public let mutable scratch: [integer]
    public new(r: io_Reader) {
        this.inner = r
        let e: [integer] = []
        this.pending = e
        this.perr = null
        this.scratch = zeros(1024)
    }
}

function de_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let d = ctx as data_err_reader
    if d.pending.length() == 0 && d.perr == null {
        let res = d.inner.read(d.scratch, 0, 1024)
        let mut i = 0
        while i < res.n {
            d.pending.push(d.scratch[i])
            i = i + 1
        }
        d.perr = res.err
    }
    let mut k = n
    if k > d.pending.length() {
        k = d.pending.length()
    }
    let mut j = 0
    while j < k {
        p[o + j] = d.pending[j]
        j = j + 1
    }
    d.pending = slice_range(d.pending, k, d.pending.length())
    if d.pending.length() == 0 && d.perr != null {
        let e = d.perr
        d.perr = null
        return io_Result(k, e)
    }
    return io_Result(k, null)
}

// A reader that inserts one ErrTimeout after the first data-bearing read.
class timeout_reader {
    public let mutable inner: io_Reader
    public let mutable armed: boolean
    public let mutable fired: boolean
    public new(r: io_Reader) {
        this.inner = r
        this.armed = false
        this.fired = false
    }
}

function to_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let t = ctx as timeout_reader
    if t.armed {
        t.armed = false
        t.fired = true
        return io_Result(0, io_timeout)
    }
    let res = t.inner.read(p, o, n)
    if !t.fired && res.n > 0 {
        t.armed = true
    }
    return res
}

// A StringReader double: delivers one string segment per Read.
class seg_reader_impl {
    public let mutable segs: [string]
    public let mutable step: integer
    public new(s: [string]) {
        this.segs = s
        this.step = 0
    }
}

function seg_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let s = ctx as seg_reader_impl
    if s.step < s.segs.length() {
        let seg = s.segs[s.step]
        s.step = s.step + 1
        let ln = string_length(seg)
        let mut k = n
        if k > ln {
            k = ln
        }
        let mut i = 0
        while i < k {
            p[o + i] = strings.byte(seg, i)
            i = i + 1
        }
        return io_Result(k, null)
    }
    return io_Result(0, io.EOF)
}

function seg_reader(segs: [string]) -> io_Reader {
    return io_Reader(seg_reader_impl(segs) as *(), seg_read)
}

// rot13Reader
class rot13_reader {
    public let mutable inner: io_Reader
    public new(r: io_Reader) {
        this.inner = r
    }
}

function r13_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let rr = ctx as rot13_reader
    let res = rr.inner.read(p, o, n)
    let mut i = 0
    while i < res.n {
        let c = p[o + i] | 0x20
        if c >= 97 && c <= 109 {
            p[o + i] = (p[o + i] + 13) & 0xFF
        } else {
            if c >= 110 && c <= 122 {
                p[o + i] = (p[o + i] - 13) & 0xFF
            }
        }
        i = i + 1
    }
    return res
}

// A reader whose Read returns (n, io.EOF) on the call that ends the data.
class data_and_eof_reader {
    public let mutable data: [integer]
    public let mutable pos: integer
    public new(d: [integer]) {
        this.data = d
        this.pos = 0
    }
}

function dae_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let d = ctx as data_and_eof_reader
    let rem = d.data.length() - d.pos
    let mut k = n
    if k > rem {
        k = rem
    }
    let mut i = 0
    while i < k {
        p[o + i] = d.data[d.pos + i]
        i = i + 1
    }
    d.pos = d.pos + k
    return io_Result(k, io.EOF)
}

// Go's bufio_test.go testReader: returns reads of a fixed stride.
class test_stride_reader {
    public let mutable data: [integer]
    public let mutable pos: integer
    public let mutable stride: integer
    public new(d: [integer], stride: integer) {
        this.data = d
        this.pos = 0
        this.stride = stride
    }
}

function tsr_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let t = ctx as test_stride_reader
    let rem = t.data.length() - t.pos
    let mut k = t.stride
    if k > rem {
        k = rem
    }
    if k > n {
        k = n
    }
    let mut i = 0
    while i < k {
        p[o + i] = t.data[t.pos + i]
        i = i + 1
    }
    t.pos = t.pos + k
    if t.pos >= t.data.length() {
        return io_Result(k, io.EOF)
    }
    return io_Result(k, null)
}

// Go's eofReader: EOF in the call that consumes the last data.
class eof_reader_impl {
    public let mutable data: [integer]
    public let mutable pos: integer
    public new(d: [integer]) {
        this.data = d
        this.pos = 0
    }
}

function eof_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let e = ctx as eof_reader_impl
    let rem = e.data.length() - e.pos
    let mut k = n
    if k > rem {
        k = rem
    }
    let mut i = 0
    while i < k {
        p[o + i] = e.data[e.pos + i]
        i = i + 1
    }
    e.pos = e.pos + k
    if k == 0 || rem - k == 0 {
        return io_Result(k, io.EOF)
    }
    return io_Result(k, null)
}

// iotest-style misbehaving readers.
class zero_reader {
    public let mutable unused: integer
    public new() {
        this.unused = 0
    }
}

function zr_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    return io_Result(0, null)
}

class always_error_reader {
    public let mutable unused: integer
    public new() {
        this.unused = 0
    }
}

function ae_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    return io_Result(0, io.ErrUnexpectedEOF)
}

class negative_reader {
    public let mutable unused: integer
    public new() {
        this.unused = 0
    }
}

function neg_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    return io_Result(-1, null)
}

class large_reader {
    public let mutable unused: integer
    public new() {
        this.unused = 0
    }
}

function large_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    return io_Result(n + 1, null)
}

class negative_eof_reader {
    public let mutable remaining: integer
    public new(n: integer) {
        this.remaining = n
    }
}

function neg_eof_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let r = ctx as negative_eof_reader
    if r.remaining > 0 {
        let mut c = r.remaining
        if c > n {
            c = n
        }
        let mut i = 0
        while i < c {
            p[o + i] = 97
            i = i + 1
        }
        p[o + c - 1] = 10
        r.remaining = r.remaining - c
        return io_Result(c, null)
    }
    return io_Result(-1, io.EOF)
}

class empty_then_non_empty {
    public let mutable inner: io_Reader
    public let mutable n: integer
    public new(r: io_Reader, n: integer) {
        this.inner = r
        this.n = n
    }
}

function etn_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let e = ctx as empty_then_non_empty
    if e.n > 0 {
        e.n = e.n - 1
        return io_Result(0, null)
    }
    return e.inner.read(p, o, n)
}

class slow_reader {
    public let mutable max: integer
    public let mutable inner: io_Reader
    public new(max: integer, r: io_Reader) {
        this.max = max
        this.inner = r
    }
}

function slow_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let s = ctx as slow_reader
    let mut want = n
    if want > s.max {
        want = s.max
    }
    return s.inner.read(p, o, want)
}

class error_then_good_reader {
    public let mutable did_err: boolean
    public let mutable nread: integer
    public new() {
        this.did_err = false
        this.nread = 0
    }
}

function etg_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let r = ctx as error_then_good_reader
    r.nread = r.nread + 1
    if !r.did_err {
        r.did_err = true
        return io_Result(0, err_fake)
    }
    return io_Result(n, null)
}

// Scripted readers for TestReaderDiscard.
class fill5_reader {
    public let mutable err: errors_Error
    public let mutable calls: integer
    public new(e: errors_Error) {
        this.err = e
        this.calls = 0
    }
}

function fill5_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let r = ctx as fill5_reader
    r.calls = r.calls + 1
    let mut i = 0
    let mut k = 5
    if k > n {
        k = n
    }
    while i < k {
        p[o + i] = 0
        i = i + 1
    }
    return io_Result(k, r.err)
}

class no_step_reader {
    public let mutable calls: integer
    public new() {
        this.calls = 0
    }
}

function ns_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let r = ctx as no_step_reader
    r.calls = r.calls + 1
    return io_Result(0, errors_Error("read on a reader with no steps"))
}

// ---- writer doubles --------------------------------------------------------

class bin {
    public let mutable data: [integer]
    public new() {
        let e: [integer] = []
        this.data = e
    }
    public function write_from(p: [integer], o: integer, n: integer) -> integer {
        let mut i = 0
        while i < n {
            this.data.push(p[o + i])
            i = i + 1
        }
        return n
    }
    public function text() -> string {
        return bytes_text(this.data)
    }
    public function reset() {
        let e: [integer] = []
        this.data = e
    }
    public function length() -> integer {
        return this.data.length()
    }
}

function sink_write(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let b = ctx as bin
    return io_Result(b.write_from(p, o, n), null)
}

function sink_writer(b: bin) -> io_Writer {
    return io_Writer(b as *(), sink_write)
}

class counter_writer {
    public let mutable calls: integer
    public new() {
        this.calls = 0
    }
}

function cw_write(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let ctr = ctx as counter_writer
    ctr.calls = ctr.calls + 1
    return io_Result(n, null)
}

function counter_writer_of(ctr: counter_writer) -> io_Writer {
    return io_Writer(ctr as *(), cw_write)
}

class test_string_writer {
    public let mutable write_text: string
    public let mutable string_text: string
    public new() {
        this.write_text = ""
        this.string_text = ""
    }
}

function tsw_write(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let t = ctx as test_string_writer
    t.write_text = t.write_text + bytes_text(slice_range(p, o, o + n))
    return io_Result(n, null)
}

function tsw_write_string(ctx: *(), s: string) -> io_Result {
    let t = ctx as test_string_writer
    t.string_text = t.string_text + s
    return io_Result(string_length(s), null)
}

function tsw_writer(t: test_string_writer) -> io_Writer {
    let w = io_Writer(t as *(), tsw_write)
    w.has_string_writer = true
    w.string_write_fn = tsw_write_string
    return w
}

// A reader/writer pair driven by fixed ratios, as in errorWriterToTests and
// errorReaderFromTests: Read returns n*rn with rerr, Write returns n*wn with werr.
class ratio_rw {
    public let mutable rn: integer
    public let mutable wn: integer
    public let mutable rerr: errors_Error
    public let mutable werr: errors_Error
    public new(rn: integer, wn: integer, rerr: errors_Error, werr: errors_Error) {
        this.rn = rn
        this.wn = wn
        this.rerr = rerr
        this.werr = werr
    }
}

function ratio_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let r = ctx as ratio_rw
    return io_Result(n * r.rn, r.rerr)
}

function ratio_write(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let r = ctx as ratio_rw
    return io_Result(n * r.wn, r.werr)
}

// readFromWriter: records how many bytes arrived through Write vs ReadFrom.
class read_from_writer_impl {
    public let mutable data: [integer]
    public let mutable write_bytes: integer
    public let mutable read_from_bytes: integer
    public new() {
        let e: [integer] = []
        this.data = e
        this.write_bytes = 0
        this.read_from_bytes = 0
    }
    public function append(p: [integer], o: integer, n: integer) {
        let mut i = 0
        while i < n {
            this.data.push(p[o + i])
            i = i + 1
        }
    }
}

function rfw_write(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let w = ctx as read_from_writer_impl
    w.append(p, o, n)
    w.write_bytes = w.write_bytes + n
    return io_Result(n, null)
}

function rfw_read_from(ctx: *(), r: io_Reader) -> io_CopyResult {
    let w = ctx as read_from_writer_impl
    let all = io.read_all(r)
    w.append(all.value, 0, all.value.length())
    w.read_from_bytes = w.read_from_bytes + all.value.length()
    return io_CopyResult(all.value.length(), all.err)
}

function rfw_writer(w: read_from_writer_impl) -> io_Writer {
    let x = io_Writer(w as *(), rfw_write)
    x.has_read_from = true
    x.read_from_fn = rfw_read_from
    return x
}

class writer_with_read_from_error {
    public let mutable unused: integer
    public new() {
        this.unused = 0
    }
}

function wrfe_write(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    return io_Result(10, null)
}

function wrfe_read_from(ctx: *(), r: io_Reader) -> io_CopyResult {
    return io_CopyResult(0, errors_Error("writerWithReadFromError error"))
}

function wrfe_writer(w: writer_with_read_from_error) -> io_Writer {
    let x = io_Writer(w as *(), wrfe_write)
    x.has_read_from = true
    x.read_from_fn = wrfe_read_from
    return x
}

class write_error_only_writer {
    public let mutable unused: integer
    public new() {
        this.unused = 0
    }
}

function weow_write(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    return io_Result(0, errors_Error("writeErrorOnlyWriter error"))
}

function weow_writer(w: write_error_only_writer) -> io_Writer {
    return io_Writer(w as *(), weow_write)
}

// ---- scanner helpers and split functions ----------------------------------

let mut g_scanner: bufio_Scanner = bufio.Scanner(null)
let mut g_split_kind = 0
let mut g_split_calls = 0
let mut g_num_splits = 0
let mut g_countdown = 0

function counting_wrap(data: [integer], start: integer, end: integer, at_eof: boolean) -> bufio_SplitResult {
    g_split_calls = g_split_calls + 1
    if g_split_kind == 0 {
        return bufio.scan_lines(data, start, end, at_eof)
    }
    if g_split_kind == 1 {
        return bufio_SplitResult(0, null, io.ErrUnexpectedEOF)
    }
    if g_split_kind == 2 {
        return bufio_SplitResult(-1, null, null)
    }
    return bufio_SplitResult(end - start + 1, null, null)
}

function comma_split(data: [integer], start: integer, end: integer, at_eof: boolean) -> bufio_SplitResult {
    let mut i = start
    while i < end {
        if data[i] == 44 {
            return bufio_SplitResult(i + 1 - start, slice_range(data, start, i), null)
        }
        i = i + 1
    }
    return bufio_SplitResult(0, slice_range(data, start, end), bufio.ErrFinalToken)
}

function loop_at_eof_split(data: [integer], start: integer, end: integer, at_eof: boolean) -> bufio_SplitResult {
    if end > start {
        return bufio_SplitResult(1, slice_range(data, start, start + 1), null)
    }
    return bufio_SplitResult(0, slice_range(data, start, end), null)
}

function countdown_split(data: [integer], start: integer, end: integer, at_eof: boolean) -> bufio_SplitResult {
    if g_countdown > 0 {
        g_countdown = g_countdown - 1
        return bufio_SplitResult(1, slice_range(data, start, start + 1), null)
    }
    return bufio_SplitResult(0, null, null)
}

function error_split(data: [integer], start: integer, end: integer, at_eof: boolean) -> bufio_SplitResult {
    if g_num_splits >= 7 {
        return bufio_SplitResult(0, null, err_split)
    }
    g_num_splits = g_num_splits + 1
    return bufio_SplitResult(1, slice_range(data, start, start + 1), null)
}

// TestErrAtEOF's splitter: scan words, then fail once the token "33" is the
// last thing seen at EOF.
function late_error_split(data: [integer], start: integer, end: integer, at_eof: boolean) -> bufio_SplitResult {
    let res = bufio.scan_words(data, start, end, at_eof)
    if res.token != null {
        if res.token.length() > 1 {
            if g_scanner.err_or_eof() == io.EOF {
                return bufio_SplitResult(res.advance, res.token, err_late)
            }
        }
    }
    return res
}

// ---- extra doubles --------------------------------------------------------

class frac_writer {
    public let mutable num: integer
    public let mutable den: integer
    public let mutable err: errors_Error
    public new(num: integer, den: integer, err: errors_Error) {
        this.num = num
        this.den = den
        this.err = err
    }
}

function fw_write(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let f = ctx as frac_writer
    return io_Result((n * f.num) / f.den, f.err)
}

function frac_writer_of(f: frac_writer) -> io_Writer {
    return io_Writer(f as *(), fw_write)
}

function sink_write_string(ctx: *(), s: string) -> io_Result {
    let b = ctx as bin
    b.write_from(bytes_of(s), 0, string_length(s))
    return io_Result(string_length(s), null)
}

function sink_writer_string(b: bin) -> io_Writer {
    let w = io_Writer(b as *(), sink_write)
    w.has_string_writer = true
    w.string_write_fn = sink_write_string
    return w
}

// ---- reader helpers --------------------------------------------------------

function rot13_of(r: io_Reader) -> io_Reader {
    return io_Reader(rot13_reader(r) as *(), r13_read)
}

function one_byte_of(r: io_Reader) -> io_Reader {
    return io_Reader(one_byte_reader(r) as *(), ob_read)
}

function half_of(r: io_Reader) -> io_Reader {
    return io_Reader(half_reader(r) as *(), hf_read)
}

function data_err_of(r: io_Reader) -> io_Reader {
    return io_Reader(data_err_reader(r) as *(), de_read)
}

function timeout_of(r: io_Reader) -> io_Reader {
    return io_Reader(timeout_reader(r) as *(), to_read)
}

function slow_of(max: integer, r: io_Reader) -> io_Reader {
    return io_Reader(slow_reader(max, r) as *(), slow_read)
}

function make_read(kind: integer, r: io_Reader) -> io_Reader {
    if kind == 0 {
        return r
    }
    if kind == 1 {
        return one_byte_of(r)
    }
    if kind == 2 {
        return half_of(r)
    }
    if kind == 3 {
        return data_err_of(r)
    }
    return timeout_of(r)
}

function read_bytes_text(b: bufio_Reader) -> string {
    let out: [integer] = []
    loop {
        let res = b.read_byte()
        if res.err == io.EOF {
            break
        }
        if res.err == null {
            out.push(res.value)
        } else {
            if res.err != io_timeout {
                fail("read_bytes: " + err_text(res.err))
                break
            }
        }
    }
    return bytes_text(out)
}

function read_lines_text(b: bufio_Reader) -> string {
    let mut s = ""
    loop {
        let res = b.read_string(10)
        if res.err == io.EOF {
            break
        }
        s = s + res.value
        if res.err != null {
            if res.err != io_timeout {
                fail("read_lines: " + err_text(res.err))
                break
            }
        }
    }
    return s
}

function reads_n(b: bufio_Reader, m: integer) -> string {
    let p = zeros(1000)
    let mut nb = 0
    loop {
        let res = b.read(p, nb, m)
        nb = nb + res.n
        if res.err == io.EOF {
            break
        }
        if res.err != null {
            if res.err != io_timeout {
                fail("reads: " + err_text(res.err))
                break
            }
        }
    }
    return bytes_text(slice_range(p, 0, nb))
}

function bufreader(kind: integer, b: bufio_Reader) -> string {
    if kind == 0 {
        return reads_n(b, 1)
    }
    if kind == 1 {
        return reads_n(b, 2)
    }
    if kind == 2 {
        return reads_n(b, 3)
    }
    if kind == 3 {
        return reads_n(b, 4)
    }
    if kind == 4 {
        return reads_n(b, 5)
    }
    if kind == 5 {
        return reads_n(b, 7)
    }
    if kind == 6 {
        return read_bytes_text(b)
    }
    return read_lines_text(b)
}

function read_rune_segments(segs: [string]) {
    let want = join_strings(segs)
    let r = bufio.new_reader(seg_reader(segs))
    let mut got = ""
    loop {
        let res = r.read_rune()
        if res.err != null {
            if res.err != io.EOF {
                fail("read_rune segment: " + err_text(res.err))
                return
            }
            break
        }
        got = got + rune_text(res.rune)
    }
    check_text("read_rune segments " + q(short(want)), got, want)
}

function check_line(what: string, res: bufio_LineResult, want_text: string, want_prefix: boolean, want_err: errors_Error) {
    check_bytes(what + " line", res.line, bytes_of(want_text))
    check_flag(what + " prefix", res.is_prefix, want_prefix)
    check_err(what + " err", res.err, want_err)
}

function bytes_prefix_eq(a: [integer], b: [integer], n: integer) -> boolean {
    if a.length() < n {
        return false
    }
    if b.length() < n {
        return false
    }
    let mut i = 0
    while i < n {
        if a[i] != b[i] {
            return false
        }
        i = i + 1
    }
    return true
}

// ---- scanner helpers -------------------------------------------------------

function gen_line(line_num: integer, n: integer, add_newline: boolean) -> [integer] {
    let out: [integer] = []
    let mut nn = n
    let do_cr = line_num % 5 == 0
    if do_cr {
        nn = nn - 1
    }
    let mut i = 0
    while i < nn - 1 {
        let mut c = (97 + line_num + i) % 256
        if c == 10 || c == 13 {
            c = 78
        }
        out.push(c & 0xFF)
        i = i + 1
    }
    if add_newline {
        if do_cr {
            out.push(13)
        }
        out.push(10)
    }
    return out
}

function append_bytes(dst: [integer], src: [integer]) {
    let mut i = 0
    while i < src.length() {
        dst.push(src[i])
        i = i + 1
    }
}

// The sequence of runes produced by Go's `for i, r := range s`.
function runes_of(s: string) -> [integer] {
    let out: [integer] = []
    let n = string_length(s)
    let o = zeros(1)
    let mut i = 0
    while i < n {
        let r = utf8.decode_at(s, i, o)
        out.push(r)
        i = i + o[0]
    }
    return out
}

function first_rune_byte(b: [integer]) -> bufio_RuneResult {
    let t = bytes_text(b)
    let o = zeros(1)
    let r = utf8.decode_at(t, 0, o)
    return bufio_RuneResult(r, o[0], null)
}

// ---- section: r ----

// ---------------------------------------------------------------------------
// Reader half of the bufio acceptance tests.
//
// Transcribed from Go's src/bufio/bufio_test.go: TestReaderSimple, TestReader,
// TestZeroReader, TestReadRune, TestUnreadRune, the NoUnread* peers of
// Peek/Discard/WriteTo, TestUnreadByte(+Multiple/Others), TestUnreadRuneError,
// TestUnreadRuneAfterEmptyRead, TestUnreadRuneAtEOF, TestBufferFull, TestPeek
// (both halves), TestPeekThenUnreadRune, TestReadLine (both inputs), TestLineTooLong,
// TestReadAfterLines, TestReadEmptyBuffer, TestLinesAfterRead,
// TestReadLineUnreadByte, TestReadLineNonNilLineOrError, TestReadLineNewlines,
// TestReaderWriteTo(+Errors), TestNegativeRead, TestReaderClearError,
// TestReadZero, TestReaderReset, TestReaderDiscard, TestReaderSize,
// TestNewReaderSizeIdempotent and TestPartialReadEOF.
//
// Deviations:
//   * Go's onlyReader becomes r_only_of: a fresh io_Reader carrying just the
//     read function, so WriteTo must take the buffered path.
//   * bufio.Reader is a class value, so the "Reader{} zero value" reset case
//     is `r = bufio.Reader()`.
//   * TestReaderDiscard has 9 rows in Go (not 10); the "5-then-error" rows are
//     checked against the err_five sentinel by identity.
//   * Go's boolean == is replaced by check_flag/check_bool, and []byte
//     comparisons by check_bytes, as in the prelude.
// ---------------------------------------------------------------------------

// ---- reader-section helpers ------------------------------------------------

function r_only_of(rd: io_Reader) -> io_Reader {
    return io_Reader(rd.ctx, rd.read_fn)
}

function r_stride_of(d: [integer], stride: integer) -> io_Reader {
    return io_Reader(test_stride_reader(d, stride) as *(), tsr_read)
}

function r_etn_of(r: io_Reader, n: integer) -> io_Reader {
    return io_Reader(empty_then_non_empty(r, n) as *(), etn_read)
}

function r_dae_of(d: [integer]) -> io_Reader {
    return io_Reader(data_and_eof_reader(d) as *(), dae_read)
}

function r_fill5_of(e: errors_Error) -> io_Reader {
    return io_Reader(fill5_reader(e) as *(), fill5_read)
}

function r_read_text(res: io_Result, p: [integer]) -> string {
    let mut k = res.n
    if k < 0 {
        k = 0
    }
    return bytes_text(slice_range(p, 0, k))
}

function r_check_br_read(what: string, br: bufio_Reader, want: string, want_err: errors_Error) {
    let p = zeros(50)
    let res = br.read(p, 0, 50)
    check_err(what + " err", res.err, want_err)
    check_int(what + " n", res.n, string_length(want))
    check_text(what + " data", r_read_text(res, p), want)
}

function r_check_all(what: string, rd: io_Reader, want: string) {
    let all = io.read_all(rd)
    check_err(what + " err", all.err, null)
    check_text(what + " data", bytes_text(all.value), want)
}

function r_read_to_kind(kind: integer, r: bufio_Reader, delim: integer) -> io_BytesResult {
    if kind == 0 {
        return r.read_bytes(delim)
    }
    if kind == 1 {
        return r.read_slice(delim)
    }
    let s = r.read_string(delim)
    return io_BytesResult(bytes_of(s.value), s.err)
}

function r_read_to_check(what: string, kind: integer, r: bufio_Reader, delim: integer, want: string) {
    let res = r_read_to_kind(kind, r, delim)
    if res.err != null {
        fail(what + ": " + err_text(res.err))
        return
    }
    check_bytes(what, res.value, bytes_of(want))
}

function r_check_discard(what: string, rd: io_Reader, buf_size: integer, peek_size: integer, n: integer, want: integer, want_err: errors_Error, want_buffered: integer) {
    let br = bufio.new_reader_size(rd, buf_size)
    if peek_size > 0 {
        let pk = br.peek(peek_size)
        check_err(what + " peek err", pk.err, null)
        check_int(what + " peek len", pk.value.length(), peek_size)
    }
    let res = br.discard(n)
    check_int(what + " discard n", res.n, want)
    check_err(what + " discard err", res.err, want_err)
    check_int(what + " buffered", br.buffered(), want_buffered)
}

function r_check_read_line_rows(what: string, input: string, texts: [string], prefixes: [boolean], errs: [errors_Error]) {
    let b = bufio.new_reader_size(plain_reader(input), 16)
    let mut i = 0
    while i < texts.length() {
        let res = b.read_line()
        check_line(what + " call " + i, res, texts[i], prefixes[i], errs[i])
        i = i + 1
    }
}

// ---- TestReaderSimple ------------------------------------------------------

function r_test_reader_simple() {
    let data = "hello world"
    let b = bufio.new_reader(plain_reader(data))
    check_text("simple hello world", read_bytes_text(b), data)
    let b2 = bufio.new_reader(rot13_of(plain_reader(data)))
    check_text("rot13 hello world", read_bytes_text(b2), "uryyb jbeyq")
}

// ---- TestReader ------------------------------------------------------------

function r_test_reader() {
    let texts: [string] = []
    let mut str = ""
    let mut all = ""
    let mut i = 0
    while i < 30 {
        let t = str + "\n"
        texts.push(t)
        all = all + t
        str = str + char_text(i % 26 + 97)
        i = i + 1
    }
    texts.push(all)

    let bufsizes: [integer] = [0, 16, 23, 32, 46, 64, 93, 128, 1024, 4096]

    let mut h = 0
    while h < texts.length() {
        let mut mi = 0
        while mi < 5 {
            let mut bj = 0
            while bj < 8 {
                let mut bk = 0
                while bk < bufsizes.length() {
                    let read = make_read(mi, plain_reader(texts[h]))
                    let br = bufio.new_reader_size(read, bufsizes[bk])
                    let got = bufreader(bj, br)
                    check_text("reader h=" + h + " fn=" + mi + " read=" + bj + " size=" + bufsizes[bk], got, texts[h])
                    bk = bk + 1
                }
                bj = bj + 1
            }
            mi = mi + 1
        }
        h = h + 1
    }
}

// ---- TestZeroReader --------------------------------------------------------

function r_test_zero_reader() {
    let b = bufio.new_reader(io_Reader(zero_reader() as *(), zr_read))
    let res = b.read_byte()
    check_err("zero reader", res.err, io.ErrNoProgress)
}

// ---- TestReadRune ----------------------------------------------------------

function r_test_read_rune() {
    let list: [[string]] = []

    let l1: [string] = []
    list.push(l1)

    let l2: [string] = [""]
    list.push(l2)

    let l3: [string] = [bytes_text([0xE6, 0x97, 0xA5]), bytes_text([0xE6, 0x9C, 0xAC, 0xE8, 0xAA, 0x9E])]
    list.push(l3)

    let l4: [string] = [bytes_text([0xE6, 0x97, 0xA5]), bytes_text([0xE6, 0x9C, 0xAC]), bytes_text([0xE8, 0xAA, 0x9E])]
    list.push(l4)
    list.push(l4)

    let l5: [string] = [bytes_text([0xE6]), bytes_text([0x97, 0xA5, 0xE6]), bytes_text([0x9C, 0xAC, 0xE8, 0xAA, 0x9E])]
    list.push(l5)

    let l6: [string] = ["Hello", ", ", "World", "!"]
    list.push(l6)

    let l7: [string] = ["Hello", ", ", "", "World", "!"]
    list.push(l7)

    let mut i = 0
    while i < list.length() {
        read_rune_segments(list[i])
        i = i + 1
    }
}

// ---- TestUnreadRune --------------------------------------------------------

function r_test_unread_rune() {
    let segments: [string] = ["Hello, world:", bytes_text([0xE6, 0x97, 0xA5, 0xE6, 0x9C, 0xAC, 0xE8, 0xAA, 0x9E])]
    let r = bufio.new_reader(seg_reader(segments))
    let want = join_strings(segments)
    let mut got = ""
    loop {
        let r1 = r.read_rune()
        if r1.err != null {
            if r1.err != io.EOF {
                fail("unread rune: " + err_text(r1.err))
            }
            break
        }
        got = got + rune_text(r1.rune)
        check_err("unread rune", r.unread_rune(), null)
        let r2 = r.read_rune()
        check_err("read after unread", r2.err, null)
        check_int("incorrect rune after unread", r2.rune, r1.rune)
    }
    check_text("unread rune got", got, want)
}

// ---- No Unread* after Peek / Discard / WriteTo ------------------------------

function r_test_no_unread_rune_after_peek() {
    let br = bufio.new_reader(plain_reader("example"))
    let a = br.read_rune()
    check_err("no unread after peek: setup", a.err, null)
    let p = br.peek(1)
    check_err("no unread after peek: peek", p.err, null)
    check_bool("UnreadRune didn't fail after Peek", br.unread_rune() != null)
}

function r_test_no_unread_byte_after_peek() {
    let br = bufio.new_reader(plain_reader("example"))
    let a = br.read_byte()
    check_err("no unread byte after peek: setup", a.err, null)
    let p = br.peek(1)
    check_err("no unread byte after peek: peek", p.err, null)
    check_bool("UnreadByte didn't fail after Peek", br.unread_byte() != null)
}

function r_test_no_unread_rune_after_discard() {
    let br = bufio.new_reader(plain_reader("example"))
    let a = br.read_rune()
    check_err("no unread rune after discard: setup", a.err, null)
    let d = br.discard(1)
    check_err("no unread rune after discard: discard", d.err, null)
    check_bool("UnreadRune didn't fail after Discard", br.unread_rune() != null)
}

function r_test_no_unread_byte_after_discard() {
    let br = bufio.new_reader(plain_reader("example"))
    let a = br.read_byte()
    check_err("no unread byte after discard: setup", a.err, null)
    let d = br.discard(1)
    check_err("no unread byte after discard: discard", d.err, null)
    check_bool("UnreadByte didn't fail after Discard", br.unread_byte() != null)
}

function r_test_no_unread_rune_after_write_to() {
    let br = bufio.new_reader(plain_reader("example"))
    let w = br.write_to(io.Discard)
    check_err("no unread rune after writeto: writeto", w.err, null)
    check_bool("UnreadRune didn't fail after WriteTo", br.unread_rune() != null)
}

function r_test_no_unread_byte_after_write_to() {
    let br = bufio.new_reader(plain_reader("example"))
    let w = br.write_to(io.Discard)
    check_err("no unread byte after writeto: writeto", w.err, null)
    check_bool("UnreadByte didn't fail after WriteTo", br.unread_byte() != null)
}

// ---- TestUnreadByte --------------------------------------------------------

function r_test_unread_byte() {
    let segments: [string] = ["Hello, ", "world"]
    let r = bufio.new_reader(seg_reader(segments))
    let want = join_strings(segments)
    let mut got = ""
    loop {
        let b1 = r.read_byte()
        if b1.err != null {
            if b1.err != io.EOF {
                fail("unread byte: " + err_text(b1.err))
            }
            break
        }
        got = got + char_text(b1.value)
        check_err("unread byte", r.unread_byte(), null)
        let b2 = r.read_byte()
        check_err("read after unread byte", b2.err, null)
        check_int("incorrect byte after unread", b2.value, b1.value)
    }
    check_text("unread byte got", got, want)
}

// ---- TestUnreadByteMultiple ------------------------------------------------

function r_test_unread_byte_multiple() {
    let segments: [string] = ["Hello, ", "world"]
    let data = join_strings(segments)
    let mut n = 0
    while n <= string_length(data) {
        let r = bufio.new_reader(seg_reader(segments))
        let mut i = 0
        let mut ok = true
        while i < n {
            let b = r.read_byte()
            if b.err != null {
                fail("unreadbyte multiple n=" + n + ": " + err_text(b.err))
                ok = false
                break
            }
            if b.value != strings.byte(data, i) {
                fail("unreadbyte multiple n=" + n + " byte")
                ok = false
                break
            }
            i = i + 1
        }
        if ok {
            if n > 0 {
                check_err("unreadbyte multiple n=" + n, r.unread_byte(), null)
            }
            check_bool("unreadbyte multiple expected error n=" + n, r.unread_byte() != null)
        }
        n = n + 1
    }
}

// ---- TestUnreadByteOthers --------------------------------------------------

function r_test_unread_byte_others() {
    let mut input = ""
    let mut i = 0
    while i < 10 {
        input = input + "abcdefg"
        i = i + 1
    }
    let mut rno = 0
    while rno < 3 {
        let r = bufio.new_reader_size(plain_reader(input), 16)
        let mut k = 0
        while k < 10 {
            r_read_to_check("unreadbyte others #" + rno, rno, r, 100, "abcd")
            let mut j = 0
            while j < 3 {
                check_err("unreadbyte others unread #" + rno, r.unread_byte(), null)
                r_read_to_check("unreadbyte others #" + rno, rno, r, 100, "d")
                j = j + 1
            }
            r_read_to_check("unreadbyte others #" + rno, rno, r, 103, "efg")
            k = k + 1
        }
        let last = r.read_byte()
        check_err("unreadbyte others eof #" + rno, last.err, io.EOF)
        rno = rno + 1
    }
}

// ---- TestUnreadRuneError ---------------------------------------------------

function r_test_unread_rune_error() {
    let jp = bytes_text([0xE6, 0x97, 0xA5, 0xE6, 0x9C, 0xAC, 0xE8, 0xAA, 0x9E, 0xE6, 0x97, 0xA5, 0xE6, 0x9C, 0xAC, 0xE8, 0xAA, 0x9E, 0xE6, 0x97, 0xA5, 0xE6, 0x9C, 0xAC, 0xE8, 0xAA, 0x9E])
    let segs: [string] = [jp]
    let buf = zeros(3)
    let r = bufio.new_reader(seg_reader(segs))

    check_bool("expected error on UnreadRune from fresh buffer", r.unread_rune() != null)

    let x1 = r.read_rune()
    check_err("unreadrune error: readrune 1", x1.err, null)
    check_err("unreadrune error: unreadrune 1", r.unread_rune(), null)
    check_bool("expected error after UnreadRune (1)", r.unread_rune() != null)

    let x2 = r.read_rune()
    check_err("unreadrune error: readrune 2", x2.err, null)
    let rd1 = r.read(buf, 0, 3)
    check_err("unreadrune error: read 2", rd1.err, null)
    check_bool("expected error after Read (2)", r.unread_rune() != null)

    let x3 = r.read_rune()
    check_err("unreadrune error: readrune 3", x3.err, null)
    let mut i = 0
    while i < 3 {
        let bb = r.read_byte()
        check_err("unreadrune error: readbyte 2", bb.err, null)
        i = i + 1
    }
    check_bool("expected error after ReadByte", r.unread_rune() != null)

    let x4 = r.read_rune()
    check_err("unreadrune error: readrune 4", x4.err, null)
    let b3 = r.read_byte()
    check_err("unreadrune error: readbyte 3", b3.err, null)
    check_err("unreadrune error: unreadbyte 3", r.unread_byte(), null)
    check_bool("expected error after UnreadByte (3)", r.unread_rune() != null)

    let x5 = r.read_rune()
    check_err("unreadrune error: readrune 5", x5.err, null)
    let sl = r.read_slice(0)
    check_err("unreadrune error: readslice 4", sl.err, io.EOF)
    check_bool("expected error after ReadSlice (4)", r.unread_rune() != null)
}

// ---- TestUnreadRuneAfterEmptyRead ------------------------------------------

function r_check_empty_read_variant(name: string, kind: integer) {
    let r = bufio.new_reader(data_err_of(plain_reader("a")))
    let rn = r.read_rune()
    check_err("unread after empty " + name + ": setup", rn.err, null)
    check_int("unread after empty " + name + ": setup rune", rn.rune, 97)
    if kind == 0 {
        let rd = r.read(zeros(0), 0, 0)
        check_err("unread after empty " + name + ": read", rd.err, null)
    } else if kind == 1 {
        let rd = r.read(zeros(1), 0, 1)
        check_err("unread after empty " + name + ": read", rd.err, io.EOF)
    } else {
        let sl = r.read_slice(10)
        check_err("unread after empty " + name + ": readslice", sl.err, io.EOF)
    }
    check_bool("expected error on UnreadRune after " + name, r.unread_rune() != null)
}

function r_test_unread_rune_after_empty_read() {
    r_check_empty_read_variant("Read(nil)", 0)
    r_check_empty_read_variant("Read at EOF", 1)
    r_check_empty_read_variant("ReadSlice at EOF", 2)
}

// ---- TestUnreadRuneAtEOF ---------------------------------------------------

function r_test_unread_rune_at_eof() {
    let r = bufio.new_reader(plain_reader("x"))
    let a = r.read_rune()
    check_err("unreadrune at eof: first", a.err, null)
    let b = r.read_rune()
    check_err("unreadrune at eof: second", b.err, io.EOF)
    let u = r.unread_rune()
    check_bool("unreadrune at eof: unread", u != null)
    let res = r.read_rune()
    check_err("unreadrune at eof: final", res.err, io.EOF)
}

// ---- TestBufferFull --------------------------------------------------------

function r_test_buffer_full() {
    let long_string = "And now, hello, world! It is the time for all good men to come to the aid of their party"
    let buf = bufio.new_reader_size(plain_reader(long_string), 16)
    let res1 = buf.read_slice(33)
    check_text("bufferfull first line", bytes_text(res1.value), "And now, hello, ")
    check_err("bufferfull first err", res1.err, bufio.ErrBufferFull)
    let res2 = buf.read_slice(33)
    check_text("bufferfull second line", bytes_text(res2.value), "world!")
    check_err("bufferfull second err", res2.err, null)
}

// ---- TestPeek --------------------------------------------------------------

function r_test_peek() {
    let p = zeros(10)
    let buf = bufio.new_reader_size(plain_reader("abcdefghijklmnop"), 16)

    let a = buf.peek(1)
    check_text("peek 1", bytes_text(a.value), "a")
    check_err("peek 1 err", a.err, null)

    let b = buf.peek(4)
    check_text("peek 4", bytes_text(b.value), "abcd")
    check_err("peek 4 err", b.err, null)

    let neg = buf.peek(-1)
    check_err("peek -1 err", neg.err, bufio.ErrNegativeCount)

    let big = buf.peek(32)
    check_text("peek 32", bytes_text(big.value), "abcdefghijklmnop")
    check_err("peek 32 err", big.err, bufio.ErrBufferFull)

    let rd1 = buf.read(p, 0, 3)
    check_text("peek read abc", r_read_text(rd1, p), "abc")
    check_err("peek read abc err", rd1.err, null)

    let d = buf.peek(1)
    check_text("peek d", bytes_text(d.value), "d")
    check_err("peek d err", d.err, null)

    let de = buf.peek(2)
    check_text("peek de", bytes_text(de.value), "de")
    check_err("peek de err", de.err, null)

    let rd2 = buf.read(p, 0, 3)
    check_text("peek read def", r_read_text(rd2, p), "def")
    check_err("peek read def err", rd2.err, null)

    let gh = buf.peek(4)
    check_text("peek ghij", bytes_text(gh.value), "ghij")
    check_err("peek ghij err", gh.err, null)

    let rd3 = buf.read(p, 0, 10)
    check_text("peek read rest", r_read_text(rd3, p), "ghijklmnop")
    check_err("peek read rest err", rd3.err, null)

    let z = buf.peek(0)
    check_text("peek 0", bytes_text(z.value), "")
    check_err("peek 0 err", z.err, null)

    let eofp = buf.peek(1)
    check_err("peek after end err", eofp.err, io.EOF)

    // Issue 3022: a successful Peek must not expose the reader's error.
    let buf2 = bufio.new_reader_size(r_dae_of(bytes_of("abcd")), 32)
    let p2 = buf2.peek(2)
    check_text("peek dae 2", bytes_text(p2.value), "ab")
    check_err("peek dae 2 err", p2.err, null)
    let p4 = buf2.peek(4)
    check_text("peek dae 4", bytes_text(p4.value), "abcd")
    check_err("peek dae 4 err", p4.err, null)
    let r5 = buf2.read(p, 0, 5)
    check_text("read after peek dae", r_read_text(r5, p), "abcd")
    check_err("read after peek dae err", r5.err, null)
    let r1 = buf2.read(p, 0, 1)
    check_text("second read after peek dae", r_read_text(r1, p), "")
    check_err("second read after peek dae err", r1.err, io.EOF)
}

// ---- TestPeekThenUnreadRune ------------------------------------------------

function r_test_peek_then_unread_rune() {
    let r = bufio.new_reader(plain_reader("x"))
    let a = r.read_rune()
    check_err("peek then unread rune: first", a.err, null)
    let p = r.peek(1)
    if p.err != null {
        if p.err != io.EOF {
            fail("peek then unread rune: peek " + err_text(p.err))
        }
    }
    let u = r.unread_rune()
    if u != null {
        if u != bufio.ErrInvalidUnreadRune {
            fail("peek then unread rune: unread " + err_text(u))
        }
    }
    let res = r.read_rune()
    if res.err != null {
        if res.err != io.EOF {
            fail("peek then unread rune: read " + err_text(res.err))
        }
    }
}

// ---- TestReadLine ----------------------------------------------------------

function r_test_read_line_one(input: string) {
    let outbytes = bytes_of("0123456789abcdefghijklmnopqrstuvwxy")
    let l = bufio.new_reader_size(r_stride_of(bytes_of(input), 1), string_length(input) + 1)
    let mut done = 0
    loop {
        let res = l.read_line()
        if res.line.length() > 0 && res.err != null {
            fail("read line returned both data and error: " + err_text(res.err))
        }
        if res.is_prefix {
            fail("read line returned prefix")
        }
        if res.err != null {
            if res.err != io.EOF {
                fail("read line got unknown error: " + err_text(res.err))
            }
            break
        }
        let want = slice_range(outbytes, done, done + res.line.length())
        check_bytes("bad line at offset " + done, res.line, want)
        done = done + res.line.length()
    }
    check_int("read line didn't return everything", done, outbytes.length())
}

function r_test_read_line() {
    r_test_read_line_one("012\n345\n678\n9ab\ncde\nfgh\nijk\nlmn\nopq\nrst\nuvw\nxy")
    r_test_read_line_one("012\r\n345\r\n678\r\n9ab\r\ncde\r\nfgh\r\nijk\r\nlmn\r\nopq\r\nrst\r\nuvw\r\nxy\r\n\n\r\n")
}

// ---- TestLineTooLong -------------------------------------------------------

function r_test_line_too_long() {
    let mut data = zeros(40)
    let mut i = 0
    while i < 40 {
        data[i] = 48 + i % 10
        i = i + 1
    }
    let l = bufio.new_reader_size(byte_reader(data), 16)

    let r1 = l.read_line()
    check_flag("line too long first prefix", r1.is_prefix, true)
    check_bytes("line too long first", r1.line, slice_range(data, 0, 16))
    check_err("line too long first err", r1.err, null)
    data = slice_range(data, 16, data.length())

    let r2 = l.read_line()
    check_flag("line too long second prefix", r2.is_prefix, true)
    check_bytes("line too long second", r2.line, slice_range(data, 0, 16))
    check_err("line too long second err", r2.err, null)
    data = slice_range(data, 16, data.length())

    let r3 = l.read_line()
    check_flag("line too long third prefix", r3.is_prefix, false)
    check_bytes("line too long third", r3.line, slice_range(data, 0, 8))
    check_err("line too long third err", r3.err, null)

    let r4 = l.read_line()
    check_flag("line too long fourth prefix", r4.is_prefix, false)
    check_bool("expected no more lines", r4.err != null)
}

// ---- TestReadAfterLines ----------------------------------------------------

function r_test_read_after_lines() {
    let line1 = "this is line1"
    let rest = "this is line2\nthis is line 3\n"
    let l = bufio.new_reader_size(plain_reader(line1 + "\n" + rest), string_length(line1) + string_length(rest) / 2)
    let res = l.read_line()
    check_flag("read after lines: first prefix", res.is_prefix, false)
    check_err("read after lines: first err", res.err, null)
    check_bytes("read after lines: first line", res.line, bytes_of(line1))

    let out = bin()
    let cp = io.copy(sink_writer(out), bufio.reader_as_reader(l))
    check_int("read after lines: copy n", cp.written, string_length(rest))
    check_err("read after lines: copy err", cp.err, null)
    check_text("read after lines: copy data", out.text(), rest)
}

// ---- TestReadEmptyBuffer ---------------------------------------------------

function r_test_read_empty_buffer() {
    let l = bufio.new_reader_size(plain_reader(""), 16)
    let res = l.read_line()
    check_err("read empty buffer", res.err, io.EOF)
}

// ---- TestLinesAfterRead ----------------------------------------------------

function r_test_lines_after_read() {
    let l = bufio.new_reader_size(plain_reader("foo"), 16)
    let all = io.read_all(bufio.reader_as_reader(l))
    check_err("lines after read: readall", all.err, null)
    let res = l.read_line()
    check_err("lines after read: readline", res.err, io.EOF)
}

// ---- TestReadLineUnreadByte ------------------------------------------------

function r_test_read_line_unread_byte() {
    let input = repeat_bytes(97, 15) + "\r\nend"
    let r = bufio.new_reader_size(plain_reader(input), 16)
    let res = r.read_line()
    check_bytes("read line unread byte: line", res.line, bytes_of(repeat_bytes(97, 15)))
    check_flag("read line unread byte: prefix", res.is_prefix, true)
    check_err("read line unread byte: err", res.err, null)
    check_err("read line unread byte: unread", r.unread_byte(), null)
    let rest = io.read_all(bufio.reader_as_reader(r))
    check_err("read line unread byte: rest err", rest.err, null)
    check_text("read line unread byte: rest", bytes_text(rest.value), "a\r\nend")
}

// ---- TestReadLineNonNilLineOrError -----------------------------------------

function r_test_read_line_non_nil_line_or_error() {
    let r = bufio.new_reader(plain_reader("line 1\n"))
    let mut i = 0
    while i < 2 {
        let l = r.read_line()
        if l.line.length() > 0 && l.err != null {
            fail("read line returned non-nil line and error on line " + (i + 1))
        }
        i = i + 1
    }
}

// ---- TestReadLineNewlines --------------------------------------------------

function r_test_read_line_newlines() {
    let t1: [string] = ["012345678901234", "", "012345678901234", "", ""]
    let p1: [boolean] = [true, false, true, false, false]
    let e1: [errors_Error] = [null, null, null, null, io.EOF]
    r_check_read_line_rows("newlines 1", "012345678901234\r\n012345678901234\r\n", t1, p1, e1)

    let t2: [string] = ["0123456789012345", "\r012345678901234", "\r", ""]
    let p2: [boolean] = [true, true, false, false]
    let e2: [errors_Error] = [null, null, null, io.EOF]
    r_check_read_line_rows("newlines 2", "0123456789012345\r012345678901234\r", t2, p2, e2)
}

// ---- TestReaderWriteTo -----------------------------------------------------

function r_test_reader_write_to() {
    let input = create_test_input(8192)
    let r = bufio.new_reader(r_only_of(byte_reader(input)))
    let out = bin()
    let res = r.write_to(sink_writer(out))
    check_int("write_to n", res.written, input.length())
    check_err("write_to err", res.err, null)
    check_bytes("write_to data", out.data, input)
}

// ---- TestReaderWriteToErrors -----------------------------------------------

function r_test_reader_write_to_errors() {
    let rn: [integer] = [1, 0, 0, 0]
    let wn: [integer] = [0, 1, 0, 1]
    let rerrs: [errors_Error] = [null, cp_err, io.ErrUnexpectedEOF, io.EOF]
    let werrs: [errors_Error] = [cp_err, null, cp_err, null]
    let wants: [errors_Error] = [cp_err, cp_err, io.ErrUnexpectedEOF, null]
    let mut i = 0
    while i < 4 {
        let rp = ratio_rw(rn[i], wn[i], rerrs[i], werrs[i])
        let rd = io_Reader(rp as *(), ratio_read)
        let wr = io_Writer(rp as *(), ratio_write)
        let b = bufio.new_reader(rd)
        let res = b.write_to(wr)
        check_err("writeto errors " + i, res.err, wants[i])
        i = i + 1
    }
}

// ---- TestNegativeRead ------------------------------------------------------

function r_test_negative_read() {
    let b = bufio.new_reader(io_Reader(negative_reader() as *(), neg_read))
    let res = b.read(zeros(100), 0, 100)
    check_err_text("negative read", res.err, "bufio: reader returned negative count from Read")
}

// ---- TestReaderClearError --------------------------------------------------

function r_test_reader_clear_error() {
    let etg = error_then_good_reader()
    let b = bufio.new_reader(io_Reader(etg as *(), etg_read))
    let buf = zeros(1)

    let r1 = b.read(zeros(0), 0, 0)
    check_err("clear error: 1st nil read", r1.err, null)
    let r2 = b.read(buf, 0, 1)
    check_err("clear error: 1st read", r2.err, err_fake)
    let r3 = b.read(zeros(0), 0, 0)
    check_err("clear error: 2nd nil read", r3.err, null)
    let r4 = b.read(buf, 0, 1)
    check_err("clear error: 3rd read with buffer", r4.err, null)
    check_int("clear error: num reads", etg.nread, 2)
}

// ---- TestReadZero ----------------------------------------------------------

function r_test_read_zero() {
    let sizes: [integer] = [100, 2]
    let mut s = 0
    while s < sizes.length() {
        let readers: [io_Reader] = [plain_reader("abc"), r_etn_of(plain_reader("def"), 1)]
        let br = bufio.new_reader_size(io.multi_reader(readers), sizes[s])
        let tag = "readzero size=" + sizes[s]
        r_check_br_read(tag, br, "abc", null)
        r_check_br_read(tag, br, "", null)
        r_check_br_read(tag, br, "def", null)
        r_check_br_read(tag, br, "", io.EOF)
        s = s + 1
    }
}

// ---- TestReaderReset -------------------------------------------------------

function r_test_reader_reset() {
    let mut r = bufio.new_reader(plain_reader("foo foo"))
    let buf = zeros(3)
    let first = r.read(buf, 0, 3)
    check_err("reader reset: first read err", first.err, null)
    check_bytes("reader reset: first read", buf, bytes_of("foo"))

    r.reset(plain_reader("bar bar"))
    r_check_all("reader reset: after reset", bufio.reader_as_reader(r), "bar bar")

    r = bufio.Reader()
    r.reset(plain_reader("bar bar"))
    r_check_all("reader reset: zeroed", bufio.reader_as_reader(r), "bar bar")

    r.reset(plain_reader("recur"))
    let r2 = bufio.new_reader(bufio.reader_as_reader(r))
    r_check_all("reader reset: wrap", bufio.reader_as_reader(r2), "recur")
    r.reset(plain_reader("recur2"))
    r2.reset(bufio.reader_as_reader(r))
    r_check_all("reader reset: recur2", bufio.reader_as_reader(r2), "recur2")
}

// ---- TestReaderDiscard -----------------------------------------------------

function r_test_reader_discard() {
    let alphabet = "abcdefghijklmnopqrstuvwxyz"

    r_check_discard("normal case", plain_reader(alphabet), 0, 16, 6, 6, null, 10)
    r_check_discard("discard causing read", plain_reader(alphabet), 0, 0, 6, 6, null, 10)
    r_check_discard("discard all without peek", plain_reader(alphabet), 0, 0, 26, 26, null, 0)
    r_check_discard("discard more than end", plain_reader(alphabet), 0, 0, 27, 26, io.EOF, 0)
    r_check_discard("fill error, discard less", r_fill5_of(err_five), 0, 0, 4, 4, null, 1)
    r_check_discard("fill error, discard equal", r_fill5_of(err_five), 0, 0, 5, 5, null, 0)
    r_check_discard("fill error, discard more", r_fill5_of(err_five), 0, 0, 6, 5, err_five, 0)

    let ns0 = no_step_reader()
    r_check_discard("discard zero", io_Reader(ns0 as *(), ns_read), 0, 0, 0, 0, null, 0)
    check_int("discard zero: no read", ns0.calls, 0)

    let ns1 = no_step_reader()
    r_check_discard("discard negative", io_Reader(ns1 as *(), ns_read), 0, 0, -1, 0, bufio.ErrNegativeCount, 0)
    check_int("discard negative: no read", ns1.calls, 0)
}

// ---- TestReaderSize --------------------------------------------------------

function r_test_reader_size() {
    check_int("new reader size", bufio.new_reader(null).size(), bufio.DefaultBufSize)
    check_int("new reader size 1234", bufio.new_reader_size(null, 1234).size(), 1234)
}

// ---- TestNewReaderSizeIdempotent -------------------------------------------

function r_test_new_reader_size_idempotent() {
    let b = bufio.new_reader_size(plain_reader("hello world"), 1000)

    // Does it recognize itself?  If b1 were a separate Reader wrapping b, the
    // read would drain b's own buffer (Buffered() would be 0 afterwards).
    let b1 = bufio.new_reader_size(bufio.reader_as_reader(b), 1000)
    let hb = b1.read_byte()
    check_err("idempotent reader: read", hb.err, null)
    check_int("idempotent reader: byte", hb.value, 104)
    check_int("newreadersize did not detect underlying reader", b.buffered(), 10)

    // Does it wrap if the existing buffer is too small?
    let b2 = bufio.new_reader_size(bufio.reader_as_reader(b), 2000)
    check_int("newreadersize did not enlarge buffer", b2.size(), 2000)
    check_int("enlarged reader buffered", b2.buffered(), 0)
    check_int("original reader size", b.size(), 1000)
    check_int("original reader buffered", b.buffered(), 10)
}

// ---- TestPartialReadEOF ----------------------------------------------------

function r_test_partial_read_eof() {
    let src = zeros(10)
    let eofr = eof_reader_impl(src)
    let r = bufio.new_reader(io_Reader(eofr as *(), eof_read))

    let dest = zeros(5)
    let res = r.read(dest, 0, 5)
    check_err("partial read eof: err", res.err, null)
    check_int("partial read eof: n", res.n, 5)
    check_int("partial read eof: source left", eofr.data.length() - eofr.pos, 0)
    check_int("partial read eof: buffered", r.buffered(), 5)

    let res2 = r.read(zeros(0), 0, 0)
    check_err("partial read eof: second err", res2.err, null)
    check_int("partial read eof: second n", res2.n, 0)
}

// ---- group entry -----------------------------------------------------------

function run_reader_group() {
    r_test_reader_simple()
    r_test_reader()
    r_test_zero_reader()
    r_test_read_rune()
    r_test_unread_rune()
    r_test_no_unread_rune_after_peek()
    r_test_no_unread_byte_after_peek()
    r_test_no_unread_rune_after_discard()
    r_test_no_unread_byte_after_discard()
    r_test_no_unread_rune_after_write_to()
    r_test_no_unread_byte_after_write_to()
    r_test_unread_byte()
    r_test_unread_byte_multiple()
    r_test_unread_byte_others()
    r_test_unread_rune_error()
    r_test_unread_rune_after_empty_read()
    r_test_unread_rune_at_eof()
    r_test_buffer_full()
    r_test_peek()
    r_test_peek_then_unread_rune()
    r_test_read_line()
    r_test_line_too_long()
    r_test_read_after_lines()
    r_test_read_empty_buffer()
    r_test_lines_after_read()
    r_test_read_line_unread_byte()
    r_test_read_line_non_nil_line_or_error()
    r_test_read_line_newlines()
    r_test_reader_write_to()
    r_test_reader_write_to_errors()
    r_test_negative_read()
    r_test_reader_clear_error()
    r_test_read_zero()
    r_test_reader_reset()
    r_test_reader_discard()
    r_test_reader_size()
    r_test_new_reader_size_idempotent()
    r_test_partial_read_eof()
    println("reader ok")
}

// ---- section: w ----

// bufio writer tests transcribed from Go's src/bufio/bufio_test.go.
//
// Section: the WRITER half of bufio_test.x.  Requires the shared prelude
// (reporting helpers, byte helpers, io doubles, sink_writer, counter_writer,
// test_string_writer, frac_writer, reader doubles, ...) to be present but
// does not redefine any of it.
//
// Covered: TestReadWriteRune (write + read-back), TestWriteInvalidRune,
// TestWriter, TestWriteErrors (errorWriterTests),
// TestNewWriterSizeIdempotent, TestWriteString,
// TestWriteStringStringWriter, TestWriterReadFrom, TestWriterReadFromErrors
// (errorReaderFromTests), TestWriterReadFromCounts, TestWriterReadFromWhileFull,
// TestWriterReadFromUntilEOF, TestWriterReadFromErrNoProgress,
// TestWriterReadFromWithBufferedData, TestWriterReset, TestWriterSize,
// TestWriterReadFromMustSetUnderlyingError,
// TestWriterReadFromMustReturnUnderlyingError.
//
// Deviations: bytes.Buffer / strings.Builder are the `bin` double and
// sink_writer/sink_writer_string; onlyWriter/onlyReader are built by copying
// just (ctx, write_fn) / (ctx, read_fn); writeCountingDiscard is
// counter_writer (it counts Write calls in .calls); the error tables use one
// index-taking helper per column because arrays of multi-method types do not
// typecheck; RunWriterGroup entry prints "writer ok".


// ---- writer-half helpers ---------------------------------------------------

// An onlyWriter strips the optional methods (StringWriter, ReaderFrom) from an
// io_Writer, leaving just Write.
function w_only_writer(w: io_Writer) -> io_Writer {
    return io_Writer(w.ctx, w.write_fn)
}

// An onlyReader strips WriterTo from an io_Reader, leaving just Read.
function w_only_reader(r: io_Reader) -> io_Reader {
    return io_Reader(r.ctx, r.read_fn)
}

// utf8.EncodeRune size reference for r.
function w_encode_size(r: integer) -> integer {
    let p = zeros(4)
    return utf8.encode_rune(p, 0, r)
}

// io.Reader over the ratio_rw double (Read returns n*rn with rerr).
function w_ratio_reader(rw: ratio_rw) -> io_Reader {
    return io_Reader(rw as *(), ratio_read)
}

// io.Writer over the ratio_rw double (Write returns n*wn with werr).
function w_ratio_writer(rw: ratio_rw) -> io_Writer {
    return io_Writer(rw as *(), ratio_write)
}

// emptyThenNonEmptyReader over an inner reader.
function w_empty_then_non_empty(r: io_Reader, n: integer) -> io_Reader {
    return io_Reader(empty_then_non_empty(r, n) as *(), etn_read)
}

// The two writer shapes used by TestWriterReadFrom: ws == 0 is onlyWriter
// (plain Write), ws == 1 is the raw writer (here: advertises WriteString).
function w_read_from_writer_shape(kind: integer, b: bin) -> io_Writer {
    if kind == 0 {
        return w_only_writer(sink_writer(b))
    }
    return sink_writer_string(b)
}

// ---- TestReadWriteRune -----------------------------------------------------

function w_test_read_write_rune() {
    let b = bin()
    let w = bufio.new_writer(sink_writer(b))
    let mut i = 0
    while i < 1000 {
        let want = w_encode_size(i)
        let res = w.write_rune(i)
        check_err("ReadWriteRune: WriteRune(" + i + ") err", res.err, null)
        check_int("ReadWriteRune: WriteRune(" + i + ") n", res.n, want)
        i = i + 1
    }
    check_err("ReadWriteRune: Flush", w.flush(), null)

    let r = bufio.new_reader(byte_reader(b.data))
    let mut j = 0
    while j < 1000 {
        let want = w_encode_size(j)
        let res = r.read_rune()
        check_int("ReadWriteRune: ReadRune(" + j + ") rune", res.rune, j)
        check_int("ReadWriteRune: ReadRune(" + j + ") size", res.size, want)
        check_err("ReadWriteRune: ReadRune(" + j + ") err", res.err, null)
        j = j + 1
    }
}

// ---- TestWriteInvalidRune --------------------------------------------------

function w_test_write_invalid_rune() {
    let mut i = 0
    while i < 2 {
        let mut r = -1
        if i == 1 {
            r = utf8.MaxRune + 1
        }
        let b = bin()
        let w = bufio.new_writer(sink_writer(b))
        let res = w.write_rune(r)
        check_err("WriteInvalidRune(" + r + ") err", res.err, null)
        check_err("WriteInvalidRune(" + r + ") Flush", w.flush(), null)
        check_text("WriteInvalidRune(" + r + ")", b.text(), rune_text(0xFFFD))
        i = i + 1
    }
}

// ---- TestWriter ------------------------------------------------------------

function w_test_writer() {
    let data = zeros(8192)
    let mut i = 0
    while i < data.length() {
        data[i] = 32 + (i % 94)
        i = i + 1
    }
    let wbufsizes = [0, 16, 23, 32, 46, 64, 93, 128, 1024, 4096]
    let mut ii = 0
    while ii < wbufsizes.length() {
        let nwrite = wbufsizes[ii]
        let mut jj = 0
        while jj < wbufsizes.length() {
            let bs = wbufsizes[jj]
            let label = "TestWriter nwrite=" + nwrite + " bufsize=" + bs
            let sink = bin()
            let buf = bufio.new_writer_size(sink_writer(sink), bs)
            let res = buf.write(data, 0, nwrite)
            if res.err != null {
                fail(label + ": buf.Write err = " + err_text(res.err))
            } else {
                if res.n != nwrite {
                    fail(label + ": buf.Write n = " + res.n + ", want " + nwrite)
                } else {
                    let e = buf.flush()
                    check_err(label + ": buf.Flush", e, null)
                    check_int(label + ": bytes written", sink.length(), nwrite)
                    check_flag(label + ": written data", bytes_prefix_eq(sink.data, data, nwrite), true)
                }
            }
            jj = jj + 1
        }
        ii = ii + 1
    }
}

// ---- TestWriteErrors -------------------------------------------------------

// errorWriterTests rows: {n, m, err, expect}
//   0: {0, 1, nil, ErrShortWrite}   1: {1, 2, nil, ErrShortWrite}
//   2: {1, 1, nil, nil}             3: {0, 1, cp, cp}
//   4: {1, 2, cp, cp}               5: {1, 1, cp, cp}
function w_eo_num(idx: integer) -> integer {
    if idx == 1 {
        return 1
    }
    if idx == 2 {
        return 1
    }
    if idx == 4 {
        return 1
    }
    if idx == 5 {
        return 1
    }
    return 0
}

function w_eo_den(idx: integer) -> integer {
    if idx == 1 {
        return 2
    }
    if idx == 4 {
        return 2
    }
    return 1
}

function w_eo_err(idx: integer) -> errors_Error {
    if idx >= 3 {
        return cp_err
    }
    return null
}

function w_eo_want(idx: integer) -> errors_Error {
    if idx == 0 {
        return io.ErrShortWrite
    }
    if idx == 1 {
        return io.ErrShortWrite
    }
    if idx == 2 {
        return null
    }
    return cp_err
}

function w_test_write_errors() {
    let hello = bytes_of("hello world")
    let mut i = 0
    while i < 6 {
        let f = frac_writer(w_eo_num(i), w_eo_den(i), w_eo_err(i))
        let w = bufio.new_writer(frac_writer_of(f))
        let res = w.write(hello, 0, hello.length())
        check_err("WriteErrors row " + i + ": Write", res.err, null)
        let mut k = 0
        while k < 2 {
            let e = w.flush()
            check_err("WriteErrors row " + i + ": Flush " + (k + 1) + "/2", e, w_eo_want(i))
            k = k + 1
        }
        i = i + 1
    }
}

// ---- TestNewWriterSizeIdempotent -------------------------------------------

function w_test_new_writer_size_idempotent() {
    let b = bin()
    let w = bufio.new_writer_size(sink_writer(b), 1000)
    let w1 = bufio.new_writer_size(bufio.writer_as_writer(w), 1000)
    check_flag("NewWriterSizeIdempotent: detected itself", w1 == w, true)
    let w2 = bufio.new_writer_size(bufio.writer_as_writer(w), 2000)
    check_flag("NewWriterSizeIdempotent: enlarged buffer", w2 == w, false)
}

// ---- TestWriteString -------------------------------------------------------

function w_test_write_string() {
    let b = bin()
    let w = bufio.new_writer_size(sink_writer(b), 8)
    w.write_string("0")
    w.write_string("123456")
    w.write_string("7890")
    w.write_string("abcdefghijklmnopqrstuvwxy")
    w.write_string("z")
    check_err("WriteString: Flush", w.flush(), null)
    check_text("WriteString", b.text(), "01234567890abcdefghijklmnopqrstuvwxyz")
}

// ---- TestWriteStringStringWriter -------------------------------------------

function w_tsw_check(what: string, t: test_string_writer, want_write: string, want_string: string) {
    check_text(what + ": write", t.write_text, want_write)
    check_text(what + ": writeString", t.string_text, want_string)
}

function w_test_write_string_string_writer() {
    let t0 = test_string_writer()
    let b0 = bufio.new_writer_size(tsw_writer(t0), 8)
    b0.write_string("1234")
    w_tsw_check("WriteStringStringWriter block 0 after 1234", t0, "", "")
    b0.write_string("56789012")
    w_tsw_check("WriteStringStringWriter block 0 after 56789012", t0, "12345678", "")
    b0.flush()
    w_tsw_check("WriteStringStringWriter block 0 after Flush", t0, "123456789012", "")

    let t1 = test_string_writer()
    let b1 = bufio.new_writer_size(tsw_writer(t1), 8)
    b1.write_string("123456789")
    w_tsw_check("WriteStringStringWriter block 1", t1, "", "123456789")

    let t2 = test_string_writer()
    let b2 = bufio.new_writer_size(tsw_writer(t2), 8)
    b2.write_string("abc")
    w_tsw_check("WriteStringStringWriter block 2 after abc", t2, "", "")
    b2.write_string("123456789012345")
    w_tsw_check("WriteStringStringWriter block 2 after long", t2, "abc12345", "6789012345")

    let t3 = test_string_writer()
    let b3 = bufio.new_writer_size(tsw_writer(t3), 8)
    let abc = bytes_of("abc")
    b3.write(abc, 0, abc.length())
    w_tsw_check("WriteStringStringWriter block 3 after Write", t3, "", "")
    b3.write_string("123456789012345")
    w_tsw_check("WriteStringStringWriter block 3 after long", t3, "abc12345", "6789012345")
}

// ---- TestWriterReadFrom ----------------------------------------------------

function w_one_writer_read_from(wi: integer, ri: integer) {
    let input = create_test_input(8192)
    let label = "WriterReadFrom ws=" + wi + " rs=" + ri
    let b = bin()
    let w = bufio.new_writer(w_read_from_writer_shape(wi, b))
    let mut r: io_Reader = byte_reader(input)
    if ri == 0 {
        r = data_err_of(byte_reader(input))
    }
    let res = w.read_from(r)
    check_err(label + ": ReadFrom err", res.err, null)
    check_int(label + ": ReadFrom written", res.written, input.length())
    check_err(label + ": Flush", w.flush(), null)
    check_flag(label + ": data", bytes_eq(b.data, input), true)
}

function w_test_writer_read_from() {
    let mut wi = 0
    while wi < 2 {
        let mut ri = 0
        while ri < 2 {
            w_one_writer_read_from(wi, ri)
            ri = ri + 1
        }
        wi = wi + 1
    }
}

// ---- TestWriterReadFromErrors ----------------------------------------------

// errorReaderFromTests rows: {rn, wn, rerr, werr, expected}
//   0: {0, 1, EOF, nil, nil}          1: {1, 1, EOF, nil, nil}
//   2: {0, 1, cp, nil, cp}            3: {0, 0, cp, SW, cp}
//   4: {1, 0, nil, SW, SW}
function w_rfe_rn(idx: integer) -> integer {
    if idx == 1 {
        return 1
    }
    if idx == 4 {
        return 1
    }
    return 0
}

function w_rfe_wn(idx: integer) -> integer {
    if idx < 3 {
        return 1
    }
    return 0
}

function w_rfe_rerr(idx: integer) -> errors_Error {
    if idx == 0 {
        return io.EOF
    }
    if idx == 1 {
        return io.EOF
    }
    if idx == 2 {
        return cp_err
    }
    if idx == 3 {
        return cp_err
    }
    return null
}

function w_rfe_werr(idx: integer) -> errors_Error {
    if idx == 3 {
        return io.ErrShortWrite
    }
    if idx == 4 {
        return io.ErrShortWrite
    }
    return null
}

function w_rfe_want(idx: integer) -> errors_Error {
    if idx == 0 {
        return null
    }
    if idx == 1 {
        return null
    }
    if idx == 2 {
        return cp_err
    }
    if idx == 3 {
        return cp_err
    }
    return io.ErrShortWrite
}

function w_test_writer_read_from_errors() {
    let mut i = 0
    while i < 5 {
        let rw = ratio_rw(w_rfe_rn(i), w_rfe_wn(i), w_rfe_rerr(i), w_rfe_werr(i))
        let w = bufio.new_writer(w_ratio_writer(rw))
        let res = w.read_from(w_ratio_reader(rw))
        check_err("WriterReadFromErrors row " + i, res.err, w_rfe_want(i))
        i = i + 1
    }
}

// ---- TestWriterReadFromCounts ----------------------------------------------

function w_test_writer_read_from_counts() {
    // counter_writer plays writeCountingDiscard: it counts Write calls and
    // accepts every byte.
    let ctr0 = counter_writer()
    let b0 = bufio.new_writer_size(counter_writer_of(ctr0), 1234)
    b0.write_string(repeat_bytes(120, 1000))
    check_int("ReadFromCounts: write 1000 'x's writes", ctr0.calls, 0)
    b0.write_string(repeat_bytes(120, 200))
    check_int("ReadFromCounts: write 1200 'x's writes", ctr0.calls, 0)
    io.copy(bufio.writer_as_writer(b0), w_only_reader(plain_reader(repeat_bytes(120, 30))))
    check_int("ReadFromCounts: write 1230 'x's writes", ctr0.calls, 0)
    io.copy(bufio.writer_as_writer(b0), w_only_reader(plain_reader(repeat_bytes(120, 9))))
    check_int("ReadFromCounts: write 1239 'x's writes", ctr0.calls, 1)

    let ctr1 = counter_writer()
    let b1 = bufio.new_writer_size(counter_writer_of(ctr1), 1234)
    b1.write_string(repeat_bytes(120, 1200))
    b1.flush()
    check_int("ReadFromCounts: flush 1200 'x's writes", ctr1.calls, 1)
    b1.write_string(repeat_bytes(120, 89))
    check_int("ReadFromCounts: write 1200 + 89 'x's writes", ctr1.calls, 1)
    io.copy(bufio.writer_as_writer(b1), w_only_reader(plain_reader(repeat_bytes(120, 700))))
    check_int("ReadFromCounts: write 1200 + 789 'x's writes", ctr1.calls, 1)
    io.copy(bufio.writer_as_writer(b1), w_only_reader(plain_reader(repeat_bytes(120, 600))))
    check_int("ReadFromCounts: write 1200 + 1389 'x's writes", ctr1.calls, 2)
    b1.flush()
    check_int("ReadFromCounts: flush 1200 + 1389 'x's writes", ctr1.calls, 3)
}

// ---- TestWriterReadFromWhileFull -------------------------------------------

function w_test_writer_read_from_while_full() {
    let b = bin()
    let w = bufio.new_writer_size(sink_writer(b), 10)
    let p = bytes_of("0123456789")
    let res = w.write(p, 0, p.length())
    check_err("ReadFromWhileFull: Write err", res.err, null)
    check_int("ReadFromWhileFull: Write n", res.n, 10)
    let res2 = w.read_from(plain_reader("abcdef"))
    check_err("ReadFromWhileFull: ReadFrom err", res2.err, null)
    check_int("ReadFromWhileFull: ReadFrom n", res2.written, 6)
}

// ---- TestWriterReadFromUntilEOF --------------------------------------------

function w_test_writer_read_from_until_eof() {
    let b = bin()
    let w = bufio.new_writer_size(sink_writer(b), 5)
    let p = bytes_of("0123")
    let res = w.write(p, 0, p.length())
    check_err("ReadFromUntilEOF: Write err", res.err, null)
    check_int("ReadFromUntilEOF: Write n", res.n, 4)
    let r = w_empty_then_non_empty(plain_reader("abcd"), 3)
    let res2 = w.read_from(r)
    check_err("ReadFromUntilEOF: ReadFrom err", res2.err, null)
    check_int("ReadFromUntilEOF: ReadFrom n", res2.written, 4)
    check_err("ReadFromUntilEOF: Flush", w.flush(), null)
    check_text("ReadFromUntilEOF: contents", b.text(), "0123abcd")
}

// ---- TestWriterReadFromErrNoProgress ---------------------------------------

function w_test_writer_read_from_err_no_progress() {
    let b = bin()
    let w = bufio.new_writer_size(sink_writer(b), 5)
    let p = bytes_of("0123")
    let res = w.write(p, 0, p.length())
    check_err("ReadFromErrNoProgress: Write err", res.err, null)
    check_int("ReadFromErrNoProgress: Write n", res.n, 4)
    let r = w_empty_then_non_empty(plain_reader("abcd"), 100)
    let res2 = w.read_from(r)
    check_err("ReadFromErrNoProgress: ReadFrom err", res2.err, io.ErrNoProgress)
    check_int("ReadFromErrNoProgress: ReadFrom n", res2.written, 0)
}

// ---- TestWriterReadFromWithBufferedData ------------------------------------

function w_test_writer_read_from_with_buffered_data() {
    let input = create_test_input(64)
    let rfw = read_from_writer_impl()
    let w = bufio.new_writer_size(rfw_writer(rfw), 16)
    let res = w.write(input, 0, 8)
    check_err("ReadFromWithBufferedData: Write err", res.err, null)
    check_int("ReadFromWithBufferedData: Write n", res.n, 8)
    let src = byte_reader(slice_range(input, 8, 64))
    let res2 = w.read_from(src)
    check_err("ReadFromWithBufferedData: ReadFrom err", res2.err, null)
    check_int("ReadFromWithBufferedData: ReadFrom n", res2.written, 56)
    check_err("ReadFromWithBufferedData: Flush", w.flush(), null)
    check_int("ReadFromWithBufferedData: writeBytes", rfw.write_bytes, 16)
    check_int("ReadFromWithBufferedData: readFromBytes", rfw.read_from_bytes, 48)
    check_flag("ReadFromWithBufferedData: data", bytes_eq(rfw.data, input), true)
}

// ---- TestWriterReset -------------------------------------------------------

function w_test_writer_reset() {
    let buf1 = bin()
    let buf2 = bin()
    let buf3 = bin()
    let buf4 = bin()
    let buf5 = bin()

    let mut w = bufio.new_writer(sink_writer(buf1))
    w.write_string("foo")
    w.reset(sink_writer(buf2))
    w.write_string("bar")
    check_err("WriterReset stage 1: Flush", w.flush(), null)
    check_text("WriterReset stage 1: buf1", buf1.text(), "")
    check_text("WriterReset stage 1: buf2", buf2.text(), "bar")

    w = bufio.Writer()
    w.reset(sink_writer(buf3))
    w.write_string("bar")
    check_err("WriterReset stage 2: Flush", w.flush(), null)
    check_text("WriterReset stage 2: buf1", buf1.text(), "")
    check_text("WriterReset stage 2: buf3", buf3.text(), "bar")

    w.reset(sink_writer(buf4))
    let w2 = bufio.new_writer(bufio.writer_as_writer(w))
    w2.write_string("recur")
    check_err("WriterReset stage 3: Flush", w2.flush(), null)
    check_text("WriterReset stage 3: buf4", buf4.text(), "recur")
    w.reset(sink_writer(buf5))
    w2.reset(bufio.writer_as_writer(w))
    w2.write_string("recur2")
    check_err("WriterReset stage 3: Flush recur2", w2.flush(), null)
    check_text("WriterReset stage 3: buf5", buf5.text(), "recur2")
}

// ---- TestWriterSize --------------------------------------------------------

function w_test_writer_size() {
    check_int("NewWriter Size", bufio.new_writer(null).size(), bufio.DefaultBufSize)
    check_int("NewWriterSize Size", bufio.new_writer_size(null, 1234).size(), 1234)
}

// ---- TestWriterReadFromMustSet/ReturnUnderlyingError -----------------------

function w_test_writer_read_from_must_set_underlying_error() {
    let w = bufio.new_writer(wrfe_writer(writer_with_read_from_error()))
    let res = w.read_from(plain_reader("test2"))
    check_bool("ReadFromMustSetUnderlyingError: ReadFrom err non-nil", res.err != null)
    let three = bytes_of("123")
    let res2 = w.write(three, 0, three.length())
    check_bool("ReadFromMustSetUnderlyingError: Write err non-nil", res2.err != null)
}

function w_test_writer_read_from_must_return_underlying_error() {
    let w = bufio.new_writer(weow_writer(write_error_only_writer()))
    let res = w.write_string("test1")
    check_err("ReadFromMustReturnUnderlyingError: WriteString", res.err, null)
    let e = w.flush()
    check_bool("ReadFromMustReturnUnderlyingError: Flush err non-nil", e != null)
    let res2 = w.read_from(plain_reader("test2"))
    check_bool("ReadFromMustReturnUnderlyingError: ReadFrom err non-nil", res2.err != null)
    check_int("ReadFromMustReturnUnderlyingError: Buffered", w.buffered(), 5)
}

// ---- group entry -----------------------------------------------------------

function run_writer_group() {
    w_test_read_write_rune()
    w_test_write_invalid_rune()
    w_test_writer()
    w_test_write_errors()
    w_test_new_writer_size_idempotent()
    w_test_write_string()
    w_test_write_string_string_writer()
    w_test_writer_read_from()
    w_test_writer_read_from_errors()
    w_test_writer_read_from_counts()
    w_test_writer_read_from_while_full()
    w_test_writer_read_from_until_eof()
    w_test_writer_read_from_err_no_progress()
    w_test_writer_read_from_with_buffered_data()
    w_test_writer_reset()
    w_test_writer_size()
    w_test_writer_read_from_must_set_underlying_error()
    w_test_writer_read_from_must_return_underlying_error()
    println("writer ok")
}

// ---- section: s ----

// ==== bufio scanner tests (scan_test.go) ====
//
// Section s: ports of the buffer-scanning cases in Go's src/bufio/scan_test.go.
// Every definition below depends only on the shared prelude (reporting
// helpers, byte helpers, reader doubles, split-function doubles and the g_*
// globals) plus std.lib.  Newly added helpers are prefixed s_; the single
// group entry is run_scan_group.  Local variables Go spells `c` are renamed,
// because a bare `c` parses as a package qualifier in xllvm.

// scanTests table from Go.
function s_scan_tests_len() -> integer {
    return 9
}

function s_scan_test_case(k: integer) -> string {
    if k == 0 {
        return ""
    }
    if k == 1 {
        return "a"
    }
    if k == 2 {
        // "¼"
        return rune_text(0xBC)
    }
    if k == 3 {
        // "☹"
        return rune_text(0x2639)
    }
    if k == 4 {
        // "\x81": a lone continuation byte (UTF-8 error)
        return char_text(0x81)
    }
    if k == 5 {
        // "�": correctly encoded RuneError
        return rune_text(0xFFFD)
    }
    if k == 6 {
        return "abcdefgh"
    }
    if k == 7 {
        return "abc def\n\t\tgh    "
    }
    // "abc¼☹\x81�日本語\x82abc"
    return "abc" + rune_text(0xBC) + rune_text(0x2639) + char_text(0x81) + rune_text(0xFFFD) + rune_text(0x65E5) + rune_text(0x672C) + rune_text(0x8A9E) + char_text(0x82) + "abc"
}

// Go's unicode.White_Space RangeTable (Unicode Tables, tables.go), copied out
// literally so this test does not verify unicode.is_space against itself:
//   {0x0009, 0x000d, 1}, {0x0020, 0x0085, 101}, {0x00a0, 0x1680, 5600},
//   {0x2000, 0x200a, 1}, {0x2028, 0x2029, 1}, {0x202f, 0x205f, 48},
//   {0x3000, 0x3000, 1}
function s_white_space(r: integer) -> boolean {
    if r >= 0x09 && r <= 0x0D {
        return true
    }
    if r == 0x20 || r == 0x85 {
        return true
    }
    if r == 0xA0 || r == 0x1680 {
        return true
    }
    if r >= 0x2000 && r <= 0x200A {
        return true
    }
    if r >= 0x2028 && r <= 0x2029 {
        return true
    }
    if r == 0x202F || r == 0x205F {
        return true
    }
    if r == 0x3000 {
        return true
    }
    return false
}

// TestSpace: Go walks every rune up to utf8.MaxRune comparing IsSpace with
// unicode.IsSpace.  Here the reference is the literal table above.
function s_test_space() {
    let mut r = 0
    while r <= 0x10FFFF {
        let want = s_white_space(r)
        let got = bufio.is_space(r)
        if want {
            if !got {
                fail("is_space(" + r + ") = false, want true")
            }
        } else {
            if got {
                fail("is_space(" + r + ") = true, want false")
            }
        }
        r = r + 1
    }
}

// TestScanByte
function s_test_scan_byte() {
    let mut n = 0
    while n < s_scan_tests_len() {
        let test = s_scan_test_case(n)
        let what = "scan byte #" + n
        let s = bufio.new_scanner(plain_reader(test))
        s.split(bufio.scan_bytes)
        let mut i = 0
        loop {
            if !s.scan() {
                break
            }
            if i >= string_length(test) {
                fail(what + " ran too long")
                break
            }
            let b = s.bytes()
            if b == null {
                fail(what + " " + i + ": null token")
            } else {
                if b.length() != 1 {
                    fail(what + " " + i + ": token length " + b.length())
                } else {
                    if b[0] != strings.byte(test, i) {
                        fail(what + " " + i + ": expected " + q(test) + " got " + q(bytes_text(b)))
                    }
                }
            }
            i = i + 1
        }
        check_int(what + " termination", i, string_length(test))
        check_err(what + " err", s.err(), null)
        n = n + 1
    }
}

// TestScanRune
function s_test_scan_rune() {
    let mut n = 0
    while n < s_scan_tests_len() {
        let test = s_scan_test_case(n)
        let runes = runes_of(test)
        let what = "scan rune #" + n
        let s = bufio.new_scanner(plain_reader(test))
        s.split(bufio.scan_runes)
        let mut i = 0
        let mut rune_count = 0
        while i < runes.length() {
            if !s.scan() {
                break
            }
            let b = s.bytes()
            if b == null {
                fail(what + " " + i + ": null token")
            } else {
                let rr = first_rune_byte(b)
                check_int(what + " " + i, rr.rune, runes[i])
            }
            rune_count = rune_count + 1
            i = i + 1
        }
        let more = s.scan()
        check_flag(what + " termination", more, false)
        check_int(what + " rune count", rune_count, runes.length())
        check_err(what + " err", s.err(), null)
        n = n + 1
    }
}

// wordScanTests table from Go.
function s_word_tests_len() -> integer {
    return 8
}

function s_word_test_case(k: integer) -> string {
    if k == 0 {
        return ""
    }
    if k == 1 {
        return " "
    }
    if k == 2 {
        return "\n"
    }
    if k == 3 {
        return "a"
    }
    if k == 4 {
        return " a "
    }
    if k == 5 {
        return "abc def"
    }
    if k == 6 {
        return " abc def "
    }
    // " abc\tdef\nghi\rjkl\fmno\vpqr\u0085stu \n"
    return " abc\tdef\nghi\rjkl" + char_text(12) + "mno" + char_text(11) + "pqr" + rune_text(0x85) + "stu" + rune_text(0xA0) + "\n"
}

// strings.Fields values computed by hand with the X bufio.is_space definition
// (Go's unicode.IsSpace: 0x09-0x0D, 0x20, 0x85, 0xA0, 0x1680, 0x2000-0x200A,
// 0x2028, 0x2029, 0x202F, 0x205F, 0x3000 are spaces).
function s_word_expected(k: integer) -> [string] {
    if k == 3 {
        return ["a"]
    }
    if k == 4 {
        return ["a"]
    }
    if k == 5 {
        return ["abc", "def"]
    }
    if k == 6 {
        return ["abc", "def"]
    }
    if k == 7 {
        return ["abc", "def", "ghi", "jkl", "mno", "pqr", "stu"]
    }
    let empty: [string] = []
    return empty
}

// TestScanWords
function s_test_scan_words() {
    let mut n = 0
    while n < s_word_tests_len() {
        let test = s_word_test_case(n)
        let words = s_word_expected(n)
        let what = "scan words #" + n
        let s = bufio.new_scanner(plain_reader(test))
        s.split(bufio.scan_words)
        let mut word_count = 0
        while word_count < words.length() {
            if !s.scan() {
                break
            }
            check_text(what + " " + word_count, s.text(), words[word_count])
            word_count = word_count + 1
        }
        let more = s.scan()
        check_flag(what + " termination", more, false)
        check_int(what + " word count", word_count, words.length())
        check_err(what + " err", s.err(), null)
        n = n + 1
    }
}

// TestScanLongLines
function s_test_scan_long_lines() {
    let buf: [integer] = []
    let mut line_num = 0
    let mut j = 0
    let mut i = 0
    while i < 2 * 256 {
        append_bytes(buf, gen_line(line_num, j, true))
        if j < 256 {
            j = j + 1
        } else {
            j = j - 1
        }
        line_num = line_num + 1
        i = i + 1
    }
    let s = bufio.new_scanner(slow_of(1, byte_reader(buf)))
    s.split(bufio.scan_lines)
    s.max_token_size_set(256)
    j = 0
    line_num = 0
    loop {
        if !s.scan() {
            break
        }
        let want = gen_line(line_num, j, false)
        if j < 256 {
            j = j + 1
        } else {
            j = j - 1
        }
        check_text("long line " + line_num, s.text(), bytes_text(want))
        line_num = line_num + 1
    }
    check_int("long lines count", line_num, 2 * 256)
    check_err("long lines err", s.err(), null)
}

// TestScanAfterError
function s_test_scan_after_error() {
    let names: [string] = ["token too long", "split error", "negative advance", "advance too far"]
    let mut kind = 0
    while kind < 4 {
        g_split_kind = kind
        g_split_calls = 0
        let what = "scan after error " + names[kind]
        let s = bufio.new_scanner(plain_reader("abcdefghijklmnop"))
        s.buffer(zeros(8), 8)
        s.split(counting_wrap)
        let first = s.scan()
        check_flag(what + " first scan", first, false)
        let mut want_err: errors_Error = null
        if kind == 0 {
            want_err = bufio.ErrTooLong
        }
        if kind == 1 {
            want_err = io.ErrUnexpectedEOF
        }
        if kind == 2 {
            want_err = bufio.ErrNegativeAdvance
        }
        if kind == 3 {
            want_err = bufio.ErrAdvanceTooFar
        }
        check_err(what + " err", s.err(), want_err)
        let want_calls = g_split_calls
        let mut k = 0
        while k < 3 {
            let more = s.scan()
            check_flag(what + " resumed scan", more, false)
            check_err(what + " resumed err", s.err(), want_err)
            check_int(what + " split calls", g_split_calls, want_calls)
            k = k + 1
        }
        kind = kind + 1
    }
}

// TestScanLineTooLong
function s_test_scan_line_too_long() {
    let buf: [integer] = []
    let mut line_num = 0
    let mut j = 0
    let mut i = 0
    while i < 2 * 256 {
        append_bytes(buf, gen_line(line_num, j, true))
        j = j + 1
        line_num = line_num + 1
        i = i + 1
    }
    let s = bufio.new_scanner(slow_of(3, byte_reader(buf)))
    s.split(bufio.scan_lines)
    s.max_token_size_set(256)
    j = 0
    line_num = 0
    loop {
        if !s.scan() {
            break
        }
        let want = gen_line(line_num, j, false)
        if j < 256 {
            j = j + 1
        } else {
            j = j - 1
        }
        let got = s.bytes()
        if got == null {
            fail("line too long " + line_num + ": null token")
        } else {
            check_bytes("line too long " + line_num, got, want)
        }
        line_num = line_num + 1
    }
    check_err("line too long err", s.err(), bufio.ErrTooLong)
}

// testNoNewline helper from Go.
function s_test_no_newline(text: string, lines: [string]) {
    let s = bufio.new_scanner(slow_of(7, plain_reader(text)))
    s.split(bufio.scan_lines)
    let mut line_num = 0
    loop {
        if !s.scan() {
            break
        }
        if line_num >= lines.length() {
            fail("no newline " + q(text) + ": scan ran too long")
            break
        }
        check_text("no newline " + q(short(text)) + " " + line_num, s.text(), lines[line_num])
        line_num = line_num + 1
    }
    check_int("no newline " + q(short(text)) + " count", line_num, lines.length())
    check_err("no newline " + q(short(text)) + " err", s.err(), null)
}

// TestScanLineNoNewline
function s_test_scan_line_no_newline() {
    let lines: [string] = ["abcdefghijklmn", "opqrstuvwxyz"]
    s_test_no_newline("abcdefghijklmn\nopqrstuvwxyz", lines)
}

// TestScanLineReturnButNoNewline
function s_test_scan_line_return_but_no_newline() {
    let lines: [string] = ["abcdefghijklmn", "opqrstuvwxyz"]
    s_test_no_newline("abcdefghijklmn\nopqrstuvwxyz\r", lines)
}

// TestScanLineEmptyFinalLine
function s_test_scan_line_empty_final_line() {
    let lines: [string] = ["abcdefghijklmn", "opqrstuvwxyz", ""]
    s_test_no_newline("abcdefghijklmn\nopqrstuvwxyz\n\n", lines)
}

// TestScanLineEmptyFinalLineWithCR
function s_test_scan_line_empty_final_line_with_cr() {
    let lines: [string] = ["abcdefghijklmn", "opqrstuvwxyz", ""]
    s_test_no_newline("abcdefghijklmn\nopqrstuvwxyz\n\r", lines)
}

// TestSplitError (error_split in the prelude; g_num_splits reset first).
function s_test_split_error() {
    g_num_splits = 0
    let text = "abcdefghijklmnopqrstuvwxyz"
    let s = bufio.new_scanner(slow_of(1, plain_reader(text)))
    s.split(error_split)
    let mut i = 0
    loop {
        if !s.scan() {
            break
        }
        let b = s.bytes()
        let mut ok = true
        if b == null {
            fail("split error " + i + ": null token")
            ok = false
        } else {
            if b.length() != 1 {
                fail("split error " + i + ": token length " + b.length())
                ok = false
            }
        }
        if ok {
            if b[0] != strings.byte(text, i) {
                fail("split error " + i + ": bad byte")
            }
        }
        i = i + 1
    }
    check_int("split error termination", i, 7)
    check_err("split error err", s.err(), err_split)
}

// TestErrAtEOF (late_error_split in the prelude reads g_scanner).
function s_test_err_at_eof() {
    g_scanner = bufio.new_scanner(plain_reader("1 2 33"))
    g_scanner.split(late_error_split)
    let mut count = 0
    loop {
        if !g_scanner.scan() {
            break
        }
        count = count + 1
        if count > 100 {
            fail("err at eof looping")
            break
        }
    }
    check_err("err at eof", g_scanner.err(), err_late)
}

// TestNonEOFWithEmptyRead
function s_test_noneof_with_empty_read() {
    let s = bufio.new_scanner(io_Reader(always_error_reader() as *(), ae_read))
    let mut scanned = false
    loop {
        if !s.scan() {
            break
        }
        scanned = true
        break
    }
    check_flag("non-eof with empty read scan", scanned, false)
    check_err("non-eof with empty read err", s.err(), io.ErrUnexpectedEOF)
}

// TestBadReader
function s_test_bad_reader() {
    let s = bufio.new_scanner(io_Reader(zero_reader() as *(), zr_read))
    let mut scanned = false
    loop {
        if !s.scan() {
            break
        }
        scanned = true
        break
    }
    check_flag("bad reader scan", scanned, false)
    check_err("bad reader err", s.err(), io.ErrNoProgress)
}

// TestScanWordsExcessiveWhiteSpace
function s_test_scan_words_excessive_white_space() {
    let text = repeat_bytes(32, 4 * 256) + "ipsum"
    let s = bufio.new_scanner(plain_reader(text))
    s.max_token_size_set(256)
    s.split(bufio.scan_words)
    let ok = s.scan()
    check_flag("excessive whitespace scan", ok, true)
    check_text("excessive whitespace token", s.text(), "ipsum")
}

// testEmptyTokens helper from Go (comma_split in the prelude).
function s_test_empty_tokens_impl(text: string, values: [string]) {
    let s = bufio.new_scanner(plain_reader(text))
    s.split(comma_split)
    let mut i = 0
    loop {
        if !s.scan() {
            break
        }
        if i >= values.length() {
            fail("empty tokens " + q(text) + ": got too many fields")
            break
        }
        check_text("empty tokens " + q(text) + " " + i, s.text(), values[i])
        i = i + 1
    }
    check_int("empty tokens " + q(text) + " count", i, values.length())
    check_err("empty tokens " + q(text) + " err", s.err(), null)
}

// TestEmptyTokens
function s_test_empty_tokens() {
    let values: [string] = ["1", "2", "3", ""]
    s_test_empty_tokens_impl("1,2,3,", values)
}

// TestWithNoEmptyTokens
function s_test_with_no_empty_tokens() {
    let values: [string] = ["1", "2", "3"]
    s_test_empty_tokens_impl("1,2,3", values)
}

// TestDontLoopForever.  Go expects a panic containing "empty tokens"; xllvm
// has no panic, so the scanner returns the private ErrTooManyEmptyTokens and
// the test asserts its text and that scanning stopped.
function s_test_dont_loop_forever() {
    let s = bufio.new_scanner(plain_reader("abc"))
    s.split(loop_at_eof_split)
    let mut count = 0
    let mut looping = false
    loop {
        if !s.scan() {
            break
        }
        count = count + 1
        if count > 1000 {
            looping = true
            break
        }
    }
    check_flag("dont loop forever looping", looping, false)
    check_err_text("dont loop forever", s.err(), "bufio.Scan: too many empty tokens without progressing")
}

// TestBlankLines
function s_test_blank_lines() {
    let s = bufio.new_scanner(plain_reader(repeat_bytes(10, 1000)))
    let mut count = 0
    let mut looping = false
    loop {
        if !s.scan() {
            break
        }
        count = count + 1
        if count > 2000 {
            looping = true
            break
        }
    }
    check_flag("blank lines looping", looping, false)
    check_int("blank lines count", count, 1000)
    check_err("blank lines err", s.err(), null)
}

// TestEmptyLinesOK (countdown_split in the prelude).
function s_test_empty_lines_ok() {
    g_countdown = 10000
    let s = bufio.new_scanner(plain_reader(repeat_bytes(10, 10000)))
    s.split(countdown_split)
    loop {
        if !s.scan() {
            break
        }
    }
    check_err("empty lines ok err", s.err(), null)
    check_int("empty lines countdown left", g_countdown, 0)
}

// TestHugeBuffer
function s_test_huge_buffer() {
    let text = repeat_bytes(120, 2 * bufio.MaxScanTokenSize)
    let s = bufio.new_scanner(plain_reader(text + "\n"))
    s.buffer(zeros(100), 3 * bufio.MaxScanTokenSize)
    let mut count = 0
    loop {
        if !s.scan() {
            break
        }
        check_text("huge buffer token", s.text(), text)
        count = count + 1
        if count > 2 {
            fail("huge buffer too many tokens")
            break
        }
    }
    check_int("huge buffer token count", count, 1)
    check_err("huge buffer err", s.err(), null)
}

// TestNegativeEOFReader
function s_test_negative_eof_reader() {
    let s = bufio.new_scanner(io_Reader(negative_eof_reader(10) as *(), neg_eof_read))
    let mut count = 0
    loop {
        if !s.scan() {
            break
        }
        count = count + 1
        if count > 1 {
            fail("negative eof reader read too many lines")
            break
        }
    }
    check_err("negative eof reader err", s.err(), bufio.ErrBadReadCount)
}

// TestLargeReader
function s_test_large_reader() {
    let s = bufio.new_scanner(io_Reader(large_reader() as *(), large_read))
    loop {
        if !s.scan() {
            break
        }
    }
    check_err("large reader err", s.err(), bufio.ErrBadReadCount)
}

// ---- group entry -----------------------------------------------------------

function run_scan_group() {
    s_test_space()
    s_test_scan_byte()
    s_test_scan_rune()
    s_test_scan_words()
    s_test_scan_long_lines()
    s_test_scan_after_error()
    s_test_scan_line_too_long()
    s_test_scan_line_no_newline()
    s_test_scan_line_return_but_no_newline()
    s_test_scan_line_empty_final_line()
    s_test_scan_line_empty_final_line_with_cr()
    s_test_split_error()
    s_test_err_at_eof()
    s_test_noneof_with_empty_read()
    s_test_bad_reader()
    s_test_scan_words_excessive_white_space()
    s_test_empty_tokens()
    s_test_with_no_empty_tokens()
    s_test_dont_loop_forever()
    s_test_blank_lines()
    s_test_empty_lines_ok()
    s_test_huge_buffer()
    s_test_negative_eof_reader()
    s_test_large_reader()
    println("scanner ok")
}

function main() -> integer {
    run_reader_group()
    run_writer_group()
    run_scan_group()
    println("failures=" + failures)
    return 0
}
