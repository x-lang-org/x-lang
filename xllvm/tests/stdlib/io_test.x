// io acceptance tests.
//
// The cases are Go's src/io/io_test.go and src/io/multi_test.go tables:
// TestCopy, TestCopyNegative, TestCopyBuffer, TestCopyBufferNil,
// TestCopyReadFrom, TestCopyWriteTo, TestCopyPriority, TestCopyReadErrWriteErr,
// TestCopyN, TestCopyNEOF, TestReadAtLeast (plain buffer, data+EOF,
// data+error), TestTeeReader, TestSectionReader_ReadAt/Seek/Size/Max,
// TestCopyLargeWriter, TestNopCloserWriterToForwarding, TestOffsetWriter_Seek,
// TestOffsetWriter_WriteAt, TestOffsetWriter_Write, TestWriteAt_PositionPriorToBase,
// TestMultiReader, TestMultiReaderAsWriterTo, TestMultiReaderCopy,
// TestMultiWriter, TestMultiWriter_String, TestMultiWriterError,
// TestMultiWriterCopy.
//
// Deviations from the Go tests, all forced by the toolchain:
//   * bytes.Buffer / strings.Reader / os.File are replaced by in-memory test
//     doubles with equivalent semantics (buf, bytes_reader, mem_file).
//   * Interface values are built as io_Reader/io_Writer(ptr, fn) pairs.
//   * Read/Write take (buf, off, n) instead of a subslice.
//   * TestTeeReader's closed-pipe case is skipped (io.Pipe is deferred: it
//     needs goroutines), and TestMultiWriterSingleChainFlatten is skipped
//     (it inspects stack depth).
//   * MultiWriter's sha1 half is replaced by two byte sinks.

import std.io
import std.errors
import std.strings

// ---- reporting -------------------------------------------------------------

let mut failures = 0

function fail(what: string) {
    failures = failures + 1
    println("FAIL " + what)
}

function q(s: string) -> string {
    return "\"" + s + "\""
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
        fail(what + " = " + q(got) + ", want " + q(want))
    }
}

function check_bytes(what: string, got: [integer], want: [integer]) {
    let same = true
    if got.length() != want.length() {
        same = false
    } else {
        let i = 0
        while i < got.length() {
            if got[i] != want[i] {
                same = false
            }
            i = i + 1
        }
    }
    if !same {
        fail(what + " = " + bytes_text(got) + ", want " + bytes_text(want))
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

function check_result(what: string, res: io_Result, want_n: integer, want_err: errors_Error) {
    check_int(what + " n", res.n, want_n)
    check_err(what, res.err, want_err)
}

function check_copy(what: string, res: io_CopyResult, want_n: integer, want_err: errors_Error) {
    check_int(what + " written", res.written, want_n)
    check_err(what, res.err, want_err)
}

// ---- byte helpers ----------------------------------------------------------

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

// ---- bytes.Buffer double ---------------------------------------------------

class buf {
    public let mutable data: [integer]
    public let mutable off: integer

    public new() {
        let d: [integer] = []
        this.data = d
        this.off = 0
    }

    public function write_from(p: [integer], o: integer, n: integer) -> integer {
        let mut k = 0
        while k < n {
            this.data.push(p[o + k])
            k = k + 1
        }
        return n
    }

    public function read_into(p: [integer], o: integer, n: integer) -> integer {
        let mut k = 0
        while k < n && this.off < this.data.length() {
            p[o + k] = this.data[this.off]
            this.off = this.off + 1
            k = k + 1
        }
        return k
    }

    public function len() -> integer {
        return this.data.length() - this.off
    }

    public function text() -> string {
        return bytes_text(this.slice_remaining())
    }

    public function slice_remaining() -> [integer] {
        let out: [integer] = []
        let i = this.off
        while i < this.data.length() {
            out.push(this.data[i])
            i = i + 1
        }
        return out
    }

    public function write_string(s: string) -> integer {
        let b = bytes_of(s)
        return this.write_from(b, 0, b.length())
    }

    // bytes.Buffer.WriteTo
    public function write_to(w: io_Writer) -> io_CopyResult {
        let rem = this.len()
        let res = w.write(this.data, this.off, rem)
        this.off = this.off + res.n
        if res.err != null {
            return io_CopyResult(res.n, res.err)
        }
        if res.n != rem {
            return io_CopyResult(res.n, io.ErrShortWrite)
        }
        return io_CopyResult(res.n, null)
    }

    // bytes.Buffer.ReadFrom
    public function read_from(r: io_Reader) -> io_CopyResult {
        let chunk = zeros(512)
        let mut total = 0
        loop {
            let res = r.read(chunk, 0, 512)
            let mut k = 0
            while k < res.n {
                this.data.push(chunk[k])
                k = k + 1
            }
            total = total + res.n
            if res.err != null {
                if res.err == io.EOF {
                    return io_CopyResult(total, null)
                }
                return io_CopyResult(total, res.err)
            }
        }
        return io_CopyResult(total, null)
    }
}

function buf_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let b = ctx as buf
    let k = b.read_into(p, o, n)
    if k == 0 && b.len() == 0 {
        return io_Result(0, io.EOF)
    }
    return io_Result(k, null)
}

function buf_write(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let b = ctx as buf
    return io_Result(b.write_from(p, o, n), null)
}

function buf_write_to(ctx: *(), w: io_Writer) -> io_CopyResult {
    let b = ctx as buf
    return b.write_to(w)
}

function buf_read_from(ctx: *(), r: io_Reader) -> io_CopyResult {
    let b = ctx as buf
    return b.read_from(r)
}

// A Buffer without ReaderFrom/WriteTo (Go's `Buffer` type in io_test.go).
function plain_reader(b: buf) -> io_Reader {
    return io_Reader(b as *(), buf_read)
}

function plain_writer(b: buf) -> io_Writer {
    return io_Writer(b as *(), buf_write)
}

// A bytes.Buffer as a Reader (implements WriterTo).
function buf_reader_to(b: buf) -> io_Reader {
    let r = io_Reader(b as *(), buf_read)
    r.has_write_to = true
    r.write_to_fn = buf_write_to
    return r
}

// A bytes.Buffer as a Writer (implements ReaderFrom).
function buf_writer_from(b: buf) -> io_Writer {
    let w = io_Writer(b as *(), buf_write)
    w.has_read_from = true
    w.read_from_fn = buf_read_from
    return w
}

// ---- strings.Reader / bytes.Reader double ----------------------------------

class bytes_reader {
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

    public function read_at_into(p: [integer], o: integer, n: integer, at: integer) -> io_Result {
        if at < 0 {
            return io_Result(0, io.ErrOffset)
        }
        let mut k = 0
        while k < n && at + k < this.data.length() {
            p[o + k] = this.data[at + k]
            k = k + 1
        }
        if k < n {
            return io_Result(k, io.EOF)
        }
        return io_Result(k, null)
    }

    // bytes.Reader.Seek
    public function seek_to(offset: integer, whence: integer) -> io_SeekResult {
        let mut abs = 0
        if whence == io.SeekStart {
            abs = offset
        } else if whence == io.SeekCurrent {
            abs = this.pos + offset
        } else if whence == io.SeekEnd {
            abs = this.data.length() + offset
        } else {
            return io_SeekResult(0, io.ErrWhence)
        }
        if abs < 0 {
            return io_SeekResult(0, io.ErrOffset)
        }
        this.pos = abs
        return io_SeekResult(abs, null)
    }
}

function br_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let r = ctx as bytes_reader
    let k = r.read_into(p, o, n)
    if k == 0 && r.pos >= r.data.length() {
        return io_Result(0, io.EOF)
    }
    return io_Result(k, null)
}

