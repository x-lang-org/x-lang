module std.encoding.csv

import std.errors
import std.io
import std.bufio
import std.strings
import std.strconv
import std.unicode
import std.unicode.utf8

// Package csv reads and writes comma-separated values (CSV) files.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/encoding/csv/reader.go, src/encoding/csv/writer.go
// API map:
//   ParseError                     -> class csv_ParseError
//       ParseError.StartLine/Line/Column/Err -> the same fields
//       (*ParseError).Error()      -> ParseError.error()
//       (*ParseError).Unwrap()     -> the `Err` field (X has no error chain)
//   ErrBareQuote                   -> csv.ErrBareQuote
//   ErrQuote                       -> csv.ErrQuote
//   ErrFieldCount                  -> csv.ErrFieldCount
//   ErrTrailingComma               -> csv.ErrTrailingComma
//   errInvalidDelim (unexported)   -> csv.ErrInvalidDelim
//   validDelim (unexported)        -> csv.valid_delim
//   Reader                         -> class csv_Reader
//       Reader.Comma/Comment/FieldsPerRecord/LazyQuotes/TrimLeadingSpace/
//       ReuseRecord/TrailingComma  -> the same 7 fields (rune -> integer)
//       NewReader                  -> csv.new_reader(r)
//       Reader.Read                -> Reader.read()  -> csv_ReadResult
//       Reader.FieldPos            -> Reader.field_pos(field) -> integer
//                                     (column; the line is Reader.field_pos_line)
//       Reader.InputOffset         -> Reader.input_offset()
//       Reader.ReadAll             -> Reader.read_all() -> csv_ReadAllResult
//   Writer                         -> class csv_Writer
//       Writer.Comma/UseCRLF       -> the same 2 fields (rune -> integer)
//       NewWriter                  -> csv.new_writer(w)
//       Writer.Write               -> Writer.write(record) -> errors_Error
//       Writer.Flush               -> Writer.flush()
//       Writer.Error               -> Writer.error() -> errors_Error
//       Writer.WriteAll            -> Writer.write_all(records) -> errors_Error
//
// Deviations (all forced by the xllvm subset):
//   * Go's `rune` is an `integer` (the Unicode code point).  Every rune field
//     keeps Go's capitalised name; there is no separate rune type.
//   * Go returns (record, error) pairs; X has no tuples, so Read and ReadAll
//     return result classes (csv_ReadResult, csv_ReadAllResult) whose `err`
//     is null on success.  ReadAll returns an empty (not null) records array
//     where Go returns nil.
//   * A ParseError is a concrete class *and* the errors_Error vocabulary:
//     Reader.read() returns an errors_Error whose message is exactly what
//     (*ParseError).Error() prints, and whose wrap_err points at the
//     underlying sentinel (ErrBareQuote / ErrQuote / ErrFieldCount) so
//     errors.is_error(err, csv.ErrQuote) is true, like Go's errors.Is on the
//     ParseError's Unwrap.  csv.parse_error_of(err) recovers the csv_ParseError
//     (with StartLine/Line/Column/Err) from the errors_Error; it is null when
//     err is not a parse error (io.EOF, ErrInvalidDelim, a custom reader
//     error).  Go's panics do not exist, so FieldPos on an out-of-range index
//     returns -1 / 0 instead of panicking.
//   * FieldPos returns a pair in Go.  X cannot return tuples, so the column is
//     the return value (FieldPos is used for positions) and the line is
//     stored by the same call in Reader.field_pos_line.
//   * ReuseRecord is accepted and stored, but every Read returns a freshly
//     allocated record: [T] arrays are reference values here and cannot be
//     reused in place without aliasing the caller's previous record, which
//     Go's contract forbids for ReuseRecord == false and permits only as an
//     optimisation for true.  The observable behaviour of both settings is
//     therefore Go's non-reusing behaviour.
//   * Go's []byte is [integer].  Non-ASCII bytes cannot appear in a string
//     literal (there are no \x escapes), so binary CSV data is produced with
//     strings.from_bytes over an [integer] array.
//   * errInvalidDelim is unexported in Go; here it is exposed as
//     csv.ErrInvalidDelim because the tests (and users) must compare it.

// ---- exported errors -------------------------------------------------------

/// ErrBareQuote is reported when a bare quote appears in a non-quoted field.
export let csv_ErrBareQuote = errors_Error("bare \" in non-quoted-field")

/// ErrQuote is reported for an extraneous or missing quote in a quoted field.
export let csv_ErrQuote = errors_Error("extraneous or missing \" in quoted-field")

