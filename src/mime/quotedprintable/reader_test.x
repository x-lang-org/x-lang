// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/quotedprintable/reader_test.go
module quotedprintable

import bufio
import errors
import flag
import fmt
import io
import os.exec
import regexp
import slices
import strings
import testing
import time

export function test_reader(mutable t: &testing::T) {
    let tests: [struct { in: string, want: string, err: any }] = [
        struct { in: string, want: string, err: any } { in: "", want: "" },
        struct { in: string, want: string, err: any } { in: "foo bar", want: "foo bar" },
        struct { in: string, want: string, err: any } { in: "foo bar=3D", want: "foo bar=" },
        struct { in: string, want: string, err: any } { in: "foo bar=3d", want: "foo bar=" },
        struct { in: string, want: string, err: any } { in: "foo bar=\n", want: "foo bar" },
        struct { in: string, want: string, err: any } { in: "foo bar\n", want: "foo bar\n" },
        struct { in: string, want: string, err: any } { in: "foo bar=0", want: "foo bar=0" },
        struct { in: string, want: string, err: any } { in: "foo bar=0D=0A", want: "foo bar\r\n" },
        struct { in: string, want: string, err: any } { in: " A B        \r\n C ", want: " A B\r\n C" },
        struct { in: string, want: string, err: any } { in: " A B =\r\n C ", want: " A B  C" },
        struct { in: string, want: string, err: any } { in: " A B =\n C ", want: " A B  C" },
        struct { in: string, want: string, err: any } { in: "foo=\nbar", want: "foobar" },
        struct { in: string, want: string, err: any } { in: "foo\x00bar", want: "foo", err: "quotedprintable: invalid unescaped byte 0x00 in body" },
        struct { in: string, want: string, err: any } { in: "foo bar\xff", want: "foo bar\xff" },
        struct { in: string, want: string, err: any } { in: "=3D30\n", want: "=30\n" },
        struct { in: string, want: string, err: any } { in: "=00=FF0=\n", want: "\x00\xff0" },
        struct { in: string, want: string, err: any } { in: "foo  \n", want: "foo\n" },
        struct { in: string, want: string, err: any } { in: "foo  \n\nfoo =\n\nfoo=20\n\n", want: "foo\n\nfoo \nfoo \n\n" },
        struct { in: string, want: string, err: any } { in: "foo\nbar", want: "foo\nbar" },
        struct { in: string, want: string, err: any } { in: "foo\rbar", want: "foo\rbar" },
        struct { in: string, want: string, err: any } { in: "foo\r\nbar", want: "foo\r\nbar" },
        struct { in: string, want: string, err: any } { in: "foo=\r\nbar", want: "foobar" },
        struct { in: string, want: string, err: any } { in: "foo=\nbar", want: "foobar" },
        struct { in: string, want: string, err: any } { in: "foo=\rbar", want: "foo", err: "quotedprintable: invalid hex byte 0x0d" },
        struct { in: string, want: string, err: any } { in: "foo=\r\r\r \nbar", want: "foo", err: "quotedprintable: invalid bytes after =: \"\\r\\r\\r \\n\"" },
        struct { in: string, want: string, err: any } { in: "foo=", want: "foo" },
        struct { in: string, want: string, err: any } { in: "=", want: "", err: "quotedprintable: invalid bytes after =: \"\"" },
        struct { in: string, want: string, err: any } { in: "Now's the time =\n" + "for all folk to come=\n" + " to the aid of their country.", want: "Now's the time for all folk to come to the aid of their country." },
        struct { in: string, want: string, err: any } { in: "accept UTF-8 right quotation mark: ’", want: "accept UTF-8 right quotation mark: ’" },
        struct { in: string, want: string, err: any } { in: "foo= \r\nbar", want: "foobar" },
        struct { in: string, want: string, err: any } { in: "foo=\t \r\nbar", want: "foobar" }
    ]
    for tt in tests {
        let mutable buf = strings::Builder {}
        let (_, err) = io::copy(&buf, new_reader(strings::new_reader(tt.in)))
        {
            let got = buf.string()
            if got != tt.want {
                t.common.errorf("for %q, got %q; want %q", tt.in, got, tt.want)
            }
        }
        when tt.err is {
            nil => {
                if err != nil {
                    t.common.errorf("for %q, got unexpected error: %v", tt.in, err)
                }
            }
            string as verr => {
                {
                    let got = fmt::sprint(err)
                    if got != verr {
                        t.common.errorf("for %q, got error %q; want %q", tt.in, got, verr)
                    }
                }
            }
            Error as verr => {
                if err != verr {
                    t.common.errorf("for %q, got error %q; want %q", tt.in, err, verr)
                }
            }
        }
    }
}

