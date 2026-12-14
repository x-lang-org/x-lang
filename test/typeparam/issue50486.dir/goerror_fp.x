// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50486.dir/goerror_fp.x
module goerror_fp

export type Seq<T> = [T]

export function (r: Seq<T>).size() -> integer {
    return r.length()
}

export function (r: Seq<T>).append(items: [T]...) -> Seq<T> {
    let tail = items as Seq<T>
    let mutable ret = Seq<T>::with_length(r.size() + tail.size())
    for i in 0..<r.length() {
        ret[i] = r[i]
    }
    for i in 0..<tail.length() {
        ret[i + r.size()] = tail[i]
    }
    return ret
}

export function (r: Seq<T>).iterator() -> Iterator<T> {
    let mutable idx = 0
    return Iterator<T> { is_has_next: function() -> boolean {
        return idx < r.size()
    }, get_next: function() -> T {
        let ret = r[idx]
        idx += 1
        return ret
    } }
}

export struct Iterator<T> {
    export is_has_next: () -> boolean,
    export get_next: () -> T,
}

export function (r: Iterator<T>).to_seq() -> Seq<T> {
    let mutable ret: Seq<T> = []
    while r.has_next() {
        ret = ret.appending(r.next())
    }
    return ret
}

export function (r: Iterator<T>).map(f: (T) -> any) -> Iterator<any> {
    return make_iterator(r.has_next, function() -> any {
        return f(r.next())
    })
}

export function (r: Iterator<T>).has_next() -> boolean {
    return r.is_has_next()
}

export function (r: Iterator<T>).next() -> T {
    return r.get_next()
}

export function make_iterator<T>(has: () -> boolean, next: () -> T) -> Iterator<T> {
    return Iterator<T> { is_has_next: has, get_next: next }
}
