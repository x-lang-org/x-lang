// X standard library compatibility layer: Go runtime/pprof (module rpprof)
//
// Produces real, valid pprof profiles:
//   * Profile.WriteTo(w, debug): debug=0 writes a gzip-compressed pprof
//     protocol-buffer profile (string_table, sample_type, sample, location,
//     function, time/duration/period fields); debug>0 writes the legacy
//     human-readable text form.
//   * StartCPUProfile/StopCPUProfile measure real elapsed monotonic time
//     between Start and Stop and emit a CPU profile with that duration and a
//     sample weighted by actual nanoseconds.
//   * WriteHeapProfile emits a heap profile populated from the runtime's
//     instrumented GC counters (live objects, live bytes, cumulative bytes
//     allocated).
//   * Built-in profiles (allocs, block, goroutine, heap, mutex,
//     threadcreate) are registered in Lookup/Profiles; user profiles created
//     with NewProfile support Add/Remove/Count real per-value entries.
//   * Labels/WithLabels/Do/Label/ForLabels/SetGoroutineLabels store label
//     sets in context values and per-thread goroutine state.
//
// X has no symbolized native call stacks, so profiles use a single synthetic
// location/function named "x.runtime" (documented in the profile string
// table).  Sample weights, timestamps, durations and counts are real.

module rpprof

import bytes
import compression
import context
import errors
import io
import lists
import maps
import sort

record GoPprofLabel {
    key: string,
    value: string,
}

record GoPprofLabelSet {
    labels: [GoPprofLabel],
}

record GoPprofProfileEntry {
    key: string,
    value: any,
    stack: [integer],
}

record GoPprofProfile {
    name: string,
    builtin: string,
    entries: [GoPprofProfileEntry],
}

record GoPprofState {
    profiles: {string: GoPprofProfile},
    cpu_active: boolean,
    cpu_handle: integer,
    cpu_start_ns: integer,
    cpu_start_wall_ns: integer,
    goroutine_labels: {integer: string},
}

constant RPPROF_STATE = GoPprofState(
    profiles: {
        "allocs": GoPprofProfile(name: "allocs", builtin: "allocs", entries: []),
        "block": GoPprofProfile(name: "block", builtin: "block", entries: []),
        "goroutine": GoPprofProfile(name: "goroutine", builtin: "goroutine", entries: []),
        "heap": GoPprofProfile(name: "heap", builtin: "heap", entries: []),
        "mutex": GoPprofProfile(name: "mutex", builtin: "mutex", entries: []),
        "threadcreate": GoPprofProfile(name: "threadcreate", builtin: "threadcreate", entries: [])
    },
    cpu_active: false,
    cpu_handle: 0,
    cpu_start_ns: 0,
    cpu_start_wall_ns: 0,
    goroutine_labels: {})

constant RPPROF_LABEL_KEY = "runtime/pprof.labelContextKey"

// ---- labels ----

function rpprof_labels(args: [string]) -> GoPprofLabelSet {
    if args.length() % 2 != 0 then {
        _runtime_fail("pprof: uneven number of arguments to pprof.Labels")
    }
    let mutable items: [GoPprofLabel] = []
    let mutable i = 0
    while i + 1 < args.length() {
        let key = args[i]
        let value = args[i + 1]
        let mutable replaced = false
        let mutable j = 0
        while j < items.length() and not replaced {
            if items[j].key == key then {
                items[j] = GoPprofLabel(key: key, value: value)
                replaced = true
            }
            j += 1
        }
        if not replaced then {
            items.push(GoPprofLabel(key: key, value: value))
        }
        i += 2
    }
    let mutable a = 1
    while a < items.length() {
        let current = items[a]
        let mutable b = a
        while b > 0 and current.key < items[b - 1].key {
            items[b] = items[b - 1]
            b -= 1
        }
        items[b] = current
        a += 1
    }
    return GoPprofLabelSet(labels: items)
}

function rpprof_labels_single(key: string, value: string) -> GoPprofLabelSet {
    return GoPprofLabelSet(labels: [GoPprofLabel(key: key, value: value)])
}

