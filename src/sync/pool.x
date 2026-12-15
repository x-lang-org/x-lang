// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/sync/pool.x
module sync

import internal.race
import internal.runtime.atomic as rtatomic
import runtime
import sync.atomic
import unsafe

// A Pool is a set of temporary objects that may be individually saved and
// retrieved.
// Any item stored in the Pool may be removed automatically at any time without
// notification. If the Pool holds the only reference when this happens, the
// item might be deallocated.
// A Pool is safe for use by multiple tasks simultaneously.
// Pool's purpose is to cache allocated but unused items for later reuse,
// relieving pressure on the garbage collector. That is, it makes it easy to
// build efficient, thread-safe free lists. However, it is not suitable for all
// free lists.
// An appropriate use of a Pool is to manage a group of temporary items
// silently shared among and potentially reused by concurrent independent
// clients of a package. Pool provides a way to amortize allocation overhead
// across many clients.
// An example of good use of a Pool is in the fmt package, which maintains a
// dynamically-sized store of temporary output buffers. The store scales under
// load (when many tasks are actively printing) and shrinks when
// quiescent.
// On the other hand, a free list maintained as part of a short-lived object is
// not a suitable use for a Pool, since the overhead does not amortize well in
// that scenario. It is more efficient to have such objects implement their own
// free list.
// A Pool must not be copied after first use.
// In the terminology of [the Go memory model], a call to Put(x) “synchronizes before”
// a call to `Pool.get` returning that same value x.
// Similarly, a call to New returning x “synchronizes before”
// a call to Get returning that same value x.
// [the Go memory model]: https://go.dev/ref/mem
export struct Pool {
    no_copy: NoCopy,
    local: unsafe::Pointer,
    local_size: uintptr,
    victim: unsafe::Pointer,
    victim_size: uintptr,
    export new: () -> any,
}

// Local per-P Pool appendix.
struct PoolLocalInternal {
    private: any,
    shared: PoolChain,
}

struct PoolLocal {
    pool_local_internal: PoolLocalInternal,
    pad: [byte; 128 - unsafe::sizeof(PoolLocalInternal {}) % 128],
}

// from runtime
//x:linkname runtime_randn runtime.randn
extern function runtime_randn(n: uint32) -> uint32

//x:linkname pool_race_hash sync.poolRaceHash
let mutable pool_race_hash: [uint64; 128]

//x:linkname pool_race_addr sync.poolRaceAddr
// pool_race_addr returns an address to use as the synchronization point
// for race detector logic. We don't use the actual pointer stored in x
// directly, for fear of conflicting with other synchronization on that address.
// Instead, we hash the pointer to get an index into poolRaceHash.
// See discussion on golang.org/cl/31589.
function pool_race_addr(mutable x: any) -> unsafe::Pointer {
    let ptr = ((&x) as unsafe::Pointer as &[unsafe::Pointer; 2])[1] as uintptr
    let h = (((ptr as uint32 as uint64) * 0x85ebca6b) >> 16) as uint32
    return (&pool_race_hash[h % (pool_race_hash.length() as uint32)]) as unsafe::Pointer
}

// Pool.put adds x to the pool.
export function (mutable p: &Pool).put(x: any) {
    if x == nil {
        return
    }
    if race::ENABLED {
        if runtime_randn(4) == 0 {
            return
        }
        race::release_merge(pool_race_addr(x))
        race::disable()
    }
    let (mutable l, _) = p.pin()
    if l.pool_local_internal.private == nil {
        l.pool_local_internal.private = x
    } else {
        l.pool_local_internal.shared.push_head_inner(x)
    }
    runtime_proc_unpin_inner()
    if race::ENABLED {
        race::enable()
    }
}

// Pool.get selects an arbitrary item from the `Pool`, removes it from the
// Pool, and returns it to the caller.
// Get may choose to ignore the pool and treat it as empty.
// Callers should not assume any relation between values passed to `Pool.put` and
// the values returned by Get.
// If Get would otherwise return nil and p.New is non-nil, Get returns
// the result of calling p.New.
export function (mutable p: &Pool).get() -> any {
    if race::ENABLED {
        race::disable()
    }
    let (mutable l, pid) = p.pin()
    let mutable x = l.pool_local_internal.private
    l.pool_local_internal.private = nil
    if x == nil {
        (x, _) = l.pool_local_internal.shared.pop_head_inner()
        if x == nil {
            x = p.get_slow(pid)
        }
    }
    runtime_proc_unpin_inner()
    if race::ENABLED {
        race::enable()
        if x != nil {
            race::acquire(pool_race_addr(x))
        }
    }
    if x == nil and p.new != nil {
        x = p.new()
    }
    return x
}

