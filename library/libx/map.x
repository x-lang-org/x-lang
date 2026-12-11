class LibxMap {
    public let keys: [string]
    public let mutable values: [integer]
}

// Option uses the same [tag, payload] representation as generated matches.
function libx_map_option(tag: integer, payload: integer) -> *() {
    return [tag, payload] as *()
}

export function x_map_new() -> *() {
    return LibxMap([] as [string], [] as [integer]) as *()
}

function libx_map_find(map: LibxMap, key: string) -> integer {
    if (map as *()) == null || (key as *()) == null {
        return -1
    }
    for i in 0..map.keys.length() {
        if map.keys[i] == key {
            return i
        }
    }
    return -1
}

export function x_map_get(ptr: *(), key: string) -> *() {
    let map = ptr as LibxMap
    let index = libx_map_find(map, key)
    if index < 0 {
        return libx_map_option(0, 0)
    }
    return libx_map_option(1, map.values[index])
}

export function x_map_put(ptr: *(), key: string, value: integer) -> *() {
    let map = ptr as LibxMap
    let index = libx_map_find(map, key)
    if index >= 0 {
        let previous = map.values[index]
        map.values[index] = value
        return libx_map_option(1, previous)
    }
    map.keys.push(x_str_concat(key, ""))
    map.values.push(value)
    return libx_map_option(0, 0)
}
