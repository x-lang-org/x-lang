// X standard library compatibility layer: Go expvar (module goexpvar)
//
// A real, working expvar registry:
//   * Int / Float / String / Func / Map variables with the same mutation and
//     stringification semantics as Go's expvar package (JSON encoding, Map
//     keys sorted, Add creating an Int/Float entry when absent and ignoring
//     entries of another kind, Func.String quoting the textual form of the
//     returned value).
//   * Publish / Get / Do over a process-wide registry.  Publish rejects
//     invalid names and duplicate registrations by panicking, as in Go.
//   * Handler is a request handler returning the registry as JSON with
//     Content-Type application/json (call goexpvar.handler(request)).
//
// X has no interface values, so expvar.Var is modelled by GoExpvarVar, a
// tagged wrapper that holds the concrete variable.  Use the int_var/
// float_var/string_var/func_var/map_var constructors when passing variables
// to Publish or Map.Set.  GoExpvarMap stores its entries in the shared
// registry store keyed by a unique map id to avoid recursive record types;
// NewMap and the zero value created by goexpvar.map_new are immediately
// usable, and Map.Init clears entries and keys like Go's (*Map).Init.

module goexpvar

import bytes
import http
import lists
import maps
import sort
import errors

record GoExpvarInt {
    value: integer,
}

record GoExpvarFloat {
    value: float,
}

record GoExpvarString {
    value: string,
}

record GoExpvarFunc {
    fn: function() -> any,
}

record GoExpvarMap {
    id: integer,
    keys: [string],
}

record GoExpvarVar {
    kind: string,
    int_box: Option<GoExpvarInt>,
    float_box: Option<GoExpvarFloat>,
    string_box: Option<GoExpvarString>,
    func_box: Option<GoExpvarFunc>,
    map_box: Option<GoExpvarMap>,
}

record GoExpvarKeyValue {
    key: string,
    value: GoExpvarVar,
}

record GoExpvarStore {
    vars: {string: GoExpvarVar},
    map_entries: {string: GoExpvarVar},
    next_map_id: integer,
}

constant GOEXPVAR_STORE = GoExpvarStore(vars: {}, map_entries: {}, next_map_id: 1)

// ---- global store helpers ----

function goexpvar_store_put(mutable store: GoExpvarStore, name: string, value: GoExpvarVar) {
    store.vars[name] = value
}

function goexpvar_store_entry_put(mutable store: GoExpvarStore, slot: string, value: GoExpvarVar) {
    store.map_entries[slot] = value
}

function goexpvar_store_entry_remove(mutable store: GoExpvarStore, slot: string) {
    let removed = maps.remove(store.map_entries, slot)
}

function goexpvar_store_alloc_id(mutable store: GoExpvarStore) -> integer {
    let id = store.next_map_id
    store.next_map_id = id + 1
    return id
}

function goexpvar_slot(map_id: integer, key: string) -> string {
    return "{map_id}:{key}"
}

// ---- JSON quoting ----

function goexpvar_quote(text: string) -> string {
    let mutable out = new_string_builder()
    out.append_char('"')
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        if code == 34 then {
            out.append_string("\\\"")
        } else if code == 92 then {
            out.append_string("\\\\")
        } else if code == 10 then {
            out.append_string("\\n")
        } else if code == 13 then {
            out.append_string("\\r")
        } else if code == 9 then {
            out.append_string("\\t")
        } else if code == 8 then {
            out.append_string("\\b")
        } else if code == 12 then {
            out.append_string("\\f")
        } else if code < 32 then {
            out.append_string("\\u00")
            let digits = "0123456789abcdef"
            out.append_char(digits[(code >> 4) & 15])
            out.append_char(digits[code & 15])
        } else {
            out.append_char(text[i])
        }
        i += 1
    }
    out.append_char('"')
    return out.to_string()
}

// ---- rune/digit helper for quoting ----

function goexpvar_digit_char(value: integer) -> character {
    if value < 10 then {
        return (48 + value) as character
    }
    return (97 + value - 10) as character
}

// ---- Var constructors ----

