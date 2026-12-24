// X standard library compatibility layer: Go weak (module goweak)
//
// Go's weak.Pointer holds a reference that does not keep its value alive.
// The X runtime uses a mark-sweep collector without weak-reference or
// ephemeron support, so a true weak pointer cannot be built in the standard
// library.  GoWeakPointer therefore holds a strong reference: Make accepts a
// pointer-like value and Value returns it for as long as the handle is alive.
// This preserves the API shape and Value's "live value" result while being
// explicit that collection is deferred until the handle itself is unreachable
// (strictly stronger retention than Go, never premature collection).

module goweak

import errors

record GoWeakPointer {
    value: any,
    present: boolean,
}

function goweak_make(value: any) -> GoWeakPointer {
    return GoWeakPointer(value: value, present: value is any)
}

function goweak_pointer_value(pointer: GoWeakPointer) -> Option<any> {
    if pointer.present and pointer.value is any then {
        return Option.some(value: pointer.value)
    }
    return Option.none
}

function goweak_pointer_clear(mutable pointer: GoWeakPointer) {
    pointer.present = false
}
