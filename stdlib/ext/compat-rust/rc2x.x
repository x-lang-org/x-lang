// X standard library: Box/Rc/Arc/Weak/Unique* extension helpers (module rc2x)
//
// Builds on rc.x to cover allocator-parameterised constructors, raw-pointer
// handoff via ptrx, uninitialized/zeroed wrappers, cyclic construction,
// cloning from references and Unique/Thin wrapper types.  The "_in" and
// allocator-taking variants share the same runtime behaviour as their plain
// counterparts because X uses a single garbage-collected allocator.

module rc2x

import errors
import ptrx
import rc

record UniqueArc<T> {
    inner: Arc<T>,
}

record UniqueRc<T> {
    inner: Rc<T>,
}

record ThinBox<T> {
    boxed: Boxed<T>,
}

record BoxedArrayIntoIter<T> {
    items: [T],
    index: [integer],
}

// ---- Box ----

function rc2x_box_allocator<T>(box: Boxed<T>) -> integer { return 0 }

function rc2x_box_as_ptr<T>(box: Boxed<T>) -> Ptr<T> {
    return ptrx.new(box.cells, 0)
}

function rc2x_box_as_mut_ptr<T>(box: Boxed<T>) -> Ptr<T> {
    return ptrx.new(box.cells, 0)
}

function rc2x_box_as_non_null<T>(box: Boxed<T>) -> Ptr<T> {
    return ptrx.new(box.cells, 0)
}

function rc2x_box_into_non_null<T>(box: Boxed<T>) -> Ptr<T> {
    return ptrx.new(box.cells, 0)
}

function rc2x_box_from_non_null<T>(ptr: Ptr<T>) -> Boxed<T> {
    let value = ptr.items[ptr.pos]
    return rc.boxed_new(value)
}

function rc2x_box_into_raw<T>(box: Boxed<T>) -> Ptr<T> {
    return ptrx.new(box.cells, 0)
}

function rc2x_box_from_raw<T>(ptr: Ptr<T>) -> Boxed<T> {
    let value = ptr.items[ptr.pos]
    return rc.boxed_new(value)
}

function rc2x_box_new_uninit<T>() -> Boxed<Option<T>> {
    return rc.boxed_new(Option.none)
}

function rc2x_box_new_zeroed<T>() -> Boxed<Option<T>> {
    return rc.boxed_new(Option.none)
}

function rc2x_box_new_uninit_slice<T>(length: integer) -> Boxed<[Option<T>]> {
    let mutable slots: [Option<T>] = []
    let mutable i = 0
    while i < length {
        slots.push(Option.none)
        i += 1
    }
    return rc.boxed_new(slots)
}

function rc2x_box_new_zeroed_slice<T>(length: integer) -> Boxed<[Option<T>]> {
    return rc2x_box_new_uninit_slice(length)
}

function rc2x_box_map<T, U>(box: Boxed<T>, transform: function(T) -> U) -> Boxed<U> {
    let value = rc.boxed_get(box)
    return rc.boxed_new(transform(value))
}

function rc2x_box_try_map<T, U>(box: Boxed<T>, transform: function(T) -> Option<U>) -> Result<Boxed<U>, Boxed<T>> {
    let value = rc.boxed_get(box)
    when transform(value) is {
        Option.some(value: mapped) => { return Result.ok(value: rc.boxed_new(mapped)) }
        Option.none => { return Result.error(problem: box) }
    }
}

function rc2x_box_pin<T>(box: Boxed<T>) -> Boxed<T> { return box }
function rc2x_box_take<T>(box: Boxed<T>) -> Option<T> { return Option.some(value: rc.boxed_get(box)) }

function rc2x_box_clone_from_ref<T>(box: Boxed<T>) -> Boxed<T> {
    return rc.boxed_new(rc.boxed_get(box))
}

function rc2x_box_try_clone_from_ref<T>(box: Boxed<T>) -> Result<Boxed<T>, Error> {
    return Result.ok(value: rc2x_box_clone_from_ref(box))
}

function rc2x_box_downcast<T>(box: Boxed<T>) -> T {
    return rc.boxed_get(box)
}

function rc2x_box_into_boxed_slice<T>(box: Boxed<T>) -> [T] {
    return [rc.boxed_get(box)]
}

function rc2x_box_write<T>(box: Boxed<T>, value: T) -> T {
    return rc.boxed_set(box, value)
}

// ---- Arc ----

function rc2x_arc_allocator<T>(arc: Arc<T>) -> integer { return 0 }

function rc2x_arc_as_ptr<T>(arc: Arc<T>) -> Ptr<T> {
    return ptrx.new(arc.cells, 0)
}

function rc2x_arc_clone_from_ref<T>(arc: Arc<T>) -> Arc<T> {
    return rc.arc_clone(arc)
}

function rc2x_arc_try_clone_from_ref<T>(arc: Arc<T>) -> Result<Arc<T>, Error> {
    return Result.ok(value: rc.arc_clone(arc))
}

