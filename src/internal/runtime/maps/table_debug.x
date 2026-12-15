// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/runtime/maps/table_debug.x
module maps

import internal.abi
import unsafe

const DEBUG_LOG_inner = false

function (mutable t: &Table).check_invariants(mutable typ: &abi::MapType, m: &Map) {
    if not DEBUG_LOG_inner {
        return
    }
    let mutable used: uint16 = 0
    let mutable deleted: uint16 = 0
    let mutable empty: uint16 = 0
    {
        let mutable i = 0 as uint64
        while i <= t.groups.length_mask {
            let mutable g = t.groups.group(typ, i)
            {
                let mutable j = 0 as uintptr
                while j < abi::MAP_GROUP_SLOTS {
                    let c = g.ctrls().get(j)
                    when {
                        c == CTRL_DELETED => {
                            deleted += 1
                        }
                        c == CTRL_EMPTY => {
                            empty += 1
                        }
                        _ => {
                            used += 1
                            let mutable key = g.key(typ, j)
                            if typ.indirect_key() {
                                key = *(key as &unsafe::Pointer)
                            }
                            if not typ.key.equal(key, key) {
                                j += 1
                                continue
                            }
                            {
                                let (_, ok) = t.get(typ, m, key)
                                if not ok {
                                    let hash = typ.hasher(key, m.seed)
                                    print("invariant failed: slot(", i, "/", j, "): key ")
                                    dump(key, typ.key.size_)
                                    print(" not found [hash=", hash, ", h2=", h2(hash), " h1=", h1(hash), "]\n")
                                    t.print(typ, m)
                                    panic("invariant failed: slot: key not found")
                                }
                            }
                        }
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
    if used != t.used_field {
        print("invariant failed: found ", used, " used slots, but used count is ", t.used_field, "\n")
        t.print(typ, m)
        panic("invariant failed: found mismatched used slot count")
    }
    let growth_left = t.capacity * MAX_AVG_GROUP_LOAD_inner / abi::MAP_GROUP_SLOTS - t.used_field - deleted
    if growth_left != t.growth_left_field {
        print("invariant failed: found ", t.growth_left_field, " growthLeft, but expected ", growth_left, "\n")
        t.print(typ, m)
        panic("invariant failed: found mismatched growthLeft")
    }
    if deleted != t.tombstones() {
        print("invariant failed: found ", deleted, " tombstones, but expected ", t.tombstones(), "\n")
        t.print(typ, m)
        panic("invariant failed: found mismatched tombstones")
    }
    if empty == 0 {
        print("invariant failed: found no empty slots (violates probe invariant)\n")
        t.print(typ, m)
        panic("invariant failed: found no empty slots (violates probe invariant)")
    }
}

export function (mutable t: &Table).print(typ: &abi::MapType, m: &Map) {
    print("table{\n\tindex: ", t.index, "\n\tlocalDepth: ", t.local_depth, "\n\tcapacity: ", t.capacity, "\n\tused: ", t.used_field, "\n\tgrowthLeft: ", t.growth_left_field, "\n\tgroups:\n")
    {
        let mutable i = 0 as uint64
        while i <= t.groups.length_mask {
            print("\t\tgroup ", i, "\n")
            let mutable g = t.groups.group(typ, i)
            let mutable ctrls = g.ctrls()
            {
                let mutable j = 0 as uintptr
                while j < abi::MAP_GROUP_SLOTS {
                    print("\t\t\tslot ", j, "\n")
                    let c = ctrls.get(j)
                    print("\t\t\t\tctrl ", c)
                    when c is {
                        CTRL_EMPTY => {
                            print(" (empty)\n")
                        }
                        CTRL_DELETED => {
                            print(" (deleted)\n")
                        }
                        _ => {
                            print("\n")
                        }
                    }
                    print("\t\t\t\tkey  ")
                    dump(g.key(typ, j), typ.key.size_)
                    println("")
                    print("\t\t\t\telem ")
                    dump(g.elem(typ, j), typ.elem.size_)
                    println("")
                    j += 1
                }
            }
            i += 1
        }
    }
}

// TODO(prattmic): not in hex because print doesn't have a way to print in hex
// outside the runtime.
function dump(mutable ptr: unsafe::Pointer, mutable size: uintptr) {
    while size > 0 {
        print(*(ptr as &byte), " ")
        ptr = ((ptr as uintptr) + 1) as unsafe::Pointer
        size -= 1
    }
}
