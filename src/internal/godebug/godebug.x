// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package godebug makes the settings in the $GODEBUG environment variable
// available to other packages. These settings are often used for compatibility
// tweaks, when we need to change a default behavior but want to let users
// opt back in to the original. For example GODEBUG=http2server=0 disables
// HTTP/2 support in the net/http server.
//
// In typical usage, code should declare a Setting as a global
// and then call Value each time the current setting value is needed:
//
//	var http2server = godebug.New("http2server")
//
//	func ServeConn(c net.Conn) {
//		if http2server.Value() == "0" {
//			disallow HTTP/2
//			...
//		}
//		...
//	}
//
// Each time a non-default setting causes a change in program behavior,
// code must call [Setting.IncNonDefault] to increment a counter that can
// be reported by [runtime/metrics.Read]. The call must only happen when
// the program executes a non-default behavior, not just when the setting
// is set to a non-default value. This is occasionally (but very rarely)
// infeasible, in which case the internal/godebugs table entry must set
// Opaque: true, and the documentation in doc/godebug.md should
// mention that metrics are unavailable.
//
// Conventionally, the global variable representing a godebug is named
// for the godebug itself, with no case changes:
//
//	var gotypesalias = godebug.New("gotypesalias") // this
//	var goTypesAlias = godebug.New("gotypesalias") // NOT THIS
//
// The test in internal/godebugs that checks for use of IncNonDefault
// requires the use of this convention.
//
// Note that counters used with IncNonDefault must be added to
// various tables in other packages. See the [Setting.IncNonDefault]
// documentation for details.

// Translated from go1.27.5 src/internal/godebug/godebug.go
module godebug

import internal.bisect
import internal.godebugs
import sync
import sync.atomic
import unsafe
import unsafe as _

// A Setting is a single setting in the $GODEBUG environment variable.
export struct Setting {
    name_field: string,
    once: sync::Once,
    setting: &Setting_inner,
}

struct Setting_inner {
    value: atomic::Pointer<Value>,
    non_default_once: sync::Once,
    non_default: atomic::Uint64,
    info: &godebugs::Info,
}

struct Value {
    text: string,
    bisect: &bisect::Matcher,
}

//go:linkname new internal/godebug.New
// new returns a new Setting for the $GODEBUG setting with the given name.
// GODEBUGs meant for use by end users must be listed in ../godebugs/table.go,
// which is used for generating and checking various documentation.
// If the name is not listed in that table, New will succeed but calling Value
// on the returned Setting will panic.
// To disable that panic for access to an undocumented setting,
// prefix the name with a #, as in godebug.New("#gofsystrace").
// The # is a signal to New but not part of the key used in $GODEBUG.
// Note that almost all settings should arrange to call [IncNonDefault] precisely
// when program behavior is changing from the default due to the setting
// (not just when the setting is different, but when program behavior changes).
// See the [internal/godebug] package comment for more.
export function new(name: string) -> &Setting {
    return &Setting { name_field: name }
}

// Setting.name returns the name of the setting.
export function (s: &Setting).name() -> string {
    if s.name_field != "" and s.name_field[0] == '#' {
        return s.name_field[1..]
    }
    return s.name_field
}

// Setting.undocumented reports whether this is an undocumented setting.
export function (s: &Setting).undocumented() -> boolean {
    return s.name_field != "" and s.name_field[0] == '#'
}

// Setting.string returns a printable form for the setting: name=value.
export function (mutable s: &Setting).string() -> string {
    return s.name() + "=" + s.value()
}

// Setting.inc_non_default increments the non-default behavior counter
// associated with the given setting.
// This counter is exposed in the runtime/metrics value
// /godebug/non-default-behavior/<name>:events.
// Note that Value must be called at least once before IncNonDefault.
export function (mutable s: &Setting).inc_non_default() {
    s.setting.non_default_once.do(s.register)
    s.setting.non_default.add(1)
}

function (mutable s: &Setting).register() {
    if s.setting.info == nil or s.setting.info.opaque {
        panic("godebug: unexpected IncNonDefault of " + s.name_field)
    }
    register_metric("/godebug/non-default-behavior/" + s.name() + ":events", s.setting.non_default.load)
}

// cache is a cache of all the GODEBUG settings,
// a locked map[string]*atomic.Pointer[string].
// All Settings with the same name share a single
// *atomic.Pointer[string], so that when GODEBUG
// changes only that single atomic string pointer
// needs to be updated.
// A name appears in the values map either if it is the
// name of a Setting for which Value has been called
// at least once, or if the name has ever appeared in
// a name=value pair in the $GODEBUG environment variable.
// Once entered into the map, the name is never removed.
let mutable cache: sync::Map

let mutable empty: Value

