module std.container.list

// Package list implements a doubly linked list.
//
// To iterate over a list (where l is a *List):
//
//     let e = l.front()
//     while e != null {
//         // do something with e.Value
//         e = e.next()
//     }
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c src/container/list/list.go
//         (test tables: src/container/list/list_test.go)
// API map:
//   New                                -> list.new_list
//   Element                            -> class list_Element
//     Next / Prev                      -> .next() / .prev()
//     Value                            -> field `Value` (Go spelling; a `*()`)
//   List                               -> class list_List
//     Init                             -> .init()
//     Len                              -> .len()
//     Front / Back                     -> .front() / .back()
//     PushFront / PushBack             -> .push_front(v) / .push_back(v)
//     InsertBefore / InsertAfter       -> .insert_before(v, mark) / .insert_after(v, mark)
//     PushFrontList / PushBackList     -> .push_front_list(other) / .push_back_list(other)
//     Remove                           -> .remove(e)
//     MoveToFront / MoveToBack         -> .move_to_front(e) / .move_to_back(e)
//     MoveBefore / MoveAfter           -> .move_before(e, mark) / .move_after(e, mark)
//   MoveToFrontList / MoveToBackList do not exist in the pinned Go revision,
//   so neither are they ported here.
//
// Deviations:
//   * Go's `any` payload is X's untyped pointer `*()`.  Element.Value is a
//     `*()` and callers cast it back with `as T`, the same convention as
//     `ctx: *()` in io.x.  There is no dynamic type tag, exactly as with Go's
//     type assertion: the caller must know what it stored.
//   * `new` is a reserved word in X, so Go's New is exported as
//     `list.new_list` (the same collision rule as filepath.Match ->
//     filepath.match_name in DESIGN.md).  Go's `new(List)` zero value is
//     `list_List()`; it is initialised lazily by the first mutation, as in Go.
//   * The package-private `remove` is called `detach` here because the public
//     Remove already occupies `remove`.  `insert`, `insert_value`, `move` and
//     `lazy_init` keep Go's names as private methods.
//   * A nil *List / *Element is `null`.  `init` returns the list so the Go
//     idiom `new(List).Init()` still reads as `list_List().init()`.
//   * No type switch: `Element.next()`/`prev()` return `null` at the sentinel
//     by comparing against `list.root`, which is exactly Go's
//     `p != &e.list.root` test.
//   * Nodes are ordinary class instances.  Removal clears next/prev/list so
//     the Perceus pass can reclaim an unlinked element, matching Go's nils
//     written for the garbage collector.

export class list_Element {
    /// Next and previous pointers in the doubly-linked list of elements.
    /// To simplify the implementation, internally a list l is implemented
    /// as a ring, such that `l.root` is both the next element of the last
    /// list element (`l.back()`) and the previous element of the first list
    /// element (`l.front()`).
    public let mutable next: list_Element
    public let mutable prev: list_Element

    /// The list to which this element belongs.
    public let mutable list: list_List

    /// The value stored with this element.
    public let mutable Value: *()

    public new() {
        this.next = null
        this.prev = null
        this.list = null
        this.Value = null
    }

    /// Next returns the next list element or null.
    public function next() -> list_Element {
        let p = this.next
        if this.list != null {
            if p != this.list.root {
                return p
            }
        }
        return null
    }

    /// Prev returns the previous list element or null.
    public function prev() -> list_Element {
        let p = this.prev
        if this.list != null {
            if p != this.list.root {
                return p
            }
        }
        return null
    }
}

/// List represents a doubly linked list.
/// The zero value is an empty list ready to use.
export class list_List {
    /// Sentinel list element; only root, root.prev and root.next are used.
    public let mutable root: list_Element
    /// Current list length, excluding the sentinel element.
    public let mutable len: integer

    public new() {
        this.root = list_Element()
        this.len = 0
    }

    /// Init initializes or clears list l.
    public function init() -> list_List {
        this.root.next = this.root
        this.root.prev = this.root
        this.len = 0
        return this
    }

    /// Len returns the number of elements of list l.
    public function len() -> integer {
        return this.len
    }

    /// Front returns the first element of list l or null if the list is empty.
    public function front() -> list_Element {
        if this.len == 0 {
            return null
        }
        return this.root.next
    }

    /// Back returns the last element of list l or null if the list is empty.
    public function back() -> list_Element {
        if this.len == 0 {
            return null
        }
        return this.root.prev
    }

    /// lazy_init lazily initializes a zero List value.
    function lazy_init() -> unit {
        if this.root.next == null {
            this.init()
        }
    }

