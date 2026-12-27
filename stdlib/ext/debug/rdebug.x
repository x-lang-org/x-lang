// X standard library compatibility layer: Go runtime/debug (module rdebug)
//
// Uses real runtime GC instrumentation primitives added to the X runtime:
//   _runtime_gc_stats() -> [num_gc, pause_total_ns, last_gc_unix_ns,
//                           live_bytes, total_alloc_bytes, threshold_bytes,
//                           live_objects]
//   _runtime_gc_pause_durations() / _runtime_gc_pause_ends() -> recent pauses
//   _runtime_gc_collect(), _runtime_gc_set_percent(p), _runtime_gc_set_memory_limit(n)
//
// Implemented capabilities:
//   * ReadGCStats fills LastGC/NumGC/PauseTotal/Pause/PauseEnd and computes
//     PauseQuantiles over the recorded pauses; FreeOSMemory triggers a full
//     collection; SetGCPercent and SetMemoryLimit adjust the collector's
//     growth target and return the previous setting.
//   * ParseBuildInfo parses the Go `go version -m` style text format (via the
//     buildinfo module); ReadBuildInfo inspects the running executable for an
//     embedded Go build-info blob and reports ok=false when absent (as with
//     any non-Go binary).
//   * Stack/PrintStack produce a runtime diagnostic snapshot (goroutine id,
//     executable path, GC and heap state); X has no symbolic call stacks, so
//     the snapshot is honest runtime state rather than fabricated frames.
//   * WriteHeapDump writes a real diagnostic heap snapshot (GC/heap counters)
//     to the given X io handle.
//   * SetCrashOutput records the output handle; crash delivery itself is not
//     hooked into the X runtime.
//   * SetMaxStack / SetMaxThreads / SetPanicOnFault / SetTraceback record the
//     requested setting and return the previous value; the X runtime does not
//     have Go's goroutine stack/thread panic knobs, so these settings are
//     retained configuration rather than enforced limits.

module rdebug

import buildinfo
import bytes
import errors
import filesystem
import io
import os
import time
import thread

record GoDebugBuildSetting {
    key: string,
    value: string,
}

record GoDebugModule {
    path: string,
    version: string,
    sum: string,
    replace_path: string,
    replace_version: string,
    replace_sum: string,
    has_replace: boolean,
}

record GoDebugBuildInfo {
    go_version: string,
    path: string,
    main: GoDebugModule,
    deps: [GoDebugModule],
    settings: [GoDebugBuildSetting],
}

record GoDebugCrashOptions {
    reserved: integer,
}

record GoDebugGCStats {
    last_gc: Instant,
    num_gc: integer,
    pause_total: Duration,
    pause: [Duration],
    pause_end: [Instant],
    pause_quantiles: [Duration],
}

record GoDebugConfig {
    max_stack: integer,
    max_threads: integer,
    panic_on_fault: boolean,
    traceback: string,
    crash_output: integer,
}

constant RDEBUG_CONFIG = GoDebugConfig(
    max_stack: 1000000000,
    max_threads: 10000,
    panic_on_fault: false,
    traceback: "single",
    crash_output: -1)

// ---- build info ----

function rdebug_empty_module() -> GoDebugModule {
    return GoDebugModule(
        path: "",
        version: "",
        sum: "",
        replace_path: "",
        replace_version: "",
        replace_sum: "",
        has_replace: false)
}

function rdebug_convert_module(m: BuildInfoModule) -> GoDebugModule {
    return GoDebugModule(
        path: m.path,
        version: m.version,
        sum: m.sum,
        replace_path: m.replace_path,
        replace_version: m.replace_version,
        replace_sum: m.replace_sum,
        has_replace: m.replace_path != "" or m.replace_version != "" or m.replace_sum != "")
}

function rdebug_convert_build_info(b: BuildInfo) -> GoDebugBuildInfo {
    let mutable deps: [GoDebugModule] = []
    let mutable i = 0
    while i < b.deps.length() {
        deps.push(rdebug_convert_module(b.deps[i]))
        i += 1
    }
    let mutable settings: [GoDebugBuildSetting] = []
    i = 0
    while i < b.settings.length() {
        settings.push(GoDebugBuildSetting(key: b.settings[i].key, value: b.settings[i].value))
        i += 1
    }
    return GoDebugBuildInfo(
        go_version: b.go_version,
        path: b.path,
        main: rdebug_convert_module(b.main),
        deps: deps,
        settings: settings)
}

