// X 0.0.1 — test/typeparam/issue50485.dir/a.x
module a

import fmt

export interface ImplicitOrd = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float | string

export function less_given<T: ImplicitOrd>() -> Ord<T> {
    return function(a: T, b: T) -> boolean {
        return a < b
    } as LessFunc<T>
}

export interface Eq<T> {
    function eqv(a: T, b: T) -> boolean
}

export interface Ord<T> extends Eq<T> {
    function less(a: T, b: T) -> boolean
}

export type LessFunc<T> = (T, T) -> boolean

export function (r: LessFunc<T>).eqv(a: T, b: T) -> boolean {
    return r(a, b) == false and r(b, a) == false
}

export function (r: LessFunc<T>).less(a: T, b: T) -> boolean {
    return r(a, b)
}

export struct Option<T> {
    v: &T,
}

export function (r: Option<T>).is_defined() -> boolean {
    return r.v != nil
}

export function (r: Option<T>).is_empty() -> boolean {
    return not r.is_defined()
}

export function (r: Option<T>).get() -> T {
    return *r.v
}

export function (r: Option<T>).string() -> string {
    if r.is_defined() {
        return fmt::sprintf("Some(%v)", r.v)
    } else {
        return "None"
    }
}

export function (r: Option<T>).or_else(t: T) -> T {
    if r.is_defined() {
        return *r.v
    }
    return t
}

export function (r: Option<T>).recover(f: () -> T) -> Option<T> {
    if r.is_defined() {
        return r
    }
    let mutable t = f()
    return Option<T> { v: &t }
}

export type Func1<A1, R> = (A1) -> R

export type Func2<A1, A2, R> = (A1, A2) -> R

export function (r: Func2<A1, A2, R>).curried() -> Func1<A1, Func1<A2, R>> {
    return function(a1: A1) -> Func1<A2, R> {
        return function(a2: A2) -> R {
            return r(a1, a2)
        } as Func1<A2, R>
    }
}

export interface HList {
    private function sealed()
}

// Header is constrains interface type,  enforce Head type of Cons is HT
export interface Header<HT> extends HList {
    function head() -> HT
}

// Cons means H :: T
// zero value of Cons[H,T] is not allowed.
// so Cons defined as interface type
export interface Cons<H, T: HList> extends HList {
    function head() -> H
    function tail() -> T
}

export struct Nil {}

export function (r: Nil).head() -> Nil {
    return r
}

export function (r: Nil).tail() -> Nil {
    return r
}

export function (r: Nil).string() -> string {
    return "Nil"
}

function (r: Nil).sealed() {
}

struct HlistImpl<H, T: HList> {
    head_field: H,
    tail_field: T,
}

export function (r: HlistImpl<H, T>).head() -> H {
    return r.head
}

export function (r: HlistImpl<H, T>).tail() -> T {
    return r.tail
}

export function (r: HlistImpl<H, T>).string() -> string {
    return fmt::sprintf("%v :: %v", r.head, r.tail)
}

function (r: HlistImpl<H, T>).sealed() {
}

function hlist<H, T: HList>(h: H, t: T) -> Cons<H, T> {
    return HlistImpl<H, T> { head: h, tail: t }
}

export function concat<H, T: HList>(h: H, t: T) -> Cons<H, T> {
    return hlist(h, t)
}

export function empty() -> Nil {
    return Nil {}
}

export function some<T>(v: T) -> Option<T> {
    return Option<T> {}.recover(function() -> T {
        return v
    })
}

export function none<T>() -> Option<T> {
    return Option<T> {}
}

export function ap<T, U>(t: Option<Func1<T, U>>, a: Option<T>) -> Option<U> {
    return flat_map(t, function(f: Func1<T, U>) -> Option<U> {
        return map(a, f)
    })
}

export function map<T, U>(opt: Option<T>, f: (T) -> U) -> Option<U> {
    return flat_map(opt, function(v: T) -> Option<U> {
        return some(f(v))
    })
}

export function flat_map<T, U>(opt: Option<T>, fn: (T) -> Option<U>) -> Option<U> {
    if opt.is_defined() {
        return fn(opt.get())
    }
    return none<U>()
}

export struct ApplicativeFunctor1<H: Header<HT>, HT, A, R> {
    h: Option<H>,
    fn: Option<Func1<A, R>>,
}

export function (r: ApplicativeFunctor1<H, HT, A, R>).ap_option(a: Option<A>) -> Option<R> {
    return ap(r.fn, a)
}

export function (r: ApplicativeFunctor1<H, HT, A, R>).ap(a: A) -> Option<R> {
    return r.ap_option(some(a))
}

export function applicative1<A, R>(fn: Func1<A, R>) -> ApplicativeFunctor1<Nil, Nil, A, R> {
    return ApplicativeFunctor1<Nil, Nil, A, R> { h: some(empty()), fn: some(fn) }
}

export struct ApplicativeFunctor2<H: Header<HT>, HT, A1, A2, R> {
    h: Option<H>,
    fn: Option<Func1<A1, Func1<A2, R>>>,
}

export function (r: ApplicativeFunctor2<H, HT, A1, A2, R>).ap_option(a: Option<A1>) -> ApplicativeFunctor1<Cons<A1, H>, A1, A2, R> {
    let nh = flat_map(r.h, function(hv: H) -> Option<Cons<A1, H>> {
        return map(a, function(av: A1) -> Cons<A1, H> {
            return concat(av, hv)
        })
    })
    return ApplicativeFunctor1<Cons<A1, H>, A1, A2, R> { h: nh, fn: ap(r.fn, a) }
}

export function (r: ApplicativeFunctor2<H, HT, A1, A2, R>).ap(a: A1) -> ApplicativeFunctor1<Cons<A1, H>, A1, A2, R> {
    return r.ap_option(some(a))
}

export function applicative2<A1, A2, R>(fn: Func2<A1, A2, R>) -> ApplicativeFunctor2<Nil, Nil, A1, A2, R> {
    return ApplicativeFunctor2<Nil, Nil, A1, A2, R> { h: some(empty()), fn: some(fn.curried()) }
}

export function ord_option<T>(m: Ord<T>) -> Ord<Option<T>> {
    return function(t1: Option<T>, t2: Option<T>) -> boolean {
        if not t1.is_defined() and not t2.is_defined() {
            return false
        }
        return applicative2(m.less).ap_option(t1).ap_option(t2).or_else(not t1.is_defined())
    } as LessFunc<Option<T>>
}

export function given<T: ImplicitOrd>() -> Ord<T> {
    return less_given<T>()
}
