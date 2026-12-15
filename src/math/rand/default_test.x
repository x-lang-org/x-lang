// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/math/rand/default_test.x
module rand_test

import fmt
import internal.race
import internal.testenv
import math.rand as .
import os
import runtime
import strconv
import sync
import testing

// Test that racy access to the default functions behaves reasonably.
export function test_default_race(mutable t: &testing::T) {
    if testing::short() and not race::ENABLED {
        t.skip("skipping starting another executable in short mode")
    }
    const ENV = "GO_RAND_TEST_HELPER_CODE"
    {
        let v = os::getenv(ENV)
        if v != "" {
            do_default_test(t, v)
            return
        }
    }
    t.parallel()
    {
        let mutable i_iter_0 = 0
        while i_iter_0 < 6 {
            let mutable i = i_iter_0
            t.run(strconv::itoa(i), function(mutable t: &testing::T) {
                t.parallel()
                let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^TestDefaultRace$")
                cmd = testenv::clean_cmd_env(cmd)
                cmd.env = cmd.env.appending(fmt::sprintf("GO_RAND_TEST_HELPER_CODE=%d", i / 2))
                if i % 2 != 0 {
                    cmd.env = cmd.env.appending("GODEBUG=randautoseed=0")
                }
                let (out, err) = cmd.combined_output()
                if out.length() > 0 {
                    t.logf("%s", out)
                }
                if err != nil {
                    t.error(err)
                }
            })
            i_iter_0 += 1
        }
    }
}

// do_default_test should be run before there have been any calls to the
// top-level math/rand functions. Make sure that we can make concurrent
// calls to top-level functions and to Seed without any duplicate values.
// This will also give the race detector a change to report any problems.
function do_default_test(mutable t: &testing::T, v: string) {
    let (code, err) = strconv::atoi(v)
    if err != nil {
        t.fatalf("internal error: unrecognized code %q", v)
    }
    let mutable goroutines = runtime::gomaxprocs(0)
    if goroutines < 4 {
        goroutines = 4
    }
    let ch = Channel<uint64>::new(goroutines * 3)
    let mutable wg = sync::WaitGroup {}
    when code is {
        0 => {
            wg.add(goroutines)
            {
                let mutable i = 0
                while i < goroutines {
                    concurrently { function(s: int64) {
                        defer wg.done()
                        seed(s)
                    }((i as int64) + 100) }
                    i += 1
                }
            }
            wg.add(goroutines)
            {
                let mutable i = 0
                while i < goroutines {
                    concurrently { function() {
                        defer wg.done()
                        ch.send(uint64_val())
                    }() }
                    i += 1
                }
            }
        }
        1 => {
            wg.add(goroutines)
            {
                let mutable i = 0
                while i < goroutines {
                    concurrently { function() {
                        defer wg.done()
                        ch.send(uint64_val())
                    }() }
                    i += 1
                }
            }
        }
        2 => {
            ch.send(uint64_val())
            wg.add(goroutines)
            {
                let mutable i = 0
                while i < goroutines {
                    concurrently { function(s: int64) {
                        defer wg.done()
                        seed(s)
                    }((i as int64) + 100) }
                    i += 1
                }
            }
            wg.add(goroutines)
            {
                let mutable i = 0
                while i < goroutines {
                    concurrently { function() {
                        defer wg.done()
                        ch.send(uint64_val())
                    }() }
                    i += 1
                }
            }
        }
        _ => {
            t.fatalf("internal error: unrecognized code %d", code)
        }
    }
    concurrently { function() {
        wg.wait()
        ch.close()
    }() }
    let mutable m = ({uint64: boolean})::new()
    for i in ch {
        if m[i] {
            t.errorf("saw %d twice", i)
        }
        m[i] = true
    }
}
