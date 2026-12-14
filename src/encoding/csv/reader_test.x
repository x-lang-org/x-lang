// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/csv/reader_test.go
module csv

import errors
import fmt
import io
import reflect
import slices
import strings
import testing
import unicode.utf8

struct ReadTest {
    export name: string,
    export input: string,
    export output: [[string]],
    export positions: [[[integer; 2]]],
    export errors: [Error],
    export comma: character,
    export comment: character,
    export use_fields_per_record: boolean,
    export fields_per_record: integer,
    export lazy_quotes: boolean,
    export trim_leading_space: boolean,
    export reuse_record: boolean,
}

let read_tests: [ReadTest] = [ReadTest { name: "Simple", input: "§a,§b,§c\n", output: [["a", "b", "c"]] }, ReadTest { name: "CRLF", input: "§a,§b\r\n¶§c,§d\r\n", output: [["a", "b"], ["c", "d"]] }, ReadTest { name: "BareCR", input: "§a,§b\rc,§d\r\n", output: [["a", "b\rc", "d"]] }, ReadTest {
    name: "RFC4180test",
    input: "§#field1,§field2,§field3\n¶§\"aaa\",§\"bb\nb\",§\"ccc\"\n¶§\"a,a\",§\"b\"\"bb\",§\"ccc\"\n¶§zzz,§yyy,§xxx\n",
    output: [["#field1", "field2", "field3"], ["aaa", "bb\nb", "ccc"], ["a,a", "b\"bb", "ccc"], ["zzz", "yyy", "xxx"]],
    use_fields_per_record: true,
    fields_per_record: 0,
}, ReadTest { name: "NoEOLTest", input: "§a,§b,§c", output: [["a", "b", "c"]] }, ReadTest { name: "Semicolon", input: "§a;§b;§c\n", output: [["a", "b", "c"]], comma: ';' }, ReadTest { name: "MultiLine", input: "§\"two\nline\",§\"one line\",§\"three\nline\nfield\"", output: [["two\nline", "one line", "three\nline\nfield"]] }, ReadTest { name: "BlankLine", input: "§a,§b,§c\n\n¶§d,§e,§f\n\n", output: [["a", "b", "c"], ["d", "e", "f"]] }, ReadTest {
    name: "BlankLineFieldCount",
    input: "§a,§b,§c\n\n¶§d,§e,§f\n\n",
    output: [["a", "b", "c"], ["d", "e", "f"]],
    use_fields_per_record: true,
    fields_per_record: 0,
}, ReadTest { name: "TrimSpace", input: " §a,  §b,   §c\n", output: [["a", "b", "c"]], trim_leading_space: true }, ReadTest { name: "LeadingSpace", input: "§ a,§  b,§   c\n", output: [[" a", "  b", "   c"]] }, ReadTest { name: "Comment", input: "#1,2,3\n§a,§b,§c\n#comment", output: [["a", "b", "c"]], comment: '#' }, ReadTest { name: "NoComment", input: "§#1,§2,§3\n¶§a,§b,§c", output: [["#1", "2", "3"], ["a", "b", "c"]] }, ReadTest {
    name: "LazyQuotes",
    input: "§a \"word\",§\"1\"2\",§a\",§\"b",
    output: [["a \"word\"", "1\"2", "a\"", "b"]],
    lazy_quotes: true,
}, ReadTest {
    name: "BareQuotes",
    input: "§a \"word\",§\"1\"2\",§a\"",
    output: [["a \"word\"", "1\"2", "a\""]],
    lazy_quotes: true,
}, ReadTest { name: "BareDoubleQuotes", input: "§a\"\"b,§c", output: [["a\"\"b", "c"]], lazy_quotes: true }, ReadTest { name: "BadDoubleQuotes", input: "§a∑\"\"b,c", errors: [&ParseError { err: err_bare_quote }] }, ReadTest { name: "TrimQuote", input: " §\"a\",§\" b\",§c", output: [["a", " b", "c"]], trim_leading_space: true }, ReadTest { name: "BadBareQuote", input: "§a ∑\"word\",\"b\"", errors: [&ParseError { err: err_bare_quote }] }, ReadTest { name: "BadTrailingQuote", input: "§\"a word\",b∑\"", errors: [&ParseError { err: err_bare_quote }] }, ReadTest { name: "ExtraneousQuote", input: "§\"a ∑\"word\",\"b\"", errors: [&ParseError { err: err_quote }] }, ReadTest {
    name: "BadFieldCount",
    input: "§a,§b,§c\n¶∑§d,§e",
    errors: [nil, &ParseError { err: err_field_count }],
    output: [["a", "b", "c"], ["d", "e"]],
    use_fields_per_record: true,
    fields_per_record: 0,
}, ReadTest {
    name: "BadFieldCountMultiple",
    input: "§a,§b,§c\n¶∑§d,§e\n¶∑§f",
    errors: [nil, &ParseError { err: err_field_count }, &ParseError { err: err_field_count }],
    output: [["a", "b", "c"], ["d", "e"], ["f"]],
    use_fields_per_record: true,
    fields_per_record: 0,
}, ReadTest {
    name: "BadFieldCount1",
    input: "§∑a,§b,§c",
    errors: [&ParseError { err: err_field_count }],
    output: [["a", "b", "c"]],
    use_fields_per_record: true,
    fields_per_record: 2,
}, ReadTest { name: "FieldCount", input: "§a,§b,§c\n¶§d,§e", output: [["a", "b", "c"], ["d", "e"]] }, ReadTest { name: "TrailingCommaEOF", input: "§a,§b,§c,§", output: [["a", "b", "c", ""]] }, ReadTest { name: "TrailingCommaEOL", input: "§a,§b,§c,§\n", output: [["a", "b", "c", ""]] }, ReadTest {
    name: "TrailingCommaSpaceEOF",
    input: "§a,§b,§c, §",
    output: [["a", "b", "c", ""]],
    trim_leading_space: true,
}, ReadTest {
    name: "TrailingCommaSpaceEOL",
    input: "§a,§b,§c, §\n",
    output: [["a", "b", "c", ""]],
    trim_leading_space: true,
}, ReadTest {
    name: "TrailingCommaLine3",
    input: "§a,§b,§c\n¶§d,§e,§f\n¶§g,§hi,§",
    output: [["a", "b", "c"], ["d", "e", "f"], ["g", "hi", ""]],
    trim_leading_space: true,
}, ReadTest { name: "NotTrailingComma3", input: "§a,§b,§c,§ \n", output: [["a", "b", "c", " "]] }, ReadTest { name: "CommaFieldTest", input: "§x,§y,§z,§w\n¶§x,§y,§z,§\n¶§x,§y,§,§\n¶§x,§,§,§\n¶§,§,§,§\n¶§\"x\",§\"y\",§\"z\",§\"w\"\n¶§\"x\",§\"y\",§\"z\",§\"\"\n¶§\"x\",§\"y\",§\"\",§\"\"\n¶§\"x\",§\"\",§\"\",§\"\"\n¶§\"\",§\"\",§\"\",§\"\"\n", output: [
    ["x", "y", "z", "w"], ["x", "y", "z", ""], ["x", "y", "", ""], ["x", "", "", ""],
    ["", "", "", ""], ["x", "y", "z", "w"], ["x", "y", "z", ""], ["x", "y", "", ""],
    ["x", "", "", ""], ["", "", "", ""]
] }, ReadTest {
    name: "TrailingCommaIneffective1",
    input: "§a,§b,§\n¶§c,§d,§e",
    output: [["a", "b", ""], ["c", "d", "e"]],
    trim_leading_space: true,
}, ReadTest {
    name: "ReadAllReuseRecord",
    input: "§a,§b\n¶§c,§d",
    output: [["a", "b"], ["c", "d"]],
    reuse_record: true,
}, ReadTest { name: "StartLine1", input: "§a,\"b\nc∑\"d,e", errors: [&ParseError { err: err_quote }] }, ReadTest {
    name: "StartLine2",
    input: "§a,§b\n¶§\"d\n\n,e∑",
    errors: [nil, &ParseError { err: err_quote }],
    output: [["a", "b"]],
}, ReadTest { name: "CRLFInQuotedField", input: "§A,§\"Hello\r\nHi\",§B\r\n", output: [["A", "Hello\nHi", "B"]] }, ReadTest { name: "BinaryBlobField", input: "§x09\x41\xb4\x1c,§aktau", output: [["x09A\xb4\x1c", "aktau"]] }, ReadTest { name: "TrailingCR", input: "§field1,§field2\r", output: [["field1", "field2"]] }, ReadTest { name: "QuotedTrailingCR", input: "§\"field\"\r", output: [["field"]] }, ReadTest { name: "QuotedTrailingCRCR", input: "§\"field∑\"\r\r", errors: [&ParseError { err: err_quote }] }, ReadTest { name: "FieldCR", input: "§field\rfield\r", output: [["field\rfield"]] }, ReadTest { name: "FieldCRCR", input: "§field\r\rfield\r\r", output: [["field\r\rfield\r"]] }, ReadTest { name: "FieldCRCRLF", input: "§field\r\r\n¶§field\r\r\n", output: [["field\r"], ["field\r"]] }, ReadTest { name: "FieldCRCRLFCR", input: "§field\r\r\n¶§\rfield\r\r\n\r", output: [["field\r"], ["\rfield\r"]] }, ReadTest { name: "FieldCRCRLFCRCR", input: "§field\r\r\n¶§\r\rfield\r\r\n¶§\r\r", output: [["field\r"], ["\r\rfield\r"], ["\r"]] }, ReadTest { name: "MultiFieldCRCRLFCRCR", input: "§field1,§field2\r\r\n¶§\r\rfield1,§field2\r\r\n¶§\r\r,§", output: [["field1", "field2\r"], ["\r\rfield1", "field2\r"], ["\r\r", ""]] }, ReadTest {
    name: "NonASCIICommaAndComment",
    input: "§a£§b,c£ \t§d,e\n€ comment\n",
    output: [["a", "b,c", "d,e"]],
    trim_leading_space: true,
    comma: '£',
    comment: '€',
}, ReadTest {
    name: "NonASCIICommaAndCommentWithQuotes",
    input: "§a€§\"  b,\"€§ c\nλ comment\n",
    output: [["a", "  b,", " c"]],
    comma: '€',
    comment: 'λ',
}, ReadTest {
    name: "NonASCIICommaConfusion",
    input: "§\"abθcd\"λ§efθgh",
    output: [["abθcd", "efθgh"]],
    comma: 'λ',
    comment: '€',
}, ReadTest {
    name: "NonASCIICommentConfusion",
    input: "§λ\n¶§λ\nθ\n¶§λ\n",
    output: [["λ"], ["λ"], ["λ"]],
    comment: 'θ',
}, ReadTest { name: "QuotedFieldMultipleLF", input: "§\"\n\n\n\n\"", output: [["\n\n\n\n"]] }, ReadTest { name: "MultipleCRLF", input: "\r\n\r\n\r\n\r\n" }, ReadTest {
    name: "HugeLines",
    input: strings::repeat("#ignore\n", 10000) + "§" + strings::repeat("@", 5000) + ",§" + strings::repeat("*", 5000),
    output: [[strings::repeat("@", 5000), strings::repeat("*", 5000)]],
    comment: '#',
}, ReadTest { name: "QuoteWithTrailingCRLF", input: "§\"foo∑\"bar\"\r\n", errors: [&ParseError { err: err_quote }] }, ReadTest { name: "LazyQuoteWithTrailingCRLF", input: "§\"foo\"bar\"\r\n", output: [["foo\"bar"]], lazy_quotes: true }, ReadTest { name: "DoubleQuoteWithTrailingCRLF", input: "§\"foo\"\"bar\"\r\n", output: [["foo\"bar"]] }, ReadTest { name: "EvenQuotes", input: "§\"\"\"\"\"\"\"\"", output: [["\"\"\""]] }, ReadTest { name: "OddQuotes", input: "§\"\"\"\"\"\"\"∑", errors: [&ParseError { err: err_quote }] }, ReadTest { name: "LazyOddQuotes", input: "§\"\"\"\"\"\"\"", output: [["\"\"\""]], lazy_quotes: true }, ReadTest { name: "BadComma1", comma: '\n', errors: [err_invalid_delim] }, ReadTest { name: "BadComma2", comma: '\r', errors: [err_invalid_delim] }, ReadTest { name: "BadComma3", comma: '"', errors: [err_invalid_delim] }, ReadTest { name: "BadComma4", comma: utf8::RUNE_ERROR, errors: [err_invalid_delim] }, ReadTest { name: "BadComment1", comment: '\n', errors: [err_invalid_delim] }, ReadTest { name: "BadComment2", comment: '\r', errors: [err_invalid_delim] }, ReadTest { name: "BadComment3", comment: utf8::RUNE_ERROR, errors: [err_invalid_delim] }, ReadTest { name: "BadCommaComment", comma: 'X', comment: 'X', errors: [err_invalid_delim] }]