function br_read_at(ctx: *(), p: [integer], o: integer, n: integer, at: integer) -> io_Result {
    let r = ctx as bytes_reader
    return r.read_at_into(p, o, n, at)
}

function br_seek(ctx: *(), offset: integer, whence: integer) -> io_SeekResult {
    let r = ctx as bytes_reader
    return r.seek_to(offset, whence)
}

function string_reader(s: string) -> io_Reader {
    return io_Reader(bytes_reader(bytes_of(s)) as *(), br_read)
}

function bytes_reader_at(s: string) -> io_ReaderAt {
    return io_ReaderAt(bytes_reader(bytes_of(s)) as *(), br_read_at)
}

function bytes_reader_seeker(s: string) -> io_Seeker {
    return io_Seeker(bytes_reader(bytes_of(s)) as *(), br_seek)
}

// ---- os.File double (implements Reader, ReaderAt, WriterAt) ----------------

class mem_file {
    public let mutable data: [integer]
    public let mutable pos: integer

    public new() {
        let d: [integer] = []
        this.data = d
        this.pos = 0
    }

    public function read_into(p: [integer], o: integer, n: integer) -> io_Result {
        let mut k = 0
        while k < n && this.pos < this.data.length() {
            p[o + k] = this.data[this.pos]
            this.pos = this.pos + 1
            k = k + 1
        }
        if k == 0 && this.pos >= this.data.length() {
            return io_Result(0, io.EOF)
        }
        return io_Result(k, null)
    }

    public function read_at_into(p: [integer], o: integer, n: integer, at: integer) -> io_Result {
        if at < 0 {
            return io_Result(0, io.ErrOffset)
        }
        let mut k = 0
        while k < n && at + k < this.data.length() {
            p[o + k] = this.data[at + k]
            k = k + 1
        }
        if k < n {
            return io_Result(k, io.EOF)
        }
        return io_Result(k, null)
    }

    public function write_at_from(p: [integer], o: integer, n: integer, at: integer) -> io_Result {
        if at < 0 {
            return io_Result(0, io.ErrOffset)
        }
        while this.data.length() < at + n {
            this.data.push(0)
        }
        let mut k = 0
        while k < n {
            this.data[at + k] = p[o + k]
            k = k + 1
        }
        return io_Result(n, null)
    }

    public function text() -> string {
        return bytes_text(this.data)
    }
}

function mf_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let f = ctx as mem_file
    return f.read_into(p, o, n)
}

function mf_read_at(ctx: *(), p: [integer], o: integer, n: integer, at: integer) -> io_Result {
    let f = ctx as mem_file
    return f.read_at_into(p, o, n, at)
}

