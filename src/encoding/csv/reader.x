// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package csv reads and writes comma-separated values (CSV) files.
// There are many kinds of CSV files; this package supports the format
// described in RFC 4180, except that [Writer] uses LF
// instead of CRLF as newline character by default.
//
// A csv file contains zero or more records of one or more fields per record.
// Each record is separated by the newline character. The final record may
// optionally be followed by a newline character.
//
//	field1,field2,field3
//
// White space is considered part of a field.
//
// Carriage returns before newline characters are silently removed.
//
// Blank lines are ignored. A line with only whitespace characters (excluding
// the ending newline character) is not considered a blank line.
//
// Fields which start and stop with the quote character " are called
// quoted-fields. The beginning and ending quote are not part of the
// field.
//
// The source:
//
//	normal string,"quoted-field"
//
// results in the fields
//
//	{`normal string`, `quoted-field`}
//
// Within a quoted-field a quote character followed by a second quote
// character is considered a single quote.
//
//	"the ""word"" is true","a ""quoted-field"""
//
// results in
//
//	{`the "word" is true`, `a "quoted-field"`}
//
// Newlines and commas may be included in a quoted-field
//
//	"Multi-line
//	field","comma is ,"
//
// results in
//
//	{`Multi-line
//	field`, `comma is ,`}

// Translated from go1.27.5 src/encoding/csv/reader.go
module csv

import bufio
import bytes
import errors
import fmt
import io
import unicode
import unicode.utf8

// A ParseError is returned for parsing errors.
// Line and column numbers are 1-indexed.
export struct ParseError {
    export start_line: integer,
    export line: integer,
    export column: integer,
    export err: Error,
}

export function (e: &ParseError).error() -> string {
    if e.err == err_field_count {
        return fmt::sprintf("record on line %d: %v", e.line, e.err)
    }
    if e.start_line != e.line {
        return fmt::sprintf("record on line %d; parse error on line %d, column %d: %v", e.start_line, e.line, e.column, e.err)
    }
    return fmt::sprintf("parse error on line %d, column %d: %v", e.line, e.column, e.err)
}

export function (e: &ParseError).unwrap() -> Error {
    return e.err
}

export let err_bare_quote = errors::new("bare \" in non-quoted-field")

export let err_quote = errors::new("extraneous or missing \" in quoted-field")

export let err_field_count = errors::new("wrong number of fields")

// Deprecated: ErrTrailingComma is no longer used.
export let err_trailing_comma = errors::new("extra delimiter at end of line")

let err_invalid_delim = errors::new("csv: invalid field or comment delimiter")

function valid_delim(r: character) -> boolean {
    return r != 0 and r != '"' and r != '\r' and r != '\n' and utf8::valid_rune(r) and r != utf8::RUNE_ERROR
}

// A Reader reads records from a CSV-encoded file.
// As returned by `new_reader`, a Reader expects input conforming to RFC 4180.
// The exported fields can be changed to customize the details before the
// first call to `Reader.read` or `Reader.read_all`.
// The Reader converts all \r\n sequences in its input to plain \n,
// including in multiline field values, so that the returned data does
// not depend on which line-ending convention an input file uses.
export struct Reader {
    export comma: character,
    export comment: character,
    export fields_per_record: integer,
    export lazy_quotes: boolean,
    export trim_leading_space: boolean,
    export reuse_record: boolean,
    export trailing_comma: boolean,
    r: &bufio::Reader,
    num_line: integer,
    offset: int64,
    raw_buffer: [byte],
    record_buffer: [byte],
    field_indexes: [integer],
    field_positions: [Position],
    last_record: [string],
}

// new_reader returns a new Reader that reads from r.
export function new_reader(r: io::Reader) -> &Reader {
    return &Reader { comma: ',', r: bufio::new_reader(r) }
}

// Reader.read reads one record (a slice of fields) from r.
// If the record has an unexpected number of fields,
// Read returns the record along with the error `err_field_count`.
// If the record contains a field that cannot be parsed,
// Read returns a partial record along with the parse error.
// The partial record contains all fields read before the error.
// If there is no data left to be read, Read returns nil, `io::eof`.
// If `Reader.reuse_record` is true, the returned slice may be shared
// between multiple calls to Read.
export function (mutable r: &Reader).read() -> ([string], Error) {
    let mutable record: [string] = nil
    let mutable err: Error = nil
    if r.reuse_record {
        (record, err) = r.read_record(r.last_record)
        r.last_record = record
    } else {
        (record, err) = r.read_record(nil)
    }
    return (record, err)
}

