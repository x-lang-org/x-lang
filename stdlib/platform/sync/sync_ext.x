// X standard library: extended synchronization helpers (module sync_ext)
//
// Adds the Go sync.Map / sync.Cond / sync.Pool / OnceFunc / OnceValue /
// WaitGroup.Go counterparts on top of the native mutex, condition variable,
// once and thread primitives exposed by the runtime.

module sync_ext

import errors
import lists
import maps
import sync
import time
import thread

record SyncMap<K, V> {
    mutex: SyncMutex,
    data: {K: V},
}

record SyncCond {
    cond: integer,
    mutex: SyncMutex,
}

record SyncPool<T> {
    mutex: SyncMutex,
    items: [T],
    factory: function() -> T,
}

record PairBox<A, B> {
    first: A,
    second: B,
}

function sync_ext_lock(mutex: SyncMutex) {
    let result = sync.mutex_lock(mutex)
    when result is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { errors.panic("sync_ext: mutex lock failed: " + e.message) }
    }
}

function sync_ext_unlock(mutex: SyncMutex) {
    let result = sync.mutex_unlock(mutex)
    when result is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { errors.panic("sync_ext: mutex unlock failed: " + e.message) }
    }
}

function sync_ext_new_map<K, V>() -> SyncMap<K, V> {
    let mutable data: {K: V} = {}
    return SyncMap(mutex: sync.mutex(), data: data)
}

function sync_ext_map_load<K, V>(map: SyncMap<K, V>, key: K) -> Option<V> {
    sync_ext_lock(map.mutex)
    let mutable found = Option.none
    if key in map.data then {
        found = Option.some(value: map.data[key])
    }
    sync_ext_unlock(map.mutex)
    return found
}

function sync_ext_map_store<K, V>(mutable map: SyncMap<K, V>, key: K, value: V) {
    sync_ext_lock(map.mutex)
    map.data[key] = value
    sync_ext_unlock(map.mutex)
}

function sync_ext_map_delete<K, V>(mutable map: SyncMap<K, V>, key: K) {
    sync_ext_lock(map.mutex)
    if key in map.data then {
        when maps.remove(map.data, key) is {
            Option.some(value: _) => { }
            Option.none => { }
        }
    }
    sync_ext_unlock(map.mutex)
}

function sync_ext_map_clear<K, V>(mutable map: SyncMap<K, V>) {
    sync_ext_lock(map.mutex)
    map.data.clear()
    sync_ext_unlock(map.mutex)
}

function sync_ext_map_load_or_store<K, V>(mutable map: SyncMap<K, V>, key: K, value: V) -> V {
    sync_ext_lock(map.mutex)
    let mutable result = value
    if key in map.data then {
        result = map.data[key]
    } else {
        map.data[key] = value
    }
    sync_ext_unlock(map.mutex)
    return result
}

function sync_ext_map_load_and_delete<K, V>(mutable map: SyncMap<K, V>, key: K) -> Option<V> {
    sync_ext_lock(map.mutex)
    let previous = maps.remove(map.data, key)
    sync_ext_unlock(map.mutex)
    return previous
}

function sync_ext_map_swap<K, V>(mutable map: SyncMap<K, V>, key: K, value: V) -> Option<V> {
    sync_ext_lock(map.mutex)
    let mutable previous = Option.none
    if key in map.data then {
        previous = Option.some(value: map.data[key])
    }
    map.data[key] = value
    sync_ext_unlock(map.mutex)
    return previous
}

function sync_ext_map_compare_and_swap<K, V>(mutable map: SyncMap<K, V>, key: K, old_value: V, new_value: V) -> boolean {
    sync_ext_lock(map.mutex)
    let mutable swapped = false
    if key in map.data and map.data[key] == old_value then {
        map.data[key] = new_value
        swapped = true
    }
    sync_ext_unlock(map.mutex)
    return swapped
}

function sync_ext_map_compare_and_delete<K, V>(mutable map: SyncMap<K, V>, key: K, old_value: V) -> boolean {
    sync_ext_lock(map.mutex)
    let mutable removed = false
    if key in map.data and map.data[key] == old_value then {
        when maps.remove(map.data, key) is {
            Option.some(value: _) => { }
            Option.none => { }
        }
        removed = true
    }
    sync_ext_unlock(map.mutex)
    return removed
}

function sync_ext_map_range<K, V>(map: SyncMap<K, V>, visit: function(K, V) -> boolean) {
    let mutable entries: [(K, V)] = []
    sync_ext_lock(map.mutex)
    let keys = map.data.keys()
    let mutable index = 0
    while index < keys.length() {
        let key = keys[index]
        entries.push((key, map.data[key]))
        index += 1
    }
    sync_ext_unlock(map.mutex)
    index = 0
    while index < entries.length() {
        let (key, value) = entries[index]
        if not visit(key, value) then {
            return
        }
        index += 1
    }
}

function sync_ext_new_cond(locker: SyncMutex) -> SyncCond {
    return SyncCond(cond: _runtime_sync_new_condvar(), mutex: locker)
}

function sync_ext_cond_l(cond: SyncCond) -> SyncMutex {
    return cond.mutex
}

