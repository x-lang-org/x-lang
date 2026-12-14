// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/fmt/errors_test.go
module fmt_test

import errors
import fmt
import reflect
import testing

export function test_errorf(mutable t: &testing::T) {
    let no_vet_errorf = fmt::errorf
    let wrapped = errors::new("inner error")
    for test in [
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: fmt::errorf("%w", wrapped), want_text: "inner error", want_unwrap: wrapped },
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: fmt::errorf("added context: %w", wrapped), want_text: "added context: inner error", want_unwrap: wrapped },
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: fmt::errorf("%w with added context", wrapped), want_text: "inner error with added context", want_unwrap: wrapped },
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: fmt::errorf("%s %w %v", "prefix", wrapped, "suffix"), want_text: "prefix inner error suffix", want_unwrap: wrapped },
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: fmt::errorf("%[2]s: %[1]w", wrapped, "positional verb"), want_text: "positional verb: inner error", want_unwrap: wrapped },
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: fmt::errorf("%v", wrapped), want_text: "inner error" },
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: fmt::errorf("added context: %v", wrapped), want_text: "added context: inner error" },
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: fmt::errorf("%v with added context", wrapped), want_text: "inner error with added context" },
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: no_vet_errorf("%w is not an error", "not-an-error"), want_text: "%!w(string=not-an-error) is not an error" },
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: fmt::errorf("no verbs"), want_text: "no verbs" },
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: no_vet_errorf("no verbs with extra arg", "extra"), want_text: "no verbs with extra arg%!(EXTRA string=extra)" },
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: no_vet_errorf("too many verbs: %w %v"), want_text: "too many verbs: %!w(MISSING) %!v(MISSING)" },
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: no_vet_errorf("wrapped two errors: %w %w", "1" as ErrString, "2" as ErrString), want_text: "wrapped two errors: 1 2", want_split: ["1" as ErrString, "2" as ErrString] },
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: no_vet_errorf("wrapped three errors: %w %w %w", "1" as ErrString, "2" as ErrString, "3" as ErrString), want_text: "wrapped three errors: 1 2 3", want_split: ["1" as ErrString, "2" as ErrString, "3" as ErrString] },
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: no_vet_errorf("wrapped nil error: %w %w %w", "1" as ErrString, nil, "2" as ErrString), want_text: "wrapped nil error: 1 %!w(<nil>) 2", want_split: ["1" as ErrString, "2" as ErrString] },
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: no_vet_errorf("wrapped one non-error: %w %w %w", "1" as ErrString, "not-an-error", "3" as ErrString), want_text: "wrapped one non-error: 1 %!w(string=not-an-error) 3", want_split: ["1" as ErrString, "3" as ErrString] },
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: fmt::errorf("wrapped errors out of order: %[3]w %[2]w %[1]w", "1" as ErrString, "2" as ErrString, "3" as ErrString), want_text: "wrapped errors out of order: 3 2 1", want_split: ["1" as ErrString, "2" as ErrString, "3" as ErrString] },
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: fmt::errorf("wrapped several times: %[1]w %[1]w %[2]w %[1]w", "1" as ErrString, "2" as ErrString), want_text: "wrapped several times: 1 1 2 1", want_split: ["1" as ErrString, "2" as ErrString] },
        struct { err: Error, want_text: string, want_unwrap: Error, want_split: [Error] } { err: fmt::errorf("%w", nil), want_text: "%!w(<nil>)", want_unwrap: nil }
    ] {
        {
            let got = errors::unwrap(test.err)
            let want = test.want_unwrap
            if got != want {
                t.common.errorf("Formatted error: %v\nerrors.Unwrap() = %v, want %v", test.err, got, want)
            }
        }
        {
            let got = split_err(test.err)
            let want = test.want_split
            if not reflect::deep_equal(got, want) {
                t.common.errorf("Formatted error: %v\nUnwrap() []error = %v, want %v", test.err, got, want)
            }
        }
        {
            let got = test.err.error()
            let want = test.want_text
            if got != want {
                t.common.errorf("err.Error() = %q, want %q", got, want)
            }
        }
    }
}

function split_err(err: Error) -> [Error] {
    {
        let (e, ok) = try_as<interface { function unwrap() -> [Error] }>(err)
        if ok {
            return e.unwrap()
        }
    }
    return nil
}

type ErrString = string

export function (e: ErrString).error() -> string {
    return e as string
}
