module std.sync

import std.unsafe

function runtime_randn(n: uint32) -> uint32 {
    return GoRandn(n)
}

function runtime_register_pool_cleanup(cleanup: () -> unit) {
    GoRegisterPoolCleanup(cleanup)
}

function runtime_proc_pin() -> integer {
    return GoProcPin()
}

function runtime_proc_unpin() {
    GoProcUnpin()
}

function runtime_semacquire(s: &uint32) {
    GoSemacquire(s)
}

function runtime_semacquire_wait_group(s: &uint32, synctest_durable: boolean) {
    GoSemacquireWaitGroup(s, synctest_durable)
}

function runtime_semacquire_rw_mutex_r(s: &uint32, lifo: boolean, skipframes: integer) {
    GoSemacquireRWMutexR(s, lifo, skipframes)
}

function runtime_semacquire_rw_mutex(s: &uint32, lifo: boolean, skipframes: integer) {
    GoSemacquireRWMutex(s, lifo, skipframes)
}

function runtime_semrelease(s: &uint32, handoff: boolean, skipframes: integer) {
    GoSemrelease(s, handoff, skipframes)
}

function runtime_notify_list_add(l: &NotifyList) -> uint32 {
    return GoNotifyListAdd(l as unsafe::Pointer)
}

function runtime_notify_list_wait(l: &NotifyList, t: uint32) {
    GoNotifyListWait(l as unsafe::Pointer, t)
}

function runtime_notify_list_notify_all(l: &NotifyList) {
    GoNotifyListNotifyAll(l as unsafe::Pointer)
}

function runtime_notify_list_notify_one(l: &NotifyList) {
    GoNotifyListNotifyOne(l as unsafe::Pointer)
}

function runtime_notify_list_check(size: uintptr) {
    GoNotifyListCheck(size)
}

function throw(s: string) {
    GoThrow(s)
}

function fatal(s: string) {
    GoFatal(s)
}
