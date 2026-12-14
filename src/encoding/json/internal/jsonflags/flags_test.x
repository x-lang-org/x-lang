// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/internal/jsonflags/flags_test.go
module jsonflags

import testing

export function test_flags(mutable t: &testing::T) {
    struct Check {
        want: Flags,
    }
    struct Join {
        in: Flags,
    }
    struct Set {
        in: Bools,
    }
    struct Clear {
        in: Bools,
    }
    struct Get {
        in: Bools,
        want: boolean,
        want_ok: boolean,
    }
    let calls: [any] = [
        Get { in: ALLOW_DUPLICATE_NAMES, want: false, want_ok: false },
        Set { in: ALLOW_DUPLICATE_NAMES | 0 },
        Get { in: ALLOW_DUPLICATE_NAMES, want: false, want_ok: true },
        Set { in: ALLOW_DUPLICATE_NAMES | 1 },
        Get { in: ALLOW_DUPLICATE_NAMES, want: true, want_ok: true },
        Check { want: Flags { presence: ALLOW_DUPLICATE_NAMES as uint64, values: ALLOW_DUPLICATE_NAMES as uint64 } },
        Get { in: ALLOW_INVALID_UTF8, want: false, want_ok: false },
        Set { in: ALLOW_INVALID_UTF8 | 1 },
        Get { in: ALLOW_INVALID_UTF8, want: true, want_ok: true },
        Set { in: ALLOW_INVALID_UTF8 | 0 },
        Get { in: ALLOW_INVALID_UTF8, want: false, want_ok: true },
        Get { in: ALLOW_DUPLICATE_NAMES, want: true, want_ok: true },
        Check { want: Flags { presence: (ALLOW_DUPLICATE_NAMES | ALLOW_INVALID_UTF8) as uint64, values: ALLOW_DUPLICATE_NAMES as uint64 } },
        Set { in: ALLOW_DUPLICATE_NAMES | ALLOW_INVALID_UTF8 | 0 },
        Check { want: Flags { presence: (ALLOW_DUPLICATE_NAMES | ALLOW_INVALID_UTF8) as uint64, values: 0 as uint64 } },
        Set { in: ALLOW_DUPLICATE_NAMES | ALLOW_INVALID_UTF8 | 0 },
        Check { want: Flags { presence: (ALLOW_DUPLICATE_NAMES | ALLOW_INVALID_UTF8) as uint64, values: 0 as uint64 } },
        Set { in: ALLOW_DUPLICATE_NAMES | ALLOW_INVALID_UTF8 | 1 },
        Check { want: Flags { presence: (ALLOW_DUPLICATE_NAMES | ALLOW_INVALID_UTF8) as uint64, values: (ALLOW_DUPLICATE_NAMES | ALLOW_INVALID_UTF8) as uint64 } },
        Join { in: Flags { presence: 0, values: 0 } },
        Check { want: Flags { presence: (ALLOW_DUPLICATE_NAMES | ALLOW_INVALID_UTF8) as uint64, values: (ALLOW_DUPLICATE_NAMES | ALLOW_INVALID_UTF8) as uint64 } },
        Join { in: Flags { presence: (MULTILINE | ALLOW_INVALID_UTF8) as uint64, values: ALLOW_DUPLICATE_NAMES as uint64 } },
        Check { want: Flags { presence: (MULTILINE | ALLOW_DUPLICATE_NAMES | ALLOW_INVALID_UTF8) as uint64, values: ALLOW_DUPLICATE_NAMES as uint64 } },
        Clear { in: ALLOW_DUPLICATE_NAMES | ALLOW_INVALID_UTF8 },
        Check { want: Flags { presence: MULTILINE as uint64, values: 0 as uint64 } },
        Set { in: ALLOW_INVALID_UTF8 | DETERMINISTIC | REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1 },
        Set { in: MULTILINE | STRINGIFY_NUMBERS | 0 },
        Check { want: Flags { presence: (ALLOW_INVALID_UTF8 | DETERMINISTIC | REPORT_ERRORS_WITH_LEGACY_SEMANTICS | MULTILINE | STRINGIFY_NUMBERS) as uint64, values: (ALLOW_INVALID_UTF8 | DETERMINISTIC | REPORT_ERRORS_WITH_LEGACY_SEMANTICS) as uint64 } },
        Clear { in: ~ALL_CODER_FLAGS },
        Check { want: Flags { presence: (ALLOW_INVALID_UTF8 | MULTILINE) as uint64, values: ALLOW_INVALID_UTF8 as uint64 } }
    ]
    let mutable fs = Flags {}
    for (i, call) in calls {
        when call is {
            Join as call => {
                fs.join(call.in)
            }
            Set as call => {
                fs.set(call.in)
            }
            Clear as call => {
                fs.clear(call.in)
            }
            Get as call => {
                let got = fs.get(call.in)
                let got_ok = fs.has(call.in)
                if got != call.want or got_ok != call.want_ok {
                    t.common.fatalf("%d: GetOk = (%v, %v), want (%v, %v)", i, got, got_ok, call.want, call.want_ok)
                }
            }
            Check as call => {
                if fs != call.want {
                    t.common.fatalf("%d: got %x, want %x", i, fs, call.want)
                }
            }
        }
    }
}
