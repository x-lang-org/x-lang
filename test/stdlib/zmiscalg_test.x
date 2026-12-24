import testing
import zmiscalg

function main() {
    let l0 = zmiscalg.singly_list_new()
    let (i0, l1) = zmiscalg.singly_list_prepend(l0, 1)
    testing.equal(i0, 0)
    let (i1, l2) = zmiscalg.singly_list_insert_after(l1, i0, 2)
    testing.equal(i1, 1)
    let vals = zmiscalg.singly_list_to_list(l2)
    testing.equal(vals.length(), 2)
    testing.equal(vals[0], 1)
    testing.equal(vals[1], 2)
    testing.equal(zmiscalg.bitstack_ensure_total_capacity(9), 16)
    let lock0 = zmiscalg.map_lock_new()
    let lock1 = zmiscalg.map_lock_pointers(lock0)
    testing.is_true(zmiscalg.map_lock_is_locked(lock1))
    let lock2 = zmiscalg.map_unlock_pointers(lock1)
    testing.is_false(zmiscalg.map_lock_is_locked(lock2))
    let res = zmiscalg.uri_resolve("http://example.com/a/b/c", "../d?q=1")
    when res is {
        Result.ok(value: u) => { testing.equal(u, "http://example.com/a/d?q=1") }
        Result.error(problem: e) => { testing.fail("uri resolve failed") }
    }
    testing.equal(zmiscalg.wasm_block_type_from_valtype(127), 127)
    testing.equal(zmiscalg.pie_relocate(100, 20, 3), 123)
    print("zmiscalg ok")
}