export function test_read(mutable t: &testing::T) {
    let new_reader = function(tt: ReadTest) -> (&Reader, [[[integer; 2]]], {integer: [integer; 2]}, string) {
        let (positions, err_positions, input) = make_positions(tt.input)
        let mutable r = new_reader(strings::new_reader(input))
        if tt.comma != 0 {
            r.comma = tt.comma
        }
        r.comment = tt.comment
        if tt.use_fields_per_record {
            r.fields_per_record = tt.fields_per_record
        } else {
            r.fields_per_record = -1
        }
        r.lazy_quotes = tt.lazy_quotes
        r.trim_leading_space = tt.trim_leading_space
        r.reuse_record = tt.reuse_record
        return (r, positions, err_positions, input)
    }
    for tt in read_tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let (mutable r, positions, err_positions, input) = new_reader(tt)
            let (out, err) = r.read_all()
            {
                let want_err = first_error(tt.errors, positions, err_positions)
                if want_err != nil {
                    if not reflect::deep_equal(err, want_err) {
                        t.common.fatalf("ReadAll() error mismatch:\ngot  %v (%#v)\nwant %v (%#v)", err, err, want_err, want_err)
                    }
                    if out != nil {
                        t.common.fatalf("ReadAll() output:\ngot  %q\nwant nil", out)
                    }
                } else {
                    if err != nil {
                        t.common.fatalf("unexpected Readall() error: %v", err)
                    }
                    if not reflect::deep_equal(out, tt.output) {
                        t.common.fatalf("ReadAll() output:\ngot  %q\nwant %q", out, tt.output)
                    }
                }
            }
            let input_byte_size = input.length()
            let input_offset = r.input_offset()
            if err == nil and input_byte_size as int64 != input_offset {
                t.common.errorf("wrong input offset after call ReadAll():\ngot:  %d\nwant: %d\ninput: %s", input_offset, input_byte_size, input)
            }
            (r, _, _, _) = new_reader(tt)
            {
                let mutable rec_num = 0
                loop {
                    let (rec, err) = r.read()
                    let mutable want_err: Error = nil
                    if rec_num < tt.errors.length() and tt.errors[rec_num] != nil {
                        want_err = error_with_position(tt.errors[rec_num], rec_num, positions, err_positions)
                    } else if rec_num >= tt.output.length() {
                        want_err = io::eof
                    }
                    if not reflect::deep_equal(err, want_err) {
                        t.common.fatalf("Read() error at record %d:\ngot %v (%#v)\nwant %v (%#v)", rec_num, err, err, want_err, want_err)
                    }
                    if err != nil and not errors::is(err, err_field_count) {
                        if rec_num < tt.output.length() {
                            t.common.fatalf("need more records; got %d want %d", rec_num, tt.output.length())
                        }
                        break
                    }
                    {
                        let got = rec
                        let want = tt.output[rec_num]
                        if not slices::equal(got, want) {
                            t.common.errorf("Read vs ReadAll mismatch;\ngot %q\nwant %q", got, want)
                        }
                    }
                    let pos = positions[rec_num]
                    if pos.length() != rec.length() {
                        t.common.fatalf("mismatched position length at record %d", rec_num)
                    }
                    for i in 0..<rec.length() {
                        let (line, col) = r.field_pos(i)
                        {
                            let got: [integer; 2] = [line, col]
                            let want = pos[i]
                            if got != want {
                                t.common.errorf("position mismatch at record %d, field %d;\ngot %v\nwant %v", rec_num, i, got, want)
                            }
                        }
                    }
                    rec_num += 1
                }
            }
        })
    }
}

