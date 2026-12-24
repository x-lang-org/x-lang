// Regression tests for the second implementation_audit stub-like cleanup:
// gocryptox RegisterHash registry dispatch, mem3x dynamic core-choice
// discriminants and forget delegation, zip reader closed-state semantics
// without changing ZipReader's public literal fields, sync3x gate-coordinated
// try-lock/public raw-gate accessors, and honest no-global-state Zig deinit.

import bytes
import crypto
import gocryptox
import mem3x
import os
import process
import strings
import sync
import sync3x
import testing
import zigzir
import zigzoir
import zip

function run_probe(case_name: string) {
    let seed_factory = function() -> GoCryptoHashState {
        return GoCryptoHashState(algo: 5, data: bytes.from_string("seed"))
    }
    if case_name == "register_zero" then {
        gocryptox.register_hash(0, seed_factory)
    } else if case_name == "register_negative" then {
        gocryptox.register_hash(-3, seed_factory)
    } else if case_name == "register_21" then {
        gocryptox.register_hash(21, seed_factory)
    } else if case_name == "register_mldsamu" then {
        gocryptox.register_hash(20, seed_factory)
    }
}

function expect_probe_failure(executable: string, probe: string, expected: string) {
    let result = process.run(executable, ["--stub-cleanup2-probe", probe])
    when result is {
        Result.ok(value: output) => {
            when process.exit_code(output) is {
                Option.some(value: code) => {
                    testing.is_true(code != 0, "probe " + probe + " should exit non-zero")
                }
                Option.none => { testing.fail("probe " + probe + " terminated by signal") }
            }
            when process.stderr_text(output) is {
                Result.ok(value: text) => {
                    testing.is_true(strings.contains(text, expected),
                        "probe " + probe + " stderr should contain " + expected + ", got " + text)
                }
                Result.error(problem: e) => {
                    testing.fail("probe " + probe + " stderr: " + e.message)
                }
            }
        }
        Result.error(problem: e) => {
            testing.fail("probe " + probe + " failed to start: " + e.message)
        }
    }
}

function test_gocryptox_registry(executable: string) {
    // Initially only the built-in implementations are available.
    testing.is_false(gocryptox.hash_available(1), "MD4 unavailable before registration")
    testing.is_false(gocryptox.hash_available(16), "BLAKE2s unavailable before registration")

    // Registering a factory for an otherwise unavailable Hash makes it
    // Available and dispatches Hash.New to the registered constructor.
    let seeded_sha256 = function() -> GoCryptoHashState {
        return GoCryptoHashState(algo: 5, data: bytes.from_string("seed:"))
    }
    gocryptox.register_hash(16, seeded_sha256)
    testing.is_true(gocryptox.hash_available(16), "registered hash becomes available")
    let state = gocryptox.hash_new(16)
    testing.equal(state.algo, 5, "hash_new dispatches to registered factory")
    testing.equal(bytes.length(state.data), 5, "factory seed retained")
    when gocryptox.hash_state_write(state, bytes.from_string("abc")) is {
        Result.ok(value: count) => { testing.equal(count, 3) }
        Result.error(problem: e) => { testing.fail("registered hash write failed: " + e.message) }
    }
    testing.is_true(bytes.equal(gocryptox.hash_state_sum(state), crypto.sha256(bytes.from_string("seed:abc"))),
        "registered factory state delegates digest to its selected algorithm")
    gocryptox.hash_state_reset(state)
    testing.equal(bytes.length(state.data), 0, "hash_state_reset clears accumulated data")
    let second = gocryptox.hash_new(16)
    testing.equal(bytes.length(second.data), 5, "hash_new invokes factory each time")

    // Re-registering replaces the previous constructor.
    let seeded_md5 = function() -> GoCryptoHashState {
        return GoCryptoHashState(algo: 2, data: bytes.from_string("md5:"))
    }
    gocryptox.register_hash(16, seeded_md5)
    let replaced = gocryptox.hash_new(16)
    testing.equal(replaced.algo, 2, "re-registration replaces factory")
    when gocryptox.hash_state_write(replaced, bytes.from_string("abc")) is {
        Result.ok(value: count) => { testing.equal(count, 3) }
        Result.error(problem: e) => { testing.fail("replaced hash write failed: " + e.message) }
    }
    testing.is_true(bytes.equal(gocryptox.hash_state_sum(replaced), crypto.md5(bytes.from_string("md5:abc"))),
        "replaced factory digest uses MD5 state")

    // Built-ins remain available and ML-DSAMu stays unregisterable.
    testing.is_true(gocryptox.hash_available(5), "built-in SHA-256 remains available")
    testing.is_false(gocryptox.hash_available(20), "ML-DSAMu remains unavailable")
    expect_probe_failure(executable, "register_zero", "crypto: RegisterHash of unknown hash function")
    expect_probe_failure(executable, "register_negative", "crypto: RegisterHash of unknown hash function")
    expect_probe_failure(executable, "register_21", "crypto: RegisterHash of unknown hash function")
    expect_probe_failure(executable, "register_mldsamu", "crypto: cannot RegisterHash for MLDSAMu")
}

