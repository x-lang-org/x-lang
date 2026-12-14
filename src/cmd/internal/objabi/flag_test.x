// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/objabi/flag_test.go
module objabi

import slices
import testing

export function test_parse_args(mutable t: &testing::T) {
    t.parallel()
    let tests: [struct { name: string, input: string, want: [string] }] = [
        struct { name: string, input: string, want: [string] } { name: "crlf", input: "a\r\nb", want: ["a", "b"] },
        struct { name: string, input: string, want: [string] } { name: "newline", input: "a\nb", want: ["a", "b"] },
        struct { name: string, input: string, want: [string] } { name: "null byte in arg", input: "a\x00b", want: ["a\x00b"] },
        struct { name: string, input: string, want: [string] } { name: "null byte only", input: "\x00", want: ["\x00"] },
        struct { name: string, input: string, want: [string] } { name: "leading newline", input: "\na\nb", want: ["a", "b"] },
        struct { name: string, input: string, want: [string] } { name: "empty quotes", input: "a\n''\nb", want: ["a", "", "b"] },
        struct { name: string, input: string, want: [string] } { name: "quoted newlines", input: "a\n'a\n\nb'\nb", want: ["a", "a\n\nb", "b"] },
        struct { name: string, input: string, want: [string] } { name: "single quote no escapes", input: "'a\\$VAR' '\\\"'", want: ["a\\$VAR", "\\\""] },
        struct { name: string, input: string, want: [string] } { name: "line continuation", input: "\"ab\\\ncd\" ef\\\ngh", want: ["abcd", "efgh"] },
        struct { name: string, input: string, want: [string] } { name: "line continuation crlf", input: "\"ab\\\r\ncd\" ef\\\r\ngh", want: ["abcd", "efgh"] },
        struct { name: string, input: string, want: [string] } { name: "double quote escapes", input: "\"\\$VAR\" \"\\`\" \"\\\"\" \"\\\\\" \"\\n\" \"\\t\"", want: ["$VAR", "`", "\"", "\\", "\\n", "\\t"] },
        struct { name: string, input: string, want: [string] } { name: "whitespace only", input: "\t \n \t ", want: nil },
        struct { name: string, input: string, want: [string] } { name: "single space", input: " ", want: nil },
        struct { name: string, input: string, want: [string] } { name: "multiple spaces", input: "   ", want: nil },
        struct { name: string, input: string, want: [string] } { name: "basic split", input: "a b c", want: ["a", "b", "c"] },
        struct { name: string, input: string, want: [string] } { name: "tabs", input: "a\tb\tc", want: ["a", "b", "c"] },
        struct { name: string, input: string, want: [string] } { name: "mixed quotes", input: "a 'b c' \"d e\"", want: ["a", "b c", "d e"] },
        struct { name: string, input: string, want: [string] } { name: "adjacent quotes", input: "'a'\"b\"", want: ["ab"] },
        struct { name: string, input: string, want: [string] } { name: "empty input", input: "", want: nil },
        struct { name: string, input: string, want: [string] } { name: "empty single quotes", input: "''", want: [""] },
        struct { name: string, input: string, want: [string] } { name: "empty double quotes", input: "\"\"", want: [""] },
        struct { name: string, input: string, want: [string] } { name: "nested quotes in single", input: "'\"hello\"'", want: ["\"hello\""] },
        struct { name: string, input: string, want: [string] } { name: "nested quotes in double", input: "\"'hello'\"", want: ["'hello'"] },
        struct { name: string, input: string, want: [string] } { name: "backslash escape outside quotes", input: "\\abc", want: ["abc"] },
        struct { name: string, input: string, want: [string] } { name: "trailing backslash", input: "abc\\", want: ["abc"] }
    ]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let got = parse_args(tt.input as [byte])
            if not slices::equal(got, tt.want) {
                t.common.errorf("parseArgs(%q) = %q, want %q", tt.input, got, tt.want)
            }
        })
    }
}