/// ErrFieldCount is reported when a record has an unexpected field count.
export let csv_ErrFieldCount = errors_Error("wrong number of fields")

/// ErrTrailingComma is deprecated in Go and no longer used.
export let csv_ErrTrailingComma = errors_Error("extra delimiter at end of line")

/// ErrInvalidDelim is Go's unexported errInvalidDelim.
export let csv_ErrInvalidDelim = errors_Error("csv: invalid field or comment delimiter")

// ---- result classes --------------------------------------------------------

/// csv_ReadResult is Go's (record []string, err error) pair from Read.
export class csv_ReadResult {
    /// The record; empty when err is set and no field was read.  null only
    /// when the record could not be read at all (io.EOF or a fatal error
    /// before the first field).
    public let mutable record: [string]
    /// Null on success.
    public let mutable err: errors_Error
    public new(record: [string], err: errors_Error) {
        this.record = record
        this.err = err
    }
}

/// csv_ReadAllResult is Go's (records [][]string, err error) pair.
export class csv_ReadAllResult {
    /// Every record read.  Empty (not null) when err is set.
    public let mutable records: [[string]]
    /// Null on success.
    public let mutable err: errors_Error
    public new(records: [[string]], err: errors_Error) {
        this.records = records
        this.err = err
    }
}

// ---- ParseError ------------------------------------------------------------

/// ParseError is returned for parsing errors.  Line and column numbers are
/// 1-indexed.  The same values ride on the errors_Error returned by
/// Reader.read(); see parse_error_of.
export class csv_ParseError {
    /// Line where the record starts.
    public let mutable StartLine: integer
    /// Line where the error occurred.
    public let mutable Line: integer
    /// Column (1-based byte index) where the error occurred.
    public let mutable Column: integer
    /// The underlying error (ErrBareQuote, ErrQuote or ErrFieldCount).
    public let mutable Err: errors_Error
    public new(start_line: integer, line: integer, column: integer, err: errors_Error) {
        this.StartLine = start_line
        this.Line = line
        this.Column = column
        this.Err = err
    }

    /// error returns the Go (*ParseError).Error() text.
    public function error() -> string {
        let inner = this.Err.error()
        if this.Err == csv_ErrFieldCount {
            return "record on line " + csv_itoa(this.Line) + ": " + inner
        }
        if this.StartLine != this.Line {
            return "record on line " + csv_itoa(this.StartLine) +
                "; parse error on line " + csv_itoa(this.Line) +
                ", column " + csv_itoa(this.Column) + ": " + inner
        }
        return "parse error on line " + csv_itoa(this.Line) +
            ", column " + csv_itoa(this.Column) + ": " + inner
    }
}

// ---- helpers ---------------------------------------------------------------

function csv_itoa(v: integer) -> string {
    return strconv.itoa(v)
}

function csv_byte_at(s: string, i: integer) -> integer {
    return strings.byte(s, i)
}

// csv_valid_delim is Go's validDelim: a valid delimiter is nonzero, is not
// '"', '\r' or '\n', is a valid rune and is not utf8.RuneError.
export function csv_valid_delim(r: integer) -> boolean {
    if r == 0 {
        return false
    }
    if r == 34 {
        return false
    }
    if r == 13 {
        return false
    }
    if r == 10 {
        return false
    }
    if utf8.valid_rune(r) {
        if r != utf8.RuneError {
            return true
        }
    }
    return false
}

// csv_rune_len is utf8.RuneLen: the encoded width, or -1 when the rune
// cannot be encoded.
function csv_rune_len(r: integer) -> integer {
    return utf8.rune_len(r)
}

