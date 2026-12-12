module std.io

import std.errors
import std.strings

// Package io provides basic interfaces to I/O primitives.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/io/io.go, src/io/multi.go, src/io/export_test.go, src/io/pipe.go
// API map:
//   SeekStart, SeekCurrent, SeekEnd      -> io.SeekStart, io.SeekCurrent, io.SeekEnd
//   EOF                                  -> io.EOF
//   ErrShortWrite, ErrShortBuffer,
//   ErrUnexpectedEOF, ErrNoProgress      -> same spellings
//   ErrInvalidWrite, ErrWhence, ErrOffset (export_test.go) -> same spellings
//   Discard                              -> io.Discard
//   Reader        Read                   -> class io_Reader        .read(buf, off, n)
//   Writer        Write                  -> class io_Writer        .write(buf, off, n)
//   Closer        Close                  -> class io_Closer        .close()
//   Seeker        Seek                   -> class io_Seeker        .seek(offset, whence)
//   ReaderAt      ReadAt                 -> class io_ReaderAt      .read_at(buf, off, n, at)
//   WriterAt      WriteAt                -> class io_WriterAt      .write_at(buf, off, n, at)
//   ByteReader    ReadByte               -> class io_ByteReader    .read_byte()
//   ByteWriter    WriteByte              -> class io_ByteWriter    .write_byte(c)
//   StringWriter  WriteString            -> io_Writer.write_string / io.write_string
//   ReaderFrom, WriterTo                 -> fields io_Writer.read_from,
//                                           io_Reader.write_to (checked by Copy)
//   ReadWriter                           -> class io_ReadWriter
//   WriteString                          -> io.write_string
//   ReadAtLeast                          -> io.read_at_least
//   ReadFull                             -> io.read_full
//   Copy                                 -> io.copy
//   CopyN                                -> io.copy_n
//   CopyBuffer                           -> io.copy_buffer
//   LimitReader, LimitedReader           -> io.limit_reader, class io_LimitedReader
//   NewSectionReader, SectionReader      -> io.new_section_reader, class io_SectionReader
//   NewOffsetWriter, OffsetWriter        -> io.new_offset_writer, class io_OffsetWriter
//   TeeReader                            -> io.tee_reader
//   NopCloser                            -> io.nop_closer
//   ReadAll                              -> io.read_all
//   MultiReader                          -> io.multi_reader
//   MultiWriter                          -> io.multi_writer
//   ReadCloser, WriteCloser,
//   ReadWriteCloser, ReadSeeker,
//   ReadSeekCloser, WriteSeeker,
//   ReadWriteSeeker, ByteScanner,
//   RuneReader, RuneScanner              -> deferred (see the deviations below)
//   Pipe, PipeReader, PipeWriter         -> deferred (needs concurrency)
//
// Deviations:
//   * X has no traits.  Every Go interface is a class holding the receiver as
//     a `ctx: *()` plus the function implementing the method; the method
//     itself casts `ctx` back to its concrete class.  Constructing a Reader
//     therefore takes the object and the function:
//         io.Reader(b as *(), buf_read)
//     Exactly like a Go interface value, this is a (type, data) pair, and
//     `ctx` plus one function per method stands in for the itab.
//   * Go's `[]byte` becomes `[integer]` (byte values 0..255) and there is no
//     slicing in xllvm, so I/O methods take an explicit window
//     `(buf, off, n)` instead of `p[n:]`.  Read/Write touch `n` bytes of
//     `buf` starting at `off`.
//   * Go's (T, error) multi-returns become result classes: io_Result,
//     io_SeekResult, io_CopyResult, io_BytesResult, io_ByteResult,
//     io_OuterResult.  `err` is null on success.
//   * Errors are std.errors.errors_Error values.  Sentinels compare by
//     identity with `==`, exactly like Go's `err == io.EOF` tests.
//   * ReaderFrom / WriterTo are represented by fields on io_Writer /
//     io_Reader (`has_read_from`, `has_write_to`).  CopyBuffer consults
//     WriterTo first and ReaderFrom second, matching Go's priority.  A
//     *nested* MultiReader/bytes.Buffer is flattened by construction, not by a
//     run-time type assertion, so the flattening and buffer-reuse
//     optimizations of Go are absent (the observable byte stream is
//     identical).
//   * The composite interfaces listed as deferred are compositions of the
//     interfaces above.  Phase 1 has no function that consumes them, so
//     callers pass the component interfaces; a caller that needs one composes
//     it locally.  They are recorded in DEFERRED.md.
//   * Pipe is deferred: Go's Pipe blocks a writer until a reader drains it,
//     which needs goroutines that this toolchain does not have.  A
//     single-threaded pipe would change Read/Write blocking semantics.
//   * ByteScanner and the rune-level interfaces are deferred: they need an
//     unread buffer / rune decoder that only bufio uses, and bufio is a later
//     Wave-B package.
//   * Go panics on a non-nil empty buffer in CopyBuffer.  xllvm has no panic,
//     so a zero-length buffer means "allocate", the same as nil.

