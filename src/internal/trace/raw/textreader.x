// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/raw/textreader.go
module raw

import bufio
import fmt
import io
import strconv
import strings
import unicode
import internal.trace.tracev2
import internal.trace.version

// TextReader parses a text format trace with only very basic validation
// into an event stream.
export struct TextReader {
    v: version::Version,
    specs: [tracev2::EventSpec],
    names: {string: tracev2::EventType},
    s: &bufio::Scanner,
}

// new_text_reader creates a new reader for the trace text format.
export function new_text_reader(r: io::Reader) -> (&TextReader, Error) {
    let mutable tr = &TextReader { s: bufio::new_scanner(r) }
    let (mutable line, mutable err) = tr.next_line()
    if err != nil {
        return (nil, err)
    }
    let mutable trace: string = ""
    (trace, line) = read_token(line)
    if trace != "Trace" {
        return (nil, fmt::errorf("failed to parse header"))
    }
    let mutable gover: string = ""
    (gover, line) = read_token(line)
    if not strings::has_prefix(gover, "Go1.") {
        return (nil, fmt::errorf("failed to parse header Go version"))
    }
    let mutable rawv: uint64 = 0
    (rawv, err) = strconv::parse_uint(gover["Go1.".length()..], 10, 64)
    if err != nil {
        return (nil, fmt::errorf("failed to parse header Go version: %v", err))
    }
    let v = rawv as version::Version
    if not v.valid() {
        return (nil, fmt::errorf("unknown or unsupported Go version 1.%d", v))
    }
    tr.v = v
    tr.specs = v.specs()
    tr.names = tracev2::event_names(tr.specs)
    for r in line {
        if not unicode::is_space(r) {
            return (nil, fmt::errorf("encountered unexpected non-space at the end of the header: %q", line))
        }
    }
    return (tr, nil)
}

// TextReader.version returns the version of the trace that we're reading.
export function (r: &TextReader).version() -> version::Version {
    return r.v
}

// TextReader.read_event reads and returns the next trace event in the text stream.
export function (mutable r: &TextReader).read_event() -> (Event, Error) {
    let (mutable line, mutable err) = r.next_line()
    if err != nil {
        return (Event {}, err)
    }
    let mutable ev_str: string = ""
    (ev_str, line) = read_token(line)
    let (ev, ok) = r.names[ev_str]
    if not ok {
        return (Event {}, fmt::errorf("unidentified event: %s", ev_str))
    }
    let spec = r.specs[ev]
    let mutable args: [uint64] = nil
    (args, err) = read_args(line, spec.args)
    if err != nil {
        return (Event {}, fmt::errorf("reading args for %s: %v", ev_str, err))
    }
    if spec.is_stack {
        let len = args[1] as integer
        {
            let mutable i = 0
            while i < len {
                let (line, mutable err) = r.next_line()
                if err == io::eof {
                    return (Event {}, fmt::errorf("unexpected EOF while reading stack: args=%v", args))
                }
                if err != nil {
                    return (Event {}, err)
                }
                let mutable frame: [uint64] = nil
                (frame, err) = read_args(line, frame_fields)
                if err != nil {
                    return (Event {}, err)
                }
                args = args.extend(frame)
                i += 1
            }
        }
    }
    let mutable data: [byte] = nil
    if spec.has_data {
        let (line, mutable err) = r.next_line()
        if err == io::eof {
            return (Event {}, fmt::errorf("unexpected EOF while reading data for %s: args=%v", ev_str, args))
        }
        if err != nil {
            return (Event {}, err)
        }
        (data, err) = read_data(line)
        if err != nil {
            return (Event {}, err)
        }
    }
    return (Event { version: r.v, ev: ev, args: args, data: data }, nil)
}

function (mutable r: &TextReader).next_line() -> (string, Error) {
    loop {
        if not r.s.scan() {
            {
                let err = r.s.err()
                if err != nil {
                    return ("", err)
                }
            }
            return ("", io::eof)
        }
        let txt = r.s.text()
        let (tok, _) = read_token(txt)
        if tok == "" {
            continue
        }
        return (txt, nil)
    }
}

let frame_fields = ["pc", "func", "file", "line"]

function read_args(mutable s: string, names: [string]) -> ([uint64], Error) {
    let mutable args: [uint64] = nil
    for name in names {
        let (arg, value, rest, err) = read_arg(s)
        if err != nil {
            return (nil, err)
        }
        if arg != name {
            return (nil, fmt::errorf("expected argument %q, but got %q", name, arg))
        }
        args = args.appending(value)
        s = rest
    }
    for r in s {
        if not unicode::is_space(r) {
            return (nil, fmt::errorf("encountered unexpected non-space at the end of an event: %q", s))
        }
    }
    return (args, nil)
}

function read_arg(s: string) -> (string, uint64, string, Error) {
    let mutable arg: string = ""
    let mutable value: uint64 = 0
    let mutable rest: string = ""
    let mutable err: Error = nil
    let mutable tok: string = ""
    (tok, rest) = read_token(s)
    if tok.length() == 0 {
        return ("", 0, s, fmt::errorf("no argument"))
    }
    let mutable val: string = ""
    let mutable found: boolean = false
    (arg, val, found) = strings::cut(tok, "=")
    if not found {
        return ("", 0, s, fmt::errorf("malformed argument: %q", tok))
    }
    (value, err) = strconv::parse_uint(val, 10, 64)
    if err != nil {
        return (arg, value, s, fmt::errorf("failed to parse argument value %q for arg %q", val, arg))
    }
    return (arg, value, rest, err)
}

function read_token(s: string) -> (string, string) {
    let mutable tk_start = -1
    for (i, r) in s {
        if r == '#' {
            return ("", "")
        }
        if not unicode::is_space(r) {
            tk_start = i
            break
        }
    }
    if tk_start < 0 {
        return ("", "")
    }
    let mutable tk_end = -1
    for (i, r) in s[tk_start..] {
        if unicode::is_space(r) or r == '#' {
            tk_end = i + tk_start
            break
        }
    }
    if tk_end < 0 {
        return (s[tk_start..], "")
    }
    return (s[tk_start..<tk_end], s[tk_end..])
}

function read_data(line: string) -> ([byte], Error) {
    let (dk, dv, found) = strings::cut(line, "=")
    if not found or strings::trim_space(dk) != "data" {
        return (nil, fmt::errorf("malformed data: %q", line))
    }
    let (data, err) = strconv::unquote(strings::trim_space(dv))
    if err != nil {
        return (nil, fmt::errorf("failed to parse data: %q: %v", line, err))
    }
    return (data as [byte], nil)
}
