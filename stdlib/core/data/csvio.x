// X standard library: Go-style CSV reader/writer objects (module csvio)
//
// Implements Go encoding/csv semantics: configurable Comma, Comment,
// FieldsPerRecord, LazyQuotes, TrimLeadingSpace and UseCRLF, 1-based
// FieldPos line/column tracking and InputOffset, ParseError reporting with
// error kinds (bare quote / quote / field count / trailing delimiter), over
// the core csv module's RFC 4180 parsing.

module csvio

import errors

constant CSVIO_ERR_BARE_QUOTE = "bare \" in non-quoted-field"
constant CSVIO_ERR_QUOTE = "extraneous or missing \" in quoted-field"
constant CSVIO_ERR_FIELD_COUNT = "wrong number of fields"
constant CSVIO_ERR_TRAILING_COMMA = "extra delimiter at end of line"

record CsvParseError {
    start_line: integer,
    line: integer,
    column: integer,
    message: string,
    kind: string,
}

record CsvReader {
    text: string,
    length: integer,
    pos: integer,
    offset: integer,
    comma: integer,
    comment: integer,
    fields_per_record: integer,
    lazy_quotes: boolean,
    trim_leading_space: boolean,
    reuse_record: boolean,
    trailing_comma: boolean,
    field_positions: [integer],
}

record CsvWriter {
    output: string,
    comma: integer,
    use_crlf: boolean,
    wrote: boolean,
    error_text: string,
}

function csvio_valid_delim(code: integer) -> boolean {
    return code != 0 and code != 34 and code != 13 and code != 10 and code != 65533
}

function csvio_new_reader(text: string) -> CsvReader {
    return CsvReader(text: text, length: text.length(), pos: 0, offset: 0, comma: 44, comment: 0, fields_per_record: 0, lazy_quotes: false, trim_leading_space: false, reuse_record: false, trailing_comma: false, field_positions: [])
}

function csvio_parse_error_string(e: CsvParseError) -> string {
    if e.kind == CSVIO_ERR_FIELD_COUNT then {
        return "record on line " + string(e.line) + ": " + e.kind
    }
    if e.start_line != e.line then {
        return "record on line " + string(e.start_line) + "; parse error on line " + string(e.line) + ", column " + string(e.column) + ": " + e.kind
    }
    return "parse error on line " + string(e.line) + ", column " + string(e.column) + ": " + e.kind
}

