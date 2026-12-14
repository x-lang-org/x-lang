// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/doc/synopsis_test.go
module doc

import testing

let tests: [struct { txt: string, fsl: integer, syn: string }] = [
    struct { txt: string, fsl: integer, syn: string } { txt: "", fsl: 0, syn: "" },
    struct { txt: string, fsl: integer, syn: string } { txt: "foo", fsl: 3, syn: "foo" },
    struct { txt: string, fsl: integer, syn: string } { txt: "foo.", fsl: 4, syn: "foo." },
    struct { txt: string, fsl: integer, syn: string } { txt: "foo.bar", fsl: 7, syn: "foo.bar" },
    struct { txt: string, fsl: integer, syn: string } { txt: "  foo.  ", fsl: 6, syn: "foo." },
    struct { txt: string, fsl: integer, syn: string } { txt: "  foo\t  bar.\n", fsl: 12, syn: "foo bar." },
    struct { txt: string, fsl: integer, syn: string } { txt: "  foo\t  bar.\n", fsl: 12, syn: "foo bar." },
    struct { txt: string, fsl: integer, syn: string } { txt: "a  b\n\nc\r\rd\t\t", fsl: 12, syn: "a b" },
    struct { txt: string, fsl: integer, syn: string } { txt: "a  b\n\nc\r\rd\t\t  . BLA", fsl: 15, syn: "a b" },
    struct { txt: string, fsl: integer, syn: string } { txt: "Package poems by T.S.Eliot. To rhyme...", fsl: 27, syn: "Package poems by T.S.Eliot." },
    struct { txt: string, fsl: integer, syn: string } { txt: "Package poems by T. S. Eliot. To rhyme...", fsl: 29, syn: "Package poems by T. S. Eliot." },
    struct { txt: string, fsl: integer, syn: string } { txt: "foo implements the foo ABI. The foo ABI is...", fsl: 27, syn: "foo implements the foo ABI." },
    struct { txt: string, fsl: integer, syn: string } { txt: "Package\nfoo. ..", fsl: 12, syn: "Package foo." },
    struct { txt: string, fsl: integer, syn: string } { txt: "P . Q.", fsl: 3, syn: "P ." },
    struct { txt: string, fsl: integer, syn: string } { txt: "P. Q.   ", fsl: 8, syn: "P. Q." },
    struct { txt: string, fsl: integer, syn: string } { txt: "Package Καλημέρα κόσμε.", fsl: 36, syn: "Package Καλημέρα κόσμε." },
    struct { txt: string, fsl: integer, syn: string } { txt: "Package こんにちは 世界\n", fsl: 31, syn: "Package こんにちは 世界" },
    struct { txt: string, fsl: integer, syn: string } { txt: "Package こんにちは。世界", fsl: 26, syn: "Package こんにちは。" },
    struct { txt: string, fsl: integer, syn: string } { txt: "Package 안녕．世界", fsl: 17, syn: "Package 안녕．" },
    struct { txt: string, fsl: integer, syn: string } { txt: "Package foo does bar.", fsl: 21, syn: "Package foo does bar." },
    struct { txt: string, fsl: integer, syn: string } { txt: "Copyright 2012 Google, Inc. Package foo does bar.", fsl: 27, syn: "" },
    struct { txt: string, fsl: integer, syn: string } { txt: "All Rights reserved. Package foo does bar.", fsl: 20, syn: "" },
    struct { txt: string, fsl: integer, syn: string } { txt: "All rights reserved. Package foo does bar.", fsl: 20, syn: "" },
    struct { txt: string, fsl: integer, syn: string } { txt: "Authors: foo@bar.com. Package foo does bar.", fsl: 21, syn: "" },
    struct { txt: string, fsl: integer, syn: string } { txt: "typically invoked as ``go tool asm'',", fsl: 37, syn: "typically invoked as “go tool asm”," }
]

export function test_synopsis(mutable t: &testing::T) {
    for e in tests {
        let fs = first_sentence(e.txt)
        if fs != e.txt[..<e.fsl] {
            t.common.errorf("firstSentence(%q) = %q, want %q", e.txt, fs, e.txt[..<e.fsl])
        }
        let syn = synopsis(e.txt)
        if syn != e.syn {
            t.common.errorf("Synopsis(%q) = %q, want %q", e.txt, syn, e.syn)
        }
    }
}