    /// insert inserts e after at, increments len, and returns e.
    function insert(e: list_Element, at: list_Element) -> list_Element {
        e.prev = at
        e.next = at.next
        e.prev.next = e
        e.next.prev = e
        e.list = this
        this.len = this.len + 1
        return e
    }

    /// insert_value is a convenience wrapper for insert.
    function insert_value(v: *(), at: list_Element) -> list_Element {
        let e = list_Element()
        e.Value = v
        return this.insert(e, at)
    }

    /// detach removes e from its list and decrements len (Go's `remove`).
    function detach(e: list_Element) -> unit {
        e.prev.next = e.next
        e.next.prev = e.prev
        e.next = null
        e.prev = null
        e.list = null
        this.len = this.len - 1
    }

    /// move moves e to next to at.
    function move(e: list_Element, at: list_Element) -> unit {
        if e == at {
            return
        }
        e.prev.next = e.next
        e.next.prev = e.prev

        e.prev = at
        e.next = at.next
        e.prev.next = e
        e.next.prev = e
    }

    /// Remove removes e from l if e is an element of list l.
    /// It returns the element value e.Value.  e must not be null.
    public function remove(e: list_Element) -> *() {
        if e.list == this {
            this.detach(e)
        }
        return e.Value
    }

    /// PushFront inserts a new element e with value v at the front of list l
    /// and returns e.
    public function push_front(v: *()) -> list_Element {
        this.lazy_init()
        return this.insert_value(v, this.root)
    }

    /// PushBack inserts a new element e with value v at the back of list l
    /// and returns e.
    public function push_back(v: *()) -> list_Element {
        this.lazy_init()
        return this.insert_value(v, this.root.prev)
    }

    /// InsertBefore inserts a new element e with value v immediately before
    /// mark and returns e.  If mark is not an element of l, the list is not
    /// modified.  mark must not be null.
    public function insert_before(v: *(), mark: list_Element) -> list_Element {
        if mark.list != this {
            return null
        }
        return this.insert_value(v, mark.prev)
    }

    /// InsertAfter inserts a new element e with value v immediately after
    /// mark and returns e.  If mark is not an element of l, the list is not
    /// modified.  mark must not be null.
    public function insert_after(v: *(), mark: list_Element) -> list_Element {
        if mark.list != this {
            return null
        }
        return this.insert_value(v, mark)
    }

    /// MoveToFront moves element e to the front of list l.
    /// If e is not an element of l, the list is not modified.
    public function move_to_front(e: list_Element) -> unit {
        if e.list != this {
            return
        }
        if this.root.next == e {
            return
        }
        this.move(e, this.root)
    }

    /// MoveToBack moves element e to the back of list l.
    /// If e is not an element of l, the list is not modified.
    public function move_to_back(e: list_Element) -> unit {
        if e.list != this {
            return
        }
        if this.root.prev == e {
            return
        }
        this.move(e, this.root.prev)
    }

    /// MoveBefore moves element e to its new position before mark.
    /// If e or mark is not an element of l, or e == mark, the list is not
    /// modified.
    public function move_before(e: list_Element, mark: list_Element) -> unit {
        if e.list != this {
            return
        }
        if e == mark {
            return
        }
        if mark.list != this {
            return
        }
        this.move(e, mark.prev)
    }

    /// MoveAfter moves element e to its new position after mark.
    /// If e or mark is not an element of l, or e == mark, the list is not
    /// modified.
    public function move_after(e: list_Element, mark: list_Element) -> unit {
        if e.list != this {
            return
        }
        if e == mark {
            return
        }
        if mark.list != this {
            return
        }
        this.move(e, mark)
    }

    /// PushBackList inserts a copy of another list at the back of list l.
    /// The lists l and other may be the same.  They must not be null.
    public function push_back_list(other: list_List) -> unit {
        this.lazy_init()
        let i = other.len()
        let e = other.front()
        while i > 0 {
            this.insert_value(e.Value, this.root.prev)
            i = i - 1
            if i > 0 {
                e = e.next()
            }
        }
    }

    /// PushFrontList inserts a copy of another list at the front of list l.
    /// The lists l and other may be the same.  They must not be null.
    public function push_front_list(other: list_List) -> unit {
        this.lazy_init()
        let i = other.len()
        let e = other.back()
        while i > 0 {
            this.insert_value(e.Value, this.root)
            i = i - 1
            if i > 0 {
                e = e.prev()
            }
        }
    }
}

/// New returns an initialized list (Go's New; `new` is reserved in X).
export function list_new_list() -> list_List {
    return list_List().init()
}
