module std.bufio

import std.io
import std.errors
import std.strings
import std.unicode

// Package bufio implements buffered I/O. It wraps an io.Reader or io.Writer
// object, creating another object (Reader or Writer) that also implements
// the interface but provides buffering and some help for textual I/O.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/bufio/bufio.go, src/bufio/scan.go, src/bufio/export_test.go
// API map:
//   DefaultBufSize                 -> bufio_DefaultBufSize (export_test.go)
//   ErrInvalidUnreadByte,
//   ErrInvalidUnreadRune,
//   ErrBufferFull, ErrNegativeCount -> same spellings with the bufio_ prefix
//   Reader        Size, Reset, Peek, Discard, Read, ReadByte, UnreadByte,
//                 ReadRune, UnreadRune, Buffered, ReadSlice, ReadLine,
//                 ReadBytes, ReadString, WriteTo
//                                  -> class bufio_Reader; snake_case methods:
//                                     size, reset, peek, discard, read,
//                                     read_byte, unread_byte, read_rune,
//                                     unread_rune, buffered, read_slice,
//                                     read_line, read_bytes, read_string,
//                                     write_to
//   NewReader, NewReaderSize       -> bufio.new_reader, bufio.new_reader_size
//   Writer        Size, Reset, Flush, Available, Buffered, Write, WriteByte,
//                 WriteRune, WriteString, ReadFrom
//                                  -> class bufio_Writer; snake_case methods:
//                                     size, reset, flush, available,
//                                     buffered, write, write_byte,
//                                     write_rune, write_string, read_from
//   NewWriter, NewWriterSize       -> bufio.new_writer, bufio.new_writer_size
//   ReadWriter, NewReadWriter      -> class bufio_ReadWriter,
//                                     bufio.new_read_writer
//   Scanner       Err, Bytes, Text, Scan, Buffer, Split
//                                  -> class bufio_Scanner; snake_case methods:
//                                     err, bytes, text, scan, buffer, split
//   NewScanner                     -> bufio.new_scanner
//   SplitFunc                      -> ([integer] buf, integer start,
//                                     integer end, boolean at_eof)
//                                     -> bufio_SplitResult
//   ScanBytes, ScanRunes, ScanLines, ScanWords
//                                  -> bufio.scan_bytes, bufio.scan_runes,
//                                     bufio.scan_lines, bufio.scan_words
//   ErrTooLong, ErrNegativeAdvance,
//   ErrAdvanceTooFar, ErrBadReadCount, ErrFinalToken
//                                  -> same spellings with the bufio_ prefix
//   MaxScanTokenSize               -> bufio_MaxScanTokenSize
//   IsSpace (export_test.go)       -> bufio.is_space
//   MaxTokenSize, ErrOrEOF (export_test.go)
//                                  -> Scanner.max_token_size_set,
//                                     Scanner.err_or_eof
//   AvailableBuffer                -> deferred (needs array capacity + append)
//
// Deviations:
//   * Reader/Writer wrap std.io interface classes.  new_reader and new_writer
//     return the concrete bufio class; reader_as_reader and writer_as_writer
//     build the io_Reader / io_Writer pair (ctx plus method function) that
//     plugs into io.copy and friends.  The ability flags on io_Reader /
//     io_Writer stand in for Go's WriterTo / ReaderFrom / StringWriter type
//     assertions, so `rd.(*Reader)` checks in NewReaderSize, Reset, WriteTo
//     and ReadFrom become "same receiver and same method function" checks.
//   * Go's `[]byte` is `[integer]` (byte values 0..255) and xllvm has no
//     slicing, so methods that consume or produce buffered data take an
//     explicit window `(buf, off, n)` and return a *copy* instead of a slice
//     aliasing the internal buffer.  Peek, ReadSlice, ReadLine, ReadBytes and
//     Scanner.Bytes therefore stay valid after the next read, unlike Go where
//     they alias the buffer and must be consumed immediately.
//   * Go's `(T, error)` multi-returns become result classes: io_Result,
//     io_BytesResult, io_ByteResult, io_CopyResult from std.io, plus
//     bufio_LineResult, bufio_RuneResult, bufio_StringResult and
//     bufio_SplitResult here.
//   * SplitFunc receives the whole scanner buffer plus the window
//     `(buf, start, end, at_eof)` instead of a subslice, and returns a copied
//     token.  A null token means "none", an empty array means "empty token";
//     the same nil-versus-empty distinction Go draws for []byte.
//   * Sentinels are errors_Error values and compare by identity
//     (`err == bufio.ErrBufferFull`), exactly like Go.
//   * Go panics on a negative count from the underlying reader or writer, on
//     "tried to fill full buffer", on Buffer/Split after Scan, and on too many
//     empty tokens without progress.  xllvm has no panic, so these conditions
//     become errors (bufio_ErrNegativeRead, bufio_ErrNegativeWrite,
//     bufio_ErrFillFullBuffer, bufio_ErrTooManyEmptyTokens) or are ignored.
//     A program that would have crashed gets a comparable error instead.
//   * AvailableBuffer is deferred: X arrays have neither capacity nor append.
//   * utf8.DecodeRune / FullRune over []byte are private helpers here because
//     std.unicode.utf8 only exposes its string entry points.
//   * Scanner.Buffer keeps the caller's array as the initial buffer, but the
//     scanner may still replace it when it grows; Go's "use this buffer and do
//     no allocation" guarantee is not reproduced.

/// The default buffer size used by new_reader and new_writer (Go's
/// defaultBufSize, exported by export_test.go).
export let bufio_DefaultBufSize: integer = 4096

/// The maximum size used to buffer a token unless the user provides an
/// explicit buffer with Scanner.buffer.  The actual maximum token size may be
/// smaller, as the buffer may need to include, for instance, a newline.
export let bufio_MaxScanTokenSize: integer = 64 * 1024

const bufio_min_read_buffer_size: integer = 16
const bufio_max_consecutive_empty_reads: integer = 100
const bufio_start_buf_size: integer = 4096

// ---- errors ----------------------------------------------------------------

export let bufio_ErrInvalidUnreadByte = errors_Error("bufio: invalid use of UnreadByte")
export let bufio_ErrInvalidUnreadRune = errors_Error("bufio: invalid use of UnreadRune")
export let bufio_ErrBufferFull = errors_Error("bufio: buffer full")
export let bufio_ErrNegativeCount = errors_Error("bufio: negative count")

let bufio_ErrNegativeRead = errors_Error("bufio: reader returned negative count from Read")
let bufio_ErrNegativeWrite = errors_Error("bufio: writer returned negative count from Write")
let bufio_ErrFillFullBuffer = errors_Error("bufio: tried to fill full buffer")
let bufio_ErrTooManyEmptyTokens = errors_Error("bufio.Scan: too many empty tokens without progressing")

