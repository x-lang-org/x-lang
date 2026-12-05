module std.map
import std.types

external "c" function x_string_hash(s: string) -> integer

/// Key-value map (Swift Dictionary / Kotlin MutableMap).
///
/// Entries live in the public parallel arrays `keys`/`values` (insertion
/// order), and a separate open-addressing index maps a key hash to the
/// entry position.  The index is an implementation detail kept in sync by
/// `put`/`remove`; lookups probe 8-byte integer slots instead of comparing
/// every key.
export class Map {
    public let keys: [string]
    public let values: [any]

    /// Open-addressing slot array: entry index, or -1 for an empty slot.
    private let slots: [integer]
    /// Hash of each key, parallel to `keys` (avoids rehashing on rebuild).
    private let hashes: [integer]

    public new() {
        this.keys = [] as [string]
        this.values = [] as [any]
        this.slots = [] as [integer]
        this.hashes = [] as [integer]
        this.reset_index(8)
    }

    private function reset_index(capacity: integer) -> unit {
        this.slots = [] as [integer]
        let mutable i = 0
        while i < capacity {
            this.slots.push(-1)
            i = i + 1
        }
    }

    /// Rebuild the index for the current key count (capacity stays a power
    /// of two and at least twice the entry count).
    private function rebuild_index() -> unit {
        let n = this.keys.length()
        let mutable cap = 8
        while cap < n * 2 {
            cap = cap * 2
        }
        this.reset_index(cap)
        let mask = cap - 1
        let mutable i = 0
        while i < n {
            let h = this.hashes[i] as integer
            let mutable slot = h & mask
            while (this.slots[slot] as integer) >= 0 {
                slot = (slot + 1) & mask
            }
            this.slots[slot] = i
            i = i + 1
        }
    }

    /// Entry index for `key` with precomputed hash, or -1.
    private function find(key: string, h: integer) -> integer {
        let cap = this.slots.length()
        if cap == 0 {
            return -1
        }
        let mask = cap - 1
        let mutable slot = h & mask
        let mutable probes = 0
        while probes < cap {
            let idx = this.slots[slot] as integer
            if idx < 0 {
                return -1
            }
            if (this.keys[idx] as string) == key {
                return idx
            }
            slot = (slot + 1) & mask
            probes = probes + 1
        }
        -1
    }
}

/// Create an empty map.
export function empty() -> Map {
    Map()
}

/// Number of entries.
export function count(self: Map) -> integer {
    self.keys.length()
}

/// Alias for `count` (Kotlin `size` / Swift `count`).
export function len(self: Map) -> integer {
    count(self)
}

export function is_empty(self: Map) -> boolean {
    count(self) == 0
}

/// Look up `key`. Missing → `None`.
export function get(self: Map, key: string) -> Option<any> {
    let idx = self.find(key, x_string_hash(key))
    if idx < 0 {
        return None
    }
    Some(self.values[idx])
}

/// Insert or replace. Returns previous value if the key existed.
export function put(self: Map, key: string, value: any) -> Option<any> {
    let h = x_string_hash(key)
    let idx = self.find(key, h)
    if idx >= 0 {
        let old = self.values[idx]
        self.values[idx] = value
        return Some(old)
    }
    let n = self.keys.length()
    if (n + 1) * 2 > self.slots.length() {
        self.rebuild_index()
    }
    self.keys.push(key)
    self.values.push(value)
    self.hashes.push(h)
    let cap = self.slots.length()
    let mask = cap - 1
    let mutable slot = h & mask
    while (self.slots[slot] as integer) >= 0 {
        slot = (slot + 1) & mask
    }
    self.slots[slot] = n
    None
}

/// Remove `key`. Returns the removed value if present.
export function remove(self: Map, key: string) -> Option<any> {
    let idx = self.find(key, x_string_hash(key))
    if idx < 0 {
        return None
    }
    let old = self.values[idx]
    let last = self.keys.length() - 1
    // Compact by swapping with last (order of keys is not significant).
    if idx != last {
        self.keys[idx] = self.keys[last]
        self.values[idx] = self.values[last]
        self.hashes[idx] = self.hashes[last]
    }
    let mutable new_keys = [] as [string]
    let mutable new_values = [] as [any]
    let mutable new_hashes = [] as [integer]
    let mutable j = 0
    while j < last {
        new_keys.push(self.keys[j] as string)
        new_values.push(self.values[j])
        new_hashes.push(self.hashes[j] as integer)
        j = j + 1
    }
    self.keys = new_keys
    self.values = new_values
    self.hashes = new_hashes
    self.rebuild_index()
    Some(old)
}

export function contains_key(self: Map, key: string) -> boolean {
    self.find(key, x_string_hash(key)) >= 0
}

/// Value for `key`, or `default` when missing (Kotlin `getOrDefault`).
export function get_or_default(self: Map, key: string, default: any) -> any {
    match get(self, key) {
        Some(v) => v,
        None => default,
    }
}

export function clear(self: Map) -> unit {
    self.keys = [] as [string]
    self.values = [] as [any]
    self.hashes = [] as [integer]
    self.reset_index(8)
}