function test_mem3x_reflection() {
    // Core Option/Result choices expose their X declaration-order variant via
    // dynamic `is`/`when` matching; unknown values keep the 0 fallback.
    testing.equal(mem3x.discriminant_value(Option.some(value: 7)).value, 0, "Option.some discriminant")
    testing.equal(mem3x.discriminant_value(Option.none).value, 1, "Option.none discriminant")
    testing.equal(mem3x.discriminant_value(Result.ok(value: 7)).value, 0, "Result.ok discriminant")
    testing.equal(mem3x.discriminant_value(Result.error(problem: "boom")).value, 1, "Result.error discriminant")
    testing.equal(mem3x.discriminant_value(42).value, 0, "non-choice discriminant fallback")
    testing.equal(mem3x.variant_count(), 0, "generic variant_count remains explicit zero")
    mem3x.forget_unsized("value")
    testing.equal(mem3x.size_of_val("value"), 8, "uniform X value slot size")
    testing.equal(mem3x.align_of_val("value"), 8, "uniform X value alignment")
}

function expect_ok_bytes(result: Result<Bytes, Error>, label: string) -> Bytes {
    when result is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return bytes.new()
}

function expect_ok_zip_reader(result: Result<ZipReader, Error>, label: string) -> ZipReader {
    when result is {
        Result.ok(value: reader) => { return reader }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return ZipReader(files: [], comment: "", archive: bytes.new())
}

function test_zip_reader_closed_state() {
    let payload = bytes.from_string("zip close payload")
    let mutable writer = zip.new_writer()
    zip.writer_create(writer, "file.txt", payload, 0)
    let archive = expect_ok_bytes(zip.writer_close(writer), "zip build")
    let reader = expect_ok_zip_reader(zip.new_reader(archive), "zip parse")

    testing.is_false(zip.reader_is_closed(reader), "fresh reader is open")
    testing.equal(bytes.length(zip.reader_reader(reader)), bytes.length(archive), "open reader exposes archive bytes")
    // Literal records keep their public shape; an empty archive literal is not
    // confused with the closed marker used by the close operation.
    let literal_dummy = ZipReader(files: [], comment: "", archive: bytes.new())
    testing.is_false(zip.reader_is_closed(literal_dummy), "empty literal is not a closed marker")

    zip.reader_close(reader)
    testing.is_true(zip.reader_is_closed(reader), "reader closed")
    zip.reader_close(reader)
    testing.is_true(zip.reader_is_closed(reader), "close is idempotent")
    testing.equal(bytes.length(zip.reader_reader(reader)), 0, "closed reader has no raw archive")
    testing.equal(reader.files.length(), 1, "closed reader metadata remains inspectable")
    let opened = expect_ok_bytes(zip.file_open(reader.files[0]), "closed reader entry open")
    testing.is_true(bytes.equal(opened, payload), "entry data remains decodable after close")

    // Closing one reader does not mutate the caller's archive bytes or another
    // reader parsed from the same archive.
    let other = expect_ok_zip_reader(zip.new_reader(archive), "second zip parse")
    testing.is_false(zip.reader_is_closed(other), "independent reader unaffected")
    testing.equal(bytes.length(zip.reader_reader(other)), bytes.length(archive), "caller archive unchanged")
}

function test_sync3x_gate_apis() {
    let rw = sync3x.rwlock_new(11)
    testing.equal(sync3x.rwlock_gate(rw).handle, rw.gate.handle, "rwlock_gate exposes gate mutex")
    testing.equal(sync3x.rwlock_sync_handle(rw).handle, rw.lock.handle, "rwlock_sync_handle exposes raw rwlock")

    when sync3x.rwlock_try_read(rw) is {
        Result.ok(value: rg) => {
            testing.equal(sync3x.rwlock_readguard_get(rg), 11, "try_read guard value")
            testing.equal(sync3x.rwlock_readguard_gate(rg).handle, rw.gate.handle, "read guard gate")
            sync3x.rwlock_readguard_unlock(rg)
        }
        Result.error(problem: e) => { testing.fail("try_read failed: " + e.message) }
    }

    let wg = sync3x.rwlock_write(rw)
    testing.equal(sync3x.rwlock_writeguard_gate(wg).handle, rw.gate.handle, "write guard gate")
    when sync3x.rwlock_try_read(rw) is {
        Result.ok(value: _) => { testing.fail("try_read should report would block") }
        Result.error(problem: e) => { testing.equal(e.message, "would block", "try_read contention message") }
    }
    when sync3x.rwlock_try_write(rw) is {
        Result.ok(value: _) => { testing.fail("try_write should report would block") }
        Result.error(problem: e) => { testing.equal(e.message, "would block", "try_write contention message") }
    }
    sync3x.rwlock_writeguard_unlock(wg)

    when sync3x.rwlock_try_write(rw) is {
        Result.ok(value: wg2) => { sync3x.rwlock_writeguard_unlock(wg2) }
        Result.error(problem: e) => { testing.fail("try_write after unlock failed: " + e.message) }
    }

    // Raw sync.rwlock_* callers can bracket the raw handle with the public gate
    // accessors so they serialize with sync3x acquisitions.
    let gate = sync3x.rwlock_gate(rw)
    let handle = sync3x.rwlock_sync_handle(rw)
    sync3x.rwlock_gate_lock(gate)
    when sync.rwlock_try_write_lock(handle) is {
        Result.ok(value: got) => {
            testing.is_true(got, "raw write try-lock under public gate")
            when sync.rwlock_write_unlock(handle) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("raw write unlock failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("raw write try-lock failed: " + e.message) }
    }
    sync3x.rwlock_gate_unlock(gate)
}

function test_zig_deinit_no_global_state() {
    // zigzir/zigzoir own no module-level container or allocator state, so
    // deinit stays an idempotent no-op and pure helpers remain callable.
    zigzir.deinit()
    zigzir.deinit()
    testing.is_true(zigzir.inst_tag_is_always_void("store"), "zigzir helper after repeated deinit")
    zigzoir.deinit()
    zigzoir.deinit()
    testing.equal(zigzoir.null_terminated_string_get("still"), "still", "zigzoir helper after repeated deinit")
}

function main() {
    let args = os.arguments()
    if args.length() >= 2 and args[0] == "--stub-cleanup2-probe" then {
        run_probe(args[1])
        return
    }

    let mutable executable = ""
    when os.executable_path() is {
        Result.ok(value: exe_path) => { executable = exe_path }
        Result.error(problem: e) => { testing.fail("cannot locate test executable: " + e.message) }
    }

    test_gocryptox_registry(executable)
    test_mem3x_reflection()
    test_zip_reader_closed_state()
    test_sync3x_gate_apis()
    test_zig_deinit_no_global_state()
    print("stub_cleanup2_test ok")
}