// ---- sentinels and constants ----------------------------------------------

/// Seek whence values.
export let io_SeekStart: integer = 0
export let io_SeekCurrent: integer = 1
export let io_SeekEnd: integer = 2

/// EOF is the error returned by Read when no more input is available.
export let io_EOF = errors_Error("EOF")

/// ErrShortWrite means that a write accepted fewer bytes than requested
/// but failed to return an explicit error.
export let io_ErrShortWrite = errors_Error("short write")

/// errInvalidWrite means that a write returned an impossible count
/// (exported as ErrInvalidWrite by Go's export_test.go).
export let io_ErrInvalidWrite = errors_Error("invalid write result")

/// ErrShortBuffer means that a read required a longer buffer than was provided.
export let io_ErrShortBuffer = errors_Error("short buffer")

/// ErrUnexpectedEOF means that EOF was encountered in the middle of reading
/// a fixed-size block or data structure.
export let io_ErrUnexpectedEOF = errors_Error("unexpected EOF")

/// ErrNoProgress is returned by some clients of a Reader when many calls to
/// Read have failed to return any data or error.
export let io_ErrNoProgress = errors_Error("multiple Read calls return no data or error")

/// Seek errors (exported as ErrWhence / ErrOffset by Go's export_test.go).
export let io_ErrWhence = errors_Error("Seek: invalid whence")
export let io_ErrOffset = errors_Error("Seek: invalid offset")

// ---- result classes --------------------------------------------------------

/// io_Result is Go's (n int, err error) pair from Read and Write.
export class io_Result {
    public let mutable n: integer
    public let mutable err: errors_Error
    public new(n: integer, err: errors_Error) {
        this.n = n
        this.err = err
    }
}

/// io_SeekResult is Go's (offset int64, err error) pair from Seek.
export class io_SeekResult {
    public let mutable pos: integer
    public let mutable err: errors_Error
    public new(pos: integer, err: errors_Error) {
        this.pos = pos
        this.err = err
    }
}

/// io_CopyResult is Go's (written int64, err error) pair from Copy.
export class io_CopyResult {
    public let mutable written: integer
    public let mutable err: errors_Error
    public new(written: integer, err: errors_Error) {
        this.written = written
        this.err = err
    }
}

/// io_BytesResult is Go's (p []byte, err error) pair from ReadAll.
export class io_BytesResult {
    public let mutable value: [integer]
    public let mutable err: errors_Error
    public new(value: [integer], err: errors_Error) {
        this.value = value
        this.err = err
    }
}

/// io_ByteResult is Go's (c byte, err error) pair from ReadByte.
export class io_ByteResult {
    public let mutable value: integer
    public let mutable err: errors_Error
    public new(value: integer, err: errors_Error) {
        this.value = value
        this.err = err
    }
}

/// io_OuterResult is SectionReader.Outer's (r ReaderAt, off, n) triple.
export class io_OuterResult {
    public let mutable reader: io_ReaderAt
    public let mutable off: integer
    public let mutable n: integer
    public new(reader: io_ReaderAt, off: integer, n: integer) {
        this.reader = reader
        this.off = off
        this.n = n
    }
}

// ---- Reader ----------------------------------------------------------------

/// Reader is the interface that wraps the basic Read method.
///
/// Read reads up to n bytes into buf[off:off+n].  It returns the number of
/// bytes read (0 <= n <= count) and any error encountered.
export class io_Reader {
    /// The concrete receiver, cast back inside the read function.
    public let mutable ctx: *()
    /// Implements Read: (ctx, buf, off, n) -> (n, err).
    public let mutable read_fn: (*(), [integer], integer, integer) -> io_Result
    /// True when the receiver implements WriterTo (used by Copy).
    public let mutable has_write_to: boolean
    /// Implements WriteTo: (ctx, dst) -> (n, err).
    public let mutable write_to_fn: (*(), io_Writer) -> io_CopyResult