function mf_write_at(ctx: *(), p: [integer], o: integer, n: integer, at: integer) -> io_Result {
    let f = ctx as mem_file
    return f.write_at_from(p, o, n, at)
}

function mf_reader(f: mem_file) -> io_Reader {
    return io_Reader(f as *(), mf_read)
}

function mf_reader_at(f: mem_file) -> io_ReaderAt {
    return io_ReaderAt(f as *(), mf_read_at)
}

function mf_writer_at(f: mem_file) -> io_WriterAt {
    return io_WriterAt(f as *(), mf_write_at)
}

// ---- weird readers and writers used by the Go tests -----------------------

class zero_err_reader {
    public let mutable err: errors_Error
    public new(e: errors_Error) {
        this.err = e
    }
}

function zer_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let r = ctx as zero_err_reader
    if n > 0 {
        p[o] = 0
    }
    return io_Result(1, r.err)
}

class err_writer {
    public let mutable err: errors_Error
    public new(e: errors_Error) {
        this.err = e
    }
}

function erw_write(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let w = ctx as err_writer
    return io_Result(0, w.err)
}

class large_writer {
    public let mutable err: errors_Error
    public new(e: errors_Error) {
        this.err = e
    }
}

function lw_write(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let w = ctx as large_writer
    return io_Result(n + 1, w.err)
}

class wanted_and_err_reader {
    public new() {
    }
}

function waer_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    return io_Result(n, errors_Error("wantedAndErrReader error"))
}

class data_err_buf {
    public let mutable b: buf
    public let mutable err: errors_Error
    public new(e: errors_Error) {
        this.b = buf()
        this.err = e
    }
}

function deb_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let d = ctx as data_err_buf
    let k = d.b.read_into(p, o, n)
    let mut e: errors_Error = null
    if k == 0 && d.b.len() == 0 {
        e = io.EOF
    }
    if k > 0 && d.b.len() == 0 && e == null {
        e = d.err
    }
    return io_Result(k, e)
}

function deb_write(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let d = ctx as data_err_buf
    return io_Result(d.b.write_from(p, o, n), null)
}

function deb_write_string(ctx: *(), s: string) -> io_Result {
    let d = ctx as data_err_buf
    let b = bytes_of(s)
    return io_Result(d.b.write_from(b, 0, b.length()), null)
}

// A bytes.Buffer whose WriteTo records that it ran (Go's writeToChecker).
class wt_checker {
    public let mutable b: buf
    public let mutable called: boolean
    public new() {
        this.b = buf()
        this.called = false
    }
}

function wtc_write_to(ctx: *(), w: io_Writer) -> io_CopyResult {
    let ck = ctx as wt_checker
    ck.called = true
    return ck.b.write_to(w)
}

function wtc_read(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let ck = ctx as wt_checker
    return buf_read(ck.b as *(), p, o, n)
}

// A writer that reports WriteString calls (Go's writeStringChecker).
class ws_checker {
    public let mutable called: boolean
    public new() {
        this.called = false
    }
}

function wsc_write(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    return io_Result(n, null)
}

function wsc_write_string(ctx: *(), s: string) -> io_Result {
    let ck = ctx as ws_checker
    ck.called = true
    return io_Result(string_length(s), null)
}

// ---- TestCopy family -------------------------------------------------------

function test_copy() {
    let rb = buf()
    let wb = buf()
    rb.write_string("hello, world.")
    let res = io.copy(plain_writer(wb), plain_reader(rb))
    check_copy("Copy", res, 13, null)
    check_text("Copy dst", wb.text(), "hello, world.")
}

function test_copy_negative() {
    let rb = buf()
    let wb = buf()
    rb.write_string("hello")
    let res1 = io.copy(plain_writer(wb), io.limit_reader(plain_reader(rb), 0 - 1))
    check_copy("Copy negative N", res1, 0, null)
    check_text("Copy negative dst", wb.text(), "")

    let res2 = io.copy_n(plain_writer(wb), plain_reader(rb), 0 - 1)
    check_copy("CopyN negative", res2, 0, null)
    check_text("CopyN negative dst", wb.text(), "")
}

function test_copy_buffer() {
    let rb = buf()
    let wb = buf()
    rb.write_string("hello, world.")
    let tiny = zeros(1)
    let res = io.copy_buffer(plain_writer(wb), plain_reader(rb), tiny)
    check_copy("CopyBuffer", res, 13, null)
    check_text("CopyBuffer dst", wb.text(), "hello, world.")

    let rb2 = buf()
    let wb2 = buf()
    rb2.write_string("hello, world.")
    let none: [integer] = []
    let res2 = io.copy_buffer(plain_writer(wb2), plain_reader(rb2), none)
    check_copy("CopyBuffer nil", res2, 13, null)
    check_text("CopyBuffer nil dst", wb2.text(), "hello, world.")
}

