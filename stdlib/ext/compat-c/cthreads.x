// X standard library: C23 <threads.h> threading and synchronization (module
// cthreads)
//
// Library-level threads over the runtime thread handles, mutexes, condition
// variables and thread-local storage.  Each C object maps onto a real
// record:
//   * thrd_t        -> CThread reference (ThreadHandle from threadx)
//   * mtx_t         -> SyncMutex, optionally recursive or timed
//   * cnd_t         -> Condvar from threadx
//   * tss_t         -> TssKey holding a thread-local slot list (keyed by the
//                      runtime thread id)
//   * once_flag     -> SyncOnce with call_once over sync.once_begin/finish
// Return status codes are the C thrd_* constants.

module cthreads

import errors
import sync
import thread
import threadx
import time

alias ThrdStart = function() -> integer
alias TssDtor = function(integer) -> unit

constant CTHREADS_SUCCESS = 0
constant CTHREADS_ERROR = 1
constant CTHREADS_BUSY = 2
constant CTHREADS_TIMEDOUT = 3
constant CTHREADS_NOMEM = 4

constant CTHREADS_MTX_PLAIN = 0
constant CTHREADS_MTX_RECURSIVE = 1
constant CTHREADS_MTX_TIMED = 2

constant CTHREADS_TSS_DTOR_ITERATIONS = 4

record CThread {
    start: function() -> integer,
    result_slot: [integer],
    finished_slot: [boolean],
    detached_slot: [boolean],
    handle: [integer],
    started_slot: [boolean],
    joined_slot: [boolean],
    started: boolean,
}

record TssKey {
    index: integer,
    destructor: function(integer) -> unit,
}

record TssStore {
    values: [TssEntry],
}

record TssEntry {
    thread_id: integer,
    value: integer,
    active: boolean,
}

constant CTHREADS_MAX_TSS_KEYS = 64
constant CTHREADS_TSS_SLOTS: [TssStore] = []
constant CTHREADS_TSS_KEYS: [TssKey] = []

// Internal control-flow signal used to implement thrd_exit: thrown by
// cthreads_thrd_exit and caught by the thread start wrapper so the thread's
// result value becomes the exit argument.
choice ThrdExitSignal {
    thrd_exit_requested(value: integer),
}

// Runs the TSS destructors for the calling thread at thread exit, matching
// the C threads.h contract: for every key with an active non-zero value the
// value is cleared and the destructor is invoked (with the previous value);
// the pass repeats while destructors store new values, up to
// TSS_DTOR_ITERATIONS passes.
function cthreads_run_tss_destructors() {
    let me = thread.current_id()
    let mutable iteration = 0
    while iteration < CTHREADS_TSS_DTOR_ITERATIONS {
        let mutable ran_any = false
        let mutable k = 0
        while k < CTHREADS_TSS_SLOTS.length() {
            let mutable store = CTHREADS_TSS_SLOTS[k]
            let mutable i = 0
            while i < store.values.length() {
                if store.values[i].thread_id == me and store.values[i].active then {
                    let value = store.values[i].value
                    let mutable entry = store.values[i]
                    entry.active = false
                    store.values[i] = entry
                    if value != 0 and k < CTHREADS_TSS_KEYS.length() then {
                        let dtor = CTHREADS_TSS_KEYS[k].destructor
                        dtor(value)
                        ran_any = true
                    }
                }
                i += 1
            }
            k += 1
        }
        if not ran_any then {
            break
        }
        iteration += 1
    }
}

function cthreads_thread_start(body: function() -> integer, mutable result_slot: [integer], mutable finished_slot: [boolean]) -> integer {
    let mutable value = 0
    try {
        value = body()
    } catch problem {
        when problem is {
            ThrdExitSignal.thrd_exit_requested(value: exit_value) => {
                value = exit_value
            }
            _ => {
                cthreads_run_tss_destructors()
                finished_slot.push(true)
                throw problem
            }
        }
    }
    cthreads_run_tss_destructors()
    result_slot.push(value)
    finished_slot.push(true)
    return value
}