// Setting.value returns the current value for the GODEBUG setting s.
// Value maintains an internal cache that is synchronized
// with changes to the $GODEBUG environment variable,
// making Value efficient to call as frequently as needed.
// Clients should therefore typically not attempt their own
// caching of Value's result.
export function (mutable s: &Setting).value() -> string {
    s.once.do(function() {
        s.setting = lookup(s.name())
        if s.setting.info == nil and not s.undocumented() {
            panic("godebug: Value of name not listed in godebugs.All: " + s.name_field)
        }
    })
    let mutable v = *s.setting.value.load()
    if v.bisect != nil and not v.bisect.stack(&stderr) {
        return ""
    }
    return v.text
}

// lookup returns the unique *setting value for the given name.
function lookup(name: string) -> &Setting_inner {
    {
        let (v, ok) = cache.load(name)
        if ok {
            return assert_as<&Setting_inner>(v)
        }
    }
    let mutable s = &Setting_inner {}
    s.info = godebugs::lookup(name)
    s.value.store(&empty)
    {
        let (v, loaded) = cache.load_or_store(name, s)
        if loaded {
            return assert_as<&Setting_inner>(v)
        }
    }
    return s
}

// set_update is provided by package runtime.
// It calls update(def, env), where def is the default GODEBUG setting
// and env is the current value of the $GODEBUG environment variable.
// After that first call, the runtime calls update(def, env)
// again each time the environment variable changes
// (due to use of os.Setenv, for example).
//go:linkname set_update internal/godebug.setUpdate
extern function set_update(update: (string, string) -> unit)

// register_metric is provided by package runtime.
// It forwards registrations to runtime/metrics.
//go:linkname register_metric internal/godebug.registerMetric
extern function register_metric(name: string, read: () -> uint64)

// set_new_inc_non_default is provided by package runtime.
// The runtime can do
// inc := newNonDefaultInc(name)
// instead of
// inc := godebug.New(name).IncNonDefault
// since it cannot import godebug.
//go:linkname set_new_inc_non_default internal/godebug.setNewIncNonDefault
extern function set_new_inc_non_default(new_inc_non_default: (string) -> () -> unit)

function init() {
    set_update(update)
    set_new_inc_non_default(new_inc_non_default)
}

//go:linkname new_inc_non_default internal/godebug.newIncNonDefault
function new_inc_non_default(name: string) -> () -> unit {
    let mutable s = new(name)
    s.value()
    return s.inc_non_default
}

//go:linkname update_mu internal/godebug.updateMu
let mutable update_mu: sync::Mutex

// update records an updated GODEBUG setting.
// def is the default GODEBUG setting for the running binary,
// and env is the current value of the $GODEBUG environment variable.
function update(def: string, env: string) {
    update_mu.lock()
    defer update_mu.unlock()
    let mutable did = ({string: boolean})::new()
    cache.range(function(name: any, s: any) -> boolean {
        {
            let info = (assert_as<&Setting_inner>(s)).info
            if info != nil and info.immutable {
                did[assert_as<string>(name)] = true
            }
        }
        return true
    })
    parse(did, env)
    parse(did, def)
    cache.range(function(name: any, s: any) -> boolean {
        if not did[assert_as<string>(name)] {
            (assert_as<&Setting_inner>(s)).value.store(&empty)
        }
        return true
    })
}

// parse parses the GODEBUG setting string s,
// which has the form k=v,k2=v2,k3=v3.
// Later settings override earlier ones.
// Parse only updates settings k=v for which did[k] = false.
// It also sets did[k] = true for settings that it updates.
// Each value v can also have the form v#pattern,
// in which case the GODEBUG is only enabled for call stacks
// matching pattern, for use with golang.org/x/tools/cmd/bisect.
function parse(mutable did: {string: boolean}, s: string) {
    let mutable end = s.length()
    let mutable eq = -1
    {
        let mutable i = end - 1
        while i >= -1 {
            if i == -1 or s[i] == ',' {
                if eq >= 0 {
                    let name = s[i + 1..<eq]
                    let arg = s[eq + 1..<end]
                    if not did[name] {
                        did[name] = true
                        let mutable v = &Value { text: arg }
                        {
                            let mutable j = 0
                            while j < arg.length() {
                                if arg[j] == '#' {
                                    v.text = arg[..<j]
                                    (v.bisect, _) = bisect::new(arg[j + 1..])
                                    break
                                }
                                j += 1
                            }
                        }
                        lookup(name).value.store(v)
                    }
                }
                eq = -1
                end = i
            } else if s[i] == '=' {
                eq = i
            }
            i -= 1
        }
    }
}

struct RuntimeStderr {}

let mutable stderr: RuntimeStderr

export function (&RuntimeStderr).write(mutable b: [byte]) -> (integer, Error) {
    if b.length() > 0 {
        write(2, (&b[0]) as unsafe::Pointer, b.length() as int32)
    }
    return (b.length(), nil)
}

// Since we cannot import os or syscall, use the runtime's write function
// to print to standard error.
//go:linkname write runtime.write
extern function write(fd: uintptr, p: unsafe::Pointer, n: int32) -> int32
