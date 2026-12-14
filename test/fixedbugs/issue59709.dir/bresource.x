// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue59709.dir/bresource.x
module bresource

export struct Resource<T> {
    name: string,
    initializer: Initializer<T>,
    cfg: ResConfig,
    value: T,
}

export function should<T>(r: &Resource<T>, e: Error) -> boolean {
    return r.cfg.should_retry(e)
}

export struct ResConfig {
    export should_retry: (Error) -> boolean,
    export tear_down: () -> unit,
}

export type Initializer<T> = (&integer) -> (T, Error)

export function new<T>(name: string, f: Initializer<T>, cfg: ResConfig) -> &Resource<T> {
    return &Resource<T> { name: name, initializer: f, cfg: cfg }
}