export let bufio_ErrTooLong = errors_Error("bufio.Scanner: token too long")
export let bufio_ErrNegativeAdvance = errors_Error("bufio.Scanner: SplitFunc returns negative advance count")
export let bufio_ErrAdvanceTooFar = errors_Error("bufio.Scanner: SplitFunc returns advance count beyond input")
export let bufio_ErrBadReadCount = errors_Error("bufio.Scanner: Read returned impossible count")

/// ErrFinalToken is a special sentinel error value.  It is intended to be
/// returned by a split function to indicate that scanning should stop with no
/// error.  If the token delivered with this error is not null, it is the last
/// token.
export let bufio_ErrFinalToken = errors_Error("final token")

// ---- result classes --------------------------------------------------------

/// LineResult is Go's (line []byte, isPrefix bool, err error) triple from
/// Reader.ReadLine.
export class bufio_LineResult {
    public let mutable line: [integer]
    public let mutable is_prefix: boolean
    public let mutable err: errors_Error
    public new(line: [integer], is_prefix: boolean, err: errors_Error) {
        this.line = line
        this.is_prefix = is_prefix
        this.err = err
    }
}

/// RuneResult is Go's (r rune, size int, err error) triple.
export class bufio_RuneResult {
    public let mutable rune: integer
    public let mutable size: integer
    public let mutable err: errors_Error
    public new(rune: integer, size: integer, err: errors_Error) {
        this.rune = rune
        this.size = size
        this.err = err
    }
}

/// StringResult is Go's (string, error) pair from ReadString.
export class bufio_StringResult {
    public let mutable value: string
    public let mutable err: errors_Error
    public new(value: string, err: errors_Error) {
        this.value = value
        this.err = err
    }
}

/// SplitResult is Go's (advance int, token []byte, err error) triple returned
/// by a split function.  A null token means "no token"; an empty array is an
/// empty token.
export class bufio_SplitResult {
    public let mutable advance: integer
    public let mutable token: [integer]
    public let mutable err: errors_Error
    public new(advance: integer, token: [integer], err: errors_Error) {
        this.advance = advance
        this.token = token
        this.err = err
    }
}

// ---- byte helpers ----------------------------------------------------------

/// bufio_make_bytes returns a zeroed byte array of length n.
function bufio_make_bytes(n: integer) -> [integer] {
    let b: [integer] = []
    let i = 0
    while i < n {
        b.push(0)
        i = i + 1
    }
    return b
}

/// bufio_copy_into copies count bytes from src[spos..] to dst[dpos..] and
/// returns the number copied.  The ranges must fit; callers size them.
function bufio_copy_into(dst: [integer], dpos: integer, src: [integer], spos: integer, count: integer) -> integer {
    let i = 0
    while i < count {
        dst[dpos + i] = src[spos + i]
        i = i + 1
    }
    return count
}

/// bufio_slice_copy returns a fresh array holding src[start:end].
function bufio_slice_copy(src: [integer], start: integer, end: integer) -> [integer] {
    let out: [integer] = []
    let i = start
    while i < end {
        out.push(src[i])
        i = i + 1
    }
    return out
}

/// bufio_index_byte returns the absolute index of the first ch in
/// b[start:end], or -1.
function bufio_index_byte(b: [integer], start: integer, end: integer, ch: integer) -> integer {
    let i = start
    while i < end {
        if b[i] == ch {
            return i
        }
        i = i + 1
    }
    return -1
}

/// bufio_bytes_text converts a byte array to a string, masked to 0..255.
function bufio_bytes_text(b: [integer]) -> string {
    return strings_from_bytes(b, 0, b.length())
}

/// bufio_full_rune reports whether data[start:end] begins with a full UTF-8
/// encoding of a rune.  An invalid encoding counts as full, because it
/// converts to a width-1 error rune.  This is utf8.FullRune.
function bufio_full_rune(data: [integer], start: integer, end: integer) -> boolean {
    let n = end - start
    if n == 0 {
        return false
    }
    let b0 = data[start] & 0xFF
    if b0 < 0xC2 {
        // ASCII, or an invalid lead byte: width-1, hence full.
        return true
    }
    let mut need = 2
    let mut accept_lo = 0x80
    let mut accept_hi = 0xBF
    if b0 < 0xE0 {
        need = 2
    } else if b0 < 0xF0 {
        need = 3
        if b0 == 0xE0 {
            accept_lo = 0xA0
        } else if b0 == 0xED {
            accept_hi = 0x9F
        }
    } else if b0 < 0xF5 {
        need = 4
        if b0 == 0xF0 {
            accept_lo = 0x90
        } else if b0 == 0xF4 {
            accept_hi = 0x8F
        }
    } else {
        // 0xF5..0xFF: invalid lead byte, width-1 error rune.
        return true
    }
    if n >= need {
        return true
    }
    // Short.  A continuation byte already out of range proves the sequence
    // cannot grow into a valid encoding, so the error rune is available now.
    if n > 1 {
        let b1 = data[start + 1] & 0xFF
        if b1 < accept_lo || b1 > accept_hi {
            return true
        }
    }
    if n > 2 {
        let b2 = data[start + 2] & 0xFF
        if b2 < 0x80 || b2 > 0xBF {
            return true
        }
    }
    return false
}

/// bufio_decode_rune decodes the UTF-8 sequence at data[start:end], writing
/// the consumed width in out[0].  Invalid encodings yield (U+FFFD, 1); an
/// empty range yields (U+FFFD, 0).  This is utf8.DecodeRune.
function bufio_decode_rune(data: [integer], start: integer, end: integer, out: [integer]) -> integer {
    if start >= end {
        out[0] = 0
        return 0xFFFD
    }
    let b0 = data[start] & 0xFF
    if b0 < 0x80 {
        out[0] = 1
        return b0
    }
    if b0 < 0xC2 {
        out[0] = 1
        return 0xFFFD
    }
    if b0 < 0xE0 {
        if start + 1 >= end {
            out[0] = 1
            return 0xFFFD
        }
        let b1 = data[start + 1] & 0xFF
        if (b1 & 0xC0) != 0x80 {
            out[0] = 1
            return 0xFFFD
        }
        out[0] = 2
        return ((b0 & 0x1F) << 6) | (b1 & 0x3F)
    }
    if b0 < 0xF0 {
        if start + 2 >= end {
            out[0] = 1
            return 0xFFFD
        }
        let b1 = data[start + 1] & 0xFF
        let b2 = data[start + 2] & 0xFF
        if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 {
            out[0] = 1
            return 0xFFFD
        }
        if b0 == 0xE0 && b1 < 0xA0 {
            out[0] = 1
            return 0xFFFD
        }
        if b0 == 0xED && b1 >= 0xA0 {
            out[0] = 1
            return 0xFFFD
        }
        out[0] = 3
        return ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
    }
    if b0 < 0xF5 {
        if start + 3 >= end {
            out[0] = 1
            return 0xFFFD
        }
        let b1 = data[start + 1] & 0xFF
        let b2 = data[start + 2] & 0xFF
        let b3 = data[start + 3] & 0xFF
        if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 || (b3 & 0xC0) != 0x80 {
            out[0] = 1
            return 0xFFFD
        }
        if b0 == 0xF0 && b1 < 0x90 {
            out[0] = 1
            return 0xFFFD
        }
        if b0 == 0xF4 && b1 >= 0x90 {
            out[0] = 1
            return 0xFFFD
        }
        out[0] = 4
        return ((b0 & 0x07) << 18) | ((b1 & 0x3F) << 12) | ((b2 & 0x3F) << 6) | (b3 & 0x3F)
    }
    out[0] = 1
    return 0xFFFD
}

