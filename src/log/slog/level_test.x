// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/level_test.go
module slog

import bytes
import flag
import strings
import testing

export function test_level_string(mutable t: &testing::T) {
    for test in [
        struct { in: Level, want: string } { in: 0, want: "INFO" },
        struct { in: Level, want: string } { in: LEVEL_ERROR, want: "ERROR" },
        struct { in: Level, want: string } { in: LEVEL_ERROR + 2, want: "ERROR+2" },
        struct { in: Level, want: string } { in: LEVEL_ERROR - 2, want: "WARN+2" },
        struct { in: Level, want: string } { in: LEVEL_WARN, want: "WARN" },
        struct { in: Level, want: string } { in: LEVEL_WARN - 1, want: "INFO+3" },
        struct { in: Level, want: string } { in: LEVEL_INFO, want: "INFO" },
        struct { in: Level, want: string } { in: LEVEL_INFO + 1, want: "INFO+1" },
        struct { in: Level, want: string } { in: LEVEL_INFO - 3, want: "DEBUG+1" },
        struct { in: Level, want: string } { in: LEVEL_DEBUG, want: "DEBUG" },
        struct { in: Level, want: string } { in: LEVEL_DEBUG - 2, want: "DEBUG-2" }
    ] {
        let got = test.in.string()
        if got != test.want {
            t.common.errorf("%d: got %s, want %s", test.in, got, test.want)
        }
    }
}

export function test_level_var(mutable t: &testing::T) {
    let mutable al = LevelVar {}
    {
        let got = al.level()
        let want = LEVEL_INFO
        if got != want {
            t.common.errorf("got %v, want %v", got, want)
        }
    }
    al.set(LEVEL_WARN)
    {
        let got = al.level()
        let want = LEVEL_WARN
        if got != want {
            t.common.errorf("got %v, want %v", got, want)
        }
    }
    al.set(LEVEL_INFO)
    {
        let got = al.level()
        let want = LEVEL_INFO
        if got != want {
            t.common.errorf("got %v, want %v", got, want)
        }
    }
}

export function test_level_marshal_json(mutable t: &testing::T) {
    let want = LEVEL_WARN - 3
    let want_data = "\"INFO+1\"" as [byte]
    let (data, err) = want.marshal_json()
    if err != nil {
        t.common.fatal(err)
    }
    if not bytes::equal(data, want_data) {
        t.common.errorf("got %s, want %s", data as string, want_data as string)
    }
    let mutable got: Level = 0
    {
        let err = got.unmarshal_json(data)
        if err != nil {
            t.common.fatal(err)
        }
    }
    if got != want {
        t.common.errorf("got %s, want %s", got, want)
    }
}

export function test_level_marshal_text(mutable t: &testing::T) {
    let want = LEVEL_WARN - 3
    let want_data = "INFO+1" as [byte]
    let (data, err) = want.marshal_text()
    if err != nil {
        t.common.fatal(err)
    }
    if not bytes::equal(data, want_data) {
        t.common.errorf("got %s, want %s", data as string, want_data as string)
    }
    let mutable got: Level = 0
    {
        let err = got.unmarshal_text(data)
        if err != nil {
            t.common.fatal(err)
        }
    }
    if got != want {
        t.common.errorf("got %s, want %s", got, want)
    }
}

export function test_level_append_text(mutable t: &testing::T) {
    let buf = ([byte])::with_length_and_capacity(4, 16)
    let want = LEVEL_WARN - 3
    let want_data = "\x00\x00\x00\x00INFO+1" as [byte]
    let (data, err) = want.append_text(buf)
    if err != nil {
        t.common.fatal(err)
    }
    if not bytes::equal(data, want_data) {
        t.common.errorf("got %s, want %s", data as string, want_data as string)
    }
}

