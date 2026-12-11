import memory

class LibxTaskHandle {
    public let mutable value: *()
}

class LibxTaskPool {
    public let handles: *()
    public let lock: *()
    public let wake: *()
    public let mutable workers: integer
    public let mutable running: integer
    public let mutable active: integer
    public let mutable callback: (integer, integer, *()) -> unit
    public let mutable data: *()
    public let mutable count: integer
    public let mutable grain: integer
    public let mutable next_chunk: integer
    public let mutable total_chunks: integer
    public let mutable done: integer
}

function libx_task_handle(pool: LibxTaskPool, index: integer) -> *() {
    return libx_offset(pool.handles, index * 8)
}

// Called with a claimed chunk. The job fields are stable until done reaches total.
function libx_task_run_chunk(pool: LibxTaskPool, chunk: integer) -> unit {
    let begin = chunk * pool.grain
    let remaining = pool.count - begin
    let end = if pool.grain < remaining { begin + pool.grain } else { pool.count }
    let callback = pool.callback
    callback(begin, end, pool.data)
    libx_task_lock(pool.lock)
    pool.done = pool.done + 1
    if pool.done == pool.total_chunks { libx_task_wake(pool.wake) }
    libx_task_unlock(pool.lock)
}

function libx_task_worker(pointer: *()) -> unit {
    let pool = pointer as LibxTaskPool
    while true {
        libx_task_lock(pool.lock)
        while pool.next_chunk >= pool.total_chunks && pool.running != 0 {
            libx_task_wait(pool.wake, pool.lock)
        }
        if pool.running == 0 {
            libx_task_unlock(pool.lock)
            return
        }
        let chunk = pool.next_chunk
        pool.next_chunk = chunk + 1
        libx_task_unlock(pool.lock)
        libx_task_run_chunk(pool, chunk)
    }
}

export function x_task_pool_create(threads: integer) -> *() {
    let count = if threads <= 1 { 0 } else if threads > 64 { 63 } else { threads - 1 }
    let handles = calloc(if count == 0 { 1 } else { count }, 8)
    if handles == null { return null }
    let lock = libx_task_new_lock()
    let wake = libx_task_new_wake()
    if lock == null || wake == null {
        libx_task_free_lock(lock)
        libx_task_free_wake(wake)
        free(handles)
        return null
    }
    let pool = LibxTaskPool(handles, lock, wake, 0, 1, 0, null, null, 0, 1, 0, 0, 0)
    for i in 0..count {
        if !libx_task_start(libx_task_handle(pool, i), pool as *()) { break }
        pool.workers = pool.workers + 1
    }
    return pool as *()
}

export function x_task_pool_parallel_for(pointer: *(), count: integer, requested_grain: integer, callback: (integer, integer, *()) -> unit, data: *()) -> unit {
    if count <= 0 || callback == null { return }
    let pool = pointer as LibxTaskPool
    if pointer == null || pool.workers == 0 {
        callback(0, count, data)
        return
    }

    libx_task_lock(pool.lock)
    while pool.active != 0 { libx_task_wait(pool.wake, pool.lock) }
    pool.active = 1
    pool.callback = callback
    pool.data = data
    pool.count = count
    pool.grain = if requested_grain < 1 { 1 } else { requested_grain }
    pool.next_chunk = 0
    pool.total_chunks = 1 + (count - 1) / pool.grain
    pool.done = 0
    libx_task_wake(pool.wake)
    libx_task_unlock(pool.lock)

    while true {
        libx_task_lock(pool.lock)
        if pool.next_chunk >= pool.total_chunks {
            while pool.done < pool.total_chunks { libx_task_wait(pool.wake, pool.lock) }
            pool.active = 0
            libx_task_wake(pool.wake)
            libx_task_unlock(pool.lock)
            return
        }
        let chunk = pool.next_chunk
        pool.next_chunk = chunk + 1
        libx_task_unlock(pool.lock)
        libx_task_run_chunk(pool, chunk)
    }
}

export function x_task_pool_destroy(pointer: *()) -> unit {
    if pointer == null { return }
    let pool = pointer as LibxTaskPool
    libx_task_lock(pool.lock)
    while pool.active != 0 { libx_task_wait(pool.wake, pool.lock) }
    pool.running = 0
    libx_task_wake(pool.wake)
    libx_task_unlock(pool.lock)
    for i in 0..pool.workers {
        libx_task_join(libx_task_handle(pool, i))
    }
    libx_task_free_lock(pool.lock)
    libx_task_free_wake(pool.wake)
    free(pool.handles)
    free(pointer)
}
