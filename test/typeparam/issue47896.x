//  compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47896.x
module main

import database.sql

// Collection generic interface which things can be added to.
export interface Collection<T> {
    function add(_: T)
}

// Slice generic slice implementation of a Collection
export type Slice<T> = [&T]

export function (mutable s: &Slice<T>).add(t: &T) {
    *s = (*s).appending(t)
}

export interface Scanner {
    function scan(_: [any]...) -> Error
}

export type Mapper<T> = (Scanner, T) -> Error

export struct Repository<T> {
    db: &sql::DB,
}

function (r: &Repository<T>).scan(mutable rows: &sql::Rows, m: Mapper<&T>, c: Collection<&T>) -> Error {
    while rows.next() {
        let t = &T::zero()
        {
            let err = m(rows, t)
            if err != nil {
                return err
            }
        }
        c.add(t)
    }
    return rows.err()
}

function (mutable r: &Repository<T>).query(query: string, m: Mapper<&T>, c: Collection<&T>) -> Error {
    let (mutable rows, err) = r.db.query(query)
    if err != nil {
        return err
    }
    {
        let err = r.scan(rows, m, c)
        if err != nil {
            rows.close()
            return err
        }
    }
    return rows.close()
}

export struct Actor {
    export actor_id: uint16,
    export first_name: string,
    export last_name: string,
}

export struct ActorRepository {
    r: Repository<Actor>,
}

function (ActorRepository).scan(s: Scanner, mutable a: &Actor) -> Error {
    return s.scan(&a.actor_id, &a.first_name, &a.last_name)
}

export function (mutable r: &ActorRepository).select_all(c: Collection<&Actor>) -> Error {
    return r.r.query("SELECT `actor_id`, `first_name`, `last_name` FROM `actor` LIMIT 10", r.scan, c)
}
