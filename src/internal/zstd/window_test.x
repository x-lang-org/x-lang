// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/zstd/window_test.go
module zstd

import bytes
import fmt
import testing

function make_sequence(start: integer, n: integer) -> [byte] {
    let mutable seq: [byte] = nil
    {
        let mutable i = 0
        while i < n {
            seq = seq.appending((start + i) as byte)
            i += 1
        }
    }
    return seq
}

export function test_window(mutable t: &testing::T) {
    {
        let mutable size = 0
        while size <= 3 {
            {
                let mutable i = 0
                while i <= 2 * size {
                    let a = make_sequence('a', i)
                    {
                        let mutable j = 0
                        while j <= 2 * size {
                            let b = make_sequence('a' + i, j)
                            {
                                let mutable k = 0
                                while k <= 2 * size {
                                    let c = make_sequence('a' + i + j, k)
                                    t.run(fmt::sprintf("%d-%d-%d-%d", size, i, j, k), function(t: &testing::T) {
                                        test_window_inner(t, size, a, b, c)
                                    })
                                    k += 1
                                }
                            }
                            j += 1
                        }
                    }
                    i += 1
                }
            }
            size += 1
        }
    }
}

// test_window_inner tests window by saving three sequences of bytes to it.
// Third sequence tests read offset that can become non-zero only after second save.
function test_window_inner(mutable t: &testing::T, size: integer, a: [byte], b: [byte], c: [byte]) {
    let mutable w = Window {}
    w.reset(size)
    w.save(a)
    w.save(b)
    w.save(c)
    let mutable tail: [byte] = nil
    tail = tail.extend(a)
    tail = tail.extend(b)
    tail = tail.extend(c)
    if tail.length() > size {
        tail = tail[tail.length() - size..]
    }
    if w.len() != tail.length() as uint32 {
        t.common.errorf("wrong data length: got: %d, want: %d", w.len(), tail.length())
    }
    let mutable from: uint32 = 0
    let mutable to: uint32 = 0
    {
        from = 0
        while from <= tail.length() as uint32 {
            {
                to = from
                while to <= tail.length() as uint32 {
                    let got = w.append_to(nil, from, to)
                    let want = tail[from..<to]
                    if not bytes::equal(got, want) {
                        t.common.errorf("wrong data at [%d:%d]: got %q, want %q", from, to, got, want)
                    }
                    to += 1
                }
            }
            from += 1
        }
    }
}
