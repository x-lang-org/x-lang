// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/testing/sub_test.x
module testing

import bytes
import fmt
import regexp
import runtime
import slices
import strings
import sync
import sync.atomic
import time

function init() {
    bench_time.d = 100 * time::MILLISECOND
}

export function test_test_state(mutable t: &T) {
    const ADD1 = 0
    const DONE = 1
    struct Call {
        typ: integer,
        running: integer,
        waiting: integer,
        started: boolean,
    }
    let test_cases: [struct { max: integer, run: [Call] }] = [struct { max: integer, run: [Call] } { max: 1, run: [Call { typ: ADD1, running: 1, waiting: 0, started: true }, Call { typ: DONE, running: 0, waiting: 0, started: false }] }, struct { max: integer, run: [Call] } { max: 1, run: [
        Call { typ: ADD1, running: 1, waiting: 0, started: true },
        Call { typ: ADD1, running: 1, waiting: 1, started: false },
        Call { typ: DONE, running: 1, waiting: 0, started: true },
        Call { typ: DONE, running: 0, waiting: 0, started: false },
        Call { typ: ADD1, running: 1, waiting: 0, started: true }
    ] }, struct { max: integer, run: [Call] } { max: 3, run: [
        Call { typ: ADD1, running: 1, waiting: 0, started: true },
        Call { typ: ADD1, running: 2, waiting: 0, started: true },
        Call { typ: ADD1, running: 3, waiting: 0, started: true },
        Call { typ: ADD1, running: 3, waiting: 1, started: false },
        Call { typ: ADD1, running: 3, waiting: 2, started: false },
        Call { typ: ADD1, running: 3, waiting: 3, started: false },
        Call { typ: DONE, running: 3, waiting: 2, started: true },
        Call { typ: ADD1, running: 3, waiting: 3, started: false },
        Call { typ: DONE, running: 3, waiting: 2, started: true },
        Call { typ: DONE, running: 3, waiting: 1, started: true },
        Call { typ: DONE, running: 3, waiting: 0, started: true },
        Call { typ: DONE, running: 2, waiting: 0, started: false },
        Call { typ: DONE, running: 1, waiting: 0, started: false },
        Call { typ: DONE, running: 0, waiting: 0, started: false }
    ] }]
    for (i, tc) in test_cases {
        let tstate = &TestState { start_parallel: Channel<boolean>::new(), max_parallel: tc.max }
        for (j, call) in tc.run {
            let do_call = function(f: () -> unit) -> Channel<boolean> {
                let done = Channel<boolean>::new()
                concurrently { function() {
                    f()
                    done.send(true)
                }() }
                return done
            }
            let mutable started = false
            when call.typ is {
                ADD1 => {
                    let signal = do_call(tstate.wait_parallel)
                    wait race {
                        signal.receive() => {
                            started = true
                        }
                        tstate.start_parallel.send(true) => {
                            signal.receive()
                        }
                    }
                }
                DONE => {
                    let signal = do_call(tstate.release)
                    wait race {
                        signal.receive() => {
                        }
                        tstate.start_parallel.receive() => {
                            started = true
                            signal.receive()
                        }
                    }
                }
            }
            if started != call.started {
                t.common.errorf("%d:%d:started: got %v; want %v", i, j, started, call.started)
            }
            if tstate.running != call.running {
                t.common.errorf("%d:%d:running: got %v; want %v", i, j, tstate.running, call.running)
            }
            if tstate.num_waiting != call.waiting {
                t.common.errorf("%d:%d:waiting: got %v; want %v", i, j, tstate.num_waiting, call.waiting)
            }
        }
    }
}

