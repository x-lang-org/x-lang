import threadx
import sync
import time
import testing

function main() {
    let action = function() -> integer {
        let mutable sum = 0
        let mutable i = 0
        while i < 1000 {
            sum = sum + i
            i = i + 1
        }
        return sum
    }
    let spawned = threadx.spawn(action)
    when spawned is {
        Result.ok(value: handle) => {
            when threadx.join(handle) is {
                Result.ok(value: v) => { testing.equal(v, 499500) }
                Result.error(problem: _) => { testing.fail("join failed") }
            }
        }
        Result.error(problem: _) => { testing.fail("spawn failed") }
    }
    let builder = threadx.builder_new()
    let builder2 = threadx.builder_name(threadx.builder_stack_size(builder, 1048576), "worker")
    when threadx.builder_spawn(builder2, function() -> unit { }) is {
        Result.ok(value: h) => {
            when threadx.join_unit(h) is {
                Result.ok(value: _) => {}
                Result.error(problem: _) => { testing.fail("builder join failed") }
            }
        }
        Result.error(problem: _) => { testing.fail("builder spawn failed") }
    }
    let lazy = threadx.lazylock_new(function() -> integer { return 21 * 2 })
    testing.equal(threadx.lazylock_force(lazy), 42)
    testing.equal(threadx.lazylock_get(lazy), 42)
    let cell = threadx.oncelock_new()
    testing.is_false(threadx.oncelock_is_initialized(cell))
    testing.equal(threadx.oncelock_get_or_init(cell, function() -> integer { return 7 }), 7)
    testing.is_true(threadx.oncelock_is_initialized(cell))
    when threadx.oncelock_take(cell) is {
        Option.some(value: v) => { testing.equal(v, 7) }
        Option.none => { testing.fail("oncelock take failed") }
    }
    let cond = threadx.condvar_new()
    let mutex = sync.mutex()
    when sync.mutex_lock(mutex) is {
        Result.ok(value: _) => {}
        Result.error(problem: _) => { testing.fail("mutex lock failed") }
    }
    let timed = threadx.condvar_wait_timeout(cond, mutex, time.milliseconds(1))
    when timed is {
        Result.ok(value: woken) => { testing.is_false(woken) }
        Result.error(problem: _) => { testing.fail("condvar timeout failed") }
    }
    when sync.mutex_unlock(mutex) is {
        Result.ok(value: _) => {}
        Result.error(problem: _) => { testing.fail("mutex unlock failed") }
    }
    let barrier = threadx.barrier_new(1)
    let r1 = threadx.barrier_wait(barrier)
    testing.is_true(r1.leader)
    let r2 = threadx.barrier_wait(barrier)
    testing.is_true(r2.leader)
}