/// bufio_encode_rune writes the UTF-8 form of r into p[offset..] and returns
/// the width.  Invalid code points encode U+FFFD.  This is utf8.EncodeRune.
function bufio_encode_rune(p: [integer], offset: integer, r: integer) -> integer {
    if r < 0 || r > 0x10FFFF || (r >= 0xD800 && r <= 0xDFFF) {
        r = 0xFFFD
    }
    if r < 0x80 {
        p[offset] = r
        return 1
    }
    if r < 0x800 {
        p[offset] = 0xC0 | (r >> 6)
        p[offset + 1] = 0x80 | (r & 0x3F)
        return 2
    }
    if r < 0x10000 {
        p[offset] = 0xE0 | (r >> 12)
        p[offset + 1] = 0x80 | ((r >> 6) & 0x3F)
        p[offset + 2] = 0x80 | (r & 0x3F)
        return 3
    }
    p[offset] = 0xF0 | (r >> 18)
    p[offset + 1] = 0x80 | ((r >> 12) & 0x3F)
    p[offset + 2] = 0x80 | ((r >> 6) & 0x3F)
    p[offset + 3] = 0x80 | (r & 0x3F)
    return 4
}

/// bufio_rune_string renders a code point the way Go's string(r) does,
/// replacing invalid code points with U+FFFD.
function bufio_rune_string(r: integer) -> string {
    let b: [integer] = []
    let i = 0
    while i < 4 {
        b.push(0)
        i = i + 1
    }
    let n = bufio_encode_rune(b, 0, r)
    return strings_from_bytes(b, 0, n)
}

// ---- Reader ----------------------------------------------------------------

/// Reader implements buffering for an io.Reader object.  A new Reader is
/// created with new_reader or new_reader_size; alternatively the zero value
/// may be used after calling reset.
export class bufio_Reader {
    public let mutable buf: [integer]
    /// The reader provided by the client (null for the zero value).
    public let mutable rd: io_Reader
    /// Buffer read and write positions.
    public let mutable r: integer
    public let mutable w: integer
    public let mutable err: errors_Error
    /// Last byte read, for UnreadByte; -1 means invalid.
    public let mutable last_byte: integer
    /// Size of the last rune read, for UnreadRune; -1 means invalid.
    public let mutable last_rune_size: integer

    /// The zero value of Reader (Go's `Reader{}`).
    public new() {
        let empty: [integer] = []
        this.buf = empty
        this.rd = null
        this.r = 0
        this.w = 0
        this.err = null
        this.last_byte = -1
        this.last_rune_size = -1
    }

    /// size returns the size of the underlying buffer in bytes.
    public function size() -> integer {
        return this.buf.length()
    }

    /// reset discards any buffered data, resets all state, and switches the
    /// buffered reader to read from r.
    public function reset(r: io_Reader) {
        // If r is this same Reader, do nothing (Go avoids infinite recursion
        // when a Reader is passed to new_reader and later to reset).
        if r != null && r.ctx == (this as *()) && r.read_fn == bufio_reader_read {
            return
        }
        if this.buf.length() == 0 {
            this.buf = bufio_make_bytes(bufio_DefaultBufSize)
        }
        this.reset_with(this.buf, r)
    }

    /// reset_with is Go's unexported reset.
    function reset_with(buffer: [integer], r: io_Reader) {
        this.buf = buffer
        this.rd = r
        this.r = 0
        this.w = 0
        this.err = null
        this.last_byte = -1
        this.last_rune_size = -1
    }

    /// fill reads a new chunk into the buffer.
    function fill() {
        // Slide existing data to the beginning.
        if this.r > 0 {
            bufio_copy_into(this.buf, 0, this.buf, this.r, this.w - this.r)
            this.w = this.w - this.r
            this.r = 0
        }
        if this.w >= this.buf.length() {
            // Go panics here ("tried to fill full buffer"); callers never fill
            // a full buffer.
            this.err = bufio_ErrFillFullBuffer
            return
        }
        // Read new data: try a limited number of times.
        let mut i = bufio_max_consecutive_empty_reads
        while i > 0 {
            let res = this.rd.read(this.buf, this.w, this.buf.length() - this.w)
            if res.n < 0 {
                // Go panics with errNegativeRead.
                this.err = bufio_ErrNegativeRead
                return
            }
            this.w = this.w + res.n
            if res.err != null {
                this.err = res.err
                return
            }
            if res.n > 0 {
                return
            }
            i = i - 1
        }
        this.err = io_ErrNoProgress
    }

    /// read_err returns the pending error and clears it.
    function read_err() -> errors_Error {
        let e = this.err
        this.err = null
        return e
    }

    /// peek returns the next n bytes without advancing the reader.  If
    /// necessary it reads more bytes into the buffer to make n bytes
    /// available.  A short result comes with an error explaining why: the
    /// pending error (often EOF) when the input ends, or ErrBufferFull when n
    /// exceeds the buffer size.
    ///
    /// Calling peek prevents a subsequent unread_byte or unread_rune from
    /// succeeding until the next read operation.
    public function peek(n: integer) -> io_BytesResult {
        if n < 0 {
            let none: [integer] = []
            return io_BytesResult(none, bufio_ErrNegativeCount)
        }
        this.last_byte = -1
        this.last_rune_size = -1
        while this.w - this.r < n && this.w - this.r < this.buf.length() && this.err == null {
            this.fill()
        }
        if n > this.buf.length() {
            return io_BytesResult(bufio_slice_copy(this.buf, this.r, this.w), bufio_ErrBufferFull)
        }
        let mut want = n
        let mut err: errors_Error = null
        let avail = this.w - this.r
        if avail < want {
            want = avail
            err = this.read_err()
            if err == null {
                err = bufio_ErrBufferFull
            }
        }
        return io_BytesResult(bufio_slice_copy(this.buf, this.r, this.r + want), err)
    }

