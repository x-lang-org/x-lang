import errors
import sync
import sync_ext
import testing
import time

function main() {
    let mutable m = sync_ext.new_map()
    sync_ext.map_store(m, "a", 1)
    sync_ext.map_store(m, "b", 2)
    when sync_ext.map_load(m, "a") is {
        Option.some(value: value) => { testing.equal(value, 1) }
        Option.none => { testing.fail("missing key a") }
    }
    testing.is_true(sync_ext.map_compare_and_swap(m, "a", 1, 10))
    testing.is_false(sync_ext.map_compare_and_swap(m, "a", 1, 20))
    testing.equal(sync_ext.map_load_or_store(m, "a", 99), 10)
    testing.equal(sync_ext.map_load_or_store(m, "c", 3), 3)
    when sync_ext.map_swap(m, "b", 7) is {
        Option.some(value: previous) => { testing.equal(previous, 2) }
        Option.none => { testing.fail("swap missing previous") }
    }
    testing.is_true(sync_ext.map_compare_and_delete(m, "b", 7))
    testing.is_false(sync_ext.map_compare_and_delete(m, "b", 7))
    let mutable visited = 0
    sync_ext.map_range(m, function (key: string, value: integer) -> boolean {
        visited += 1
        return true
    })
    testing.equal(visited, 2)
    when sync_ext.map_load_and_delete(m, "c") is {
        Option.some(value: value) => { testing.equal(value, 3) }
        Option.none => { testing.fail("missing key c") }
    }
    sync_ext.map_clear(m)
    testing.is_true(errors.option_is_none(sync_ext.map_load(m, "a")))

    // Pool: pops items and falls back to the factory.
    let mutable created = 0
    let pool = sync_ext.new_pool(function () -> integer {
        created += 1
        return created
    })
    testing.equal(sync_ext.pool_get(pool), 1)
    sync_ext.pool_put(pool, 42)
    testing.equal(sync_ext.pool_get(pool), 42)
    testing.equal(sync_ext.pool_get(pool), 2)

    // Once helpers compute exactly once.
    let mutable calls = 0
    let once_fn = sync_ext.once_func(function () -> unit { calls += 1 })
    once_fn()
    once_fn()
    testing.equal(calls, 1)
    let mutable value_calls = 0
    let once_value = sync_ext.once_value(function () -> integer {
        value_calls += 1
        return 17
    })
    testing.equal(once_value(), 17)
    testing.equal(once_value(), 17)
    testing.equal(value_calls, 1)
    let once_values = sync_ext.once_values(function () -> (integer, string) {
        return (5, "five")
    })
    let (number, text) = once_values()
    testing.equal(number, 5)
    testing.equal(text, "five")

    // Cond wait/signal across a spawned thread.
    let join_lock = sync.mutex()
    let cond2 = sync_ext.new_cond(join_lock)
    let mutable ready = false
    let mutable observed = false
    sync.mutex_lock(join_lock)
    testing.is_false(sync_ext.cond_wait_timeout(cond2, time.milliseconds(1)))
    sync.mutex_unlock(join_lock)
    let waiter = function () -> unit {
        sync.mutex_lock(join_lock)
        while not ready {
            sync_ext.cond_wait(cond2)
        }
        observed = true
        sync.mutex_unlock(join_lock)
    }
    let handle = _runtime_thread_spawn(waiter)
    time.sleep(time.milliseconds(5))
    sync.mutex_lock(join_lock)
    ready = true
    sync_ext.cond_broadcast(cond2)
    sync.mutex_unlock(join_lock)
    let (join_status, join_payload) = _runtime_thread_join(handle)
    testing.equal(join_status, 0)
    testing.is_true(observed)

    // WaitGroup.Go with two workers.
    let group = sync.wait_group()
    let mutable total = 0
    let counter_lock = sync.mutex()
    sync_ext.wait_group_go(group, function () -> unit {
        sync.mutex_lock(counter_lock)
        total += 1
        sync.mutex_unlock(counter_lock)
    })
    sync_ext.wait_group_go(group, function () -> unit {
        sync.mutex_lock(counter_lock)
        total += 2
        sync.mutex_unlock(counter_lock)
    })
    when sync.wait_group_wait(group) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(total, 3)
    let lock = sync.rwlock()
    let locker = sync_ext.rlocker(lock)
    when sync_ext.rlocker_lock(locker) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync_ext.rlocker_unlock(locker) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("sync_ext ok")
}
