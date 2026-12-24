import cthreads
import errors
import sync
import testing

function count_up(n: integer) -> integer {
    let mutable total = 0
    let mutable i = 0
    while i < n {
        total += i
        i += 1
    }
    return total
}

function main() {
    testing.equal(cthreads.SUCCESS, 0)
    let made = cthreads.thrd_create(function () -> integer { return 21 * 2 })
    when made is {
        Result.ok(value: thread) => {
            let mutable out: [integer] = []
            when cthreads.thrd_join(thread, out) is {
                Result.ok(value: _) => { testing.equal(out[0], 42) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let made2 = cthreads.thrd_create(function () -> integer { return count_up(5) })
    when made2 is {
        Result.ok(value: thread) => {
            let mutable detached_thread = thread
            when cthreads.thrd_detach(detached_thread) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // mutexes
    let plain = cthreads.mtx_init(cthreads.MTX_PLAIN)
    when plain is {
        Result.ok(value: m) => {
            when cthreads.mtx_lock(m) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when cthreads.mtx_unlock(m) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when cthreads.mtx_destroy(m) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let recursive = cthreads.mtx_init(cthreads.MTX_RECURSIVE)
    when recursive is {
        Result.ok(value: rm) => {
            when cthreads.mtx_lock(rm) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when cthreads.mtx_lock(rm) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when cthreads.mtx_unlock(rm) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when cthreads.mtx_unlock(rm) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when cthreads.mtx_destroy(rm) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // condition variable timeout (0 remaining -> false)
    let c = cthreads.cnd_init()
    let cond_mutex = cthreads.mtx_init(cthreads.MTX_PLAIN)
    when cond_mutex is {
        Result.ok(value: cm) => {
            let timed = cthreads.cnd_timedwait(c, cm, 1, 0)
            when timed is {
                Result.ok(value: got) => { testing.is_false(got) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            cthreads.cnd_signal(c)
            cthreads.cnd_broadcast(c)
            when cthreads.cnd_destroy(c) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when cthreads.mtx_destroy(cm) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // tss
    let key = cthreads.tss_create(function (value: integer) -> unit { })
    when key is {
        Result.ok(value: k) => {
            testing.is_none(cthreads.tss_get(k))
            when cthreads.tss_set(k, 17) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when cthreads.tss_get(k) is {
                Option.some(value: v) => { testing.equal(v, 17) }
                Option.none => { testing.fail("expected tss value") }
            }
            when cthreads.tss_delete(k) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            testing.is_none(cthreads.tss_get(k))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // call_once
    let once = sync.once()
    let mutable hits: [integer] = []
    let body = function () -> unit {
        hits.push(1)
    }
    when cthreads.call_once(once, body) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cthreads.call_once(once, body) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(hits.length(), 1)
    testing.equal(cthreads.thrd_sleep(0.0, 1000000), 0)
    cthreads.thrd_yield()
    print("cthreads ok")
}