function every_sequence(base: string, alpha: string, length: integer, fn: (string) -> unit) {
    if base.length() == length {
        fn(base)
        return
    }
    {
        let mutable i = 0
        while i < alpha.length() {
            every_sequence(base + alpha[i..<i + 1], alpha, length, fn)
            i += 1
        }
    }
}

let use_qprint = flag::bool("qprint", false, "Compare against the 'qprint' program.")

let mutable bad_soft_rx = regexp::must_compile("=([^\\r\\n]+?\\n)|([^\\r\\n]+$)|(\\r$)|(\\r[^\\n]+\\n)|( \\r\\n)")

export function test_exhaustive(mutable t: &testing::T) {
    if *use_qprint {
        let (_, err) = exec::look_path("qprint")
        if err != nil {
            t.common.fatalf("Error looking for qprint: %v", err)
        }
    }
    let mutable buf = strings::Builder {}
    let mutable res = ({string: integer})::new()
    let mutable n = 6
    if testing::short() {
        n = 4
    }
    every_sequence("", "0A \r\n=", n, function(s: string) {
        if strings::has_suffix(s, "=") or strings::contains(s, "==") {
            return
        }
        buf.reset()
        let (_, err) = io::copy(&buf, new_reader(strings::new_reader(s)))
        if err != nil {
            let mutable err_str = err.error()
            if strings::contains(err_str, "invalid bytes after =:") {
                err_str = "invalid bytes after ="
            }
            res[err_str] += 1
            if strings::contains(err_str, "invalid hex byte ") {
                if strings::has_suffix(err_str, "0x20") and (strings::contains(s, "=0 ") or strings::contains(s, "=A ") or strings::contains(s, "= ")) {
                    return
                }
                if strings::has_suffix(err_str, "0x3d") and (strings::contains(s, "=0=") or strings::contains(s, "=A=")) {
                    return
                }
                if strings::has_suffix(err_str, "0x0a") or strings::has_suffix(err_str, "0x0d") {
                    return
                }
            }
            if strings::contains(err_str, "unexpected EOF") {
                return
            }
            if err_str == "invalid bytes after =" and bad_soft_rx.match_string(s) {
                return
            }
            t.common.errorf("decode(%q) = %v", s, err)
            return
        }
        if *use_qprint {
            let mutable cmd = exec::command("qprint", "-d")
            cmd.stdin = strings::new_reader(s)
            let (stderr, err) = cmd.stderr_pipe()
            if err != nil {
                panic(err)
            }
            let qpres = Channel<any>::new(2)
            concurrently { function() {
                let mutable br = bufio::new_reader(stderr)
                let (s, _) = br.read_string('\n')
                if s != "" {
                    qpres.send(errors::new(s))
                    if cmd.process != nil {
                        cmd.process.kill()
                    }
                }
            }() }
            concurrently { function() {
                let (want, err) = cmd.output()
                if err == nil {
                    qpres.send(want)
                }
            }() }
            wait race {
                let got = qpres.receive() => {
                    {
                        let (want, ok) = try_as<[byte]>(got)
                        if ok {
                            if want as string != buf.string() {
                                t.common.errorf("go decode(%q) = %q; qprint = %q", s, want, buf.string())
                            }
                        } else {
                            t.common.logf("qprint -d(%q) = %v", s, got)
                        }
                    }
                }
                time::after(5 * time::SECOND).receive() => {
                    t.common.logf("qprint timeout on %q", s)
                }
            }
        }
        res["OK"] += 1
    })
    let mutable outcomes: [string] = nil
    for (k, v) in res {
        outcomes = outcomes.appending(fmt::sprintf("%v: %d", k, v))
    }
    slices::sort(outcomes)
    let got = strings::join(outcomes, "\n")
    let mutable want = "OK: 30638\ninvalid bytes after =: 2243\nquotedprintable: invalid hex byte 0x0d: 2050\nunexpected EOF: 194"
    if testing::short() {
        want = "OK: 935\ninvalid bytes after =: 61\nquotedprintable: invalid hex byte 0x0d: 26\nunexpected EOF: 3"
    }
    if got != want {
        t.common.errorf("Got:\n%s\nWant:\n%s", got, want)
    }
}