function test_copy_callouts() {
    // ReadFrom: dst is a bytes.Buffer.
    let rb = buf()
    let wb = buf()
    rb.write_string("hello, world.")
    let res = io.copy(buf_writer_from(wb), plain_reader(rb))
    check_copy("Copy ReadFrom", res, 13, null)
    check_text("Copy ReadFrom dst", wb.text(), "hello, world.")

    // WriteTo: src is a bytes.Buffer.
    let rb2 = buf()
    let wb2 = buf()
    rb2.write_string("hello, world.")
    let res2 = io.copy(plain_writer(wb2), buf_reader_to(rb2))
    check_copy("Copy WriteTo", res2, 13, null)
    check_text("Copy WriteTo dst", wb2.text(), "hello, world.")

    // Priority: WriterTo wins over ReadFrom.
    let checker = wt_checker()
    checker.b.write_string("hello, world.")
    let wb3 = buf()
    let r = io_Reader(checker as *(), wtc_read)
    r.has_write_to = true
    r.write_to_fn = wtc_write_to
    let res3 = io.copy(buf_writer_from(wb3), r)
    check_copy("Copy priority", res3, 13, null)
    check_text("Copy priority dst", wb3.text(), "hello, world.")
    if !checker.called {
        fail("Copy did not prioritize WriteTo over ReadFrom")
    }
}

function test_copy_read_err_write_err() {
    let read_err = errors_Error("readError")
    let write_err = errors_Error("writeError")
    let r = zero_err_reader(read_err)
    let w = err_writer(write_err)
    let res = io.copy(io_Writer(w as *(), erw_write), io_Reader(r as *(), zer_read))
    check_copy("Copy(zeroErrReader, errWriter)", res, 0, write_err)
}

function test_copy_n() {
    let rb = buf()
    let wb = buf()
    rb.write_string("hello, world.")
    let res = io.copy_n(plain_writer(wb), plain_reader(rb), 5)
    check_copy("CopyN", res, 5, null)
    check_text("CopyN dst", wb.text(), "hello")
}

function test_copy_n_eof() {
    // Same results with and without ReadFrom on the destination.
    let b1 = buf()
    let res1 = io.copy_n(plain_writer(b1), string_reader("foo"), 3)
    check_copy("CopyN(noReadFrom, foo, 3)", res1, 3, null)

    let b2 = buf()
    let res2 = io.copy_n(plain_writer(b2), string_reader("foo"), 4)
    check_copy("CopyN(noReadFrom, foo, 4)", res2, 3, io.EOF)

    let b3 = buf()
    let res3 = io.copy_n(buf_writer_from(b3), string_reader("foo"), 3)
    check_copy("CopyN(bytes.Buffer, foo, 3)", res3, 3, null)

    let b4 = buf()
    let res4 = io.copy_n(buf_writer_from(b4), string_reader("foo"), 4)
    check_copy("CopyN(bytes.Buffer, foo, 4)", res4, 3, io.EOF)

    let b5 = buf()
    let w5 = wanted_and_err_reader()
    let res5 = io.copy_n(buf_writer_from(b5), io_Reader(w5 as *(), waer_read), 5)
    check_copy("CopyN(bytes.Buffer, wantedAndErrReader, 5)", res5, 5, null)

    let b6 = buf()
    let w6 = wanted_and_err_reader()
    let res6 = io.copy_n(plain_writer(b6), io_Reader(w6 as *(), waer_read), 5)
    check_copy("CopyN(noReadFrom, wantedAndErrReader, 5)", res6, 5, null)
}

// ---- TestCopyLargeWriter ---------------------------------------------------

function test_copy_large_writer() {
    let rb = buf()
    rb.write_string("hello, world.")
    let w1 = large_writer(null)
    let res1 = io.copy(io_Writer(w1 as *(), lw_write), plain_reader(rb))
    check_err("Copy(largeWriter)", res1.err, io.ErrInvalidWrite)

    let rb2 = buf()
    rb2.write_string("hello, world.")
    let want = errors_Error("largeWriterError")
    let w2 = large_writer(want)
    let res2 = io.copy(io_Writer(w2 as *(), lw_write), plain_reader(rb2))
    check_err("Copy(largeWriter with err)", res2.err, want)
}

// ---- TestReadAtLeast -------------------------------------------------------

function read_at_least_suite(mk_read: io_Reader, mk_write: io_Writer, final_want: errors_Error) {
    let two = zeros(2)
    let res0 = io.write_string(mk_write, "0123")
    check_int("ReadAtLeast setup write", res0.n, 4)

    let res1 = io.read_at_least(mk_read, two, 0, 2, 2)
    check_result("ReadAtLeast(2)", res1, 2, null)

    let res2 = io.read_at_least(mk_read, two, 0, 2, 4)
    check_result("ReadAtLeast(short)", res2, 0, io.ErrShortBuffer)

    let res3 = io.read_at_least(mk_read, two, 0, 2, 1)
    check_result("ReadAtLeast(1)", res3, 2, null)

    let res4 = io.read_at_least(mk_read, two, 0, 2, 2)
    check_result("ReadAtLeast(eof)", res4, 0, io.EOF)

    let res5 = io.write_string(mk_write, "4")
    check_int("ReadAtLeast second write", res5.n, 1)

    let res6 = io.read_at_least(mk_read, two, 0, 2, 2)
    check_result("ReadAtLeast(unexpected eof)", res6, 1, final_want)
}