    /// discard skips the next n bytes, returning the number discarded.  If it
    /// skips fewer than n, it also returns an error.  If 0 <= n <= buffered(),
    /// discard succeeds without reading from the underlying reader.
    public function discard(n: integer) -> io_Result {
        if n < 0 {
            return io_Result(0, bufio_ErrNegativeCount)
        }
        if n == 0 {
            return io_Result(0, null)
        }
        this.last_byte = -1
        this.last_rune_size = -1
        let mut remain = n
        loop {
            let mut skip = this.buffered()
            if skip == 0 {
                this.fill()
                skip = this.buffered()
            }
            if skip > remain {
                skip = remain
            }
            this.r = this.r + skip
            remain = remain - skip
            if remain == 0 {
                return io_Result(n, null)
            }
            if this.err != null {
                return io_Result(n - remain, this.read_err())
            }
        }
    }

    /// read reads up to n bytes into p[off:off+n].  The bytes are taken from
    /// at most one Read on the underlying Reader, hence the count may be less
    /// than n.
    public function read(p: [integer], off: integer, n: integer) -> io_Result {
        this.last_rune_size = -1
        if n == 0 {
            if this.buffered() > 0 {
                return io_Result(0, null)
            }
            return io_Result(0, this.read_err())
        }
        if this.r == this.w {
            if this.err != null {
                return io_Result(0, this.read_err())
            }
            if n >= this.buf.length() {
                // Large read, empty buffer: read directly into p.
                let res = this.rd.read(p, off, n)
                if res.n < 0 {
                    this.err = bufio_ErrNegativeRead
                    return io_Result(0, this.err)
                }
                this.err = res.err
                if res.n > 0 {
                    this.last_byte = p[off + res.n - 1]
                }
                return io_Result(res.n, this.read_err())
            }
            // One read.  Do not use fill, which would loop.
            this.r = 0
            this.w = 0
            let res = this.rd.read(this.buf, 0, this.buf.length())
            if res.n < 0 {
                this.err = bufio_ErrNegativeRead
                return io_Result(0, this.err)
            }
            this.err = res.err
            if res.n == 0 {
                return io_Result(0, this.read_err())
            }
            this.w = this.w + res.n
        }
        // Copy as much as we can.
        let avail = this.w - this.r
        let mut k = n
        if k > avail {
            k = avail
        }
        bufio_copy_into(p, off, this.buf, this.r, k)
        this.r = this.r + k
        this.last_byte = this.buf[this.r - 1]
        return io_Result(k, null)
    }

    /// read_byte reads and returns a single byte.  If no byte is available it
    /// returns an error.
    public function read_byte() -> io_ByteResult {
        this.last_rune_size = -1
        while this.r == this.w {
            if this.err != null {
                return io_ByteResult(0, this.read_err())
            }
            this.fill()
        }
        let ch = this.buf[this.r]
        this.r = this.r + 1
        this.last_byte = ch
        return io_ByteResult(ch, null)
    }

    /// unread_byte unreads the last byte.  Only the most recently read byte
    /// can be unread.
    public function unread_byte() -> errors_Error {
        if this.last_byte < 0 || (this.r == 0 && this.w > 0) {
            return bufio_ErrInvalidUnreadByte
        }
        if this.r > 0 {
            this.r = this.r - 1
        } else {
            // r == 0 && w == 0
            this.w = 1
        }
        this.buf[this.r] = this.last_byte
        this.last_byte = -1
        this.last_rune_size = -1
        return null
    }

    /// read_rune reads a single UTF-8 encoded Unicode character and returns
    /// the rune and its size in bytes.  An invalid encoding consumes one byte
    /// and returns U+FFFD with size 1.
    public function read_rune() -> bufio_RuneResult {
        while this.r + 4 > this.w && !bufio_full_rune(this.buf, this.r, this.w) && this.err == null && this.w - this.r < this.buf.length() {
            this.fill()
        }
        this.last_rune_size = -1
        if this.r == this.w {
            return bufio_RuneResult(0, 0, this.read_err())
        }
        let out: [integer] = []
        out.push(0)
        let r = bufio_decode_rune(this.buf, this.r, this.w, out)
        let size = out[0]
        this.r = this.r + size
        this.last_byte = this.buf[this.r - 1]
        this.last_rune_size = size
        return bufio_RuneResult(r, size, null)
    }

    /// unread_rune unreads the last rune.  If the most recent method called on
    /// the Reader was not read_rune, it returns ErrInvalidUnreadRune (stricter
    /// than unread_byte).
    public function unread_rune() -> errors_Error {
        if this.last_rune_size < 0 || this.r < this.last_rune_size {
            return bufio_ErrInvalidUnreadRune
        }
        this.r = this.r - this.last_rune_size
        this.last_byte = -1
        this.last_rune_size = -1
        return null
    }

    /// buffered returns the number of bytes that can be read from the current
    /// buffer.
    public function buffered() -> integer {
        return this.w - this.r
    }

    /// read_slice reads until the first occurrence of delim in the input,
    /// returning a copy of the bytes up to and including the delimiter.
    /// It returns ErrBufferFull if the buffer fills without a delimiter, and
    /// the pending read error (often EOF) when the input ends first.
    public function read_slice(delim: integer) -> io_BytesResult {
        let mut search = 0
        let mut line: [integer] = []
        let mut err: errors_Error = null
        loop {
            let i = bufio_index_byte(this.buf, this.r + search, this.w, delim)
            if i >= 0 {
                line = bufio_slice_copy(this.buf, this.r, i + 1)
                this.r = i + 1
                break
            }
            if this.err != null {
                line = bufio_slice_copy(this.buf, this.r, this.w)
                this.r = this.w
                err = this.read_err()
                break
            }
            if this.buffered() >= this.buf.length() {
                this.r = this.w
                line = bufio_slice_copy(this.buf, 0, this.buf.length())
                err = bufio_ErrBufferFull
                break
            }
            search = this.w - this.r
            this.fill()
        }
        if line.length() > 0 {
            this.last_byte = line[line.length() - 1]
        }
        this.last_rune_size = -1
        return io_BytesResult(line, err)
    }

    /// read_line is a low-level line-reading primitive.  It tries to return a
    /// single line without the end-of-line bytes.  If the line was too long
    /// for the buffer, is_prefix is set and the beginning of the line is
    /// returned; the rest comes from future calls.  It returns either a line
    /// or an error, never both.  The text does not include the line end
    /// ("\r\n" or "\n").
    public function read_line() -> bufio_LineResult {
        let res = this.read_slice(10)
        let mut line = res.value
        if res.err == bufio_ErrBufferFull {
            // Handle the case where "\r\n" straddles the buffer.
            if line.length() > 0 && line[line.length() - 1] == 13 {
                // Put the '\r' back on buf and drop it from line.  Let the
                // next call to read_line check for "\r\n".
                if this.r == 0 {
                    // Unreachable, as in Go.
                    return bufio_LineResult(line, true, null)
                }
                this.r = this.r - 1
                line = bufio_slice_copy(line, 0, line.length() - 1)
                this.last_byte = -1
                if line.length() > 0 {
                    this.last_byte = line[line.length() - 1]
                }
            }
            return bufio_LineResult(line, true, null)
        }
        if line.length() == 0 {
            return bufio_LineResult(line, false, res.err)
        }
        if line[line.length() - 1] == 10 {
            let mut drop = 1
            if line.length() > 1 && line[line.length() - 2] == 13 {
                drop = 2
            }
            line = bufio_slice_copy(line, 0, line.length() - drop)
        }
        return bufio_LineResult(line, false, null)
    }

