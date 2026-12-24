// X standard library: remaining miscellaneous Zig std helpers (module zmiscalg):
// singly-linked insert-after, bit stack capacity, map pointer-stability locks,
// URI resolution/default format config, wasm block type conversion, PIE addend.

module zmiscalg

import bytes
import errors
import http
import strings

record ZigSinglyList {
    values: [integer],
    next: [integer],
    head: integer,
    length: integer,
}

record ZigMapPointerLock {
    shared_locks: integer,
    exclusive_locks: integer,
}

record ZigUriFormatDefault {
    escape: boolean,
    relative: boolean,
}

record ZigWasmValtype {
    name: string,
    code: integer,
}

function zmiscalg_singly_list_new() -> ZigSinglyList {
    let values: [integer] = []
    let next: [integer] = []
    return ZigSinglyList(values: values, next: next, head: -1, length: 0)
}
function zmiscalg_singly_list_insert_after(list: ZigSinglyList, node: integer, value: integer) -> (integer, ZigSinglyList) {
    let mutable mut_values = list.values
    let mutable mut_next = list.next
    let new_index = mut_values.length()
    mut_values.push(value)
    mut_next.push(-1)
    let mutable mut_head = list.head
    let mutable mut_go = true
    if node < 0 or node >= new_index then {
        mut_next.push(-1)
        return (-1, list)
    }
    let old_next = mut_next[node]
    mut_next[node] = new_index
    mut_next[new_index] = old_next
    if mut_head < 0 then { mut_head = new_index }
    return (new_index, ZigSinglyList(values: mut_values, next: mut_next, head: mut_head, length: list.length + 1))
}
function zmiscalg_singly_list_prepend(list: ZigSinglyList, value: integer) -> (integer, ZigSinglyList) {
    let mutable mut_values = list.values
    let mutable mut_next = list.next
    let new_index = mut_values.length()
    mut_values.push(value)
    mut_next.push(list.head)
    return (new_index, ZigSinglyList(values: mut_values, next: mut_next, head: new_index, length: list.length + 1))
}
function zmiscalg_singly_list_to_list(list: ZigSinglyList) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable cur = list.head
    let mutable guard = 0
    while cur >= 0 and guard < list.length + 1 {
        if cur < list.values.length() then {
            mut_out.push(list.values[cur])
            cur = list.next[cur]
        } else { cur = -1 }
        guard = guard + 1
    }
    return mut_out
}

function zmiscalg_bitstack_ensure_total_capacity(capacity: integer) -> integer {
    if capacity <= 0 then { return 1 }
    let mutable result = 1
    while result < capacity {
        result = result * 2
    }
    return result
}

function zmiscalg_map_lock_new() -> ZigMapPointerLock {
    return ZigMapPointerLock(shared_locks: 0, exclusive_locks: 0)
}
function zmiscalg_map_lock_pointers(lock: ZigMapPointerLock) -> ZigMapPointerLock {
    return ZigMapPointerLock(shared_locks: lock.shared_locks + 1, exclusive_locks: lock.exclusive_locks)
}
function zmiscalg_map_unlock_pointers(lock: ZigMapPointerLock) -> ZigMapPointerLock {
    let mutable mut_shared = lock.shared_locks
    if mut_shared > 0 then { mut_shared = mut_shared - 1 }
    return ZigMapPointerLock(shared_locks: mut_shared, exclusive_locks: lock.exclusive_locks)
}
function zmiscalg_map_lock_is_locked(lock: ZigMapPointerLock) -> boolean {
    return lock.shared_locks > 0 or lock.exclusive_locks > 0
}

function zmiscalg_uri_format_default() -> ZigUriFormatDefault {
    return ZigUriFormatDefault(escape: false, relative: false)
}

