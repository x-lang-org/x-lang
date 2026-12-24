// X standard library: interior mutability cells, guards and pinning (module cellx)
//
// Cell/RefCell/OnceCell/LazyCell/UnsafeCell model Rust's core::cell types
// with real state tracking: values live in one-element shared lists;
// RefCell maintains a borrow counter (shared count >= 1, mutable = -1) and
// Ref/RefMut guards adjust it on clone/drop.  Pin<T> wraps a single-cell
// allocation and exposes the pinning API surface (get_ref/get_mut/set/etc).

module cellx

import errors

record Cell<T> {
    cell: [Option<T>],
}

record RefCell<T> {
    cell: [Option<T>],
    state: [integer],
}

record Ref<T> {
    cells: [Option<T>],
    state: [integer],
}

record RefMut<T> {
    cells: [Option<T>],
    state: [integer],
}

record OnceCell<T> {
    cell: [Option<T>],
}

record LazyCell<T> {
    init: function() -> T,
    cell: [Option<T>],
}

record UnsafeCell<T> {
    cell: [T],
}

record Pin<T> {
    cells: [T],
    hooked: boolean,
}

function cellx_number_bump(state: [integer], delta: integer) {
    let mutable s = state
    s[0] = s[0] + delta
}

function cellx_cell_new<T>(value: T) -> Cell<T> {
    let mutable cell: [Option<T>] = [Option.some(value: value)]
    return Cell(cell: cell)
}

function cellx_cell_get<T>(cell: Cell<T>) -> T {
    when cell.cell[0] is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("cellx: Cell is empty") }
    }
}

function cellx_cell_set<T>(cell: Cell<T>, value: T) {
    let mutable c = cell.cell
    c[0] = Option.some(value: value)
}

function cellx_cell_replace<T>(cell: Cell<T>, value: T) -> T {
    let mutable c = cell.cell
    let old = cellx_cell_get(cell)
    c[0] = Option.some(value: value)
    return old
}

function cellx_cell_swap<T>(a: Cell<T>, b: Cell<T>) {
    let mutable ca = a.cell
    let mutable cb = b.cell
    let tmp = ca[0]
    ca[0] = cb[0]
    cb[0] = tmp
}

function cellx_cell_take<T>(cell: Cell<T>) -> Option<T> {
    let mutable c = cell.cell
    let old = c[0]
    c[0] = Option.none
    return old
}

function cellx_cell_update<T>(cell: Cell<T>, update: function(T) -> T) -> T {
    let old = cellx_cell_get(cell)
    let next = update(old)
    cellx_cell_set(cell, next)
    return next
}

function cellx_cell_get_mut<T>(cell: Cell<T>) -> T {
    return cellx_cell_get(cell)
}

function cellx_cell_into_inner<T>(cell: Cell<T>) -> T {
    return cellx_cell_get(cell)
}

function cellx_cell_from_mut<T>(value: T) -> Cell<T> {
    return cellx_cell_new(value)
}

// ---- RefCell ----

function cellx_refcell_new<T>(value: T) -> RefCell<T> {
    let mutable cell: [Option<T>] = [Option.some(value: value)]
    let mutable state: [integer] = [0]
    return RefCell(cell: cell, state: state)
}

function cellx_refcell_borrow<T>(rc: RefCell<T>) -> Ref<T> {
    if rc.state[0] < 0 then {
        _runtime_fail("cellx: RefCell already mutably borrowed")
    }
    cellx_number_bump(rc.state, 1)
    return Ref(cells: rc.cell, state: rc.state)
}

function cellx_refcell_borrow_mut<T>(rc: RefCell<T>) -> RefMut<T> {
    if rc.state[0] != 0 then {
        _runtime_fail("cellx: RefCell already borrowed")
    }
    cellx_number_bump(rc.state, 0 - 1)
    return RefMut(cells: rc.cell, state: rc.state)
}

function cellx_refcell_try_borrow<T>(rc: RefCell<T>) -> Result<Ref<T>, Error> {
    if rc.state[0] < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "cellx: RefCell already mutably borrowed"))
    }
    cellx_number_bump(rc.state, 1)
    return Result.ok(value: Ref(cells: rc.cell, state: rc.state))
}

function cellx_refcell_try_borrow_mut<T>(rc: RefCell<T>) -> Result<RefMut<T>, Error> {
    if rc.state[0] != 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "cellx: RefCell already borrowed"))
    }
    cellx_number_bump(rc.state, 0 - 1)
    return Result.ok(value: RefMut(cells: rc.cell, state: rc.state))
}

function cellx_refcell_get_mut<T>(rc: RefCell<T>) -> T {
    if rc.state[0] != 0 then {
        _runtime_fail("cellx: RefCell is borrowed")
    }
    when rc.cell[0] is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("cellx: RefCell is empty") }
    }
}

function cellx_refcell_into_inner<T>(rc: RefCell<T>) -> T {
    if rc.state[0] != 0 then {
        _runtime_fail("cellx: RefCell is borrowed")
    }
    when rc.cell[0] is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("cellx: RefCell is empty") }
    }
}

