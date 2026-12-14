// X 0.0.1 — test/typeparam/issue50552.dir/a.x
module a

export struct Builder<T> {}

export function (r: Builder<T>).new() -> T {
    let v: T = T::zero()
    return v
}

export function (r: Builder<T>).new2() -> T {
    return r.new()
}

export function build_int() -> integer {
    return Builder<integer> {}.new()
}