    /// read_bytes reads until the first occurrence of delim in the input,
    /// returning a copy of the data up to and including the delimiter.  If it
    /// encounters an error before finding a delimiter, it returns the data read
    /// before the error and the error itself.
    public function read_bytes(delim: integer) -> io_BytesResult {
        let out: [integer] = []
        loop {
            let res = this.read_slice(delim)
            let mut i = 0
            while i < res.value.length() {
                out.push(res.value[i])
                i = i + 1
            }
            if res.err == null {
                return io_BytesResult(out, null)
            }
            if res.err != bufio_ErrBufferFull {
                return io_BytesResult(out, res.err)
            }
        }
    }

    /// read_string reads until the first occurrence of delim in the input,
    /// returning a string containing the data up to and including the
    /// delimiter.
    public function read_string(delim: integer) -> bufio_StringResult {
        let res = this.read_bytes(delim)
        return bufio_StringResult(bufio_bytes_text(res.value), res.err)
    }

    /// write_to implements io.WriterTo.  If the underlying reader supports
    /// WriterTo this calls it without buffering; otherwise, if the writer
    /// supports ReaderFrom, it uses that; otherwise it copies through the
    /// buffer.
    public function write_to(w: io_Writer) -> io_CopyResult {
        this.last_byte = -1
        this.last_rune_size = -1
        let mut total = 0
        if this.r < this.w {
            let res = this.write_buf(w)
            total = total + res.written
            if res.err != null {
                return io_CopyResult(total, res.err)
            }
        }
        if this.rd != null && this.rd.has_write_to {
            let g = this.rd.write_to_fn
            let res = g(this.rd.ctx, w)
            total = total + res.written
            return io_CopyResult(total, res.err)
        }
        if w.has_read_from {
            let g = w.read_from_fn
            let res = g(w.ctx, this.rd)
            total = total + res.written
            return io_CopyResult(total, res.err)
        }
        if this.w - this.r < this.buf.length() {
            this.fill()
        }
        while this.r < this.w {
            let res = this.write_buf(w)
            total = total + res.written
            if res.err != null {
                return io_CopyResult(total, res.err)
            }
            this.fill()
        }
        if this.err == io_EOF {
            this.err = null
        }
        return io_CopyResult(total, this.read_err())
    }

    /// write_buf writes the Reader's buffer to the writer.
    function write_buf(w: io_Writer) -> io_CopyResult {
        let res = w.write(this.buf, this.r, this.w - this.r)
        if res.n < 0 {
            this.err = bufio_ErrNegativeWrite
            return io_CopyResult(0, this.err)
        }
        this.r = this.r + res.n
        return io_CopyResult(res.n, res.err)
    }
}

// ---- Reader construction and adapters --------------------------------------

/// new_reader_size returns a new Reader whose buffer has at least the
/// specified size.  If the argument is already a Reader with a large enough
/// buffer, it returns that Reader.
export function bufio_new_reader_size(rd: io_Reader, size: integer) -> bufio_Reader {
    if rd != null && rd.read_fn == bufio_reader_read {
        let b = rd.ctx as bufio_Reader
        if b.buf.length() >= size {
            return b
        }
    }
    let mut want = size
    if want < bufio_min_read_buffer_size {
        want = bufio_min_read_buffer_size
    }
    let r = bufio_Reader()
    r.reset_with(bufio_make_bytes(want), rd)
    return r
}

/// new_reader returns a new Reader whose buffer has the default size.  If the
/// argument is already a Reader with a large enough buffer, it returns that
/// Reader.
export function bufio_new_reader(rd: io_Reader) -> bufio_Reader {
    return bufio_new_reader_size(rd, bufio_DefaultBufSize)
}

function bufio_reader_read(ctx: *(), buf: [integer], off: integer, n: integer) -> io_Result {
    let b = ctx as bufio_Reader
    return b.read(buf, off, n)
}

function bufio_reader_write_to(ctx: *(), w: io_Writer) -> io_CopyResult {
    let b = ctx as bufio_Reader
    return b.write_to(w)
}

/// reader_as_reader presents a bufio.Reader as an io.Reader that also
/// advertises WriterTo.
export function bufio_reader_as_reader(b: bufio_Reader) -> io_Reader {
    let r = io_Reader(b as *(), bufio_reader_read)
    r.has_write_to = true
    r.write_to_fn = bufio_reader_write_to
    return r
}

// ---- Writer ----------------------------------------------------------------

/// Writer implements buffering for an io.Writer object.  If an error occurs
/// writing to a Writer, no more data will be accepted and all subsequent
/// writes, and flush, will return the error.
export class bufio_Writer {
    public let mutable err: errors_Error
    public let mutable buf: [integer]
    public let mutable n: integer
    public let mutable wr: io_Writer

    /// The zero value of Writer (Go's `Writer{}`).
    public new() {
        let empty: [integer] = []
        this.err = null
        this.buf = empty
        this.n = 0
        this.wr = null
    }

    /// size returns the size of the underlying buffer in bytes.
    public function size() -> integer {
        return this.buf.length()
    }

    /// reset discards any unflushed buffered data, clears any error, and
    /// resets the writer to write its output to w.  Calling reset on the zero
    /// value initializes the buffer to the default size.  Resetting a Writer
    /// to itself does nothing.
    public function reset(w: io_Writer) {
        if w != null && w.ctx == (this as *()) && w.write_fn == bufio_writer_write {
            return
        }
        if this.buf.length() == 0 {
            this.buf = bufio_make_bytes(bufio_DefaultBufSize)
        }
        this.err = null
        this.n = 0
        this.wr = w
    }

    /// flush writes any buffered data to the underlying io.Writer.
    public function flush() -> errors_Error {
        if this.err != null {
            return this.err
        }
        if this.n == 0 {
            return null
        }
        let res = this.wr.write(this.buf, 0, this.n)
        let mut err = res.err
        if res.n < this.n && err == null {
            err = io_ErrShortWrite
        }
        if err != null {
            if res.n > 0 && res.n < this.n {
                bufio_copy_into(this.buf, 0, this.buf, res.n, this.n - res.n)
            }
            this.n = this.n - res.n
            this.err = err
            return err
        }
        this.n = 0
        return null
    }

    /// available returns how many bytes are unused in the buffer.
    public function available() -> integer {
        return this.buf.length() - this.n
    }

    /// buffered returns the number of bytes written into the current buffer.
    public function buffered() -> integer {
        return this.n
    }

