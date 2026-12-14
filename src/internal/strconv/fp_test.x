// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/strconv/fp_test.go
module strconv_test

import embed as _
import flag
import fmt
import internal.strconv as .
import io
import net.http
import os
import strings
import testing

function pow2(i: integer) -> float {
    when {
        i < 0 => {
            return 1 / pow2(-i)
        }
        i == 0 => {
            return 1
        }
        i == 1 => {
            return 2
        }
    }
    return pow2(i / 2) * pow2(i - i / 2)
}

// Wrapper around ParseFloat(x, 64).  Handles dddddp+ddd (binary exponent)
// itself, passes the rest on to ParseFloat.
function myatof64(s: string) -> (float, boolean) {
    {
        let (mant, exp, ok) = strings::cut(s, "p")
        if ok {
            let (n, err) = parse_int(mant, 10, 64)
            if err != nil {
                return (0, false)
            }
            let (mutable e, err1) = atoi(exp)
            if err1 != nil {
                println("bad e", exp)
                return (0, false)
            }
            let mutable v = n as float
            if e <= -1000 {
                v *= pow2(-1000)
                e += 1000
                while e < 0 {
                    v /= 2
                    e += 1
                }
                return (v, true)
            }
            if e >= 1000 {
                v *= pow2(1000)
                e -= 1000
                while e > 0 {
                    v *= 2
                    e -= 1
                }
                return (v, true)
            }
            return (v * pow2(e), true)
        }
    }
    let (f1, err) = parse_float(s, 64)
    if err != nil {
        return (0, false)
    }
    return (f1, true)
}

// Wrapper around strconv.ParseFloat(x, 32).  Handles dddddp+ddd (binary exponent)
// itself, passes the rest on to strconv.ParseFloat.
function myatof32(s: string) -> (float32, boolean) {
    {
        let (mant, exp, ok) = strings::cut(s, "p")
        if ok {
            let (n, err) = atoi(mant)
            if err != nil {
                println("bad n", mant)
                return (0, false)
            }
            let (e, err1) = atoi(exp)
            if err1 != nil {
                println("bad p", exp)
                return (0, false)
            }
            return (((n as float) * pow2(e)) as float32, true)
        }
    }
    let (f64, err1) = parse_float(s, 32)
    let f1 = f64 as float32
    if err1 != nil {
        return (0, false)
    }
    return (f1, true)
}

//go:embed testdata/testfp.txt
let mutable testfp: string = ""

export function test_fp(mutable t: &testing::T) {
    let mutable lineno = 0
    for line in strings::lines(testfp) {
        lineno += 1
        (line, _, _) = strings::cut(line, "#")
        line = strings::trim_space(line)
        if line == "" {
            continue
        }
        let a = strings::split(line, " ")
        if a.length() != 4 {
            t.common.errorf("testdata/testfp.txt:%d: wrong field count", lineno)
            continue
        }
        let mutable s: string = ""
        let mutable v: float = 0.0
        when a[0] is {
            "float64" => {
                let mutable ok: boolean = false
                (v, ok) = myatof64(a[2])
                if not ok {
                    t.common.errorf("testdata/testfp.txt:%d: cannot atof64 %s", lineno, a[2])
                    continue
                }
                s = fmt::sprintf(a[1], v)
            }
            "float32" => {
                let (v1, ok) = myatof32(a[2])
                if not ok {
                    t.common.errorf("testdata/testfp.txt:%d: cannot atof32 %s", lineno, a[2])
                    continue
                }
                s = fmt::sprintf(a[1], v1)
                v = v1 as float
            }
        }
        if s != a[3] {
            t.common.errorf("testdata/testfp.txt:%d: %s %s %s %s: have %s want %s", lineno, a[0], a[1], a[2], a[3], s, a[3])
        }
    }
}

// The -testbase flag runs the full testbase input set instead of the
// random sample in testdata/*1k.txt. See testdata/README for details.
let testbase = flag::bool("testbase", false, "download and test full testbase testdata")

