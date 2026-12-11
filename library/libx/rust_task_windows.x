import memory

external "c" function AcquireSRWLockExclusive(lock: *()) -> unit
external "c" function ReleaseSRWLockExclusive(lock: *()) -> unit
external "c" function SleepConditionVariableSRW(wake: *(), lock: *(), timeout: c_int, flags: c_int) -> c_int
external "c" function WakeAllConditionVariable(wake: *()) -> unit
external "c" function CreateThread(attributes: *(), stack: integer, entry: (*()) -> c_int, data: *(), flags: c_int, id: *()) -> *()
external "c" function WaitForSingleObject(handle: *(), timeout: c_int) -> c_int
external "c" function CloseHandle(handle: *()) -> c_int

function libx_task_new_lock() -> *() { return calloc(1, 8) }
function libx_task_new_wake() -> *() { return calloc(1, 8) }
function libx_task_free_lock(lock: *()) -> unit { free(lock) }
function libx_task_free_wake(wake: *()) -> unit { free(wake) }
function libx_task_lock(lock: *()) -> unit { AcquireSRWLockExclusive(lock) }
function libx_task_unlock(lock: *()) -> unit { ReleaseSRWLockExclusive(lock) }

function libx_task_wait(wake: *(), lock: *()) -> unit {
    SleepConditionVariableSRW(wake, lock, -1 as c_int, 0 as c_int)
}

function libx_task_wake(wake: *()) -> unit { WakeAllConditionVariable(wake) }

function libx_task_entry(data: *()) -> c_int {
    libx_task_worker(data)
    return 0 as c_int
}

function libx_task_start(slot: *(), data: *()) -> boolean {
    let handle = CreateThread(null, 0, libx_task_entry, data, 0 as c_int, null)
    let cell = slot as LibxTaskHandle
    cell.value = handle
    return handle != null
}

function libx_task_join(slot: *()) -> unit {
    let handle = (slot as LibxTaskHandle).value
    WaitForSingleObject(handle, -1 as c_int)
    CloseHandle(handle)
}