function rc2x_arc_new_in<T>(value: T) -> Arc<T> { return rc.arc_new(value) }
function rc2x_arc_new_cyclic<T>(init: function() -> T) -> Arc<T> { return rc.arc_new(init()) }
function rc2x_arc_new_cyclic_in<T>(init: function() -> T) -> Arc<T> { return rc.arc_new(init()) }
function rc2x_arc_try_new_in<T>(value: T) -> Result<Arc<T>, Error> { return Result.ok(value: rc.arc_new(value)) }

function rc2x_arc_new_uninit<T>() -> Arc<Option<T>> {
    return rc.arc_new(Option.none)
}

function rc2x_arc_new_zeroed<T>() -> Arc<Option<T>> {
    return rc.arc_new(Option.none)
}

function rc2x_arc_try_new_uninit<T>() -> Result<Arc<Option<T>>, Error> {
    return Result.ok(value: rc2x_arc_new_uninit())
}

function rc2x_arc_try_new_zeroed<T>() -> Result<Arc<Option<T>>, Error> {
    return Result.ok(value: rc2x_arc_new_zeroed())
}

function rc2x_arc_new_uninit_slice<T>(length: integer) -> Arc<[Option<T>]> {
    let mutable slots: [Option<T>] = []
    let mutable i = 0
    while i < length {
        slots.push(Option.none)
        i += 1
    }
    return rc.arc_new(slots)
}

function rc2x_arc_new_zeroed_slice<T>(length: integer) -> Arc<[Option<T>]> {
    return rc2x_arc_new_uninit_slice(length)
}

function rc2x_arc_pin<T>(arc: Arc<T>) -> Arc<T> { return arc }
function rc2x_arc_try_pin<T>(arc: Arc<T>) -> Result<Arc<T>, Error> { return Result.ok(value: arc) }

function rc2x_arc_into_array<T>(arc: Arc<T>) -> [T] {
    return [rc.arc_get(arc)]
}

function rc2x_arc_increment_strong_count<T>(arc: Arc<T>) -> integer {
    rc.bump(arc.counts, 0, 1)
    return arc.counts[0]
}

function rc2x_arc_decrement_strong_count<T>(arc: Arc<T>) -> integer {
    if arc.counts[0] > 0 then { rc.bump(arc.counts, 0, 0 - 1) }
    return arc.counts[0]
}

function rc2x_arc_into_raw<T>(arc: Arc<T>) -> Ptr<T> {
    return ptrx.new(arc.cells, 0)
}

function rc2x_arc_from_raw<T>(ptr: Ptr<T>) -> Arc<T> {
    let mutable cells: [T] = [ptr.items[ptr.pos]]
    let mutable counts: [integer] = [1, 0]
    return Arc(cells: cells, counts: counts)
}

// ---- Rc ----

function rc2x_rc_allocator<T>(rc_handle: Rc<T>) -> integer { return 0 }

function rc2x_rc_as_ptr<T>(rc_handle: Rc<T>) -> Ptr<T> {
    return ptrx.new(rc_handle.cells, 0)
}

function rc2x_rc_clone_from_ref<T>(rc_handle: Rc<T>) -> Rc<T> {
    return rc.clone(rc_handle)
}

function rc2x_rc_try_clone_from_ref<T>(rc_handle: Rc<T>) -> Result<Rc<T>, Error> {
    return Result.ok(value: rc.clone(rc_handle))
}

function rc2x_rc_new_in<T>(value: T) -> Rc<T> { return rc.new(value) }
function rc2x_rc_new_cyclic<T>(init: function() -> T) -> Rc<T> { return rc.new(init()) }
function rc2x_rc_new_cyclic_in<T>(init: function() -> T) -> Rc<T> { return rc.new(init()) }
function rc2x_rc_try_new_in<T>(value: T) -> Result<Rc<T>, Error> { return Result.ok(value: rc.new(value)) }

function rc2x_rc_new_uninit<T>() -> Rc<Option<T>> {
    return rc.new(Option.none)
}

function rc2x_rc_new_zeroed<T>() -> Rc<Option<T>> {
    return rc.new(Option.none)
}

function rc2x_rc_try_new_uninit<T>() -> Result<Rc<Option<T>>, Error> {
    return Result.ok(value: rc2x_rc_new_uninit())
}

function rc2x_rc_try_new_zeroed<T>() -> Result<Rc<Option<T>>, Error> {
    return Result.ok(value: rc2x_rc_new_zeroed())
}

function rc2x_rc_new_uninit_slice<T>(length: integer) -> Rc<[Option<T>]> {
    let mutable slots: [Option<T>] = []
    let mutable i = 0
    while i < length {
        slots.push(Option.none)
        i += 1
    }
    return rc.new(slots)
}

function rc2x_rc_new_zeroed_slice<T>(length: integer) -> Rc<[Option<T>]> {
    return rc2x_rc_new_uninit_slice(length)
}

function rc2x_rc_pin<T>(rc_handle: Rc<T>) -> Rc<T> { return rc_handle }

