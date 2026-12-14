// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/multipart/writer_test.go
module multipart

import bytes
import io
import mime
import net.textproto
import strings
import testing

export function test_writer(mutable t: &testing::T) {
    let file_contents = "my file contents" as [byte]
    let mutable b = bytes::Buffer {}
    let mutable w = new_writer(&b)
    {
        let (part, mutable err) = w.create_form_file("myfile", "my-file.txt")
        if err != nil {
            t.common.fatalf("CreateFormFile: %v", err)
        }
        part.write(file_contents)
        err = w.write_field("key", "val")
        if err != nil {
            t.common.fatalf("WriteField: %v", err)
        }
        part.write("val" as [byte])
        err = w.close()
        if err != nil {
            t.common.fatalf("Close: %v", err)
        }
        let s = b.string()
        if s.length() == 0 {
            t.common.fatal("String: unexpected empty result")
        }
        if s[0] == '\r' or s[0] == '\n' {
            t.common.fatal("String: unexpected newline")
        }
    }
    let mutable r = new_reader(&b, w.boundary())
    let (mutable part, mutable err) = r.next_part()
    if err != nil {
        t.common.fatalf("part 1: %v", err)
    }
    {
        let g = part.form_name()
        let e = "myfile"
        if g != e {
            t.common.errorf("part 1: want form name %q, got %q", e, g)
        }
    }
    let mutable slurp: [byte] = nil
    (slurp, err) = io::read_all(part)
    if err != nil {
        t.common.fatalf("part 1: ReadAll: %v", err)
    }
    {
        let e = file_contents as string
        let g = slurp as string
        if e != g {
            t.common.errorf("part 1: want contents %q, got %q", e, g)
        }
    }
    (part, err) = r.next_part()
    if err != nil {
        t.common.fatalf("part 2: %v", err)
    }
    {
        let g = part.form_name()
        let e = "key"
        if g != e {
            t.common.errorf("part 2: want form name %q, got %q", e, g)
        }
    }
    (slurp, err) = io::read_all(part)
    if err != nil {
        t.common.fatalf("part 2: ReadAll: %v", err)
    }
    {
        let e = "val"
        let g = slurp as string
        if e != g {
            t.common.errorf("part 2: want contents %q, got %q", e, g)
        }
    }
    (part, err) = r.next_part()
    if part != nil or err == nil {
        t.common.fatalf("expected end of parts; got %v, %v", part, err)
    }
}

export function test_writer_set_boundary(mutable t: &testing::T) {
    let tests: [struct { b: string, ok: boolean }] = [
        struct { b: string, ok: boolean } { b: "abc", ok: true },
        struct { b: string, ok: boolean } { b: "", ok: false },
        struct { b: string, ok: boolean } { b: "ungültig", ok: false },
        struct { b: string, ok: boolean } { b: "!", ok: false },
        struct { b: string, ok: boolean } { b: strings::repeat("x", 70), ok: true },
        struct { b: string, ok: boolean } { b: strings::repeat("x", 71), ok: false },
        struct { b: string, ok: boolean } { b: "bad!ascii!", ok: false },
        struct { b: string, ok: boolean } { b: "my-separator", ok: true },
        struct { b: string, ok: boolean } { b: "with space", ok: true },
        struct { b: string, ok: boolean } { b: "badspace ", ok: false },
        struct { b: string, ok: boolean } { b: "(boundary)", ok: true }
    ]
    for (i, tt) in tests {
        let mutable b = strings::Builder {}
        let mutable w = new_writer(&b)
        let err = w.set_boundary(tt.b)
        let got = err == nil
        if got != tt.ok {
            t.common.errorf("%d. boundary %q = %v (%v); want %v", i, tt.b, got, err, tt.ok)
        } else if tt.ok {
            let got = w.boundary()
            if got != tt.b {
                t.common.errorf("boundary = %q; want %q", got, tt.b)
            }
            let ct = w.form_data_content_type()
            let (mt, params, err) = mime::parse_media_type(ct)
            if err != nil {
                t.common.errorf("could not parse Content-Type %q: %v", ct, err)
            } else if mt != "multipart/form-data" {
                t.common.errorf("unexpected media type %q; want %q", mt, "multipart/form-data")
            } else {
                {
                    let b = params["boundary"]
                    if b != tt.b {
                        t.common.errorf("unexpected boundary parameter %q; want %q", b, tt.b)
                    }
                }
            }
            w.close()
            let want_sub = "\r\n--" + tt.b + "--\r\n"
            {
                let got = b.string()
                if not strings::contains(got, want_sub) {
                    t.common.errorf("expected %q in output. got: %q", want_sub, got)
                }
            }
        }
    }
}