    public new(ctx: *(), read_fn: (*(), [integer], integer, integer) -> io_Result) {
        this.ctx = ctx
        this.read_fn = read_fn
        this.has_write_to = false
        this.write_to_fn = null
    }

    /// Read reads up to n bytes into buf[off:off+n].
    public function read(buf: [integer], off: integer, n: integer) -> io_Result {
        let g = this.read_fn
        return g(this.ctx, buf, off, n)
    }

    /// WriteTo writes the reader's data to w (Go's WriterTo).
    public function write_to(w: io_Writer) -> io_CopyResult {
        if !this.has_write_to {
            return io_CopyResult(0, null)
        }
        let g = this.write_to_fn
        return g(this.ctx, w)
    }
}

// ---- Writer ----------------------------------------------------------------

/// Writer is the interface that wraps the basic Write method.
///
/// Write writes n bytes from buf[off:off+n] and returns how many it accepted.
export class io_Writer {
    /// The concrete receiver, cast back inside the write function.
    public let mutable ctx: *()
    /// Implements Write: (ctx, buf, off, n) -> (n, err).
    public let mutable write_fn: (*(), [integer], integer, integer) -> io_Result
    /// True when the receiver implements ReaderFrom (used by Copy).
    public let mutable has_read_from: boolean
    /// Implements ReadFrom: (ctx, src) -> (n, err).
    public let mutable read_from_fn: (*(), io_Reader) -> io_CopyResult
    /// True when the receiver implements StringWriter.
    public let mutable has_string_writer: boolean
    /// Implements WriteString: (ctx, s) -> (n, err).
    public let mutable string_write_fn: (*(), string) -> io_Result

    public new(ctx: *(), write_fn: (*(), [integer], integer, integer) -> io_Result) {
        this.ctx = ctx
        this.write_fn = write_fn
        this.has_read_from = false
        this.read_from_fn = null
        this.has_string_writer = false
        this.string_write_fn = null
    }

    /// Write writes n bytes from buf[off:off+n].
    public function write(buf: [integer], off: integer, n: integer) -> io_Result {
        let g = this.write_fn
        return g(this.ctx, buf, off, n)
    }

    /// ReadFrom reads from r until EOF or error (Go's ReaderFrom).
    public function read_from(r: io_Reader) -> io_CopyResult {
        if !this.has_read_from {
            return io_CopyResult(0, null)
        }
        let g = this.read_from_fn
        return g(this.ctx, r)
    }

    /// WriteString writes the string s (Go's StringWriter).  Callers should
    /// use io.write_string, which falls back to Write when the receiver does
    /// not implement StringWriter.
    public function write_string(s: string) -> io_Result {
        if !this.has_string_writer {
            let b = io_string_bytes(s)
            return this.write(b, 0, b.length())
        }
        let g = this.string_write_fn
        return g(this.ctx, s)
    }
}

// ---- Closer / Seeker / positional interfaces -------------------------------

/// Closer is the interface that wraps the basic Close method.
export class io_Closer {
    public let mutable ctx: *()
    public let mutable close_fn: (*()) -> errors_Error
    public new(ctx: *(), close_fn: (*()) -> errors_Error) {
        this.ctx = ctx
        this.close_fn = close_fn
    }
    public function close() -> errors_Error {
        let g = this.close_fn
        return g(this.ctx)
    }
}

/// Seeker is the interface that wraps the basic Seek method.
export class io_Seeker {
    public let mutable ctx: *()
    public let mutable seek_fn: (*(), integer, integer) -> io_SeekResult
    public new(ctx: *(), seek_fn: (*(), integer, integer) -> io_SeekResult) {
        this.ctx = ctx
        this.seek_fn = seek_fn
    }
    public function seek(offset: integer, whence: integer) -> io_SeekResult {
        let g = this.seek_fn
        return g(this.ctx, offset, whence)
    }
}

