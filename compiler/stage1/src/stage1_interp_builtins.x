// X stage1 pure-X XIR interpreter: built-in functions, methods and host bridge
// (module stage1_interp_builtins)
//
// Implements every `i_builtin` name that `stage1_lower.x` can emit and every
// `i_method_call` method, over interpreter values (native scalars + InterpRef
// heap objects managed by `stage1_interp_heap.x`).
//
// Implementation tiers:
//   1. Language builtins (the fixed names understood by stage1_lower and
//      codegen): print, write_string, string, length, clock_seconds,
//      format_fixed/strings.fixed/_runtime_format_fixed, sqrt, abs,
//      parse_integer, argument_integer, argument_string, read_stdin_all,
//      new_string_builder/StringBuilder, exit_program, _runtime_fail,
//      _runtime_parse_float, _runtime_format_scientific, the fixed math/bytes
//      subset, strings.pad_left, strings.join.
//   2. Core `_runtime_*` families (io/fs/os/process/time/thread/gc/builder/
//      channel/task + math/bits/binary/unicode) delegate to the host C runtime
//      builtins through generated `stage1_interp_builtins_host_<name>`
//      forwarders.  Host results are converted into interpreter values:
//      host lists -> LIST refs, host Bytes -> BYTES refs, host maps -> MAP
//      refs, host tuples at the known builtin result shapes -> TUPLE refs.
//      Arguments that are interpreter refs are unwrapped symmetrically.
//      This makes observable I/O/fs/os/process/time/bytes behavior match the
//      C23 runtime byte-for-byte.
//   3. Interpreter-managed state: `_runtime_gc_*` inspects the interpreter
//      state's collector facade (`stage1_xrt_gc_facade` via the heap module),
//      `_runtime_builder_*` uses the interpreter builder object, channels use
//      the interpreter CHANNEL object (single-threaded sequential model).
//   4. `_runtime_task_spawn`/`_runtime_thread_spawn` are rejected explicitly:
//      the pure-X interpreter is single-threaded and does not execute
//      concurrent task bodies.
//
// Panic paths call `stage1_interp_heap_panic(msg)` with the runtime's exact
// message text (raised as `InterpSig.sig_trap`).

module stage1_interp_builtins

import errors
import stage1_interp_heap
import stage1_interp_format
import stage1_xir

// ---------------------------------------------------------------- small helpers

function stage1_interp_builtins_require_string(v: any, message: string) -> string {
    if v is string then {
        return v as string
    }
    stage1_interp_heap_panic(message)
    return ""
}

function stage1_interp_builtins_int_arg(v: any, message: string) -> integer {
    if v is integer then {
        return v as integer
    }
    stage1_interp_heap_panic(message)
    return 0
}

function stage1_interp_builtins_mk_list(state: Stage1XrtInterpState, items: [any]) -> any {
    when stage1_interp_heap_new_list(state, items) is {
        Result.ok(value: r) => { return r }
        Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
    }
    return none
}

function stage1_interp_builtins_mk_tuple(state: Stage1XrtInterpState, items: [any]) -> any {
    when stage1_interp_heap_new_tuple(state, items) is {
        Result.ok(value: r) => { return r }
        Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
    }
    return none
}

function stage1_interp_builtins_mk_tuple2(state: Stage1XrtInterpState, a: any, b: any) -> any {
    let mutable items: [any] = []
    items.push(a)
    items.push(b)
    return stage1_interp_builtins_mk_tuple(state, items)
}

function stage1_interp_builtins_mk_tuple3(state: Stage1XrtInterpState, a: any, b: any, c: any) -> any {
    let mutable items: [any] = []
    items.push(a)
    items.push(b)
    items.push(c)
    return stage1_interp_builtins_mk_tuple(state, items)
}

function stage1_interp_builtins_mk_tuple4(state: Stage1XrtInterpState, a: any, b: any, c: any, d: any) -> any {
    let mutable items: [any] = []
    items.push(a)
    items.push(b)
    items.push(c)
    items.push(d)
    return stage1_interp_builtins_mk_tuple(state, items)
}

function stage1_interp_builtins_mk_tuple5(state: Stage1XrtInterpState, a: any, b: any, c: any, d: any, e: any) -> any {
    let mutable items: [any] = []
    items.push(a)
    items.push(b)
    items.push(c)
    items.push(d)
    items.push(e)
    return stage1_interp_builtins_mk_tuple(state, items)
}

function stage1_interp_builtins_mk_tuple7(state: Stage1XrtInterpState, a: any, b: any, c: any, d: any, e: any, f: any, g: any) -> any {
    let mutable items: [any] = []
    items.push(a)
    items.push(b)
    items.push(c)
    items.push(d)
    items.push(e)
    items.push(f)
    items.push(g)
    return stage1_interp_builtins_mk_tuple(state, items)
}

function stage1_interp_builtins_mk_bytes(state: Stage1XrtInterpState, host_bytes: any) -> any {
    when stage1_interp_heap_new_bytes(state, host_bytes) is {
        Result.ok(value: r) => { return r }
        Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
    }
    return none
}

// ---------------------------------------------------------------- host value bridge

// Returns true when an opaque host value (not a scalar, list, map, tuple or
// unit/none) is a host Bytes object.  Host Bytes formats as "bytes(n)";
// host StringBuilders format as their text.
function stage1_interp_builtins_host_is_bytes(v: any) -> boolean {
    let s: string = string(v)
    if s.length() >= 7 and s[from 0 until 6] == "bytes(" then {
        return true
    }
    return false
}

// Converts a host-runtime value (list / map / Bytes / scalars) into an
// interpreter value.  Host tuples are only wrapped at call sites that know
// their exact shape (stage0's tuple type test is arity-insensitive).
function stage1_interp_builtins_wrap_host(mutable state: Stage1XrtInterpState, v: any) -> any {
    if v is string or v is integer or v is float or v is boolean or v is character or v is () or v == none then {
        return v
    }
    if v is [any] then {
        let host_list: [any] = v as [any]
        let mutable items: [any] = []
        let mutable i = 0
        while i < host_list.length() {
            items.push(stage1_interp_builtins_wrap_host(state, host_list[i]))
            i += 1
        }
        return stage1_interp_builtins_mk_list(state, items)
    }
    if v is {any: any} then {
        let host_map: {any: any} = v as {any: any}
        let mutable host_items: [any] = []
        for k, val in host_map {
            host_items.push(k)
            host_items.push(val)
        }
        when stage1_interp_heap_new_map(state) is {
            Result.ok(value: r) => {
                let h = (r as InterpRef).h
                let mutable i = 0
                while i + 1 < host_items.length() {
                    stage1_interp_heap_map_store(state, h, stage1_interp_builtins_wrap_host(state, host_items[i]), stage1_interp_builtins_wrap_host(state, host_items[i + 1]))
                    i += 2
                }
                return r
            }
            Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
        }
    }
    if stage1_interp_builtins_host_is_bytes(v) then {
        return stage1_interp_builtins_mk_bytes(state, v)
    }
    return v
}

// Wraps a known host 2-tuple (direct pair, not unpacked).
function stage1_interp_builtins_wrap_host_t2(mutable state: Stage1XrtInterpState, v: any) -> any {
    let (a, b) = v
    return stage1_interp_builtins_mk_tuple2(state, stage1_interp_builtins_wrap_host(state, a), stage1_interp_builtins_wrap_host(state, b))
}

function stage1_interp_builtins_wrap_host_t3(mutable state: Stage1XrtInterpState, v: any) -> any {
    let (a, b, c) = v
    return stage1_interp_builtins_mk_tuple3(state, stage1_interp_builtins_wrap_host(state, a), stage1_interp_builtins_wrap_host(state, b), stage1_interp_builtins_wrap_host(state, c))
}

function stage1_interp_builtins_wrap_host_t4(mutable state: Stage1XrtInterpState, v: any) -> any {
    let (a, b, c, d) = v
    return stage1_interp_builtins_mk_tuple4(state, stage1_interp_builtins_wrap_host(state, a), stage1_interp_builtins_wrap_host(state, b), stage1_interp_builtins_wrap_host(state, c), stage1_interp_builtins_wrap_host(state, d))
}

function stage1_interp_builtins_wrap_host_t5(mutable state: Stage1XrtInterpState, v: any) -> any {
    let (a, b, c, d, e) = v
    return stage1_interp_builtins_mk_tuple5(state, stage1_interp_builtins_wrap_host(state, a), stage1_interp_builtins_wrap_host(state, b), stage1_interp_builtins_wrap_host(state, c), stage1_interp_builtins_wrap_host(state, d), stage1_interp_builtins_wrap_host(state, e))
}

function stage1_interp_builtins_wrap_host_t7(mutable state: Stage1XrtInterpState, v: any) -> any {
    let (a, b, c, d, e, f, g) = v
    return stage1_interp_builtins_mk_tuple7(state, stage1_interp_builtins_wrap_host(state, a), stage1_interp_builtins_wrap_host(state, b), stage1_interp_builtins_wrap_host(state, c), stage1_interp_builtins_wrap_host(state, d), stage1_interp_builtins_wrap_host(state, e), stage1_interp_builtins_wrap_host(state, f), stage1_interp_builtins_wrap_host(state, g))
}

// Recursively unwraps interpreter values into host values before calling a
// host builtin: BYTES -> host Bytes, LIST -> host list, MAP -> host map,
// TUPLE (arity 2..7) -> host tuple.
function stage1_interp_builtins_unwrap_host(state: Stage1XrtInterpState, v: any) -> any {
    if v is InterpRef then {
        let h = (v as InterpRef).h
        if h < 0 or h >= state.st_objs.length() then {
            return none
        }
        let obj = state.st_objs[h]
        if obj.o_kind == STAGE1_INTERP_KIND_BYTES then {
            return obj.o_any
        }
        if obj.o_kind == STAGE1_INTERP_KIND_BUILDER then {
            return obj.o_any
        }
        if obj.o_kind == STAGE1_INTERP_KIND_LIST then {
            let src = obj.o_fields
            let mutable out: [any] = []
            let mutable i = 0
            while i < src.length() {
                out.push(stage1_interp_builtins_unwrap_host(state, src[i]))
                i += 1
            }
            return out
        }
        if obj.o_kind == STAGE1_INTERP_KIND_MAP then {
            let src = obj.o_fields
            let mutable m: {any: any} = {}
            let mutable i = 0
            while i + 1 < src.length() {
                m[stage1_interp_builtins_unwrap_host(state, src[i])] = stage1_interp_builtins_unwrap_host(state, src[i + 1])
                i += 2
            }
            return m
        }
        if obj.o_kind == STAGE1_INTERP_KIND_TUPLE then {
            let src = obj.o_fields
            let mutable out: [any] = []
            let mutable i = 0
            while i < src.length() {
                out.push(stage1_interp_builtins_unwrap_host(state, src[i]))
                i += 1
            }
            let n = out.length()
            if n == 2 then { return (out[0], out[1])  }
            if n == 3 then { return (out[0], out[1], out[2])  }
            if n == 4 then { return (out[0], out[1], out[2], out[3])  }
            if n == 5 then { return (out[0], out[1], out[2], out[3], out[4])  }
            if n == 6 then { return (out[0], out[1], out[2], out[3], out[4], out[5])  }
            if n == 7 then { return (out[0], out[1], out[2], out[3], out[4], out[5], out[6])  }
            return out
        }
        return none
    }
    return v
}

// ---------------------------------------------------------------- host builtin forwarders

