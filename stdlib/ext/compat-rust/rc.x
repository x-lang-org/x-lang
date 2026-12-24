// X standard library: reference-counted handles and boxes (module rc)
//
// X records are value types, so shared state lives in mutable one-element
// lists: `cells` holds the value and `counts` holds [strong, weak].  Handles
// copy the list references, which gives observable Rc/Arc count tracking on
// top of X's garbage collector.  Arc uses the same counters with documented
// single-thread-at-a-time semantics (mutation happens under the runtime
// lock); use the sync atomics for lock-free cross-thread updates.

module rc

import errors

record Rc<T> {
    cells: [T],
    counts: [integer],
}

record Weak<T> {
    cells: [T],
    counts: [integer],
}

record Arc<T> {
    cells: [T],
    counts: [integer],
}

record ArcWeak<T> {
    cells: [T],
    counts: [integer],
}

record Boxed<T> {
    cells: [T],
}

function rc_bump(handle_counts: [integer], index: integer, delta: integer) {
    let mutable c = handle_counts
    c[index] = c[index] + delta
}

function rc_new<T>(value: T) -> Rc<T> {
    let mutable cells: [T] = [value]
    let mutable counts: [integer] = [1, 0]
    return Rc(cells: cells, counts: counts)
}

function rc_clone<T>(handle: Rc<T>) -> Rc<T> {
    rc_bump(handle.counts, 0, 1)
    return Rc(cells: handle.cells, counts: handle.counts)
}

function rc_strong_count<T>(handle: Rc<T>) -> integer {
    return handle.counts[0]
}

function rc_weak_count<T>(handle: Rc<T>) -> integer {
    return handle.counts[1]
}

function rc_downgrade<T>(handle: Rc<T>) -> Weak<T> {
    rc_bump(handle.counts, 1, 1)
    return Weak(cells: handle.cells, counts: handle.counts)
}

function rc_upgrade<T>(weak: Weak<T>) -> Option<Rc<T>> {
    if weak.counts[0] <= 0 then {
        return Option.none
    }
    rc_bump(weak.counts, 0, 1)
    return Option.some(value: Rc(cells: weak.cells, counts: weak.counts))
}

function rc_drop<T>(handle: Rc<T>) {
    if handle.counts[0] > 0 then {
        rc_bump(handle.counts, 0, 0 - 1)
    }
}

function rc_try_unwrap<T>(handle: Rc<T>) -> Result<T, Rc<T>> {
    if handle.counts[0] == 1 then {
        rc_bump(handle.counts, 0, 0 - 1)
        return Result.ok(value: handle.cells[0])
    }
    return Result.error(problem: handle)
}

function rc_into_inner<T>(handle: Rc<T>) -> Option<T> {
    if handle.counts[0] == 1 then {
        rc_bump(handle.counts, 0, 0 - 1)
        return Option.some(value: handle.cells[0])
    }
    return Option.none
}

function rc_unwrap_or_clone<T>(handle: Rc<T>) -> T {
    if handle.counts[0] == 1 then {
        rc_bump(handle.counts, 0, 0 - 1)
    }
    return handle.cells[0]
}

function rc_make_mut<T>(handle: Rc<T>) -> Rc<T> {
    if handle.counts[0] == 1 then {
        return handle
    }
    let old_value = handle.cells[0]
    rc_bump(handle.counts, 0, 0 - 1)
    return rc_new(old_value)
}

function rc_get<T>(handle: Rc<T>) -> T {
    return handle.cells[0]
}

function rc_set<T>(handle: Rc<T>, value: T) -> T {
    let mutable cells = handle.cells
    let old = cells[0]
    cells[0] = value
    return old
}

function rc_replace<T>(handle: Rc<T>, value: T) -> T {
    let mutable cells = handle.cells
    let old = cells[0]
    cells[0] = value
    return old
}

function rc_swap<T>(a: Rc<T>, b: Rc<T>) {
    let mutable ac = a.cells
    let mutable bc = b.cells
    let tmp = ac[0]
    ac[0] = bc[0]
    bc[0] = tmp
}

function rc_get_mut<T>(handle: Rc<T>) -> Option<T> {
    if handle.counts[0] == 1 then {
        return Option.some(value: handle.cells[0])
    }
    return Option.none
}

function rc_is_unique<T>(handle: Rc<T>) -> boolean {
    return handle.counts[0] == 1
}

function rc_weak_drop<T>(weak: Weak<T>) {
    if weak.counts[1] > 0 then {
        rc_bump(weak.counts, 1, 0 - 1)
    }
}

function rc_weak_strong_count<T>(weak: Weak<T>) -> integer {
    return weak.counts[0]
}

function rc_weak_weak_count<T>(weak: Weak<T>) -> integer {
    return weak.counts[1]
}

function rc_weak_is_expired<T>(weak: Weak<T>) -> boolean {
    return weak.counts[0] <= 0
}

// ---- Arc ----

function rc_arc_new<T>(value: T) -> Arc<T> {
    let mutable cells: [T] = [value]
    let mutable counts: [integer] = [1, 0]
    return Arc(cells: cells, counts: counts)
}

function rc_arc_clone<T>(handle: Arc<T>) -> Arc<T> {
    rc_bump(handle.counts, 0, 1)
    return Arc(cells: handle.cells, counts: handle.counts)
}

function rc_arc_strong_count<T>(handle: Arc<T>) -> integer {
    return handle.counts[0]
}

