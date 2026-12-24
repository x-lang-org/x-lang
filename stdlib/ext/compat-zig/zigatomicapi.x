// X standard library compatibility layer: Zig atomic helpers (module zigatomicapi)
//
// fetchMax/fetchMin/fetchNand/fetchSub/rmw implemented as genuine CAS loops
// over X's sync.AtomicInteger runtime primitives.

module zigatomicapi

import sync
import errors

function zigatomicapi_fetch_sub(atom: SyncAtomicInteger, delta: integer) -> Result<integer, Error> {
    return zigatomicapi_rmw(atom, function(old: integer) -> integer { return old - delta })
}

function zigatomicapi_fetch_max(atom: SyncAtomicInteger, value: integer) -> Result<integer, Error> {
    let mutable running = true
    while running {
        let loaded = sync_atomic_integer_load(atom)
        when loaded is {
            Result.error(problem: problem) => { return Result.error(problem: problem) }
            Result.ok(value: old) => {
                if old >= value then { return Result.ok(value: old) }
                let exchanged = sync_atomic_integer_compare_exchange(atom, old, value)
                when exchanged is {
                    Result.error(problem: problem) => { return Result.error(problem: problem) }
                    Result.ok(value: result) => {
                        if result.swapped then { return Result.ok(value: old) }
                    }
                }
            }
        }
    }
    return Result.ok(value: value)
}

function zigatomicapi_fetch_min(atom: SyncAtomicInteger, value: integer) -> Result<integer, Error> {
    let mutable running = true
    while running {
        let loaded = sync_atomic_integer_load(atom)
        when loaded is {
            Result.error(problem: problem) => { return Result.error(problem: problem) }
            Result.ok(value: old) => {
                if old <= value then { return Result.ok(value: old) }
                let exchanged = sync_atomic_integer_compare_exchange(atom, old, value)
                when exchanged is {
                    Result.error(problem: problem) => { return Result.error(problem: problem) }
                    Result.ok(value: result) => {
                        if result.swapped then { return Result.ok(value: old) }
                    }
                }
            }
        }
    }
    return Result.ok(value: value)
}

function zigatomicapi_fetch_nand(atom: SyncAtomicInteger, operand: integer) -> Result<integer, Error> {
    return zigatomicapi_rmw(atom, function(old: integer) -> integer { return ~(old & operand) })
}

function zigatomicapi_rmw(atom: SyncAtomicInteger, transform: function(integer) -> integer) -> Result<integer, Error> {
    let mutable running = true
    while running {
        let loaded = sync_atomic_integer_load(atom)
        when loaded is {
            Result.error(problem: problem) => { return Result.error(problem: problem) }
            Result.ok(value: old) => {
                let desired = transform(old)
                let exchanged = sync_atomic_integer_compare_exchange(atom, old, desired)
                when exchanged is {
                    Result.error(problem: problem) => { return Result.error(problem: problem) }
                    Result.ok(value: result) => {
                        if result.swapped then { return Result.ok(value: old) }
                    }
                }
            }
        }
    }
    return Result.ok(value: 0)
}