function rdebug_parse_build_info(data: string) -> Result<GoDebugBuildInfo, Error> {
    let parsed = buildinfo.parse_modinfo(data)
    when parsed is {
        Result.ok(value: info) => {
            let mutable converted = rdebug_convert_build_info(info)
            if converted.go_version.length() == 0 then {
                let mutable line_end = 0
                while line_end < data.length() and data[line_end] != '\n' {
                    line_end += 1
                }
                let first_line = data[from 0 until line_end]
                if first_line.length() > 3 and first_line[from 0 until 3] == "go\t" then {
                    converted.go_version = first_line[from 3 until first_line.length()]
                }
            }
            return Result.ok(value: converted)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.invalid_data,
        message: "rdebug.parse_build_info: failed to parse build info"))
}

function rdebug_read_build_info() -> (Option<GoDebugBuildInfo>, boolean) {
    let exe = os.executable_path()
    when exe is {
        Result.ok(value: path) => {
            let loaded = buildinfo.read_file(path)
            when loaded is {
                Result.ok(value: info) => {
                    return (Option.some(value: rdebug_convert_build_info(info)), true)
                }
                Result.error(problem: e) => {}
            }
        }
        Result.error(problem: e) => {}
    }
    return (Option.none, false)
}

function rdebug_module_replace(m: GoDebugModule) -> Option<GoDebugModule> {
    if m.has_replace then {
        return Option.some(value: GoDebugModule(
            path: m.replace_path,
            version: m.replace_version,
            sum: m.replace_sum,
            replace_path: "",
            replace_version: "",
            replace_sum: "",
            has_replace: false))
    }
    return Option.none
}

function rdebug_build_info_string(info: GoDebugBuildInfo) -> string {
    let mutable out = new_string_builder()
    if info.go_version.length() > 0 then {
        out.append_string("go\t")
        out.append_string(info.go_version)
        out.append_string("\n")
    }
    if info.path.length() > 0 then {
        out.append_string("path\t")
        out.append_string(info.path)
        out.append_string("\n")
    }
    if info.main.path.length() > 0 or info.main.version.length() > 0 or info.main.sum.length() > 0 then {
        rdebug_append_module(out, "mod", info.main)
    }
    let mutable i = 0
    while i < info.deps.length() {
        rdebug_append_module(out, "dep", info.deps[i])
        i += 1
    }
    i = 0
    while i < info.settings.length() {
        out.append_string("build\t")
        out.append_string(info.settings[i].key)
        out.append_string("=")
        out.append_string(info.settings[i].value)
        out.append_string("\n")
        i += 1
    }
    return out.to_string()
}

function rdebug_append_module(mutable out: StringBuilder, word: string, m: GoDebugModule) {
    out.append_string(word)
    out.append_string("\t")
    out.append_string(m.path)
    out.append_string("\t")
    out.append_string(m.version)
    if m.has_replace then {
        out.append_string("\n")
        out.append_string("=>\t")
        out.append_string(m.replace_path)
        out.append_string("\t")
        out.append_string(m.replace_version)
        out.append_string("\t")
        out.append_string(m.replace_sum)
        out.append_string("\n")
    } else {
        out.append_string("\t")
        out.append_string(m.sum)
        out.append_string("\n")
    }
}

// ---- GC statistics ----

function rdebug_new_gc_stats() -> GoDebugGCStats {
    return GoDebugGCStats(
        last_gc: time.instant_from_unix_nanoseconds(0),
        num_gc: 0,
        pause_total: time.nanoseconds(0),
        pause: [],
        pause_end: [],
        pause_quantiles: [])
}

function rdebug_read_gc_stats(mutable stats: GoDebugGCStats) {
    let snapshot = _runtime_gc_stats()
    stats.num_gc = snapshot[0]
    stats.pause_total = time.nanoseconds(snapshot[1])
    stats.last_gc = time.instant_from_unix_nanoseconds(snapshot[2])
    let durations_ns = _runtime_gc_pause_durations()
    let ends_ns = _runtime_gc_pause_ends()
    let mutable pauses: [Duration] = []
    let mutable ends: [Instant] = []
    let mutable i = 0
    while i < durations_ns.length() {
        pauses.push(time.nanoseconds(durations_ns[i]))
        i += 1
    }
    i = 0
    while i < ends_ns.length() {
        ends.push(time.instant_from_unix_nanoseconds(ends_ns[i]))
        i += 1
    }
    stats.pause = pauses
    stats.pause_end = ends
    let quantile_count = stats.pause_quantiles.length()
    if quantile_count > 0 then {
        let sorted = durations_ns
        rdebug_sort_durations(sorted)
        let mutable q = 0
        while q < quantile_count {
            let mutable index = 0
            if quantile_count > 1 and sorted.length() > 0 then {
                index = (q * (sorted.length() - 1)) / (quantile_count - 1)
            }
            stats.pause_quantiles[q] = time.nanoseconds(sorted[index])
            q += 1
        }
    }
}