function csvio_reader_read(mutable r: CsvReader) -> Result<[string], CsvParseError> {
    if not csvio_valid_delim(r.comma) or (r.comment != 0 and not csvio_valid_delim(r.comment)) or r.comment == r.comma then {
        return Result.error(problem: CsvParseError(start_line: 0, line: 0, column: 0, message: "csv: invalid field or comment delimiter", kind: "invalid delimiter"))
    }
    // Skip comment lines at start of a line
    let mutable start_line = 1
    let mutable line = 1
    let mutable line_start = 0
    let mutable i = 0
    while i < r.pos and i < r.length {
        if r.text[i] == '\n' then {
            line += 1
            line_start = i + 1
        }
        i += 1
    }
    if r.pos >= r.length then {
        return Result.error(problem: CsvParseError(start_line: line, line: line, column: 1, message: "EOF", kind: "EOF"))
    }
    // comments: a line beginning (no leading whitespace) with comment char is skipped
    let mutable skipping = true
    while skipping and r.comment != 0 and r.pos < r.length and (r.text[r.pos] as integer) == r.comment {
        while r.pos < r.length and r.text[r.pos] != '\n' {
            r.pos += 1
        }
        if r.pos < r.length and r.text[r.pos] == '\n' then {
            r.pos += 1
            line += 1
            line_start = r.pos
        }
    }
    if r.pos >= r.length then {
        return Result.error(problem: CsvParseError(start_line: line, line: line, column: 1, message: "EOF", kind: "EOF"))
    }
    start_line = line
    let mutable fields: [string] = []
    r.field_positions = []
    let mutable record_done = false
    while not record_done {
        let field_line = line
        let field_col = r.pos - line_start + 1
        let mutable out = new_string_builder()
        if r.pos < r.length and r.text[r.pos] == '"' then {
            r.pos += 1
            let mutable closed = false
            while not closed {
                if r.pos >= r.length then {
                    if r.lazy_quotes then {
                        closed = true
                    } else {
                        return Result.error(problem: CsvParseError(start_line: start_line, line: line, column: r.pos - line_start + 1, message: "extraneous or missing quote", kind: CSVIO_ERR_QUOTE))
                    }
                } else {
                    let ch = r.text[r.pos]
                    if ch == '"' then {
                        if r.pos + 1 < r.length and r.text[r.pos + 1] == '"' then {
                            out.append_char('"')
                            r.pos += 2
                        } else {
                            r.pos += 1
                            closed = true
                        }
                    } else {
                        if ch == '\n' then {
                            line += 1
                            line_start = r.pos + 1
                        }
                        out.append_char(ch)
                        r.pos += 1
                    }
                }
            }
            fields.push(out.to_string())
            r.field_positions.push(field_line)
            r.field_positions.push(field_col)
            // after closing quote expect comma, newline, EOF
            if r.pos >= r.length then {
                record_done = true
            } else if (r.text[r.pos] as integer) == r.comma then {
                r.pos += 1
                if r.pos >= r.length then {
                    record_done = true
                    fields.push("")
                }
            } else if r.text[r.pos] == '\n' then {
                r.pos += 1
                line += 1
                line_start = r.pos
                record_done = true
            } else if r.text[r.pos] == '\r' and r.pos + 1 < r.length and r.text[r.pos + 1] == '\n' then {
                r.pos += 2
                line += 1
                line_start = r.pos
                record_done = true
            } else if r.lazy_quotes then {
                // tolerate junk after quote
            } else {
                return Result.error(problem: CsvParseError(start_line: start_line, line: line, column: r.pos - line_start + 1, message: "extraneous or missing quote", kind: CSVIO_ERR_QUOTE))
            }
        } else {
            let mutable stop = false
            while not stop {
                if r.pos >= r.length then {
                    stop = true
                } else {
                    let ch = r.text[r.pos]
                    if (ch as integer) == r.comma then {
                        stop = true
                    } else if ch == '\n' then {
                        stop = true
                    } else if ch == '\r' and r.pos + 1 < r.length and r.text[r.pos + 1] == '\n' then {
                        stop = true
                    } else if ch == '"' and not r.lazy_quotes then {
                        return Result.error(problem: CsvParseError(start_line: start_line, line: line, column: r.pos - line_start + 1, message: "bare quote", kind: CSVIO_ERR_BARE_QUOTE))
                    } else {
                        out.append_char(ch)
                        r.pos += 1
                    }
                }
            }
            let mutable value = out.to_string()
            if r.trim_leading_space then {
                value = csvio_trim_leading(value)
            }
            fields.push(value)
            r.field_positions.push(field_line)
            r.field_positions.push(field_col)
            if r.pos >= r.length then {
                record_done = true
            } else if (r.text[r.pos] as integer) == r.comma then {
                r.pos += 1
                if r.pos >= r.length then {
                    fields.push("")
                    record_done = true
                }
            } else if r.text[r.pos] == '\n' then {
                r.pos += 1
                line += 1
                line_start = r.pos
                record_done = true
            } else if r.text[r.pos] == '\r' and r.pos + 1 < r.length and r.text[r.pos + 1] == '\n' then {
                r.pos += 2
                line += 1
                line_start = r.pos
                record_done = true
            }
        }
    }
    if r.fields_per_record == 0 then {
        r.fields_per_record = fields.length()
    } else if r.fields_per_record > 0 and fields.length() != r.fields_per_record then {
        return Result.error(problem: CsvParseError(start_line: start_line, line: start_line, column: 0, message: "wrong number of fields", kind: CSVIO_ERR_FIELD_COUNT))
    }
    r.offset = r.pos
    return Result.ok(value: fields)
}

function csvio_trim_leading(text: string) -> string {
    let mutable i = 0
    while i < text.length() and (text[i] == ' ' or text[i] == '\t') {
        i += 1
    }
    return text[from i until text.length()]
}

function csvio_reader_field_pos(r: CsvReader, field: integer) -> (integer, integer) {
    if field < 0 or field * 2 + 1 >= r.field_positions.length() then {
        return (0, 0)
    }
    return (r.field_positions[field * 2], r.field_positions[field * 2 + 1])
}

function csvio_reader_input_offset(r: CsvReader) -> integer {
    return r.offset
}

function csvio_new_writer() -> CsvWriter {
    return CsvWriter(output: "", comma: 44, use_crlf: false, wrote: false, error_text: "")
}

function csvio_writer_write(mutable w: CsvWriter, vals: [string]) -> Result<integer, Error> {
    if not csvio_valid_delim(w.comma) then {
        w.error_text = "csv: invalid field or comment delimiter"
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: w.error_text))
    }
    let mutable nl = "\n"
    if w.use_crlf then {
        nl = "\r\n"
    }
    let mutable line = new_string_builder()
    let mutable i = 0
    while i < vals.length() {
        if i > 0 then {
            line.append_char(w.comma as character)
        }
        let field = vals[i]
        let mutable needs_quote = false
        let mutable j = 0
        while j < field.length() {
            let ch = field[j]
            if ch == '"' or (ch as integer) == w.comma or ch == '\n' or ch == '\r' then {
                needs_quote = true
            }
            j += 1
        }
        if needs_quote then {
            line.append_char('"')
            j = 0
            while j < field.length() {
                let ch = field[j]
                if ch == '"' then {
                    line.append_char('"')
                }
                line.append_char(ch)
                j += 1
            }
            line.append_char('"')
        } else {
            line.append(field)
        }
        i += 1
    }
    line.append(nl)
    w.output = w.output + line.to_string()
    w.wrote = true
    return Result.ok(value: 0)
}

function csvio_writer_flush(w: CsvWriter) -> string {
    return w.output
}

function csvio_writer_error(w: CsvWriter) -> string {
    return w.error_text
}