/// ReaderAt is the interface that wraps the basic ReadAt method.
export class io_ReaderAt {
    public let mutable ctx: *()
    public let mutable read_at_fn: (*(), [integer], integer, integer, integer) -> io_Result
    public new(ctx: *(), read_at_fn: (*(), [integer], integer, integer, integer) -> io_Result) {
        this.ctx = ctx
        this.read_at_fn = read_at_fn
    }
    public function read_at(buf: [integer], off: integer, n: integer, at: integer) -> io_Result {
        let g = this.read_at_fn
        return g(this.ctx, buf, off, n, at)
    }
}

/// WriterAt is the interface that wraps the basic WriteAt method.
export class io_WriterAt {
    public let mutable ctx: *()
    public let mutable write_at_fn: (*(), [integer], integer, integer, integer) -> io_Result
    public new(ctx: *(), write_at_fn: (*(), [integer], integer, integer, integer) -> io_Result) {
        this.ctx = ctx
        this.write_at_fn = write_at_fn
    }
    public function write_at(buf: [integer], off: integer, n: integer, at: integer) -> io_Result {
        let g = this.write_at_fn
        return g(this.ctx, buf, off, n, at)
    }
}

/// ByteReader is the interface that wraps the basic ReadByte method.
export class io_ByteReader {
    public let mutable ctx: *()
    public let mutable read_byte_fn: (*()) -> io_ByteResult
    public new(ctx: *(), read_byte_fn: (*()) -> io_ByteResult) {
        this.ctx = ctx
        this.read_byte_fn = read_byte_fn
    }
    public function read_byte() -> io_ByteResult {
        let g = this.read_byte_fn
        return g(this.ctx)
    }
}

/// ByteWriter is the interface that wraps the basic WriteByte method.
export class io_ByteWriter {
    public let mutable ctx: *()
    public let mutable write_byte_fn: (*(), integer) -> errors_Error
    public new(ctx: *(), write_byte_fn: (*(), integer) -> errors_Error) {
        this.ctx = ctx
        this.write_byte_fn = write_byte_fn
    }
    public function write_byte(c: integer) -> errors_Error {
        let g = this.write_byte_fn
        return g(this.ctx, c)
    }
}

/// ReadWriter groups the basic Read and Write methods.
export class io_ReadWriter {
    public let mutable reader: io_Reader
    public let mutable writer: io_Writer
    public new(reader: io_Reader, writer: io_Writer) {
        this.reader = reader
        this.writer = writer
    }
    public function read(buf: [integer], off: integer, n: integer) -> io_Result {
        return this.reader.read(buf, off, n)
    }
    public function write(buf: [integer], off: integer, n: integer) -> io_Result {
        return this.writer.write(buf, off, n)
    }
}

// ---- string <-> bytes plumbing --------------------------------------------

/// io_string_bytes returns the bytes of `s` as an [integer] slice.
export function io_string_bytes(s: string) -> [integer] {
    let b: [integer] = []
    let i = 0
    while i < string_length(s) {
        b.push(strings.byte(s, i))
        i = i + 1
    }
    return b
}

// ---- WriteString / ReadAtLeast / ReadFull ---------------------------------

/// WriteString writes the contents of s to w, which accepts a slice of bytes.
/// If w implements StringWriter, its WriteString method is invoked directly.
/// Otherwise, Write is called exactly once.
export function io_write_string(w: io_Writer, s: string) -> io_Result {
    if w.has_string_writer {
        let g = w.string_write_fn
        return g(w.ctx, s)
    }
    let b = io_string_bytes(s)
    return w.write(b, 0, b.length())
}

/// ReadAtLeast reads from r into buf[off:off+count] until it has read at
/// least min bytes.  It returns the number of bytes copied and an error if
/// fewer bytes were read.
///
/// The error is EOF only if no bytes were read.  If an EOF happens after
/// reading fewer than min bytes, ReadAtLeast returns ErrUnexpectedEOF.  If
/// min is greater than count, ReadAtLeast returns ErrShortBuffer.  On return,
/// n >= min if and only if err == null.  If r returns an error having read at
/// least min bytes, the error is dropped.
export function io_read_at_least(r: io_Reader, buf: [integer], off: integer, count: integer, min: integer) -> io_Result {
    if count < min {
        return io_Result(0, io_ErrShortBuffer)
    }
    let mut n = 0
    let mut err: errors_Error = null
    while n < min && err == null {
        let rr = r.read(buf, off + n, count - n)
        n = n + rr.n
        err = rr.err
    }
    if n >= min {
        err = null
    } else if n > 0 && err == io_EOF {
        err = io_ErrUnexpectedEOF
    }
    return io_Result(n, err)
}