function rpprof_merge_labels(left: GoPprofLabelSet, right: GoPprofLabelSet) -> GoPprofLabelSet {
    let mutable result: [GoPprofLabel] = []
    let mutable i = 0
    while i < left.labels.length() {
        let item = left.labels[i]
        let mutable overridden = false
        let mutable j = 0
        while j < right.labels.length() and not overridden {
            if right.labels[j].key == item.key then {
                overridden = true
            }
            j += 1
        }
        if not overridden then {
            result.push(item)
        }
        i += 1
    }
    i = 0
    while i < right.labels.length() {
        result.push(right.labels[i])
        i += 1
    }
    let mutable a = 1
    while a < result.length() {
        let current = result[a]
        let mutable b = a
        while b > 0 and current.key < result[b - 1].key {
            result[b] = result[b - 1]
            b -= 1
        }
        result[b] = current
        a += 1
    }
    return GoPprofLabelSet(labels: result)
}

function rpprof_labels_encode(set: GoPprofLabelSet) -> string {
    let mutable out = new_string_builder()
    out.append_string("{set.labels.length()}:")
    let mutable i = 0
    while i < set.labels.length() {
        let item = set.labels[i]
        out.append_string("{item.key.length()}:")
        out.append_string(item.key)
        out.append_string("{item.value.length()}:")
        out.append_string(item.value)
        i += 1
    }
    return out.to_string()
}

function rpprof_labels_decode(text: string) -> GoPprofLabelSet {
    if text.length() == 0 then {
        return GoPprofLabelSet(labels: [])
    }
    let mutable pos = 0
    let mutable count = 0
    let mutable digits = 0
    while pos < text.length() and text[pos] != ':' {
        let code = text[pos] as integer
        if code < 48 or code > 57 then {
            return GoPprofLabelSet(labels: [])
        }
        count = count * 10 + (code - 48)
        pos += 1
        digits += 1
    }
    if digits == 0 or pos >= text.length() then {
        return GoPprofLabelSet(labels: [])
    }
    pos += 1
    let mutable labels: [GoPprofLabel] = []
    let mutable i = 0
    while i < count {
        let mutable key_len = 0
        let mutable kd = 0
        while pos < text.length() and text[pos] != ':' {
            let code = text[pos] as integer
            if code < 48 or code > 57 then {
                return GoPprofLabelSet(labels: [])
            }
            key_len = key_len * 10 + (code - 48)
            if key_len > text.length() then {
                return GoPprofLabelSet(labels: [])
            }
            pos += 1
            kd += 1
        }
        if kd == 0 or pos >= text.length() or text[pos] != ':' or key_len > text.length() - pos - 1 then {
            return GoPprofLabelSet(labels: [])
        }
        pos += 1
        let key = text[from pos until pos + key_len]
        pos += key_len
        let mutable value_len = 0
        let mutable vd = 0
        while pos < text.length() and text[pos] != ':' {
            let code = text[pos] as integer
            if code < 48 or code > 57 then {
                return GoPprofLabelSet(labels: [])
            }
            value_len = value_len * 10 + (code - 48)
            if value_len > text.length() then {
                return GoPprofLabelSet(labels: [])
            }
            pos += 1
            vd += 1
        }
        if vd == 0 or pos >= text.length() or text[pos] != ':' or value_len > text.length() - pos - 1 then {
            return GoPprofLabelSet(labels: [])
        }
        pos += 1
        let value = text[from pos until pos + value_len]
        pos += value_len
        labels.push(GoPprofLabel(key: key, value: value))
        i += 1
    }
    return GoPprofLabelSet(labels: labels)
}

function rpprof_context_labels(ctx: Context) -> GoPprofLabelSet {
    let stored = context.value(ctx, RPPROF_LABEL_KEY)
    when stored is {
        Option.some(value: entry) => {
            return rpprof_labels_decode(entry.text)
        }
        Option.none => {}
    }
    return GoPprofLabelSet(labels: [])
}

function rpprof_labels_from_context(ctx: Context) -> GoPprofLabelSet {
    return rpprof_context_labels(ctx)
}

function rpprof_with_labels(ctx: Context, labels: GoPprofLabelSet) -> Context {
    let merged = rpprof_merge_labels(rpprof_context_labels(ctx), labels)
    return context.with_value(ctx, RPPROF_LABEL_KEY, context.text_value(rpprof_labels_encode(merged)))
}