function test_read_at_least() {
    let plain = buf()
    read_at_least_suite(plain_reader(plain), plain_writer(plain), io.ErrUnexpectedEOF)

    let at_eof = data_err_buf(io.EOF)
    read_at_least_suite(io_Reader(at_eof as *(), deb_read),
        io_Writer(at_eof as *(), deb_write), io.ErrUnexpectedEOF)

    let fake = errors_Error("fake error")
    let at_err = data_err_buf(fake)
    read_at_least_suite(io_Reader(at_err as *(), deb_read),
        io_Writer(at_err as *(), deb_write), fake)
}

// ---- TestTeeReader ---------------------------------------------------------

function test_tee_reader() {
    let src = "hello, world"
    let dst = zeros(12)
    let rb = string_reader(src)
    let wb = buf()
    let r = io.tee_reader(rb, plain_writer(wb))

    let res = io.read_full(r, dst, 0, 12)
    check_result("TeeReader ReadFull", res, 12, null)
    check_bytes("TeeReader read bytes", dst, bytes_of(src))
    check_bytes("TeeReader written bytes", wb.slice_remaining(), bytes_of(src))

    let again = io.read_full(r, dst, 0, 12)
    check_result("TeeReader at EOF", again, 0, io.EOF)
}

// ---- TestSectionReader -----------------------------------------------------

function test_section_reader_read_at() {
    let dat = "a long sample data, 1234567890"
    let n = string_length(dat)

    // data, off, sec_n, bufLen, at, exp_len, want_err
    let r = string_reader(dat)
    let sr0 = io.new_section_reader(bytes_reader_at(""), 0, 10)
    let buf0 = zeros(2)
    let res0 = sr0.read_at(buf0, 0, 2, 0)
    check_result("SectionReader.ReadAt empty", res0, 0, io.EOF)

    let sr1 = io.new_section_reader(bytes_reader_at(dat), 0, n)
    let buf1: [integer] = []
    let res1 = sr1.read_at(buf1, 0, 0, 0)
    check_result("SectionReader.ReadAt zero buf", res1, 0, null)

    let sr2 = io.new_section_reader(bytes_reader_at(dat), n, 1)
    let buf2 = zeros(1)
    let res2 = sr2.read_at(buf2, 0, 1, 0)
    check_result("SectionReader.ReadAt at end", res2, 0, io.EOF)

    let sr3 = io.new_section_reader(bytes_reader_at(dat), 0, n + 2)
    let buf3 = zeros(n)
    let res3 = sr3.read_at(buf3, 0, n, 0)
    check_result("SectionReader.ReadAt whole", res3, n, null)
    check_bytes("SectionReader.ReadAt whole bytes", buf3, bytes_of(dat))

    let sr4 = io.new_section_reader(bytes_reader_at(dat), 0, n)
    let buf4 = zeros(n / 2)
    let res4 = sr4.read_at(buf4, 0, n / 2, 0)
    check_result("SectionReader.ReadAt half", res4, n / 2, null)
    check_bytes("SectionReader.ReadAt half bytes", buf4, bytes_of(dat.substring(0, n / 2)))

    let sr5 = io.new_section_reader(bytes_reader_at(dat), 0, n)
    let buf5 = zeros(n / 2)
    let res5 = sr5.read_at(buf5, 0, n / 2, 2)
    check_result("SectionReader.ReadAt at 2", res5, n / 2, null)
    check_bytes("SectionReader.ReadAt at 2 bytes", buf5, bytes_of(dat.substring(2, 2 + n / 2)))

    let sr6 = io.new_section_reader(bytes_reader_at(dat), 3, n)
    let buf6 = zeros(n / 2)
    let res6 = sr6.read_at(buf6, 0, n / 2, 2)
    check_result("SectionReader.ReadAt off 3", res6, n / 2, null)
    check_bytes("SectionReader.ReadAt off 3 bytes", buf6, bytes_of(dat.substring(5, 5 + n / 2)))

    let sr7 = io.new_section_reader(bytes_reader_at(dat), 3, n / 2)
    let buf7 = zeros(n / 2 - 2)
    let res7 = sr7.read_at(buf7, 0, n / 2 - 2, 2)
    check_result("SectionReader.ReadAt clipped", res7, n / 2 - 2, null)
    check_bytes("SectionReader.ReadAt clipped bytes", buf7, bytes_of(dat.substring(5, 5 + n / 2 - 2)))

    let sr8 = io.new_section_reader(bytes_reader_at(dat), 3, n / 2)
    let buf8 = zeros(n / 2 + 2)
    let res8 = sr8.read_at(buf8, 0, n / 2 + 2, 2)
    check_result("SectionReader.ReadAt truncated", res8, n / 2 - 2, io.EOF)

    let sr9 = io.new_section_reader(bytes_reader_at(dat), 0, 0)
    let buf9: [integer] = []
    let res9 = sr9.read_at(buf9, 0, 0, 0 - 1)
    check_result("SectionReader.ReadAt negative", res9, 0, io.EOF)

    let sr10 = io.new_section_reader(bytes_reader_at(dat), 0, 0)
    let buf10: [integer] = []
    let res10 = sr10.read_at(buf10, 0, 0, 1)
    check_result("SectionReader.ReadAt beyond zero", res10, 0, io.EOF)

    // Outer reports the reader and the original offsets.
    let base = bytes_reader_at(dat)
    let sr11 = io.new_section_reader(base, 3, n / 2)
    let outer = sr11.outer()
    let same = false
    if outer.reader == base {
        same = true
    }
    if !same {
        fail("SectionReader.Outer reader identity")
    }
    check_int("SectionReader.Outer off", outer.off, 3)
    check_int("SectionReader.Outer n", outer.n, n / 2)
}