/// ReadFull reads exactly count bytes from r into buf[off:off+count].
export function io_read_full(r: io_Reader, buf: [integer], off: integer, count: integer) -> io_Result {
    return io_read_at_least(r, buf, off, count, count)
}

// ---- Copy / CopyN / CopyBuffer --------------------------------------------

/// Copy copies from src to dst until either EOF is reached on src or an error
/// occurs.  It returns the number of bytes copied and the first error
/// encountered while copying, if any.  A successful Copy returns err == null,
/// not err == EOF.
export function io_copy(dst: io_Writer, src: io_Reader) -> io_CopyResult {
    let none: [integer] = []
    return io_copy_buffer(dst, src, none)
}

/// CopyN copies n bytes (or until an error) from src to dst.  On return,
/// written == n if and only if err == null.
export function io_copy_n(dst: io_Writer, src: io_Reader, n: integer) -> io_CopyResult {
    let lr = io_limit_reader(src, n)
    let res = io_copy(dst, lr)
    if res.written == n {
        return io_CopyResult(n, null)
    }
    if res.written < n && res.err == null {
        // src stopped early; must have been EOF.
        return io_CopyResult(res.written, io_EOF)
    }
    return res
}

/// CopyBuffer is identical to Copy except that it stages through the provided
/// buffer (if one is required) rather than allocating a temporary one.  A
/// zero-length buffer means "allocate one" (Go's nil).
export function io_copy_buffer(dst: io_Writer, src: io_Reader, buf: [integer]) -> io_CopyResult {
    // If the reader has a WriteTo method, use it to do the copy.
    if src.has_write_to {
        let wt = src.write_to_fn
        return wt(src.ctx, dst)
    }
    // Similarly, if the writer has a ReadFrom method, use it.
    if dst.has_read_from {
        let rf = dst.read_from_fn
        return rf(dst.ctx, src)
    }
    let mut use = buf
    if use.length() == 0 {
        let b: [integer] = []
        let i = 0
        while i < 32768 {
            b.push(0)
            i = i + 1
        }
        use = b
    }
    let mut written = 0
    let mut err: errors_Error = null
    let mut stop = false
    while !stop {
        let rr = src.read(use, 0, use.length())
        if rr.n > 0 {
            let wr = dst.write(use, 0, rr.n)
            let mut nw = wr.n
            let mut ew = wr.err
            if nw < 0 || rr.n < nw {
                nw = 0
                if ew == null {
                    ew = io_ErrInvalidWrite
                }
            }
            written = written + nw
            if ew != null {
                err = ew
                stop = true
            } else if rr.n != nw {
                err = io_ErrShortWrite
                stop = true
            }
        }
        if !stop {
            if rr.err != null {
                if rr.err != io_EOF {
                    err = rr.err
                }
                stop = true
            }
        }
    }
    return io_CopyResult(written, err)
}

// ---- LimitedReader ---------------------------------------------------------

/// A LimitedReader reads from R but limits the amount of data returned to
/// just N bytes.  Each call to Read updates N to reflect the new amount
/// remaining.  Read returns EOF when N <= 0.
export class io_LimitedReader {
    public let mutable r: io_Reader
    public let mutable n: integer
    public new(r: io_Reader, n: integer) {
        this.r = r
        this.n = n
    }
    public function read(buf: [integer], off: integer, count: integer) -> io_Result {
        if this.n <= 0 {
            return io_Result(0, io_EOF)
        }
        let mut want = count
        if want > this.n {
            want = this.n
        }
        let res = this.r.read(buf, off, want)
        this.n = this.n - res.n
        return res
    }
}

function io_limited_read(ctx: *(), buf: [integer], off: integer, count: integer) -> io_Result {
    let l = ctx as io_LimitedReader
    return l.read(buf, off, count)
}

/// LimitReader returns a Reader that reads from r but stops with EOF after n
/// bytes.
export function io_limit_reader(r: io_Reader, n: integer) -> io_Reader {
    return io_Reader(io_LimitedReader(r, n) as *(), io_limited_read)
}

