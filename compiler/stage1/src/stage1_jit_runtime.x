// X stage1 self-hosting compiler: runtime trampoline service for the pure-X
// x86_64 JIT (module stage1_jit_runtime).
//
// The JIT emits native x86-64 machine code (stage1_x64_asm) for control flow,
// integer scalar operations, recursion and direct calls.  String formatting,
// heap/list/map/record/closure bookkeeping and printing are implemented here
// in compiled X host code and exposed to JIT code through a genuine C-ABI
// function pointer obtained from `_runtime_ffi_callback` (the host runtime's
// callback thunk).  JIT code calls this pointer with the normal Win64 calling
// convention and a small (op, a1, a2, a3) dispatch protocol.
//
// Value representation: raw scalar integers/floats/bools/chars are passed as
// signed integer values; heap objects are tagged handles
// `1099511627776 + object_index` into the callback's object table.  The tag
// stays inside the host runtime's signed 48-bit small-integer range so FFI
// callback returns preserve handles exactly.

module stage1_jit_runtime

import errors

constant JIT_RT_HANDLE_TAG: integer = 1099511627776
constant JIT_RT_HANDLE_LIMIT: integer = 8796093022208

record Stage1JitRtObj {
    jo_kind: integer,
    jo_str: string,
    jo_vals: [integer],
    jo_keys: [integer],
    jo_chunks: [string],
    jo_meta: integer,
}

function stage1_jit_rt_obj_new(kind: integer, meta: integer) -> Stage1JitRtObj {
    let vals: [integer] = []
    let keys: [integer] = []
    let chunks: [string] = []
    return Stage1JitRtObj(
        jo_kind: kind,
        jo_str: "",
        jo_vals: vals,
        jo_keys: keys,
        jo_chunks: chunks,
        jo_meta: meta)
}

function stage1_jit_rt_is_handle(v: integer) -> boolean {
    return v >= JIT_RT_HANDLE_TAG and v < JIT_RT_HANDLE_LIMIT
}

function stage1_jit_rt_index(v: integer) -> integer {
    return v - JIT_RT_HANDLE_TAG
}

function stage1_jit_rt_add(mutable objs: [Stage1JitRtObj], obj: Stage1JitRtObj) -> integer {
    let id = objs.length()
    objs.push(obj)
    return JIT_RT_HANDLE_TAG + id
}

function stage1_jit_rt_add_string(mutable objs: [Stage1JitRtObj], s: string) -> integer {
    let o = Stage1JitRtObj(
        jo_kind: 1,
        jo_str: s,
        jo_vals: [],
        jo_keys: [],
        jo_chunks: [],
        jo_meta: 0)
    return stage1_jit_rt_add(objs, o)
}

function stage1_jit_rt_obj(objs: [Stage1JitRtObj], v: integer) -> Stage1JitRtObj {
    return objs[stage1_jit_rt_index(v)]
}

function stage1_jit_rt_is_kind(objs: [Stage1JitRtObj], v: integer, kind: integer) -> boolean {
    if not stage1_jit_rt_is_handle(v) then {
        return false
    }
    let o = stage1_jit_rt_obj(objs, v)
    return o.jo_kind == kind
}

function stage1_jit_rt_string_value(objs: [Stage1JitRtObj], v: integer) -> string {
    if stage1_jit_rt_is_kind(objs, v, 1) then {
        return stage1_jit_rt_obj(objs, v).jo_str
    }
    if stage1_jit_rt_is_kind(objs, v, 8) then {
        let o = stage1_jit_rt_obj(objs, v)
        let mutable sb = new_string_builder()
        let mutable i = 0
        while i < o.jo_chunks.length() {
            sb.append(o.jo_chunks[i])
            i += 1
        }
        return sb.to_string()
    }
    return ""
}

function stage1_jit_rt_char_string(cp: integer) -> string {
    let mutable sb = new_string_builder()
    let ch = cp as character
    sb.append_char(ch)
    return sb.to_string()
}

function stage1_jit_rt_value_string(objs: [Stage1JitRtObj], v: integer) -> string {
    if stage1_jit_rt_is_handle(v) then {
        return stage1_jit_rt_string_value(objs, v)
    }
    return string(v)
}