// first_error returns the first non-nil error in errs,
// with the position adjusted according to the error's
// index inside positions.
function first_error(errs: [Error], positions: [[[integer; 2]]], err_positions: {integer: [integer; 2]}) -> Error {
    for (i, err) in errs {
        if err != nil {
            return error_with_position(err, i, positions, err_positions)
        }
    }
    return nil
}

function error_with_position(err: Error, rec_num: integer, positions: [[[integer; 2]]], err_positions: {integer: [integer; 2]}) -> Error {
    let (parse_err, mutable ok) = try_as<&ParseError>(err)
    if not ok {
        return err
    }
    if rec_num >= positions.length() {
        panic(fmt::errorf("no positions found for error at record %d", rec_num))
    }
    let mutable err_pos: [integer; 2] = ([integer; 2])::zero()
    (err_pos, ok) = err_positions[rec_num]
    if not ok {
        panic(fmt::errorf("no error position found for error at record %d", rec_num))
    }
    let mutable parse_err1 = *parse_err
    parse_err1.start_line = positions[rec_num][0][0]
    parse_err1.line = err_pos[0]
    parse_err1.column = err_pos[1]
    return &parse_err1
}

// make_positions returns the expected field positions of all
// the fields in text, the positions of any errors, and the text with the position markers
// removed.
// The start of each field is marked with a § symbol;
// CSV lines are separated by ¶ symbols;
// Error positions are marked with ∑ symbols.
function make_positions(mutable text: string) -> ([[[integer; 2]]], {integer: [integer; 2]}, string) {
    let mutable buf = ([byte])::with_capacity(text.length())
    let mutable positions: [[[integer; 2]]] = nil
    let mutable err_positions = ({integer: [integer; 2]})::new()
    let mutable line = 1
    let mutable col = 1
    let mutable rec_num = 0
    while text.length() > 0 {
        let (r, size) = utf8::decode_rune_in_string(text)
        when r is {
            '\n' => {
                line += 1
                col = 1
                buf = buf.appending('\n')
            }
            '§' => {
                if positions.length() == 0 {
                    positions = positions.appending([])
                }
                positions[positions.length() - 1] = positions[positions.length() - 1].appending([line, col])
            }
            '¶' => {
                positions = positions.appending([])
                rec_num += 1
            }
            '∑' => {
                err_positions[rec_num] = [line, col]
            }
            _ => {
                buf = buf.extend(text[..<size])
                col += size
            }
        }
        text = text[size..]
    }
    return (positions, err_positions, buf as string)
}