function goexpvar_int_var(v: GoExpvarInt) -> GoExpvarVar {
    return GoExpvarVar(
        kind: "int",
        int_box: Option.some(value: v),
        float_box: Option.none,
        string_box: Option.none,
        func_box: Option.none,
        map_box: Option.none)
}

function goexpvar_float_var(v: GoExpvarFloat) -> GoExpvarVar {
    return GoExpvarVar(
        kind: "float",
        int_box: Option.none,
        float_box: Option.some(value: v),
        string_box: Option.none,
        func_box: Option.none,
        map_box: Option.none)
}

function goexpvar_string_var(v: GoExpvarString) -> GoExpvarVar {
    return GoExpvarVar(
        kind: "string",
        int_box: Option.none,
        float_box: Option.none,
        string_box: Option.some(value: v),
        func_box: Option.none,
        map_box: Option.none)
}

function goexpvar_func_var(v: GoExpvarFunc) -> GoExpvarVar {
    return GoExpvarVar(
        kind: "func",
        int_box: Option.none,
        float_box: Option.none,
        string_box: Option.none,
        func_box: Option.some(value: v),
        map_box: Option.none)
}

function goexpvar_map_var(v: GoExpvarMap) -> GoExpvarVar {
    return GoExpvarVar(
        kind: "map",
        int_box: Option.none,
        float_box: Option.none,
        string_box: Option.none,
        func_box: Option.none,
        map_box: Option.some(value: v))
}

// ---- Int ----

function goexpvar_int_new_value(value: integer) -> GoExpvarInt {
    return GoExpvarInt(value: value)
}

function goexpvar_int_add(mutable v: GoExpvarInt, delta: integer) {
    v.value += delta
}

function goexpvar_int_set(mutable v: GoExpvarInt, value: integer) {
    v.value = value
}

function goexpvar_int_string(v: GoExpvarInt) -> string {
    return "{v.value}"
}

function goexpvar_int_value(v: GoExpvarInt) -> integer {
    return v.value
}

// ---- Float ----

function goexpvar_float_new_value(value: float) -> GoExpvarFloat {
    return GoExpvarFloat(value: value)
}

function goexpvar_float_add(mutable v: GoExpvarFloat, delta: float) {
    v.value = v.value + delta
}

function goexpvar_float_set(mutable v: GoExpvarFloat, value: float) {
    v.value = value
}

function goexpvar_float_string(v: GoExpvarFloat) -> string {
    return "{v.value}"
}

function goexpvar_float_value(v: GoExpvarFloat) -> float {
    return v.value
}

// ---- String ----

function goexpvar_string_new_value(value: string) -> GoExpvarString {
    return GoExpvarString(value: value)
}

function goexpvar_string_set(mutable v: GoExpvarString, value: string) {
    v.value = value
}

function goexpvar_string_string(v: GoExpvarString) -> string {
    return goexpvar_quote(v.value)
}

function goexpvar_string_value(v: GoExpvarString) -> string {
    return v.value
}

// ---- Func ----

function goexpvar_func_new(fn: function() -> any) -> GoExpvarFunc {
    return GoExpvarFunc(fn: fn)
}

function goexpvar_any_to_string(value: any) -> string {
    return "{value}"
}

function goexpvar_func_value(v: GoExpvarFunc) -> any {
    let fn = v.fn
    return fn()
}

function goexpvar_func_string(v: GoExpvarFunc) -> string {
    let value = goexpvar_func_value(v)
    return goexpvar_quote(goexpvar_any_to_string(value))
}

// ---- Map ----

function goexpvar_map_alloc() -> GoExpvarMap {
    return GoExpvarMap(id: goexpvar_store_alloc_id(GOEXPVAR_STORE), keys: [])
}

function goexpvar_map_get(m: GoExpvarMap, key: string) -> Option<GoExpvarVar> {
    let slot = goexpvar_slot(m.id, key)
    return maps.get(GOEXPVAR_STORE.map_entries, slot)
}