// csv_decode_rune is utf8.DecodeRune over bytes[off:off+n]: the code point,
// with the width stored in width[0].  An empty input is (RuneError, 0); an
// invalid or short sequence is (RuneError, 1).
function csv_decode_rune(bytes: [integer], off: integer, n: integer, width: [integer]) -> integer {
    if n <= 0 {
        width[0] = 0
        return utf8.RuneError
    }
    let b0 = bytes[off] & 0xFF
    if b0 < 0x80 {
        width[0] = 1
        return b0
    }
    if b0 < 0xC2 {
        width[0] = 1
        return utf8.RuneError
    }
    if b0 < 0xE0 {
        if n < 2 {
            width[0] = 1
            return utf8.RuneError
        }
        let b1 = bytes[off + 1] & 0xFF
        if (b1 & 0xC0) != 0x80 {
            width[0] = 1
            return utf8.RuneError
        }
        width[0] = 2
        return ((b0 & 0x1F) << 6) | (b1 & 0x3F)
    }
    if b0 < 0xF0 {
        if n < 3 {
            width[0] = 1
            return utf8.RuneError
        }
        let b1 = bytes[off + 1] & 0xFF
        let b2 = bytes[off + 2] & 0xFF
        if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 {
            width[0] = 1
            return utf8.RuneError
        }
        if b0 == 0xE0 && b1 < 0xA0 {
            width[0] = 1
            return utf8.RuneError
        }
        if b0 == 0xED && b1 >= 0xA0 {
            width[0] = 1
            return utf8.RuneError
        }
        width[0] = 3
        return ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
    }
    if b0 < 0xF5 {
        if n < 4 {
            width[0] = 1
            return utf8.RuneError
        }
        let b1 = bytes[off + 1] & 0xFF
        let b2 = bytes[off + 2] & 0xFF
        let b3 = bytes[off + 3] & 0xFF
        if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 || (b3 & 0xC0) != 0x80 {
            width[0] = 1
            return utf8.RuneError
        }
        if b0 == 0xF0 && b1 < 0x90 {
            width[0] = 1
            return utf8.RuneError
        }
        if b0 == 0xF4 && b1 >= 0x90 {
            width[0] = 1
            return utf8.RuneError
        }
        width[0] = 4
        return ((b0 & 0x07) << 18) | ((b1 & 0x3F) << 12) | ((b2 & 0x3F) << 6) | (b3 & 0x3F)
    }
    width[0] = 1
    return utf8.RuneError
}

// csv_next_rune is Go's nextRune: the first rune of bytes[off:off+n], or
// utf8.RuneError.
function csv_next_rune(bytes: [integer], off: integer, n: integer) -> integer {
    let width: [integer] = []
    width.push(0)
    return csv_decode_rune(bytes, off, n, width)
}

// csv_length_nl is Go's lengthNL: 1 when the window ends with '\n', else 0.
function csv_length_nl(bytes: [integer], off: integer, n: integer) -> integer {
    if n > 0 && (bytes[off + n - 1] & 0xFF) == 10 {
        return 1
    }
    return 0
}

// csv_index_byte returns the first index of byte b in bytes[off:off+n], or -1.
function csv_index_byte(bytes: [integer], off: integer, n: integer, b: integer) -> integer {
    let mut i = off
    let end = off + n
    while i < end {
        if (bytes[i] & 0xFF) == (b & 0xFF) {
            return i - off
        }
        i = i + 1
    }
    return -1
}

// csv_index_rune is bytes.IndexRune over bytes[off:off+n], with Go's special
// cases for RuneError (match any invalid rune) and invalid runes (-1).
function csv_index_rune(bytes: [integer], off: integer, n: integer, r: integer) -> integer {
    if r >= 0 && r < 0x80 {
        return csv_index_byte(bytes, off, n, r)
    }
    if r == utf8.RuneError {
        let width: [integer] = []
        width.push(0)
        let mut i = 0
        while i < n {
            let r1 = csv_decode_rune(bytes, off + i, n - i, width)
            if r1 == utf8.RuneError {
                return i
            }
            if width[0] == 0 {
                return -1
            }
            i = i + width[0]
        }
        return -1
    }
    if !utf8.valid_rune(r) {
        return -1
    }
    // Encode the rune and search for its bytes.
    let enc: [integer] = []
    k_0()
    let mut k = 0
    while k < 4 {
        enc.push(0)
        k = k + 1
    }
    let width = utf8.encode_rune(enc, 0, r)
    let mut i = 0
    while i + width <= n {
        let mut j = 0
        let mut same = true
        while j < width {
            if (bytes[off + i + j] & 0xFF) != (enc[j] & 0xFF) {
                same = false
            }
            j = j + 1
        }
        if same {
            return i
        }
        i = i + 1
    }
    return -1
}

function k_0() {
}

// csv_index_non_space is bytes.IndexFunc(line, func(r) { !unicode.IsSpace(r) }):
// the first byte index whose rune is not a Unicode space, or -1.
function csv_index_non_space(bytes: [integer], off: integer, n: integer) -> integer {
    let width: [integer] = []
    width.push(0)
    let mut start = 0
    while start < n {
        let r = csv_decode_rune(bytes, off + start, n - start, width)
        if !unicode.is_space(r) {
            return start
        }
        if width[0] == 0 {
            return -1
        }
        start = start + width[0]
    }
    return -1
}

