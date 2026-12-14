// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package expvar provides a standardized interface to public variables, such
// as operation counters in servers. It exposes these variables via HTTP at
// /debug/vars in JSON format. As of Go 1.22, the /debug/vars request must
// use GET.
//
// Operations to set or modify these public variables are atomic.
//
// In addition to adding the HTTP handler, this package registers the
// following variables:
//
//	cmdline   os.Args
//	memstats  runtime.Memstats
//
// The package is sometimes only imported for the side effect of
// registering its HTTP handler and the above variables. To use it
// this way, link this package into your program:
//
//	import _ "expvar"

// Translated from go1.27.5 src/expvar/expvar.go
module expvar

import encoding.json
import internal.godebug
import log
import math
import net.http
import os
import runtime
import slices
import strconv
import sync
import sync.atomic
import unicode.utf8

// Var is an abstract type for all exported variables.
export interface Var {
    function string() -> string
}

interface JsonVar {
    private function append_json(b: [byte]) -> [byte]
}

// Int is a 64-bit integer variable that satisfies the `Var` interface.
export struct Int {
    i: atomic::Int64,
}

export function (mutable v: &Int).value() -> int64 {
    return v.i.load()
}

export function (mutable v: &Int).string() -> string {
    return v.append_json(nil) as string
}

function (mutable v: &Int).append_json(b: [byte]) -> [byte] {
    return strconv::append_int(b, v.i.load(), 10)
}

export function (mutable v: &Int).add(delta: int64) {
    v.i.add(delta)
}

export function (mutable v: &Int).set(value: int64) {
    v.i.store(value)
}

// FloatValue is a 64-bit float variable that satisfies the `Var` interface.
export struct FloatValue {
    f: atomic::Uint64,
}

export function (mutable v: &FloatValue).value() -> float {
    return math::float64frombits(v.f.load())
}

export function (mutable v: &FloatValue).string() -> string {
    return v.append_json(nil) as string
}

function (mutable v: &FloatValue).append_json(b: [byte]) -> [byte] {
    return strconv::append_float(b, math::float64frombits(v.f.load()), 'g', -1, 64)
}

// FloatValue.add adds delta to v.
export function (mutable v: &FloatValue).add(delta: float) {
    loop {
        let cur = v.f.load()
        let cur_val = math::float64frombits(cur)
        let nxt_val = cur_val + delta
        let nxt = math::float64bits(nxt_val)
        if v.f.compare_and_swap(cur, nxt) {
            return
        }
    }
}

// FloatValue.set sets v to value.
export function (mutable v: &FloatValue).set(value: float) {
    v.f.store(math::float64bits(value))
}

// Map is a string-to-Var map variable that satisfies the `Var` interface.
export struct Map {
    m: sync::Map,
    keys_mu: sync::RWMutex,
    keys: [string],
}

// KeyValue represents a single entry in a `Map`.
export struct KeyValue {
    export key: string,
    export value: Var,
}

export function (mutable v: &Map).string() -> string {
    return v.append_json(nil) as string
}

function (mutable v: &Map).append_json(b: [byte]) -> [byte] {
    return v.append_json_may_expand(b, false)
}

function (mutable v: &Map).append_json_may_expand(mutable b: [byte], expand: boolean) -> [byte] {
    let mutable after_comma_delim = ' ' as byte
    let mutable may_append_newline = function(b: [byte]) -> [byte] {
        return b
    }
    if expand {
        after_comma_delim = '\n'
        may_append_newline = function(b: [byte]) -> [byte] {
            return b.appending('\n')
        }
    }
    b = b.appending('{')
    b = may_append_newline(b)
    let mutable first = true
    v.do(function(kv: KeyValue) {
        if not first {
            b = b.appending_all([',', after_comma_delim])
        }
        first = false
        b = append_json_quote(b, kv.key)
        b = b.appending_all([':', ' '])
        {
            let v = kv.value
            when v is {
                nil => {
                    b = b.extend("null")
                }
                JsonVar as v => {
                    b = v.append_json(b)
                }
                _ => {
                    b = b.extend(v.string())
                }
            }
        }
    })
    b = may_append_newline(b)
    b = b.appending('}')
    b = may_append_newline(b)
    return b
}

// Map.init removes all keys from the map.
export function (mutable v: &Map).init() -> &Map {
    v.keys_mu.lock()
    defer v.keys_mu.unlock()
    v.keys = v.keys[..<0]
    v.m.clear()
    return v
}

// Map.add_key updates the sorted list of keys in v.keys.
function (mutable v: &Map).add_key(key: string) {
    v.keys_mu.lock()
    defer v.keys_mu.unlock()
    let (i, found) = slices::binary_search(v.keys, key)
    if found {
        return
    }
    v.keys = slices::insert(v.keys, i, key)
}

export function (mutable v: &Map).get(key: string) -> Var {
    let (i, _) = v.m.load(key)
    let (av, _) = try_as<Var>(i)
    return av
}

export function (mutable v: &Map).set(key: string, av: Var) {
    {
        let (_, ok) = v.m.load(key)
        if not ok {
            {
                let (_, dup) = v.m.load_or_store(key, av)
                if not dup {
                    v.add_key(key)
                    return
                }
            }
        }
    }
    v.m.store(key, av)
}

// Map.add adds delta to the *`Int` value stored under the given map key.
export function (mutable v: &Map).add(key: string, delta: int64) {
    let (mutable i, ok) = v.m.load(key)
    if not ok {
        let mutable dup: boolean = false
        (i, dup) = v.m.load_or_store(key, &Int {})
        if not dup {
            v.add_key(key)
        }
    }
    {
        let (mutable iv, ok) = try_as<&Int>(i)
        if ok {
            iv.add(delta)
        }
    }
}

