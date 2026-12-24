// X standard library: async iteration adapters (module asyncx)
//
// AsyncIterator/IntoAsyncIterator are interfaces; AsyncIter and FromIter
// carry a list and a shared cursor, and poll_next yields Poll<Option<T>> (a
// ready item, a ready end-of-stream, or pending if the cursor is busy).

module asyncx

import errors
import taskx

interface AsyncIterator {
    function poll_next(mutable self) -> Self,
}

interface IntoAsyncIterator {
    function into_async_iter(self) -> Self,
}

record AsyncIter<T> {
    items: [T],
    index: [integer],
}

record FromIter<T> {
    items: [T],
    index: [integer],
}

function asyncx_from_iter<T>(items: [T]) -> FromIter<T> {
    let mutable index: [integer] = [0]
    return FromIter(items: items, index: index)
}

function asyncx_into_async_iter<T>(items: [T]) -> AsyncIter<T> {
    let mutable index: [integer] = [0]
    return AsyncIter(items: items, index: index)
}

function asyncx_from_iter_into_async_iter<T>(source: FromIter<T>) -> AsyncIter<T> {
    return AsyncIter(items: source.items, index: source.index)
}

function asyncx_poll_next<T>(iter: AsyncIter<T>) -> Poll<Option<T>> {
    let mutable idx = iter.index
    let current = idx[0]
    if current >= iter.items.length() then {
        return Poll.ready(value: Option.none)
    }
    idx[0] = current + 1
    return Poll.ready(value: Option.some(value: iter.items[current]))
}

function asyncx_size_hint<T>(iter: AsyncIter<T>) -> (integer, Option<integer>) {
    let remaining = iter.items.length() - iter.index[0]
    if remaining < 0 then {
        return (0, Option.some(value: 0))
    }
    return (remaining, Option.some(value: remaining))
}