function (mutable p: &Pool).get_slow(pid: integer) -> any {
    let mutable size = rtatomic::load_acquintptr(&p.local_size)
    let mutable locals = p.local
    {
        let mutable i = 0
        while i < size as integer {
            let mutable l = index_local(locals, (pid + i + 1) % (size as integer))
            {
                let (x, _) = l.pool_local_internal.shared.pop_tail_inner()
                if x != nil {
                    return x
                }
            }
            i += 1
        }
    }
    size = atomic::load_uintptr(&p.victim_size)
    if pid as uintptr >= size {
        return nil
    }
    locals = p.victim
    let mutable l = index_local(locals, pid)
    {
        let x = l.pool_local_internal.private
        if x != nil {
            l.pool_local_internal.private = nil
            return x
        }
    }
    {
        let mutable i = 0
        while i < size as integer {
            let mutable l = index_local(locals, (pid + i) % (size as integer))
            {
                let (x, _) = l.pool_local_internal.shared.pop_tail_inner()
                if x != nil {
                    return x
                }
            }
            i += 1
        }
    }
    atomic::store_uintptr(&p.victim_size, 0)
    return nil
}

// Pool.pin pins the current task to P, disables preemption and
// returns poolLocal pool for the P and the P's id.
// Caller must call runtime_procUnpin() when done with the pool.
function (mutable p: &Pool).pin() -> (&PoolLocal, integer) {
    if p == nil {
        panic("nil Pool")
    }
    let pid = runtime_proc_pin_inner()
    let s = rtatomic::load_acquintptr(&p.local_size)
    let l = p.local
    if pid as uintptr < s {
        return (index_local(l, pid), pid)
    }
    return p.pin_slow()
}

function (mutable p: &Pool).pin_slow() -> (&PoolLocal, integer) {
    runtime_proc_unpin_inner()
    all_pools_mu.lock()
    defer all_pools_mu.unlock()
    let pid = runtime_proc_pin_inner()
    let s = p.local_size
    let l = p.local
    if pid as uintptr < s {
        return (index_local(l, pid), pid)
    }
    if p.local == nil {
        all_pools = all_pools.appending(p)
    }
    let size = runtime::gomaxprocs(0)
    let mutable local = ([PoolLocal])::with_length(size)
    atomic::store_pointer(&p.local, (&local[0]) as unsafe::Pointer)
    rtatomic::store_reluintptr(&p.local_size, size as uintptr)
    return (&local[pid], pid)
}

// pool_cleanup should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/gopkg
// - github.com/songzhibin97/gkit
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname pool_cleanup sync.poolCleanup
function pool_cleanup() {
    for p in old_pools {
        p.victim = nil
        p.victim_size = 0
    }
    for p in all_pools {
        p.victim = p.local
        p.victim_size = p.local_size
        p.local = nil
        p.local_size = 0
    }
    (old_pools, all_pools) = (all_pools, nil)
}

//x:linkname all_pools_mu sync.allPoolsMu
let mutable all_pools_mu: Mutex

//x:linkname all_pools sync.allPools
// all_pools is the set of pools that have non-empty primary
// caches. Protected by either 1) allPoolsMu and pinning or 2)
// STW.
let mutable all_pools: [&Pool]

//x:linkname old_pools sync.oldPools
// old_pools is the set of pools that may have non-empty victim
// caches. Protected by STW.
let mutable old_pools: [&Pool]

function init() {
    runtime_register_pool_cleanup(pool_cleanup)
}

//x:linkname index_local sync.indexLocal
function index_local(l: unsafe::Pointer, i: integer) -> &PoolLocal {
    let lp = ((l as uintptr) + (i as uintptr) * unsafe::sizeof(PoolLocal {})) as unsafe::Pointer
    return lp as &PoolLocal
}

//x:linkname runtime_register_pool_cleanup sync.runtime_registerPoolCleanup
// Implemented in runtime.
extern function runtime_register_pool_cleanup(cleanup: () -> unit)

//x:linkname runtime_proc_pin_inner sync.runtime_procPin
extern function runtime_proc_pin_inner() -> integer

//x:linkname runtime_proc_unpin_inner sync.runtime_procUnpin
extern function runtime_proc_unpin_inner()