function stage1_jit_rt_val_eq(objs: [Stage1JitRtObj], a: integer, b: integer) -> boolean {
    if stage1_jit_rt_is_kind(objs, a, 1) and stage1_jit_rt_is_kind(objs, b, 1) then {
        return stage1_jit_rt_obj(objs, a).jo_str == stage1_jit_rt_obj(objs, b).jo_str
    }
    return a == b
}

function stage1_jit_rt_val_cmp(objs: [Stage1JitRtObj], a: integer, b: integer) -> integer {
    if stage1_jit_rt_is_kind(objs, a, 1) and stage1_jit_rt_is_kind(objs, b, 1) then {
        let sa = stage1_jit_rt_obj(objs, a).jo_str
        let sb = stage1_jit_rt_obj(objs, b).jo_str
        if sa < sb then { return 0 - 1 }
        if sa > sb then { return 1 }
        return 0
    }
    if a < b then { return 0 - 1 }
    if a > b then { return 1 }
    return 0
}

function stage1_jit_rt_map_get(objs: [Stage1JitRtObj], h: integer, key: integer) -> integer {
    let o = stage1_jit_rt_obj(objs, h)
    let mutable i = 0
    while i < o.jo_keys.length() {
        if stage1_jit_rt_val_eq(objs, o.jo_keys[i], key) then {
            return o.jo_vals[i]
        }
        i += 1
    }
    return 0
}

function stage1_jit_rt_map_set(objs: [Stage1JitRtObj], h: integer, key: integer, val: integer) {
    let o = stage1_jit_rt_obj(objs, h)
    let mutable keys = o.jo_keys
    let mutable vals = o.jo_vals
    let mutable i = 0
    while i < keys.length() {
        if stage1_jit_rt_val_eq(objs, keys[i], key) then {
            vals[i] = val
            return
        }
        i += 1
    }
    keys.push(key)
    vals.push(val)
}

function stage1_jit_rt_iter_state(objs: [Stage1JitRtObj], h: integer) -> [integer] {
    return stage1_jit_rt_obj(objs, h).jo_vals
}

function stage1_jit_rt_iter_new(mutable objs: [Stage1JitRtObj], src: integer) -> integer {
    let o = stage1_jit_rt_obj_new(9, 0)
    let mutable vals = o.jo_vals
    vals.push(src)
    vals.push(0)
    vals.push(0)
    vals.push(0)
    let kind = stage1_jit_rt_obj(objs, src).jo_kind
    vals.push(kind)
    return stage1_jit_rt_add(objs, o)
}

function stage1_jit_rt_iter_step(objs: [Stage1JitRtObj], h: integer) -> integer {
    let o = stage1_jit_rt_obj(objs, h)
    let mutable vals = o.jo_vals
    let src = vals[0]
    let idx = vals[1]
    let kind = vals[4]
    let so = stage1_jit_rt_obj(objs, src)
    if kind == 2 then {
        let n = so.jo_vals.length()
        if idx >= n then { return 0 }
        vals[2] = idx
        vals[3] = so.jo_vals[idx]
        vals[1] = idx + 1
        return 1
    }
    if kind == 3 then {
        let n = so.jo_keys.length()
        if idx >= n then { return 0 }
        vals[2] = so.jo_keys[idx]
        vals[3] = so.jo_vals[idx]
        vals[1] = idx + 1
        return 1
    }
    if kind == 10 then {
        let start = so.jo_vals[0]
        let stop = so.jo_vals[1]
        let inclusive = so.jo_vals[2]
        let cur = start + idx
        if inclusive then {
            if cur > stop then { return 0 }
        } else {
            if cur >= stop then { return 0 }
        }
        vals[2] = idx
        vals[3] = cur
        vals[1] = idx + 1
        return 1
    }
    return 0
}

