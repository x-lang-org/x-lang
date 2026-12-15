// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/doc/comment/wrap_test.x
module comment

import flag
import fmt
import math.rand
import testing
import time
import unicode.utf8

let mutable wrap_seed = flag::int64_val("wrapseed", 0, "use `seed` for wrap test (default auto-seeds)")

export function test_wrap(mutable t: &testing::T) {
    if *wrap_seed == 0 {
        *wrap_seed = time::now().unix_nano()
    }
    t.logf("-wrapseed=%#x\n", *wrap_seed)
    let mutable r = rand::new(rand::new_source(*wrap_seed))
    let s = "1234567890αβcdefghijklmnopqrstuvwxyz"
    let s_n = utf8::rune_count_in_string(s)
    let mutable words: [string] = nil
    {
        let mutable i = 0
        while i < 100 {
            let mutable n = 1 + r.intn(s_n - 1)
            if n >= 12 {
                n += 1
            }
            if n >= 11 {
                n += 1
            }
            words = words.appending(s[..<n])
            i += 1
        }
    }
    {
        let mutable n_iter_0 = 1
        while n_iter_0 <= words.length() and not t.failed() {
            let mutable n = n_iter_0
            t.run(fmt::sprint("n=", n), function(mutable t: &testing::T) {
                let words = words[..<n]
                t.logf("words: %v", words)
                {
                    let mutable max_iter_1 = 1
                    while max_iter_1 < 100 and not t.failed() {
                        let mutable max = max_iter_1
                        t.run(fmt::sprint("max=", max), function(mutable t: &testing::T) {
                            let seq = wrap(words, max)
                            let mutable start = 0
                            let mutable score = 0 as int64
                            if seq.length() == 0 {
                                t.fatalf("wrap seq is empty")
                            }
                            if seq[0] != 0 {
                                t.fatalf("wrap seq does not start with 0")
                            }
                            for n in seq[1..] {
                                if n <= start {
                                    t.fatalf("wrap seq is non-increasing: %v", seq)
                                }
                                if n > words.length() {
                                    t.fatalf("wrap seq contains %d > %d: %v", n, words.length(), seq)
                                }
                                let mutable size = -1
                                for s in words[start..<n] {
                                    size += 1 + utf8::rune_count_in_string(s)
                                }
                                if n - start == 1 and size >= max {
                                } else if size > max {
                                    t.fatalf("wrap used overlong line %d:%d: %v", start, n, words[start..<n])
                                } else if n != words.length() {
                                    score += ((max - size) as int64) * ((max - size) as int64) + wrap_penalty(words[n - 1])
                                }
                                start = n
                            }
                            if start != words.length() {
                                t.fatalf("wrap seq does not use all words (%d < %d): %v", start, words.length(), seq)
                            }
                            let (slow_seq, slow_score) = wrap_slow(words, max)
                            if score != slow_score {
                                t.fatalf("wrap score = %d != wrapSlow score %d\nwrap: %v\nslow: %v", score, slow_score, seq, slow_seq)
                            }
                        })
                        max_iter_1 += 1
                    }
                }
            })
            n_iter_0 += 1
        }
    }
}

// wrap_slow is an O(n²) reference implementation for wrap.
// It returns a minimal-score sequence along with the score.
// It is OK if wrap returns a different sequence as long as that
// sequence has the same score.
function wrap_slow(words: [string], max: integer) -> ([integer], int64) {
    let mutable seq: [integer] = nil
    let mutable best = ([int64])::with_length(words.length() + 1)
    let mutable bestleft = ([integer])::with_length(words.length() + 1)
    best[0] = 0
    for (i, w) in words {
        if utf8::rune_count_in_string(w) >= max {
            best[i + 1] = best[i]
            continue
        }
        best[i + 1] = 1e18
        let p = wrap_penalty(w)
        let mutable n = -1
        {
            let mutable j = i
            while j >= 0 {
                n += 1 + utf8::rune_count_in_string(words[j])
                if n > max {
                    break
                }
                let mutable line = ((n - max) as int64) * ((n - max) as int64) + p
                if i == words.length() - 1 {
                    line = 0
                }
                let s = best[j] + line
                if best[i + 1] > s {
                    best[i + 1] = s
                    bestleft[i + 1] = j
                }
                j -= 1
            }
        }
    }
    let mutable n = 1
    {
        let mutable m = words.length()
        while m > 0 {
            n += 1
            m = bestleft[m]
        }
    }
    seq = ([integer])::with_length(n)
    {
        let mutable m = words.length()
        while m > 0 {
            n -= 1
            seq[n] = m
            m = bestleft[m]
        }
    }
    return (seq, best[words.length()])
}