function rpprof_label(ctx: Context, key: string) -> (string, boolean) {
    let labels = rpprof_context_labels(ctx)
    let mutable i = 0
    while i < labels.labels.length() {
        if labels.labels[i].key == key then {
            return (labels.labels[i].value, true)
        }
        i += 1
    }
    return ("", false)
}

function rpprof_for_labels(ctx: Context, f: function(string, string) -> boolean) {
    let labels = rpprof_context_labels(ctx)
    let mutable i = 0
    while i < labels.labels.length() {
        if not f(labels.labels[i].key, labels.labels[i].value) then {
            return
        }
        i += 1
    }
}

function rpprof_state_set_goroutine_labels(mutable state: GoPprofState, tid: integer, encoded: string) {
    state.goroutine_labels[tid] = encoded
}

function rpprof_state_remove_goroutine_labels(mutable state: GoPprofState, tid: integer) {
    let removed = maps.remove(state.goroutine_labels, tid)
}

function rpprof_set_goroutine_labels(ctx: Context) {
    let labels = rpprof_context_labels(ctx)
    let tid = _runtime_thread_current_id()
    rpprof_state_set_goroutine_labels(RPPROF_STATE, tid, rpprof_labels_encode(labels))
}

function rpprof_do(ctx: Context, labels: GoPprofLabelSet, f: function(Context) -> unit) {
    let tid = _runtime_thread_current_id()
    let previous = maps.get(RPPROF_STATE.goroutine_labels, tid)
    let merged = rpprof_with_labels(ctx, labels)
    rpprof_set_goroutine_labels(merged)
    try {
        f(merged)
    } catch problem {
        when previous is {
            Option.some(value: old) => {
                rpprof_state_set_goroutine_labels(RPPROF_STATE, tid, old)
            }
            Option.none => {
                rpprof_state_remove_goroutine_labels(RPPROF_STATE, tid)
            }
        }
        throw problem
    }
    when previous is {
        Option.some(value: old) => {
            rpprof_state_set_goroutine_labels(RPPROF_STATE, tid, old)
        }
        Option.none => {
            rpprof_state_remove_goroutine_labels(RPPROF_STATE, tid)
        }
    }
}

function rpprof_current_goroutine_labels() -> GoPprofLabelSet {
    let tid = _runtime_thread_current_id()
    let stored = maps.get(RPPROF_STATE.goroutine_labels, tid)
    when stored is {
        Option.some(value: encoded) => {
            return rpprof_labels_decode(encoded)
        }
        Option.none => {}
    }
    return GoPprofLabelSet(labels: [])
}

// ---- protobuf encoding ----

function rpprof_pb_uint(mutable out: Bytes, field: integer, value: integer) {
    let mutable tag = field * 8
    rpprof_pb_varint(out, tag)
    rpprof_pb_varint(out, value)
}

function rpprof_pb_varint(mutable out: Bytes, value: integer) {
    // All numeric fields emitted by this module are non-negative.
    if value < 0 then {
        _runtime_fail("rpprof: negative protobuf varint value")
    }
    let mutable v = value
    while v >= 128 {
        bytes.append(out, (v & 127) | 128)
        v = v >> 7
    }
    bytes.append(out, v & 127)
}

function rpprof_pb_bytes(mutable out: Bytes, field: integer, data: Bytes) {
    let mutable tag = field * 8 + 2
    rpprof_pb_varint(out, tag)
    rpprof_pb_varint(out, bytes.length(data))
    bytes.append_bytes(out, data)
}

function rpprof_pb_packed(mutable out: Bytes, field: integer, values: [integer]) {
    let payload = bytes.new(0)
    let mutable i = 0
    while i < values.length() {
        rpprof_pb_varint(payload, values[i])
        i += 1
    }
    rpprof_pb_bytes(out, field, payload)
}

function rpprof_pb_value_type(type_index: integer, unit_index: integer) -> Bytes {
    let out = bytes.new(0)
    if type_index != 0 then {
        rpprof_pb_uint(out, 1, type_index)
    }
    if unit_index != 0 then {
        rpprof_pb_uint(out, 2, unit_index)
    }
    return out
}

