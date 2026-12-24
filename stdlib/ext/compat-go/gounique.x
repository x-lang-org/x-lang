// X standard library compatibility layer: Go unique (module gounique)
//
// unique.Make canonicalizes comparable values so repeated calls with an equal
// value return the same Handle.  X has no runtime type descriptors or
// structural record hashing, so this implementation canonicalizes values of
// the scalar comparable kinds exactly (string, integer, boolean, character,
// float) by interning them in a process-wide registry.  Values of other types
// (records, lists, maps, Bytes) are not interned; each call gets a fresh
// Handle that preserves the value, matching Handle.Value semantics but not
// deduplication.  Registry entries live for the lifetime of the process, as
// in Go's unique package.

module gounique

import errors
import maps

record GoUniqueHandle {
    value: any,
}

record GoUniqueRegistry {
    handles: {string: GoUniqueHandle},
}

constant GOUNIQUE_REGISTRY = GoUniqueRegistry(handles: {})

function gounique_key(value: any) -> Option<string> {
    if value is string then {
        return Option.some(value: "s:" + (value as string))
    }
    if value is integer then {
        return Option.some(value: "i:{value}")
    }
    if value is boolean then {
        return Option.some(value: "b:{value}")
    }
    if value is character then {
        let code = value as integer
        return Option.some(value: "c:{code}")
    }
    if value is float then {
        return Option.some(value: "f:{value}")
    }
    return Option.none
}

function gounique_registry_put(mutable registry: GoUniqueRegistry, key: string, handle: GoUniqueHandle) {
    registry.handles[key] = handle
}

function gounique_make(value: any) -> GoUniqueHandle {
    let key = gounique_key(value)
    when key is {
        Option.some(value: name) => {
            let existing = maps.get(GOUNIQUE_REGISTRY.handles, name)
            when existing is {
                Option.some(value: found) => { return found }
                Option.none => {
                    let handle = GoUniqueHandle(value: value)
                    gounique_registry_put(GOUNIQUE_REGISTRY, name, handle)
                    return handle
                }
            }
        }
        Option.none => {
            return GoUniqueHandle(value: value)
        }
    }
}

function gounique_handle_value(handle: GoUniqueHandle) -> any {
    return handle.value
}