function cellx_refcell_replace<T>(rc: RefCell<T>, value: T) -> T {
    if rc.state[0] != 0 then {
        _runtime_fail("cellx: RefCell is borrowed")
    }
    let mutable c = rc.cell
    let old = c[0]
    c[0] = Option.some(value: value)
    return cellx_option_unwrap(old, "cellx: RefCell is empty")
}

function cellx_option_unwrap<T>(value: Option<T>, message: string) -> T {
    when value is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail(message) }
    }
}

function cellx_refcell_replace_with<T>(rc: RefCell<T>, update: function(T) -> T) -> T {
    let old = cellx_refcell_replace(rc, cellx_refcell_get_mut(rc))
    let next = update(old)
    let mutable c = rc.cell
    c[0] = Option.some(value: next)
    return old
}

function cellx_refcell_swap<T>(a: RefCell<T>, b: RefCell<T>) {
    if a.state[0] != 0 or b.state[0] != 0 then {
        _runtime_fail("cellx: RefCell is borrowed")
    }
    let mutable ca = a.cell
    let mutable cb = b.cell
    let tmp = ca[0]
    ca[0] = cb[0]
    cb[0] = tmp
}

function cellx_refcell_take<T>(rc: RefCell<T>) -> Option<T> {
    if rc.state[0] != 0 then {
        _runtime_fail("cellx: RefCell is borrowed")
    }
    let mutable c = rc.cell
    let old = c[0]
    c[0] = Option.none
    return old
}

function cellx_refcell_undo_leak<T>(rc: RefCell<T>) {
    if rc.state[0] < 0 then {
        cellx_number_bump(rc.state, 1)
    }
}

function cellx_refcell_try_borrow_unguarded<T>(rc: RefCell<T>) -> Option<T> {
    if rc.state[0] != 0 then { return Option.none }
    return rc.cell[0]
}

// ---- Ref / RefMut guards ----

function cellx_ref_deref<T>(guard: Ref<T>) -> T {
    return cellx_option_unwrap(guard.cells[0], "cellx: Ref is empty")
}

function cellx_ref_clone<T>(guard: Ref<T>) -> Ref<T> {
    cellx_number_bump(guard.state, 1)
    return Ref(cells: guard.cells, state: guard.state)
}

function cellx_ref_drop<T>(guard: Ref<T>) {
    cellx_number_bump(guard.state, 0 - 1)
}

function cellx_ref_map<T, U>(guard: Ref<T>, transform: function(T) -> U) -> U {
    return transform(cellx_ref_deref(guard))
}

function cellx_refm_deref<T>(guard: RefMut<T>) -> T {
    return cellx_option_unwrap(guard.cells[0], "cellx: RefMut is empty")
}

function cellx_refm_set<T>(guard: RefMut<T>, value: T) {
    let mutable c = guard.cells
    c[0] = Option.some(value: value)
}

function cellx_refm_drop<T>(guard: RefMut<T>) {
    cellx_number_bump(guard.state, 1)
}

function cellx_refm_map<T, U>(guard: RefMut<T>, transform: function(T) -> U) -> U {
    return transform(cellx_refm_deref(guard))
}

// ---- OnceCell / LazyCell ----

function cellx_oncecell_new<T>() -> OnceCell<T> {
    let mutable cell: [Option<T>] = [Option.none]
    return OnceCell(cell: cell)
}

function cellx_oncecell_new_init<T>(value: T) -> OnceCell<T> {
    let mutable cell: [Option<T>] = [Option.some(value: value)]
    return OnceCell(cell: cell)
}

function cellx_oncecell_get<T>(cell: OnceCell<T>) -> Option<T> {
    return cell.cell[0]
}

function cellx_oncecell_get_mut<T>(cell: OnceCell<T>) -> Option<T> {
    return cell.cell[0]
}

function cellx_oncecell_into_inner<T>(cell: OnceCell<T>) -> Option<T> {
    return cell.cell[0]
}

function cellx_oncecell_take<T>(cell: OnceCell<T>) -> Option<T> {
    let mutable c = cell.cell
    let old = c[0]
    c[0] = Option.none
    return old
}

function cellx_oncecell_set<T>(cell: OnceCell<T>, value: T) -> Result<unit, T> {
    let mutable c = cell.cell
    when c[0] is {
        Option.some(value: old) => { return Result.error(problem: old) }
        Option.none => {
            c[0] = Option.some(value: value)
            return Result.ok(value: ())
        }
    }
}

function cellx_oncecell_try_insert<T>(cell: OnceCell<T>, value: T) -> Result<unit, T> {
    return cellx_oncecell_set(cell, value)
}

function cellx_oncecell_get_or_init<T>(cell: OnceCell<T>, init: function() -> T) -> T {
    let mutable c = cell.cell
    when c[0] is {
        Option.some(value: v) => { return v }
        Option.none => {
            let v = init()
            c[0] = Option.some(value: v)
            return v
        }
    }
}

