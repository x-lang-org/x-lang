// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/csv/writer.go
module csv

import bufio
import io
import strings
import unicode
import unicode.utf8

// A Writer writes records using CSV encoding.
// As returned by `new_writer`, a Writer writes records terminated by a
// newline and uses ',' as the field delimiter. The exported fields can be
// changed to customize the details before
// the first call to `Writer.write` or `Writer.write_all`.
// `Writer.comma` is the field delimiter.
// If `Writer.use_crlf` is true,
// the Writer ends each output line with \r\n instead of \n.
// The writes of individual records are buffered.
// After all data has been written, the client should call the
// `Writer.flush` method to guarantee all data has been forwarded to
// the underlying `io::Writer`.  Any errors that occurred should
// be checked by calling the `Writer.error` method.
export struct Writer {
    export comma: character,
    export use_crlf: boolean,
    w: &bufio::Writer,
}

// new_writer returns a new Writer that writes to w.
export function new_writer(w: io::Writer) -> &Writer {
    return &Writer { comma: ',', w: bufio::new_writer(w) }
}

// Writer.write writes a single CSV record to w along with any necessary quoting.
// A record is a slice of strings with each string being one field.
// Writes are buffered, so `Writer.flush` must eventually be called to ensure
// that the record is written to the underlying `io::Writer`.
export function (mutable w: &Writer).write(record: [string]) -> Error {
    if not valid_delim(w.comma) {
        return err_invalid_delim
    }
    for (n, field) in record {
        if n > 0 {
            {
                let (_, err) = w.w.write_rune(w.comma)
                if err != nil {
                    return err
                }
            }
        }
        if not w.field_needs_quotes(field) {
            {
                let (_, err) = w.w.write_string(field)
                if err != nil {
                    return err
                }
            }
            continue
        }
        {
            let err = w.w.write_byte('"')
            if err != nil {
                return err
            }
        }
        while field.length() > 0 {
            let mutable i = strings::index_any(field, "\"\r\n")
            if i < 0 {
                i = field.length()
            }
            {
                let (_, err) = w.w.write_string(field[..<i])
                if err != nil {
                    return err
                }
            }
            field = field[i..]
            if field.length() > 0 {
                let mutable err: Error = nil
                when field[0] is {
                    '"' => {
                        (_, err) = w.w.write_string("\"\"")
                    }
                    '\r' => {
                        if not w.use_crlf {
                            err = w.w.write_byte('\r')
                        }
                    }
                    '\n' => {
                        if w.use_crlf {
                            (_, err) = w.w.write_string("\r\n")
                        } else {
                            err = w.w.write_byte('\n')
                        }
                    }
                }
                field = field[1..]
                if err != nil {
                    return err
                }
            }
        }
        {
            let err = w.w.write_byte('"')
            if err != nil {
                return err
            }
        }
    }
    let mutable err: Error = nil
    if w.use_crlf {
        (_, err) = w.w.write_string("\r\n")
    } else {
        err = w.w.write_byte('\n')
    }
    return err
}

// Writer.flush writes any buffered data to the underlying `io::Writer`.
// To check if an error occurred during Flush, call `Writer.error`.
export function (mutable w: &Writer).flush() {
    w.w.flush()
}

// Writer.error reports any error that has occurred during
// a previous `Writer.write` or `Writer.flush`.
export function (mutable w: &Writer).error() -> Error {
    let (_, err) = w.w.write(nil)
    return err
}

// Writer.write_all writes multiple CSV records to w using `Writer.write` and
// then calls `Writer.flush`, returning any error from the Flush.
export function (mutable w: &Writer).write_all(records: [[string]]) -> Error {
    for record in records {
        let err = w.write(record)
        if err != nil {
            return err
        }
    }
    return w.w.flush()
}

// Writer.field_needs_quotes reports whether our field must be enclosed in quotes.
// Fields with a Comma, fields with a quote or newline, and
// fields which start with a space must be enclosed in quotes.
// We used to quote empty strings, but we do not anymore (as of Go 1.4).
// The two representations should be equivalent, but Postgres distinguishes
// quoted vs non-quoted empty string during database imports, and it has
// an option to force the quoted behavior for non-quoted CSV but it has
// no option to force the non-quoted behavior for quoted CSV, making
// CSV with quoted empty strings strictly less useful.
// Not quoting the empty string also makes this package match the behavior
// of Microsoft Excel and Google Drive.
// For Postgres, quote the data terminating string `\.`.
function (w: &Writer).field_needs_quotes(field: string) -> boolean {
    if field == "" {
        return false
    }
    if field == "\\." {
        return true
    }
    if w.comma < utf8::RUNE_SELF {
        {
            let mutable i = 0
            while i < field.length() {
                let c = field[i]
                if c == '\n' or c == '\r' or c == '"' or c == w.comma as byte {
                    return true
                }
                i += 1
            }
        }
    } else {
        if strings::contains_rune(field, w.comma) or strings::contains_any(field, "\"\r\n") {
            return true
        }
    }
    let (r1, _) = utf8::decode_rune_in_string(field)
    return unicode::is_space(r1)
}