function cthreads_thrd_create(body: function() -> integer) -> Result<CThread, Error> {
    let mutable result_slot: [integer] = []
    let mutable finished_slot: [boolean] = []
    let mutable detached_slot: [boolean] = []
    let mutable handle_slot: [integer] = []
    let mutable started_slot: [boolean] = []
    let mutable joined_slot: [boolean] = []
    let runner = function () -> integer {
        return cthreads_thread_start(body, result_slot, finished_slot)
    }
    let spawned = threadx.spawn(runner)
    when spawned is {
        Result.ok(value: th) => {
            handle_slot.push(th.handle)
            started_slot.push(true)
            return Result.ok(value: CThread(
                start: body,
                result_slot: result_slot,
                finished_slot: finished_slot,
                detached_slot: detached_slot,
                handle: handle_slot,
                started_slot: started_slot,
                joined_slot: joined_slot,
                started: true))
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

// thrd_join: waits for the thread and stores its return value.  A detached
// or already joined thread yields thrd_error (reported as Result.error).
function cthreads_thrd_join(mutable thread: CThread, mutable result_slot: [integer]) -> Result<unit, Error> {
    if not thread.started then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "cthreads.thrd_join: thread was not started"))
    }
    let mutable detached = false
    if thread.detached_slot.length() > 0 then {
        if thread.detached_slot[0] then {
            detached = true
        }
    }
    if detached then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "cthreads.thrd_join: thread was detached"))
    }
    if thread.joined_slot.length() > 0 and thread.joined_slot[0] then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "cthreads.thrd_join: thread was already joined"))
    }
    if thread.handle.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "cthreads.thrd_join: missing thread handle"))
    }
    let th = ThreadHandle(handle: thread.handle[0])
    let joined = threadx.join(th)
    when joined is {
        Result.ok(value: _) => {
            thread.joined_slot.push(true)
            if thread.result_slot.length() > 0 then {
                result_slot.push(thread.result_slot[0])
            } else {
                result_slot.push(0)
            }
            return Result.ok(value: ())
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function cthreads_thrd_detach(mutable thread: CThread) -> Result<unit, Error> {
    if thread.detached_slot.length() > 0 and thread.detached_slot[0] then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "cthreads.thrd_detach: thread was already detached"))
    }
    if thread.joined_slot.length() > 0 and thread.joined_slot[0] then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "cthreads.thrd_detach: thread was already joined"))
    }
    if thread.handle.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "cthreads.thrd_detach: missing thread handle"))
    }
    let th = ThreadHandle(handle: thread.handle[0])
    when threadx.detach(th) is {
        Result.ok(value: _) => {
            thread.detached_slot.push(true)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function cthreads_thrd_equal(a: CThread, b: CThread) -> boolean {
    if a.handle.length() == 0 or b.handle.length() == 0 then {
        return false
    }
    return a.handle[0] == b.handle[0]
}

function cthreads_thrd_current() -> integer {
    return thread.current_id()
}

function cthreads_thrd_yield() {
    thread.yield()
}

// thrd_sleep: suspends the calling thread for duration seconds + nanoseconds.
// Returns 0 when the full duration elapsed, -1 for an invalid (negative or
// out-of-range nanosecond) duration, matching the C thrd_sleep status contract
// adapted to Result-free integer status.
function cthreads_thrd_sleep(seconds: float, nanoseconds: integer) -> integer {
    if nanoseconds < 0 or nanoseconds >= 1000000000 then {
        return -1
    }
    if seconds < 0.0 then {
        return -1
    }
    let whole_seconds = seconds as integer
    let fraction_seconds = seconds - (whole_seconds as float)
    let fraction_nanoseconds = (fraction_seconds * 1000000000.0) as integer
    let mut_total = whole_seconds * 1000000000 + fraction_nanoseconds + nanoseconds
    if mut_total < 0 then {
        return -1
    }
    thread.sleep(time.nanoseconds(mut_total))
    return 0
}

// thrd_exit: terminates the calling thread with result code res.  Implemented
// by throwing an internal ThrdExitSignal which the cthreads thread wrapper
// catches; the wrapper runs TSS destructors and publishes res as the thread's
// start-function return value (which thrd_join observes).  The trap function
// never returns in normal use.
function cthreads_thrd_exit(res: integer) -> integer {
    throw ThrdExitSignal.thrd_exit_requested(value: res)
}

// ---- mutexes --------------------------------------------------------------

record CMutex {
    mutex: SyncMutex,
    kind: integer,
    owner: [integer],
    depth: [integer],
}

function cthreads_mtx_init(kind: integer) -> Result<CMutex, Error> {
    if kind != 0 and kind != 1 and kind != 2 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cthreads.mtx_init: invalid mutex kind"))
    }
    let m = sync.mutex()
    return Result.ok(value: CMutex(
        mutex: m,
        kind: kind,
        owner: [0],
        depth: [0]))
}

function cthreads_mtx_lock(mutable m: CMutex) -> Result<unit, Error> {
    let me = thread.current_id()
    if m.kind == 1 and m.owner.length() > 0 and m.owner[0] == me then {
        m.depth[0] = m.depth[0] + 1
        return Result.ok(value: ())
    }
    when sync.mutex_lock(m.mutex) is {
        Result.ok(value: _) => {
            m.owner[0] = me
            m.depth[0] = 1
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function cthreads_mtx_trylock(mutable m: CMutex) -> Result<boolean, Error> {
    let me = thread.current_id()
    if m.kind == 1 and m.owner.length() > 0 and m.owner[0] == me then {
        m.depth[0] = m.depth[0] + 1
        return Result.ok(value: true)
    }
    when sync.mutex_try_lock(m.mutex) is {
        Result.ok(value: locked) => {
            if locked then {
                m.owner[0] = me
                m.depth[0] = 1
            }
            return Result.ok(value: locked)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

// mtx_timedlock: waits until an absolute C TIME_UTC timespec (seconds since
// the Unix epoch plus nanoseconds) has elapsed.  The runtime condition
// variable timed wait is relative, so the absolute deadline is converted to
// a relative duration using the wall clock.
function cthreads_mtx_timedlock(mutable m: CMutex, timeout_seconds: integer, timeout_nanoseconds: integer) -> Result<boolean, Error> {
    let me = thread.current_id()
    if m.kind == 1 and m.owner.length() > 0 and m.owner[0] == me then {
        m.depth[0] = m.depth[0] + 1
        return Result.ok(value: true)
    }
    let now_ns = _runtime_time_wall_ns()
    let deadline_ns = timeout_seconds * 1000000000 + timeout_nanoseconds
    let remaining_ns = deadline_ns - now_ns
    if remaining_ns <= 0 then {
        return Result.ok(value: false)
    }
    // Use a bounded spin on try_lock while waiting; this avoids keeping the
    // runtime lock while still allowing the deadline to be honoured.
    let start = time.monotonic()
    let mutable locked = false
    let mutex = m.mutex
    loop {
        when sync.mutex_try_lock(mutex) is {
            Result.ok(value: got) => {
                if got then {
                    locked = true
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if locked then {
            break
        }
        let elapsed = time.since(start).nanoseconds
        if elapsed >= remaining_ns then {
            break
        }
        thread.yield()
    }
    if not locked then {
        return Result.ok(value: false)
    }
    m.owner[0] = me
    m.depth[0] = 1
    return Result.ok(value: true)
}

function cthreads_mtx_unlock(mutable m: CMutex) -> Result<unit, Error> {
    let me = thread.current_id()
    if m.owner.length() > 0 and m.owner[0] == me and m.depth.length() > 0 then {
        if m.depth[0] > 1 then {
            m.depth[0] = m.depth[0] - 1
            return Result.ok(value: ())
        }
        m.depth[0] = 0
        m.owner[0] = 0
    }
    return sync.mutex_unlock(m.mutex)
}

function cthreads_mtx_destroy(m: CMutex) -> Result<unit, Error> {
    return sync.mutex_destroy(m.mutex)
}

// ---- condition variables --------------------------------------------------

record CCond {
    cond: Condvar,
}

function cthreads_cnd_init() -> CCond {
    return CCond(cond: threadx.condvar_new())
}

function cthreads_cnd_wait(mutable c: CCond, mutex: CMutex) -> Result<unit, Error> {
    return threadx.condvar_wait(c.cond, mutex.mutex)
}

function cthreads_cnd_timedwait(mutable c: CCond, mutex: CMutex, timeout_seconds: integer, timeout_nanoseconds: integer) -> Result<boolean, Error> {
    let now_ns = _runtime_time_wall_ns()
    let deadline_ns = timeout_seconds * 1000000000 + timeout_nanoseconds
    let remaining_ns = deadline_ns - now_ns
    if remaining_ns <= 0 then {
        return Result.ok(value: false)
    }
    return threadx.condvar_wait_timeout(c.cond, mutex.mutex, time.nanoseconds(remaining_ns))
}

function cthreads_cnd_signal(c: CCond) {
    threadx.condvar_notify_one(c.cond)
}

function cthreads_cnd_broadcast(c: CCond) {
    threadx.condvar_notify_all(c.cond)
}

function cthreads_cnd_destroy(c: CCond) -> Result<unit, Error> {
    let (status, payload) = _runtime_sync_destroy(c.cond.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

// ---- thread-local storage -------------------------------------------------

// Allocates a new TSS key.  Values stored with tss_set are kept per key and
// per runtime thread id in CTHREADS_TSS_SLOTS; destructors run when the
// thread exits (tss_delete runs the destructor for the calling thread).
function cthreads_tss_create(destructor: function(integer) -> unit) -> Result<TssKey, Error> {
    let index = CTHREADS_TSS_SLOTS.length()
    if index >= CTHREADS_MAX_TSS_KEYS then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cthreads.tss_create: no TSS keys available"))
    }
    let mutable entries: [TssEntry] = []
    CTHREADS_TSS_SLOTS.push(TssStore(values: entries))
    let created = TssKey(index: index, destructor: destructor)
    CTHREADS_TSS_KEYS.push(created)
    return Result.ok(value: created)
}

function cthreads_tss_set(key: TssKey, value: integer) -> Result<unit, Error> {
    if key.index < 0 or key.index >= CTHREADS_TSS_SLOTS.length() then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cthreads.tss_set: invalid key"))
    }
    let me = thread.current_id()
    let mutable store = CTHREADS_TSS_SLOTS[key.index]
    let mutable found = false
    let mutable i = 0
    while i < store.values.length() {
        if store.values[i].thread_id == me then {
            let mutable entry = store.values[i]
            entry.value = value
            entry.active = true
            store.values[i] = entry
            found = true
        }
        i += 1
    }
    if not found then {
        store.values.push(TssEntry(thread_id: me, value: value, active: true))
    }
    return Result.ok(value: ())
}

function cthreads_tss_get(key: TssKey) -> Option<integer> {
    if key.index < 0 or key.index >= CTHREADS_TSS_SLOTS.length() then {
        return Option.none
    }
    let me = thread.current_id()
    let mutable store = CTHREADS_TSS_SLOTS[key.index]
    let mutable i = 0
    while i < store.values.length() {
        if store.values[i].thread_id == me and store.values[i].active then {
            return Option.some(value: store.values[i].value)
        }
        i += 1
    }
    return Option.none
}

function cthreads_tss_delete(key: TssKey) -> Result<unit, Error> {
    if key.index < 0 or key.index >= CTHREADS_TSS_SLOTS.length() then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cthreads.tss_delete: invalid key"))
    }
    let me = thread.current_id()
    let mutable store = CTHREADS_TSS_SLOTS[key.index]
    let mutable i = 0
    while i < store.values.length() {
        if store.values[i].thread_id == me and store.values[i].active then {
            store.values[i].active = false
        }
        i += 1
    }
    return Result.ok(value: ())
}

// ---- call_once ------------------------------------------------------------

function cthreads_call_once(once: SyncOnce, func: function() -> unit) -> Result<unit, Error> {
    when sync.once_begin(once) is {
        Result.ok(value: should_run) => {
            if should_run then {
                func()
                when sync.once_finish(once) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}
