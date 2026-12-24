// X standard library: CSV parsing and formatting (module csv)
//
// The dialect is an RFC 4180-style subset with configurable delimiter and line
// ending.  Records are separated by LF or CRLF; quoted fields may contain
// delimiters, doubled quotes and line breaks.  A trailing record terminator
// does not create an extra empty record.  All records must have the same field
// count.

module csv

import errors

function csv_validate_delimiter(delimiter: character) -> boolean {
    return delimiter != '"' and delimiter != '\n' and delimiter != '\r'
}

function csv_parse(text: string, delimiter: character = ',') -> Result<[[string]], Error> {
    if not csv_validate_delimiter(delimiter) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "csv.parse: delimiter cannot be a quote or line-ending character"))
    }
    let length = text.length()
    let mutable pos = 0
    let mutable rows: [[string]] = []
    let mutable expected_width = -1
    while pos < length {
        let mutable fields: [string] = []
        let mutable record_done = false
        while not record_done {
            let mutable out = new_string_builder()
            if pos < length and text[pos] == '"' then {
                pos += 1
                let mutable closed = false
                while not closed {
                    if pos >= length then {
                        return Result.error(problem: errors.new(
                            kind: ErrorKind.invalid_data,
                            message: "csv.parse: unterminated quoted field at index {string(pos)}"))
                    }
                    let ch = text[pos]
                    if ch == '"' then {
                        if pos + 1 < length and text[pos + 1] == '"' then {
                            out.append_char('"')
                            pos += 2
                        } else {
                            pos += 1
                            closed = true
                        }
                    } else {
                        out.append_char(ch)
                        pos += 1
                    }
                }
                fields.push(out.to_string())
                if pos >= length then {
                    record_done = true
                } else if text[pos] == delimiter then {
                    pos += 1
                } else if text[pos] == '\n' then {
                    pos += 1
                    record_done = true
                } else if text[pos] == '\r' and pos + 1 < length and text[pos + 1] == '\n' then {
                    pos += 2
                    record_done = true
                } else {
                    return Result.error(problem: errors.new(
                        kind: ErrorKind.invalid_data,
                        message: "csv.parse: unexpected character after quoted field at index {string(pos)}"))
                }
            } else {
                let mutable stop = false
                while not stop {
                    if pos >= length then {
                        stop = true
                    } else {
                        let ch = text[pos]
                        if ch == delimiter then {
                            stop = true
                        } else if ch == '\n' then {
                            stop = true
                        } else if ch == '\r' and pos + 1 < length and text[pos + 1] == '\n' then {
                            stop = true
                        } else if ch == '"' then {
                            return Result.error(problem: errors.new(
                                kind: ErrorKind.invalid_data,
                                message: "csv.parse: bare quote in unquoted field at index {string(pos)}"))
                        } else {
                            out.append_char(ch)
                            pos += 1
                        }
                    }
                }
                fields.push(out.to_string())
                if pos >= length then {
                    record_done = true
                } else {
                    let terminator = text[pos]
                    if terminator == delimiter then {
                        pos += 1
                    } else if terminator == '\n' then {
                        pos += 1
                        record_done = true
                    } else {
                        pos += 2
                        record_done = true
                    }
                }
            }
        }
        if expected_width < 0 then {
            expected_width = fields.length()
        } else if fields.length() != expected_width then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_data,
                message: "csv.parse: record has {string(fields.length())} fields, expected {string(expected_width)}"))
        }
        rows.push(fields)
    }
    return Result.ok(value: rows)
}

function csv_format(rows: [[string]], delimiter: character = ',', line_ending: string = "\n") -> string {
    if not csv_validate_delimiter(delimiter) then {
        _runtime_fail("csv.format: delimiter cannot be a quote or line-ending character")
    }
    let mutable out = new_string_builder()
    let mutable row_index = 0
    while row_index < rows.length() {
        let fields = rows[row_index]
        let mutable field_index = 0
        while field_index < fields.length() {
            if field_index > 0 then {
                out.append_char(delimiter)
            }
            let field = fields[field_index]
            let mutable needs_quote = false
            let mutable index = 0
            while index < field.length() {
                let ch = field[index]
                if ch == delimiter or ch == '"' or ch == '\n' or ch == '\r' then {
                    needs_quote = true
                }
                index += 1
            }
            if needs_quote then {
                out.append_char('"')
                index = 0
                while index < field.length() {
                    let ch = field[index]
                    if ch == '"' then {
                        out.append_char('"')
                    }
                    out.append_char(ch)
                    index += 1
                }
                out.append_char('"')
            } else {
                out.append(field)
            }
            field_index += 1
        }
        out.append(line_ending)
        row_index += 1
    }
    return out.to_string()
}
