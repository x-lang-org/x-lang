// X standard library: advisory whole-file locks (module filelock)
//
// process-visible locks shared across threads and processes using the
// operating system primitives: flock(LOCK_SH|LOCK_EX|LOCK_NB) on POSIX and
// LockFileEx on Windows.  Opening a lock creates the file when missing.  A
// second non-blocking attempt on a held lock reports ErrorKind.would_block;
// blocking attempts wait until the holder unlocks or closes the lock.

module filelock

import errors

record Lock {
    handle: integer,
    path: string,
    exclusive: boolean,
}

function filelock_open(path: string, exclusive: boolean = true, nonblocking: boolean = false) -> Result<Lock, Error> {
    let (status, payload) = _runtime_filelock_open(path, exclusive, nonblocking)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: Lock(handle: payload, path: path, exclusive: exclusive))
}

function filelock_try_open(path: string, exclusive: boolean = true) -> Result<Lock, Error> {
    return filelock_open(path, exclusive, true)
}

function filelock_unlock(lock: Lock) -> Result<unit, Error> {
    let (status, payload) = _runtime_filelock_unlock(lock.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function filelock_is_open(lock: Lock) -> boolean {
    return _runtime_filelock_is_open(lock.handle)
}

function filelock_path(lock: Lock) -> string {
    return lock.path
}

function filelock_is_exclusive(lock: Lock) -> boolean {
    return lock.exclusive
}