function cellx_oncecell_get_or_try_init<T>(cell: OnceCell<T>, init: function() -> Result<T, Error>) -> Result<T, Error> {
    let mutable c = cell.cell
    when c[0] is {
        Option.some(value: v) => { return Result.ok(value: v) }
        Option.none => {
            when init() is {
                Result.ok(value: v) => {
                    c[0] = Option.some(value: v)
                    return Result.ok(value: v)
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    }
}

function cellx_oncecell_get_mut_or_init<T>(cell: OnceCell<T>, init: function() -> T) -> T {
    return cellx_oncecell_get_or_init(cell, init)
}

function cellx_oncecell_get_mut_or_try_init<T>(cell: OnceCell<T>, init: function() -> Result<T, Error>) -> Result<T, Error> {
    return cellx_oncecell_get_or_try_init(cell, init)
}

function cellx_lazycell_new<T>(init: function() -> T) -> LazyCell<T> {
    let mutable cell: [Option<T>] = [Option.none]
    return LazyCell(init: init, cell: cell)
}

function cellx_lazycell_force<T>(cell: LazyCell<T>) -> T {
    let mutable c = cell.cell
    when c[0] is {
        Option.some(value: v) => { return v }
        Option.none => {
            let f = cell.init
            let v = f()
            c[0] = Option.some(value: v)
            return v
        }
    }
}

function cellx_lazycell_force_mut<T>(cell: LazyCell<T>) -> T {
    return cellx_lazycell_force(cell)
}

function cellx_lazycell_get<T>(cell: LazyCell<T>) -> Option<T> {
    return cell.cell[0]
}

function cellx_lazycell_get_mut<T>(cell: LazyCell<T>) -> Option<T> {
    return cell.cell[0]
}

function cellx_lazycell_into_inner<T>(cell: LazyCell<T>) -> Option<T> {
    return cell.cell[0]
}

// ---- UnsafeCell / SyncUnsafeCell ----

function cellx_unsafecell_new<T>(value: T) -> UnsafeCell<T> {
    let mutable cell: [T] = [value]
    return UnsafeCell(cell: cell)
}

function cellx_unsafecell_get<T>(cell: UnsafeCell<T>) -> T {
    return cell.cell[0]
}

function cellx_unsafecell_get_mut<T>(cell: UnsafeCell<T>) -> T {
    return cell.cell[0]
}

function cellx_unsafecell_into_inner<T>(cell: UnsafeCell<T>) -> T {
    return cell.cell[0]
}

function cellx_unsafecell_raw_get<T>(cell: UnsafeCell<T>) -> T {
    return cell.cell[0]
}

function cellx_unsafecell_replace<T>(cell: UnsafeCell<T>, value: T) -> T {
    let mutable c = cell.cell
    let old = c[0]
    c[0] = value
    return old
}

function cellx_unsafecell_from_mut<T>(value: T) -> UnsafeCell<T> {
    return cellx_unsafecell_new(value)
}

function cellx_unsafecell_as_ref_unchecked<T>(cell: UnsafeCell<T>) -> T {
    return cell.cell[0]
}

function cellx_unsafecell_as_mut_unchecked<T>(cell: UnsafeCell<T>) -> T {
    return cell.cell[0]
}

// ---- Pin ----

function cellx_pin_new<T>(value: T) -> Pin<T> {
    let mutable cells: [T] = [value]
    return Pin(cells: cells, hooked: false)
}

function cellx_pin_get_ref<T>(pin: Pin<T>) -> T {
    return pin.cells[0]
}

function cellx_pin_get_mut<T>(pin: Pin<T>) -> Option<T> {
    if pin.hooked then { return Option.none }
    return Option.some(value: pin.cells[0])
}

function cellx_pin_as_ref<T>(pin: Pin<T>) -> T {
    return pin.cells[0]
}

function cellx_pin_as_mut<T>(pin: Pin<T>) -> Option<T> {
    return cellx_pin_get_mut(pin)
}

function cellx_pin_set<T>(pin: Pin<T>, value: T) {
    if pin.hooked then {
        _runtime_fail("cellx: Pin is pinned")
    }
    let mutable cells = pin.cells
    cells[0] = value
}

function cellx_pin_into_inner<T>(pin: Pin<T>) -> T {
    return pin.cells[0]
}

function cellx_pin_map<T, U>(pin: Pin<T>, transform: function(T) -> U) -> U {
    return transform(pin.cells[0])
}

function cellx_cell_as_array_of_cells<T>(cell: Cell<[T]>) -> [Cell<T>] {
    let values = cellx_cell_get(cell)
    let mutable cells: [Cell<T>] = []
    let mutable i = 0
    while i < values.length() {
        cells.push(cellx_cell_new(values[i]))
        i += 1
    }
    return cells
}

function cellx_cell_as_slice_of_cells<T>(cell: Cell<[T]>) -> [Cell<T>] {
    return cellx_cell_as_array_of_cells(cell)
}

function cellx_cell_get_cloned<T>(cell: Cell<T>) -> T {
    return cellx_cell_get(cell)
}
