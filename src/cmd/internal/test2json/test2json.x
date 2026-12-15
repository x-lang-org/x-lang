// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package test2json implements conversion of test binary output to JSON.
// It is used by cmd/test2json and cmd/go.
//
// See the cmd/test2json documentation for details of the JSON encoding.

// X 0.0.2 — src/cmd/internal/test2json/test2json.x
module test2json

import bytes
import encoding.json
import fmt
import io
import strconv
import strings
import time
import unicode
import unicode.utf8

// Mode controls details of the conversion.
export type Mode = integer

export const TIMESTAMP: Mode = 1

// Event is the JSON struct we emit.
struct Event {
    export time: &time::Time `json:",omitempty"`,
    export action: string,
    export package: string `json:",omitempty"`,
    export test: string `json:",omitempty"`,
    export elapsed: &float `json:",omitempty"`,
    export output: &TextBytes `json:",omitempty"`,
    export output_type: string `json:",omitempty"`,
    export failed_build: string `json:",omitempty"`,
    export key: string `json:",omitempty"`,
    export value: string `json:",omitempty"`,
    export path: string `json:",omitempty"`,
}

// TextBytes is a hack to get JSON to emit a [byte] as a string
// without actually copying it to a string.
// It implements encoding.TextMarshaler, which returns its text form as a [byte],
// and then json encodes that text form as a string (which was our goal).
type TextBytes = [byte]

export function (b: TextBytes).marshal_text() -> ([byte], Error) {
    return (b, nil)
}

// A Converter holds the state of a test-to-JSON conversion.
// It implements io.WriteCloser; the caller writes test output in,
// and the converter writes JSON output to w.
export struct Converter {
    w: io::Writer,
    pkg: string,
    mode: Mode,
    start: time::Time,
    test_name: string,
    report: [&Event],
    result: string,
    input: LineBuffer,
    output: LineBuffer,
    mark_framing: boolean,
    mark_err_end: boolean,
    mark_escape: boolean,
    is_framing: boolean,
    failed_build: string,
}

let in_buffer = 4096

let out_buffer = 1024

// new_converter returns a "test to json" converter.
// Writes on the returned writer are written as JSON to w,
// with minimal delay.
// Writes on the returned writer are expected to contain markers. Test framing
// such as "=== RUN" and friends are expected to be prefixed with ^V (\x22).
// Error output is expected to be prefixed with ^O (\x0f) and suffixed with ^N
// (\x0e). Other occurrences of these control characters (e.g. calls to T.Log)
// must be escaped with ^[ (\x1b). Test framing will generate events such as
// start, run, etc as well as output events with an output type of "frame".
// Error output will generate output events with an output type of "error" or
// "error-continue". See cmd/test2json help for details.
// The writes to w are whole JSON events ending in \n,
// so that it is safe to run multiple tests writing to multiple converters
// writing to a single underlying output stream w.
// As long as the underlying output w can handle concurrent writes
// from multiple tasks, the result will be a JSON stream
// describing the relative ordering of execution in all the concurrent tests.
// The mode flag adjusts the behavior of the converter.
// Passing ModeTime includes event timestamps and elapsed times.
// The pkg string, if present, specifies the import path to
// report in the JSON stream.
export function new_converter(w: io::Writer, pkg: string, mode: Mode) -> &Converter {
    let mutable c = &Converter {}
    *c = Converter {
        w: w,
        pkg: pkg,
        mode: mode,
        start: time::now(),
        input: LineBuffer { b: ([byte])::with_capacity(in_buffer), line: c.handle_input_line, part: c.output.write },
        output: LineBuffer { b: ([byte])::with_capacity(out_buffer), line: c.write_output_event, part: c.write_output_event },
    }
    c.write_event(&Event { action: "start" })
    return c
}

// Converter.write writes the test input to the converter.
export function (mutable c: &Converter).write(b: [byte]) -> (integer, Error) {
    c.input.write(b)
    return (b.length(), nil)
}

// Converter.exited marks the test process as having exited with the given error.
export function (mutable c: &Converter).exited(err: Error) {
    if err == nil {
        if c.result != "skip" {
            c.result = "pass"
        }
    } else {
        c.result = "fail"
    }
}