// ---- SectionReader ---------------------------------------------------------

/// SectionReader implements Read, Seek, and ReadAt on a section of an
/// underlying ReaderAt.
export class io_SectionReader {
    /// constant after creation
    public let mutable r: io_ReaderAt
    /// constant after creation
    public let mutable base: integer
    public let mutable off: integer
    /// constant after creation
    public let mutable limit: integer
    /// constant after creation
    public let mutable n: integer
    public new(r: io_ReaderAt, base: integer, off: integer, limit: integer, n: integer) {
        this.r = r
        this.base = base
        this.off = off
        this.limit = limit
        this.n = n
    }

    public function read(buf: [integer], buf_off: integer, count: integer) -> io_Result {
        if this.off >= this.limit {
            return io_Result(0, io_EOF)
        }
        let mut want = count
        let max = this.limit - this.off
        if want > max {
            want = max
        }
        let res = this.r.read_at(buf, buf_off, want, this.off)
        this.off = this.off + res.n
        return res
    }

    public function seek(offset: integer, whence: integer) -> io_SeekResult {
        if whence != io_SeekStart && whence != io_SeekCurrent && whence != io_SeekEnd {
            return io_SeekResult(0, io_ErrWhence)
        }
        let mut o = offset
        if whence == io_SeekStart {
            o = offset + this.base
        } else if whence == io_SeekCurrent {
            o = offset + this.off
        } else {
            o = offset + this.limit
        }
        if o < this.base {
            return io_SeekResult(0, io_ErrOffset)
        }
        this.off = o
        return io_SeekResult(o - this.base, null)
    }

    public function read_at(buf: [integer], buf_off: integer, count: integer, at: integer) -> io_Result {
        if at < 0 || at >= this.size() {
            return io_Result(0, io_EOF)
        }
        let o = at + this.base
        let max = this.limit - o
        if count > max {
            let res = this.r.read_at(buf, buf_off, max, o)
            if res.err == null {
                return io_Result(res.n, io_EOF)
            }
            return res
        }
        return this.r.read_at(buf, buf_off, count, o)
    }

    /// Size returns the size of the section in bytes.
    public function size() -> integer {
        return this.limit - this.base
    }

    /// Outer returns the underlying ReaderAt and the offsets for the section.
    public function outer() -> io_OuterResult {
        return io_OuterResult(this.r, this.base, this.n)
    }
}

function io_section_read(ctx: *(), buf: [integer], off: integer, count: integer) -> io_Result {
    let s = ctx as io_SectionReader
    return s.read(buf, off, count)
}

function io_section_seek(ctx: *(), offset: integer, whence: integer) -> io_SeekResult {
    let s = ctx as io_SectionReader
    return s.seek(offset, whence)
}

/// NewSectionReader returns a SectionReader that reads from r starting at
/// offset off and stops with EOF after n bytes.
export function io_new_section_reader(r: io_ReaderAt, off: integer, n: integer) -> io_SectionReader {
    let maxint64 = 9223372036854775807
    let mut remaining = maxint64
    if off <= maxint64 - n {
        remaining = n + off
    }
    return io_SectionReader(r, off, off, remaining, n)
}

/// io_section_reader_as_reader adapts a SectionReader to the Reader
/// interface (Go's SectionReader satisfies Reader directly).
export function io_section_reader_as_reader(s: io_SectionReader) -> io_Reader {
    return io_Reader(s as *(), io_section_read)
}

/// io_section_reader_as_seeker adapts a SectionReader to the Seeker interface.
export function io_section_reader_as_seeker(s: io_SectionReader) -> io_Seeker {
    return io_Seeker(s as *(), io_section_seek)
}

// ---- OffsetWriter ----------------------------------------------------------

/// An OffsetWriter maps writes at offset base to offset base+off in the
/// underlying writer.
export class io_OffsetWriter {
    public let mutable w: io_WriterAt
    /// the original offset
    public let mutable base: integer
    /// the current offset
    public let mutable off: integer
    public new(w: io_WriterAt, base: integer, off: integer) {
        this.w = w
        this.base = base
        this.off = off
    }

    public function write(buf: [integer], buf_off: integer, count: integer) -> io_Result {
        let res = this.w.write_at(buf, buf_off, count, this.off)
        this.off = this.off + res.n
        return res
    }

