import archmisc
import errors
import testing
import thread
import threadx
import time

function main() {
    let mem = archmisc.memory_new(1)
    when mem is {
        Result.ok(value: memory) => {
            let mutable m = memory
            testing.equal(archmisc.memory_size(m), 1)
            testing.equal(m.data.length(), 65536)
            archmisc.memory_store32(m, 16, 123456789)
            testing.equal(archmisc.memory_load32(m, 16), 123456789)
            archmisc.memory_store64(m, 32, 1000000007)
            testing.equal(archmisc.memory_load64(m, 32), 1000000007)
            testing.equal(archmisc.memory_grow(m, 1), 1)
            testing.equal(archmisc.memory_size(m), 2)
            testing.equal(m.data.length(), 131072)
            testing.equal(archmisc.memory_grow(m, -1), -1)
            testing.equal(archmisc.memory_grow(m, 100, 3), -1)
            // wait32 not-equal path
            archmisc.memory_store32(m, 64, 7)
            testing.equal(archmisc.memory_atomic_wait32(m, 64, 8, 1000000), archmisc.WASM_WAIT_NOT_EQUAL)
            // wait32 timeout path (value equals expected, nobody notifies)
            testing.equal(archmisc.memory_atomic_wait32(m, 64, 7, 1000000), archmisc.WASM_WAIT_TIMED_OUT)
            testing.equal(archmisc.memory_atomic_notify(m, 64, 1), 0)
            testing.equal(archmisc.memory_atomic_notify(m, 256, 1), 0)
            archmisc.memory_store64(m, 128, 99)
            testing.equal(archmisc.memory_atomic_wait64(m, 128, 100, 1000000), archmisc.WASM_WAIT_NOT_EQUAL)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when archmisc.memory_new(-1) is {
        Result.ok(value: _) => { testing.fail("expected error") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    testing.is_true(archmisc.host_is_little_endian() or archmisc.host_is_big_endian())
    testing.is_true(archmisc.host_pointer_bits() == 32 or archmisc.host_pointer_bits() == 64)
    testing.is_true(archmisc.host_architecture().length() > 0)
    testing.is_true(archmisc.has_atomics())
    testing.is_true(archmisc.has_vector_128())
    testing.is_true(archmisc.target_is_wasi("wasm32"))
    testing.is_false(archmisc.target_is_wasi("x86_64"))
    testing.is_true(archmisc.target_is_gpu("nvptx"))
    testing.is_true(archmisc.target_is_gpu("amdgpu"))
    testing.equal(archmisc.target_lane_bits("s390x"), 128)
    let (name, bits, endian) = archmisc.host_summary()
    testing.is_true(name.length() > 0)
    testing.is_true(bits == 32 or bits == 64)
    testing.is_true(endian == "little" or endian == "big")
    // threaded wake: wait32 blocks until memory_atomic_notify wakes it
    let mem2 = archmisc.memory_new(1)
    when mem2 is {
        Result.ok(value: memory) => {
            archmisc.memory_store32(memory, 8, 42)
            let gate = Channel<integer>()
            let spawned = threadx.spawn(function () -> integer {
                gate.send(1)
                return archmisc.memory_atomic_wait32(memory, 8, 42, 5000000000)
            })
            let _ = gate.receive()
            thread.sleep(time.milliseconds(20))
            let woken = archmisc.memory_atomic_notify(memory, 8, 1)
            when spawned is {
                Result.ok(value: h) => {
                    when threadx.join(h) is {
                        Result.ok(value: r) => {
                            testing.equal(r, archmisc.WASM_WAIT_OK)
                            testing.equal(woken, 1)
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("archmisc ok")
}