// Reader.field_pos returns the line and column corresponding to
// the start of the field with the given index in the slice most recently
// returned by `Reader.read`. Numbering of lines and columns starts at 1;
// columns are counted in bytes, not characters.
// If this is called with an out-of-bounds index, it panics.
export function (mutable r: &Reader).field_pos(field: integer) -> (integer, integer) {
    if field < 0 or field >= r.field_positions.length() {
        panic("out of range index passed to FieldPos")
    }
    let p = &r.field_positions[field]
    return (p.line, p.col)
}

// Reader.input_offset returns the input stream byte offset of the current reader
// position. The offset gives the location of the end of the most recently
// read row and the beginning of the next row.
export function (r: &Reader).input_offset() -> int64 {
    return r.offset
}

// pos holds the position of a field in the current line.
struct Position {
    line: integer,
    col: integer,
}

// Reader.read_all reads all the remaining records from r.
// Each record is a slice of fields.
// A successful call returns err == nil, not err == `io::eof`. Because ReadAll is
// defined to read until EOF, it does not treat end of file as an error to be
// reported.
export function (mutable r: &Reader).read_all() -> ([[string]], Error) {
    let mutable records: [[string]] = nil
    loop {
        let (record, err) = r.read_record(nil)
        if err == io::eof {
            return (records, nil)
        }
        if err != nil {
            return (nil, err)
        }
        records = records.appending(record)
    }
}

// Reader.read_line reads the next line (with the trailing endline).
// If EOF is hit without a trailing endline, it will be omitted.
// If some bytes were read, then the error is never `io::eof`.
// The result is only valid until the next call to readLine.
function (mutable r: &Reader).read_line() -> ([byte], Error) {
    let (mutable line, mutable err) = r.r.read_slice('\n')
    if err == bufio::err_buffer_full {
        r.raw_buffer = r.raw_buffer[..<0].extend(line)
        while err == bufio::err_buffer_full {
            (line, err) = r.r.read_slice('\n')
            r.raw_buffer = r.raw_buffer.extend(line)
        }
        line = r.raw_buffer
    }
    let read_size = line.length()
    if read_size > 0 and err == io::eof {
        err = nil
        if line[read_size - 1] == '\r' {
            line = line[..<read_size - 1]
        }
    }
    r.num_line += 1
    r.offset += read_size as int64
    {
        let n = line.length()
        if n >= 2 and line[n - 2] == '\r' and line[n - 1] == '\n' {
            line[n - 2] = '\n'
            line = line[..<n - 1]
        }
    }
    return (line, err)
}

// length_nl reports the number of bytes for the trailing \n.
function length_nl(b: [byte]) -> integer {
    if b.length() > 0 and b[b.length() - 1] == '\n' {
        return 1
    }
    return 0
}

// next_rune returns the next character in b or utf8.RuneError.
function next_rune(b: [byte]) -> character {
    let (r, _) = utf8::decode_rune(b)
    return r
}

