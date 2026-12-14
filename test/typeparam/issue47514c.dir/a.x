// X 0.0.1 — test/typeparam/issue47514c.dir/a.x
module a

export interface Doer<T> {
    function do() -> T
}
