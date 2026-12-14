external "c" function _aligned_malloc(size: integer, alignment: integer) -> *()
external "c" function _aligned_free(pointer: *()) -> unit

function libx_rc_allocate_aligned(size: integer) -> *() {
    return _aligned_malloc(size, 16)
}

function libx_rc_free_aligned(pointer: *()) -> unit {
    _aligned_free(pointer)
}

external "c" function AcquireSRWLockExclusive(lock: *()) -> unit
external "c" function ReleaseSRWLockExclusive(lock: *()) -> unit

// A Windows SRWLOCK is a pointer-sized, zero-initialized word.
let mutable rc_registry_lock: *()
let mutable rc_debug_lock: *()

function x_libx_rc_lock() -> unit { AcquireSRWLockExclusive(address_of(rc_registry_lock)) }
function x_libx_rc_unlock() -> unit { ReleaseSRWLockExclusive(address_of(rc_registry_lock)) }
export function x_libx_rc_debug_lock() -> unit { AcquireSRWLockExclusive(address_of(rc_debug_lock)) }
export function x_libx_rc_debug_unlock() -> unit { ReleaseSRWLockExclusive(address_of(rc_debug_lock)) }

external "c" function _write(fd: c_int, data: *(), size: c_int) -> c_int

function libx_rc_stderr(data: *(), size: integer) -> unit {
    _write(2 as c_int, data, size as c_int)
}

let mutable libx_arena_srw: *()

function libx_arena_lock() -> unit { AcquireSRWLockExclusive(address_of(libx_arena_srw)) }
function libx_arena_unlock() -> unit { ReleaseSRWLockExclusive(address_of(libx_arena_srw)) }