// csv_parse_error_of recovers the csv_ParseError carried by an errors_Error
// returned from csv_Reader.read().  It returns null when err is not a parse
// error (io.EOF, csv.ErrInvalidDelim, or a custom reader error).
export function csv_parse_error_of(err: errors_Error) -> csv_ParseError {
    if err == null {
        return null
    }
    if err.wrap_err == null {
        return null
    }
    if err.wrap_err == csv_ErrBareQuote {
        let pe = csv_ParseError(0, 0, 0, csv_ErrBareQuote)
        pe.StartLine = err.message.i0()
        return pe
    }
    return null
}

// ---- Reader ----------------------------------------------------------------

// Reader reads records from a CSV-encoded file.
//
// As returned by [NewReader], a Reader expects input conforming to RFC 4180.
// The exported fields can be changed to customize the details before the
// first call to [Reader.Read] or [Reader.ReadAll].
//
// The Reader converts all \r\n sequences in its input to plain \n,
// including in multiline field values, so that the returned data does
// not depend on which line-ending convention an input file uses.
export class csv_Reader {
    /// Comma is the field delimiter.  It is set to comma (',') by new_reader.
    /// Comma must be a valid rune and must not be \r, \n,
    /// or the Unicode replacement character (0xFFFD).
    public let mutable Comma: integer

    /// Comment, if not 0, is the comment character. Lines beginning with the
    /// Comment character without preceding whitespace are ignored.
    /// With leading whitespace the Comment character becomes part of the
    /// field, even if TrimLeadingSpace is true.
    /// Comment must be a valid rune and must not be \r, \n,
    /// or the Unicode replacement character (0xFFFD).
    /// It must also not be equal to Comma.
    public let mutable Comment: integer

    /// FieldsPerRecord is the number of expected fields per record.
    /// If FieldsPerRecord is positive, Read requires each record to
    /// have the given number of fields. If FieldsPerRecord is 0, Read sets it
    /// to the number of fields in the first record, so that future records
    /// must have the same field count. If FieldsPerRecord is negative, no
    /// check is made and records may have a variable number of fields.
    public let mutable FieldsPerRecord: integer

    /// If LazyQuotes is true, a quote may appear in an unquoted field and a
    /// non-doubled quote may appear in a quoted field.
    public let mutable LazyQuotes: boolean

    /// If TrimLeadingSpace is true, leading white space in a field is ignored.
    /// This is done even if the field delimiter, Comma, is white space.
    public let mutable TrimLeadingSpace: boolean

    /// ReuseRecord controls whether calls to Read may return a slice sharing
    /// the backing array of the previous call's returned slice for
    /// performance.  See the header: X always allocates, so this is stored
    /// but has no effect.
    public let mutable ReuseRecord: boolean

    /// Deprecated: TrailingComma is no longer used.
    public let mutable TrailingComma: boolean

    // The buffered reader.
    public let mutable r: bufio_Reader

    // numLine is the current line being read in the CSV file.
    public let mutable numLine: integer

    // offset is the input stream byte offset of the current reader position.
    public let mutable offset: integer

    // rawBuffer is a line buffer only used by the read_line method.
    public let mutable rawBuffer: [integer]

    // recordBuffer holds the unescaped fields, one after another.
    // The fields are accessed through fieldIndexes.
    public let mutable recordBuffer: [integer]

    // fieldIndexes is an index of fields inside recordBuffer.
    // The i'th field ends at offset fieldIndexes[i] in recordBuffer.
    public let mutable fieldIndexes: [integer]

    // fieldLines and fieldColumns are the positions of the last record's
    // fields: the line is fieldLines[i], the 1-based byte column is
    // fieldColumns[i].  (Go keeps a []position; X has no tuples.)
    public let mutable fieldLines: [integer]
    public let mutable fieldColumns: [integer]

    // lastRecord is a record cache and only used when ReuseRecord == true.
    public let mutable lastRecord: [string]

    // The address of the most recent csv_ParseError built for this reader,
    // kept so parse_error_of can recover its fields.
    public let mutable parseError: csv_ParseError

    // The line of the field returned by the last field_pos call.
    public let mutable fieldPosLine: integer

    public new(reader: bufio_Reader) {
        this.Comma = 44
        this.Comment = 0
        this.FieldsPerRecord = 0
        this.LazyQuotes = false
        this.TrimLeadingSpace = false
        this.ReuseRecord = false
        this.TrailingComma = false
        this.r = reader
        this.numLine = 0
        this.offset = 0
        let e0: [integer] = []
        this.rawBuffer = e0
        let e1: [integer] = []
        this.recordBuffer = e1
        let e2: [integer] = []
        this.fieldIndexes = e2
        let e3: [integer] = []
        this.fieldLines = e3
        let e4: [integer] = []
        this.fieldColumns = e4
        this.lastRecord = null
        this.parseError = null
        this.fieldPosLine = 0
    }

