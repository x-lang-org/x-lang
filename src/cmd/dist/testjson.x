// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/dist/testjson.x
module main

import bytes
import encoding.json
import errors
import fmt
import io
import sync
import time
import unsafe as _

// LockedWriter serializes Write calls to an underlying Writer.
struct LockedWriter {
    lock: sync::Mutex,
    w: io::Writer,
}

export function (mutable w: &LockedWriter).write(b: [byte]) -> (integer, Error) {
    w.lock.lock()
    defer w.lock.unlock()
    return w.w.write(b)
}

// TestJSONFilter is an io.Writer filter that replaces the Package field in
// test2json output.
struct TestJSONFilter {
    w: io::Writer,
    variant: string,
    line_buf: bytes::Buffer,
}

export function (mutable f: &TestJSONFilter).write(mutable b: [byte]) -> (integer, Error) {
    let bn = b.length()
    while b.length() > 0 {
        let nl = bytes::index_byte(b, '\n')
        if nl < 0 {
            f.line_buf.write(b)
            break
        }
        let mutable line: [byte] = nil
        if f.line_buf.len() > 0 {
            f.line_buf.write(b[..<nl + 1])
            line = f.line_buf.bytes()
        } else {
            line = b[..<nl + 1]
        }
        b = b[nl + 1..]
        f.process(line)
        f.line_buf.reset()
    }
    return (bn, nil)
}

export function (mutable f: &TestJSONFilter).flush() {
    if f.line_buf.len() > 0 {
        f.w.write(f.line_buf.bytes())
        f.line_buf.reset()
    }
}

function (f: &TestJSONFilter).process(line: [byte]) {
    if line.length() > 0 and line[0] == '{' {
        let line_buf = bytes::new_buffer(line)
        let mutable dec = json::new_decoder(line_buf)
        dec.use_number()
        let (mutable val, err) = decode_json_value(dec)
        if err == nil and val.atom == '{' as json::Delim {
            let mutable found = false
            {
                let mutable i = 0
                while i < val.seq.length() {
                    if val.seq[i].atom == "Package" {
                        {
                            let (pkg, ok) = try_as<string>(val.seq[i + 1].atom)
                            if ok {
                                val.seq[i + 1].atom = pkg + ":" + f.variant
                                found = true
                                break
                            }
                        }
                    }
                    i += 2
                }
            }
            if found {
                let (data, err) = json::marshal(val)
                if err != nil {
                    panic(fmt::sprintf("failed to round-trip JSON %q: %s", line, err))
                }
                f.w.write(data)
                io::copy(f.w, dec.buffered())
                io::copy(f.w, line_buf)
                return
            }
        }
    }
    f.w.write(line)
}

struct JsonValue {
    atom: json::Token,
    seq: [JsonValue],
}

//x:linkname json_pop cmd/dist.jsonPop
let json_pop = errors::new("end of JSON sequence")

//x:linkname decode_json_value cmd/dist.decodeJSONValue
function decode_json_value(mutable dec: &json::Decoder) -> (JsonValue, Error) {
    let (t, mutable err) = dec.token()
    if err != nil {
        if err == io::eof {
            err = io::err_unexpected_eof
        }
        return (JsonValue {}, err)
    }
    {
        let t = t
        when t is {
            json::Delim as t => {
                if t == '}' or t == ']' {
                    return (JsonValue {}, json_pop)
                }
                let mutable seq: [JsonValue] = nil
                loop {
                    let (val, err) = decode_json_value(dec)
                    if err == json_pop {
                        break
                    } else if err != nil {
                        return (JsonValue {}, err)
                    }
                    seq = seq.appending(val)
                }
                return (JsonValue { atom: t, seq: seq }, nil)
            }
            _ => {
                return (JsonValue { atom: t, seq: nil }, nil)
            }
        }
    }
}

export function (v: JsonValue).marshal_json() -> ([byte], Error) {
    let mutable buf = bytes::Buffer {}
    let mutable marshal1: (JsonValue) -> Error = nil
    marshal1 = function(v: JsonValue) -> Error {
        {
            let (t, ok) = try_as<json::Delim>(v.atom)
            if ok {
                buf.write_rune(t as character)
                for (i, v2) in v.seq {
                    if t == '{' and i % 2 == 1 {
                        buf.write_byte(':')
                    } else if i > 0 {
                        buf.write_byte(',')
                    }
                    {
                        let err = marshal1(v2)
                        if err != nil {
                            return err
                        }
                    }
                }
                if t == '{' {
                    buf.write_byte('}')
                } else {
                    buf.write_byte(']')
                }
                return nil
            }
        }
        let (bytes, err) = json::marshal(v.atom)
        if err != nil {
            return err
        }
        buf.write(bytes)
        return nil
    }
    let err = marshal1(v)
    return (buf.bytes(), err)
}

//x:linkname synthesize_skip_event cmd/dist.synthesizeSkipEvent
function synthesize_skip_event(mutable enc: &json::Encoder, pkg: string, msg: string) {
    struct Event {
        export time: time::Time,
        export action: string,
        export package: string,
        export output: string `json:",omitempty"`,
    }
    let mutable ev = Event { time: time::now(), package: pkg, action: "start" }
    enc.encode(ev)
    ev.action = "output"
    ev.output = msg
    enc.encode(ev)
    ev.action = "skip"
    ev.output = ""
    enc.encode(ev)
}