function test_section_reader_seek() {
    let br = bytes_reader(bytes_of("foo"))
    let br_api = io_Seeker(br as *(), br_seek)
    let sr = io.new_section_reader(bytes_reader_at("foo"), 0, 3)
    let mut whence = 0
    while whence <= 2 {
        let mut offset = 0 - 3
        while offset <= 4 {
            let want = br_api.seek(offset, whence)
            let got = sr.seek(offset, whence)
            let same_err = false
            if want.err == null {
                if got.err == null {
                    same_err = true
                }
            } else {
                if got.err != null {
                    same_err = true
                }
            }
            if !same_err || want.pos != got.pos {
                fail("SectionReader.Seek when " + whence + " off " + offset + ": got " + got.pos + " want " + want.pos)
            }
            offset = offset + 1
        }
        whence = whence + 1
    }

    // Seeking past the end and then reading gives EOF.
    let res = sr.seek(100, io.SeekStart)
    check_err("SectionReader.Seek(100)", res.err, null)
    check_int("SectionReader.Seek(100) pos", res.pos, 100)
    let buf = zeros(10)
    let rr = sr.read(buf, 0, 10)
    check_result("SectionReader.Read after seek", rr, 0, io.EOF)
}

function test_section_reader_size() {
    let dat = "a long sample data, 1234567890"
    let s1 = io.new_section_reader(bytes_reader_at(dat), 0, string_length(dat))
    check_int("SectionReader.Size(dat)", s1.size(), 30)
    let s2 = io.new_section_reader(bytes_reader_at(""), 0, 0)
    check_int("SectionReader.Size(empty)", s2.size(), 0)
}

function test_section_reader_max() {
    let maxint64 = 9223372036854775807
    let base = bytes_reader_at("abcdef")
    let sr = io.new_section_reader(base, 3, maxint64)
    let buf = zeros(3)
    let r1 = sr.read(buf, 0, 3)
    check_result("SectionReader.Max first read", r1, 3, null)
    let r2 = sr.read(buf, 0, 3)
    check_result("SectionReader.Max second read", r2, 0, io.EOF)
    let outer = sr.outer()
    check_int("SectionReader.Max outer off", outer.off, 3)
    check_int("SectionReader.Max outer n", outer.n, maxint64)
}

// ---- NopCloser -------------------------------------------------------------

function test_nop_closer() {
    // Reader without WriterTo: no forwarding.
    let plain = string_reader("x")
    let nc1 = io.nop_closer(plain)
    if nc1.has_write_to {
        fail("NopCloser forwarded WriterTo for a plain Reader")
    }
    let e1 = nc1.close()
    check_err("NopCloser.Close", e1, null)

    // Reader with WriterTo: forwarding.
    let b = buf()
    b.write_string("x")
    let nc2 = io.nop_closer(buf_reader_to(b))
    if !nc2.has_write_to {
        fail("NopCloser did not forward WriterTo")
    }
}

// ---- OffsetWriter ----------------------------------------------------------

function test_offset_writer_seek() {
    let f = mem_file()
    let w = io.new_offset_writer(mf_writer_at(f), 0)

    // Invalid whence values.
    let bad: [integer] = [0 - 3, 0 - 2, 0 - 1, 3, 4, 5]
    let mut i = 0
    while i < bad.length() {
        let res = w.seek(0, bad[i])
        check_int("OffsetWriter.Seek bad whence pos", res.pos, 0)
        check_err("OffsetWriter.Seek bad whence", res.err, io.ErrWhence)
        i = i + 1
    }

    // Negative offsets under Start and Current.
    let mut wh = 0
    while wh <= 1 {
        let mut offset = 0 - 3
        while offset < 0 {
            let res = w.seek(offset, wh)
            check_int("OffsetWriter.Seek negative pos", res.pos, 0)
            check_err("OffsetWriter.Seek negative", res.err, io.ErrOffset)
            offset = offset + 1
        }
        wh = wh + 1
    }

    // Normal sequence.
    let offs: [integer] = [1, 2, 3, 1, 2, 3]
    let whs: [integer] = [0, 0, 0, 1, 1, 1]
    let wants: [integer] = [1, 2, 3, 4, 6, 9]
    let mut k = 0
    while k < 6 {
        let res = w.seek(offs[k], whs[k])
        check_err("OffsetWriter.Seek normal", res.err, null)
        check_int("OffsetWriter.Seek normal pos", res.pos, wants[k])
        k = k + 1
    }
}