function rc_arc_weak_count<T>(handle: Arc<T>) -> integer {
    return handle.counts[1]
}

function rc_arc_downgrade<T>(handle: Arc<T>) -> ArcWeak<T> {
    rc_bump(handle.counts, 1, 1)
    return ArcWeak(cells: handle.cells, counts: handle.counts)
}

function rc_arc_upgrade<T>(weak: ArcWeak<T>) -> Option<Arc<T>> {
    if weak.counts[0] <= 0 then {
        return Option.none
    }
    rc_bump(weak.counts, 0, 1)
    return Option.some(value: Arc(cells: weak.cells, counts: weak.counts))
}

function rc_arc_drop<T>(handle: Arc<T>) {
    if handle.counts[0] > 0 then {
        rc_bump(handle.counts, 0, 0 - 1)
    }
}

function rc_arc_try_unwrap<T>(handle: Arc<T>) -> Result<T, Arc<T>> {
    if handle.counts[0] == 1 then {
        rc_bump(handle.counts, 0, 0 - 1)
        return Result.ok(value: handle.cells[0])
    }
    return Result.error(problem: handle)
}

function rc_arc_into_inner<T>(handle: Arc<T>) -> Option<T> {
    if handle.counts[0] == 1 then {
        rc_bump(handle.counts, 0, 0 - 1)
        return Option.some(value: handle.cells[0])
    }
    return Option.none
}

function rc_arc_unwrap_or_clone<T>(handle: Arc<T>) -> T {
    if handle.counts[0] == 1 then {
        rc_bump(handle.counts, 0, 0 - 1)
    }
    return handle.cells[0]
}

function rc_arc_make_mut<T>(handle: Arc<T>) -> Arc<T> {
    if handle.counts[0] == 1 then {
        return handle
    }
    let old_value = handle.cells[0]
    rc_bump(handle.counts, 0, 0 - 1)
    return rc_arc_new(old_value)
}

function rc_arc_get<T>(handle: Arc<T>) -> T {
    return handle.cells[0]
}

function rc_arc_set<T>(handle: Arc<T>, value: T) -> T {
    let mutable cells = handle.cells
    let old = cells[0]
    cells[0] = value
    return old
}

function rc_arc_replace<T>(handle: Arc<T>, value: T) -> T {
    let mutable cells = handle.cells
    let old = cells[0]
    cells[0] = value
    return old
}

function rc_arc_swap<T>(a: Arc<T>, b: Arc<T>) {
    let mutable ac = a.cells
    let mutable bc = b.cells
    let tmp = ac[0]
    ac[0] = bc[0]
    bc[0] = tmp
}

function rc_arc_get_mut<T>(handle: Arc<T>) -> Option<T> {
    if handle.counts[0] == 1 then {
        return Option.some(value: handle.cells[0])
    }
    return Option.none
}

function rc_arc_is_unique<T>(handle: Arc<T>) -> boolean {
    return handle.counts[0] == 1
}

function rc_arc_map<T, U>(handle: Arc<T>, transform: function(T) -> U) -> Arc<U> {
    return Arc(cells: [transform(handle.cells[0])], counts: handle.counts)
}

function rc_arc_try_map<T, U>(handle: Arc<T>, transform: function(T) -> Option<U>) -> Result<Arc<U>, Arc<T>> {
    when transform(handle.cells[0]) is {
        Option.some(value: mapped) => {
            return Result.ok(value: Arc(cells: [mapped], counts: handle.counts))
        }
        Option.none => { return Result.error(problem: handle) }
    }
}

function rc_arc_downcast<T>(handle: Arc<T>) -> T {
    return handle.cells[0]
}

function rc_arc_weak_drop<T>(weak: ArcWeak<T>) {
    if weak.counts[1] > 0 then {
        rc_bump(weak.counts, 1, 0 - 1)
    }
}

function rc_arc_weak_strong_count<T>(weak: ArcWeak<T>) -> integer {
    return weak.counts[0]
}

function rc_arc_weak_weak_count<T>(weak: ArcWeak<T>) -> integer {
    return weak.counts[1]
}

function rc_arc_weak_is_expired<T>(weak: ArcWeak<T>) -> boolean {
    return weak.counts[0] <= 0
}

// ---- Box ----

function rc_boxed_new<T>(value: T) -> Boxed<T> {
    let mutable cells: [T] = [value]
    return Boxed(cells: cells)
}

function rc_boxed_get<T>(box: Boxed<T>) -> T {
    return box.cells[0]
}

function rc_boxed_set<T>(box: Boxed<T>, value: T) -> T {
    let mutable cells = box.cells
    let old = cells[0]
    cells[0] = value
    return old
}

function rc_boxed_into_inner<T>(box: Boxed<T>) -> T {
    return box.cells[0]
}

function rc_boxed_leak<T>(box: Boxed<T>) -> T {
    return box.cells[0]
}

function rc_boxed_as_ref<T>(box: Boxed<T>) -> T {
    return box.cells[0]
}

function rc_boxed_as_mut<T>(box: Boxed<T>) -> T {
    return box.cells[0]
}

function rc_boxed_try_new<T>(value: T) -> Result<Boxed<T>, Error> {
    return Result.ok(value: rc_boxed_new(value))
}

function rc_ptr_eq<T>(a: Rc<T>, b: Rc<T>) -> boolean {
    return a.counts == b.counts
}

function rc_arc_ptr_eq<T>(a: Arc<T>, b: Arc<T>) -> boolean {
    return a.counts == b.counts
}
