// X 0.0.1 — test/fixedbugs/issue52279.dir/lib.x
module lib

export type FMap<K: Comparable, V: Comparable> = {K: V}

//x:noinline
export function (m: FMap<K, V>).flip() -> FMap<V, K> {
    let out = FMap<V, K>::new()
    return out
}

export type MyType = uint8

export const FIRST: MyType = 0

let type_strs = { FIRST: "FIRST" }

export function (self: MyType).string() -> string {
    return type_strs[self]
}
