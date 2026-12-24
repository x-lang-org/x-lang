// X standard library: remaining std.fs path component iterator and Windows
// path-type helpers (module zfsalg).

module zfsalg

import path
import strings

record ZigWindowsPath2 {
    value: string,
    kind: string,
}

record ZigPathComponentIterator {
    components: [string],
    index: integer,
}

function zfsalg_component_iterator_new(value: string) -> ZigPathComponentIterator {
    return ZigPathComponentIterator(components: path.components(value), index: 0)
}
function zfsalg_component_iterator_peek_next(iter: ZigPathComponentIterator) -> Option<string> {
    if iter.index < 0 or iter.index >= iter.components.length() then { return Option.none }
    return Option.some(value: iter.components[iter.index])
}
function zfsalg_component_iterator_peek_previous(iter: ZigPathComponentIterator) -> Option<string> {
    if iter.index <= 0 or iter.index > iter.components.length() then { return Option.none }
    return Option.some(value: iter.components[iter.index - 1])
}
function zfsalg_component_iterator_previous(iter: ZigPathComponentIterator) -> (Option<string>, ZigPathComponentIterator) {
    if iter.index <= 0 or iter.index > iter.components.length() then {
        return (Option.none, iter)
    }
    let next_index = iter.index - 1
    return (Option.some(value: iter.components[next_index]), ZigPathComponentIterator(components: iter.components, index: next_index))
}

function zfsalg_get_win32_path_type(value: string) -> string {
    if value.length() == 0 then { return "relative" }
    if strings.starts_with(value, "\\\\") then { return "unc_absolute" }
    if value.length() >= 2 then {
        let c0 = value[from 0 until 1]
        let c1 = value[from 1 until 2]
        if c1 == ":" and (c0 >= "A" and c0 <= "Z" or c0 >= "a" and c0 <= "z") then {
            if value.length() >= 3 then {
                let c2 = value[from 2 until 3]
                if c2 == "\\" or c2 == "/" then { return "drive_absolute" }
            }
            return "drive_relative"
        }
    }
    if strings.starts_with(value, "\\") or strings.starts_with(value, "/") then { return "rooted" }
    return "relative"
}
function zfsalg_windows_path2_new(value: string) -> ZigWindowsPath2 {
    return ZigWindowsPath2(value: value, kind: zfsalg_get_win32_path_type(value))
}