function test_offset_writer_write_at() {
    let content = "0123456789ABCDEF"
    let bytes = bytes_of(content)
    let content_size = bytes.length()

    let mut off = 0
    while off < 2 {
        let mut at = 0
        while at < 2 {
            let f = mem_file()
            let w = io.new_offset_writer(mf_writer_at(f), off)
            let mut write_n = 0
            let mut step = 0
            while step < content_size {
                let one: [integer] = [bytes[step]]
                let res = w.write_at(one, 0, 1, at + step)
                write_n = write_n + res.n
                step = step + 1
            }
            let want = zeros(content_size + 1)
            let rr = f.read_at_into(want, 0, content_size + 1, off + at)
            check_err("OffsetWriter.WriteAt read", rr.err, io.EOF)
            check_int("OffsetWriter.WriteAt written", write_n, content_size)
            check_int("OffsetWriter.WriteAt readN", rr.n, content_size)
            let got: [integer] = []
            let mut i = 0
            while i < content_size {
                got.push(want[i])
                i = i + 1
            }
            check_bytes("OffsetWriter.WriteAt content", got, bytes)
            at = at + 1
        }
        off = off + 1
    }
}

function test_offset_writer_write() {
    let content = "0123456789ABCDEF"
    let bytes = bytes_of(content)
    let size = bytes.length()

    // Write directly (off 0, at 0).
    let f1 = mem_file()
    let w1 = io.new_offset_writer(mf_writer_at(f1), 0)
    let mut i = 0
    while i < size {
        let one: [integer] = [bytes[i]]
        let res = w1.write(one, 0, 1)
        check_err("OffsetWriter.Write", res.err, null)
        check_int("OffsetWriter.Write n", res.n, 1)
        i = i + 1
    }
    let buf1 = zeros(size + 1)
    let rr1 = f1.read_at_into(buf1, 0, size + 1, 0)
    check_err("OffsetWriter.Write read", rr1.err, io.EOF)
    let got1: [integer] = []
    let mut k = 0
    while k < size {
        got1.push(buf1[k])
        k = k + 1
    }
    check_bytes("OffsetWriter.Write content", got1, bytes)

    // Copy -> Write: copy the whole file into a second OffsetWriter.
    let f2 = mem_file()
    let w2 = io.new_offset_writer(mf_writer_at(f2), 0)
    let res2 = io.copy(w2_reader(w2), mf_reader(f1))
    check_copy("OffsetWriter.Copy", res2, size, null)
    check_text("OffsetWriter.Copy content", f2.text(), content)
}

// OffsetWriter is also a Writer; io.copy needs it as one.
function w2_reader(w: io_OffsetWriter) -> io_Writer {
    return io_Writer(w as *(), offset_write_adapter)
}

function offset_write_adapter(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let w = ctx as io_OffsetWriter
    return w.write(p, o, n)
}

function test_write_at_prior_to_base() {
    let f = mem_file()
    let w = io.new_offset_writer(mf_writer_at(f), 10)
    let hello = bytes_of("hello")
    let res = w.write_at(hello, 0, 5, 0 - 1)
    let is_null = false
    if res.err == null {
        is_null = true
    }
    if is_null {
        fail("OffsetWriter.WriteAt prior to base returned nil error")
    }
}

// ---- MultiReader -----------------------------------------------------------

function multi_reader_scenario(read_sizes: [integer], wants: [string], final_err: errors_Error) {
    let r1 = string_reader("foo ")
    let r2 = string_reader("")
    let r3 = string_reader("bar")
    let list: [io_Reader] = []
    list.push(r1)
    list.push(r2)
    list.push(r3)
    let mr = io.multi_reader(list)
    let buf = zeros(20)
    let mut i = 0
    while i < read_sizes.length() {
        let res = mr.read(buf, 0, read_sizes[i])
        let got: [integer] = []
        let mut k = 0
        while k < res.n {
            got.push(buf[k])
            k = k + 1
        }
        check_text("MultiReader read " + i, bytes_text(got), wants[i])
        i = i + 1
    }
    let last = mr.read(buf, 0, 5)
    check_result("MultiReader final read", last, 0, final_err)
}

function test_multi_reader() {
    let s1: [integer] = [2, 5, 5, 5]
    let w1: [string] = ["fo", "o ", "bar", ""]
    multi_reader_scenario(s1, w1, io.EOF)

    let s2: [integer] = [4, 1, 3, 1]
    let w2: [string] = ["foo ", "b", "ar", ""]
    multi_reader_scenario(s2, w2, io.EOF)
}

function test_multi_reader_writer_to() {
    // Nested MultiReader: flattening is by construction, not type assertion.
    let inner_list: [io_Reader] = []
    inner_list.push(string_reader(""))
    inner_list.push(string_reader("bar"))
    let inner = io.multi_reader(inner_list)
    let list: [io_Reader] = []
    list.push(string_reader("foo "))
    list.push(inner)
    let mr = io.multi_reader(list)
    if !mr.has_write_to {
        fail("MultiReader does not implement WriterTo")
    }
    let sink = buf()
    let wt = mr.write_to_fn
    let res = wt(mr.ctx, plain_writer(sink))
    check_int("MultiReader.WriteTo n", res.written, 7)
    check_err("MultiReader.WriteTo", res.err, null)
    check_text("MultiReader.WriteTo content", sink.text(), "foo bar")
}

function test_multi_reader_copy() {
    // The input slice is copied: mutating it afterwards has no effect.
    let slice: [io_Reader] = []
    slice.push(string_reader("hello world"))
    let r = io.multi_reader(slice)
    slice[0] = null
    let res = io.read_all(r)
    check_err("MultiReader copy", res.err, null)
    check_text("MultiReader copy data", bytes_text(res.value), "hello world")
}

