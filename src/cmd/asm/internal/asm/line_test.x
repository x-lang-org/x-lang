// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/asm/internal/asm/line_test.go
module asm

import cmd.asm.internal.lex
import strings
import testing

struct BadInstTest {
    input: string,
    error: string,
}

export function test_amd64_bad_inst_parser(t: &testing::T) {
    test_bad_inst_parser(t, "amd64", [
        BadInstTest { input: "VADDPD.A X0, X1, X2", error: "unknown suffix \"A\"" },
        BadInstTest { input: "VADDPD.A.A X0, X1, X2", error: "unknown suffix \"A\"; duplicate suffix \"A\"" },
        BadInstTest { input: "VADDPD.A.A.A X0, X1, X2", error: "unknown suffix \"A\"; duplicate suffix \"A\"" },
        BadInstTest { input: "VADDPD.A.B X0, X1, X2", error: "unknown suffix \"A\"; unknown suffix \"B\"" },
        BadInstTest { input: "VADDPD.Z.A X0, X1, X2", error: "Z suffix should be the last; unknown suffix \"A\"" },
        BadInstTest { input: "VADDPD.Z.Z X0, X1, X2", error: "Z suffix should be the last; duplicate suffix \"Z\"" },
        BadInstTest { input: "VADDPD.SAE.BCST X0, X1, X2", error: "can't combine rounding/SAE and broadcast" },
        BadInstTest { input: "VADDPD.BCST.SAE X0, X1, X2", error: "can't combine rounding/SAE and broadcast" },
        BadInstTest { input: "VADDPD.BCST.Z.SAE X0, X1, X2", error: "Z suffix should be the last; can't combine rounding/SAE and broadcast" },
        BadInstTest { input: "VADDPD.SAE.SAE X0, X1, X2", error: "duplicate suffix \"SAE\"" },
        BadInstTest { input: "VADDPD.RZ_SAE.SAE X0, X1, X2", error: "bad suffix combination" },
        BadInstTest { input: "BSWAPW DX", error: "unrecognized instruction" },
        BadInstTest { input: "BSWAPW R11", error: "unrecognized instruction" }
    ])
}

function test_bad_inst_parser(mutable t: &testing::T, goarch: string, tests: [BadInstTest]) {
    for (i, test) in tests {
        let (arch, ctxt) = set_arch(goarch)
        let tokenizer = lex::new_tokenizer("", strings::new_reader(test.input + "\n"), nil)
        let mutable parser = new_parser(ctxt, arch, tokenizer)
        let err = try_parse(t, function() {
            parser.parse()
        })
        when {
            err == nil => {
                t.common.errorf("#%d: %q: want error %q; have none", i, test.input, test.error)
            }
            not strings::contains(err.error(), test.error) => {
                t.common.errorf("#%d: %q: want error %q; have %q", i, test.input, test.error, err)
            }
        }
    }
}