    /// write writes the contents of p[off:off+n] into the buffer.  It returns
    /// the number of bytes written; if that is less than n, an error explains
    /// why the write is short.
    public function write(p: [integer], off: integer, n: integer) -> io_Result {
        let mut nn = 0
        let mut pos = off
        let mut rem = n
        while rem > this.available() && this.err == null {
            let mut k = 0
            if this.buffered() == 0 {
                // Large write, empty buffer: write directly from p.
                let res = this.wr.write(p, pos, rem)
                k = res.n
                this.err = res.err
            } else {
                k = this.available()
                if k > rem {
                    k = rem
                }
                bufio_copy_into(this.buf, this.n, p, pos, k)
                this.n = this.n + k
                this.flush()
            }
            nn = nn + k
            pos = pos + k
            rem = rem - k
        }
        if this.err != null {
            return io_Result(nn, this.err)
        }
        bufio_copy_into(this.buf, this.n, p, pos, rem)
        this.n = this.n + rem
        nn = nn + rem
        return io_Result(nn, null)
    }

    /// write_byte writes a single byte.
    public function write_byte(c: integer) -> errors_Error {
        if this.err != null {
            return this.err
        }
        if this.available() <= 0 && this.flush() != null {
            return this.err
        }
        this.buf[this.n] = c & 0xFF
        this.n = this.n + 1
        return null
    }

    /// write_rune writes a single Unicode code point, returning the number of
    /// bytes written and any error.
    public function write_rune(r: integer) -> io_Result {
        // Compare as an unsigned value to handle negative runes, as Go does.
        if r >= 0 && r < 0x80 {
            let e = this.write_byte(r)
            if e != null {
                return io_Result(0, e)
            }
            return io_Result(1, null)
        }
        if this.err != null {
            return io_Result(0, this.err)
        }
        let mut avail = this.available()
        if avail < 4 {
            this.flush()
            if this.err != null {
                return io_Result(0, this.err)
            }
            avail = this.available()
            if avail < 4 {
                // Can only happen if the buffer is very small.
                return this.write_string(bufio_rune_string(r))
            }
        }
        let size = bufio_encode_rune(this.buf, this.n, r)
        this.n = this.n + size
        return io_Result(size, null)
    }

    /// write_string writes a string.  It returns the number of bytes written;
    /// if that is less than the string length, an error explains the short
    /// write.
    public function write_string(s: string) -> io_Result {
        if this.err != null {
            return io_Result(0, this.err)
        }
        let total = string_length(s)
        let bytes = io_string_bytes(s)
        if total <= this.available() {
            // Fast path: the whole string fits in the buffer.
            bufio_copy_into(this.buf, this.n, bytes, 0, total)
            this.n = this.n + total
            return io_Result(total, null)
        }
        let sw_ok = this.wr != null && this.wr.has_string_writer
        let mut written = 0
        let mut off = 0
        let mut tail = s
        if sw_ok && this.buffered() == 0 {
            // Large write, empty buffer, and the underlying writer supports
            // WriteString: forward the write to it.
            let sw = this.wr.string_write_fn
            let res = sw(this.wr.ctx, tail)
            if res.n == total || res.err != null {
                this.err = res.err
                return io_Result(res.n, res.err)
            }
            written = res.n
            off = res.n
            tail = tail.substring(off, total)
        }
        loop {
            let mut k = 0
            if sw_ok && this.buffered() == 0 {
                let sw = this.wr.string_write_fn
                let res = sw(this.wr.ctx, tail)
                k = res.n
                if res.err != null {
                    this.err = res.err
                }
            } else {
                let avail = this.available()
                k = total - off
                if k > avail {
                    k = avail
                }
                bufio_copy_into(this.buf, this.n, bytes, off, k)
                this.n = this.n + k
                this.flush()
            }
            written = written + k
            off = off + k
            tail = tail.substring(off, total)
            if total - off <= this.available() || this.err != null {
                break
            }
        }
        if this.err != null {
            return io_Result(written, this.err)
        }
        let k2 = total - off
        bufio_copy_into(this.buf, this.n, bytes, off, k2)
        this.n = this.n + k2
        written = written + k2
        return io_Result(written, null)
    }

    /// read_from implements io.ReaderFrom.  If the underlying writer supports
    /// ReadFrom it calls it; otherwise, if there is buffered data, it fills and
    /// writes the buffer first.
    public function read_from(r: io_Reader) -> io_CopyResult {
        if this.err != null {
            return io_CopyResult(0, this.err)
        }
        let rf_ok = this.wr != null && this.wr.has_read_from
        let mut total = 0
        let mut err: errors_Error = null
        loop {
            if this.available() == 0 {
                let e1 = this.flush()
                if e1 != null {
                    return io_CopyResult(total, e1)
                }
            }
            if rf_ok && this.buffered() == 0 {
                let rf = this.wr.read_from_fn
                let res = rf(this.wr.ctx, r)
                this.err = res.err
                total = total + res.written
                return io_CopyResult(total, res.err)
            }
            let mut m = 0
            let mut nr = 0
            while nr < bufio_max_consecutive_empty_reads {
                let res = r.read(this.buf, this.n, this.available())
                m = res.n
                err = res.err
                if m != 0 || err != null {
                    break
                }
                nr = nr + 1
            }
            if nr == bufio_max_consecutive_empty_reads {
                return io_CopyResult(total, io_ErrNoProgress)
            }
            this.n = this.n + m
            total = total + m
            if err != null {
                break
            }
        }
        if err == io_EOF {
            // If we filled the buffer exactly, flush preemptively.
            if this.available() == 0 {
                err = this.flush()
            } else {
                err = null
            }
        }
        return io_CopyResult(total, err)
    }
}

// ---- Writer construction and adapters --------------------------------------

/// new_writer_size returns a new Writer whose buffer has at least the
/// specified size.  If the argument is already a Writer with a large enough
/// buffer, it returns that Writer.
export function bufio_new_writer_size(w: io_Writer, size: integer) -> bufio_Writer {
    if w != null && w.write_fn == bufio_writer_write {
        let b = w.ctx as bufio_Writer
        if b.buf.length() >= size {
            return b
        }
    }
    let mut want = size
    if want <= 0 {
        want = bufio_DefaultBufSize
    }
    let b = bufio_Writer()
    b.buf = bufio_make_bytes(want)
    b.wr = w
    return b
}

/// new_writer returns a new Writer whose buffer has the default size.  If the
/// argument is already a Writer with a large enough buffer, it returns that
/// Writer.
export function bufio_new_writer(w: io_Writer) -> bufio_Writer {
    return bufio_new_writer_size(w, bufio_DefaultBufSize)
}

function bufio_writer_write(ctx: *(), buf: [integer], off: integer, n: integer) -> io_Result {
    let b = ctx as bufio_Writer
    return b.write(buf, off, n)
}

