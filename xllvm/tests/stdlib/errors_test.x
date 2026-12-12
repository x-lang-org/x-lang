// errors acceptance tests.
//
// Expected lines are Go's errors package output for the same construction:
//   err.Error() texts, errors.Is through wrap chains, Unwrap, Join.
// X's errors.Is is errors.is_error (`is` is reserved) and its `error` is the
// concrete class errors_Error.

import std.errors

function main() -> integer {
    // ---- New / Error -------------------------------------------------------
    let e = errors.new_error("boom")
    println(e.error())
    println(e.message)
    let e2 = errors.new_error("boom")
    println(e == e2)

    // ---- Is (identity through the wrap chain) ------------------------------
    let target = errors.new_error("target")
    println(errors.is_error(target, target))
    println(errors.is_error(e, target))
    println(errors.is_error(null, target))

    let wrapped = errors.wrap("context: target", target)
    println(wrapped.error())
    println(errors.is_error(wrapped, target))
    println(errors.is_error(wrapped, wrapped))

    // ---- Unwrap ------------------------------------------------------------
    let inner = errors.unwrap(wrapped)
    println(inner.error())
    println(inner == target)
    println(errors.unwrap(target) == null)

    // ---- Join --------------------------------------------------------------
    let a = errors.new_error("a")
    let b = errors.new_error("b")
    let list: [errors_Error] = []
    list.push(a)
    list.push(null)
    list.push(b)
    let joined = errors.join(list)
    println(joined.error())
    let empty: [errors_Error] = []
    println(errors.join(empty) == null)
    println(errors.unwrap(joined) == null)

    // ---- ErrUnsupported ----------------------------------------------------
    println(errors.ErrUnsupported.error())
    println(errors.ErrUnsupported.message)

    0
}
