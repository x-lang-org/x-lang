// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/map_reference_test.go
module sync_test

import internal.sync as isync
import sync
import sync.atomic

// MapInterface is the interface Map implements.
interface MapInterface {
    function load(key: any) -> (any, boolean)
    function store(key: any, value: any)
    function load_or_store(key: any, value: any) -> (any, boolean)
    function load_and_delete(key: any) -> (any, boolean)
    function delete(_: any)
    function swap(key: any, value: any) -> (any, boolean)
    function compare_and_swap(key: any, old: any, new: any) -> boolean
    function compare_and_delete(key: any, old: any) -> boolean
    function range(_: (any, any) -> boolean)
    function clear()
}

// RWMutexMap is an implementation of mapInterface using a sync.RWMutex.
export struct RWMutexMap {
    mu: sync::RWMutex,
    dirty: {any: any},
}

export function (mutable m: &RWMutexMap).load(key: any) -> (any, boolean) {
    let mutable value: any = nil
    let mutable ok: boolean = false
    m.mu.r_lock()
    (value, ok) = m.dirty[key]
    m.mu.r_unlock()
    return (value, ok)
}

export function (mutable m: &RWMutexMap).store(key: any, value: any) {
    m.mu.lock()
    if m.dirty == nil {
        m.dirty = ({any: any})::new()
    }
    m.dirty[key] = value
    m.mu.unlock()
}

export function (mutable m: &RWMutexMap).load_or_store(key: any, value: any) -> (any, boolean) {
    let mutable actual: any = nil
    let mutable loaded: boolean = false
    m.mu.lock()
    (actual, loaded) = m.dirty[key]
    if not loaded {
        actual = value
        if m.dirty == nil {
            m.dirty = ({any: any})::new()
        }
        m.dirty[key] = value
    }
    m.mu.unlock()
    return (actual, loaded)
}

export function (mutable m: &RWMutexMap).swap(key: any, value: any) -> (any, boolean) {
    let mutable previous: any = nil
    let mutable loaded: boolean = false
    m.mu.lock()
    if m.dirty == nil {
        m.dirty = ({any: any})::new()
    }
    (previous, loaded) = m.dirty[key]
    m.dirty[key] = value
    m.mu.unlock()
    return (previous, loaded)
}

export function (mutable m: &RWMutexMap).load_and_delete(key: any) -> (any, boolean) {
    let mutable value: any = nil
    let mutable loaded: boolean = false
    m.mu.lock()
    (value, loaded) = m.dirty[key]
    if not loaded {
        m.mu.unlock()
        return (nil, false)
    }
    m.dirty.remove(key)
    m.mu.unlock()
    return (value, loaded)
}

export function (mutable m: &RWMutexMap).delete(key: any) {
    m.mu.lock()
    m.dirty.remove(key)
    m.mu.unlock()
}

export function (mutable m: &RWMutexMap).compare_and_swap(key: any, old: any, new: any) -> boolean {
    m.mu.lock()
    defer m.mu.unlock()
    if m.dirty == nil {
        return false
    }
    let (value, loaded) = m.dirty[key]
    if loaded and value == old {
        m.dirty[key] = new
        return true
    }
    return false
}

export function (mutable m: &RWMutexMap).compare_and_delete(key: any, old: any) -> boolean {
    m.mu.lock()
    defer m.mu.unlock()
    if m.dirty == nil {
        return false
    }
    let (value, loaded) = m.dirty[key]
    if loaded and value == old {
        m.dirty.remove(key)
        return true
    }
    return false
}

export function (mutable m: &RWMutexMap).range(f: (any, any) -> boolean) {
    m.mu.r_lock()
    let mutable keys = ([any])::with_capacity(m.dirty.length())
    for k in m.dirty.keys() {
        keys = keys.appending(k)
    }
    m.mu.r_unlock()
    for k in keys {
        let (v, ok) = m.load(k)
        if not ok {
            continue
        }
        if not f(k, v) {
            break
        }
    }
}

export function (mutable m: &RWMutexMap).clear() {
    m.mu.lock()
    defer m.mu.unlock()
    m.dirty.clear()
}

