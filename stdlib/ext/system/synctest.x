// X standard library: testing/synctest compatibility helpers (module synctest)
//
// X has no isolated goroutine bubbles or fake clock.  These helpers provide
// honest real-time equivalents: Sleep sleeps for the requested wall-clock
// duration, Wait yields so other runnable tasks can progress, and Test runs a
// body with a fresh testing.Ext TestState and executes its cleanups.

module synctest

import testing_ext
import thread
import time

function synctest_sleep(duration: Duration) {
    time.sleep(duration)
}

function synctest_wait() {
    thread.yield()
    time.sleep(time.nanoseconds(0))
}

function synctest_test(name: string, body: function(TestState) -> unit) -> boolean {
    let mutable state = testing_ext.new(name)
    body(state)
    testing_ext.run_cleanups(state)
    return not testing_ext.failed(state)
}