// Converter.set_failed_build sets the package ID that is the root cause of a build failure
// for this test. This will be reported in the final "fail" event's FailedBuild
// field.
export function (mutable c: &Converter).set_failed_build(pkg_id: string) {
    c.failed_build = pkg_id
}

const MARK_FRAMING: byte = 'V' & ~'@'

const MARK_ERR_BEGIN: byte = 'O' & ~'@'

const MARK_ERR_END: byte = 'N' & ~'@'

const MARK_ESCAPE: byte = '[' & ~'@'

// printed by test on successful run.
let big_pass = "PASS" as [byte]

// printed by test after a normal test failure.
let big_fail = "FAIL" as [byte]

// printed by 'go test' along with an error if the test binary terminates
// with an error.
let big_fail_error_prefix = "FAIL\t" as [byte]

// an === NAME line with no test name, if trailing spaces are deleted
let empty_name = "=== NAME" as [byte]

let empty_name_line = "=== NAME  \n" as [byte]

let updates: [[byte]] = [
    "=== RUN   " as [byte], "=== PAUSE " as [byte], "=== CONT  " as [byte],
    "=== NAME  " as [byte], "=== PASS  " as [byte], "=== FAIL  " as [byte],
    "=== SKIP  " as [byte], "=== ATTR  " as [byte], "=== ARTIFACTS " as [byte]
]

let reports: [[byte]] = ["--- PASS: " as [byte], "--- FAIL: " as [byte], "--- SKIP: " as [byte], "--- BENCH: " as [byte]]

let four_space = "    " as [byte]

let skip_line_prefix = "?   \t" as [byte]

let skip_line_suffix = "\t[no test files]" as [byte]

// Converter.handle_input_line handles a single whole test output line.
// It must write the line to c.output but may choose to do so
// before or after emitting other events.
function (mutable c: &Converter).handle_input_line(mutable line: [byte]) {
    if line.length() == 0 {
        return
    }
    let mutable saw_marker = false
    if c.mark_framing and line[0] != MARK_FRAMING {
        c.output.write(line)
        return
    }
    if line[0] == MARK_FRAMING {
        c.output.flush()
        saw_marker = true
        line = line[1..]
    }
    let mutable trim = line
    if trim.length() > 0 and trim[trim.length() - 1] == '\n' {
        trim = trim[..<trim.length() - 1]
        if trim.length() > 0 and trim[trim.length() - 1] == '\r' {
            trim = trim[..<trim.length() - 1]
        }
    }
    if bytes::equal(trim, empty_name) {
        line = empty_name_line
        trim = line[..<line.length() - 1]
    }
    if bytes::equal(trim, big_pass) or bytes::equal(trim, big_fail) or bytes::has_prefix(trim, big_fail_error_prefix) {
        c.flush_report(0)
        c.test_name = ""
        c.mark_framing = saw_marker
        c.write_framing(line)
        if bytes::equal(trim, big_pass) {
            c.result = "pass"
        } else {
            c.result = "fail"
        }
        return
    }
    if bytes::has_prefix(line, skip_line_prefix) and bytes::has_suffix(trim, skip_line_suffix) and c.report.length() == 0 {
        c.result = "skip"
    }
    let orig_line = line
    let mutable ok = false
    let mutable indent = 0
    for magic in updates {
        if bytes::has_prefix(line, magic) {
            ok = true
            break
        }
    }
    if not ok {
        while bytes::has_prefix(line, four_space) {
            line = line[4..]
            indent += 1
        }
        for magic in reports {
            if bytes::has_prefix(line, magic) {
                ok = true
                break
            }
        }
    }
    if not ok {
        if indent > 0 and indent <= c.report.length() {
            c.test_name = c.report[indent - 1].test
        }
        c.output.write(orig_line)
        return
    }
    let (mutable action, mutable name, _) = strings::cut(line["=== ".length()..] as string, " ")
    action = strings::trim_suffix(action, ":")
    action = strings::to_lower(action)
    name = strings::trim_space(name)
    let mutable e = &Event { action: action }
    if line[0] == '-' {
        {
            let i = strings::index(name, " (")
            if i >= 0 {
                if strings::has_suffix(name, "s)") {
                    let (mutable t, err) = strconv::parse_float(name[i + 2..<name.length() - 2], 64)
                    if err == nil {
                        if c.mode & TIMESTAMP != 0 {
                            e.elapsed = &t
                        }
                    }
                }
                name = name[..<i]
            }
        }
        if c.report.length() < indent {
            c.output.write(orig_line)
            return
        }
        c.mark_framing = saw_marker
        c.flush_report(indent)
        e.test = name
        c.test_name = name
        c.report = c.report.appending(e)
        c.write_framing(orig_line)
        return
    }
    when action is {
        "artifacts" => {
            (name, e.path, _) = strings::cut(name, " ")
        }
        "attr" => {
            let mutable rest: string = ""
            (name, rest, _) = strings::cut(name, " ")
            (e.key, e.value, _) = strings::cut(rest, " ")
        }
    }
    c.mark_framing = saw_marker
    c.flush_report(0)
    c.test_name = name
    if action == "name" {
        return
    }
    if action == "pause" {
        c.write_framing(orig_line)
    }
    c.write_event(e)
    if action != "pause" {
        c.write_framing(orig_line)
    }
    return
}