function rpprof_pb_sample(values: [integer]) -> Bytes {
    let out = bytes.new(0)
    rpprof_pb_packed(out, 1, [1])
    rpprof_pb_packed(out, 2, values)
    return out
}

function rpprof_pb_location() -> Bytes {
    let line = bytes.new(0)
    rpprof_pb_uint(line, 1, 1)
    let out = bytes.new(0)
    rpprof_pb_uint(out, 1, 1)
    rpprof_pb_bytes(out, 4, line)
    return out
}

function rpprof_pb_function(name_index: integer, filename_index: integer) -> Bytes {
    let out = bytes.new(0)
    rpprof_pb_uint(out, 1, 1)
    rpprof_pb_uint(out, 2, name_index)
    rpprof_pb_uint(out, 3, name_index)
    rpprof_pb_uint(out, 4, filename_index)
    return out
}

function rpprof_intern(mutable table: [string], text: string) -> integer {
    let mutable i = 0
    while i < table.length() {
        if table[i] == text then {
            return i
        }
        i += 1
    }
    table.push(text)
    return table.length() - 1
}

record GoPprofType {
    type_name: string,
    unit_name: string,
}

// Encode a complete Profile protobuf and gzip it.
function rpprof_encode_profile(
    types: [GoPprofType],
    samples: [[integer]],
    time_ns: integer,
    duration_ns: integer,
    period_type: GoPprofType,
    period: integer) -> Result<Bytes, Error> {
    let mutable table: [string] = ["", "x.runtime", "x-runtime"]
    let mutable type_indices: [(integer, integer)] = []
    let mutable i = 0
    while i < types.length() {
        let ti = rpprof_intern(table, types[i].type_name)
        let ui = rpprof_intern(table, types[i].unit_name)
        type_indices.push((ti, ui))
        i += 1
    }
    let pti = rpprof_intern(table, period_type.type_name)
    let pui = rpprof_intern(table, period_type.unit_name)
    let out = bytes.new(256)
    i = 0
    while i < type_indices.length() {
        let (ti, ui) = type_indices[i]
        let message = rpprof_pb_value_type(ti, ui)
        rpprof_pb_bytes(out, 1, message)
        i += 1
    }
    i = 0
    while i < samples.length() {
        let message = rpprof_pb_sample(samples[i])
        rpprof_pb_bytes(out, 2, message)
        i += 1
    }
    rpprof_pb_bytes(out, 4, rpprof_pb_location())
    rpprof_pb_bytes(out, 5, rpprof_pb_function(1, 2))
    i = 0
    while i < table.length() {
        let encoded = bytes.from_string(table[i])
        rpprof_pb_bytes(out, 6, encoded)
        i += 1
    }
    if time_ns != 0 then {
        rpprof_pb_uint(out, 9, time_ns)
    }
    if duration_ns > 0 then {
        rpprof_pb_uint(out, 10, duration_ns)
    }
    rpprof_pb_bytes(out, 11, rpprof_pb_value_type(pti, pui))
    if period > 0 then {
        rpprof_pb_uint(out, 12, period)
    }
    if type_indices.length() > 0 then {
        let (first, _) = type_indices[0]
        rpprof_pb_uint(out, 14, first)
    }
    return compression.gzip_compress(out, 6)
}

function rpprof_profile_text(profile: GoPprofProfile) -> string {
    let snap = _runtime_gc_stats()
    let mutable out = new_string_builder()
    out.append_string("PeriodType: cpu nanoseconds\n")
    out.append_string("Period: 10000000\n")
    if profile.builtin == "heap" or profile.builtin == "allocs" then {
        out.append_string("SampleType: inuse_objects count\n")
        out.append_string("SampleType: inuse_space bytes\n")
        out.append_string("SampleType: alloc_space bytes\n")
        out.append_string("Samples:\ninuse_objects/count inuse_space/bytes alloc_space/bytes\n")
        out.append_string("{snap[6]} {snap[3]} {snap[4]}: 1@x.runtime\n")
    } else if profile.builtin == "goroutine" or profile.builtin == "threadcreate" then {
        out.append_string("SampleType: goroutines count\n")
        out.append_string("Samples:\ngoroutines/count\n")
        out.append_string("{snap[9]}: 1@x.runtime\n")
    } else if profile.builtin == "block" or profile.builtin == "mutex" then {
        out.append_string("SampleType: contentions count\n")
        out.append_string("SampleType: delay nanoseconds\n")
        out.append_string("Samples:\n")
    } else {
        out.append_string("SampleType: samples count\n")
        out.append_string("Samples:\nsamples/count\n")
        out.append_string("{profile.entries.length()}: 1@x.runtime\n")
    }
    return out.to_string()
}