function rc2x_rc_into_array<T>(rc_handle: Rc<T>) -> [T] {
    return [rc.get(rc_handle)]
}

function rc2x_rc_increment_strong_count<T>(rc_handle: Rc<T>) -> integer {
    rc.bump(rc_handle.counts, 0, 1)
    return rc_handle.counts[0]
}

function rc2x_rc_decrement_strong_count<T>(rc_handle: Rc<T>) -> integer {
    if rc_handle.counts[0] > 0 then { rc.bump(rc_handle.counts, 0, 0 - 1) }
    return rc_handle.counts[0]
}

function rc2x_rc_into_raw<T>(rc_handle: Rc<T>) -> Ptr<T> {
    return ptrx.new(rc_handle.cells, 0)
}

function rc2x_rc_from_raw<T>(ptr: Ptr<T>) -> Rc<T> {
    let mutable cells: [T] = [ptr.items[ptr.pos]]
    let mutable counts: [integer] = [1, 0]
    return Rc(cells: cells, counts: counts)
}

// ---- Weak ----

function rc2x_weak_new<T>() -> Weak<T> {
    let mutable cells: [T] = []
    let mutable counts: [integer] = [0, 0]
    return Weak(cells: cells, counts: counts)
}

function rc2x_weak_new_in<T>() -> Weak<T> { return rc2x_weak_new() }

function rc2x_weak_ptr_eq<T>(a: Weak<T>, b: Weak<T>) -> boolean {
    return a.counts == b.counts
}

function rc2x_weak_allocator<T>(weak: Weak<T>) -> integer { return 0 }

function rc2x_weak_into_raw<T>(weak: Weak<T>) -> integer {
    return weak.counts[0]
}

function rc2x_weak_from_raw<T>(ptr: Ptr<T>) -> Weak<T> {
    let mutable counts: [integer] = [1, 0]
    return Weak(cells: ptr.items, counts: counts)
}

// ---- UniqueArc / UniqueRc / ThinBox ----

function rc2x_uniquearc_new<T>(value: T) -> UniqueArc<T> {
    return UniqueArc(inner: rc.arc_new(value))
}

function rc2x_uniquearc_new_in<T>(value: T) -> UniqueArc<T> {
    return UniqueArc(inner: rc.arc_new(value))
}

function rc2x_uniquearc_into_arc<T>(unique: UniqueArc<T>) -> Arc<T> {
    return unique.inner
}

function rc2x_uniquearc_downgrade<T>(unique: UniqueArc<T>) -> ArcWeak<T> {
    return rc.arc_downgrade(unique.inner)
}

function rc2x_uniquearc_map<T, U>(unique: UniqueArc<T>, transform: function(T) -> U) -> UniqueArc<U> {
    let value = rc.arc_get(unique.inner)
    return UniqueArc(inner: rc.arc_new(transform(value)))
}

function rc2x_uniquearc_try_map<T, U>(unique: UniqueArc<T>, transform: function(T) -> Option<U>) -> Result<UniqueArc<U>, UniqueArc<T>> {
    let value = rc.arc_get(unique.inner)
    when transform(value) is {
        Option.some(value: mapped) => { return Result.ok(value: UniqueArc(inner: rc.arc_new(mapped))) }
        Option.none => { return Result.error(problem: unique) }
    }
}

function rc2x_uniquerc_new<T>(value: T) -> UniqueRc<T> {
    return UniqueRc(inner: rc.new(value))
}

function rc2x_uniquerc_new_in<T>(value: T) -> UniqueRc<T> {
    return UniqueRc(inner: rc.new(value))
}

function rc2x_uniquerc_into_rc<T>(unique: UniqueRc<T>) -> Rc<T> {
    return unique.inner
}

function rc2x_uniquerc_downgrade<T>(unique: UniqueRc<T>) -> Weak<T> {
    return rc.downgrade(unique.inner)
}

function rc2x_uniquerc_map<T, U>(unique: UniqueRc<T>, transform: function(T) -> U) -> UniqueRc<U> {
    let value = rc.get(unique.inner)
    return UniqueRc(inner: rc.new(transform(value)))
}

function rc2x_thinbox_new<T>(value: T) -> ThinBox<T> {
    return ThinBox(boxed: rc.boxed_new(value))
}

function rc2x_thinbox_into_inner<T>(box: ThinBox<T>) -> T {
    return rc.boxed_get(box.boxed)
}

function rc2x_boxed_array_into_iter<T>(items: [T]) -> BoxedArrayIntoIter<T> {
    let mutable index: [integer] = [0]
    return BoxedArrayIntoIter(items: items, index: index)
}

function rc2x_boxed_array_into_iter_next<T>(iter: BoxedArrayIntoIter<T>) -> Option<T> {
    let mutable idx = iter.index
    let i = idx[0]
    if i >= iter.items.length() then { return Option.none }
    idx[0] = i + 1
    return Option.some(value: iter.items[i])
}
