// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/cookiejar/punycode.go
module cookiejar

import fmt
import net.http.internal.ascii
import strings
import unicode.utf8

const BASE: int32 = 36

const DAMP: int32 = 700

const INITIAL_BIAS: int32 = 72

const INITIAL_N: int32 = 128

const SKEW: int32 = 38

const TMAX: int32 = 26

const TMIN: int32 = 1

// encode encodes a string as specified in section 6.3 and prepends prefix to
// the result.
// The "while h < length(input)" line in the specification becomes "for
// remaining != 0" in the Go code, because s.length() in Go is in bytes, not characters.
function encode(prefix: string, s: string) -> (string, Error) {
    let mutable output = ([byte])::with_length_and_capacity(prefix.length(), prefix.length() + 1 + 2 * s.length())
    output.copy_from(prefix)
    let mutable delta = 0 as int32
    let mutable n = INITIAL_N
    let mutable bias = INITIAL_BIAS
    let mutable b = 0 as int32
    let mutable remaining = 0 as int32
    for r in s {
        if r < utf8::RUNE_SELF {
            b += 1
            output = output.appending(r as byte)
        } else {
            remaining += 1
        }
    }
    let mutable h = b
    if b > 0 {
        output = output.appending('-')
    }
    while remaining != 0 {
        let mutable m = 0x7fffffff as int32
        for r in s {
            if m > r and r >= n {
                m = r
            }
        }
        delta += (m - n) * (h + 1)
        if delta < 0 {
            return ("", fmt::errorf("cookiejar: invalid label %q", s))
        }
        n = m
        for r in s {
            if r < n {
                delta += 1
                if delta < 0 {
                    return ("", fmt::errorf("cookiejar: invalid label %q", s))
                }
                continue
            }
            if r > n {
                continue
            }
            let mutable q = delta
            {
                let mutable k = BASE
                loop {
                    let mutable t = k - bias
                    if t < TMIN {
                        t = TMIN
                    } else if t > TMAX {
                        t = TMAX
                    }
                    if q < t {
                        break
                    }
                    output = output.appending(encode_digit(t + (q - t) % (BASE - t)))
                    q = (q - t) / (BASE - t)
                    k += BASE
                }
            }
            output = output.appending(encode_digit(q))
            bias = adapt(delta, h + 1, h == b)
            delta = 0
            h += 1
            remaining -= 1
        }
        delta += 1
        n += 1
    }
    return (output as string, nil)
}

function encode_digit(digit: int32) -> byte {
    when {
        0 <= digit and digit < 26 => {
            return (digit + 'a') as byte
        }
        26 <= digit and digit < 36 => {
            return (digit + '0' - 26) as byte
        }
    }
    panic("cookiejar: internal error in punycode encoding")
}

// adapt is the bias adaptation function specified in section 6.1.
function adapt(mutable delta: int32, num_points: int32, first_time: boolean) -> int32 {
    if first_time {
        delta /= DAMP
    } else {
        delta /= 2
    }
    delta += delta / num_points
    let mutable k = 0 as int32
    while delta > (BASE - TMIN) * TMAX / 2 {
        delta /= BASE - TMIN
        k += BASE
    }
    return k + (BASE - TMIN + 1) * delta / (delta + SKEW)
}

// ACE_PREFIX is the ASCII Compatible Encoding prefix.
const ACE_PREFIX = "xn--"

// to_ascii converts a domain or domain label to its ASCII form. For example,
// toASCII("bücher.example.com") is "xn--bcher-kva.example.com", and
// toASCII("golang") is "golang".
function to_ascii(s: string) -> (string, Error) {
    if ascii::is(s) {
        return (s, nil)
    }
    let mutable labels = strings::split(s, ".")
    for (i, label) in labels {
        if not ascii::is(label) {
            let (a, err) = encode(ACE_PREFIX, label)
            if err != nil {
                return ("", err)
            }
            labels[i] = a
        }
    }
    return (strings::join(labels, "."), nil)
}