// Map.add_float adds delta to the *`FloatValue` value stored under the given map key.
export function (mutable v: &Map).add_float(key: string, delta: float) {
    let (mutable i, ok) = v.m.load(key)
    if not ok {
        let mutable dup: boolean = false
        (i, dup) = v.m.load_or_store(key, &FloatValue {})
        if not dup {
            v.add_key(key)
        }
    }
    {
        let (mutable iv, ok) = try_as<&FloatValue>(i)
        if ok {
            iv.add(delta)
        }
    }
}

// Map.delete deletes the given key from the map.
export function (mutable v: &Map).delete(key: string) {
    v.keys_mu.lock()
    defer v.keys_mu.unlock()
    let (i, found) = slices::binary_search(v.keys, key)
    if found {
        v.keys = slices::delete(v.keys, i, i + 1)
        v.m.delete(key)
    }
}

// Map.do calls f for each entry in the map.
// The map is locked during the iteration,
// but existing entries may be concurrently updated.
export function (mutable v: &Map).do(f: (KeyValue) -> unit) {
    v.keys_mu.r_lock()
    defer v.keys_mu.r_unlock()
    for k in v.keys {
        let (i, _) = v.m.load(k)
        let (val, _) = try_as<Var>(i)
        f(KeyValue { key: k, value: val })
    }
}

// StringValue is a string variable, and satisfies the `Var` interface.
export struct StringValue {
    s: atomic::Value,
}

export function (mutable v: &StringValue).value() -> string {
    let (p, _) = try_as<string>(v.s.load())
    return p
}

// StringValue.string implements the `Var` interface. To get the unquoted string
// use `StringValue.value`.
export function (mutable v: &StringValue).string() -> string {
    return v.append_json(nil) as string
}

function (mutable v: &StringValue).append_json(b: [byte]) -> [byte] {
    return append_json_quote(b, v.value())
}

export function (mutable v: &StringValue).set(value: string) {
    v.s.store(value)
}

// Func implements `Var` by calling the function
// and formatting the returned value using JSON.
export type Func = () -> any

export function (f: Func).value() -> any {
    return f()
}

export function (f: Func).string() -> string {
    let (v, _) = json::marshal(f())
    return v as string
}

// All published variables.
let mutable vars: Map

// publish declares a named exported variable. This should be called from a
// package's init function when it creates its Vars. If the name is already
// registered then this will log.Panic.
export function publish(name: string, v: Var) {
    {
        let (_, dup) = vars.m.load_or_store(name, v)
        if dup {
            log::panicln("Reuse of exported var name:", name)
        }
    }
    vars.keys_mu.lock()
    defer vars.keys_mu.unlock()
    vars.keys = vars.keys.appending(name)
    slices::sort(vars.keys)
}

// get retrieves a named exported variable. It returns nil if the name has
// not been registered.
export function get(name: string) -> Var {
    return vars.get(name)
}

export function new_int(name: string) -> &Int {
    let v = &Int {}
    publish(name, v)
    return v
}

export function new_float(name: string) -> &FloatValue {
    let v = &FloatValue {}
    publish(name, v)
    return v
}

export function new_map(name: string) -> &Map {
    let v = (&Map {}).init()
    publish(name, v)
    return v
}

export function new_string(name: string) -> &StringValue {
    let v = &StringValue {}
    publish(name, v)
    return v
}

// do calls f for each exported variable.
// The global variable map is locked during the iteration,
// but existing entries may be concurrently updated.
export function do(f: (KeyValue) -> unit) {
    vars.do(f)
}

function expvar_handler(w: http::ResponseWriter, r: &http::Request) {
    w.header().set("Content-Type", "application/json; charset=utf-8")
    w.write(vars.append_json_may_expand(nil, true))
}

// handler returns the expvar HTTP Handler.
// This is only needed to install the handler in a non-standard location.
export function handler() -> http::Handler {
    return expvar_handler as http::HandlerFunc
}

function cmdline() -> any {
    return os::args
}

function memstats() -> any {
    let stats = &runtime::MemStats {}
    runtime::read_mem_stats(stats)
    return *stats
}

function init() {
    if godebug::new("httpmuxgo121").value() == "1" {
        http::handle_func("/debug/vars", expvar_handler)
    } else {
        http::handle_func("GET /debug/vars", expvar_handler)
    }
    publish("cmdline", cmdline as Func)
    publish("memstats", memstats as Func)
}

// TODO: Use json.appendString instead.
function append_json_quote(mutable b: [byte], s: string) -> [byte] {
    const HEX = "0123456789abcdef"
    b = b.appending('"')
    for r in s {
        when {
            r < ' ' or r == '\\' or r == '"' or r == '<' or r == '>' or r == '&' or r == '\u2028' or r == '\u2029' => {
                when r is {
                    '\\' | '"' => {
                        b = b.appending_all(['\\', r as byte])
                    }
                    '\n' => {
                        b = b.appending_all(['\\', 'n'])
                    }
                    '\r' => {
                        b = b.appending_all(['\\', 'r'])
                    }
                    '\t' => {
                        b = b.appending_all(['\\', 't'])
                    }
                    _ => {
                        b = b.appending_all(['\\', 'u', HEX[(r >> 12) & 0xf], HEX[(r >> 8) & 0xf], HEX[(r >> 4) & 0xf], HEX[(r >> 0) & 0xf]])
                    }
                }
            }
            r < utf8::RUNE_SELF => {
                b = b.appending(r as byte)
            }
            _ => {
                b = utf8::append_rune(b, r)
            }
        }
    }
    b = b.appending('"')
    return b
}