    public function write_at(buf: [integer], buf_off: integer, count: integer, at: integer) -> io_Result {
        if at < 0 {
            return io_Result(0, io_ErrOffset)
        }
        return this.w.write_at(buf, buf_off, count, at + this.base)
    }

    public function seek(offset: integer, whence: integer) -> io_SeekResult {
        // Go handles SeekStart and SeekCurrent; SeekEnd falls into errWhence.
        if whence != io_SeekStart && whence != io_SeekCurrent {
            return io_SeekResult(0, io_ErrWhence)
        }
        let mut o = offset
        if whence == io_SeekStart {
            o = offset + this.base
        } else {
            o = offset + this.off
        }
        if o < this.base {
            return io_SeekResult(0, io_ErrOffset)
        }
        this.off = o
        return io_SeekResult(o - this.base, null)
    }
}

/// NewOffsetWriter returns an OffsetWriter that writes to w starting at
/// offset off.
export function io_new_offset_writer(w: io_WriterAt, off: integer) -> io_OffsetWriter {
    return io_OffsetWriter(w, off, off)
}

// ---- TeeReader -------------------------------------------------------------

class io_TeeReader {
    public let mutable r: io_Reader
    public let mutable w: io_Writer
    public new(r: io_Reader, w: io_Writer) {
        this.r = r
        this.w = w
    }
}

function io_tee_read(ctx: *(), buf: [integer], off: integer, count: integer) -> io_Result {
    let t = ctx as io_TeeReader
    let res = t.r.read(buf, off, count)
    if res.n > 0 {
        let wr = t.w.write(buf, off, res.n)
        if wr.err != null {
            return io_Result(wr.n, wr.err)
        }
    }
    return res
}

/// TeeReader returns a Reader that writes to w what it reads from r.  All
/// reads from r performed through it are matched with corresponding writes to
/// w.  There is no internal buffering - the write must complete before the
/// read completes.
export function io_tee_reader(r: io_Reader, w: io_Writer) -> io_Reader {
    return io_Reader(io_TeeReader(r, w) as *(), io_tee_read)
}

// ---- NopCloser -------------------------------------------------------------

/// io_NopCloser is a ReadCloser with a no-op Close method wrapping r.  It
/// forwards WriterTo when r implements it, like Go's nopCloserWriterTo.
export class io_NopCloser {
    public let mutable r: io_Reader
    public let mutable has_write_to: boolean
    public new(r: io_Reader) {
        this.r = r
        this.has_write_to = r.has_write_to
    }
    public function read(buf: [integer], off: integer, n: integer) -> io_Result {
        return this.r.read(buf, off, n)
    }
    public function close() -> errors_Error {
        return null
    }
    public function write_to(w: io_Writer) -> io_CopyResult {
        return this.r.write_to(w)
    }
}

/// NopCloser returns a ReadCloser with a no-op Close method wrapping the
/// provided Reader r.
export function io_nop_closer(r: io_Reader) -> io_NopCloser {
    return io_NopCloser(r)
}

// ---- ReadAll ---------------------------------------------------------------

/// ReadAll reads from r until an error or EOF and returns the data it read.
/// A successful call returns err == null, not err == EOF.
export function io_read_all(r: io_Reader) -> io_BytesResult {
    let out: [integer] = []
    let chunk: [integer] = []
    let i = 0
    while i < 512 {
        chunk.push(0)
        i = i + 1
    }
    let mut err: errors_Error = null
    let mut stop = false
    while !stop {
        let rr = r.read(chunk, 0, chunk.length())
        let mut k = 0
        while k < rr.n {
            out.push(chunk[k])
            k = k + 1
        }
        if rr.err != null {
            if rr.err != io_EOF {
                err = rr.err
            }
            stop = true
        }
    }
    return io_BytesResult(out, err)
}

// ---- Discard ---------------------------------------------------------------

function io_discard_write(ctx: *(), buf: [integer], off: integer, n: integer) -> io_Result {
    return io_Result(n, null)
}

function io_discard_write_string(ctx: *(), s: string) -> io_Result {
    return io_Result(string_length(s), null)
}