function stage1_jit_rt_apply(
    mutable objs: [Stage1JitRtObj],
    op: integer,
    a1: integer,
    a2: integer,
    a3: integer) -> integer {
    if op == 1 then {
        return stage1_jit_rt_add_string(objs, "__const__")
    }
    if op == 2 then {
        let n = a2
        let mutable o = stage1_jit_rt_obj_new(a1, a3)
        let mutable vals = o.jo_vals
        let mutable i = 0
        while i < n {
            vals.push(0)
            i += 1
        }
        return stage1_jit_rt_add(objs, o)
    }
    if op == 3 then {
        let o = stage1_jit_rt_obj(objs, a1)
        if a2 >= 0 and a2 < o.jo_vals.length() then {
            return o.jo_vals[a2]
        }
        return 0
    }
    if op == 4 then {
        let o = stage1_jit_rt_obj(objs, a1)
        let mutable vals = o.jo_vals
        while vals.length() <= a2 {
            vals.push(0)
        }
        vals[a2] = a3
        return a3
    }
    if op == 5 then {
        let o = stage1_jit_rt_obj(objs, a1)
        let mutable vals = o.jo_vals
        vals.push(a2)
        return a2
    }
    if op == 6 then {
        let o = stage1_jit_rt_obj(objs, a1)
        let mutable vals = o.jo_vals
        if vals.length() == 0 then { return 0 }
        let r = vals[vals.length() - 1]
        vals.pop()
        return r
    }
    if op == 7 then {
        let o = stage1_jit_rt_obj(objs, a1)
        if o.jo_kind == 1 then {
            return o.jo_str.length()
        }
        if o.jo_kind == 3 then {
            return o.jo_keys.length()
        }
        return o.jo_vals.length()
    }
    if op == 8 then {
        if stage1_jit_rt_is_kind(objs, a1, 1) then {
            let s = stage1_jit_rt_obj(objs, a1).jo_str
            if a2 < 0 or a2 >= s.length() then { return 0 }
            let ch = s[a2]
            return ch as integer
        }
        if stage1_jit_rt_is_kind(objs, a1, 3) then {
            return stage1_jit_rt_map_get(objs, a1, a2)
        }
        let o = stage1_jit_rt_obj(objs, a1)
        if a2 >= 0 and a2 < o.jo_vals.length() then {
            return o.jo_vals[a2]
        }
        return 0
    }
    if op == 9 then {
        if stage1_jit_rt_is_kind(objs, a1, 3) then {
            stage1_jit_rt_map_set(objs, a1, a2, a3)
            return a3
        }
        let o = stage1_jit_rt_obj(objs, a1)
        let mutable vals = o.jo_vals
        while vals.length() <= a2 {
            vals.push(0)
        }
        vals[a2] = a3
        return a3
    }
    if op == 10 then {
        if stage1_jit_rt_is_kind(objs, a2, 3) then {
            let o = stage1_jit_rt_obj(objs, a2)
            let mutable i = 0
            while i < o.jo_keys.length() {
                if stage1_jit_rt_val_eq(objs, o.jo_keys[i], a1) then { return 1 }
                i += 1
            }
            return 0
        }
        if stage1_jit_rt_is_kind(objs, a2, 1) then {
            let s = stage1_jit_rt_obj(objs, a2).jo_str
            if stage1_jit_rt_is_kind(objs, a1, 1) then {
                let sub = stage1_jit_rt_obj(objs, a1).jo_str
                if sub.length() == 0 then { return 1 }
                let mutable i = 0
                while i + sub.length() <= s.length() {
                    if s[from i until i + sub.length()] == sub then { return 1 }
                    i += 1
                }
            }
            return 0
        }
        let o = stage1_jit_rt_obj(objs, a2)
        let mutable i = 0
        while i < o.jo_vals.length() {
            if stage1_jit_rt_val_eq(objs, o.jo_vals[i], a1) then { return 1 }
            i += 1
        }
        return 0
    }
    if op == 11 then {
        if stage1_jit_rt_is_kind(objs, a1, 1) and stage1_jit_rt_is_kind(objs, a2, 1) then {
            let sa = stage1_jit_rt_obj(objs, a1).jo_str
            let sb = stage1_jit_rt_obj(objs, a2).jo_str
            return stage1_jit_rt_add_string(objs, sa + sb)
        }
        return a1 + a2
    }
    if op == 12 then {
        let sa = stage1_jit_rt_string_value(objs, a1)
        let sb = stage1_jit_rt_string_value(objs, a2)
        return stage1_jit_rt_add_string(objs, sa + sb)
    }
    if op == 13 then {
        let c = stage1_jit_rt_val_cmp(objs, a1, a2)
        if a3 == 0 then { if c == 0 then { return 1 } else { return 0 } }
        if a3 == 1 then { if c != 0 then { return 1 } else { return 0 } }
        if a3 == 2 then { if c < 0 then { return 1 } else { return 0 } }
        if a3 == 3 then { if c <= 0 then { return 1 } else { return 0 } }
        if a3 == 4 then { if c > 0 then { return 1 } else { return 0 } }
        if c >= 0 then { return 1 } else { return 0 }
    }
    if op == 14 then {
        return stage1_jit_rt_add_string(objs, string(a1))
    }
    if op == 15 then {
        if a1 != 0 then {
            return stage1_jit_rt_add_string(objs, "true")
        }
        return stage1_jit_rt_add_string(objs, "false")
    }
    if op == 16 then {
        return stage1_jit_rt_add_string(objs, stage1_jit_rt_char_string(a1))
    }
    if op == 17 then {
        let f: float = _runtime_binary_f64_from_bits(a1)
        return stage1_jit_rt_add_string(objs, string(f))
    }
    if op == 18 then {
        if stage1_jit_rt_is_handle(a1) then {
            if stage1_jit_rt_is_kind(objs, a1, 1) then { return a1 }
            return stage1_jit_rt_add_string(objs, stage1_jit_rt_string_value(objs, a1))
        }
        return stage1_jit_rt_add_string(objs, string(a1))
    }
    if op == 19 then {
        print(stage1_jit_rt_value_string(objs, a1))
        return 0
    }
    if op == 20 then {
        write_string(stage1_jit_rt_value_string(objs, a1))
        return 0
    }
    if op == 21 then {
        let kind = a2 & 3
        let start = ((a2 >> 2) & 1073741823) - 1
        let stop = ((a2 >> 33) & 1073741823) - 1
        if stage1_jit_rt_is_kind(objs, a1, 1) then {
            let s = stage1_jit_rt_obj(objs, a1).jo_str
            let len = s.length()
            let mutable st = start
            let mutable en = stop
            if st < 0 then { st = 0 }
            if kind == 0 then {
                en = len
            } else if kind == 2 then {
                en = stop + 1
            }
            if en > len then { en = len }
            if st < 0 then { st = 0 }
            if en < st then { en = st }
            return stage1_jit_rt_add_string(objs, s[from st until en])
        }
        let o = stage1_jit_rt_obj(objs, a1)
        let len = o.jo_vals.length()
        let mutable st = start
        let mutable en = stop
        if st < 0 then { st = 0 }
        if kind == 0 then { en = len }
        if kind == 2 then { en = stop + 1 }
        if en > len then { en = len }
        if en < st then { en = st }
        let mutable r = stage1_jit_rt_obj_new(2, 0)
        let mutable rvals = r.jo_vals
        let mutable i = st
        while i < en {
            rvals.push(o.jo_vals[i])
            i += 1
        }
        return stage1_jit_rt_add(objs, r)
    }
    if op == 22 then {
        let o = stage1_jit_rt_obj_new(8, 0)
        return stage1_jit_rt_add(objs, o)
    }
    if op == 23 then {
        let o = stage1_jit_rt_obj(objs, a1)
        let mutable chunks = o.jo_chunks
        if a3 == 1 then {
            chunks.push(string(a2))
        } else if a3 == 2 then {
            chunks.push(stage1_jit_rt_char_string(a2))
        } else if a3 == 3 then {
            chunks.push(stage1_jit_rt_char_string(a2))
        } else {
            chunks.push(stage1_jit_rt_value_string(objs, a2))
        }
        return 0
    }
    if op == 24 then {
        let o = stage1_jit_rt_obj(objs, a1)
        let mutable chunks = o.jo_chunks
        chunks.clear()
        return 0
    }
    if op == 25 then {
        if stage1_jit_rt_is_handle(a1) then {
            return stage1_jit_rt_add_string(objs, stage1_jit_rt_string_value(objs, a1))
        }
        return stage1_jit_rt_add_string(objs, string(a1))
    }
    if op == 26 then {
        return stage1_jit_rt_iter_new(objs, a1)
    }
    if op == 27 then {
        return stage1_jit_rt_iter_step(objs, a1)
    }
    if op == 28 then {
        let vals = stage1_jit_rt_iter_state(objs, a1)
        return vals[2]
    }
    if op == 29 then {
        let vals = stage1_jit_rt_iter_state(objs, a1)
        return vals[3]
    }
    if op == 30 then {
        stage1_jit_rt_map_set(objs, a1, a2, a3)
        return 0
    }
    if op == 31 then {
        if stage1_jit_rt_is_handle(a1) then {
            let o = stage1_jit_rt_obj(objs, a1)
            if o.jo_meta == a2 then { return 1 } else { return 0 }
        }
        return 0
    }
    if op == 32 then {
        let o = stage1_jit_rt_obj(objs, a1)
        return o.jo_meta
    }
    if op == 33 then {
        let o = stage1_jit_rt_obj(objs, a1)
        if a2 >= 0 and a2 < o.jo_vals.length() then { return o.jo_vals[a2] }
        return 0
    }
    if op == 34 then {
        let mutable is_t = false
        if a2 == 13 then { return 1 }
        if stage1_jit_rt_is_handle(a1) then {
            let o = stage1_jit_rt_obj(objs, a1)
            if a2 == 5 then { is_t = o.jo_kind == 1 }
            else if a2 == 8 then { is_t = o.jo_kind == 2 }
            else if a2 == 9 then { is_t = o.jo_kind == 3 }
            else if a2 == 10 then { is_t = o.jo_kind == 4 }
            else if a2 == 11 then { is_t = o.jo_kind == 5 }
            else if a2 == 12 then { is_t = o.jo_kind == 12 }
        } else {
            if a3 == 1 then { is_t = a2 == 1 }
            else if a3 == 2 then { is_t = a2 == 2 }
            else if a3 == 3 then { is_t = a2 == 3 }
            else if a3 == 4 then { is_t = a2 == 4 }
            else if a2 == 7 then { is_t = true }
        }
        if is_t then { return 1 }
        return 0
    }
    if op == 35 then {
        if a2 == 5 then {
            return stage1_jit_rt_add_string(objs, "")
        }
        if a2 == 1 then {
            return a1
        }
        if a2 == 4 then {
            return a1
        }
        if a2 == 3 then {
            if a1 != 0 then { return 1 } else { return 0 }
        }
        return a1
    }
    if op == 36 then {
        let o = stage1_jit_rt_obj(objs, a1)
        let mutable vals = o.jo_vals
        vals.clear()
        return 0
    }
    if op == 37 then {
        let o = stage1_jit_rt_obj(objs, a1)
        let mutable keys = o.jo_keys
        let mutable vals = o.jo_vals
        keys.clear()
        vals.clear()
        return 0
    }
    if op == 38 then {
        exit_program(a1)
        return 0
    }
    if op == 40 then {
        let f: float = _runtime_binary_f64_from_bits(a1)
        return stage1_jit_rt_add_string(objs, format_fixed(f, a2))
    }
    if op == 39 then {
        let o = stage1_jit_rt_obj(objs, a1)
        if o.jo_kind == 8 then {
            let mutable chunks = o.jo_chunks
            chunks.clear()
        } else {
            let mutable vals = o.jo_vals
            let mutable keys = o.jo_keys
            vals.clear()
            keys.clear()
        }
        return 0
    }
    return 0
}