function zmiscalg_uri_normalize_path(path_text: string) -> string {
    let parts = strings.split(path_text, "/")
    let mutable mut_stack: [string] = []
    let mutable i = 0
    while i < parts.length() {
        let part = parts[i]
        if part == ".." then {
            if mut_stack.length() > 0 then { let ignored = mut_stack.pop() }
        } else if part != "." and part != "" then {
            mut_stack.push(part)
        }
        i = i + 1
    }
    let mutable mut_out = new_string_builder()
    let mutable j = 0
    while j < mut_stack.length() {
        mut_out.append_char('/')
        mut_out.append_string(mut_stack[j])
        j = j + 1
    }
    if mut_stack.length() == 0 then { return "/" }
    if path_text.length() > 0 and path_text[from path_text.length() - 1 until path_text.length()] == "/" then {
        mut_out.append_char('/')
    }
    return mut_out.to_string()
}

function zmiscalg_uri_resolve(base_text: string, reference: string) -> Result<string, Error> {
    let base_res = http.parse_url(base_text)
    let mutable mut_base = Url(scheme: "http", host: "", port: 0, path: "/", query: "", fragment: "")
    when base_res is {
        Result.ok(value: u) => { mut_base = u }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when strings.find(reference, "://") is {
        Option.some(value: p) => { return Result.ok(value: reference) }
        Option.none => { let ignored = 0 }
    }
    if strings.starts_with(reference, "//") then {
        return Result.ok(value: mut_base.scheme + ":" + reference)
    }
    let mutable mut_ref_path = reference
    let mutable mut_ref_query = ""
    let mutable mut_ref_fragment = ""
    when strings.find(reference, "#") is {
        Option.some(value: hash_pos) => {
            mut_ref_fragment = reference[from hash_pos + 1 until reference.length()]
            mut_ref_path = reference[from 0 until hash_pos]
        }
        Option.none => { let ignored = 0 }
    }
    when strings.find(mut_ref_path, "?") is {
        Option.some(value: qpos) => {
            mut_ref_query = mut_ref_path[from qpos + 1 until mut_ref_path.length()]
            mut_ref_path = mut_ref_path[from 0 until qpos]
        }
        Option.none => { let ignored = 0 }
    }
    if mut_ref_path == "" and mut_ref_query != "" and mut_ref_fragment == "" then {
        return Result.ok(value: http.url_to_string(Url(scheme: mut_base.scheme, host: mut_base.host, port: mut_base.port, path: mut_base.path, query: mut_ref_query, fragment: "")))
    }
    let mutable mut_path = ""
    if mut_ref_path == "" then {
        mut_path = mut_base.path
    } else if strings.starts_with(mut_ref_path, "/") then {
        mut_path = zmiscalg_uri_normalize_path(mut_ref_path)
    } else {
        let base_dir = ""
        let mutable mut_slash = -1
        let mutable k = 0
        while k < mut_base.path.length() {
            if mut_base.path[from k until k + 1] == "/" then { mut_slash = k }
            k = k + 1
        }
        if mut_slash >= 0 then { mut_path = zmiscalg_uri_normalize_path(mut_base.path[from 0 until mut_slash + 1] + mut_ref_path) }
        else { mut_path = zmiscalg_uri_normalize_path("/" + mut_ref_path) }
    }
    let result = http.url_to_string(Url(scheme: mut_base.scheme, host: mut_base.host, port: mut_base.port, path: mut_path, query: mut_ref_query, fragment: mut_ref_fragment))
    return Result.ok(value: result)
}

function zmiscalg_wasm_block_type_from_valtype(valtype: integer) -> integer {
    if valtype == 127 then { return 127 }
    if valtype == 126 then { return 126 }
    if valtype == 125 then { return 125 }
    if valtype == 124 then { return 124 }
    if valtype == 123 then { return 123 }
    if valtype == 112 then { return 112 }
    if valtype == 111 then { return 111 }
    return 64
}

function zmiscalg_pie_relocate(base: integer, symbol: integer, addend: integer) -> integer {
    return base + symbol + addend
}