// NTimes is an io.Reader which yields the string s n times.
struct NTimes {
    s: string,
    n: integer,
    off: integer,
}

export function (mutable r: &NTimes).read(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let err: Error = nil
    loop {
        if r.n <= 0 or r.s == "" {
            return (n, io::eof)
        }
        let n0 = p.copy_from(r.s[r.off..])
        p = p[n0..]
        n += n0
        r.off += n0
        if r.off == r.s.length() {
            r.off = 0
            r.n -= 1
        }
        if p.length() == 0 {
            return (n, err)
        }
    }
}

// benchmark_read_inner measures reading the provided CSV rows data.
// initReader, if non-nil, modifies the Reader before it's used.
function benchmark_read_inner(mutable b: &testing::B, init_reader: (&Reader) -> unit, rows: string) {
    b.report_allocs()
    let mutable r = new_reader(&NTimes { s: rows, n: b.n })
    if init_reader != nil {
        init_reader(r)
    }
    loop {
        let (_, err) = r.read()
        if err == io::eof {
            break
        }
        if err != nil {
            b.common.fatal(err)
        }
    }
}

const BENCHMARK_CSV_DATA = "x,y,z,w\nx,y,z,\nx,y,,\nx,,,\n,,,\n\"x\",\"y\",\"z\",\"w\"\n\"x\",\"y\",\"z\",\"\"\n\"x\",\"y\",\"\",\"\"\n\"x\",\"\",\"\",\"\"\n\"\",\"\",\"\",\"\"\n"