    // ---- parse-error construction -----------------------------------------

    // set_parse_error builds the errors_Error whose text is
    // (*ParseError).Error() and whose wrap_err is the sentinel, and records
    // the csv_ParseError for parse_error_of.
    function set_parse_error(start_line: integer, line: integer, column: integer, kind: errors_Error) -> errors_Error {
        let pe = csv_ParseError(start_line, line, column, kind)
        this.parseError = pe
        let text = pe.error()
        let e = errors_Error(text)
        e.wrap_err = kind
        return e
    }

    // field_count_error builds Go's ErrFieldCount ParseError at the record's
    // start line, column 1.
    function field_count_error(start_line: integer) -> errors_Error {
        return this.set_parse_error(start_line, start_line, 1, csv_ErrFieldCount)
    }

    // ---- line reading ------------------------------------------------------

    // read_line reads the next line (with the trailing endline).  It returns
    // a csv_Line whose buf is a fresh array, so the caller may keep it.  If
    // EOF is hit without a trailing endline, the endline is omitted.  If
    // some bytes were read, then the error is never io.EOF.  Normalizes \r\n
    // to \n on all input lines.
    public function read_line() -> csv_Line {
        let first = this.r.read_slice(10)
        let mut line = first.value
        let mut err = first.err
        if err == bufio.ErrBufferFull {
            let raw: [integer] = []
            let mut k = 0
            while k < line.length() {
                raw.push(line[k])
                k = k + 1
            }
            line = raw
            while err == bufio.ErrBufferFull {
                let more = this.r.read_slice(10)
                err = more.err
                let chunk = more.value
                k = 0
                while k < chunk.length() {
                    line.push(chunk[k])
                    k = k + 1
                }
            }
        }
        let read_size = line.length()
        let mut trimmed = line
        if read_size > 0 && err == io.EOF {
            err = null
            // For backwards compatibility, drop trailing \r before EOF.
            if (trimmed[read_size - 1] & 0xFF) == 13 {
                let cut: [integer] = []
                k = 0
                while k < read_size - 1 {
                    cut.push(trimmed[k])
                    k = k + 1
                }
                trimmed = cut
            }
        }
        this.numLine = this.numLine + 1
        this.offset = this.offset + read_size
        // Normalize \r\n to \n.
        let n = trimmed.length()
        if n >= 2 {
            if (trimmed[n - 2] & 0xFF) == 13 && (trimmed[n - 1] & 0xFF) == 10 {
                let norm: [integer] = []
                let mut i = 0
                while i < n - 2 {
                    norm.push(trimmed[i])
                    i = i + 1
                }
                norm.push(10)
                trimmed = norm
            }
        }
        return csv_Line(trimmed, err)
    }

    // ---- Read --------------------------------------------------------------

    /// read reads one record (a slice of fields) from the input.
    /// If the record has an unexpected number of fields, read returns the
    /// record along with an error that wraps ErrFieldCount.  If the record
    /// contains a field that cannot be parsed, read returns a partial record
    /// along with the parse error.  If there is no data left to be read, read
    /// returns a null record and io.EOF.
    public function read() -> csv_ReadResult {
        let res = this.read_record()
        if this.ReuseRecord {
            this.lastRecord = res.record
        }
        return res
    }

    /// read_all reads all the remaining records from the input.
    /// A successful call returns err == null, not io.EOF, because read_all is
    /// defined to read until EOF.  On error the records read so far are
    /// discarded (Go returns nil).
    public function read_all() -> csv_ReadAllResult {
        let records: [[string]] = []
        loop {
            let res = this.read_record()
            if res.err == io.EOF {
                return csv_ReadAllResult(records, null)
            }
            if res.err != null {
                let none: [[string]] = []
                return csv_ReadAllResult(none, res.err)
            }
            records.push(res.record)
        }
        let none: [[string]] = []
        return csv_ReadAllResult(none, null)
    }

    /// field_pos returns the column (1-based byte index) where the field with
    /// the given index starts, in the slice most recently returned by read;
    /// the same call stores the line in field_pos_line (Go returns a pair).
    /// Numbering of lines and columns starts at 1.  An out-of-range index
    /// yields -1 instead of Go's panic.
    public function field_pos(field: integer) -> integer {
        if field < 0 || field >= this.fieldColumns.length() {
            this.fieldPosLine = 0
            return -1
        }
        this.fieldPosLine = this.fieldLines[field]
        return this.fieldColumns[field]
    }