function stage1_interp_builtins_host_binary_f32_bits_from_double(a0: any) -> any {
    let r: any = _runtime_binary_f32_bits_from_double(a0)
    return r
}
function stage1_interp_builtins_host_binary_f32_from_bits(a0: any) -> any {
    let r: any = _runtime_binary_f32_from_bits(a0)
    return r
}
function stage1_interp_builtins_host_binary_f64_bits_from_double(a0: any) -> any {
    let r: any = _runtime_binary_f64_bits_from_double(a0)
    return r
}
function stage1_interp_builtins_host_binary_f64_from_bits(a0: any) -> any {
    let r: any = _runtime_binary_f64_from_bits(a0)
    return r
}
function stage1_interp_builtins_host_bits_add_width(a0: any, a1: any, a2: any) -> any {
    let r: any = _runtime_bits_add_width(a0, a1, a2)
    return r
}
function stage1_interp_builtins_host_bits_bit_ceil(a0: any) -> any {
    let r: any = _runtime_bits_bit_ceil(a0)
    return r
}
function stage1_interp_builtins_host_bits_bit_floor(a0: any) -> any {
    let r: any = _runtime_bits_bit_floor(a0)
    return r
}
function stage1_interp_builtins_host_bits_bit_width(a0: any) -> any {
    let r: any = _runtime_bits_bit_width(a0)
    return r
}
function stage1_interp_builtins_host_bits_bit_width_width(a0: any, a1: any) -> any {
    let r: any = _runtime_bits_bit_width_width(a0, a1)
    return r
}
function stage1_interp_builtins_host_bits_count_ones(a0: any) -> any {
    let r: any = _runtime_bits_count_ones(a0)
    return r
}
function stage1_interp_builtins_host_bits_count_ones_width(a0: any, a1: any) -> any {
    let r: any = _runtime_bits_count_ones_width(a0, a1)
    return r
}
function stage1_interp_builtins_host_bits_div_width(a0: any, a1: any, a2: any) -> any {
    let r: any = _runtime_bits_div_width(a0, a1, a2)
    return r
}
function stage1_interp_builtins_host_bits_first_leading_one(a0: any) -> any {
    let r: any = _runtime_bits_first_leading_one(a0)
    return r
}
function stage1_interp_builtins_host_bits_first_leading_zero(a0: any) -> any {
    let r: any = _runtime_bits_first_leading_zero(a0)
    return r
}
function stage1_interp_builtins_host_bits_first_trailing_one(a0: any) -> any {
    let r: any = _runtime_bits_first_trailing_one(a0)
    return r
}
function stage1_interp_builtins_host_bits_first_trailing_zero(a0: any) -> any {
    let r: any = _runtime_bits_first_trailing_zero(a0)
    return r
}
function stage1_interp_builtins_host_bits_has_single_bit(a0: any) -> any {
    let r: any = _runtime_bits_has_single_bit(a0)
    return r
}
function stage1_interp_builtins_host_bits_leading_ones(a0: any) -> any {
    let r: any = _runtime_bits_leading_ones(a0)
    return r
}
function stage1_interp_builtins_host_bits_leading_zeros(a0: any) -> any {
    let r: any = _runtime_bits_leading_zeros(a0)
    return r
}
function stage1_interp_builtins_host_bits_leading_zeros_width(a0: any, a1: any) -> any {
    let r: any = _runtime_bits_leading_zeros_width(a0, a1)
    return r
}
function stage1_interp_builtins_host_bits_mul_width(a0: any, a1: any, a2: any) -> any {
    let r: any = _runtime_bits_mul_width(a0, a1, a2)
    return r
}
function stage1_interp_builtins_host_bits_reverse_bits(a0: any) -> any {
    let r: any = _runtime_bits_reverse_bits(a0)
    return r
}
function stage1_interp_builtins_host_bits_reverse_bytes(a0: any) -> any {
    let r: any = _runtime_bits_reverse_bytes(a0)
    return r
}
function stage1_interp_builtins_host_bits_rotate_left(a0: any, a1: any) -> any {
    let r: any = _runtime_bits_rotate_left(a0, a1)
    return r
}
function stage1_interp_builtins_host_bits_rotate_right(a0: any, a1: any) -> any {
    let r: any = _runtime_bits_rotate_right(a0, a1)
    return r
}
function stage1_interp_builtins_host_bits_sub_width(a0: any, a1: any, a2: any) -> any {
    let r: any = _runtime_bits_sub_width(a0, a1, a2)
    return r
}
function stage1_interp_builtins_host_bits_trailing_ones(a0: any) -> any {
    let r: any = _runtime_bits_trailing_ones(a0)
    return r
}
function stage1_interp_builtins_host_bits_trailing_zeros(a0: any) -> any {
    let r: any = _runtime_bits_trailing_zeros(a0)
    return r
}
function stage1_interp_builtins_host_bits_trailing_zeros_width(a0: any, a1: any) -> any {
    let r: any = _runtime_bits_trailing_zeros_width(a0, a1)
    return r
}
function stage1_interp_builtins_host_builder_capacity(a0: any) -> any {
    let r: any = _runtime_builder_capacity(a0)
    return r
}
function stage1_interp_builtins_host_builder_reserve(a0: any, a1: any) -> any {
    let r: any = _runtime_builder_reserve(a0, a1)
    return r
}
function stage1_interp_builtins_host_channel_add_receive_offer(a0: any) -> any {
    let r: any = _runtime_channel_add_receive_offer(a0)
    return r
}
function stage1_interp_builtins_host_channel_can_receive(a0: any) -> any {
    let r: any = _runtime_channel_can_receive(a0)
    return r
}
function stage1_interp_builtins_host_channel_can_send(a0: any) -> any {
    let r: any = _runtime_channel_can_send(a0)
    return r
}
function stage1_interp_builtins_host_channel_remove_receive_offer(a0: any) -> any {
    let r: any = _runtime_channel_remove_receive_offer(a0)
    return r
}
function stage1_interp_builtins_host_fs_absolute(a0: any) -> any {
    let r: any = _runtime_fs_absolute(a0)
    return r
}
function stage1_interp_builtins_host_fs_canonicalize(a0: any) -> any {
    let r: any = _runtime_fs_canonicalize(a0)
    return r
}
function stage1_interp_builtins_host_fs_chmod(a0: any, a1: any) -> any {
    let r: any = _runtime_fs_chmod(a0, a1)
    return r
}
function stage1_interp_builtins_host_fs_create_directories(a0: any) -> any {
    let r: any = _runtime_fs_create_directories(a0)
    return r
}
function stage1_interp_builtins_host_fs_create_directory(a0: any) -> any {
    let r: any = _runtime_fs_create_directory(a0)
    return r
}
function stage1_interp_builtins_host_fs_exists(a0: any) -> any {
    let r: any = _runtime_fs_exists(a0)
    return r
}
function stage1_interp_builtins_host_fs_hard_link(a0: any, a1: any) -> any {
    let r: any = _runtime_fs_hard_link(a0, a1)
    return r
}
function stage1_interp_builtins_host_fs_list_directory(a0: any) -> any {
    let r: any = _runtime_fs_list_directory(a0)
    return r
}
function stage1_interp_builtins_host_fs_lstat(a0: any) -> any {
    let r: any = _runtime_fs_lstat(a0)
    return r
}
function stage1_interp_builtins_host_fs_metadata(a0: any) -> any {
    let r: any = _runtime_fs_metadata(a0)
    return r
}
function stage1_interp_builtins_host_fs_open(a0: any, a1: any) -> any {
    let r: any = _runtime_fs_open(a0, a1)
    return r
}
function stage1_interp_builtins_host_fs_read_all(a0: any) -> any {
    let r: any = _runtime_fs_read_all(a0)
    return r
}
function stage1_interp_builtins_host_fs_readlink(a0: any) -> any {
    let r: any = _runtime_fs_readlink(a0)
    return r
}
function stage1_interp_builtins_host_fs_remove_directory(a0: any) -> any {
    let r: any = _runtime_fs_remove_directory(a0)
    return r
}
function stage1_interp_builtins_host_fs_remove_file(a0: any) -> any {
    let r: any = _runtime_fs_remove_file(a0)
    return r
}
function stage1_interp_builtins_host_fs_rename(a0: any, a1: any) -> any {
    let r: any = _runtime_fs_rename(a0, a1)
    return r
}
function stage1_interp_builtins_host_fs_symlink(a0: any, a1: any) -> any {
    let r: any = _runtime_fs_symlink(a0, a1)
    return r
}
function stage1_interp_builtins_host_fs_temp_directory() -> any {
    let r: any = _runtime_fs_temp_directory()
    return r
}
function stage1_interp_builtins_host_fs_truncate(a0: any, a1: any) -> any {
    let r: any = _runtime_fs_truncate(a0, a1)
    return r
}
function stage1_interp_builtins_host_fs_utime(a0: any, a1: any, a2: any) -> any {
    let r: any = _runtime_fs_utime(a0, a1, a2)
    return r
}
function stage1_interp_builtins_host_fs_write_all(a0: any, a1: any, a2: any) -> any {
    let r: any = _runtime_fs_write_all(a0, a1, a2)
    return r
}
function stage1_interp_builtins_host_gc_collect() -> any {
    let r: any = _runtime_gc_collect()
    return r
}
function stage1_interp_builtins_host_gc_pause_durations() -> any {
    let r: any = _runtime_gc_pause_durations()
    return r
}
function stage1_interp_builtins_host_gc_pause_ends() -> any {
    let r: any = _runtime_gc_pause_ends()
    return r
}
function stage1_interp_builtins_host_gc_set_memory_limit(a0: any) -> any {
    let r: any = _runtime_gc_set_memory_limit(a0)
    return r
}
function stage1_interp_builtins_host_gc_set_percent(a0: any) -> any {
    let r: any = _runtime_gc_set_percent(a0)
    return r
}
function stage1_interp_builtins_host_gc_stats() -> any {
    let r: any = _runtime_gc_stats()
    return r
}
function stage1_interp_builtins_host_io_clear_error(a0: any) -> any {
    let r: any = _runtime_io_clear_error(a0)
    return r
}
function stage1_interp_builtins_host_io_close(a0: any) -> any {
    let r: any = _runtime_io_close(a0)
    return r
}
function stage1_interp_builtins_host_io_eof(a0: any) -> any {
    let r: any = _runtime_io_eof(a0)
    return r
}
function stage1_interp_builtins_host_io_error(a0: any) -> any {
    let r: any = _runtime_io_error(a0)
    return r
}
function stage1_interp_builtins_host_io_fd(a0: any) -> any {
    let r: any = _runtime_io_fd(a0)
    return r
}
function stage1_interp_builtins_host_io_flush(a0: any) -> any {
    let r: any = _runtime_io_flush(a0)
    return r
}
function stage1_interp_builtins_host_io_from_fd(a0: any) -> any {
    let r: any = _runtime_io_from_fd(a0)
    return r
}
function stage1_interp_builtins_host_io_is_closed(a0: any) -> any {
    let r: any = _runtime_io_is_closed(a0)
    return r
}
function stage1_interp_builtins_host_io_read(a0: any, a1: any) -> any {
    let r: any = _runtime_io_read(a0, a1)
    return r
}
function stage1_interp_builtins_host_io_read_line(a0: any) -> any {
    let r: any = _runtime_io_read_line(a0)
    return r
}
function stage1_interp_builtins_host_io_seek(a0: any, a1: any, a2: any) -> any {
    let r: any = _runtime_io_seek(a0, a1, a2)
    return r
}
function stage1_interp_builtins_host_io_stderr() -> any {
    let r: any = _runtime_io_stderr()
    return r
}
function stage1_interp_builtins_host_io_stdin() -> any {
    let r: any = _runtime_io_stdin()
    return r
}
function stage1_interp_builtins_host_io_stdout() -> any {
    let r: any = _runtime_io_stdout()
    return r
}
function stage1_interp_builtins_host_io_tell(a0: any) -> any {
    let r: any = _runtime_io_tell(a0)
    return r
}
function stage1_interp_builtins_host_io_ungetc(a0: any, a1: any) -> any {
    let r: any = _runtime_io_ungetc(a0, a1)
    return r
}
function stage1_interp_builtins_host_io_write(a0: any, a1: any) -> any {
    let r: any = _runtime_io_write(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_acosh(a0: any) -> any {
    let r: any = _runtime_math_acosh(a0)
    return r
}
function stage1_interp_builtins_host_math_acospi(a0: any) -> any {
    let r: any = _runtime_math_acospi(a0)
    return r
}
function stage1_interp_builtins_host_math_add(a0: any, a1: any) -> any {
    let r: any = _runtime_math_add(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_asinh(a0: any) -> any {
    let r: any = _runtime_math_asinh(a0)
    return r
}
function stage1_interp_builtins_host_math_asinpi(a0: any) -> any {
    let r: any = _runtime_math_asinpi(a0)
    return r
}
function stage1_interp_builtins_host_math_atan2pi(a0: any, a1: any) -> any {
    let r: any = _runtime_math_atan2pi(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_atanh(a0: any) -> any {
    let r: any = _runtime_math_atanh(a0)
    return r
}
function stage1_interp_builtins_host_math_atanpi(a0: any) -> any {
    let r: any = _runtime_math_atanpi(a0)
    return r
}
function stage1_interp_builtins_host_math_canonicalize(a0: any) -> any {
    let r: any = _runtime_math_canonicalize(a0)
    return r
}
function stage1_interp_builtins_host_math_cbrt(a0: any) -> any {
    let r: any = _runtime_math_cbrt(a0)
    return r
}
function stage1_interp_builtins_host_math_compoundn(a0: any, a1: any) -> any {
    let r: any = _runtime_math_compoundn(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_copysign(a0: any, a1: any) -> any {
    let r: any = _runtime_math_copysign(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_cosh(a0: any) -> any {
    let r: any = _runtime_math_cosh(a0)
    return r
}
function stage1_interp_builtins_host_math_cospi(a0: any) -> any {
    let r: any = _runtime_math_cospi(a0)
    return r
}
function stage1_interp_builtins_host_math_div(a0: any, a1: any) -> any {
    let r: any = _runtime_math_div(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_erf(a0: any) -> any {
    let r: any = _runtime_math_erf(a0)
    return r
}
function stage1_interp_builtins_host_math_erfc(a0: any) -> any {
    let r: any = _runtime_math_erfc(a0)
    return r
}
function stage1_interp_builtins_host_math_exp10(a0: any) -> any {
    let r: any = _runtime_math_exp10(a0)
    return r
}
function stage1_interp_builtins_host_math_exp10m1(a0: any) -> any {
    let r: any = _runtime_math_exp10m1(a0)
    return r
}
function stage1_interp_builtins_host_math_exp2(a0: any) -> any {
    let r: any = _runtime_math_exp2(a0)
    return r
}
function stage1_interp_builtins_host_math_exp2m1(a0: any) -> any {
    let r: any = _runtime_math_exp2m1(a0)
    return r
}
function stage1_interp_builtins_host_math_expm1(a0: any) -> any {
    let r: any = _runtime_math_expm1(a0)
    return r
}
function stage1_interp_builtins_host_math_fdim(a0: any, a1: any) -> any {
    let r: any = _runtime_math_fdim(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_fma(a0: any, a1: any, a2: any) -> any {
    let r: any = _runtime_math_fma(a0, a1, a2)
    return r
}
function stage1_interp_builtins_host_math_fmod(a0: any, a1: any) -> any {
    let r: any = _runtime_math_fmod(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_fpclassify(a0: any) -> any {
    let r: any = _runtime_math_fpclassify(a0)
    return r
}
function stage1_interp_builtins_host_math_frexp_exp(a0: any) -> any {
    let r: any = _runtime_math_frexp_exp(a0)
    return r
}
function stage1_interp_builtins_host_math_frexp_frac(a0: any) -> any {
    let r: any = _runtime_math_frexp_frac(a0)
    return r
}
function stage1_interp_builtins_host_math_ilogb(a0: any) -> any {
    let r: any = _runtime_math_ilogb(a0)
    return r
}
function stage1_interp_builtins_host_math_inf(a0: any) -> any {
    let r: any = _runtime_math_inf(a0)
    return r
}
function stage1_interp_builtins_host_math_is_normal(a0: any) -> any {
    let r: any = _runtime_math_is_normal(a0)
    return r
}
function stage1_interp_builtins_host_math_is_signaling(a0: any) -> any {
    let r: any = _runtime_math_is_signaling(a0)
    return r
}
function stage1_interp_builtins_host_math_ldexp(a0: any, a1: any) -> any {
    let r: any = _runtime_math_ldexp(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_lgamma(a0: any) -> any {
    let r: any = _runtime_math_lgamma(a0)
    return r
}
function stage1_interp_builtins_host_math_llogb(a0: any) -> any {
    let r: any = _runtime_math_llogb(a0)
    return r
}
function stage1_interp_builtins_host_math_llquantexp(a0: any) -> any {
    let r: any = _runtime_math_llquantexp(a0)
    return r
}
function stage1_interp_builtins_host_math_llrint(a0: any) -> any {
    let r: any = _runtime_math_llrint(a0)
    return r
}
function stage1_interp_builtins_host_math_llround(a0: any) -> any {
    let r: any = _runtime_math_llround(a0)
    return r
}
function stage1_interp_builtins_host_math_log10p1(a0: any) -> any {
    let r: any = _runtime_math_log10p1(a0)
    return r
}
function stage1_interp_builtins_host_math_log1p(a0: any) -> any {
    let r: any = _runtime_math_log1p(a0)
    return r
}
function stage1_interp_builtins_host_math_log2(a0: any) -> any {
    let r: any = _runtime_math_log2(a0)
    return r
}
function stage1_interp_builtins_host_math_log2p1(a0: any) -> any {
    let r: any = _runtime_math_log2p1(a0)
    return r
}
function stage1_interp_builtins_host_math_logb(a0: any) -> any {
    let r: any = _runtime_math_logb(a0)
    return r
}
function stage1_interp_builtins_host_math_logp1(a0: any) -> any {
    let r: any = _runtime_math_logp1(a0)
    return r
}
function stage1_interp_builtins_host_math_lrint(a0: any) -> any {
    let r: any = _runtime_math_lrint(a0)
    return r
}
function stage1_interp_builtins_host_math_lround(a0: any) -> any {
    let r: any = _runtime_math_lround(a0)
    return r
}
function stage1_interp_builtins_host_math_maximum(a0: any, a1: any) -> any {
    let r: any = _runtime_math_maximum(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_maximum_mag(a0: any, a1: any) -> any {
    let r: any = _runtime_math_maximum_mag(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_minimum(a0: any, a1: any) -> any {
    let r: any = _runtime_math_minimum(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_minimum_mag(a0: any, a1: any) -> any {
    let r: any = _runtime_math_minimum_mag(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_modf_frac(a0: any) -> any {
    let r: any = _runtime_math_modf_frac(a0)
    return r
}
function stage1_interp_builtins_host_math_modf_int(a0: any) -> any {
    let r: any = _runtime_math_modf_int(a0)
    return r
}
function stage1_interp_builtins_host_math_mul(a0: any, a1: any) -> any {
    let r: any = _runtime_math_mul(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_nan() -> any {
    let r: any = _runtime_math_nan()
    return r
}
function stage1_interp_builtins_host_math_nearbyint(a0: any) -> any {
    let r: any = _runtime_math_nearbyint(a0)
    return r
}
function stage1_interp_builtins_host_math_nextafter(a0: any, a1: any) -> any {
    let r: any = _runtime_math_nextafter(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_nextdown(a0: any) -> any {
    let r: any = _runtime_math_nextdown(a0)
    return r
}
function stage1_interp_builtins_host_math_nexttoward(a0: any, a1: any) -> any {
    let r: any = _runtime_math_nexttoward(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_nextup(a0: any) -> any {
    let r: any = _runtime_math_nextup(a0)
    return r
}
function stage1_interp_builtins_host_math_pown(a0: any, a1: any) -> any {
    let r: any = _runtime_math_pown(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_powr(a0: any, a1: any) -> any {
    let r: any = _runtime_math_powr(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_quantize(a0: any, a1: any) -> any {
    let r: any = _runtime_math_quantize(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_quantum(a0: any) -> any {
    let r: any = _runtime_math_quantum(a0)
    return r
}
function stage1_interp_builtins_host_math_remainder(a0: any, a1: any) -> any {
    let r: any = _runtime_math_remainder(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_remquo_quo(a0: any, a1: any) -> any {
    let r: any = _runtime_math_remquo_quo(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_remquo_rem(a0: any, a1: any) -> any {
    let r: any = _runtime_math_remquo_rem(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_rint(a0: any) -> any {
    let r: any = _runtime_math_rint(a0)
    return r
}
function stage1_interp_builtins_host_math_rootn(a0: any, a1: any) -> any {
    let r: any = _runtime_math_rootn(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_round_mode(a0: any, a1: any) -> any {
    let r: any = _runtime_math_round_mode(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_roundeven(a0: any) -> any {
    let r: any = _runtime_math_roundeven(a0)
    return r
}
function stage1_interp_builtins_host_math_rsqrt(a0: any) -> any {
    let r: any = _runtime_math_rsqrt(a0)
    return r
}
function stage1_interp_builtins_host_math_samequantum(a0: any, a1: any) -> any {
    let r: any = _runtime_math_samequantum(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_signbit(a0: any) -> any {
    let r: any = _runtime_math_signbit(a0)
    return r
}
function stage1_interp_builtins_host_math_sinh(a0: any) -> any {
    let r: any = _runtime_math_sinh(a0)
    return r
}
function stage1_interp_builtins_host_math_sinpi(a0: any) -> any {
    let r: any = _runtime_math_sinpi(a0)
    return r
}
function stage1_interp_builtins_host_math_sub(a0: any, a1: any) -> any {
    let r: any = _runtime_math_sub(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_tanh(a0: any) -> any {
    let r: any = _runtime_math_tanh(a0)
    return r
}
function stage1_interp_builtins_host_math_tanpi(a0: any) -> any {
    let r: any = _runtime_math_tanpi(a0)
    return r
}
function stage1_interp_builtins_host_math_tgamma(a0: any) -> any {
    let r: any = _runtime_math_tgamma(a0)
    return r
}
function stage1_interp_builtins_host_math_totalorder(a0: any, a1: any) -> any {
    let r: any = _runtime_math_totalorder(a0, a1)
    return r
}
function stage1_interp_builtins_host_math_totalordermag(a0: any, a1: any) -> any {
    let r: any = _runtime_math_totalordermag(a0, a1)
    return r
}
function stage1_interp_builtins_host_os_arguments() -> any {
    let r: any = _runtime_os_arguments()
    return r
}
function stage1_interp_builtins_host_os_change_directory(a0: any) -> any {
    let r: any = _runtime_os_change_directory(a0)
    return r
}
function stage1_interp_builtins_host_os_current_directory() -> any {
    let r: any = _runtime_os_current_directory()
    return r
}
function stage1_interp_builtins_host_os_dlclose(a0: any) -> any {
    let r: any = _runtime_os_dlclose(a0)
    return r
}
function stage1_interp_builtins_host_os_dlopen(a0: any) -> any {
    let r: any = _runtime_os_dlopen(a0)
    return r
}
function stage1_interp_builtins_host_os_dlsym(a0: any, a1: any) -> any {
    let r: any = _runtime_os_dlsym(a0, a1)
    return r
}
function stage1_interp_builtins_host_os_effective_group_id() -> any {
    let r: any = _runtime_os_effective_group_id()
    return r
}
function stage1_interp_builtins_host_os_effective_user_id() -> any {
    let r: any = _runtime_os_effective_user_id()
    return r
}
function stage1_interp_builtins_host_os_environ() -> any {
    let r: any = _runtime_os_environ()
    return r
}
function stage1_interp_builtins_host_os_environment(a0: any) -> any {
    let r: any = _runtime_os_environment(a0)
    return r
}
function stage1_interp_builtins_host_os_executable_path() -> any {
    let r: any = _runtime_os_executable_path()
    return r
}
function stage1_interp_builtins_host_os_exit(a0: any) -> any {
    let r: any = _runtime_os_exit(a0)
    return r
}
function stage1_interp_builtins_host_os_group_id() -> any {
    let r: any = _runtime_os_group_id()
    return r
}
function stage1_interp_builtins_host_os_groups() -> any {
    let r: any = _runtime_os_groups()
    return r
}
function stage1_interp_builtins_host_os_home_directory() -> any {
    let r: any = _runtime_os_home_directory()
    return r
}
function stage1_interp_builtins_host_os_hostname() -> any {
    let r: any = _runtime_os_hostname()
    return r
}
function stage1_interp_builtins_host_os_page_size() -> any {
    let r: any = _runtime_os_page_size()
    return r
}
function stage1_interp_builtins_host_os_parent_process_id() -> any {
    let r: any = _runtime_os_parent_process_id()
    return r
}
function stage1_interp_builtins_host_os_platform_info() -> any {
    let r: any = _runtime_os_platform_info()
    return r
}
function stage1_interp_builtins_host_os_process_id() -> any {
    let r: any = _runtime_os_process_id()
    return r
}
function stage1_interp_builtins_host_os_program_name() -> any {
    let r: any = _runtime_os_program_name()
    return r
}
function stage1_interp_builtins_host_os_remove_environment(a0: any) -> any {
    let r: any = _runtime_os_remove_environment(a0)
    return r
}
function stage1_interp_builtins_host_os_set_environment(a0: any, a1: any) -> any {
    let r: any = _runtime_os_set_environment(a0, a1)
    return r
}
function stage1_interp_builtins_host_os_user_cache_directory() -> any {
    let r: any = _runtime_os_user_cache_directory()
    return r
}
function stage1_interp_builtins_host_os_user_config_directory() -> any {
    let r: any = _runtime_os_user_config_directory()
    return r
}
function stage1_interp_builtins_host_os_user_id() -> any {
    let r: any = _runtime_os_user_id()
    return r
}
function stage1_interp_builtins_host_process_close_stdin(a0: any) -> any {
    let r: any = _runtime_process_close_stdin(a0)
    return r
}
function stage1_interp_builtins_host_process_destroy(a0: any) -> any {
    let r: any = _runtime_process_destroy(a0)
    return r
}
function stage1_interp_builtins_host_process_group_leader(a0: any) -> any {
    let r: any = _runtime_process_group_leader(a0)
    return r
}
function stage1_interp_builtins_host_process_id(a0: any) -> any {
    let r: any = _runtime_process_id(a0)
    return r
}
function stage1_interp_builtins_host_process_kill(a0: any) -> any {
    let r: any = _runtime_process_kill(a0)
    return r
}
function stage1_interp_builtins_host_process_kill_tree(a0: any) -> any {
    let r: any = _runtime_process_kill_tree(a0)
    return r
}
function stage1_interp_builtins_host_process_read_stderr(a0: any, a1: any) -> any {
    let r: any = _runtime_process_read_stderr(a0, a1)
    return r
}
function stage1_interp_builtins_host_process_read_stdout(a0: any, a1: any) -> any {
    let r: any = _runtime_process_read_stdout(a0, a1)
    return r
}
function stage1_interp_builtins_host_process_run(a0: any, a1: any, a2: any, a3: any) -> any {
    let r: any = _runtime_process_run(a0, a1, a2, a3)
    return r
}
function stage1_interp_builtins_host_process_setpgid(a0: any, a1: any) -> any {
    let r: any = _runtime_process_setpgid(a0, a1)
    return r
}
function stage1_interp_builtins_host_process_shell(a0: any) -> any {
    let r: any = _runtime_process_shell(a0)
    return r
}
function stage1_interp_builtins_host_process_signal_group(a0: any, a1: any) -> any {
    let r: any = _runtime_process_signal_group(a0, a1)
    return r
}
function stage1_interp_builtins_host_process_spawn(a0: any, a1: any, a2: any) -> any {
    let r: any = _runtime_process_spawn(a0, a1, a2)
    return r
}
function stage1_interp_builtins_host_process_spawn_ex(a0: any, a1: any, a2: any, a3: any) -> any {
    let r: any = _runtime_process_spawn_ex(a0, a1, a2, a3)
    return r
}
function stage1_interp_builtins_host_process_try_wait(a0: any) -> any {
    let r: any = _runtime_process_try_wait(a0)
    return r
}
function stage1_interp_builtins_host_process_wait(a0: any) -> any {
    let r: any = _runtime_process_wait(a0)
    return r
}
function stage1_interp_builtins_host_process_write_stdin(a0: any, a1: any) -> any {
    let r: any = _runtime_process_write_stdin(a0, a1)
    return r
}
function stage1_interp_builtins_host_task_group_new() -> any {
    let r: any = _runtime_task_group_new()
    return r
}
function stage1_interp_builtins_host_task_join_all(a0: any) -> any {
    let r: any = _runtime_task_join_all(a0)
    return r
}
function stage1_interp_builtins_host_task_spawn(a0: any, a1: any) -> any {
    let r: any = _runtime_task_spawn(a0, a1)
    return r
}
function stage1_interp_builtins_host_thread_available_parallelism() -> any {
    let r: any = _runtime_thread_available_parallelism()
    return r
}
function stage1_interp_builtins_host_thread_current_id() -> any {
    let r: any = _runtime_thread_current_id()
    return r
}
function stage1_interp_builtins_host_thread_detach(a0: any) -> any {
    let r: any = _runtime_thread_detach(a0)
    return r
}
function stage1_interp_builtins_host_thread_is_finished(a0: any) -> any {
    let r: any = _runtime_thread_is_finished(a0)
    return r
}
function stage1_interp_builtins_host_thread_join(a0: any) -> any {
    let r: any = _runtime_thread_join(a0)
    return r
}
function stage1_interp_builtins_host_thread_spawn(a0: any) -> any {
    let r: any = _runtime_thread_spawn(a0)
    return r
}
function stage1_interp_builtins_host_thread_spawn_with_stack(a0: any, a1: any) -> any {
    let r: any = _runtime_thread_spawn_with_stack(a0, a1)
    return r
}
function stage1_interp_builtins_host_thread_yield() -> any {
    let r: any = _runtime_thread_yield()
    return r
}
function stage1_interp_builtins_host_time_local_parts(a0: any) -> any {
    let r: any = _runtime_time_local_parts(a0)
    return r
}
function stage1_interp_builtins_host_time_monotonic_ns() -> any {
    let r: any = _runtime_time_monotonic_ns()
    return r
}
function stage1_interp_builtins_host_time_sleep_ns(a0: any) -> any {
    let r: any = _runtime_time_sleep_ns(a0)
    return r
}
function stage1_interp_builtins_host_time_utc_parts(a0: any) -> any {
    let r: any = _runtime_time_utc_parts(a0)
    return r
}
function stage1_interp_builtins_host_time_wall_ns() -> any {
    let r: any = _runtime_time_wall_ns()
    return r
}
function stage1_interp_builtins_host_unicode_case_fold_text(a0: any) -> any {
    let r: any = _runtime_unicode_case_fold_text(a0)
    return r
}
function stage1_interp_builtins_host_unicode_category(a0: any) -> any {
    let r: any = _runtime_unicode_category(a0)
    return r
}
function stage1_interp_builtins_host_unicode_is_whitespace(a0: any) -> any {
    let r: any = _runtime_unicode_is_whitespace(a0)
    return r
}
function stage1_interp_builtins_host_unicode_lower_text(a0: any) -> any {
    let r: any = _runtime_unicode_lower_text(a0)
    return r
}
function stage1_interp_builtins_host_unicode_to_lower(a0: any) -> any {
    let r: any = _runtime_unicode_to_lower(a0)
    return r
}
function stage1_interp_builtins_host_unicode_to_upper(a0: any) -> any {
    let r: any = _runtime_unicode_to_upper(a0)
    return r
}
function stage1_interp_builtins_host_unicode_upper_text(a0: any) -> any {
    let r: any = _runtime_unicode_upper_text(a0)
    return r
}
function stage1_interp_builtins_hostf_math_floor(a0: any) -> any {
    let r: any = _runtime_math_floor(a0)
    return r
}
function stage1_interp_builtins_hostf_math_ceil(a0: any) -> any {
    let r: any = _runtime_math_ceil(a0)
    return r
}
function stage1_interp_builtins_hostf_math_round(a0: any) -> any {
    let r: any = _runtime_math_round(a0)
    return r
}
function stage1_interp_builtins_hostf_math_trunc(a0: any) -> any {
    let r: any = _runtime_math_trunc(a0)
    return r
}
function stage1_interp_builtins_hostf_math_pow(a0: any, a1: any) -> any {
    let r: any = _runtime_math_pow(a0, a1)
    return r
}
function stage1_interp_builtins_hostf_math_exp(a0: any) -> any {
    let r: any = _runtime_math_exp(a0)
    return r
}
function stage1_interp_builtins_hostf_math_log(a0: any) -> any {
    let r: any = _runtime_math_log(a0)
    return r
}
function stage1_interp_builtins_hostf_math_log10(a0: any) -> any {
    let r: any = _runtime_math_log10(a0)
    return r
}
function stage1_interp_builtins_hostf_math_sin(a0: any) -> any {
    let r: any = _runtime_math_sin(a0)
    return r
}
function stage1_interp_builtins_hostf_math_cos(a0: any) -> any {
    let r: any = _runtime_math_cos(a0)
    return r
}
function stage1_interp_builtins_hostf_math_tan(a0: any) -> any {
    let r: any = _runtime_math_tan(a0)
    return r
}
function stage1_interp_builtins_hostf_math_asin(a0: any) -> any {
    let r: any = _runtime_math_asin(a0)
    return r
}
function stage1_interp_builtins_hostf_math_acos(a0: any) -> any {
    let r: any = _runtime_math_acos(a0)
    return r
}
function stage1_interp_builtins_hostf_math_atan(a0: any) -> any {
    let r: any = _runtime_math_atan(a0)
    return r
}
function stage1_interp_builtins_hostf_math_atan2(a0: any, a1: any) -> any {
    let r: any = _runtime_math_atan2(a0, a1)
    return r
}
function stage1_interp_builtins_hostf_math_hypot(a0: any, a1: any) -> any {
    let r: any = _runtime_math_hypot(a0, a1)
    return r
}
function stage1_interp_builtins_hostf_math_is_nan(a0: any) -> any {
    let r: any = _runtime_math_is_nan(a0)
    return r
}
function stage1_interp_builtins_hostf_math_is_finite(a0: any) -> any {
    let r: any = _runtime_math_is_finite(a0)
    return r
}
function stage1_interp_builtins_hostf_math_is_infinite(a0: any) -> any {
    let r: any = _runtime_math_is_infinite(a0)
    return r
}
function stage1_interp_builtins_hostf_math_wrapping_add(a0: any, a1: any) -> any {
    let r: any = _runtime_math_wrapping_add(a0, a1)
    return r
}
function stage1_interp_builtins_hostf_math_wrapping_sub(a0: any, a1: any) -> any {
    let r: any = _runtime_math_wrapping_sub(a0, a1)
    return r
}
function stage1_interp_builtins_hostf_math_wrapping_mul(a0: any, a1: any) -> any {
    let r: any = _runtime_math_wrapping_mul(a0, a1)
    return r
}
function stage1_interp_builtins_hostf_math_wrapping_negate(a0: any) -> any {
    let r: any = _runtime_math_wrapping_negate(a0)
    return r
}


// ---------------------------------------------------------------- builder / channel helpers

function stage1_interp_builtins_builder_arg(state: Stage1XrtInterpState, v: any, message: string) -> any {
    if v is InterpRef then {
        let h = (v as InterpRef).h
        if h >= 0 and h < state.st_objs.length() and state.st_objs[h].o_kind == STAGE1_INTERP_KIND_BUILDER then {
            return stage1_interp_heap_builder_of(state, h)
        }
    }
    stage1_interp_heap_panic(message)
    return none
}

function stage1_interp_builtins_channel_arg(state: Stage1XrtInterpState, v: any, message: string) -> integer {
    if v is InterpRef then {
        let h = (v as InterpRef).h
        if h >= 0 and h < state.st_objs.length() and state.st_objs[h].o_kind == STAGE1_INTERP_KIND_CHANNEL then {
            return h
        }
    }
    stage1_interp_heap_panic(message)
    return -1
}

// ---------------------------------------------------------------- bytes fixed-subset builtins

function stage1_interp_builtins_bytes_host(state: Stage1XrtInterpState, v: any, message: string) -> any {
    if v is InterpRef then {
        let h = (v as InterpRef).h
        if h >= 0 and h < state.st_objs.length() and state.st_objs[h].o_kind == STAGE1_INTERP_KIND_BYTES then {
            return state.st_objs[h].o_any
        }
    }
    stage1_interp_heap_panic(message)
    return none
}

function stage1_interp_builtins_do_bytes_new(mutable state: Stage1XrtInterpState, cap_v: any) -> any {
    let cap = stage1_interp_builtins_int_arg(cap_v, "_runtime_bytes_new needs a capacity")
    if cap < 0 or cap > 1073741824 then {
        stage1_interp_heap_panic("byte capacity must be between 0 and 1073741824")
    }
    let host: any = _runtime_bytes_new(cap)
    return stage1_interp_builtins_mk_bytes(state, host)
}

function stage1_interp_builtins_do_bytes_from_string(mutable state: Stage1XrtInterpState, v: any) -> any {
    let s = stage1_interp_builtins_require_string(v, "_runtime_bytes_from_string needs a string")
    let host: any = _runtime_bytes_from_string(s)
    return stage1_interp_builtins_mk_bytes(state, host)
}

function stage1_interp_builtins_do_bytes_to_string(mutable state: Stage1XrtInterpState, v: any) -> any {
    let host = stage1_interp_builtins_bytes_host(state, v, "_runtime_bytes_to_string needs Bytes")
    let r: any = _runtime_bytes_to_string(host)
    if r == none then {
        return none
    }
    return r
}

function stage1_interp_builtins_do_bytes_length(mutable state: Stage1XrtInterpState, v: any) -> any {
    let host = stage1_interp_builtins_bytes_host(state, v, "bytes.length needs Bytes")
    return _runtime_bytes_length(host)
}

function stage1_interp_builtins_do_bytes_copy(mutable state: Stage1XrtInterpState, v: any) -> any {
    let host = stage1_interp_builtins_bytes_host(state, v, "bytes.copy needs Bytes")
    let out: any = _runtime_bytes_copy(host)
    return stage1_interp_builtins_mk_bytes(state, out)
}

function stage1_interp_builtins_do_bytes_clear(mutable state: Stage1XrtInterpState, v: any) -> any {
    let host = stage1_interp_builtins_bytes_host(state, v, "bytes.clear needs Bytes")
    let r: any = _runtime_bytes_clear(host)
    return ()
}

function stage1_interp_builtins_do_bytes_get(mutable state: Stage1XrtInterpState, b: any, idx_v: any) -> any {
    let host = stage1_interp_builtins_bytes_host(state, b, "bytes.get needs Bytes")
    let idx = stage1_interp_builtins_int_arg(idx_v, "byte index must be an integer")
    let n: integer = _runtime_bytes_length(host)
    if idx < 0 or idx >= n then {
        stage1_interp_heap_panic("byte index is out of range")
    }
    let r: any = _runtime_bytes_get(host, idx)
    return r
}

function stage1_interp_builtins_do_bytes_set(mutable state: Stage1XrtInterpState, b: any, idx_v: any, val_v: any) -> any {
    let host = stage1_interp_builtins_bytes_host(state, b, "bytes.set needs Bytes")
    let idx = stage1_interp_builtins_int_arg(idx_v, "byte index must be an integer")
    let value = stage1_interp_builtins_int_arg(val_v, "byte value must be an integer")
    let n: integer = _runtime_bytes_length(host)
    if idx < 0 or idx >= n then {
        stage1_interp_heap_panic("byte index is out of range")
    }
    if value < 0 or value > 255 then {
        stage1_interp_heap_panic("byte value must be between 0 and 255")
    }
    let r: any = _runtime_bytes_set(host, idx, value)
    return ()
}

function stage1_interp_builtins_do_bytes_append_byte(mutable state: Stage1XrtInterpState, b: any, val_v: any) -> any {
    let host = stage1_interp_builtins_bytes_host(state, b, "bytes.append needs Bytes")
    let value = stage1_interp_builtins_int_arg(val_v, "byte value must be an integer")
    if value < 0 or value > 255 then {
        stage1_interp_heap_panic("byte value must be between 0 and 255")
    }
    let r: any = _runtime_bytes_append_byte(host, value)
    return ()
}

function stage1_interp_builtins_do_bytes_append_bytes(mutable state: Stage1XrtInterpState, b: any, other: any) -> any {
    let host = stage1_interp_builtins_bytes_host(state, b, "bytes.append_bytes needs Bytes")
    let other_host = stage1_interp_builtins_bytes_host(state, other, "bytes.append_bytes needs Bytes")
    let r: any = _runtime_bytes_append_bytes(host, other_host)
    return ()
}

function stage1_interp_builtins_do_bytes_append_string(mutable state: Stage1XrtInterpState, b: any, text_v: any) -> any {
    let host = stage1_interp_builtins_bytes_host(state, b, "bytes.append_string needs Bytes")
    let text = stage1_interp_builtins_require_string(text_v, "bytes.append_string needs a string")
    let r: any = _runtime_bytes_append_string(host, text)
    return ()
}

function stage1_interp_builtins_do_bytes_slice(mutable state: Stage1XrtInterpState, b: any, start_v: any, stop_v: any) -> any {
    let host = stage1_interp_builtins_bytes_host(state, b, "bytes.slice needs Bytes")
    let start = stage1_interp_builtins_int_arg(start_v, "slice start must be an integer")
    let stop = stage1_interp_builtins_int_arg(stop_v, "slice end must be an integer")
    let n: integer = _runtime_bytes_length(host)
    if start < 0 or stop < start or stop > n then {
        stage1_interp_heap_panic("byte slice bounds are out of range")
    }
    let out: any = _runtime_bytes_slice(host, start, stop)
    return stage1_interp_builtins_mk_bytes(state, out)
}

// ---------------------------------------------------------------- language builtins

function stage1_interp_builtins_do_print(mutable state: Stage1XrtInterpState, args: [any]) {
    let n = args.length()
    if n == 1 and stage1_interp_format_is_string(args[0]) then {
        let s: string = args[0] as string
        stage1_interp_heap_output_append(state, s)
        stage1_interp_heap_output_append(state, "\n")
        return
    }
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < n {
        if i > 0 then {
            out.append_char(' ')
        }
        out.append(stage1_interp_format_value_to_string(state, args[i]))
        i += 1
    }
    out.append_char('\n')
    stage1_interp_heap_output_append(state, out.to_string())
}

function stage1_interp_builtins_do_write_string(mutable state: Stage1XrtInterpState, v: any) {
    let s = stage1_interp_builtins_require_string(v, "write_string needs a string")
    stage1_interp_heap_output_append(state, s)
}

function stage1_interp_builtins_do_abs(v: any) -> any {
    if v is integer then {
        let i: integer = v as integer
        if i == (-9223372036854775807 - 1) then {
            stage1_interp_heap_panic("abs overflow")
        }
        if i < 0 then { return -i }
        return i
    }
    if v is float then {
        let d: float = v as float
        if d < 0.0 then { return 0.0 - d }
        return d
    }
    stage1_interp_heap_panic("abs needs a number")
    return 0
}

function stage1_interp_builtins_do_sqrt(v: any) -> any {
    if v is float then {
        let d: float = v as float
        let r: float = sqrt(d)
        return r
    }
    stage1_interp_heap_panic("sqrt needs a float")
    return 0.0
}

function stage1_interp_builtins_do_clock_seconds(mutable state: Stage1XrtInterpState) -> any {
    let ns: integer = _runtime_time_monotonic_ns()
    let f: float = (ns as float) / 1000000000.0
    return f
}

function stage1_interp_builtins_do_format_fixed(mutable state: Stage1XrtInterpState, v: any, digits_v: any) -> any {
    let mutable d: float = 0.0
    if v is float then {
        d = v as float
    } else if v is integer then {
        d = (v as integer) as float
    } else {
        stage1_interp_heap_panic("format_fixed needs a number")
    }
    let digits = stage1_interp_builtins_int_arg(digits_v, "format_fixed needs an integer digit count")
    let mutable n = digits
    if n < 0 then { n = 0 }
    if n > 1000 then { n = 1000 }
    let r: any = _runtime_format_fixed(d, n)
    return r
}

function stage1_interp_builtins_do_format_scientific(mutable state: Stage1XrtInterpState, v: any, digits_v: any) -> any {
    let mutable d: float = 0.0
    if v is float then {
        d = v as float
    } else if v is integer then {
        d = (v as integer) as float
    } else {
        stage1_interp_heap_panic("_runtime_format_scientific needs a number")
    }
    let digits = stage1_interp_builtins_int_arg(digits_v, "scientific formatting needs an integer digit count")
    if digits < 0 or digits > 1000 then {
        stage1_interp_heap_panic("digit count must be between 0 and 1000")
    }
    let r: any = _runtime_format_scientific(d, digits)
    return r
}

function stage1_interp_builtins_do_parse_float(mutable state: Stage1XrtInterpState, v: any) -> any {
    let s = stage1_interp_builtins_require_string(v, "_runtime_parse_float needs a string")
    let host: any = _runtime_parse_float(s)
    return stage1_interp_builtins_wrap_host_t2(state, host)
}

function stage1_interp_builtins_do_parse_integer(mutable state: Stage1XrtInterpState, v: any) -> any {
    let s = stage1_interp_builtins_require_string(v, "parse_integer needs a string")
    return stage1_interp_format_parse_integer_builtin(s)
}

function stage1_interp_builtins_do_argument_integer(mutable state: Stage1XrtInterpState, idx_v: any, fallback: any) -> any {
    let idx = stage1_interp_builtins_int_arg(idx_v, "argument_integer needs an integer index")
    if idx >= 0 and idx < state.st_argv.length() then {
        let r = stage1_interp_format_i64_parse_text(state.st_argv[idx])
        let (ok, n) = r
        if ok then {
            return n
        }
    }
    return fallback
}

function stage1_interp_builtins_do_argument_string(mutable state: Stage1XrtInterpState, idx_v: any, fallback: any) -> any {
    let idx = stage1_interp_builtins_int_arg(idx_v, "argument_string needs an integer index")
    if idx >= 0 and idx < state.st_argv.length() then {
        return state.st_argv[idx]
    }
    return fallback
}

function stage1_interp_builtins_do_read_stdin_all(mutable state: Stage1XrtInterpState) -> any {
    // Read stdin through the host runtime: read(1, max) then convert the
    // returned Bytes to a string.  The stage0 runtime has no read_all
    // builtin; emulate with io_read on handle 1 (stdin).
    let r: any = _runtime_io_read(1, 1073741824)
    let (status, payload) = r
    let stt = status as integer
    if stt != 0 then {
        return ""
    }
    let bs: any = _runtime_bytes_to_string(payload)
    if bs == none then {
        return ""
    }
    return bs
}

function stage1_interp_builtins_do_exit(code_v: any) {
    let code = stage1_interp_builtins_int_arg(code_v, "exit_program needs an integer status")
    stage1_interp_heap_exit(code)
}

function stage1_interp_builtins_do_fail(msg_v: any) {
    let msg = stage1_interp_builtins_require_string(msg_v, "runtime failure needs a string message")
    stage1_interp_heap_panic(msg)
}

function stage1_interp_builtins_do_new_builder(mutable state: Stage1XrtInterpState) -> any {
    let sb: any = new_string_builder()
    when stage1_interp_heap_new_builder(state, sb) is {
        Result.ok(value: r) => { return r }
        Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
    }
    return none
}

// strings.pad_left(text, width, pad): runtime x_builtin_pad_left semantics.
function stage1_interp_builtins_do_pad_left(mutable state: Stage1XrtInterpState, text_v: any, width_v: any, pad_v: any) -> any {
    let text = stage1_interp_builtins_require_string(text_v, "strings.pad_left needs a string")
    let pad = stage1_interp_builtins_require_string(pad_v, "strings.pad_left needs a string pad")
    let width = stage1_interp_builtins_int_arg(width_v, "strings.pad_left needs an integer width")
    let tlen = text.length()
    if width <= tlen or pad.length() == 0 then {
        return text
    }
    let mutable out = new_string_builder()
    let padlen = pad.length()
    let mutable missing = width - tlen
    let full = missing / padlen
    let mutable i = 0
    while i < full {
        out.append(pad)
        i += 1
    }
    let rem = missing % padlen
    if rem > 0 then {
        out.append(pad[from 0 until rem])
    }
    out.append(text)
    return out.to_string()
}

// strings.join(list, sep): runtime x_builtin_join semantics.
function stage1_interp_builtins_do_join(mutable state: Stage1XrtInterpState, list_v: any, sep_v: any) -> any {
    if not (list_v is InterpRef) then {
        stage1_interp_heap_panic("strings.join needs a list")
    }
    let h = (list_v as InterpRef).h
    if h < 0 or h >= state.st_objs.length() or state.st_objs[h].o_kind != STAGE1_INTERP_KIND_LIST then {
        stage1_interp_heap_panic("strings.join needs a list")
    }
    let sep = stage1_interp_builtins_require_string(sep_v, "strings.join needs a string separator")
    let items = state.st_objs[h].o_fields
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(sep)
        }
        if items[i] is string then {
            out.append(items[i] as string)
        } else {
            out.append(stage1_interp_format_value_to_string(state, items[i]))
        }
        i += 1
    }
    return out.to_string()
}

// ---------------------------------------------------------------- language dispatch

// Dispatches the fixed builtins emitted by `stage1_lower_lower_builtin`.
// Returns (handled, result).
function stage1_interp_builtins_internal_language(mutable state: Stage1XrtInterpState, name: string, args: [any]) -> (boolean, any) {
    if name == "print" then {
        stage1_interp_builtins_do_print(state, args)
        return (true, ())
    }
    if name == "write_string" then {
        stage1_interp_builtins_do_write_string(state, args[0])
        return (true, ())
    }
    if name == "clock_seconds" then {
        return (true, stage1_interp_builtins_do_clock_seconds(state))
    }
    if name == "format_fixed" or name == "strings.fixed" or name == "_runtime_format_fixed" then {
        return (true, stage1_interp_builtins_do_format_fixed(state, args[0], args[1]))
    }
    if name == "sqrt" then {
        return (true, stage1_interp_builtins_do_sqrt(args[0]))
    }
    if name == "new_string_builder" or name == "StringBuilder" then {
        return (true, stage1_interp_builtins_do_new_builder(state))
    }
    if name == "argument_integer" then {
        return (true, stage1_interp_builtins_do_argument_integer(state, args[0], args[1]))
    }
    if name == "argument_string" then {
        return (true, stage1_interp_builtins_do_argument_string(state, args[0], args[1]))
    }
    if name == "read_stdin_all" then {
        return (true, stage1_interp_builtins_do_read_stdin_all(state))
    }
    if name == "abs" then {
        return (true, stage1_interp_builtins_do_abs(args[0]))
    }
    if name == "parse_integer" then {
        return (true, stage1_interp_builtins_do_parse_integer(state, args[0]))
    }
    if name == "length" or name == "strings.length" then {
        return (true, stage1_interp_format_length_of(state, args[0]))
    }
    if name == "exit_program" then {
        stage1_interp_builtins_do_exit(args[0])
        return (true, ())
    }
    if name == "strings.pad_left" then {
        return (true, stage1_interp_builtins_do_pad_left(state, args[0], args[1], args[2]))
    }
    if name == "strings.join" then {
        return (true, stage1_interp_builtins_do_join(state, args[0], args[1]))
    }
    if name == "_runtime_fail" then {
        stage1_interp_builtins_do_fail(args[0])
        return (true, ())
    }
    if name == "_runtime_parse_float" then {
        return (true, stage1_interp_builtins_do_parse_float(state, args[0]))
    }
    if name == "_runtime_format_scientific" then {
        return (true, stage1_interp_builtins_do_format_scientific(state, args[0], args[1]))
    }
    if name == "_runtime_math_floor" then {
        return (true, stage1_interp_builtins_hostf_math_floor(args[0]))
    }
    if name == "_runtime_math_ceil" then {
        return (true, stage1_interp_builtins_hostf_math_ceil(args[0]))
    }
    if name == "_runtime_math_round" then {
        return (true, stage1_interp_builtins_hostf_math_round(args[0]))
    }
    if name == "_runtime_math_trunc" then {
        return (true, stage1_interp_builtins_hostf_math_trunc(args[0]))
    }
    if name == "_runtime_math_pow" then {
        return (true, stage1_interp_builtins_hostf_math_pow(args[0], args[1]))
    }
    if name == "_runtime_math_exp" then {
        return (true, stage1_interp_builtins_hostf_math_exp(args[0]))
    }
    if name == "_runtime_math_log" then {
        return (true, stage1_interp_builtins_hostf_math_log(args[0]))
    }
    if name == "_runtime_math_log10" then {
        return (true, stage1_interp_builtins_hostf_math_log10(args[0]))
    }
    if name == "_runtime_math_sin" then {
        return (true, stage1_interp_builtins_hostf_math_sin(args[0]))
    }
    if name == "_runtime_math_cos" then {
        return (true, stage1_interp_builtins_hostf_math_cos(args[0]))
    }
    if name == "_runtime_math_tan" then {
        return (true, stage1_interp_builtins_hostf_math_tan(args[0]))
    }
    if name == "_runtime_math_asin" then {
        return (true, stage1_interp_builtins_hostf_math_asin(args[0]))
    }
    if name == "_runtime_math_acos" then {
        return (true, stage1_interp_builtins_hostf_math_acos(args[0]))
    }
    if name == "_runtime_math_atan" then {
        return (true, stage1_interp_builtins_hostf_math_atan(args[0]))
    }
    if name == "_runtime_math_atan2" then {
        return (true, stage1_interp_builtins_hostf_math_atan2(args[0], args[1]))
    }
    if name == "_runtime_math_hypot" then {
        return (true, stage1_interp_builtins_hostf_math_hypot(args[0], args[1]))
    }
    if name == "_runtime_math_is_nan" then {
        return (true, stage1_interp_builtins_hostf_math_is_nan(args[0]))
    }
    if name == "_runtime_math_is_finite" then {
        return (true, stage1_interp_builtins_hostf_math_is_finite(args[0]))
    }
    if name == "_runtime_math_is_infinite" then {
        return (true, stage1_interp_builtins_hostf_math_is_infinite(args[0]))
    }
    if name == "_runtime_math_wrapping_add" then {
        return (true, stage1_interp_builtins_hostf_math_wrapping_add(args[0], args[1]))
    }
    if name == "_runtime_math_wrapping_sub" then {
        return (true, stage1_interp_builtins_hostf_math_wrapping_sub(args[0], args[1]))
    }
    if name == "_runtime_math_wrapping_mul" then {
        return (true, stage1_interp_builtins_hostf_math_wrapping_mul(args[0], args[1]))
    }
    if name == "_runtime_math_wrapping_negate" then {
        return (true, stage1_interp_builtins_hostf_math_wrapping_negate(args[0]))
    }
    if name == "_runtime_bytes_new" then {
        return (true, stage1_interp_builtins_do_bytes_new(state, args[0]))
    }
    if name == "_runtime_bytes_from_string" then {
        return (true, stage1_interp_builtins_do_bytes_from_string(state, args[0]))
    }
    if name == "_runtime_bytes_to_string" then {
        return (true, stage1_interp_builtins_do_bytes_to_string(state, args[0]))
    }
    if name == "_runtime_bytes_length" then {
        return (true, stage1_interp_builtins_do_bytes_length(state, args[0]))
    }
    if name == "_runtime_bytes_copy" then {
        return (true, stage1_interp_builtins_do_bytes_copy(state, args[0]))
    }
    if name == "_runtime_bytes_clear" then {
        return (true, stage1_interp_builtins_do_bytes_clear(state, args[0]))
    }
    if name == "_runtime_bytes_get" then {
        return (true, stage1_interp_builtins_do_bytes_get(state, args[0], args[1]))
    }
    if name == "_runtime_bytes_set" then {
        return (true, stage1_interp_builtins_do_bytes_set(state, args[0], args[1], args[2]))
    }
    if name == "_runtime_bytes_append_byte" then {
        return (true, stage1_interp_builtins_do_bytes_append_byte(state, args[0], args[1]))
    }
    if name == "_runtime_bytes_append_bytes" then {
        return (true, stage1_interp_builtins_do_bytes_append_bytes(state, args[0], args[1]))
    }
    if name == "_runtime_bytes_append_string" then {
        return (true, stage1_interp_builtins_do_bytes_append_string(state, args[0], args[1]))
    }
    if name == "_runtime_bytes_slice" then {
        return (true, stage1_interp_builtins_do_bytes_slice(state, args[0], args[1], args[2]))
    }
    if name == "math_sqrt" then {
        return (true, stage1_interp_builtins_do_sqrt(args[0]))
    }
    if name == "math_abs" then {
        return (true, stage1_interp_builtins_do_abs(args[0]))
    }
    return (false, none)
}

// ---------------------------------------------------------------- host family dispatchers

function stage1_interp_builtins_internal_math(mutable state: Stage1XrtInterpState, name: string, args: [any]) -> (boolean, any) {
    if name == "math_acosh" then { return (true, stage1_interp_builtins_host_math_acosh(args[0])) }
    if name == "math_acospi" then { return (true, stage1_interp_builtins_host_math_acospi(args[0])) }
    if name == "math_add" then { return (true, stage1_interp_builtins_host_math_add(args[0], args[1])) }
    if name == "math_asinh" then { return (true, stage1_interp_builtins_host_math_asinh(args[0])) }
    if name == "math_asinpi" then { return (true, stage1_interp_builtins_host_math_asinpi(args[0])) }
    if name == "math_atan2pi" then { return (true, stage1_interp_builtins_host_math_atan2pi(args[0], args[1])) }
    if name == "math_atanh" then { return (true, stage1_interp_builtins_host_math_atanh(args[0])) }
    if name == "math_atanpi" then { return (true, stage1_interp_builtins_host_math_atanpi(args[0])) }
    if name == "math_canonicalize" then { return (true, stage1_interp_builtins_host_math_canonicalize(args[0])) }
    if name == "math_cbrt" then { return (true, stage1_interp_builtins_host_math_cbrt(args[0])) }
    if name == "math_compoundn" then { return (true, stage1_interp_builtins_host_math_compoundn(args[0], args[1])) }
    if name == "math_copysign" then { return (true, stage1_interp_builtins_host_math_copysign(args[0], args[1])) }
    if name == "math_cosh" then { return (true, stage1_interp_builtins_host_math_cosh(args[0])) }
    if name == "math_cospi" then { return (true, stage1_interp_builtins_host_math_cospi(args[0])) }
    if name == "math_div" then { return (true, stage1_interp_builtins_host_math_div(args[0], args[1])) }
    if name == "math_erf" then { return (true, stage1_interp_builtins_host_math_erf(args[0])) }
    if name == "math_erfc" then { return (true, stage1_interp_builtins_host_math_erfc(args[0])) }
    if name == "math_exp10" then { return (true, stage1_interp_builtins_host_math_exp10(args[0])) }
    if name == "math_exp10m1" then { return (true, stage1_interp_builtins_host_math_exp10m1(args[0])) }
    if name == "math_exp2" then { return (true, stage1_interp_builtins_host_math_exp2(args[0])) }
    if name == "math_exp2m1" then { return (true, stage1_interp_builtins_host_math_exp2m1(args[0])) }
    if name == "math_expm1" then { return (true, stage1_interp_builtins_host_math_expm1(args[0])) }
    if name == "math_fdim" then { return (true, stage1_interp_builtins_host_math_fdim(args[0], args[1])) }
    if name == "math_fma" then { return (true, stage1_interp_builtins_host_math_fma(args[0], args[1], args[2])) }
    if name == "math_fmod" then { return (true, stage1_interp_builtins_host_math_fmod(args[0], args[1])) }
    if name == "math_fpclassify" then { return (true, stage1_interp_builtins_host_math_fpclassify(args[0])) }
    if name == "math_frexp_exp" then { return (true, stage1_interp_builtins_host_math_frexp_exp(args[0])) }
    if name == "math_frexp_frac" then { return (true, stage1_interp_builtins_host_math_frexp_frac(args[0])) }
    if name == "math_ilogb" then { return (true, stage1_interp_builtins_host_math_ilogb(args[0])) }
    if name == "math_inf" then { return (true, stage1_interp_builtins_host_math_inf(args[0])) }
    if name == "math_is_normal" then { return (true, stage1_interp_builtins_host_math_is_normal(args[0])) }
    if name == "math_is_signaling" then { return (true, stage1_interp_builtins_host_math_is_signaling(args[0])) }
    if name == "math_ldexp" then { return (true, stage1_interp_builtins_host_math_ldexp(args[0], args[1])) }
    if name == "math_lgamma" then { return (true, stage1_interp_builtins_host_math_lgamma(args[0])) }
    if name == "math_llogb" then { return (true, stage1_interp_builtins_host_math_llogb(args[0])) }
    if name == "math_llquantexp" then { return (true, stage1_interp_builtins_host_math_llquantexp(args[0])) }
    if name == "math_llrint" then { return (true, stage1_interp_builtins_host_math_llrint(args[0])) }
    if name == "math_llround" then { return (true, stage1_interp_builtins_host_math_llround(args[0])) }
    if name == "math_log10p1" then { return (true, stage1_interp_builtins_host_math_log10p1(args[0])) }
    if name == "math_log1p" then { return (true, stage1_interp_builtins_host_math_log1p(args[0])) }
    if name == "math_log2" then { return (true, stage1_interp_builtins_host_math_log2(args[0])) }
    if name == "math_log2p1" then { return (true, stage1_interp_builtins_host_math_log2p1(args[0])) }
    if name == "math_logb" then { return (true, stage1_interp_builtins_host_math_logb(args[0])) }
    if name == "math_logp1" then { return (true, stage1_interp_builtins_host_math_logp1(args[0])) }
    if name == "math_lrint" then { return (true, stage1_interp_builtins_host_math_lrint(args[0])) }
    if name == "math_lround" then { return (true, stage1_interp_builtins_host_math_lround(args[0])) }
    if name == "math_maximum" then { return (true, stage1_interp_builtins_host_math_maximum(args[0], args[1])) }
    if name == "math_maximum_mag" then { return (true, stage1_interp_builtins_host_math_maximum_mag(args[0], args[1])) }
    if name == "math_minimum" then { return (true, stage1_interp_builtins_host_math_minimum(args[0], args[1])) }
    if name == "math_minimum_mag" then { return (true, stage1_interp_builtins_host_math_minimum_mag(args[0], args[1])) }
    if name == "math_modf_frac" then { return (true, stage1_interp_builtins_host_math_modf_frac(args[0])) }
    if name == "math_modf_int" then { return (true, stage1_interp_builtins_host_math_modf_int(args[0])) }
    if name == "math_mul" then { return (true, stage1_interp_builtins_host_math_mul(args[0], args[1])) }
    if name == "math_nan" then { return (true, stage1_interp_builtins_host_math_nan()) }
    if name == "math_nearbyint" then { return (true, stage1_interp_builtins_host_math_nearbyint(args[0])) }
    if name == "math_nextafter" then { return (true, stage1_interp_builtins_host_math_nextafter(args[0], args[1])) }
    if name == "math_nextdown" then { return (true, stage1_interp_builtins_host_math_nextdown(args[0])) }
    if name == "math_nexttoward" then { return (true, stage1_interp_builtins_host_math_nexttoward(args[0], args[1])) }
    if name == "math_nextup" then { return (true, stage1_interp_builtins_host_math_nextup(args[0])) }
    if name == "math_pown" then { return (true, stage1_interp_builtins_host_math_pown(args[0], args[1])) }
    if name == "math_powr" then { return (true, stage1_interp_builtins_host_math_powr(args[0], args[1])) }
    if name == "math_quantize" then { return (true, stage1_interp_builtins_host_math_quantize(args[0], args[1])) }
    if name == "math_quantum" then { return (true, stage1_interp_builtins_host_math_quantum(args[0])) }
    if name == "math_remainder" then { return (true, stage1_interp_builtins_host_math_remainder(args[0], args[1])) }
    if name == "math_remquo_quo" then { return (true, stage1_interp_builtins_host_math_remquo_quo(args[0], args[1])) }
    if name == "math_remquo_rem" then { return (true, stage1_interp_builtins_host_math_remquo_rem(args[0], args[1])) }
    if name == "math_rint" then { return (true, stage1_interp_builtins_host_math_rint(args[0])) }
    if name == "math_rootn" then { return (true, stage1_interp_builtins_host_math_rootn(args[0], args[1])) }
    if name == "math_round_mode" then { return (true, stage1_interp_builtins_host_math_round_mode(args[0], args[1])) }
    if name == "math_roundeven" then { return (true, stage1_interp_builtins_host_math_roundeven(args[0])) }
    if name == "math_rsqrt" then { return (true, stage1_interp_builtins_host_math_rsqrt(args[0])) }
    if name == "math_samequantum" then { return (true, stage1_interp_builtins_host_math_samequantum(args[0], args[1])) }
    if name == "math_signbit" then { return (true, stage1_interp_builtins_host_math_signbit(args[0])) }
    if name == "math_sinh" then { return (true, stage1_interp_builtins_host_math_sinh(args[0])) }
    if name == "math_sinpi" then { return (true, stage1_interp_builtins_host_math_sinpi(args[0])) }
    if name == "math_sub" then { return (true, stage1_interp_builtins_host_math_sub(args[0], args[1])) }
    if name == "math_tanh" then { return (true, stage1_interp_builtins_host_math_tanh(args[0])) }
    if name == "math_tanpi" then { return (true, stage1_interp_builtins_host_math_tanpi(args[0])) }
    if name == "math_tgamma" then { return (true, stage1_interp_builtins_host_math_tgamma(args[0])) }
    if name == "math_totalorder" then { return (true, stage1_interp_builtins_host_math_totalorder(args[0], args[1])) }
    if name == "math_totalordermag" then { return (true, stage1_interp_builtins_host_math_totalordermag(args[0], args[1])) }
    return (false, none)
}

function stage1_interp_builtins_internal_bits(mutable state: Stage1XrtInterpState, name: string, args: [any]) -> (boolean, any) {
    if name == "bits_add_width" then {
        let r: any = stage1_interp_builtins_host_bits_add_width(args[0], args[1], args[2])
        let (v0, v1) = r
        return (true, stage1_interp_builtins_mk_tuple2(state, v0, v1))
    }
    if name == "bits_bit_ceil" then { return (true, stage1_interp_builtins_host_bits_bit_ceil(args[0])) }
    if name == "bits_bit_floor" then { return (true, stage1_interp_builtins_host_bits_bit_floor(args[0])) }
    if name == "bits_bit_width" then { return (true, stage1_interp_builtins_host_bits_bit_width(args[0])) }
    if name == "bits_bit_width_width" then { return (true, stage1_interp_builtins_host_bits_bit_width_width(args[0], args[1])) }
    if name == "bits_count_ones" then { return (true, stage1_interp_builtins_host_bits_count_ones(args[0])) }
    if name == "bits_count_ones_width" then { return (true, stage1_interp_builtins_host_bits_count_ones_width(args[0], args[1])) }
    if name == "bits_div_width" then {
        let r: any = stage1_interp_builtins_host_bits_div_width(args[0], args[1], args[2])
        let (v0, v1) = r
        return (true, stage1_interp_builtins_mk_tuple2(state, v0, v1))
    }
    if name == "bits_first_leading_one" then { return (true, stage1_interp_builtins_host_bits_first_leading_one(args[0])) }
    if name == "bits_first_leading_zero" then { return (true, stage1_interp_builtins_host_bits_first_leading_zero(args[0])) }
    if name == "bits_first_trailing_one" then { return (true, stage1_interp_builtins_host_bits_first_trailing_one(args[0])) }
    if name == "bits_first_trailing_zero" then { return (true, stage1_interp_builtins_host_bits_first_trailing_zero(args[0])) }
    if name == "bits_has_single_bit" then { return (true, stage1_interp_builtins_host_bits_has_single_bit(args[0])) }
    if name == "bits_leading_ones" then { return (true, stage1_interp_builtins_host_bits_leading_ones(args[0])) }
    if name == "bits_leading_zeros" then { return (true, stage1_interp_builtins_host_bits_leading_zeros(args[0])) }
    if name == "bits_leading_zeros_width" then { return (true, stage1_interp_builtins_host_bits_leading_zeros_width(args[0], args[1])) }
    if name == "bits_mul_width" then {
        let r: any = stage1_interp_builtins_host_bits_mul_width(args[0], args[1], args[2])
        let (v0, v1) = r
        return (true, stage1_interp_builtins_mk_tuple2(state, v0, v1))
    }
    if name == "bits_reverse_bits" then { return (true, stage1_interp_builtins_host_bits_reverse_bits(args[0])) }
    if name == "bits_reverse_bytes" then { return (true, stage1_interp_builtins_host_bits_reverse_bytes(args[0])) }
    if name == "bits_rotate_left" then { return (true, stage1_interp_builtins_host_bits_rotate_left(args[0], args[1])) }
    if name == "bits_rotate_right" then { return (true, stage1_interp_builtins_host_bits_rotate_right(args[0], args[1])) }
    if name == "bits_sub_width" then {
        let r: any = stage1_interp_builtins_host_bits_sub_width(args[0], args[1], args[2])
        let (v0, v1) = r
        return (true, stage1_interp_builtins_mk_tuple2(state, v0, v1))
    }
    if name == "bits_trailing_ones" then { return (true, stage1_interp_builtins_host_bits_trailing_ones(args[0])) }
    if name == "bits_trailing_zeros" then { return (true, stage1_interp_builtins_host_bits_trailing_zeros(args[0])) }
    if name == "bits_trailing_zeros_width" then { return (true, stage1_interp_builtins_host_bits_trailing_zeros_width(args[0], args[1])) }
    return (false, none)
}

function stage1_interp_builtins_internal_binary(mutable state: Stage1XrtInterpState, name: string, args: [any]) -> (boolean, any) {
    if name == "binary_f32_bits_from_double" then { return (true, stage1_interp_builtins_host_binary_f32_bits_from_double(args[0])) }
    if name == "binary_f32_from_bits" then { return (true, stage1_interp_builtins_host_binary_f32_from_bits(args[0])) }
    if name == "binary_f64_bits_from_double" then { return (true, stage1_interp_builtins_host_binary_f64_bits_from_double(args[0])) }
    if name == "binary_f64_from_bits" then { return (true, stage1_interp_builtins_host_binary_f64_from_bits(args[0])) }
    return (false, none)
}

function stage1_interp_builtins_internal_unicode(mutable state: Stage1XrtInterpState, name: string, args: [any]) -> (boolean, any) {
    if name == "unicode_case_fold_text" then { return (true, stage1_interp_builtins_host_unicode_case_fold_text(args[0])) }
    if name == "unicode_category" then { return (true, stage1_interp_builtins_host_unicode_category(args[0])) }
    if name == "unicode_is_whitespace" then { return (true, stage1_interp_builtins_host_unicode_is_whitespace(args[0])) }
    if name == "unicode_lower_text" then { return (true, stage1_interp_builtins_host_unicode_lower_text(args[0])) }
    if name == "unicode_to_lower" then { return (true, stage1_interp_builtins_host_unicode_to_lower(args[0])) }
    if name == "unicode_to_upper" then { return (true, stage1_interp_builtins_host_unicode_to_upper(args[0])) }
    if name == "unicode_upper_text" then { return (true, stage1_interp_builtins_host_unicode_upper_text(args[0])) }
    return (false, none)
}

// io family: interpreter handles are the host runtime's file handles (the
// interpreter delegates io calls directly to the host runtime).
function stage1_interp_builtins_internal_io(mutable state: Stage1XrtInterpState, name: string, args: [any]) -> (boolean, any) {
    if name == "io_stdin" then { return (true, _runtime_io_stdin())  }
    if name == "io_stdout" then { return (true, _runtime_io_stdout())  }
    if name == "io_stderr" then { return (true, _runtime_io_stderr())  }
    if name == "io_read" then {
        let r: any = _runtime_io_read(args[0], args[1])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "io_write" then {
        let b = stage1_interp_builtins_unwrap_host(state, args[1])
        let r: any = _runtime_io_write(args[0], b)
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "io_flush" then {
        let r: any = _runtime_io_flush(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "io_close" then {
        let r: any = _runtime_io_close(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "io_is_closed" then { return (true, _runtime_io_is_closed(args[0]))  }
    if name == "io_read_line" then {
        let r: any = _runtime_io_read_line(args[0])
        let (st, has_line, payload) = r
        let p = stage1_interp_builtins_wrap_host(state, payload)
        return (true, stage1_interp_builtins_mk_tuple3(state, st, has_line, p))
    }
    if name == "io_seek" then {
        let r: any = _runtime_io_seek(args[0], args[1], args[2])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "io_tell" then {
        let r: any = _runtime_io_tell(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "io_eof" then { return (true, _runtime_io_eof(args[0]))  }
    if name == "io_error" then { return (true, _runtime_io_error(args[0]))  }
    if name == "io_clear_error" then {
        let r: any = _runtime_io_clear_error(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "io_ungetc" then {
        let r: any = _runtime_io_ungetc(args[0], args[1])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "io_from_fd" then {
        let r: any = _runtime_io_from_fd(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "io_fd" then {
        let r: any = _runtime_io_fd(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    return (false, none)
}

function stage1_interp_builtins_internal_fs(mutable state: Stage1XrtInterpState, name: string, args: [any]) -> (boolean, any) {
    if name == "fs_exists" then { return (true, _runtime_fs_exists(args[0]))  }
    if name == "fs_temp_directory" then { return (true, _runtime_fs_temp_directory())  }
    if name == "fs_open" then {
        let r: any = _runtime_fs_open(args[0], args[1])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "fs_read_all" then {
        let r: any = _runtime_fs_read_all(args[0])
        let (status, payload) = r
        let p = stage1_interp_builtins_wrap_host(state, payload)
        return (true, stage1_interp_builtins_mk_tuple2(state, status, p))
    }
    if name == "fs_write_all" then {
        let b = stage1_interp_builtins_unwrap_host(state, args[1])
        let r: any = _runtime_fs_write_all(args[0], b, args[2])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "fs_metadata" then {
        let r: any = _runtime_fs_metadata(args[0])
        let (status, payload) = r
        let st = status as integer
        if st == 0 then {
            let (size, is_file, is_dir, mtime) = payload
            let inner = stage1_interp_builtins_mk_tuple4(state, size, is_file, is_dir, mtime)
            return (true, stage1_interp_builtins_mk_tuple2(state, st, inner))
        }
        return (true, stage1_interp_builtins_mk_tuple2(state, st, stage1_interp_builtins_wrap_host(state, payload)))
    }
    if name == "fs_lstat" then {
        let r: any = _runtime_fs_lstat(args[0])
        let (status, payload) = r
        let st = status as integer
        if st == 0 then {
            let (size, is_file, is_dir, mtime, is_symlink) = payload
            let inner = stage1_interp_builtins_mk_tuple5(state, size, is_file, is_dir, mtime, is_symlink)
            return (true, stage1_interp_builtins_mk_tuple2(state, st, inner))
        }
        return (true, stage1_interp_builtins_mk_tuple2(state, st, stage1_interp_builtins_wrap_host(state, payload)))
    }
    if name == "fs_list_directory" then {
        let r: any = _runtime_fs_list_directory(args[0])
        let (status, payload) = r
        let st = status as integer
        if st == 0 then {
            let host_entries: [any] = payload as [any]
            let mutable items: [any] = []
            let mutable i = 0
            while i < host_entries.length() {
                let (nm, is_file, is_dir) = host_entries[i]
                let t = stage1_interp_builtins_mk_tuple3(state, nm, is_file, is_dir)
                items.push(t)
                i += 1
            }
            let lst = stage1_interp_builtins_mk_list(state, items)
            return (true, stage1_interp_builtins_mk_tuple2(state, st, lst))
        }
        return (true, stage1_interp_builtins_mk_tuple2(state, st, stage1_interp_builtins_wrap_host(state, payload)))
    }
    if name == "fs_create_directory" then {
        let r: any = _runtime_fs_create_directory(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "fs_create_directories" then {
        let r: any = _runtime_fs_create_directories(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "fs_remove_file" then {
        let r: any = _runtime_fs_remove_file(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "fs_remove_directory" then {
        let r: any = _runtime_fs_remove_directory(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "fs_rename" then {
        let r: any = _runtime_fs_rename(args[0], args[1])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "fs_absolute" then {
        let r: any = _runtime_fs_absolute(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "fs_canonicalize" then {
        let r: any = _runtime_fs_canonicalize(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "fs_chmod" then {
        let r: any = _runtime_fs_chmod(args[0], args[1])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "fs_utime" then {
        let r: any = _runtime_fs_utime(args[0], args[1], args[2])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "fs_truncate" then {
        let r: any = _runtime_fs_truncate(args[0], args[1])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "fs_symlink" then {
        let r: any = _runtime_fs_symlink(args[0], args[1])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "fs_readlink" then {
        let r: any = _runtime_fs_readlink(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "fs_hard_link" then {
        let r: any = _runtime_fs_hard_link(args[0], args[1])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    return (false, none)
}

function stage1_interp_builtins_internal_os(mutable state: Stage1XrtInterpState, name: string, args: [any]) -> (boolean, any) {
    if name == "os_program_name" then { return (true, _runtime_os_program_name())  }
    if name == "os_arguments" then {
        let host: any = _runtime_os_arguments()
        return (true, stage1_interp_builtins_wrap_host(state, host))
    }
    if name == "os_environment" then {
        let r: any = _runtime_os_environment(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "os_set_environment" then {
        let r: any = _runtime_os_set_environment(args[0], args[1])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "os_remove_environment" then {
        let r: any = _runtime_os_remove_environment(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "os_current_directory" then {
        let r: any = _runtime_os_current_directory()
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "os_change_directory" then {
        let r: any = _runtime_os_change_directory(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "os_home_directory" then {
        let r: any = _runtime_os_home_directory()
        let (found, value) = r
        return (true, stage1_interp_builtins_mk_tuple2(state, found, value))
    }
    if name == "os_executable_path" then {
        let r: any = _runtime_os_executable_path()
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "os_process_id" then { return (true, _runtime_os_process_id())  }
    if name == "os_parent_process_id" then { return (true, _runtime_os_parent_process_id())  }
    if name == "os_page_size" then { return (true, _runtime_os_page_size())  }
    if name == "os_platform_info" then {
        let r: any = _runtime_os_platform_info()
        return (true, stage1_interp_builtins_wrap_host_t5(state, r))
    }
    if name == "os_exit" then {
        stage1_interp_heap_exit(args[0] as integer)
        return (true, ())
    }
    if name == "os_hostname" then {
        let r: any = _runtime_os_hostname()
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "os_user_cache_directory" then {
        let r: any = _runtime_os_user_cache_directory()
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "os_user_config_directory" then {
        let r: any = _runtime_os_user_config_directory()
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "os_environ" then {
        let r: any = _runtime_os_environ()
        let (st, payload) = r
        let p = stage1_interp_builtins_wrap_host(state, payload)
        return (true, stage1_interp_builtins_mk_tuple2(state, st, p))
    }
    if name == "os_groups" then {
        let r: any = _runtime_os_groups()
        return (true, stage1_interp_builtins_wrap_host(state, r))
    }
    if name == "os_user_id" then { return (true, _runtime_os_user_id())  }
    if name == "os_effective_user_id" then { return (true, _runtime_os_effective_user_id())  }
    if name == "os_group_id" then { return (true, _runtime_os_group_id())  }
    if name == "os_effective_group_id" then { return (true, _runtime_os_effective_group_id())  }
    return (false, none)
}

function stage1_interp_builtins_internal_time(mutable state: Stage1XrtInterpState, name: string, args: [any]) -> (boolean, any) {
    if name == "time_monotonic_ns" then { return (true, _runtime_time_monotonic_ns())  }
    if name == "time_wall_ns" then { return (true, _runtime_time_wall_ns())  }
    if name == "time_sleep_ns" then {
        let r: any = _runtime_time_sleep_ns(args[0])
        return (true, ())
    }
    if name == "time_utc_parts" then {
        let r: any = _runtime_time_utc_parts(args[0])
        return (true, stage1_interp_builtins_wrap_host_t7(state, r))
    }
    if name == "time_local_parts" then {
        let r: any = _runtime_time_local_parts(args[0])
        return (true, stage1_interp_builtins_wrap_host_t7(state, r))
    }
    return (false, none)
}

function stage1_interp_builtins_internal_thread(mutable state: Stage1XrtInterpState, name: string, args: [any]) -> (boolean, any) {
    if name == "thread_available_parallelism" then { return (true, _runtime_thread_available_parallelism())  }
    if name == "thread_current_id" then { return (true, _runtime_thread_current_id())  }
    if name == "thread_yield" then {
        let r: any = _runtime_thread_yield()
        return (true, ())
    }
    if name == "thread_spawn" or name == "thread_spawn_with_stack" or name == "thread_join" or name == "thread_is_finished" or name == "thread_detach" then {
        stage1_interp_heap_panic("interpreter: threads are not supported by the single-threaded pure-X interpreter")
        return (true, none)
    }
    return (false, none)
}

function stage1_interp_builtins_internal_gc(mutable state: Stage1XrtInterpState, name: string, args: [any]) -> (boolean, any) {
    if name == "gc_stats" then {
        let host: any = _runtime_gc_stats()
        return (true, stage1_interp_builtins_wrap_host(state, host))
    }
    if name == "gc_pause_durations" then {
        let host: any = _runtime_gc_pause_durations()
        return (true, stage1_interp_builtins_wrap_host(state, host))
    }
    if name == "gc_pause_ends" then {
        let host: any = _runtime_gc_pause_ends()
        return (true, stage1_interp_builtins_wrap_host(state, host))
    }
    if name == "gc_collect" then {
        let ok = stage1_interp_heap_collect(state, true)
        return (true, ())
    }
    if name == "gc_set_percent" then {
        let old = state.st_gc_percent
        state.st_gc_percent = args[0] as integer
        return (true, old)
    }
    if name == "gc_set_memory_limit" then {
        let old = state.st_gc_memory_limit
        let value = args[0] as integer
        if value <= 0 then {
            state.st_gc_memory_limit = 0
        } else {
            state.st_gc_memory_limit = value
        }
        return (true, old)
    }
    return (false, none)
}

function stage1_interp_builtins_internal_builder(mutable state: Stage1XrtInterpState, name: string, args: [any]) -> (boolean, any) {
    if name == "builder_capacity" then {
        let sb = stage1_interp_builtins_builder_arg(state, args[0], "_runtime_builder_capacity needs a StringBuilder")
        return (true, _runtime_builder_capacity(sb))
    }
    if name == "builder_reserve" then {
        let sb = stage1_interp_builtins_builder_arg(state, args[0], "_runtime_builder_reserve needs a StringBuilder")
        let extra = stage1_interp_builtins_int_arg(args[1], "_runtime_builder_reserve extra")
        if extra < 0 then {
            stage1_interp_heap_panic("StringBuilder.reserve: capacity must not be negative")
        }
        let r: any = _runtime_builder_reserve(sb, extra)
        return (true, ())
    }
    return (false, none)
}

function stage1_interp_builtins_internal_channel(mutable state: Stage1XrtInterpState, name: string, args: [any]) -> (boolean, any) {
    if name == "channel_can_receive" then {
        let h = stage1_interp_builtins_channel_arg(state, args[0], "channel readiness check needs a channel")
        return (true, state.st_objs[h].o_aux != 0)
    }
    if name == "channel_can_send" then {
        let h = stage1_interp_builtins_channel_arg(state, args[0], "channel readiness check needs a channel")
        return (true, false)
    }
    if name == "channel_add_receive_offer" then {
        let h = stage1_interp_builtins_channel_arg(state, args[0], "channel readiness selection needs a channel")
        return (true, ())
    }
    if name == "channel_remove_receive_offer" then {
        let h = stage1_interp_builtins_channel_arg(state, args[0], "channel readiness selection needs a channel")
        return (true, ())
    }
    if name == "wait_channel_change" then {
        return (true, ())
    }
    return (false, none)
}

function stage1_interp_builtins_internal_task(mutable state: Stage1XrtInterpState, name: string, args: [any]) -> (boolean, any) {
    if name == "task_group_new" then {
        when stage1_interp_heap_new_taskgroup(state) is {
            Result.ok(value: r) => { return (true, r) }
            Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
        }
        return (true, none)
    }
    if name == "task_spawn" then {
        stage1_interp_heap_panic("interpreter: concurrent task spawn is not supported by the single-threaded pure-X interpreter")
        return (true, none)
    }
    if name == "task_join_all" then {
        return (true, ())
    }
    return (false, none)
}

function stage1_interp_builtins_internal_process(mutable state: Stage1XrtInterpState, name: string, args: [any]) -> (boolean, any) {
    if name == "process_run" then {
        let prog = stage1_interp_builtins_require_string(args[0], "process.run needs a string program")
        let arg_list = stage1_interp_builtins_unwrap_host(state, args[1])
        let stdin_b = stage1_interp_builtins_unwrap_host(state, args[2])
        let cwd = stage1_interp_builtins_require_string(args[3], "process.run needs a string working directory")
        let r: any = _runtime_process_run(prog, arg_list, stdin_b, cwd)
        let (status, payload) = r
        let stt = status as integer
        if stt == 0 then {
            let (kind, code, out_b, err_b) = payload
            let ob = stage1_interp_builtins_mk_bytes(state, out_b)
            let eb = stage1_interp_builtins_mk_bytes(state, err_b)
            let inner = stage1_interp_builtins_mk_tuple4(state, kind, code, ob, eb)
            return (true, stage1_interp_builtins_mk_tuple2(state, stt, inner))
        }
        return (true, stage1_interp_builtins_mk_tuple2(state, stt, stage1_interp_builtins_wrap_host(state, payload)))
    }
    if name == "process_shell" then {
        let r: any = _runtime_process_shell(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "process_spawn" then {
        let arg_list = stage1_interp_builtins_unwrap_host(state, args[1])
        let r: any = _runtime_process_spawn(args[0], arg_list, args[2])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "process_spawn_ex" then {
        let arg_list = stage1_interp_builtins_unwrap_host(state, args[1])
        let r: any = _runtime_process_spawn_ex(args[0], arg_list, args[2], args[3])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "process_id" then {
        let r: any = _runtime_process_id(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "process_read_stdout" then {
        let r: any = _runtime_process_read_stdout(args[0], args[1])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "process_read_stderr" then {
        let r: any = _runtime_process_read_stderr(args[0], args[1])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "process_write_stdin" then {
        let b = stage1_interp_builtins_unwrap_host(state, args[1])
        let r: any = _runtime_process_write_stdin(args[0], b)
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "process_close_stdin" then {
        let r: any = _runtime_process_close_stdin(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "process_wait" then {
        let r: any = _runtime_process_wait(args[0])
        let (status, payload) = r
        let stt = status as integer
        if stt == 0 then {
            let (kind, code) = payload
            let inner = stage1_interp_builtins_mk_tuple2(state, kind, code)
            return (true, stage1_interp_builtins_mk_tuple2(state, stt, inner))
        }
        return (true, stage1_interp_builtins_mk_tuple2(state, stt, stage1_interp_builtins_wrap_host(state, payload)))
    }
    if name == "process_try_wait" then {
        let r: any = _runtime_process_try_wait(args[0])
        let (status, payload) = r
        let stt = status as integer
        if stt == 0 then {
            let (finished, kind, code) = payload
            let inner = stage1_interp_builtins_mk_tuple3(state, finished, kind, code)
            return (true, stage1_interp_builtins_mk_tuple2(state, stt, inner))
        }
        return (true, stage1_interp_builtins_mk_tuple2(state, stt, stage1_interp_builtins_wrap_host(state, payload)))
    }
    if name == "process_kill" then {
        let r: any = _runtime_process_kill(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "process_kill_tree" then {
        let r: any = _runtime_process_kill_tree(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "process_group_leader" then {
        let r: any = _runtime_process_group_leader(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "process_signal_group" then {
        let r: any = _runtime_process_signal_group(args[0], args[1])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "process_setpgid" then {
        let r: any = _runtime_process_setpgid(args[0], args[1])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    if name == "process_destroy" then {
        let r: any = _runtime_process_destroy(args[0])
        return (true, stage1_interp_builtins_wrap_host_t2(state, r))
    }
    return (false, none)
}

// ---------------------------------------------------------------- public builtin dispatch

function stage1_interp_builtins_builtin(mutable state: Stage1XrtInterpState, name: string, args: [any]) -> any {
    if name == "string" then {
        return stage1_interp_format_value_to_string_val(state, args[0])
    }
    let lang = stage1_interp_builtins_internal_language(state, name, args)
    let (handled, result) = lang
    if handled then {
        return result
    }
    if name.length() > 9 and name[from 0 until 9] == "_runtime_" then {
        let short = name[from 9 until name.length()]
        if short.length() > 5 and short[from 0 until 5] == "math_" then {
            let r = stage1_interp_builtins_internal_math(state, short, args)
            let (h, v) = r
            if h then { return v  }
        }
        if short.length() > 5 and short[from 0 until 5] == "bits_" then {
            let r = stage1_interp_builtins_internal_bits(state, short, args)
            let (h, v) = r
            if h then { return v  }
        }
        if short.length() > 7 and short[from 0 until 7] == "binary_" then {
            let r = stage1_interp_builtins_internal_binary(state, short, args)
            let (h, v) = r
            if h then { return v  }
        }
        if short.length() > 8 and short[from 0 until 8] == "unicode_" then {
            let r = stage1_interp_builtins_internal_unicode(state, short, args)
            let (h, v) = r
            if h then { return v  }
        }
        if short.length() > 3 and short[from 0 until 3] == "io_" then {
            let r = stage1_interp_builtins_internal_io(state, short, args)
            let (h, v) = r
            if h then { return v  }
        }
        if short.length() > 3 and short[from 0 until 3] == "fs_" then {
            let r = stage1_interp_builtins_internal_fs(state, short, args)
            let (h, v) = r
            if h then { return v  }
        }
        if short.length() > 3 and short[from 0 until 3] == "os_" then {
            let r = stage1_interp_builtins_internal_os(state, short, args)
            let (h, v) = r
            if h then { return v  }
        }
        if short.length() > 5 and short[from 0 until 5] == "time_" then {
            let r = stage1_interp_builtins_internal_time(state, short, args)
            let (h, v) = r
            if h then { return v  }
        }
        if short.length() > 7 and short[from 0 until 7] == "process_" then {
            let r = stage1_interp_builtins_internal_process(state, short, args)
            let (h, v) = r
            if h then { return v  }
        }
        if short.length() > 7 and short[from 0 until 7] == "builder_" then {
            let r = stage1_interp_builtins_internal_builder(state, short, args)
            let (h, v) = r
            if h then { return v  }
        }
        if short.length() > 8 and short[from 0 until 8] == "channel_" then {
            let r = stage1_interp_builtins_internal_channel(state, short, args)
            let (h, v) = r
            if h then { return v  }
        }
        if short.length() > 5 and short[from 0 until 5] == "task_" then {
            let r = stage1_interp_builtins_internal_task(state, short, args)
            let (h, v) = r
            if h then { return v  }
        }
        if short.length() > 7 and short[from 0 until 7] == "thread_" then {
            let r = stage1_interp_builtins_internal_thread(state, short, args)
            let (h, v) = r
            if h then { return v  }
        }
        if short.length() > 3 and short[from 0 until 3] == "gc_" then {
            let r = stage1_interp_builtins_internal_gc(state, short, args)
            let (h, v) = r
            if h then { return v  }
        }
    }
    stage1_interp_heap_panic("interpreter: unsupported builtin `" + name + "`")
    return none
}

// ---------------------------------------------------------------- method dispatch

function stage1_interp_builtins_method(mutable state: Stage1XrtInterpState, receiver: any, name: string, args: [any]) -> any {
    let nargs = args.length()
    if name == "length" then {
        if nargs != 0 then {
            stage1_interp_heap_panic("length() takes no arguments")
        }
        return stage1_interp_format_length_of(state, receiver)
    }
    if name == "to_string" then {
        if nargs != 0 then {
            stage1_interp_heap_panic("to_string() takes no arguments")
        }
        if receiver is string then {
            return receiver
        }
        if receiver is InterpRef then {
            let obj = stage1_interp_heap_obj_at(state, (receiver as InterpRef).h)
            if obj.o_kind == STAGE1_INTERP_KIND_BUILDER then {
                let sb: any = obj.o_any
                let text: string = sb.to_string()
                return text
            }
        }
        return stage1_interp_format_value_to_string_val(state, receiver)
    }
    if name == "push" then {
        if nargs != 1 then {
            stage1_interp_heap_panic("push takes one argument")
        }
        if not (receiver is InterpRef) then {
            stage1_interp_heap_panic("push is available on lists")
        }
        let h = (receiver as InterpRef).h
        if h < 0 or h >= state.st_objs.length() or state.st_objs[h].o_kind != STAGE1_INTERP_KIND_LIST then {
            stage1_interp_heap_panic("push is available on lists")
        }
        stage1_interp_heap_list_push(state, h, args[0])
        return ()
    }
    if name == "pop" then {
        if nargs != 0 then {
            stage1_interp_heap_panic("pop takes no arguments")
        }
        if not (receiver is InterpRef) then {
            stage1_interp_heap_panic("pop is available on lists")
        }
        let h = (receiver as InterpRef).h
        if h < 0 or h >= state.st_objs.length() or state.st_objs[h].o_kind != STAGE1_INTERP_KIND_LIST then {
            stage1_interp_heap_panic("pop is available on lists")
        }
        return stage1_interp_heap_list_pop(state, h)
    }
    if name == "clear" then {
        if nargs != 0 then {
            stage1_interp_heap_panic("clear takes no arguments")
        }
        if receiver is InterpRef then {
            let h = (receiver as InterpRef).h
            if h >= 0 and h < state.st_objs.length() then {
                let kind = state.st_objs[h].o_kind
                if kind == STAGE1_INTERP_KIND_LIST then {
                    stage1_interp_heap_edge_clear_all(state, h)
                    let mutable xs = state.st_objs[h].o_fields
                    xs.clear()
                    return ()
                }
                if kind == STAGE1_INTERP_KIND_MAP then {
                    stage1_interp_heap_map_clear(state, h)
                    return ()
                }
                if kind == STAGE1_INTERP_KIND_BUILDER then {
                    let mutable sb: any = state.st_objs[h].o_any
                    sb.clear()
                    return ()
                }
            }
        }
        stage1_interp_heap_panic("clear needs a list, map, or string builder")
        return ()
    }
    if name == "contains" then {
        if nargs != 1 then {
            stage1_interp_heap_panic("contains takes one argument")
        }
        return stage1_interp_format_contains_op(state, args[0], receiver)
    }
    if name == "append" then {
        if nargs != 1 then {
            stage1_interp_heap_panic("append takes one argument")
        }
        let mutable sb = stage1_interp_builtins_builder_arg(state, receiver, "append is available on string builders")
        if args[0] is string then {
            let s: string = args[0] as string
            sb.append(s)
            return ()
        }
        let sv = stage1_interp_format_value_to_string_val(state, args[0])
        sb.append(sv)
        return ()
    }
    if name == "append_integer" then {
        if nargs != 1 then {
            stage1_interp_heap_panic("append_integer takes one argument")
        }
        let mutable sb = stage1_interp_builtins_builder_arg(state, receiver, "append_integer is available on string builders")
        let v = stage1_interp_builtins_int_arg(args[0], "append_integer needs an integer")
        sb.append_integer(v)
        return ()
    }
    if name == "append_char" then {
        if nargs != 1 then {
            stage1_interp_heap_panic("append_char takes one argument")
        }
        let mutable sb = stage1_interp_builtins_builder_arg(state, receiver, "append_char is available on string builders")
        let mutable cp = 0
        if args[0] is character then {
            cp = (args[0] as character) as integer
        } else if args[0] is integer then {
            let iv: integer = args[0] as integer
            if iv < 0 or iv > 1114111 then {
                stage1_interp_heap_panic("append_char needs a character")
            }
            cp = iv
        } else {
            stage1_interp_heap_panic("append_char needs a character")
        }
        let ch: character = cp as character
        sb.append_char(ch)
        return ()
    }
    if name == "append_byte" then {
        if nargs != 1 then {
            stage1_interp_heap_panic("append_byte takes one argument")
        }
        let mutable sb = stage1_interp_builtins_builder_arg(state, receiver, "append_byte is available on string builders")
        let iv = stage1_interp_builtins_int_arg(args[0], "append_byte needs an integer")
        if iv < 0 or iv > 255 then {
            stage1_interp_heap_panic("append_byte needs a value between 0 and 255")
        }
        sb.append_byte(iv)
        return ()
    }
    if name == "keys" then {
        if nargs != 0 then {
            stage1_interp_heap_panic("keys takes no arguments")
        }
        if not (receiver is InterpRef) then {
            stage1_interp_heap_panic("keys is available on maps")
        }
        let h = (receiver as InterpRef).h
        if h < 0 or h >= state.st_objs.length() or state.st_objs[h].o_kind != STAGE1_INTERP_KIND_MAP then {
            stage1_interp_heap_panic("keys is available on maps")
        }
        when stage1_interp_heap_map_keys(state, h) is {
            Result.ok(value: r) => { return r }
            Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
        }
        return none
    }
    if name == "values" then {
        if nargs != 0 then {
            stage1_interp_heap_panic("values takes no arguments")
        }
        if not (receiver is InterpRef) then {
            stage1_interp_heap_panic("values is available on maps")
        }
        let h = (receiver as InterpRef).h
        if h < 0 or h >= state.st_objs.length() or state.st_objs[h].o_kind != STAGE1_INTERP_KIND_MAP then {
            stage1_interp_heap_panic("values is available on maps")
        }
        when stage1_interp_heap_map_values(state, h) is {
            Result.ok(value: r) => { return r }
            Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
        }
        return none
    }
    if name == "send" then {
        if nargs != 1 then {
            stage1_interp_heap_panic("channel send takes one value")
        }
        let h = stage1_interp_builtins_channel_arg(state, receiver, "channel `.send` needs a channel")
        if state.st_objs[h].o_aux != 0 then {
            stage1_interp_heap_panic("interpreter: channel send would block (single-threaded interpreter)")
        }
        state.st_objs[h].o_fields[0] = args[0]
        let mutable t = -1
        if args[0] is InterpRef then { t = (args[0] as InterpRef).h }
        stage1_interp_heap_edge_set(state, h, 0, args[0])
        state.st_objs[h].o_aux = 1
        state.st_objs[h].o_any = args[0]
        return ()
    }
    if name == "receive" then {
        if nargs != 0 then {
            stage1_interp_heap_panic("channel receive takes no arguments")
        }
        let h = stage1_interp_builtins_channel_arg(state, receiver, "channel `.receive` needs a channel")
        if state.st_objs[h].o_aux == 0 then {
            stage1_interp_heap_panic("interpreter: channel receive would block (single-threaded interpreter)")
        }
        let v = state.st_objs[h].o_fields[0]
        stage1_interp_heap_edge_set(state, h, 0, none)
        state.st_objs[h].o_fields[0] = none
        state.st_objs[h].o_aux = 0
        state.st_objs[h].o_any = none
        return v
    }
    stage1_interp_heap_panic("unknown method for this value")
    return none
}