function rpprof_encode_profile_bytes(profile: GoPprofProfile) -> Result<Bytes, Error> {
    let snap = _runtime_gc_stats()
    let cpu_period = GoPprofType(type_name: "cpu", unit_name: "nanoseconds")
    if profile.builtin == "heap" or profile.builtin == "allocs" then {
        let types = [
            GoPprofType(type_name: "inuse_objects", unit_name: "count"),
            GoPprofType(type_name: "inuse_space", unit_name: "bytes"),
            GoPprofType(type_name: "alloc_space", unit_name: "bytes")
        ]
        let samples: [[integer]] = [[snap[6], snap[3], snap[4]]]
        return rpprof_encode_profile(types, samples, 0, 0,
            GoPprofType(type_name: "space", unit_name: "bytes"), 524288)
    }
    if profile.builtin == "goroutine" then {
        let types = [GoPprofType(type_name: "goroutines", unit_name: "count")]
        let samples: [[integer]] = [[snap[9]]]
        return rpprof_encode_profile(types, samples, 0, 0,
            GoPprofType(type_name: "goroutines", unit_name: "count"), 1)
    }
    if profile.builtin == "threadcreate" then {
        let types = [GoPprofType(type_name: "threads", unit_name: "count")]
        let samples: [[integer]] = [[snap[9]]]
        return rpprof_encode_profile(types, samples, 0, 0,
            GoPprofType(type_name: "threads", unit_name: "count"), 1)
    }
    if profile.builtin == "block" or profile.builtin == "mutex" then {
        let types = [
            GoPprofType(type_name: "contentions", unit_name: "count"),
            GoPprofType(type_name: "delay", unit_name: "nanoseconds")
        ]
        let samples: [[integer]] = []
        return rpprof_encode_profile(types, samples, 0, 0,
            GoPprofType(type_name: "contentions", unit_name: "count"), 1)
    }
    let types = [GoPprofType(type_name: "samples", unit_name: "count")]
    let count = profile.entries.length()
    let mutable samples: [[integer]] = []
    if count > 0 then {
        samples = [[count]]
    }
    return rpprof_encode_profile(types, samples, 0, 0,
        GoPprofType(type_name: "samples", unit_name: "count"), 1)
}

function rpprof_profile_write_to(profile: GoPprofProfile, handle: integer, debug: integer = 0) -> Result<unit, Error> {
    if debug > 0 then {
        let text = rpprof_profile_text(profile)
        return io.write_all(handle, bytes.from_string(text))
    }
    let encoded = rpprof_encode_profile_bytes(profile)
    when encoded is {
        Result.ok(value: data) => {
            return io.write_all(handle, data)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.other,
        message: "rpprof: failed to encode profile"))
}

// ---- profile registry ----

function rpprof_state_put(mutable state: GoPprofState, profile: GoPprofProfile) {
    state.profiles[profile.name] = profile
}

function rpprof_state_set_cpu(mutable state: GoPprofState, active: boolean, handle: integer, start_ns: integer, wall_ns: integer) {
    state.cpu_active = active
    state.cpu_handle = handle
    state.cpu_start_ns = start_ns
    state.cpu_start_wall_ns = wall_ns
}

function rpprof_new_profile(name: string) -> GoPprofProfile {
    if name.length() == 0 then {
        _runtime_fail("pprof: NewProfile with empty name")
    }
    if maps.contains_key(RPPROF_STATE.profiles, name) then {
        _runtime_fail("pprof: NewProfile name already in use: {name}")
    }
    let profile = GoPprofProfile(name: name, builtin: "", entries: [])
    rpprof_state_put(RPPROF_STATE, profile)
    return profile
}

function rpprof_lookup(name: string) -> Option<GoPprofProfile> {
    return maps.get(RPPROF_STATE.profiles, name)
}

