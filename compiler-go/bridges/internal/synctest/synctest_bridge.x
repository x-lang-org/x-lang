module std.internal.synctest

import std.unsafe

export function run(f: () -> unit) {
    f()
}

export function wait() {}

export function is_in_bubble() -> boolean {
    return false
}

function associate_inner(p: unsafe::Pointer) -> integer {
    return 0
}

function disassociate_inner(b: unsafe::Pointer) {}

function is_associated_inner(p: unsafe::Pointer) -> boolean {
    return false
}

function acquire_inner() -> any {
    return nil
}

function release(b: any) {}

function in_bubble(b: any, f: () -> unit) {
    f()
}