export function test_t_run(mutable t: &T) {
    let mutable real_test = t
    let test_cases: [struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit }] = [struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "failnow skips future sequential and parallel tests at same level",
        ok: false,
        max_par: 1,
        output: "\n--- FAIL: failnow skips future sequential and parallel tests at same level (N.NNs)\n    --- FAIL: failnow skips future sequential and parallel tests at same level/#00 (N.NNs)\n    ",
        f: function(mutable t: &T) {
            let mutable ran_seq = false
            let mutable ran_par = false
            t.run("", function(mutable t: &T) {
                t.run("par", function(mutable t: &T) {
                    t.parallel()
                    ran_par = true
                })
                t.run("seq", function(t: &T) {
                    ran_seq = true
                })
                t.common.fail_now()
                t.run("seq", function(t: &T) {
                    real_test.common.error("test must be skipped")
                })
                t.run("par", function(mutable t: &T) {
                    t.parallel()
                    real_test.common.error("test must be skipped.")
                })
            })
            if not ran_par {
                real_test.common.error("parallel test was not run")
            }
            if not ran_seq {
                real_test.common.error("sequential test was not run")
            }
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "failure in parallel test propagates upwards",
        ok: false,
        max_par: 1,
        output: "\n--- FAIL: failure in parallel test propagates upwards (N.NNs)\n    --- FAIL: failure in parallel test propagates upwards/#00 (N.NNs)\n        --- FAIL: failure in parallel test propagates upwards/#00/par (N.NNs)\n        ",
        f: function(mutable t: &T) {
            t.run("", function(mutable t: &T) {
                t.parallel()
                t.run("par", function(mutable t: &T) {
                    t.parallel()
                    t.common.fail()
                })
            })
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "skipping without message, chatty",
        ok: true,
        chatty: true,
        output: "\n=== RUN   skipping without message, chatty\n--- SKIP: skipping without message, chatty (N.NNs)",
        f: function(mutable t: &T) {
            t.common.skip_now()
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "chatty with recursion",
        ok: true,
        chatty: true,
        output: "\n=== RUN   chatty with recursion\n=== RUN   chatty with recursion/#00\n=== RUN   chatty with recursion/#00/#00\n=== RUN   chatty with recursion/#00/#01\n    sub_test.x:NNN: ^V^O^N^[\n--- PASS: chatty with recursion (N.NNs)\n    --- PASS: chatty with recursion/#00 (N.NNs)\n        --- PASS: chatty with recursion/#00/#00 (N.NNs)\n        --- PASS: chatty with recursion/#00/#01 (N.NNs)",
        f: function(mutable t: &T) {
            t.run("", function(mutable t: &T) {
                t.run("", function(t: &T) {
                })
                t.run("", function(mutable t: &T) {
                    t.common.log((MARK_FRAMING as string) + (MARK_ERR_BEGIN as string) + (MARK_ERR_END as string) + (MARK_ESCAPE as string))
                })
            })
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "chatty with recursion and json",
        ok: false,
        chatty: true,
        json: true,
        output: "\n^V=== RUN   chatty with recursion and json\n^V=== RUN   chatty with recursion and json/#00\n^V=== RUN   chatty with recursion and json/#00/#00\n^V--- PASS: chatty with recursion and json/#00/#00 (N.NNs)\n^V=== NAME  chatty with recursion and json/#00\n^V=== RUN   chatty with recursion and json/#00/#01\n    sub_test.x:NNN: skip\n^V--- SKIP: chatty with recursion and json/#00/#01 (N.NNs)\n^V=== NAME  chatty with recursion and json/#00\n^V=== RUN   chatty with recursion and json/#00/#02\n^O    sub_test.x:NNN: fail^N\n^V--- FAIL: chatty with recursion and json/#00/#02 (N.NNs)\n^V=== NAME  chatty with recursion and json/#00\n^V=== RUN   chatty with recursion and json/#00/#03\n^O    sub_test.x:NNN: ^[^O^[^N^[^[^N\n^V--- FAIL: chatty with recursion and json/#00/#03 (N.NNs)\n^V=== NAME  chatty with recursion and json/#00\n^V--- FAIL: chatty with recursion and json/#00 (N.NNs)\n^V=== NAME  chatty with recursion and json\n^V--- FAIL: chatty with recursion and json (N.NNs)\n^V=== NAME  ",
        f: function(mutable t: &T) {
            t.run("", function(mutable t: &T) {
                t.run("", function(t: &T) {
                })
                t.run("", function(mutable t: &T) {
                    t.common.skip("skip")
                })
                t.run("", function(mutable t: &T) {
                    t.common.fatal("fail")
                })
                t.run("", function(mutable t: &T) {
                    t.common.error((MARK_ERR_BEGIN as string) + (MARK_ERR_END as string) + (MARK_ESCAPE as string))
                })
            })
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } { desc: "skipping without message, not chatty", ok: true, f: function(mutable t: &T) {
        t.common.skip_now()
    } }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } { desc: "skipping after error", output: "\n--- FAIL: skipping after error (N.NNs)\n    sub_test.x:NNN: an error\n    sub_test.x:NNN: skipped", f: function(mutable t: &T) {
        t.common.error("an error")
        t.common.skip("skipped")
    } }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "use Run to locally synchronize parallelism",
        ok: true,
        max_par: 1,
        f: function(mutable t: &T) {
            let mutable count: uint32 = 0
            t.run("waitGroup", function(mutable t: &T) {
                {
                    let mutable i = 0
                    while i < 4 {
                        t.run("par", function(mutable t: &T) {
                            t.parallel()
                            atomic::add_uint32(&count, 1)
                        })
                        i += 1
                    }
                }
            })
            if count != 4 {
                t.common.errorf("count was %d; want 4", count)
            }
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "alternate sequential and parallel",
        ok: true,
        max_par: 1,
        f: function(mutable t: &T) {
            t.run("a", function(mutable t: &T) {
                t.parallel()
                t.run("b", function(mutable t: &T) {
                    t.run("c", function(mutable t: &T) {
                        t.parallel()
                    })
                })
            })
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "alternate sequential and parallel 2",
        ok: true,
        max_par: 2,
        f: function(mutable t: &T) {
            {
                let mutable i = 0
                while i < 2 {
                    t.run("a", function(mutable t: &T) {
                        t.parallel()
                        time::sleep(time::NANOSECOND)
                        {
                            let mutable i = 0
                            while i < 2 {
                                t.run("b", function(mutable t: &T) {
                                    time::sleep(time::NANOSECOND)
                                    {
                                        let mutable i = 0
                                        while i < 2 {
                                            t.run("c", function(mutable t: &T) {
                                                t.parallel()
                                                time::sleep(time::NANOSECOND)
                                            })
                                            i += 1
                                        }
                                    }
                                })
                                i += 1
                            }
                        }
                    })
                    i += 1
                }
            }
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "stress test",
        ok: true,
        max_par: 4,
        f: function(mutable t: &T) {
            t.parallel()
            {
                let mutable i = 0
                while i < 12 {
                    t.run("a", function(mutable t: &T) {
                        t.parallel()
                        time::sleep(time::NANOSECOND)
                        {
                            let mutable i = 0
                            while i < 12 {
                                t.run("b", function(mutable t: &T) {
                                    time::sleep(time::NANOSECOND)
                                    {
                                        let mutable i = 0
                                        while i < 12 {
                                            t.run("c", function(mutable t: &T) {
                                                t.parallel()
                                                time::sleep(time::NANOSECOND)
                                                t.run("d1", function(t: &T) {
                                                })
                                                t.run("d2", function(t: &T) {
                                                })
                                                t.run("d3", function(t: &T) {
                                                })
                                                t.run("d4", function(t: &T) {
                                                })
                                            })
                                            i += 1
                                        }
                                    }
                                })
                                i += 1
                            }
                        }
                    })
                    i += 1
                }
            }
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "skip output",
        ok: true,
        max_par: 4,
        f: function(mutable t: &T) {
            t.common.skip()
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "subtest calls error on parent",
        ok: false,
        output: "\n--- FAIL: subtest calls error on parent (N.NNs)\n    sub_test.x:NNN: first this\n    sub_test.x:NNN: and now this!\n    sub_test.x:NNN: oh, and this too",
        max_par: 1,
        f: function(mutable t: &T) {
            t.common.errorf("first this")
            let mutable outer = t
            t.run("", function(t: &T) {
                outer.common.errorf("and now this!")
            })
            t.common.errorf("oh, and this too")
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "subtest calls fatal on parent",
        ok: false,
        output: "\n--- FAIL: subtest calls fatal on parent (N.NNs)\n    sub_test.x:NNN: first this\n    sub_test.x:NNN: and now this!\n    --- FAIL: subtest calls fatal on parent/#00 (N.NNs)\n        testing.x:NNN: test executed panic(nil) or runtime.Goexit: subtest may have called FailNow on a parent test",
        max_par: 1,
        f: function(mutable t: &T) {
            let mutable outer = t
            t.common.errorf("first this")
            t.run("", function(t: &T) {
                outer.common.fatalf("and now this!")
            })
            t.common.errorf("Should not reach here.")
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "subtest calls error on ancestor",
        ok: false,
        output: "\n--- FAIL: subtest calls error on ancestor (N.NNs)\n    sub_test.x:NNN: Report to ancestor\n    --- FAIL: subtest calls error on ancestor/#00 (N.NNs)\n        sub_test.x:NNN: Still do this\n    sub_test.x:NNN: Also do this",
        max_par: 1,
        f: function(mutable t: &T) {
            let mutable outer = t
            t.run("", function(mutable t: &T) {
                t.run("", function(t: &T) {
                    outer.common.errorf("Report to ancestor")
                })
                t.common.errorf("Still do this")
            })
            t.common.errorf("Also do this")
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "subtest calls fatal on ancestor",
        ok: false,
        output: "\n--- FAIL: subtest calls fatal on ancestor (N.NNs)\n    sub_test.x:NNN: Nope",
        max_par: 1,
        f: function(mutable t: &T) {
            let mutable outer = t
            t.run("", function(mutable t: &T) {
                {
                    let mutable i = 0
                    while i < 4 {
                        t.run("", function(t: &T) {
                            outer.common.fatalf("Nope")
                        })
                        t.common.errorf("Don't do this")
                        i += 1
                    }
                }
                t.common.errorf("And neither do this")
            })
            t.common.errorf("Nor this")
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "panic on goroutine fail after test exit",
        ok: false,
        max_par: 4,
        f: function(mutable t: &T) {
            let ch = Channel<boolean>::new()
            t.run("", function(mutable t: &T) {
                concurrently { function() {
                    ch.receive()
                    defer function() {
                        {
                            let r = recover()
                            if r == nil {
                                real_test.common.errorf("expected panic")
                            }
                        }
                        ch.send(true)
                    }()
                    t.common.errorf("failed after success")
                }() }
            })
            ch.send(true)
            ch.receive()
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "log in finished sub test logs to parent",
        ok: false,
        output: "\n\t\t--- FAIL: log in finished sub test logs to parent (N.NNs)\n    sub_test.x:NNN: message2\n    sub_test.x:NNN: message1\n    sub_test.x:NNN: error",
        max_par: 1,
        f: function(mutable t: &T) {
            let ch = Channel<boolean>::new()
            t.run("sub", function(mutable t2: &T) {
                concurrently { function() {
                    ch.receive()
                    t2.common.log("message1")
                    ch.send(true)
                }() }
            })
            t.common.log("message2")
            ch.send(true)
            ch.receive()
            t.common.errorf("error")
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "log in finished sub test with chatty",
        ok: false,
        chatty: true,
        output: "\n\t\t--- FAIL: log in finished sub test with chatty (N.NNs)",
        max_par: 1,
        f: function(mutable t: &T) {
            let ch = Channel<boolean>::new()
            t.run("sub", function(mutable t2: &T) {
                concurrently { function() {
                    ch.receive()
                    t2.common.log("message1")
                    ch.send(true)
                }() }
            })
            t.common.log("message2")
            ch.send(true)
            ch.receive()
            t.common.errorf("error")
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "cleanup when subtest panics",
        ok: false,
        chatty: false,
        output: "\n--- FAIL: cleanup when subtest panics (N.NNs)\n    --- FAIL: cleanup when subtest panics/sub (N.NNs)\n    sub_test.x:NNN: running cleanup",
        f: function(mutable t: &T) {
            t.common.cleanup(function() {
                t.common.log("running cleanup")
            })
            t.run("sub", function(mutable t2: &T) {
                t2.common.fail_now()
            })
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "buffered output gets flushed at test end",
        ok: false,
        output: "\n--- FAIL: buffered output gets flushed at test end (N.NNs)\n    --- FAIL: buffered output gets flushed at test end/#00 (N.NNs)\n        a\n        b",
        f: function(mutable t: &T) {
            t.run("", function(mutable t: &T) {
                let o = t.common.output()
                o.write("a\n" as [byte])
                o.write("b" as [byte])
                t.common.fail()
            })
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "output with chatty",
        ok: true,
        chatty: true,
        output: "\n=== RUN   output with chatty\n=== RUN   output with chatty/#00\n    a\n    b\n--- PASS: output with chatty (N.NNs)\n    --- PASS: output with chatty/#00 (N.NNs)",
        f: function(mutable t: &T) {
            t.run("", function(mutable t: &T) {
                let o = t.common.output()
                o.write("a\n" as [byte])
                o.write("b" as [byte])
            })
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "output with chatty and json",
        ok: true,
        chatty: true,
        json: true,
        output: "\n^V=== RUN   output with chatty and json\n^V=== RUN   output with chatty and json/#00\n    a\n    b\n^V--- PASS: output with chatty and json/#00 (N.NNs)\n^V=== NAME  output with chatty and json\n^V--- PASS: output with chatty and json (N.NNs)\n^V=== NAME\n",
        f: function(mutable t: &T) {
            t.run("", function(mutable t: &T) {
                let o = t.common.output()
                o.write("a\n" as [byte])
                o.write("b" as [byte])
            })
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "output in finished sub test outputs to parent",
        ok: false,
        output: "\n\t\t--- FAIL: output in finished sub test outputs to parent (N.NNs)\n    message2\n    message1\n    sub_test.x:NNN: error",
        f: function(mutable t: &T) {
            let ch = Channel<boolean>::new()
            t.run("sub", function(mutable t2: &T) {
                concurrently { function() {
                    ch.receive()
                    t2.common.output().write("message1\n" as [byte])
                    ch.send(true)
                }() }
            })
            t.common.output().write("message2\n" as [byte])
            ch.send(true)
            ch.receive()
            t.common.errorf("error")
        },
    }, struct { desc: string, ok: boolean, max_par: integer, chatty: boolean, json: boolean, output: string, f: (&T) -> unit } {
        desc: "newline between buffered log and log",
        ok: false,
        output: "\n--- FAIL: newline between buffered log and log (N.NNs)\n    --- FAIL: newline between buffered log and log/#00 (N.NNs)\n        buffered message\n        sub_test.x:NNN: log",
        f: function(mutable t: &T) {
            t.run("", function(mutable t: &T) {
                let o = t.common.output()
                o.write("buffered message" as [byte])
                t.common.log("log")
                t.common.fail()
            })
        },
    }]
    for tc in test_cases {
        t.run(tc.desc, function(mutable t: &T) {
            let mutable tstate = new_test_state(tc.max_par, all_matcher())
            let mutable buf = &strings::Builder {}
            let mutable root = &T { common: Common { signal: Channel<boolean>::new(), barrier: Channel<boolean>::new(), name_field: "", w: buf }, tstate: tstate }
            if tc.chatty {
                root.common.chatty = new_chatty_printer(root.common.w)
                root.common.chatty.json = tc.json
            }
            let ok = root.run(tc.desc, tc.f)
            tstate.release()
            if ok != tc.ok {
                t.common.errorf("%s:ok: got %v; want %v", tc.desc, ok, tc.ok)
            }
            if ok != not root.common.failed() {
                t.common.errorf("%s:root failed: got %v; want %v", tc.desc, not ok, root.common.failed())
            }
            if tstate.running != 0 or tstate.num_waiting != 0 {
                t.common.errorf("%s:running and waiting non-zero: got %d and %d", tc.desc, tstate.running, tstate.num_waiting)
            }
            let got = strings::trim_space(buf.string())
            let want = strings::trim_space(tc.output)
            let re = make_regexp(want)
            {
                let (ok, err) = regexp::match_string(re, got)
                if not ok or err != nil {
                    t.common.errorf("%s:output:\ngot:\n%s\nwant:\n%s", tc.desc, notate_output(got), want)
                }
            }
        })
    }
}

export function test_b_run(mutable t: &T) {
    let work = function(b: &B) {
        {
            let mutable i = 0
            while i < b.n {
                time::sleep(time::NANOSECOND)
                i += 1
            }
        }
    }
    let test_cases: [struct { desc: string, failed: boolean, chatty: boolean, output: string, f: (&B) -> unit }] = [struct { desc: string, failed: boolean, chatty: boolean, output: string, f: (&B) -> unit } { desc: "simulate sequential run of subbenchmarks.", f: function(mutable b: &B) {
        b.run("", function(b: &B) {
            work(b)
        })
        let time1 = b.result.ns_per_op()
        b.run("", function(b: &B) {
            work(b)
        })
        let time2 = b.result.ns_per_op()
        if time1 >= time2 {
            t.common.errorf("no time spent in benchmark t1 >= t2 (%d >= %d)", time1, time2)
        }
    } }, struct { desc: string, failed: boolean, chatty: boolean, output: string, f: (&B) -> unit } { desc: "bytes set by all benchmarks", f: function(mutable b: &B) {
        b.run("", function(mutable b: &B) {
            b.set_bytes(10)
            work(b)
        })
        b.run("", function(mutable b: &B) {
            b.set_bytes(10)
            work(b)
        })
        if b.result.bytes != 20 {
            t.common.errorf("bytes: got: %d; want 20", b.result.bytes)
        }
    } }, struct { desc: string, failed: boolean, chatty: boolean, output: string, f: (&B) -> unit } { desc: "bytes set by some benchmarks", f: function(mutable b: &B) {
        b.run("", function(mutable b: &B) {
            b.set_bytes(10)
            work(b)
        })
        b.run("", function(b: &B) {
            work(b)
        })
        b.run("", function(mutable b: &B) {
            b.set_bytes(10)
            work(b)
        })
        if b.result.bytes != 0 {
            t.common.errorf("bytes: got: %d; want 0", b.result.bytes)
        }
    } }, struct { desc: string, failed: boolean, chatty: boolean, output: string, f: (&B) -> unit } {
        desc: "failure carried over to root",
        failed: true,
        output: "--- FAIL: root",
        f: function(mutable b: &B) {
            b.common.fail()
        },
    }, struct { desc: string, failed: boolean, chatty: boolean, output: string, f: (&B) -> unit } {
        desc: "skipping without message, chatty",
        chatty: true,
        output: "--- SKIP: root",
        f: function(mutable b: &B) {
            b.common.skip_now()
        },
    }, struct { desc: string, failed: boolean, chatty: boolean, output: string, f: (&B) -> unit } { desc: "chatty with recursion", chatty: true, f: function(mutable b: &B) {
        b.run("", function(mutable b: &B) {
            b.run("", function(b: &B) {
            })
        })
    } }, struct { desc: string, failed: boolean, chatty: boolean, output: string, f: (&B) -> unit } { desc: "skipping without message, not chatty", f: function(mutable b: &B) {
        b.common.skip_now()
    } }, struct { desc: string, failed: boolean, chatty: boolean, output: string, f: (&B) -> unit } {
        desc: "skipping after error",
        failed: true,
        output: "\n--- FAIL: root\n    sub_test.x:NNN: an error\n    sub_test.x:NNN: skipped",
        f: function(mutable b: &B) {
            b.common.error("an error")
            b.common.skip("skipped")
        },
    }, struct { desc: string, failed: boolean, chatty: boolean, output: string, f: (&B) -> unit } { desc: "memory allocation", f: function(mutable b: &B) {
        const BUF_SIZE = 256
        let alloc = function(b: &B) {
            let buf: [byte; BUF_SIZE] = ([byte; 256])::zero()
            {
                let mutable i = 0
                while i < b.n {
                    _ = (nil as [byte]).extend(buf[..])
                    i += 1
                }
            }
        }
        b.run("", function(mutable b: &B) {
            alloc(b)
            b.report_allocs()
        })
        b.run("", function(mutable b: &B) {
            alloc(b)
            b.report_allocs()
        })
        {
            let got = b.result.mem_allocs
            if got < 2 {
                t.common.errorf("MemAllocs was %v; want 2", got)
            }
        }
        {
            let got = b.result.mem_bytes
            if got < 2 * BUF_SIZE {
                t.common.errorf("MemBytes was %v; want %v", got, 2 * BUF_SIZE)
            }
        }
    } }, struct { desc: string, failed: boolean, chatty: boolean, output: string, f: (&B) -> unit } { desc: "cleanup is called", f: function(mutable b: &B) {
        let mutable calls: integer = 0
        let mutable cleanups: integer = 0
        let mutable inner_calls: integer = 0
        let mutable inner_cleanups: integer = 0
        b.run("", function(mutable b: &B) {
            calls += 1
            b.common.cleanup(function() {
                cleanups += 1
            })
            b.run("", function(mutable b: &B) {
                b.common.cleanup(function() {
                    inner_cleanups += 1
                })
                inner_calls += 1
            })
            work(b)
        })
        if calls == 0 or calls != cleanups {
            t.common.errorf("mismatched cleanups; got %d want %d", cleanups, calls)
        }
        if inner_calls == 0 or inner_calls != inner_cleanups {
            t.common.errorf("mismatched cleanups; got %d want %d", cleanups, calls)
        }
    } }, struct { desc: string, failed: boolean, chatty: boolean, output: string, f: (&B) -> unit } { desc: "cleanup is called on failure", failed: true, f: function(mutable b: &B) {
        let mutable calls: integer = 0
        let mutable cleanups: integer = 0
        b.run("", function(mutable b: &B) {
            calls += 1
            b.common.cleanup(function() {
                cleanups += 1
            })
            b.common.fatalf("failure")
        })
        if calls == 0 or calls != cleanups {
            t.common.errorf("mismatched cleanups; got %d want %d", cleanups, calls)
        }
    } }]
    hide_stdout_for_testing = true
    defer function() {
        hide_stdout_for_testing = false
    }()
    for tc in test_cases {
        t.run(tc.desc, function(mutable t: &T) {
            let mutable ok: boolean = false
            let mutable buf = &strings::Builder {}
            let mutable root = &B { common: Common { signal: Channel<boolean>::new(), name_field: "root", w: buf }, bench_func: function(mutable b: &B) {
                ok = b.run("test", tc.f)
            }, bench_time: DurationOrCountFlag { d: 1 * time::MICROSECOND } }
            if tc.chatty {
                root.common.chatty = new_chatty_printer(root.common.w)
            }
            root.run_n(1)
            if ok != not tc.failed {
                t.common.errorf("%s:ok: got %v; want %v", tc.desc, ok, not tc.failed)
            }
            if not ok != root.common.failed() {
                t.common.errorf("%s:root failed: got %v; want %v", tc.desc, not ok, root.common.failed())
            }
            if root.result.n != 1 {
                t.common.errorf("%s: N for parent benchmark was %d; want 1", tc.desc, root.result.n)
            }
            let got = strings::trim_space(buf.string())
            let want = strings::trim_space(tc.output)
            let re = make_regexp(want)
            {
                let (ok, err) = regexp::match_string(re, got)
                if not ok or err != nil {
                    t.common.errorf("%s:output:\ngot:\n%s\nwant:\n%s", tc.desc, got, want)
                }
            }
        })
    }
}

// make_regexp transforms a line in the text notation to a pattern.
function make_regexp(mutable s: string) -> string {
    s = regexp::quote_meta(s)
    s = strings::replace_all(s, "^V", MARK_FRAMING as string)
    s = strings::replace_all(s, "^O", MARK_ERR_BEGIN as string)
    s = strings::replace_all(s, "^N", MARK_ERR_END as string)
    s = strings::replace_all(s, "^\\[", MARK_ESCAPE as string)
    s = strings::replace_all(s, ":NNN:", ":\\d\\d\\d\\d?:")
    s = strings::replace_all(s, "N\\.NNs", "\\d*\\.\\d*s")
    return s
}

// notate_output transforms an output line into something more easily comparable
// to text notation.
function notate_output(mutable s: string) -> string {
    s = strings::replace_all(s, MARK_FRAMING as string, "^V")
    s = strings::replace_all(s, MARK_ERR_BEGIN as string, "^O")
    s = strings::replace_all(s, MARK_ERR_END as string, "^N")
    s = strings::replace_all(s, MARK_ESCAPE as string, "^[")
    return s
}

export function test_benchmark_output(t: &T) {
    benchmark(function(mutable b: &B) {
        b.common.error("do not print this output")
    })
    benchmark(function(b: &B) {
    })
}

export function test_benchmark_starts_from1(t: &T) {
    let mutable first = true
    benchmark(function(b: &B) {
        if first and b.n != 1 {
            panic(fmt::sprintf("Benchmark() first N=%v; want 1", b.n))
        }
        first = false
    })
}

export function test_benchmark_read_mem_stats_before_first_run(t: &T) {
    let mutable first = true
    benchmark(function(b: &B) {
        if first and (b.start_allocs == 0 or b.start_bytes == 0) {
            panic("ReadMemStats not called before first run")
        }
        first = false
    })
}

struct FuncWriter {
    write_field: ([byte]) -> (integer, Error),
}

export function (fw: &FuncWriter).write(b: [byte]) -> (integer, Error) {
    return fw.write_field(b)
}

export function test_racy_output(mutable t: &T) {
    let mutable runs: int32 = 0
    let mutable races: int32 = 0
    let race_detector = function(b: [byte]) -> (integer, Error) {
        if atomic::load_int32(&runs) > 0 {
            atomic::add_int32(&races, 1)
        }
        atomic::add_int32(&runs, 1)
        defer atomic::add_int32(&runs, -1)
        runtime::gosched()
        return (b.length(), nil)
    }
    let mutable root = &T { common: Common { w: &FuncWriter { write_field: race_detector } }, tstate: new_test_state(1, all_matcher()) }
    root.common.chatty = new_chatty_printer(root.common.w)
    root.run("", function(mutable t: &T) {
        let mutable wg = sync::WaitGroup {}
        {
            let mutable i = 0
            while i < 100 {
                wg.add(1)
                concurrently { function(i: integer) {
                    defer wg.done()
                    t.run(fmt::sprint(i), function(mutable t: &T) {
                        t.common.logf("testing run %d", i)
                    })
                }(i) }
                i += 1
            }
        }
        wg.wait()
    })
    if races > 0 {
        t.common.errorf("detected %d racy Writes", races)
    }
}

// The late log message did not include the test name.  Issue 29388.
export function test_log_after_complete(mutable t: &T) {
    let tstate = new_test_state(1, all_matcher())
    let mutable buf = bytes::Buffer {}
    let t1 = &T { common: Common { signal: Channel<boolean>::new(1), w: &buf }, tstate: tstate }
    let c1 = Channel<boolean>::new()
    let c2 = Channel<string>::new()
    t_runner(t1, function(mutable t: &T) {
        t.run("TestLateLog", function(mutable t: &T) {
            concurrently { function() {
                defer c2.close()
                defer function() {
                    let p = recover()
                    if p == nil {
                        c2.send("subtest did not panic")
                        return
                    }
                    let (s, ok) = try_as<string>(p)
                    if not ok {
                        c2.send(fmt::sprintf("subtest panic with unexpected value %v of type %T", p, p))
                        return
                    }
                    const WANT = "Log in goroutine after TestLateLog has completed: log after test"
                    if not strings::contains(s, WANT) {
                        c2.send(fmt::sprintf("subtest panic %q does not contain %q", s, WANT))
                    }
                }()
                c1.receive()
                t.common.log("log after test")
            }() }
        })
    })
    c1.close()
    {
        let s = c2.receive()
        if s != "" {
            t.common.error(s)
        }
    }
}

export function test_benchmark(mutable t: &T) {
    if short() {
        t.common.skip("skipping in short mode")
    }
    let res = benchmark(function(mutable b: &B) {
        {
            let mutable i = 0
            while i < 5 {
                b.run("", function(b: &B) {
                    {
                        let mutable i = 0
                        while i < b.n {
                            time::sleep(time::MILLISECOND)
                            i += 1
                        }
                    }
                })
                i += 1
            }
        }
    })
    if res.ns_per_op() < 4000000 {
        t.common.errorf("want >5ms; got %v", res.ns_per_op() as time::Duration)
    }
}

export function test_cleanup(mutable t: &T) {
    let mutable cleanups: [integer] = nil
    t.run("test", function(mutable t: &T) {
        t.common.cleanup(function() {
            cleanups = cleanups.appending(1)
        })
        t.common.cleanup(function() {
            cleanups = cleanups.appending(2)
        })
    })
    {
        let got = cleanups
        let want = [2, 1]
        if not slices::equal(got, want) {
            t.common.errorf("unexpected cleanup record; got %v want %v", got, want)
        }
    }
}

export function test_concurrent_cleanup(mutable t: &T) {
    let mutable cleanups = 0
    t.run("test", function(mutable t: &T) {
        let mutable wg = sync::WaitGroup {}
        wg.add(2)
        {
            let mutable i_iter_0 = 0
            while i_iter_0 < 2 {
                let mutable i = i_iter_0
                concurrently { function() {
                    t.common.cleanup(function() {
                        cleanups |= 1 << i
                    })
                    wg.done()
                }() }
                i_iter_0 += 1
            }
        }
        wg.wait()
    })
    if cleanups != 1 | 2 {
        t.common.errorf("unexpected cleanup; got %d want 3", cleanups)
    }
}

export function test_cleanup_called_even_after_goexit(mutable t: &T) {
    let mutable cleanups = 0
    t.run("test", function(mutable t: &T) {
        t.common.cleanup(function() {
            cleanups += 1
        })
        t.common.cleanup(function() {
            runtime::goexit()
        })
    })
    if cleanups != 1 {
        t.common.errorf("unexpected cleanup count; got %d want 1", cleanups)
    }
}

export function test_run_cleanup(mutable t: &T) {
    let mutable outer_cleanup = 0
    let mutable inner_cleanup = 0
    t.run("test", function(mutable t: &T) {
        t.common.cleanup(function() {
            outer_cleanup += 1
        })
        t.run("x", function(mutable t: &T) {
            t.common.cleanup(function() {
                inner_cleanup += 1
            })
        })
    })
    if inner_cleanup != 1 {
        t.common.errorf("unexpected inner cleanup count; got %d want 1", inner_cleanup)
    }
    if outer_cleanup != 1 {
        t.common.errorf("unexpected outer cleanup count; got %d want 0", outer_cleanup)
    }
}

export function test_cleanup_parallel_subtests(mutable t: &T) {
    let mutable ran_cleanup = 0
    t.run("test", function(mutable t: &T) {
        t.common.cleanup(function() {
            ran_cleanup += 1
        })
        t.run("x", function(mutable t: &T) {
            t.parallel()
            if ran_cleanup > 0 {
                t.common.error("outer cleanup ran before parallel subtest")
            }
        })
    })
    if ran_cleanup != 1 {
        t.common.errorf("unexpected cleanup count; got %d want 1", ran_cleanup)
    }
}

export function test_nested_cleanup(mutable t: &T) {
    let mutable ran_cleanup = 0
    t.run("test", function(mutable t: &T) {
        t.common.cleanup(function() {
            if ran_cleanup != 2 {
                t.common.errorf("unexpected cleanup count in first cleanup: got %d want 2", ran_cleanup)
            }
            ran_cleanup += 1
        })
        t.common.cleanup(function() {
            if ran_cleanup != 0 {
                t.common.errorf("unexpected cleanup count in second cleanup: got %d want 0", ran_cleanup)
            }
            ran_cleanup += 1
            t.common.cleanup(function() {
                if ran_cleanup != 1 {
                    t.common.errorf("unexpected cleanup count in nested cleanup: got %d want 1", ran_cleanup)
                }
                ran_cleanup += 1
            })
        })
    })
    if ran_cleanup != 3 {
        t.common.errorf("unexpected cleanup count: got %d want 3", ran_cleanup)
    }
}

// test_output checks that log messages are written,
// formatted and buffered as expected by Output. It
// checks both the chatty and non-chatty cases.
export function test_output(mutable t: &T) {
    let tstate = new_test_state(1, all_matcher())
    let mutable root = &T { tstate: tstate }
    root.common.set_output_writer()
    let o = root.common.output()
    let tstate_chatty = new_test_state(1, all_matcher())
    let mutable buf_chatty = &strings::Builder {}
    let mutable root_chatty = &T { common: Common { w: buf_chatty }, tstate: tstate_chatty }
    root_chatty.common.set_output_writer()
    root_chatty.common.chatty = new_chatty_printer(root_chatty.common.w)
    let o_chatty = root_chatty.common.output()
    let test_cases: [struct { in: string, out: string, buf: string }] = [
        struct { in: string, out: string, buf: string } { in: "a", out: "", buf: "a" },
        struct { in: string, out: string, buf: string } { in: "b", out: "", buf: "ab" },
        struct { in: string, out: string, buf: string } { in: "\n", out: "    ab\n", buf: "" },
        struct { in: string, out: string, buf: string } { in: "\nc", out: "    ab\n    \n", buf: "c" },
        struct { in: string, out: string, buf: string } { in: "d", out: "    ab\n    \n", buf: "cd" }
    ]
    for tc in test_cases {
        o.write(tc.in as [byte])
        if root.common.output_field as string != tc.out {
            t.common.errorf("output:\ngot:\n%s\nwant:\n%s", root.common.output_field, tc.out)
        }
        if root.common.o.partial as string != tc.buf {
            t.common.errorf("buffer:\ngot:\n%s\nwant:\n%s", root.common.o.partial, tc.buf)
        }
        o_chatty.write(tc.in as [byte])
        {
            let got = buf_chatty.string()
            if got != tc.out {
                t.common.errorf("output:\ngot:\n%s\nwant:\n%s", got, tc.out)
            }
        }
    }
}

// test_output_after_complete ensures that Output panics
// if called after a test function returns.
export function test_output_after_complete(mutable t: &T) {
    let tstate = new_test_state(1, all_matcher())
    let mutable buf = bytes::Buffer {}
    let t1 = &T { common: Common { signal: Channel<boolean>::new(1), w: &buf }, tstate: tstate }
    let c1 = Channel<boolean>::new()
    let c2 = Channel<string>::new()
    t_runner(t1, function(mutable t: &T) {
        t.run("TestLateOutput", function(mutable t: &T) {
            concurrently { function() {
                defer c2.close()
                defer function() {
                    let p = recover()
                    if p == nil {
                        c2.send("subtest did not panic")
                        return
                    }
                    let (s, ok) = try_as<string>(p)
                    if not ok {
                        c2.send(fmt::sprintf("subtest panic with unexpected value %v of type %T", p, p))
                        return
                    }
                    const WANT = "Output called after TestLateOutput has completed"
                    if not strings::contains(s, WANT) {
                        c2.send(fmt::sprintf("subtest panic %q does not contain %q", s, WANT))
                    }
                }()
                c1.receive()
                t.common.output()
            }() }
        })
    })
    c1.close()
    {
        let s = c2.receive()
        if s != "" {
            t.common.error(s)
        }
    }
}

// test_output_write_after_complete ensures that Write panics
// if called on t.Output() of a finished test t.
export function test_output_write_after_complete(mutable t: &T) {
    let tstate = new_test_state(1, all_matcher())
    let mutable buf = bytes::Buffer {}
    let t1 = &T { common: Common { signal: Channel<boolean>::new(1), w: &buf }, tstate: tstate }
    let c1 = Channel<boolean>::new()
    let c2 = Channel<string>::new()
    t_runner(t1, function(mutable t: &T) {
        t.run("TestLateWrite", function(mutable t: &T) {
            let o = t.common.output()
            concurrently { function() {
                defer c2.close()
                defer function() {
                    let p = recover()
                    if p == nil {
                        c2.send("subtest did not panic")
                        return
                    }
                    let (s, ok) = try_as<string>(p)
                    if not ok {
                        c2.send(fmt::sprintf("subtest panic with unexpected value %v of type %T", p, p))
                        return
                    }
                    const WANT = "Write called after TestLateWrite has completed"
                    if not strings::contains(s, WANT) {
                        c2.send(fmt::sprintf("subtest panic %q does not contain %q", s, WANT))
                    }
                }()
                c1.receive()
                o.write("write after test" as [byte])
            }() }
        })
    })
    c1.close()
    {
        let s = c2.receive()
        if s != "" {
            t.common.error(s)
        }
    }
}

export function test_output_escape1(t: &T) {
    test_output_escape(t)
}

export function test_output_escape2(t: &T) {
    test_output_escape(t)
}

let mutable global: &T

function test_output_escape(t: &T) {
    if global == nil {
        global = t
    } else {
        global.common.log("hello")
    }
}
