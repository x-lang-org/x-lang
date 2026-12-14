module std.internal.runtime.maps

import std.internal.abi
import std.unsafe

function type_string(typ: &abi::Type) -> string {
    return ""
}

function mem_hash_aes(p: unsafe::Pointer, h: uintptr, s: uintptr) -> uintptr {
    return mem_hash_fallback(p, h, s)
}

function mem_hash32_aes(k: uint32, h: uintptr) -> uintptr {
    return mem_hash32_fallback(k, h)
}

function mem_hash64_aes(k: uint64, h: uintptr) -> uintptr {
    return mem_hash64_fallback(k, h)
}

function fatal(s: string) {
    panic(s)
}

function bootstrap_rand() -> uint64 {
    return 0x9e3779b97f4a7c15
}

function rand() -> uint64 {
    return 0x9e3779b97f4a7c15
}

function typedmemmove(typ: &abi::Type, dst: unsafe::Pointer, src: unsafe::Pointer) {}

function typedmemclr(typ: &abi::Type, ptr: unsafe::Pointer) {}

function newarray(typ: &abi::Type, n: integer) -> unsafe::Pointer {
    return nil
}

function newobject(typ: &abi::Type) -> unsafe::Pointer {
    return nil
}

function check_masks_and_shifts_alignment() -> boolean {
    return true
}