function goexpvar_map_set(mutable m: GoExpvarMap, key: string, value: GoExpvarVar) {
    let slot = goexpvar_slot(m.id, key)
    let existing = maps.get(GOEXPVAR_STORE.map_entries, slot)
    when existing is {
        Option.some(value: old) => {}
        Option.none => {
            m.keys.push(key)
            sort.strings(m.keys)
        }
    }
    goexpvar_store_entry_put(GOEXPVAR_STORE, slot, value)
}

function goexpvar_map_add(mutable m: GoExpvarMap, key: string, delta: integer) {
    let existing = goexpvar_map_get(m, key)
    let mutable is_int = false
    let mutable target: GoExpvarInt = GoExpvarInt(value: 0)
    when existing is {
        Option.some(value: entry) => {
            if entry.kind == "int" then {
                when entry.int_box is {
                    Option.some(value: boxed) => {
                        is_int = true
                        target = boxed
                    }
                    Option.none => {}
                }
            }
        }
        Option.none => {
            let fresh = GoExpvarInt(value: 0)
            target = fresh
            is_int = true
            goexpvar_map_set(m, key, goexpvar_int_var(fresh))
        }
    }
    if is_int then {
        target.value += delta
    }
}

function goexpvar_map_add_float(mutable m: GoExpvarMap, key: string, delta: float) {
    let existing = goexpvar_map_get(m, key)
    let mutable is_float = false
    let mutable target: GoExpvarFloat = GoExpvarFloat(value: 0.0)
    when existing is {
        Option.some(value: entry) => {
            if entry.kind == "float" then {
                when entry.float_box is {
                    Option.some(value: boxed) => {
                        is_float = true
                        target = boxed
                    }
                    Option.none => {}
                }
            }
        }
        Option.none => {
            let fresh = GoExpvarFloat(value: 0.0)
            target = fresh
            is_float = true
            goexpvar_map_set(m, key, goexpvar_float_var(fresh))
        }
    }
    if is_float then {
        target.value = target.value + delta
    }
}

function goexpvar_map_delete(mutable m: GoExpvarMap, key: string) {
    let index = lists.index_of(m.keys, key)
    when index is {
        Option.some(value: position) => {
            lists.remove(m.keys, position)
            let slot = goexpvar_slot(m.id, key)
            goexpvar_store_entry_remove(GOEXPVAR_STORE, slot)
        }
        Option.none => {}
    }
}

function goexpvar_map_init(mutable m: GoExpvarMap) {
    let mutable i = 0
    while i < m.keys.length() {
        let slot = goexpvar_slot(m.id, m.keys[i])
        goexpvar_store_entry_remove(GOEXPVAR_STORE, slot)
        i += 1
    }
    m.keys.clear()
}

function goexpvar_map_do(m: GoExpvarMap, f: function(GoExpvarKeyValue) -> unit) {
    let mutable i = 0
    while i < m.keys.length() {
        let key = m.keys[i]
        let entry = goexpvar_map_get(m, key)
        when entry is {
            Option.some(value: v) => {
                f(GoExpvarKeyValue(key: key, value: v))
            }
            Option.none => {}
        }
        i += 1
    }
}

function goexpvar_map_string(m: GoExpvarMap) -> string {
    let mutable out = new_string_builder()
    out.append_char('{')
    let mutable i = 0
    while i < m.keys.length() {
        if i > 0 then {
            out.append_string(", ")
        }
        let key = m.keys[i]
        out.append_string(goexpvar_quote(key))
        out.append_string(": ")
        let entry = goexpvar_map_get(m, key)
        when entry is {
            Option.some(value: v) => {
                out.append_string(goexpvar_var_string(v))
            }
            Option.none => {
                out.append_string("null")
            }
        }
        i += 1
    }
    out.append_char('}')
    return out.to_string()
}

// ---- KeyValue ----

function goexpvar_key_value_key(kv: GoExpvarKeyValue) -> string {
    return kv.key
}

function goexpvar_key_value_value(kv: GoExpvarKeyValue) -> GoExpvarVar {
    return kv.value
}

// ---- Var ----