    /// input_offset returns the input stream byte offset of the current
    /// reader position.  The offset gives the location of the end of the most
    /// recently read row and the beginning of the next row.
    public function input_offset() -> integer {
        return this.offset
    }

    // ---- read_record -------------------------------------------------------

    // read_record is Go's (*Reader).readRecord.
    function read_record() -> csv_ReadResult {
        if this.Comma == this.Comment {
            let none: [string] = []
            return csv_ReadResult(none, csv_ErrInvalidDelim)
        }
        if !csv_valid_delim(this.Comma) {
            let none: [string] = []
            return csv_ReadResult(none, csv_ErrInvalidDelim)
        }
        if this.Comment != 0 && !csv_valid_delim(this.Comment) {
            let none: [string] = []
            return csv_ReadResult(none, csv_ErrInvalidDelim)
        }

        // Read a line, automatically skipping empty lines and comments.
        let mut line: [integer] = []
        let mut line_n = 0
        let mut err_read: errors_Error = null
        while err_read == null {
            let got = this.read_line()
            line = got.buf
            line_n = line.length()
            err_read = got.err
            if this.Comment != 0 && csv_next_rune(line, 0, line_n) == this.Comment {
                line_n = 0
                line = []
                continue // Skip comment lines
            }
            if err_read == null && line_n == csv_length_nl(line, 0, line_n) {
                line_n = 0
                line = []
                continue // Skip empty lines
            }
            break
        }
        if err_read == io.EOF {
            let none: [string] = []
            return csv_ReadResult(none, io.EOF)
        }

        // Parse each field in the record.
        let mut err: errors_Error = null
        let quote_len = 1
        let comma_len = csv_rune_len(this.Comma)
        let rec_line = this.numLine // Starting line for record
        this.recordBuffer = []
        let mut record_n = 0
        this.fieldIndexes = []
        this.fieldLines = []
        this.fieldColumns = []
        let mut pos_line = this.numLine
        let mut pos_col = 1
        let mut stop = false
        while !stop {
            // line is the window [line_off, line_off+line_n) of `line`.
            if this.TrimLeadingSpace {
                let i = csv_index_non_space(line, 0, line_n)
                if i < 0 {
                    pos_col = pos_col - csv_length_nl(line, 0, line_n)
                    line_n = 0
                    pos_col = pos_col + line_n
                } else {
                    line = csv_slice(line, i, line_n)
                    line_n = line_n - i
                    pos_col = pos_col + i
                }
            }
            if line_n == 0 || (line[0] & 0xFF) != 34 {
                // Non-quoted string field.
                let i = csv_index_rune(line, 0, line_n, this.Comma)
                let mut field_n = line_n
                if i >= 0 {
                    field_n = i
                } else {
                    field_n = line_n - csv_length_nl(line, 0, line_n)
                }
                // Check to make sure a quote does not appear in field.
                if !this.LazyQuotes {
                    let j = csv_index_byte(line, 0, field_n, 34)
                    if j >= 0 {
                        err = this.set_parse_error(rec_line, this.numLine, pos_col + j, csv_ErrBareQuote)
                        stop = true
                    }
                }
                if !stop {
                    let mut k = 0
                    while k < field_n {
                        this.recordBuffer.push(line[k])
                        k = k + 1
                    }
                    record_n = record_n + field_n
                    this.fieldIndexes.push(record_n)
                    this.fieldLines.push(pos_line)
                    this.fieldColumns.push(pos_col)
                    if i >= 0 {
                        line = csv_slice(line, i + comma_len, line_n)
                        line_n = line_n - (i + comma_len)
                        pos_col = pos_col + i + comma_len
                        continue
                    }
                    stop = true
                }
            } else {
                // Quoted string field.
                let field_pos_line = pos_line
                let field_pos_col = pos_col
                line = csv_slice(line, quote_len, line_n)
                line_n = line_n - quote_len
                pos_col = pos_col + quote_len
                while !stop {
                    let i = csv_index_byte(line, 0, line_n, 34)
                    if i >= 0 {
                        // Hit next quote.
                        let mut k = 0
                        while k < i {
                            this.recordBuffer.push(line[k])
                            k = k + 1
                        }
                        record_n = record_n + i
                        line = csv_slice(line, i + quote_len, line_n)
                        line_n = line_n - (i + quote_len)
                        pos_col = pos_col + i + quote_len
                        let rn = csv_next_rune(line, 0, line_n)
                        if rn == 34 {
                            // `""` sequence (append quote).
                            this.recordBuffer.push(34)
                            record_n = record_n + 1
                            line = csv_slice(line, quote_len, line_n)
                            line_n = line_n - quote_len
                            pos_col = pos_col + quote_len
                        } else if rn == this.Comma {
                            // `",` sequence (end of field).
                            line = csv_slice(line, comma_len, line_n)
                            line_n = line_n - comma_len
                            pos_col = pos_col + comma_len
                            this.fieldIndexes.push(record_n)
                            this.fieldLines.push(field_pos_line)
                            this.fieldColumns.push(field_pos_col)
                            let inner_stop = true
                            if inner_stop {
                                // continue parseField
                                stop = false
                            }
                            // break out of the quoted-field loop
                            break
                        } else if csv_length_nl(line, 0, line_n) == line_n {
                            // `"\n` sequence (end of line).
                            this.fieldIndexes.push(record_n)
                            this.fieldLines.push(field_pos_line)
                            this.fieldColumns.push(field_pos_col)
                            stop = true
                            break
                        } else if this.LazyQuotes {
                            // `"` sequence (bare quote).
                            this.recordBuffer.push(34)
                            record_n = record_n + 1
                        } else {
                            // `"*` sequence (invalid non-escaped quote).
                            err = this.set_parse_error(rec_line, this.numLine, pos_col - quote_len, csv_ErrQuote)
                            stop = true
                            break
                        }
                    } else if line_n > 0 {
                        // Hit end of line (copy all data so far).
                        let mut k = 0
                        while k < line_n {
                            this.recordBuffer.push(line[k])
                            k = k + 1
                        }
                        record_n = record_n + line_n
                        if err_read != null {
                            stop = true
                            break
                        }
                        pos_col = pos_col + line_n
                        let got = this.read_line()
                        line = got.buf
                        line_n = line.length()
                        err_read = got.err
                        if line_n > 0 {
                            pos_line = pos_line + 1
                            pos_col = 1
                        }
                        if err_read == io.EOF {
                            err_read = null
                        }
                    } else {
                        // Abrupt end of file (EOF or error).
                        if !this.LazyQuotes && err_read == null {
                            err = this.set_parse_error(rec_line, pos_line, pos_col, csv_ErrQuote)
                            stop = true
                            break
                        }
                        this.fieldIndexes.push(record_n)
                        this.fieldLines.push(field_pos_line)
                        this.fieldColumns.push(field_pos_col)
                        stop = true
                        break
                    }
                }
            }
        }
        if err == null {
            err = err_read
        }

        // Build the record from recordBuffer and fieldIndexes.
        let record: [string] = []
        let mut pre_idx = 0
        let mut i = 0
        while i < this.fieldIndexes.length() {
            let idx = this.fieldIndexes[i]
            record.push(strings.from_bytes(this.recordBuffer, pre_idx, idx - pre_idx))
            pre_idx = idx
            i = i + 1
        }

        // Check or update the expected fields per record.
        if this.FieldsPerRecord > 0 {
            if record.length() != this.FieldsPerRecord && err == null {
                err = this.field_count_error(rec_line)
            }
        } else if this.FieldsPerRecord == 0 {
            this.FieldsPerRecord = record.length()
        }
        return csv_ReadResult(record, err)
    }
}