function (mutable c: &Converter).write_framing(line: [byte]) {
    c.is_framing = true
    defer function() {
        c.is_framing = false
    }()
    c.output.write(line)
}

// Converter.flush_report flushes all pending PASS/FAIL reports at levels >= depth.
function (mutable c: &Converter).flush_report(depth: integer) {
    c.test_name = ""
    while c.report.length() > depth {
        let e = c.report[c.report.length() - 1]
        c.report = c.report[..<c.report.length() - 1]
        c.write_event(e)
    }
}

// Converter.close marks the end of the go test output.
// It flushes any pending input and then output (only partial lines at this point)
// and then emits the final overall package-level pass/fail event.
export function (mutable c: &Converter).close() -> Error {
    c.input.flush()
    c.output.flush()
    if c.result != "" {
        let mutable e = &Event { action: c.result }
        if c.mode & TIMESTAMP != 0 {
            let mutable dt = time::since(c.start).round(1 * time::MILLISECOND).seconds()
            e.elapsed = &dt
        }
        if c.result == "fail" {
            e.failed_build = c.failed_build
        }
        c.write_event(e)
    }
    return nil
}

// Converter.write_output_event writes a single output event with the given bytes.
function (mutable c: &Converter).write_output_event(mutable out: [byte]) {
    let mutable typ: string = ""
    if c.is_framing {
        typ = "frame"
    } else if c.mark_err_end {
        typ = "error-continue"
    }
    {
        let mutable i = 0
        while i < out.length() {
            if c.mark_escape {
                c.mark_escape = false
                i += 1
                continue
            }
            when out[i] is {
                MARK_ESCAPE => {
                    out = out[..<i].extend(out[i + 1..])
                    i -= 1
                    c.mark_escape = true
                }
                MARK_ERR_BEGIN => {
                    if i > 0 {
                        let mutable out2 = out[..<i]
                        c.write_event(&Event { action: "output", output: (&out2) as &TextBytes, output_type: typ })
                    }
                    c.mark_err_end = true
                    typ = "error"
                    out = out[i + 1..]
                    i = 0
                }
                MARK_ERR_END => {
                    out = out[..<i].extend(out[i + 1..])
                    if i < out.length() and out[i] == '\n' {
                        i += 1
                    }
                    let mutable out2 = out[..<i]
                    c.write_event(&Event { action: "output", output: (&out2) as &TextBytes, output_type: typ })
                    c.mark_err_end = false
                    typ = ""
                    out = out[i..]
                    i = 0
                }
            }
            i += 1
        }
    }
    if out.length() > 0 {
        c.write_event(&Event { action: "output", output: (&out) as &TextBytes, output_type: typ })
    }
}

// Converter.write_event writes a single event.
// It adds the package, time (if requested), and test name (if needed).
function (c: &Converter).write_event(mutable e: &Event) {
    e.package = c.pkg
    if c.mode & TIMESTAMP != 0 {
        let mutable t = time::now()
        e.time = &t
    }
    if e.test == "" {
        e.test = c.test_name
    }
    let (mutable js, err) = json::marshal(e)
    if err != nil {
        fmt::fprintf(c.w, "testjson internal error: %v\n", err)
        return
    }
    js = js.appending('\n')
    c.w.write(js)
}