function sync_ext_cond_wait(cond: SyncCond) {
    let (status, payload) = _runtime_sync_condvar_wait(cond.cond, cond.mutex.handle)
    if status != 0 then {
        errors.panic("sync_ext: cond wait failed: " + string(payload))
    }
}

function sync_ext_cond_wait_timeout(cond: SyncCond, timeout: Duration) -> boolean {
    let (status, payload) = _runtime_sync_condvar_wait_timeout(cond.cond, cond.mutex.handle, timeout.nanoseconds)
    if status != 0 then {
        errors.panic("sync_ext: cond wait timeout failed: " + string(payload))
    }
    return payload
}

function sync_ext_cond_signal(cond: SyncCond) {
    _runtime_sync_condvar_notify_one(cond.cond)
}

function sync_ext_cond_broadcast(cond: SyncCond) {
    _runtime_sync_condvar_notify_all(cond.cond)
}

function sync_ext_new_pool<T>(factory: function() -> T) -> SyncPool<T> {
    let mutable items: [T] = []
    return SyncPool(mutex: sync.mutex(), items: items, factory: factory)
}

function sync_ext_pool_get<T>(mutable pool: SyncPool<T>) -> T {
    sync_ext_lock(pool.mutex)
    let mutable item = Option.none
    if pool.items.length() > 0 then {
        item = lists.pop(pool.items)
    }
    sync_ext_unlock(pool.mutex)
    when item is {
        Option.some(value: value) => { return value }
        Option.none => {
            let factory = pool.factory
            return factory()
        }
    }
}

function sync_ext_pool_put<T>(mutable pool: SyncPool<T>, value: T) {
    sync_ext_lock(pool.mutex)
    pool.items.push(value)
    sync_ext_unlock(pool.mutex)
}

record SyncOnceCell {
    mutex: SyncMutex,
    done: [boolean],
}

function sync_ext_new_once_cell() -> SyncOnceCell {
    let mutable done: [boolean] = [false]
    return SyncOnceCell(mutex: sync.mutex(), done: done)
}

function sync_ext_once_func(action: function() -> unit) -> function() -> unit {
    let mutable cell = sync_ext_new_once_cell()
    let run = function () -> unit {
        sync_ext_lock(cell.mutex)
        if not cell.done[0] then {
            try {
                action()
                cell.done[0] = true
                sync_ext_unlock(cell.mutex)
            } catch problem {
                sync_ext_unlock(cell.mutex)
                throw problem
            }
        } else {
            sync_ext_unlock(cell.mutex)
        }
    }
    return run
}

function sync_ext_once_value<T>(compute: function() -> T) -> function() -> T {
    let mutable cell = sync_ext_new_once_cell()
    let mutable cached: Option<T> = Option.none
    let run = function () -> T {
        sync_ext_lock(cell.mutex)
        if not cell.done[0] then {
            try {
                let value = compute()
                cached = Option.some(value: value)
                cell.done[0] = true
                sync_ext_unlock(cell.mutex)
            } catch problem {
                sync_ext_unlock(cell.mutex)
                throw problem
            }
        } else {
            sync_ext_unlock(cell.mutex)
        }
        when cached is {
            Option.some(value: value) => { return value }
            Option.none => { errors.panic("sync_ext: once value was not computed") }
        }
    }
    return run
}

function sync_ext_once_values<T, U>(compute: function() -> (T, U)) -> function() -> (T, U) {
    let mutable cell = sync_ext_new_once_cell()
    let mutable cached: Option<PairBox<T, U>> = Option.none
    let run = function () -> (T, U) {
        sync_ext_lock(cell.mutex)
        if not cell.done[0] then {
            try {
                let (first, second) = compute()
                cached = Option.some(value: PairBox(first: first, second: second))
                cell.done[0] = true
                sync_ext_unlock(cell.mutex)
            } catch problem {
                sync_ext_unlock(cell.mutex)
                throw problem
            }
        } else {
            sync_ext_unlock(cell.mutex)
        }
        when cached is {
            Option.some(value: pair) => { return (pair.first, pair.second) }
            Option.none => { errors.panic("sync_ext: once values were not computed") }
        }
    }
    return run
}

function sync_ext_wait_group_go(group: SyncWaitGroup, action: function() -> unit) {
    when sync.wait_group_add(group, 1) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { errors.panic(e.message) }
    }
    let worker = function () -> unit {
        try {
            action()
        } catch problem {
            when sync.wait_group_done(group) is {
                Result.ok(value: _) => { }
                Result.error(problem: _) => { }
            }
            throw problem
        }
        when sync.wait_group_done(group) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { errors.panic(e.message) }
        }
    }
    let handle = thread.spawn(worker)
    let (status, payload) = thread.detach(handle)
    if status != 0 then {
        errors.panic("sync_ext: cannot detach wait group worker: " + string(payload))
    }
}

record RWMutexRLocker {
    lock: SyncRwLock,
}

function sync_ext_rlocker(lock: SyncRwLock) -> RWMutexRLocker {
    return RWMutexRLocker(lock: lock)
}

function sync_ext_rlocker_lock(locker: RWMutexRLocker) -> Result<unit, Error> {
    return sync.rwlock_read_lock(locker.lock)
}

function sync_ext_rlocker_unlock(locker: RWMutexRLocker) -> Result<unit, Error> {
    return sync.rwlock_read_unlock(locker.lock)
}