export function test_level_parse(mutable t: &testing::T) {
    for test in [
        struct { in: string, want: Level } { in: "DEBUG", want: LEVEL_DEBUG },
        struct { in: string, want: Level } { in: "INFO", want: LEVEL_INFO },
        struct { in: string, want: Level } { in: "WARN", want: LEVEL_WARN },
        struct { in: string, want: Level } { in: "ERROR", want: LEVEL_ERROR },
        struct { in: string, want: Level } { in: "debug", want: LEVEL_DEBUG },
        struct { in: string, want: Level } { in: "iNfo", want: LEVEL_INFO },
        struct { in: string, want: Level } { in: "INFO+87", want: LEVEL_INFO + 87 },
        struct { in: string, want: Level } { in: "Error-18", want: LEVEL_ERROR - 18 },
        struct { in: string, want: Level } { in: "Error-8", want: LEVEL_INFO }
    ] {
        let mutable got: Level = 0
        {
            let err = got.parse(test.in)
            if err != nil {
                t.common.fatalf("%q: %v", test.in, err)
            }
        }
        if got != test.want {
            t.common.errorf("%q: got %s, want %s", test.in, got, test.want)
        }
    }
}

export function test_level_parse_error(mutable t: &testing::T) {
    for test in [
        struct { in: string, want: string } { in: "", want: "unknown name" },
        struct { in: string, want: string } { in: "dbg", want: "unknown name" },
        struct { in: string, want: string } { in: "INFO+", want: "invalid syntax" },
        struct { in: string, want: string } { in: "INFO-", want: "invalid syntax" },
        struct { in: string, want: string } { in: "ERROR+23x", want: "invalid syntax" }
    ] {
        let mutable l: Level = 0
        let err = l.parse(test.in)
        if err == nil or not strings::contains(err.error(), test.want) {
            t.common.errorf("%q: got %v, want string containing %q", test.in, err, test.want)
        }
    }
}

export function test_level_flag(mutable t: &testing::T) {
    let mutable fs = flag::new_flag_set("test", flag::CONTINUE_ON_ERROR)
    let mutable lf = LEVEL_INFO
    fs.text_var(&lf, "level", lf, "set level")
    let err = fs.parse(["-level", "WARN+3"])
    if err != nil {
        t.common.fatal(err)
    }
    {
        let g = lf
        let w = LEVEL_WARN + 3
        if g != w {
            t.common.errorf("got %v, want %v", g, w)
        }
    }
}

export function test_level_var_marshal_text(mutable t: &testing::T) {
    let mutable v = LevelVar {}
    v.set(LEVEL_WARN)
    let (data, err) = v.marshal_text()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable v2 = LevelVar {}
    {
        let err = v2.unmarshal_text(data)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let g = v2.level()
        let w = LEVEL_WARN
        if g != w {
            t.common.errorf("got %s, want %s", g, w)
        }
    }
}

export function test_level_var_append_text(mutable t: &testing::T) {
    let mutable v = LevelVar {}
    v.set(LEVEL_WARN)
    let buf = ([byte])::with_length_and_capacity(4, 16)
    let (data, err) = v.append_text(buf)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable v2 = LevelVar {}
    {
        let err = v2.unmarshal_text(data[4..])
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let g = v2.level()
        let w = LEVEL_WARN
        if g != w {
            t.common.errorf("got %s, want %s", g, w)
        }
    }
}

export function test_level_var_flag(mutable t: &testing::T) {
    let mutable fs = flag::new_flag_set("test", flag::CONTINUE_ON_ERROR)
    let mutable v = &LevelVar {}
    v.set(LEVEL_WARN + 3)
    fs.text_var(v, "level", v, "set level")
    let err = fs.parse(["-level", "WARN+3"])
    if err != nil {
        t.common.fatal(err)
    }
    {
        let g = v.level()
        let w = LEVEL_WARN + 3
        if g != w {
            t.common.errorf("got %v, want %v", g, w)
        }
    }
}

export function test_level_var_string(mutable t: &testing::T) {
    let mutable v = LevelVar {}
    v.set(LEVEL_ERROR)
    let got = v.string()
    let want = "LevelVar(ERROR)"
    if got != want {
        t.common.errorf("got %q, want %q", got, want)
    }
}

export function benchmark_level_string(mutable b: &testing::B) {
    let levels: [Level] = [
        0, LEVEL_ERROR, LEVEL_ERROR + 2, LEVEL_ERROR - 2, LEVEL_WARN, LEVEL_WARN - 1, LEVEL_INFO,
        LEVEL_INFO + 1, LEVEL_INFO - 3, LEVEL_DEBUG, LEVEL_DEBUG - 2
    ]
    while b.loop() {
        for level in levels {
            _ = level.string()
        }
    }
}