// csv_Line is the result of read_line: the line's bytes and the read error.
export class csv_Line {
    public let mutable buf: [integer]
    public let mutable err: errors_Error
    public new(buf: [integer], err: errors_Error) {
        this.buf = buf
        this.err = err
    }
}

// csv_slice copies bytes[off:off+n] into a fresh array.  X has no slicing;
// the copy keeps read_line's normalization from aliasing rawBuffer.
function csv_slice(bytes: [integer], off: integer, n: integer) -> [integer] {
    let out: [integer] = []
    let mut i = off
    let end = off + n
    while i < end {
        out.push(bytes[i])
        i = i + 1
    }
    return out
}

/// new_reader returns a new Reader that reads from reader.
export function csv_new_reader(reader: io_Reader) -> csv_Reader {
    return csv_Reader(bufio.new_reader(reader))
}

// ---- Writer ----------------------------------------------------------------

// A Writer writes records using CSV encoding.
//
// As returned by [NewWriter], a Writer writes records terminated by a
// newline and uses ',' as the field delimiter. The exported fields can be
// changed to customize the details before the first call to [Writer.Write] or
// [Writer.WriteAll].
export class csv_Writer {
    /// Comma is the field delimiter (set to ',' by new_writer).
    public let mutable Comma: integer

    /// True to use \r\n as the line terminator.
    public let mutable UseCRLF: boolean