// A lineBuffer is an I/O buffer that reacts to writes by invoking
// input-processing callbacks on whole lines or (for long lines that
// have been split) line fragments.
// It should be initialized with b set to a buffer of length 0 but non-zero capacity,
// and line and part set to the desired input processors.
// The lineBuffer will call line(x) for any whole line x (including the final newline)
// that fits entirely in b.capacity(). It will handle input lines longer than b.capacity() by
// calling part(x) for sections of the line. The line will be split at UTF8 boundaries,
// and the final call to part for a long line includes the final newline.
struct LineBuffer {
    b: [byte],
    mid: boolean,
    line: ([byte]) -> unit,
    part: ([byte]) -> unit,
    escaped: boolean,
}

// LineBuffer.write writes b to the buffer.
function (mutable l: &LineBuffer).write(mutable b: [byte]) {
    while b.length() > 0 {
        let m = l.b[l.b.length()..<l.b.capacity()].copy_from(b)
        l.b = l.b[..<l.b.length() + m]
        b = b[m..]
        let mutable i = 0
        while i < l.b.length() {
            let (j, w) = l.index_eol(l.b[i..])
            if j < 0 {
                if not l.mid {
                    {
                        let j = bytes::index_byte(l.b[i..], '\t')
                        if j >= 0 {
                            if is_benchmark_name(bytes::trim_right(l.b[i..<i + j], " ")) {
                                l.part(l.b[i..<i + j + 1])
                                l.mid = true
                                i += j + 1
                            }
                        }
                    }
                }
                break
            }
            let e = i + j + w
            if l.mid {
                l.part(l.b[i..<e])
                l.mid = false
            } else {
                l.line(l.b[i..<e])
            }
            i = e
        }
        if i == 0 and l.b.length() == l.b.capacity() {
            let t = trim_utf8(l.b)
            l.part(l.b[..<t])
            l.b = l.b[..<l.b.copy_from(l.b[t..])]
            l.mid = true
        }
        if i > 0 {
            l.b = l.b[..<l.b.copy_from(l.b[i..])]
        }
    }
}

// LineBuffer.index_eol finds the index of a line ending,
// returning its position and output width.
// A line ending is either a \n or the empty string just before a ^V not beginning a line.
// The output width for \n is 1 (meaning it should be printed)
// but the output width for ^V is 0 (meaning it should be left to begin the next line).
function (mutable l: &LineBuffer).index_eol(b: [byte]) -> (integer, integer) {
    for (i, c) in b {
        if c == '\n' {
            return (i, 1)
        }
        if l.escaped {
            l.escaped = false
            continue
        }
        if c == MARK_ESCAPE {
            l.escaped = true
            continue
        }
        if c == MARK_FRAMING and i > 0 {
            return (i, 0)
        }
    }
    return (-1, 0)
}

// LineBuffer.flush flushes the line buffer.
function (mutable l: &LineBuffer).flush() {
    if l.b.length() > 0 {
        l.part(l.b)
        l.b = l.b[..<0]
    }
}

let benchmark = "Benchmark" as [byte]

// is_benchmark_name reports whether b is a valid benchmark name
// that might appear as the first field in a benchmark result line.
function is_benchmark_name(b: [byte]) -> boolean {
    if not bytes::has_prefix(b, benchmark) {
        return false
    }
    if b.length() == benchmark.length() {
        return true
    }
    let (r, _) = utf8::decode_rune(b[benchmark.length()..])
    return not unicode::is_lower(r)
}

// trim_utf8 returns a length t as close to b.length() as possible such that b[:t]
// does not end in the middle of a possibly-valid UTF-8 sequence.
// If a large text buffer must be split before position i at the latest,
// splitting at position trimUTF(b[:i]) avoids splitting a UTF-8 sequence.
function trim_utf8(b: [byte]) -> integer {
    {
        let mutable i = 1
        while i < utf8::UTF_MAX and i <= b.length() {
            {
                let c = b[b.length() - i]
                if c & 0xc0 != 0x80 {
                    when {
                        c & 0xe0 == 0xc0 => {
                            if i < 2 {
                                return b.length() - i
                            }
                        }
                        c & 0xf0 == 0xe0 => {
                            if i < 3 {
                                return b.length() - i
                            }
                        }
                        c & 0xf8 == 0xf0 => {
                            if i < 4 {
                                return b.length() - i
                            }
                        }
                    }
                    break
                }
            }
            i += 1
        }
    }
    return b.length()
}
