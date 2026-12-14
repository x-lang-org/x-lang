// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/testtrace/expectation.go
module testtrace

import bufio
import bytes
import fmt
import regexp
import strconv
import strings

// Expectation represents the expected result of some operation.
export struct Expectation {
    failure: boolean,
    error_matcher: &regexp::Regexp,
}

// expect_success returns an Expectation that trivially expects success.
export function expect_success() -> &Expectation {
    return &Expectation {}
}

// Expectation.check validates whether err conforms to the expectation. Returns
// an error if it does not conform.
// Conformance means that if failure is true, then err must be non-nil.
// If err is non-nil, then it must match errorMatcher.
export function (mutable e: &Expectation).check(err: Error) -> Error {
    if not e.failure and err != nil {
        return fmt::errorf("unexpected error while reading the trace: %v", err)
    }
    if e.failure and err == nil {
        return fmt::errorf("expected error while reading the trace: want something matching %q, got none", e.error_matcher)
    }
    if e.failure and err != nil and not e.error_matcher.match_string(err.error()) {
        return fmt::errorf("unexpected error while reading the trace: want something matching %q, got %s", e.error_matcher, err.error())
    }
    return nil
}

// parse_expectation parses the serialized form of an Expectation.
export function parse_expectation(data: [byte]) -> (&Expectation, Error) {
    let mutable exp = &Expectation {}
    let mutable s = bufio::new_scanner(bytes::new_reader(data))
    if s.scan() {
        let c = strings::split_n(s.text(), " ", 2)
        when c[0] is {
            "SUCCESS" => {
            }
            "FAILURE" => {
                exp.failure = true
                if c.length() != 2 {
                    return (exp, fmt::errorf("bad header line for FAILURE: %q", s.text()))
                }
                let (matcher, err) = parse_matcher(c[1])
                if err != nil {
                    return (exp, err)
                }
                exp.error_matcher = matcher
            }
            _ => {
                return (exp, fmt::errorf("bad header line: %q", s.text()))
            }
        }
        return (exp, nil)
    }
    return (exp, s.err())
}

function parse_matcher(quoted: string) -> (&regexp::Regexp, Error) {
    let (pattern, mutable err) = strconv::unquote(quoted)
    if err != nil {
        return (nil, fmt::errorf("malformed pattern: not correctly quoted: %s: %v", quoted, err))
    }
    let mutable matcher: &regexp::Regexp = nil
    (matcher, err) = regexp::compile(pattern)
    if err != nil {
        return (nil, fmt::errorf("malformed pattern: not a valid regexp: %s: %v", pattern, err))
    }
    return (matcher, nil)
}