// testbase_url is the URL for downloading the full testbase testdata.
// There is also a copy on "https://swtch.com/testbase/".
let testbase_url = "https://gist.githubusercontent.com/rsc/606b378b0bf95c24a6fd6cef99e262e1/raw/128a03890e536bdf403e6cc768b0737405c6734d/"

//go:embed testdata/atof1k.txt
let mutable atof1ktxt: string = ""

//go:embed testdata/ftoa1k.txt
let mutable ftoa1ktxt: string = ""

// open_testbase opens the named testbase data file.
// By default it opens testdata/name1k.txt,
// but if the -testbase flag has been set,
// then it opens the full testdata/name.txt,
// downloading that file if necessary.
function open_testbase(mutable t: &testing::T, name: string) -> (string, string) {
    let mutable file: string = ""
    if not (*testbase) {
        when name is {
            "atof" => {
                return ("testdata/atof1k.txt", atof1ktxt)
            }
            "ftoa" => {
                return ("testdata/ftoa1k.txt", ftoa1ktxt)
            }
        }
        t.common.fatalf("unknown file %s", name)
    }
    file = "testdata/" + name + ".txt"
    {
        let (data, err) = os::read_file(file)
        if err == nil {
            return (file, data as string)
        }
    }
    let url = testbase_url + name + ".txt"
    let (resp, mutable err) = http::get(url)
    if err != nil {
        t.common.fatalf("%s: %s", url, err)
    }
    if resp.status_code != 200 {
        t.common.fatalf("%s: %s", url, resp.status)
    }
    let mutable bytes: [byte] = nil
    (bytes, err) = io::read_all(resp.body)
    resp.body.close()
    if err != nil {
        t.common.fatalf("%s: %s", url, err)
    }
    {
        let err = os::write_file(file, bytes, 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    return (file, bytes as string)
}

export function test_parse_float_testdata(mutable t: &testing::T) {
    let (name, data) = open_testbase(t, "atof")
    let mutable fail = 0
    let mutable lineno = 0
    for line in strings::lines(data) {
        lineno += 1
        let s = strings::trim_space(line)
        if strings::has_prefix(s, "#") or s == "" {
            continue
        }
        set_optimize(false)
        let (want, err1) = parse_float(s, 64)
        set_optimize(true)
        let (have, err2) = parse_float(s, 64)
        if err1 != nil {
            t.common.errorf("%s:%d: ParseFloat(%#q): %v", name, lineno, s, err1)
            continue
        }
        if err2 != nil {
            t.common.errorf("ParseFloat(%#q): %v", s, err2)
            {
                fail += 1
                if fail > 100 {
                    t.common.fatalf("too many failures")
                }
            }
            continue
        }
        if have != want {
            t.common.errorf("ParseFloat(%#q) = %#x, want %#x", s, have, want)
            {
                fail += 1
                if fail > 100 {
                    t.common.fatalf("too many failures")
                }
            }
        }
    }
}

export function test_format_float_testdata(mutable t: &testing::T) {
    let (name, data) = open_testbase(t, "ftoa")
    let mutable fail = 0
    let mutable lineno = 0
    for line in strings::lines(data) {
        lineno += 1
        let s = strings::trim_space(line)
        if strings::has_prefix(s, "#") or s == "" {
            continue
        }
        let (f, err) = parse_float(s, 64)
        if err != nil {
            t.common.errorf("%s:%d: ParseFloat(%#q): %v", name, lineno, s, err)
            continue
        }
        for i in 0..<19 {
            set_optimize(false)
            let want = format_float(f, 'e', i, 64)
            set_optimize(true)
            let have = format_float(f, 'e', i, 64)
            if have != want {
                t.common.errorf("FormatFloat(%#x, 'e', %d) = %s, want %s", f, i, have, want)
                {
                    fail += 1
                    if fail > 100 {
                        t.common.fatalf("too many failures")
                    }
                }
            }
        }
    }
}
