// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue56990.x
module main

import fmt
import path.filepath
import testing

let mutable t: &testing::T

export struct TypeMeta {
    export kind: string,
    export api_version: string,
}

export struct ObjectMeta {
    export name: string,
    export generate_name: string,
    export namespace: string,
    export self_link: string,
}

export struct ConfigSpec {
    export disks: [DiskSpec],
    export storage_class: string,
}

export struct DiskSpec {
    export name: string,
    export size: string,
    export storage_class: string,
    export annotations: {string: string},
    export volume_name: string,
}

// Config is the Schema for the configs API.
export struct Config {
    export type_meta: TypeMeta,
    export object_meta: ObjectMeta,
    export spec: ConfigSpec,
}

function find_disk_size(disk_spec: &DiskSpec, config_spec: &ConfigSpec) -> string {
    t.log(fmt::sprintf("Hello World"))
    return disk_spec.size
}

function find_storage_class_name(mutable disk_spec: &DiskSpec, mutable config_spec: &ConfigSpec) -> &string {
    if disk_spec.storage_class != "" {
        return &disk_spec.storage_class
    }
    if config_spec != nil {
        for d in config_spec.disks {
            if d.name == disk_spec.name {
                if d.storage_class != "" {
                    return &d.storage_class
                }
                break
            }
        }
        if config_spec.storage_class != "" {
            return &config_spec.storage_class
        }
    }
    return nil
}

export function bar(mutable config: &Config) -> &ConfigSpec {
    let mutable config_spec: &ConfigSpec = nil
    if config != nil {
        config_spec = &config.spec
    }
    return config_spec
}

export function foo(mutable disk_spec: DiskSpec, config: &Config) {
    let mutable cs = bar(config)
    _ = find_disk_size(&disk_spec, cs)
    cs = bar(config)
    _ = find_storage_class_name(&disk_spec, cs)
}

export function test_panic(tt: &testing::T) {
    t = tt
    let myarray = [filepath::join("..", "config", "crd", "bases")]
    {
        let mutable i = 0
        while i < 1000 {
            foo(DiskSpec { name: "DataDisk", size: "1Gi" }, nil)
            i += 1
        }
    }
    t.log(myarray)
}

// Hack to run tests in a playground
function match_string(a: string, b: string) -> (boolean, Error) {
    return (a == b, nil)
}

function main() {
    let test_suite: [testing::InternalTest] = [testing::InternalTest { name: "TestPanic", f: test_panic }]
    testing::main(match_string, test_suite, nil, nil)
}
