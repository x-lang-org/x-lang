// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !plan9 && !windows && !js && !wasip1

// Translated from go1.27.5 src/runtime/semasleep_test.go
module runtime_test

import io
import os.exec
import syscall
import testing
import time
import unsafe as _

//go:linkname test_spurious_wakeups_never_hang_semasleep runtime.TestSpuriousWakeupsNeverHangSemasleep
// Issue #27250. Spurious wakeups to pthread_cond_timedwait_relative_np
// shouldn't cause semasleep to retry with the same timeout which would
// cause indefinite spinning.
export function test_spurious_wakeups_never_hang_semasleep(mutable t: &testing::T) {
    if *flag_quick {
        t.skip("-quick")
    }
    t.parallel()
    let (exe, mutable err) = build_test_prog(t, "testprog")
    if err != nil {
        t.fatal(err)
    }
    let mutable cmd = exec::command(exe, "After1")
    let mutable stdout: io::ReadCloser = nil
    (stdout, err) = cmd.stdout_pipe()
    if err != nil {
        t.fatalf("StdoutPipe: %v", err)
    }
    let before_start = time::now()
    {
        let err = cmd.start()
        if err != nil {
            t.fatalf("Failed to start command: %v", err)
        }
    }
    let mutable waiting = false
    let done_ch = Channel<Error>::new(1)
    t.cleanup(function() {
        cmd.process.kill()
        if waiting {
            done_ch.receive()
        } else {
            cmd.wait()
        }
    })
    let mutable b: [byte] = nil
    (b, err) = io::read_all(stdout)
    if b.length() > 0 {
        t.logf("read from testprog stdout: %s", b)
    }
    if err != nil {
        t.fatalf("error reading from testprog: %v", err)
    }
    waiting = true
    concurrently { function() {
        done_ch.send(cmd.wait())
        done_ch.close()
    }() }
    let ready = time::now()
    let mutable ticker = time::new_ticker(200 * time::MILLISECOND)
    defer ticker.stop()
    let check_done_err = function(err: Error) {
        if err != nil {
            t.fatalf("The program returned but unfortunately with an error: %v", err)
        }
        if time::since(before_start) < 1 * time::SECOND {
            t.fatalf("The program stopped too quickly.")
        }
    }
    let mutable signaled = 0
    loop {
        wait race {
            t.context().done().receive() => {
                wait race {
                    let err = done_ch.receive() => {
                        check_done_err(err)
                        return
                    }
                    _ => {
                    }
                }
                cmd.process.signal(syscall::SIGQUIT)
                // For failure, we require that we have waited at least 2 seconds. Otherwise
                // if another test just ran for a long time and we just happened to push the
                // overall binary to timeout, we will report a failure here that will just
                // muddy the waters for whoever is trying to investigate the timeout.
                const MIN_TIME = 2 * time::SECOND
                {
                    let dur = time::now().sub(ready)
                    if dur > MIN_TIME {
                        t.logf("signaled program %d times", signaled)
                        t.logf("time waited: %v", dur)
                        t.error("program failed to return on time and has to be killed, issue #27520 still exists")
                    } else {
                        t.skipf("test context deadline ended, but test ran for %s<%s, cutting it short", dur, MIN_TIME)
                    }
                }
                return
            }
            ticker.c.receive() => {
                cmd.process.signal(syscall::SIGIO)
                signaled += 1
            }
            let err = done_ch.receive() => {
                check_done_err(err)
                return
            }
        }
    }
}
