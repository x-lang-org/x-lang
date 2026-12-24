// Doubly-linked list helpers (container/list) backed by index arrays.

module list

import lists

record ListElement {
    value: integer,
}

record List {
    items: [integer],
    head: integer,
}

function list_new() -> List {
    return List(items: [], head: 0)
}

function list_len(l: List) -> integer {
    return l.items.length()
}

function list_front(l: List) -> Option<integer> {
    if l.items.length() == 0 then { return Option.none }
    return Option.some(value: l.items[0])
}

function list_back(l: List) -> Option<integer> {
    if l.items.length() == 0 then { return Option.none }
    return Option.some(value: l.items[l.items.length() - 1])
}

function list_init(mutable l: List) {
    lists.clear(l.items)
    l.head = 0
}

function list_push_front(mutable l: List, value: integer) -> ListElement {
    lists.insert(l.items, 0, value)
    return ListElement(value: value)
}

function list_push_back(mutable l: List, value: integer) -> ListElement {
    l.items.push(value)
    return ListElement(value: value)
}

function list_insert_before(mutable l: List, mutable index: integer, value: integer) -> ListElement {
    let mutable at = index
    if at < 0 or at > l.items.length() then { at = l.items.length() }
    lists.insert(l.items, at, value)
    return ListElement(value: value)
}

function list_insert_after(mutable l: List, index: integer, value: integer) -> ListElement {
    let mutable at = index + 1
    if at < 0 then { at = 0 }
    if at > l.items.length() then { at = l.items.length() }
    lists.insert(l.items, at, value)
    return ListElement(value: value)
}

function list_remove(mutable l: List, index: integer) -> ListElement {
    if index < 0 or index >= l.items.length() then { return ListElement(value: 0) }
    let value = l.items[index]
    let ignored_removed = lists.remove(l.items, index)
    return ListElement(value: value)
}

function list_move_to_front(mutable l: List, index: integer) -> ListElement {
    if index < 0 or index >= l.items.length() then { return ListElement(value: 0) }
    let value = l.items[index]
    let ignored_removed = lists.remove(l.items, index)
    lists.insert(l.items, 0, value)
    return ListElement(value: value)
}

function list_move_to_back(mutable l: List, index: integer) -> ListElement {
    if index < 0 or index >= l.items.length() then { return ListElement(value: 0) }
    let value = l.items[index]
    let ignored_removed = lists.remove(l.items, index)
    l.items.push(value)
    return ListElement(value: value)
}

function list_move_before(mutable l: List, from_index: integer, to_index: integer) -> ListElement {
    if from_index < 0 or from_index >= l.items.length() then { return ListElement(value: 0) }
    let value = l.items[from_index]
    let ignored_removed = lists.remove(l.items, from_index)
    let mutable target = to_index
    if target > from_index then { target -= 1 }
    if target < 0 then { target = 0 }
    if target > l.items.length() then { target = l.items.length() }
    lists.insert(l.items, target, value)
    return ListElement(value: value)
}

function list_move_after(mutable l: List, from_index: integer, to_index: integer) -> ListElement {
    if from_index < 0 or from_index >= l.items.length() then { return ListElement(value: 0) }
    let value = l.items[from_index]
    let ignored_removed = lists.remove(l.items, from_index)
    let mutable target = to_index + 1
    if target > from_index then { target -= 1 }
    if target < 0 then { target = 0 }
    if target > l.items.length() then { target = l.items.length() }
    lists.insert(l.items, target, value)
    return ListElement(value: value)
}

function list_next_index(l: List, index: integer) -> integer {
    if index + 1 < l.items.length() then { return index + 1 }
    return -1
}

function list_prev_index(l: List, index: integer) -> integer {
    if index > 0 and index < l.items.length() then { return index - 1 }
    return -1
}
