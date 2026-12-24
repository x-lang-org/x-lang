import channel
import errors
import signal
import sync
import testing
import thread
import time

function main() {
    // Thread scheduling and introspection primitives.
    testing.is_true(thread.current_id() != 0)
    testing.is_true(thread.available_parallelism() >= 1)
    thread.yield()
    let start = time.monotonic()
    thread.sleep(time.milliseconds(1))
    testing.is_true(time.since(start).nanoseconds >= 0)
    testing.equal(thread.current_id(), thread.current_id())

    // Mutex and condition-style primitives.
    let mutex = sync.mutex()
    when sync.mutex_lock(mutex) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.mutex_unlock(mutex) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.mutex_try_lock(mutex) is {
        Result.ok(value: locked) => { testing.equal(locked, true) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.mutex_unlock(mutex) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let rwlock = sync.rwlock()
    when sync.rwlock_read_lock(rwlock) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.rwlock_read_unlock(rwlock) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.rwlock_write_lock(rwlock) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.rwlock_write_unlock(rwlock) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.rwlock_try_read_lock(rwlock) is {
        Result.ok(value: locked) => { testing.equal(locked, true) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.rwlock_read_unlock(rwlock) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.rwlock_try_write_lock(rwlock) is {
        Result.ok(value: locked) => { testing.equal(locked, true) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.rwlock_write_unlock(rwlock) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Atomics.
    let integer_atom = sync.atomic_integer(5)
    when sync.atomic_integer_add(integer_atom, 7, MemoryOrder.acquire_release) is {
        Result.ok(value: v) => { testing.equal(v, 12) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_integer_load(integer_atom, MemoryOrder.acquire) is {
        Result.ok(value: v) => { testing.equal(v, 12) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_integer_compare_exchange(integer_atom, 12, 20) is {
        Result.ok(value: result) => {
            testing.equal(result.swapped, true)
            testing.equal(result.actual, 20)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_integer_compare_exchange(integer_atom, 12, 99) is {
        Result.ok(value: result) => {
            testing.equal(result.swapped, false)
            testing.equal(result.actual, 20)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_integer_swap(integer_atom, 30, MemoryOrder.sequential) is {
        Result.ok(value: previous) => { testing.equal(previous, 20) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_integer_store(integer_atom, 40, MemoryOrder.release) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_integer_load(integer_atom) is {
        Result.ok(value: v) => { testing.equal(v, 40) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let boolean_atom = sync.atomic_boolean(false)
    when sync.atomic_boolean_load(boolean_atom) is {
        Result.ok(value: v) => { testing.equal(v, false) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_boolean_compare_exchange(boolean_atom, false, true) is {
        Result.ok(value: result) => {
            testing.equal(result.swapped, true)
            testing.equal(result.actual, true)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_boolean_swap(boolean_atom, false, MemoryOrder.acquire_release) is {
        Result.ok(value: previous) => { testing.equal(previous, true) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_boolean_store(boolean_atom, true, MemoryOrder.release) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_boolean_compare_exchange(boolean_atom, false, false) is {
        Result.ok(value: result) => {
            testing.equal(result.swapped, false)
            testing.equal(result.actual, true)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // WaitGroup and Once.
    let group = sync.wait_group()
    when sync.wait_group_add(group, 2) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.wait_group_done(group) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.wait_group_done(group) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.wait_group_wait(group) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let extra_done = sync.wait_group_done(group)
    testing.is_true(errors.is_kind(extra_done, ErrorKind.invalid_state))
    let negative_add = sync.wait_group_add(group, -1)
    testing.is_true(errors.is_kind(negative_add, ErrorKind.invalid_input))
    let once = sync.once()
    when sync.once_begin(once) is {
        Result.ok(value: first) => { testing.equal(first, true) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.once_finish(once) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.once_begin(once) is {
        Result.ok(value: first) => { testing.equal(first, false) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.mutex_destroy(mutex) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let destroyed_again = sync.mutex_destroy(mutex)
    testing.is_true(errors.is_kind(destroyed_again, ErrorKind.invalid_state))
    when sync.rwlock_destroy(rwlock) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_integer_destroy(integer_atom) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.atomic_boolean_destroy(boolean_atom) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.wait_group_destroy(group) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sync.once_destroy(once) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Channels.
    let bad_capacity = channel.buffered(0)
    testing.is_true(errors.is_kind(bad_capacity, ErrorKind.invalid_input))
    let channel_result = channel.buffered(2)
    when channel_result is {
        Result.ok(value: ch) => {
            testing.equal(channel.capacity(ch), 2)
            testing.is_true(channel.is_empty(ch))
            testing.equal(channel.length(ch), 0)
            when channel.send(ch, 10) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when channel.send(ch, 20) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            testing.equal(channel.length(ch), 2)
            let full_send = channel.try_send(ch, 30)
            testing.is_true(errors.is_kind(full_send, ErrorKind.would_block))
            when channel.receive(ch) is {
                ChannelReceive.channel_message(value: v) => { testing.equal(v, 10) }
                ChannelReceive.channel_empty => { testing.fail("unexpected empty channel") }
                ChannelReceive.channel_closed => { testing.fail("unexpected closed channel") }
            }
            when channel.receive(ch) is {
                ChannelReceive.channel_message(value: v) => { testing.equal(v, 20) }
                ChannelReceive.channel_empty => { testing.fail("unexpected empty channel") }
                ChannelReceive.channel_closed => { testing.fail("unexpected closed channel") }
            }
            when channel.try_receive(ch) is {
                ChannelReceive.channel_empty => { }
                ChannelReceive.channel_message(value: ignored) => { testing.fail("unexpected message") }
                ChannelReceive.channel_closed => { testing.fail("closed early") }
            }
            channel.close(ch)
            testing.is_true(channel.is_closed(ch))
            when channel.try_receive(ch) is {
                ChannelReceive.channel_closed => { }
                ChannelReceive.channel_message(value: ignored) => { testing.fail("unexpected message") }
                ChannelReceive.channel_empty => { testing.fail("expected closed channel") }
            }
            let closed_send = channel.try_send(ch, 40)
            testing.is_true(errors.is_kind(closed_send, ErrorKind.invalid_state))
            when channel.send(ch, 40) is {
                Result.ok(value: _) => { testing.fail("send to closed channel succeeded") }
                Result.error(problem: e) => { testing.is_true(errors.is_kind(channel.send(ch, 40), ErrorKind.invalid_state)) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let string_channel_result = channel.buffered(1)
    when string_channel_result is {
        Result.ok(value: ch) => {
            when channel.try_send(ch, "hello") is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when channel.try_receive(ch) is {
                ChannelReceive.channel_message(value: text) => { testing.equal(text, "hello") }
                ChannelReceive.channel_empty => { testing.fail("expected string message") }
                ChannelReceive.channel_closed => { testing.fail("unexpected closed channel") }
            }
            channel.clear(ch)
            testing.is_true(channel.is_empty(ch))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Signal polling interface.
    when signal.watch(Signal.terminate) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when signal.raise(Signal.terminate) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when signal.pending(Signal.terminate) is {
        Result.ok(value: present) => {
            testing.equal(present, true)
            testing.equal(present, true)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when signal.take(Signal.terminate) is {
        Result.ok(value: taken) => { testing.equal(taken, true) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when signal.pending(Signal.terminate) is {
        Result.ok(value: present) => { testing.equal(present, false) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when signal.default(Signal.terminate) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("concurrency ok")
}