export function benchmark_read(b: &testing::B) {
    benchmark_read_inner(b, nil, BENCHMARK_CSV_DATA)
}

export function benchmark_read_with_fields_per_record(b: &testing::B) {
    benchmark_read_inner(b, function(mutable r: &Reader) {
        r.fields_per_record = 4
    }, BENCHMARK_CSV_DATA)
}

export function benchmark_read_without_fields_per_record(b: &testing::B) {
    benchmark_read_inner(b, function(mutable r: &Reader) {
        r.fields_per_record = -1
    }, BENCHMARK_CSV_DATA)
}

export function benchmark_read_large_fields(b: &testing::B) {
    benchmark_read_inner(b, nil, strings::repeat("xxxxxxxxxxxxxxxx,yyyyyyyyyyyyyyyy,zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz,wwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwww,vvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvv\nxxxxxxxxxxxxxxxxxxxxxxxx,yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy,zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz,wwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwww,vvvv\n,,zzzz,wwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwww,vvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvv\nxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx,yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy,zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz,wwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwww,vvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvv\n", 3))
}

export function benchmark_read_reuse_record(b: &testing::B) {
    benchmark_read_inner(b, function(mutable r: &Reader) {
        r.reuse_record = true
    }, BENCHMARK_CSV_DATA)
}

export function benchmark_read_reuse_record_with_fields_per_record(b: &testing::B) {
    benchmark_read_inner(b, function(mutable r: &Reader) {
        r.reuse_record = true
        r.fields_per_record = 4
    }, BENCHMARK_CSV_DATA)
}

export function benchmark_read_reuse_record_without_fields_per_record(b: &testing::B) {
    benchmark_read_inner(b, function(mutable r: &Reader) {
        r.reuse_record = true
        r.fields_per_record = -1
    }, BENCHMARK_CSV_DATA)
}

export function benchmark_read_reuse_record_large_fields(b: &testing::B) {
    benchmark_read_inner(b, function(mutable r: &Reader) {
        r.reuse_record = true
    }, strings::repeat("xxxxxxxxxxxxxxxx,yyyyyyyyyyyyyyyy,zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz,wwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwww,vvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvv\nxxxxxxxxxxxxxxxxxxxxxxxx,yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy,zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz,wwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwww,vvvv\n,,zzzz,wwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwww,vvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvv\nxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx,yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy,zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz,wwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwww,vvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvv\n", 3))
}
