import bytes
import compression
import errors
import goruntime
import testing

function goruntime_test_byte(data: Bytes, index: integer) -> integer {
    when bytes.get(data, index) is {
        Option.some(value: b) => { return b }
        Option.none => { return -1 }
    }
    return -1
}

function goruntime_test_try_caller(skip: integer) {
    let (pc, file, line, ok) = goruntime.caller(skip)
    testing.is_true(ok, "caller({skip}) ok")
    testing.is_true(pc > 0, "caller({skip}) pc > 0")
    testing.is_true(file.length() > 0, "caller({skip}) has source file")
    testing.is_true(line > 0, "caller({skip}) has source line")
}

function goruntime_test_walk_frames() {
    let captured = goruntime.callers(0, 16)
    when captured is {
        Result.ok(value: pcs) => {
            testing.is_true(pcs.length() >= 2, "callers captured stack")
            let mutable frames = goruntime.callers_frames(pcs)
            let mutable visited = 0
            let mutable saw_main = false
            let mutable saw_named = false
            let mutable saw_resolved_function = false
            let mutable done = false
            while not done {
                when frames.next() is {
                    Option.some(value: frame) => {
                        testing.is_true(frame.pc == pcs[visited], "frame pc matches caller pc")
                        testing.is_true(frame.pc > 0, "frame pc > 0")
                        if frame.function_name == "main" then {
                            saw_main = true
                        }
                        if frame.function_name.length() > 0 then {
                            saw_named = true
                        }
                        if frame.function_name.length() > 0 and frame.entry > 0 then {
                            testing.is_true(frame.entry <= frame.pc, "frame entry <= pc")
                        }
                        when frame.func is {
                            Option.some(value: raw_func) => {
                                let func: RuntimeFunc = raw_func
                                testing.equal(func.name(), frame.function_name, "Func.Name equals Frame.Function")
                                testing.equal(func.entry(), frame.entry, "Func.Entry equals Frame.Entry")
                                let (func_file, func_line) = func.file_line(frame.pc)
                                testing.equal(func_file, frame.file, "Func.FileLine file matches Frame.File")
                                testing.equal(func_line, frame.line, "Func.FileLine line matches Frame.Line")
                                if frame.function_name.length() > 0 and frame.file.length() > 0 and frame.line > 0 then {
                                    saw_resolved_function = true
                                }
                                let looked_up = goruntime.func_for_pc(frame.pc)
                                when looked_up is {
                                    Option.some(value: raw_lookup) => {
                                        let lookup: RuntimeFunc = raw_lookup
                                        testing.equal(lookup.name(), frame.function_name, "FuncForPC name")
                                        testing.equal(lookup.entry(), frame.entry, "FuncForPC entry")
                                    }
                                    Option.none => {
                                        testing.fail("FuncForPC returned none for symbolized frame")
                                    }
                                }
                            }
                            Option.none => {
                                testing.equal(frame.function_name, "", "nil Func only for unknown frame")
                            }
                        }
                        visited += 1
                    }
                    Option.none => {
                        done = true
                    }
                }
            }
            testing.equal(visited, pcs.length(), "Frames.Next visited every PC")
            testing.is_none(frames.next(), "Frames.Next exhausted")
            testing.is_true(saw_named, "CallersFrames resolved at least one symbol")
            testing.is_true(saw_main, "CallersFrames includes main")
            testing.is_true(saw_resolved_function, "Frames include a resolved function/file/line")
        }
        Result.error(problem: e) => {
            testing.fail("callers failed: " + e.message)
        }
    }
}

