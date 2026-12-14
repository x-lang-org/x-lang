// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue53309.x
module main

export interface TaskInput {
    private function deps() -> [&TaskDefinition]
}

export interface Value<T> extends MetaValue {}

interface MetaValue extends TaskInput {}

struct TaskDefinition {}

struct TaskResult {
    task: &TaskDefinition,
}

function (tr: &TaskResult).deps() -> [&TaskDefinition] {
    return nil
}

function use<T>(v: Value<T>) {
    let (_, ok) = try_as<&TaskResult>(v)
    if not ok {
        panic("output must be *taskResult")
    }
}

function main() {
    let tr = &TaskResult { task: &TaskDefinition {} }
    use<string>(tr as Value<string>)
}
