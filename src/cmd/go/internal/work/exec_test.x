// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/work/exec_test.go
module work

import bytes
import cmd.internal.objabi
import cmd.internal.sys
import fmt
import math.rand
import testing
import time
import unicode.utf8

export function test_encode_args(mutable t: &testing::T) {
    t.parallel()
    let tests: [struct { arg: string, want: string }] = [
        struct { arg: string, want: string } { arg: "", want: "\"\"" },
        struct { arg: string, want: string } { arg: "hello", want: "hello" },
        struct { arg: string, want: string } { arg: "hello\n", want: "\"hello\n\"" },
        struct { arg: string, want: string } { arg: "hello\\", want: "\"hello\\\\\"" },
        struct { arg: string, want: string } { arg: "hello\nthere", want: "\"hello\nthere\"" },
        struct { arg: string, want: string } { arg: "\\\n", want: "\"\\\\\n\"" },
        struct { arg: string, want: string } { arg: "hello world", want: "\"hello world\"" },
        struct { arg: string, want: string } { arg: "hello\tthere", want: "\"hello\tthere\"" },
        struct { arg: string, want: string } { arg: "hello\"there", want: "\"hello\\\"there\"" },
        struct { arg: string, want: string } { arg: "hello$there", want: "\"hello\\$there\"" },
        struct { arg: string, want: string } { arg: "hello`there", want: "\"hello\\`there\"" },
        struct { arg: string, want: string } { arg: "simple", want: "simple" }
    ]
    for test in tests {
        {
            let got = encode_arg(test.arg)
            if got != test.want {
                t.common.errorf("encodeArg(%q) = %q, want %q", test.arg, got, test.want)
            }
        }
    }
}

export function test_encode_decode(mutable t: &testing::T) {
    t.parallel()
    let tests = [
        "", "hello", "hello\\there", "hello\nthere", "hello 中国", "hello \n中\\国",
        "hello$world", "hello`world", "hello\"world"
    ]
    for arg in tests {
        let encoded = encode_arg(arg)
        let args = objabi::parse_args(encoded as [byte])
        if args.length() != 1 or args[0] != arg {
            t.common.errorf("ParseArgs(encodeArg(%q)) = %q (encoded: %q)", arg, args, encoded)
        }
    }
}

export function test_encode_decode_fuzz(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("fuzz test is slow")
    }
    t.parallel()
    let n_runes = sys::EXEC_ARG_LENGTH_LIMIT + 100
    let r_buffer = ([character])::with_length(n_runes)
    let mutable buf = bytes::new_buffer(r_buffer as string as [byte])
    let seed = time::now().unix_nano()
    t.common.logf("rand seed: %v", seed)
    let mutable rng = rand::new(rand::new_source(seed))
    {
        let mutable i = 0
        while i < 50 {
            buf.reset()
            while buf.len() < sys::EXEC_ARG_LENGTH_LIMIT + 1 {
                let mutable r: character = '\0'
                loop {
                    r = rng.intn(utf8::MAX_RUNE + 1) as character
                    if utf8::valid_rune(r) {
                        break
                    }
                }
                fmt::fprintf(buf, "%c", r)
            }
            let arg = buf.string()
            let encoded = encode_arg(arg)
            let args = objabi::parse_args(encoded as [byte])
            if args.length() != 1 or args[0] != arg {
                t.common.errorf("[%d] ParseArgs(encodeArg(%q)) = %q [seed: %v]", i, arg, args, seed)
            }
            i += 1
        }
    }
}