export function test_writer_boundary_goroutines(t: &testing::T) {
    let mutable w = new_writer(io::discard)
    let done = Channel<integer>::new()
    concurrently { function() {
        w.create_form_field("foo")
        done.send(1)
    }() }
    w.boundary()
    done.receive()
}

export function test_sorted_header(mutable t: &testing::T) {
    let mutable buf = strings::Builder {}
    let mutable w = new_writer(&buf)
    {
        let err = w.set_boundary("MIMEBOUNDARY")
        if err != nil {
            t.common.fatalf("Error setting mime boundary: %v", err)
        }
    }
    let header = { "A": ["2"], "B": ["5", "7", "6"], "C": ["4"], "M": ["3"], "Z": ["1"] }
    let (part, err) = w.create_part(header)
    if err != nil {
        t.common.fatalf("Unable to create part: %v", err)
    }
    part.write("foo" as [byte])
    w.close()
    let want = "--MIMEBOUNDARY\r\nA: 2\r\nB: 5\r\nB: 7\r\nB: 6\r\nC: 4\r\nM: 3\r\nZ: 1\r\n\r\nfoo\r\n--MIMEBOUNDARY--\r\n"
    if want != buf.string() {
        t.common.fatalf("\n got: %q\nwant: %q\n", buf.string(), want)
    }
}

export function test_file_content_disposition(mutable t: &testing::T) {
    let tests: [struct { fieldname: string, filename: string, want: string }] = [
        struct { fieldname: string, filename: string, want: string } { fieldname: "somefield", filename: "somefile.txt", want: "form-data; name=\"somefield\"; filename=\"somefile.txt\"" },
        struct { fieldname: string, filename: string, want: string } { fieldname: "field\"withquotes\"", filename: "somefile.txt", want: "form-data; name=\"field\\\"withquotes\\\"\"; filename=\"somefile.txt\"" },
        struct { fieldname: string, filename: string, want: string } { fieldname: "somefield", filename: "somefile\"withquotes\".txt", want: "form-data; name=\"somefield\"; filename=\"somefile\\\"withquotes\\\".txt\"" },
        struct { fieldname: string, filename: string, want: string } { fieldname: "somefield\\withbackslash", filename: "somefile.txt", want: "form-data; name=\"somefield\\\\withbackslash\"; filename=\"somefile.txt\"" },
        struct { fieldname: string, filename: string, want: string } { fieldname: "somefield", filename: "somefile\\withbackslash.txt", want: "form-data; name=\"somefield\"; filename=\"somefile\\\\withbackslash.txt\"" },
        struct { fieldname: string, filename: string, want: string } { fieldname: "a\rb\nc", filename: "e\rf\ng", want: "form-data; name=\"a%0Db%0Ac\"; filename=\"e%0Df%0Ag\"" }
    ]
    for (i, tt) in tests {
        {
            let found = file_content_disposition(tt.fieldname, tt.filename)
            if found != tt.want {
                t.common.errorf("%d. found: \"%s\"; want: \"%s\"", i, found, tt.want)
            }
        }
    }
}