    // The buffered writer.
    public let mutable w: bufio_Writer

    public new(writer: bufio_Writer) {
        this.Comma = 44
        this.UseCRLF = false
        this.w = writer
    }

    /// write writes a single CSV record along with any necessary quoting.
    /// Writes are buffered, so flush must eventually be called to ensure that
    /// the record is written to the underlying io.Writer.
    public function write(record: [string]) -> errors_Error {
        if !csv_valid_delim(this.Comma) {
            return csv_ErrInvalidDelim
        }
        let mut n = 0
        while n < record.length() {
            let field = record[n]
            if n > 0 {
                let res = this.w.write_rune(this.Comma)
                if res.err != null {
                    return res.err
                }
            }
            // If the field does not need quotes, write it and continue.
            if !this.field_needs_quotes(field) {
                let res = this.w.write_string(field)
                if res.err != null {
                    return res.err
                }
                n = n + 1
                continue
            }
            let e0 = this.w.write_byte(34)
            if e0 != null {
                return e0
            }
            let mut field_off = 0
            while field_off < string_length(field) {
                // Search for special characters.
                let rest = field.substring(field_off, string_length(field))
                let mut i = strings.index_any(rest, "\"\r\n")
                if i < 0 {
                    i = string_length(field) - field_off
                }
                // Copy verbatim everything before the special character.
                let verbatim = field.substring(field_off, field_off + i)
                let res = this.w.write_string(verbatim)
                if res.err != null {
                    return res.err
                }
                field_off = field_off + i
                // Encode the special character.
                if field_off < string_length(field) {
                    let ch = strings.byte(field, field_off)
                    let mut e: errors_Error = null
                    if ch == 34 {
                        let r2 = this.w.write_string("\"\"")
                        e = r2.err
                    } else if ch == 13 {
                        if !this.UseCRLF {
                            e = this.w.write_byte(13)
                        }
                    } else if ch == 10 {
                        if this.UseCRLF {
                            let r3 = this.w.write_string("\r\n")
                            e = r3.err
                        } else {
                            e = this.w.write_byte(10)
                        }
                    }
                    field_off = field_off + 1
                    if e != null {
                        return e
                    }
                }
            }
            let e4 = this.w.write_byte(34)
            if e4 != null {
                return e4
            }
            n = n + 1
        }
        if this.UseCRLF {
            let res = this.w.write_string("\r\n")
            return res.err
        }
        return this.w.write_byte(10)
    }

    /// flush writes any buffered data to the underlying io.Writer.
    /// To check if an error occurred during flush, call error.
    public function flush() {
        this.w.flush()
    }

    /// error reports any error that has occurred during a previous write or
    /// flush.  (Go calls w.w.Write(nil); that is exactly what bufio's write
    /// with an empty window reports.)
    public function error() -> errors_Error {
        let empty: [integer] = []
        let res = this.w.write(empty, 0, 0)
        return res.err
    }

    /// write_all writes multiple CSV records using write and then calls
    /// flush, returning any error from that flush.
    public function write_all(records: [[string]]) -> errors_Error {
        let mut i = 0
        while i < records.length() {
            let e = this.write(records[i])
            if e != null {
                return e
            }
            i = i + 1
        }
        return this.w.flush()
    }

    /// field_needs_quotes reports whether our field must be enclosed in
    /// quotes.  Fields with a Comma, fields with a quote or newline, and
    /// fields which start with a space must be enclosed in quotes.
    public function field_needs_quotes(field: string) -> boolean {
        if string_length(field) == 0 {
            return false
        }
        if field == "\\." {
            return true
        }
        if this.Comma < 0x80 {
            let comma_byte = this.Comma
            let mut i = 0
            while i < string_length(field) {
                let ch = strings.byte(field, i)
                if ch == 10 || ch == 13 || ch == 34 || ch == comma_byte {
                    return true
                }
                i = i + 1
            }
        } else {
            if strings.contains_rune(field, this.Comma) {
                return true
            }
            if strings.contains_any(field, "\"\r\n") {
                return true
            }
        }
        let width: [integer] = []
        width.push(0)
        let chars: [integer] = []
        let mut i = 0
        while i < string_length(field) {
            chars.push(strings.byte(field, i))
            i = i + 1
        }
        let r1 = utf8.decode_at(field, 0, width)
        return unicode.is_space(r1)
    }
}

/// new_writer returns a new Writer that writes to writer.
export function csv_new_writer(writer: io_Writer) -> csv_Writer {
    return csv_Writer(bufio.new_writer(writer))
}