// ---- MultiWriter -----------------------------------------------------------

function test_multi_writer() {
    let s1 = buf()
    let s2 = buf()
    let list: [io_Writer] = []
    list.push(plain_writer(s1))
    list.push(plain_writer(s2))
    let mw = io.multi_writer(list)
    let source = "My input text."
    let res = io.copy(mw, string_reader(source))
    check_copy("MultiWriter Copy", res, 14, null)
    check_text("MultiWriter sink1", s1.text(), source)
    check_text("MultiWriter sink2", s2.text(), source)
}

function test_multi_writer_string() {
    let ck = ws_checker()
    let w = io_Writer(ck as *(), wsc_write)
    w.has_string_writer = true
    w.string_write_fn = wsc_write_string
    let s1 = buf()
    let list: [io_Writer] = []
    list.push(w)
    list.push(plain_writer(s1))
    let mw = io.multi_writer(list)
    let res = io.write_string(mw, "foo")
    check_int("MultiWriter.WriteString n", res.n, 3)
    check_err("MultiWriter.WriteString", res.err, null)
    if !ck.called {
        fail("MultiWriter did not call WriteString on the StringWriter")
    }
    check_text("MultiWriter.WriteString sink", s1.text(), "foo")
}

function test_multi_writer_error() {
    // f1 accepts half and reports ErrShortWrite; f2 must not be called.
    let half = half_writer()
    let track = track_writer()
    let list: [io_Writer] = []
    list.push(io_Writer(half as *(), hw_write))
    list.push(io_Writer(track as *(), tw_write))
    let mw = io.multi_writer(list)
    let buf = zeros(100)
    let res = mw.write(buf, 0, 100)
    check_int("MultiWriter error n", res.n, 50)
    check_err("MultiWriter error", res.err, io.ErrShortWrite)
    if track.called {
        fail("MultiWriter called the second writer after an error")
    }
}

class half_writer {
    public new() {
    }
}

function hw_write(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    return io_Result(n / 2, io.ErrShortWrite)
}

class track_writer {
    public let mutable called: boolean
    public new() {
        this.called = false
    }
}

function tw_write(ctx: *(), p: [integer], o: integer, n: integer) -> io_Result {
    let t = ctx as track_writer
    t.called = true
    return io_Result(n, null)
}

function test_multi_writer_copy() {
    let slice: [io_Writer] = []
    let sink = buf()
    slice.push(plain_writer(sink))
    let w = io.multi_writer(slice)
    slice[0] = null
    let b = bytes_of("hello world")
    let res = w.write(b, 0, b.length())
    check_int("MultiWriter copy n", res.n, 11)
    check_err("MultiWriter copy", res.err, null)
    check_text("MultiWriter copy content", sink.text(), "hello world")
}

// ---- Discard ---------------------------------------------------------------

function test_discard() {
    let b = bytes_of("discarded")
    let res = io.Discard.write(b, 0, b.length())
    check_int("Discard.Write n", res.n, 9)
    check_err("Discard.Write", res.err, null)

    let ws = io.write_string(io.Discard, "ninebytes")
    check_int("Discard.WriteString n", ws.n, 9)
    check_err("Discard.WriteString", ws.err, null)

    let rf = io.Discard.read_from(string_reader("abcdef"))
    check_int("Discard.ReadFrom n", rf.written, 6)
    check_err("Discard.ReadFrom", rf.err, null)
}

// ---- main ------------------------------------------------------------------

function main() -> integer {
    test_copy()
    println("copy ok")
    test_copy_negative()
    println("copy-negative ok")
    test_copy_buffer()
    println("copy-buffer ok")
    test_copy_callouts()
    println("copy-callouts ok")
    test_copy_read_err_write_err()
    println("copy-readerr-writeerr ok")
    test_copy_n()
    println("copy-n ok")
    test_copy_n_eof()
    println("copy-n-eof ok")
    test_copy_large_writer()
    println("copy-large-writer ok")
    test_read_at_least()
    println("read-at-least ok")
    test_tee_reader()
    println("tee-reader ok")
    test_section_reader_read_at()
    println("section-readat ok")
    test_section_reader_seek()
    println("section-seek ok")
    test_section_reader_size()
    println("section-size ok")
    test_section_reader_max()
    println("section-max ok")
    test_nop_closer()
    println("nop-closer ok")
    test_offset_writer_seek()
    println("offset-seek ok")
    test_offset_writer_write_at()
    println("offset-writeat ok")
    test_offset_writer_write()
    println("offset-write ok")
    test_write_at_prior_to_base()
    println("write-at-prior-to-base ok")
    test_multi_reader()
    println("multi-reader ok")
    test_multi_reader_writer_to()
    println("multi-reader-writeto ok")
    test_multi_reader_copy()
    println("multi-reader-copy ok")
    test_multi_writer()
    println("multi-writer ok")
    test_multi_writer_string()
    println("multi-writer-string ok")
    test_multi_writer_error()
    println("multi-writer-error ok")
    test_multi_writer_copy()
    println("multi-writer-copy ok")
    test_discard()
    println("discard ok")
    println("failures=" + failures)
    0
}