function bufio_writer_write_string(ctx: *(), s: string) -> io_Result {
    let b = ctx as bufio_Writer
    return b.write_string(s)
}

function bufio_writer_read_from(ctx: *(), r: io_Reader) -> io_CopyResult {
    let b = ctx as bufio_Writer
    return b.read_from(r)
}

/// writer_as_writer presents a bufio.Writer as an io.Writer that advertises
/// StringWriter and ReaderFrom.
export function bufio_writer_as_writer(b: bufio_Writer) -> io_Writer {
    let w = io_Writer(b as *(), bufio_writer_write)
    w.has_string_writer = true
    w.string_write_fn = bufio_writer_write_string
    w.has_read_from = true
    w.read_from_fn = bufio_writer_read_from
    return w
}

// ---- ReadWriter ------------------------------------------------------------

/// ReadWriter stores a Reader and a Writer and implements io.ReadWriter.
export class bufio_ReadWriter {
    public let mutable reader: bufio_Reader
    public let mutable writer: bufio_Writer
    public new(reader: bufio_Reader, writer: bufio_Writer) {
        this.reader = reader
        this.writer = writer
    }
    public function read(p: [integer], off: integer, n: integer) -> io_Result {
        return this.reader.read(p, off, n)
    }
    public function write(p: [integer], off: integer, n: integer) -> io_Result {
        return this.writer.write(p, off, n)
    }
    public function write_string(s: string) -> io_Result {
        return this.writer.write_string(s)
    }
    public function flush() -> errors_Error {
        return this.writer.flush()
    }
}

/// new_read_writer allocates a new ReadWriter that dispatches to r and w.
export function bufio_new_read_writer(r: bufio_Reader, w: bufio_Writer) -> bufio_ReadWriter {
    return bufio_ReadWriter(r, w)
}

// ---- Scanner ---------------------------------------------------------------

/// Scanner provides a convenient interface for reading data such as a file of
/// newline-delimited lines of text.  Successive calls to scan step through the
/// tokens of a file, as specified by a split function.  The default breaks the
/// input into lines with line termination stripped.
export class bufio_Scanner {
    /// The reader provided by the client.
    public let mutable r: io_Reader
    /// The function that splits the tokens.
    public let mutable split_fn: ([integer], integer, integer, boolean) -> bufio_SplitResult
    /// Maximum size of a token.
    public let mutable max_token_size: integer
    /// Last token returned by split (null when none).
    public let mutable token: [integer]
    /// Buffer used as argument to split.
    public let mutable buf: [integer]
    /// First non-processed byte in buf.
    public let mutable start: integer
    /// End of data in buf.
    public let mutable end: integer
    /// Sticky error.
    public let mutable err: errors_Error
    /// Count of successive empty tokens.
    public let mutable empties: integer
    /// scan has been called; the buffer is in use.
    public let mutable scan_called: boolean
    /// Scanning has finished.
    public let mutable done: boolean

    public new(r: io_Reader) {
        let empty: [integer] = []
        this.r = r
        this.split_fn = bufio_scan_lines
        this.max_token_size = bufio_MaxScanTokenSize
        this.token = null
        this.buf = empty
        this.start = 0
        this.end = 0
        this.err = null
        this.empties = 0
        this.scan_called = false
        this.done = false
    }

    /// err returns the first non-EOF error encountered by the Scanner.
    public function err() -> errors_Error {
        if this.err == io_EOF {
            return null
        }
        return this.err
    }

    /// err_or_eof is export_test.go's ErrOrEOF: like err, but returns EOF.
    public function err_or_eof() -> errors_Error {
        return this.err
    }

    /// bytes returns the most recent token generated by scan.  It is a copy,
    /// so it remains valid after the next scan.
    public function bytes() -> [integer] {
        return this.token
    }

    /// text returns the most recent token as a string.
    public function text() -> string {
        if this.token == null {
            return ""
        }
        return bufio_bytes_text(this.token)
    }

    /// scan advances to the next token, available through bytes or text.  It
    /// returns false when there are no more tokens, either at end of input or
    /// on error.  After scan returns false, subsequent calls return false.
    public function scan() -> boolean {
        if this.done {
            return false
        }
        this.scan_called = true
        loop {
            // See if we can get a token with what we already have.  If we have
            // run out of data but have an error, give the split function a
            // chance to recover any remaining, possibly empty, token.
            if this.end > this.start || this.err != null {
                let g = this.split_fn
                let res = g(this.buf, this.start, this.end, this.err != null)
                if res.err != null {
                    if res.err == bufio_ErrFinalToken {
                        this.token = res.token
                        this.done = true
                        // A non-null token means scanning stops with a
                        // trailing token, so report it.
                        return res.token != null
                    }
                    this.set_err(res.err)
                    this.done = true
                    return false
                }
                if !this.advance(res.advance) {
                    this.done = true
                    return false
                }
                this.token = res.token
                if res.token != null {
                    if this.err == null || res.advance > 0 {
                        this.empties = 0
                    } else {
                        // Returning tokens without advancing input at EOF.
                        this.empties = this.empties + 1
                        if this.empties > bufio_max_consecutive_empty_reads {
                            // Go panics here; surface a sticky error instead.
                            this.set_err(bufio_ErrTooManyEmptyTokens)
                            this.done = true
                            return false
                        }
                    }
                    return true
                }
            }
            // We cannot generate a token with what we hold.  If we have
            // already hit EOF or an I/O error, we are done.
            if this.err != null {
                this.start = 0
                this.end = 0
                this.done = true
                return false
            }
            // Shift data to the beginning of the buffer if there is lots of
            // empty space or space is needed.
            if this.start > 0 && (this.end == this.buf.length() || this.start > this.buf.length() / 2) {
                bufio_copy_into(this.buf, 0, this.buf, this.start, this.end - this.start)
                this.end = this.end - this.start
                this.start = 0
            }
            // Is the buffer full?  If so, resize.
            if this.end == this.buf.length() {
                if this.buf.length() >= this.max_token_size {
                    this.set_err(bufio_ErrTooLong)
                    this.done = true
                    return false
                }
                let mut new_size = this.buf.length() * 2
                if new_size == 0 {
                    new_size = bufio_start_buf_size
                }
                if new_size > this.max_token_size {
                    new_size = this.max_token_size
                }
                let new_buf = bufio_make_bytes(new_size)
                bufio_copy_into(new_buf, 0, this.buf, this.start, this.end - this.start)
                this.buf = new_buf
                this.end = this.end - this.start
                this.start = 0
            }
            // Finally we can read some input.  Guard against a misbehaving
            // Reader.
            let mut have_read = false
            let mut loop_n = 0
            loop {
                let res = this.r.read(this.buf, this.end, this.buf.length() - this.end)
                if res.n < 0 || this.buf.length() - this.end < res.n {
                    this.set_err(bufio_ErrBadReadCount)
                    break
                }
                this.end = this.end + res.n
                if res.err != null {
                    this.set_err(res.err)
                    break
                }
                if res.n > 0 {
                    this.empties = 0
                    have_read = true
                    break
                }
                loop_n = loop_n + 1
                if loop_n > bufio_max_consecutive_empty_reads {
                    this.set_err(io_ErrNoProgress)
                    break
                }
            }
            if have_read {
                continue
            }
        }
    }