function (mutable r: &Reader).read_record(mutable dst: [string]) -> ([string], Error) {
    if r.comma == r.comment or not valid_delim(r.comma) or (r.comment != 0 and not valid_delim(r.comment)) {
        return (nil, err_invalid_delim)
    }
    let mutable line: [byte] = nil
    let mutable err_read: Error = nil
    while err_read == nil {
        (line, err_read) = r.read_line()
        if r.comment != 0 and next_rune(line) == r.comment {
            line = nil
            continue
        }
        if err_read == nil and line.length() == length_nl(line) {
            line = nil
            continue
        }
        break
    }
    if err_read == io::eof {
        return (nil, err_read)
    }
    let mutable err: Error = nil
    const QUOTE_LEN = "\"".length()
    let comma_len = utf8::rune_len(r.comma)
    let rec_line = r.num_line
    r.record_buffer = r.record_buffer[..<0]
    r.field_indexes = r.field_indexes[..<0]
    r.field_positions = r.field_positions[..<0]
    let mutable pos = Position { line: r.num_line, col: 1 }
    label 'parse_field:
    loop {
        if r.trim_leading_space {
            let mutable i = bytes::index_func(line, function(r: character) -> boolean {
                return not unicode::is_space(r)
            })
            if i < 0 {
                i = line.length()
                pos.col -= length_nl(line)
            }
            line = line[i..]
            pos.col += i
        }
        if line.length() == 0 or line[0] != '"' {
            let i = bytes::index_rune(line, r.comma)
            let mutable field = line
            if i >= 0 {
                field = field[..<i]
            } else {
                field = field[..<field.length() - length_nl(field)]
            }
            if not r.lazy_quotes {
                {
                    let j = bytes::index_byte(field, '"')
                    if j >= 0 {
                        let col = pos.col + j
                        err = &ParseError { start_line: rec_line, line: r.num_line, column: col, err: err_bare_quote }
                        break 'parse_field
                    }
                }
            }
            r.record_buffer = r.record_buffer.extend(field)
            r.field_indexes = r.field_indexes.appending(r.record_buffer.length())
            r.field_positions = r.field_positions.appending(pos)
            if i >= 0 {
                line = line[i + comma_len..]
                pos.col += i + comma_len
                continue 'parse_field
            }
            break 'parse_field
        } else {
            let field_pos = pos
            line = line[QUOTE_LEN..]
            pos.col += QUOTE_LEN
            loop {
                let i = bytes::index_byte(line, '"')
                if i >= 0 {
                    r.record_buffer = r.record_buffer.extend(line[..<i])
                    line = line[i + QUOTE_LEN..]
                    pos.col += i + QUOTE_LEN
                    {
                        let rn = next_rune(line)
                        when {
                            rn == '"' => {
                                r.record_buffer = r.record_buffer.appending('"')
                                line = line[QUOTE_LEN..]
                                pos.col += QUOTE_LEN
                            }
                            rn == r.comma => {
                                line = line[comma_len..]
                                pos.col += comma_len
                                r.field_indexes = r.field_indexes.appending(r.record_buffer.length())
                                r.field_positions = r.field_positions.appending(field_pos)
                                continue 'parse_field
                            }
                            length_nl(line) == line.length() => {
                                r.field_indexes = r.field_indexes.appending(r.record_buffer.length())
                                r.field_positions = r.field_positions.appending(field_pos)
                                break 'parse_field
                            }
                            r.lazy_quotes => {
                                r.record_buffer = r.record_buffer.appending('"')
                            }
                            _ => {
                                err = &ParseError { start_line: rec_line, line: r.num_line, column: pos.col - QUOTE_LEN, err: err_quote }
                                break 'parse_field
                            }
                        }
                    }
                } else if line.length() > 0 {
                    r.record_buffer = r.record_buffer.extend(line)
                    if err_read != nil {
                        break 'parse_field
                    }
                    pos.col += line.length()
                    (line, err_read) = r.read_line()
                    if line.length() > 0 {
                        pos.line += 1
                        pos.col = 1
                    }
                    if err_read == io::eof {
                        err_read = nil
                    }
                } else {
                    if not r.lazy_quotes and err_read == nil {
                        err = &ParseError { start_line: rec_line, line: pos.line, column: pos.col, err: err_quote }
                        break 'parse_field
                    }
                    r.field_indexes = r.field_indexes.appending(r.record_buffer.length())
                    r.field_positions = r.field_positions.appending(field_pos)
                    break 'parse_field
                }
            }
        }
    }
    if err == nil {
        err = err_read
    }
    let str = r.record_buffer as string
    dst = dst[..<0]
    if dst.capacity() < r.field_indexes.length() {
        dst = ([string])::with_length(r.field_indexes.length())
    }
    dst = dst[..<r.field_indexes.length()]
    let mutable pre_idx: integer = 0
    for (i, idx) in r.field_indexes {
        dst[i] = str[pre_idx..<idx]
        pre_idx = idx
    }
    if r.fields_per_record > 0 {
        if dst.length() != r.fields_per_record and err == nil {
            err = &ParseError { start_line: rec_line, line: rec_line, column: 1, err: err_field_count }
        }
    } else if r.fields_per_record == 0 {
        r.fields_per_record = dst.length()
    }
    return (dst, err)
}
