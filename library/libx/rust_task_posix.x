import memory

external "c" function pthread_mutex_init(lock: *(), attributes: *()) -> c_int
external "c" function pthread_mutex_destroy(lock: *()) -> c_int
external "c" function pthread_mutex_lock(lock: *()) -> c_int
external "c" function pthread_mutex_unlock(lock: *()) -> c_int
external "c" function pthread_cond_init(wake: *(), attributes: *()) -> c_int
external "c" function pthread_cond_destroy(wake: *()) -> c_int
external "c" function pthread_cond_wait(wake: *(), lock: *()) -> c_int
external "c" function pthread_cond_broadcast(wake: *()) -> c_int
external "c" function pthread_create(handle: *(), attributes: *(), entry: (*()) -> *(), data: *()) -> c_int
external "c" function pthread_join(handle: *(), result: *()) -> c_int

// Opaque storage for pthread_mutex_t and pthread_cond_t on the supported
// 64-bit Linux and macOS targets. libc initializes each object in place.
function libx_task_new_lock() -> *() {
    let lock = calloc(1, 128)
    if lock == null { return null }
    if (pthread_mutex_init(lock, null) as integer) != 0 { free(lock); return null }
    return lock
}

function libx_task_new_wake() -> *() {
    let wake = calloc(1, 128)
    if wake == null { return null }
    if (pthread_cond_init(wake, null) as integer) != 0 { free(wake); return null }
    return wake
}

function libx_task_free_lock(lock: *()) -> unit {
    if lock != null { pthread_mutex_destroy(lock); free(lock) }
}

function libx_task_free_wake(wake: *()) -> unit {
    if wake != null { pthread_cond_destroy(wake); free(wake) }
}

function libx_task_lock(lock: *()) -> unit { pthread_mutex_lock(lock) }
function libx_task_unlock(lock: *()) -> unit { pthread_mutex_unlock(lock) }
function libx_task_wait(wake: *(), lock: *()) -> unit { pthread_cond_wait(wake, lock) }
function libx_task_wake(wake: *()) -> unit { pthread_cond_broadcast(wake) }

function libx_task_entry(data: *()) -> *() {
    libx_task_worker(data)
    return null
}

function libx_task_start(slot: *(), data: *()) -> boolean {
    return (pthread_create(slot, null, libx_task_entry, data) as integer) == 0
}

function libx_task_join(slot: *()) -> unit {
    pthread_join((slot as LibxTaskHandle).value, null)
}