function goruntime_test_check_pprof(data: Bytes) -> Bytes {
    testing.is_true(bytes.length(data) > 30, "pprof bytes non-empty")
    testing.equal(goruntime_test_byte(data, 0), 31, "gzip magic first byte")
    testing.equal(goruntime_test_byte(data, 1), 139, "gzip magic second byte")
    let decompressed = compression.gzip_decompress(data)
    when decompressed is {
        Result.ok(value: plain) => {
            testing.is_true(bytes.length(plain) > 40, "pprof protobuf non-empty")
            // Minimal pprof Profile structure: field 1 sample_type (tag 0x0a),
            // string table containing "cpu"/"nanoseconds" and a sample_type name.
            testing.equal(goruntime_test_byte(plain, 0), 10, "Profile.sample_type field first")
            when bytes.find(plain, bytes.from_string("cpu")) is {
                Option.some(value: pos) => { testing.is_true(pos >= 0) }
                Option.none => { testing.fail("pprof missing cpu ValueType") }
            }
            when bytes.find(plain, bytes.from_string("nanoseconds")) is {
                Option.some(value: pos) => { testing.is_true(pos >= 0) }
                Option.none => { testing.fail("pprof missing nanoseconds ValueType") }
            }
            testing.is_true(bytes.length(plain) < 1000000, "pprof size bounded")
            return plain
        }
        Result.error(problem: e) => {
            testing.fail("gzip decompress failed: " + e.message)
            return bytes.new()
        }
    }
    return bytes.new()
}

function goruntime_test_cpu_profile() {
    // Standalone one-call profile: records the calling stack and returns a
    // gzip-compressed pprof protobuf.
    let one = goruntime.cpu_profile()
    when one is {
        Result.ok(value: data) => {
            let _ = goruntime_test_check_pprof(data)
        }
        Result.error(problem: e) => {
            testing.fail("cpu_profile standalone failed: " + e.message)
        }
    }
    // State reset after standalone snapshot.
    let after_one = goruntime.cpu_profile_record(0)
    testing.is_false(errors.is_ok(after_one), "record before start rejected")
    let stop_idle = goruntime.cpu_profile_stop()
    testing.is_false(errors.is_ok(stop_idle), "stop before start rejected")

    let started = goruntime.cpu_profile_start()
    testing.is_true(errors.is_ok(started), "cpu profile start")
    let second = goruntime.cpu_profile_start()
    testing.is_false(errors.is_ok(second), "double start rejected")

    let r1 = goruntime.cpu_profile_record(0)
    testing.is_true(errors.is_ok(r1), "record sample 1")
    testing.is_true(errors.is_ok(goruntime.cpu_profile_sample(0)), "sample alias")
    // Burn some deterministic work so sample timing intervals are positive.
    let mutable acc = 0
    let mutable i = 0
    while i < 50000 {
        acc = (acc + i * 13) & 0xffff
        i += 1
    }
    let r3 = goruntime.cpu_profile_record(0)
    testing.is_true(errors.is_ok(r3), "record sample 3")
    testing.is_true(acc >= 0)
    let stopped = goruntime.cpu_profile_stop()
    when stopped is {
        Result.ok(value: data) => {
            let plain = goruntime_test_check_pprof(data)
            when bytes.find(plain, bytes.from_string("main")) is {
                Option.some(value: pos) => { testing.is_true(pos >= 0) }
                Option.none => { testing.fail("pprof samples should include symbolized main frame") }
            }
        }
        Result.error(problem: e) => {
            testing.fail("cpu profile stop failed: " + e.message)
        }
    }
    let after_stop = goruntime.cpu_profile_record(0)
    testing.is_false(errors.is_ok(after_stop), "record after stop rejected")
    let stop_again = goruntime.cpu_profile_stop()
    testing.is_false(errors.is_ok(stop_again), "double stop rejected")
    let after_none = goruntime.cpu_profile_record(0)
    testing.is_false(errors.is_ok(after_none), "record after idle rejected")
}

function goruntime_test_helper() {
    goruntime_test_try_caller(0)
    goruntime_test_try_caller(1)
    goruntime_test_walk_frames()
}

function goruntime_test_outer() {
    goruntime_test_helper()
}

function main() {
    goruntime_test_outer()
    goruntime_test_cpu_profile()
    let invalid = goruntime.func_for_pc(0)
    testing.is_none(invalid, "FuncForPC(0) is none")
    let bad_skip = goruntime.callers(-5, 4)
    testing.is_true(errors.is_ok(bad_skip), "negative skip clamped")
    print("goruntime ok\n")
}