// Build the runtime callback closure and return its raw native function
// pointer.  The returned pointer is a real executable thunk generated by the
// host X runtime's FFI callback facility; JIT code calls it as a normal
// 4-argument Win64 function (op, a1, a2, a3).
function stage1_jit_runtime_create(strings: [string]) -> Result<integer, string> {
    let mutable objs: [Stage1JitRtObj] = []
    let mutable const_handles: [integer] = []
    let mutable i = 0
    while i < strings.length() {
        let before = objs.length()
        const_handles.push(JIT_RT_HANDLE_TAG + before)
        let o = Stage1JitRtObj(
            jo_kind: 1,
            jo_str: strings[i],
            jo_vals: [],
            jo_keys: [],
            jo_chunks: [],
            jo_meta: 0)
        objs.push(o)
        i += 1
    }
    let dispatch = function(op: integer, a1: integer, a2: integer, a3: integer) -> integer {
        if op == 1 then {
            if a1 >= 0 and a1 < const_handles.length() then {
                return const_handles[a1]
            }
            return stage1_jit_rt_add_string(objs, "")
        }
        return stage1_jit_rt_apply(objs, op, a1, a2, a3)
    }
    let (status, payload) = _runtime_ffi_callback(dispatch, 4)
    if status == 0 then {
        return Result.ok(value: payload)
    }
    return Result.error(problem: "jit runtime callback creation failed")
}