function goexpvar_var_string(v: GoExpvarVar) -> string {
    if v.kind == "int" then {
        when v.int_box is {
            Option.some(value: boxed) => { return goexpvar_int_string(boxed) }
            Option.none => { return "null" }
        }
    }
    if v.kind == "float" then {
        when v.float_box is {
            Option.some(value: boxed) => { return goexpvar_float_string(boxed) }
            Option.none => { return "null" }
        }
    }
    if v.kind == "string" then {
        when v.string_box is {
            Option.some(value: boxed) => { return goexpvar_string_string(boxed) }
            Option.none => { return "null" }
        }
    }
    if v.kind == "func" then {
        when v.func_box is {
            Option.some(value: boxed) => { return goexpvar_func_string(boxed) }
            Option.none => { return "null" }
        }
    }
    if v.kind == "map" then {
        when v.map_box is {
            Option.some(value: boxed) => { return goexpvar_map_string(boxed) }
            Option.none => { return "null" }
        }
    }
    return "null"
}

// ---- Registry: Publish / Get / Do ----

function goexpvar_valid_name(name: string) -> boolean {
    if name.length() == 0 then {
        return false
    }
    let mutable i = 0
    while i < name.length() {
        let code = name[i] as integer
        if code <= 32 or code == 34 or code == 92 then {
            return false
        }
        i += 1
    }
    return true
}

function goexpvar_publish(name: string, value: GoExpvarVar) {
    if not goexpvar_valid_name(name) then {
        errors.panic("goexpvar: invalid variable name {name}")
    }
    if maps.contains_key(GOEXPVAR_STORE.vars, name) then {
        errors.panic("goexpvar: Reuse of exported var name: {name}")
    }
    goexpvar_store_put(GOEXPVAR_STORE, name, value)
}

function goexpvar_get(name: string) -> Option<GoExpvarVar> {
    return maps.get(GOEXPVAR_STORE.vars, name)
}

function goexpvar_do(f: function(GoExpvarKeyValue) -> unit) {
    let keys = maps.keys(GOEXPVAR_STORE.vars)
    sort.strings(keys)
    let mutable i = 0
    while i < keys.length() {
        let key = keys[i]
        let found = maps.get(GOEXPVAR_STORE.vars, key)
        when found is {
            Option.some(value: v) => {
                f(GoExpvarKeyValue(key: key, value: v))
            }
            Option.none => {}
        }
        i += 1
    }
}

// ---- constructors that publish ----

function goexpvar_new_int(name: string) -> GoExpvarInt {
    let v = GoExpvarInt(value: 0)
    goexpvar_publish(name, goexpvar_int_var(v))
    return v
}

function goexpvar_new_float(name: string) -> GoExpvarFloat {
    let v = GoExpvarFloat(value: 0.0)
    goexpvar_publish(name, goexpvar_float_var(v))
    return v
}

function goexpvar_new_string(name: string) -> GoExpvarString {
    let v = GoExpvarString(value: "")
    goexpvar_publish(name, goexpvar_string_var(v))
    return v
}

function goexpvar_new_map(name: string) -> GoExpvarMap {
    let m = goexpvar_map_alloc()
    goexpvar_publish(name, goexpvar_map_var(m))
    return m
}

// ---- Handler ----

function goexpvar_json() -> string {
    let keys = maps.keys(GOEXPVAR_STORE.vars)
    sort.strings(keys)
    let mutable out = new_string_builder()
    out.append_char('{')
    let mutable i = 0
    while i < keys.length() {
        if i > 0 then {
            out.append_string(", ")
        }
        let key = keys[i]
        out.append_string(goexpvar_quote(key))
        out.append_string(": ")
        let found = maps.get(GOEXPVAR_STORE.vars, key)
        when found is {
            Option.some(value: v) => {
                out.append_string(goexpvar_var_string(v))
            }
            Option.none => {
                out.append_string("null")
            }
        }
        i += 1
    }
    out.append_char('}')
    return out.to_string()
}

function goexpvar_handler(request: HttpRequest) -> HttpResponse {
    let body = bytes.from_string(goexpvar_json())
    let headers = HttpHeaders(items: [
        HttpHeader(name: "Content-Type", value: "application/json; charset=utf-8")
    ])
    return HttpResponse(
        status_code: 200,
        reason: http.reason_phrase(200),
        headers: headers,
        body: body)
}