function rdebug_sort_durations(mutable items: [integer]) {
    let mutable i = 1
    while i < items.length() {
        let value = items[i]
        let mutable j = i
        while j > 0 and value < items[j - 1] {
            items[j] = items[j - 1]
            j -= 1
        }
        items[j] = value
        i += 1
    }
}

function rdebug_free_os_memory() {
    _runtime_gc_collect()
}

function rdebug_set_gc_percent(percent: integer) -> integer {
    return _runtime_gc_set_percent(percent)
}

function rdebug_set_memory_limit(limit: integer) -> integer {
    return _runtime_gc_set_memory_limit(limit)
}

// ---- configuration setters ----

function rdebug_config_set_stack(mutable config: GoDebugConfig, value: integer) {
    config.max_stack = value
}

function rdebug_config_set_threads(mutable config: GoDebugConfig, value: integer) {
    config.max_threads = value
}

function rdebug_config_set_fault(mutable config: GoDebugConfig, value: boolean) {
    config.panic_on_fault = value
}

function rdebug_config_set_traceback(mutable config: GoDebugConfig, value: string) {
    config.traceback = value
}

function rdebug_config_set_crash_output(mutable config: GoDebugConfig, value: integer) {
    config.crash_output = value
}

function rdebug_set_max_stack(bytes_limit: integer) -> integer {
    if bytes_limit < 0 then {
        errors.panic("rdebug.set_max_stack: negative limit")
    }
    let old = RDEBUG_CONFIG.max_stack
    rdebug_config_set_stack(RDEBUG_CONFIG, bytes_limit)
    return old
}

function rdebug_set_max_threads(count: integer) -> integer {
    if count < 1 then {
        errors.panic("rdebug.set_max_threads: count must be positive")
    }
    let old = RDEBUG_CONFIG.max_threads
    rdebug_config_set_threads(RDEBUG_CONFIG, count)
    return old
}

function rdebug_set_panic_on_fault(value: boolean) -> boolean {
    let old = RDEBUG_CONFIG.panic_on_fault
    rdebug_config_set_fault(RDEBUG_CONFIG, value)
    return old
}

function rdebug_set_traceback(level: string) {
    rdebug_config_set_traceback(RDEBUG_CONFIG, level)
}

function rdebug_set_crash_output(file: File) -> Result<unit, Error> {
    if filesystem.file_is_closed(file) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "rdebug.set_crash_output: file is closed"))
    }
    rdebug_config_set_crash_output(RDEBUG_CONFIG, file.handle)
    return Result.ok(value: ())
}

// ---- stacks and heap dump ----

function rdebug_stack() -> Bytes {
    let tid = thread.current_id()
    let snapshot = _runtime_gc_stats()
    let mutable exe = ""
    let found = os.executable_path()
    when found is {
        Result.ok(value: path) => { exe = path }
        Result.error(problem: e) => {}
    }
    let text = "goroutine {tid} [running]:\n" +
        "x runtime diagnostic snapshot (no symbolized frames available)\n" +
        "executable: {exe}\n" +
        "gc cycles: {snapshot[0]}, live bytes: {snapshot[3]}, live objects: {snapshot[6]}\n"
    return bytes.from_string(text)
}

function rdebug_print_stack() {
    let data = rdebug_stack()
    let result = io.write_all(io.stderr(), data)
    when result is {
        Result.ok(value: ok) => {}
        Result.error(problem: e) => {}
    }
}

function rdebug_write_heap_dump(fd: integer) {
    let snapshot = _runtime_gc_stats()
    let text = "heap dump: x runtime snapshot\n" +
        "num_gc: {snapshot[0]}\n" +
        "pause_total_ns: {snapshot[1]}\n" +
        "last_gc_unix_ns: {snapshot[2]}\n" +
        "live_bytes: {snapshot[3]}\n" +
        "total_alloc_bytes: {snapshot[4]}\n" +
        "threshold_bytes: {snapshot[5]}\n" +
        "live_objects: {snapshot[6]}\n"
    let data = bytes.from_string(text)
    let result = io.write_all(fd, data)
    when result is {
        Result.ok(value: ok) => {}
        Result.error(problem: e) => {
            errors.panic("rdebug.write_heap_dump: {e.message}")
        }
    }
}
