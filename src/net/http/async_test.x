// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/async_test.go
module http_test

import errors
import internal.synctest

let err_still_running = errors::new("async op still running")

struct AsyncResult<T> {
    donec: Channel<struct {}>,
    res: T,
    err: Error,
}

// run_async runs f in a new task.
// It returns an asyncResult which acts as a future.
// Must be called from within a synctest bubble.
function run_async<T>(f: () -> (T, Error)) -> &AsyncResult<T> {
    let mutable r = &AsyncResult<T> { donec: Channel<struct {}>::new() }
    concurrently { function() {
        defer r.donec.close()
        (r.res, r.err) = f()
    }() }
    synctest::wait()
    return r
}

// AsyncResult.done reports whether the function has returned.
function (mutable r: &AsyncResult<T>).done() -> boolean {
    let (_, err) = r.result()
    return err != err_still_running
}

// AsyncResult.result returns the result of the function.
// If the function hasn't completed yet, it returns errStillRunning.
function (r: &AsyncResult<T>).result() -> (T, Error) {
    wait race {
        r.donec.receive() => {
            return (r.res, r.err)
        }
        _ => {
            let zero: T = T::zero()
            return (zero, err_still_running)
        }
    }
}