    /// advance consumes n bytes of the buffer and reports whether the advance
    /// was legal.
    function advance(n: integer) -> boolean {
        if n < 0 {
            this.set_err(bufio_ErrNegativeAdvance)
            return false
        }
        if n > this.end - this.start {
            this.set_err(bufio_ErrAdvanceTooFar)
            return false
        }
        this.start = this.start + n
        return true
    }

    /// set_err records the first error encountered (EOF may be replaced).
    function set_err(e: errors_Error) {
        if this.err == null || this.err == io_EOF {
            this.err = e
        }
    }

    /// buffer sets the initial buffer and the maximum token size.  Go panics
    /// if this is called after scanning has started; here the call is ignored.
    public function buffer(buf: [integer], max: integer) {
        if this.scan_called {
            return
        }
        this.buf = buf
        this.max_token_size = max
    }

    /// split sets the split function for the Scanner.  Go panics if this is
    /// called after scanning has started; here the call is ignored.
    public function split(f: ([integer], integer, integer, boolean) -> bufio_SplitResult) {
        if this.scan_called {
            return
        }
        this.split_fn = f
    }

    /// max_token_size_set is export_test.go's MaxTokenSize: it shrinks or
    /// grows the buffer so tests can exercise ErrTooLong cheaply.
    public function max_token_size_set(n: integer) {
        if n < 4 || n > 1000000000 {
            return
        }
        if n < this.buf.length() {
            this.buf = bufio_make_bytes(n)
        }
        this.max_token_size = n
    }
}

/// new_scanner returns a new Scanner to read from r.  The split function
/// defaults to scan_lines.
export function bufio_new_scanner(r: io_Reader) -> bufio_Scanner {
    return bufio_Scanner(r)
}

// ---- split functions -------------------------------------------------------

/// is_space reports whether the character is a Unicode white space character.
/// This is Go's bufio.isSpace, exported by export_test.go for its table test.
export function bufio_is_space(r: integer) -> boolean {
    return unicode_is_space(r)
}

/// scan_bytes is a split function that returns each byte as a token.
export function bufio_scan_bytes(data: [integer], start: integer, end: integer, at_eof: boolean) -> bufio_SplitResult {
    if at_eof && end == start {
        return bufio_SplitResult(0, null, null)
    }
    return bufio_SplitResult(1, bufio_slice_copy(data, start, start + 1), null)
}

/// scan_runes is a split function that returns each UTF-8-encoded rune as a
/// token.  Erroneous encodings translate to U+FFFD = "\xef\xbf\xbd".  Because
/// of the scan interface, the client cannot distinguish correctly encoded
/// replacement runes from encoding errors.
export function bufio_scan_runes(data: [integer], start: integer, end: integer, at_eof: boolean) -> bufio_SplitResult {
    if at_eof && end == start {
        return bufio_SplitResult(0, null, null)
    }
    // Fast path 1: ASCII.
    if (data[start] & 0xFF) < 0x80 {
        return bufio_SplitResult(1, bufio_slice_copy(data, start, start + 1), null)
    }
    // Fast path 2: correct UTF-8 decode without error.  A width of one for a
    // non-ASCII lead byte means an error.
    let out: [integer] = []
    out.push(0)
    bufio_decode_rune(data, start, end, out)
    let width = out[0]
    if width > 1 {
        return bufio_SplitResult(width, bufio_slice_copy(data, start, start + width), null)
    }
    // We know it is an error: width == 1 and the rune is U+FFFD.  Decide
    // whether it is merely incomplete by checking for a full rune.
    if !at_eof && !bufio_full_rune(data, start, end) {
        // Incomplete: get more bytes.
        return bufio_SplitResult(0, null, null)
    }
    // A real encoding error: return a properly encoded error rune but advance
    // only one byte, matching a range loop over a mis-encoded string.
    let tok: [integer] = []
    tok.push(0xEF)
    tok.push(0xBF)
    tok.push(0xBD)
    return bufio_SplitResult(1, tok, null)
}

/// bufio_drop_cr returns a copy of data[start:end] with a terminal '\r'
/// removed.
function bufio_drop_cr(data: [integer], start: integer, end: integer) -> [integer] {
    if end > start && data[end - 1] == 13 {
        return bufio_slice_copy(data, start, end - 1)
    }
    return bufio_slice_copy(data, start, end)
}

/// scan_lines is a split function that returns each line of text, stripped of
/// any trailing end-of-line marker.  The returned line may be empty; the
/// marker is one optional carriage return followed by one mandatory newline.
/// The last non-empty line of input is returned even without a newline.
export function bufio_scan_lines(data: [integer], start: integer, end: integer, at_eof: boolean) -> bufio_SplitResult {
    if at_eof && end == start {
        return bufio_SplitResult(0, null, null)
    }
    let i = bufio_index_byte(data, start, end, 10)
    if i >= 0 {
        // A full newline-terminated line.
        return bufio_SplitResult(i + 1 - start, bufio_drop_cr(data, start, i), null)
    }
    // If we are at EOF, we have a final, non-terminated line.  Return it.
    if at_eof {
        return bufio_SplitResult(end - start, bufio_drop_cr(data, start, end), null)
    }
    // Request more data.
    return bufio_SplitResult(0, null, null)
}

/// scan_words is a split function that returns each space-separated word of
/// text, with surrounding spaces deleted.  It never returns an empty string.
export function bufio_scan_words(data: [integer], start: integer, end: integer, at_eof: boolean) -> bufio_SplitResult {
    // Skip leading spaces.
    let mut word_start = start
    let mut width = 0
    let out: [integer] = []
    out.push(0)
    while word_start < end {
        let r = bufio_decode_rune(data, word_start, end, out)
        width = out[0]
        if !bufio_is_space(r) {
            break
        }
        word_start = word_start + width
    }
    // Scan until a space, marking the end of the word.
    let mut i = word_start
    while i < end {
        let r = bufio_decode_rune(data, i, end, out)
        width = out[0]
        if bufio_is_space(r) {
            return bufio_SplitResult(i + width - start, bufio_slice_copy(data, word_start, i), null)
        }
        i = i + width
    }
    // If we are at EOF, we have a final, non-empty, non-terminated word.
    if at_eof && end > word_start {
        return bufio_SplitResult(end - start, bufio_slice_copy(data, word_start, end), null)
    }
    // Request more data, but consume the leading spaces so we do not loop.
    return bufio_SplitResult(word_start - start, null, null)
}