function io_discard_read_from(ctx: *(), r: io_Reader) -> io_CopyResult {
    let buf: [integer] = []
    let i = 0
    while i < 8192 {
        buf.push(0)
        i = i + 1
    }
    let mut n = 0
    loop {
        let rr = r.read(buf, 0, buf.length())
        n = n + rr.n
        if rr.err != null {
            if rr.err == io_EOF {
                return io_CopyResult(n, null)
            }
            return io_CopyResult(n, rr.err)
        }
    }
}

function io_new_discard() -> io_Writer {
    let w = io_Writer(0 as *(), io_discard_write)
    w.has_string_writer = true
    w.string_write_fn = io_discard_write_string
    w.has_read_from = true
    w.read_from_fn = io_discard_read_from
    return w
}

/// Discard is a Writer on which all Write calls succeed without doing
/// anything.
export let io_Discard: io_Writer = io_new_discard()

// ---- MultiReader -----------------------------------------------------------

class io_MultiReader {
    public let mutable readers: [io_Reader]
    public let mutable idx: integer
    public new(readers: [io_Reader]) {
        let copied: [io_Reader] = []
        let i = 0
        while i < readers.length() {
            copied.push(readers[i])
            i = i + 1
        }
        this.readers = copied
        this.idx = 0
    }
}

function io_multi_read(ctx: *(), buf: [integer], off: integer, count: integer) -> io_Result {
    let mr = ctx as io_MultiReader
    while mr.idx < mr.readers.length() {
        let r = mr.readers[mr.idx]
        let x = r.read(buf, off, count)
        if x.err == io_EOF {
            mr.idx = mr.idx + 1
        }
        if x.n > 0 || x.err != io_EOF {
            if x.err == io_EOF && mr.idx < mr.readers.length() {
                // Don't return EOF yet.  More readers remain.
                return io_Result(x.n, null)
            }
            return x
        }
    }
    return io_Result(0, io_EOF)
}

function io_multi_write_to(ctx: *(), w: io_Writer) -> io_CopyResult {
    let mr = ctx as io_MultiReader
    let mut sum = 0
    while mr.idx < mr.readers.length() {
        let r = mr.readers[mr.idx]
        let res = io_copy(w, r)
        sum = sum + res.written
        if res.err != null {
            return io_CopyResult(sum, res.err)
        }
        mr.idx = mr.idx + 1
    }
    return io_CopyResult(sum, null)
}

/// MultiReader returns a Reader that's the logical concatenation of the
/// provided input readers.  They're read sequentially.  Once all inputs have
/// returned EOF, Read will return EOF.
export function io_multi_reader(readers: [io_Reader]) -> io_Reader {
    let mr = io_MultiReader(readers)
    let r = io_Reader(mr as *(), io_multi_read)
    r.has_write_to = true
    r.write_to_fn = io_multi_write_to
    return r
}

// ---- MultiWriter -----------------------------------------------------------

class io_MultiWriter {
    public let mutable writers: [io_Writer]
    public new(writers: [io_Writer]) {
        let copied: [io_Writer] = []
        let i = 0
        while i < writers.length() {
            copied.push(writers[i])
            i = i + 1
        }
        this.writers = copied
    }
}

function io_multi_write(ctx: *(), buf: [integer], off: integer, count: integer) -> io_Result {
    let mw = ctx as io_MultiWriter
    let mut i = 0
    while i < mw.writers.length() {
        let w = mw.writers[i]
        let res = w.write(buf, off, count)
        if res.err != null {
            return res
        }
        if res.n != count {
            return io_Result(res.n, io_ErrShortWrite)
        }
        i = i + 1
    }
    return io_Result(count, null)
}

function io_multi_write_string(ctx: *(), s: string) -> io_Result {
    let mw = ctx as io_MultiWriter
    let total = string_length(s)
    let mut i = 0
    while i < mw.writers.length() {
        let w = mw.writers[i]
        let res = io_write_string(w, s)
        if res.err != null {
            return res
        }
        if res.n != total {
            return io_Result(res.n, io_ErrShortWrite)
        }
        i = i + 1
    }
    return io_Result(total, null)
}

/// MultiWriter creates a writer that duplicates its writes to all the
/// provided writers, similar to the Unix tee(1) command.
export function io_multi_writer(writers: [io_Writer]) -> io_Writer {
    let mw = io_MultiWriter(writers)
    let w = io_Writer(mw as *(), io_multi_write)
    w.has_string_writer = true
    w.string_write_fn = io_multi_write_string
    return w
}