// DeepCopyMap is an implementation of mapInterface using a Mutex and
// atomic.Value.  It makes deep copies of the map on every write to avoid
// acquiring the Mutex in Load.
export struct DeepCopyMap {
    mu: sync::Mutex,
    clean: atomic::Value,
}

export function (mutable m: &DeepCopyMap).load(key: any) -> (any, boolean) {
    let mutable value: any = nil
    let mutable ok: boolean = false
    let (clean, _) = try_as<{any: any}>(m.clean.load())
    (value, ok) = clean[key]
    return (value, ok)
}

export function (mutable m: &DeepCopyMap).store(key: any, value: any) {
    m.mu.lock()
    let mutable dirty = m.dirty()
    dirty[key] = value
    m.clean.store(dirty)
    m.mu.unlock()
}

export function (mutable m: &DeepCopyMap).load_or_store(key: any, value: any) -> (any, boolean) {
    let mutable actual: any = nil
    let mutable loaded: boolean = false
    let (mutable clean, _) = try_as<{any: any}>(m.clean.load())
    (actual, loaded) = clean[key]
    if loaded {
        return (actual, loaded)
    }
    m.mu.lock()
    (clean, _) = try_as<{any: any}>(m.clean.load())
    (actual, loaded) = clean[key]
    if not loaded {
        let mutable dirty = m.dirty()
        dirty[key] = value
        actual = value
        m.clean.store(dirty)
    }
    m.mu.unlock()
    return (actual, loaded)
}

export function (mutable m: &DeepCopyMap).swap(key: any, value: any) -> (any, boolean) {
    let mutable previous: any = nil
    let mutable loaded: boolean = false
    m.mu.lock()
    let mutable dirty = m.dirty()
    (previous, loaded) = dirty[key]
    dirty[key] = value
    m.clean.store(dirty)
    m.mu.unlock()
    return (previous, loaded)
}

export function (mutable m: &DeepCopyMap).load_and_delete(key: any) -> (any, boolean) {
    let mutable value: any = nil
    let mutable loaded: boolean = false
    m.mu.lock()
    let dirty = m.dirty()
    (value, loaded) = dirty[key]
    dirty.remove(key)
    m.clean.store(dirty)
    m.mu.unlock()
    return (value, loaded)
}

export function (mutable m: &DeepCopyMap).delete(key: any) {
    m.mu.lock()
    let dirty = m.dirty()
    dirty.remove(key)
    m.clean.store(dirty)
    m.mu.unlock()
}

export function (mutable m: &DeepCopyMap).compare_and_swap(key: any, old: any, new: any) -> boolean {
    let (clean, _) = try_as<{any: any}>(m.clean.load())
    {
        let (previous, ok) = clean[key]
        if not ok or previous != old {
            return false
        }
    }
    m.mu.lock()
    defer m.mu.unlock()
    let mutable dirty = m.dirty()
    let (value, loaded) = dirty[key]
    if loaded and value == old {
        dirty[key] = new
        m.clean.store(dirty)
        return true
    }
    return false
}

export function (mutable m: &DeepCopyMap).compare_and_delete(key: any, old: any) -> boolean {
    let (clean, _) = try_as<{any: any}>(m.clean.load())
    {
        let (previous, ok) = clean[key]
        if not ok or previous != old {
            return false
        }
    }
    m.mu.lock()
    defer m.mu.unlock()
    let dirty = m.dirty()
    let (value, loaded) = dirty[key]
    if loaded and value == old {
        dirty.remove(key)
        m.clean.store(dirty)
        return true
    }
    return false
}

export function (mutable m: &DeepCopyMap).range(f: (any, any) -> boolean) {
    let (clean, _) = try_as<{any: any}>(m.clean.load())
    for (k, v) in clean {
        if not f(k, v) {
            break
        }
    }
}

function (mutable m: &DeepCopyMap).dirty() -> {any: any} {
    let (clean, _) = try_as<{any: any}>(m.clean.load())
    let mutable dirty = ({any: any})::with_capacity(clean.length() + 1)
    for (k, v) in clean {
        dirty[k] = v
    }
    return dirty
}

export function (mutable m: &DeepCopyMap).clear() {
    m.mu.lock()
    defer m.mu.unlock()
    m.clean.store(nil as {any: any})
}
