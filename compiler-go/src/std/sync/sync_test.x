module std.sync_test

import std.sync
import testing

export function test_mutex_and_waitgroup(t: &testing::T) {
    let mutable mu = sync::Mutex {}
    let mutable wg = sync::WaitGroup {}
    let mutable sum = 0

    let mutable i = 0
    while i < 8 {
        wg.add(1)
        concurrently {
            defer wg.done()
            let mutable j = 0
            while j < 50 {
                mu.lock()
                sum += 1
                mu.unlock()
                j += 1
            }
        }
        i += 1
    }
    wg.wait()
    if sum != 400 {
        t.Errorf("sum = %d, want 400", sum)
    }
}

export function test_once_rwmutex_pool_cond(t: &testing::T) {
    let mutable once = sync::Once {}
    let mutable count = 0
    let mutable i = 0
    while i < 5 {
        once.do(function() {
            count += 1
        })
        i += 1
    }
    if count != 1 {
        t.Errorf("Once ran %d times, want 1", count)
    }

    let mutable rw = sync::RWMutex {}
    let rl = rw.r_locker()
    rl.lock()
    rl.unlock()

    let mutable p = sync::Pool {
        new: function() -> any {
            return 99
        },
    }
    let v0 = p.get()
    if assert_as<integer>(v0) != 99 {
        t.Errorf("Pool.get() = %v, want 99", v0)
    }
    p.put(123)
    let v1 = p.get()
    if assert_as<integer>(v1) != 123 {
        t.Errorf("Pool.get() after put = %v, want 123", v1)
    }

    let mutable mu = sync::Mutex {}
    let mutable cond = sync::new_cond(&mu)
    let mutable ready = false
    concurrently {
        mu.lock()
        ready = true
        cond.signal()
        mu.unlock()
    }
    mu.lock()
    while not ready {
        cond.wait()
    }
    mu.unlock()
    if not ready {
        t.Errorf("Cond wait failed")
    }
}