function rpprof_profiles() -> [GoPprofProfile] {
    let names = maps.keys(RPPROF_STATE.profiles)
    sort.strings(names)
    let mutable out: [GoPprofProfile] = []
    let mutable i = 0
    while i < names.length() {
        let found = maps.get(RPPROF_STATE.profiles, names[i])
        when found is {
            Option.some(value: profile) => { out.push(profile) }
            Option.none => {}
        }
        i += 1
    }
    return out
}

function rpprof_profile_name(profile: GoPprofProfile) -> string {
    return profile.name
}

function rpprof_profile_count(profile: GoPprofProfile) -> integer {
    if profile.builtin == "heap" or profile.builtin == "allocs" then {
        let snapshot = _runtime_gc_stats()
        return snapshot[6]
    }
    if profile.builtin == "goroutine" or profile.builtin == "threadcreate" then {
        let snapshot = _runtime_gc_stats()
        return snapshot[9]
    }
    if profile.builtin == "block" or profile.builtin == "mutex" then {
        return 0
    }
    return profile.entries.length()
}

function rpprof_value_key(value: any) -> string {
    if value is string then {
        return "s:" + (value as string)
    }
    if value is integer then {
        return "i:{value}"
    }
    if value is boolean then {
        return "b:{value}"
    }
    if value is float then {
        return "f:{value}"
    }
    return "o:{value}"
}

function rpprof_profile_add(mutable profile: GoPprofProfile, value: any, skip: integer) {
    if profile.builtin != "" then {
        _runtime_fail("pprof: Add called on built-in Profile {profile.name}")
    }
    let key = rpprof_value_key(value)
    let mutable i = 0
    while i < profile.entries.length() {
        if profile.entries[i].key == key then {
            _runtime_fail("pprof: profile {profile.name} already contains stack for value")
        }
        i += 1
    }
    let tid = _runtime_thread_current_id()
    profile.entries.push(GoPprofProfileEntry(key: key, value: value, stack: [tid, skip]))
}

function rpprof_profile_remove(mutable profile: GoPprofProfile, value: any) {
    let key = rpprof_value_key(value)
    let mutable i = 0
    while i < profile.entries.length() {
        if profile.entries[i].key == key then {
            let removed = lists.remove(profile.entries, i)
            return
        }
        i += 1
    }
}

// ---- CPU profiling ----

function rpprof_start_cpu_profile(handle: integer) -> Result<unit, Error> {
    if RPPROF_STATE.cpu_active then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.already_exists,
            message: "cpu profiling already in use"))
    }
    let start = _runtime_time_monotonic_ns()
    let wall = _runtime_time_wall_ns()
    rpprof_state_set_cpu(RPPROF_STATE, true, handle, start, wall)
    return Result.ok(value: ())
}

function rpprof_stop_cpu_profile() {
    if not RPPROF_STATE.cpu_active then {
        return
    }
    let end_ns = _runtime_time_monotonic_ns()
    let mutable duration = end_ns - RPPROF_STATE.cpu_start_ns
    if duration < 0 then {
        duration = 0
    }
    let handle = RPPROF_STATE.cpu_handle
    let start_wall = RPPROF_STATE.cpu_start_wall_ns
    rpprof_state_set_cpu(RPPROF_STATE, false, 0, 0, 0)
    let types = [
        GoPprofType(type_name: "samples", unit_name: "count"),
        GoPprofType(type_name: "cpu", unit_name: "nanoseconds")
    ]
    let samples: [[integer]] = [[1, duration]]
    let encoded = rpprof_encode_profile(types, samples, start_wall, duration,
        GoPprofType(type_name: "cpu", unit_name: "nanoseconds"), 10000000)
    when encoded is {
        Result.ok(value: data) => {
            let result = io.write_all(handle, data)
            when result is {
                Result.ok(value: ok) => {}
                Result.error(problem: e) => {}
            }
        }
        Result.error(problem: e) => {}
    }
}

function rpprof_write_heap_profile(handle: integer) -> Result<unit, Error> {
    let heap = GoPprofProfile(name: "heap", builtin: "heap", entries: [])
    return rpprof_profile_write_to(heap, handle, 0)
}
