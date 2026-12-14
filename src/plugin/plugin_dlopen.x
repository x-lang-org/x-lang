// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (linux && cgo) || (darwin && cgo) || (freebsd && cgo)

// Translated from go1.27.5 src/plugin/plugin_dlopen.go
module plugin

import "C" as c
import errors
import sync
import unsafe

function open(mutable name: string) -> (&Plugin, Error) {
    let mutable c_path = ([byte])::with_length(c::path_max + 1)
    let mutable c_rel_name = ([byte])::with_length(name.length() + 1)
    c_rel_name.copy_from(name)
    if c::realpath((*c::char)((&c_rel_name[0]) as unsafe::Pointer), (*c::char)((&c_path[0]) as unsafe::Pointer)) == nil {
        return (nil, errors::new("plugin.Open(\"" + name + "\"): realpath failed"))
    }
    let filepath = c::go_string((*c::char)((&c_path[0]) as unsafe::Pointer))
    plugins_mu.lock()
    {
        let p = plugins[filepath]
        if p != nil {
            plugins_mu.unlock()
            if p.err != "" {
                return (nil, errors::new("plugin.Open(\"" + name + "\"): " + p.err + " (previous failure)"))
            }
            p.loaded.receive()
            return (p, nil)
        }
    }
    let mutable c_err: &c::Char = any::zero()
    let h = c::plugin_open((*c::char)((&c_path[0]) as unsafe::Pointer), &c_err)
    if h == 0 {
        plugins_mu.unlock()
        return (nil, errors::new("plugin.Open(\"" + name + "\"): " + c::go_string(c_err)))
    }
    if name.length() > 3 and name[name.length() - 3..] == ".so" {
        name = name[..<name.length() - 3]
    }
    if plugins == nil {
        plugins = ({string: &Plugin})::new()
    }
    let (pluginpath, syms, init_tasks, errstr) = lastmoduleinit()
    if errstr != "" {
        plugins[filepath] = &Plugin { pluginpath: pluginpath, err: errstr }
        plugins_mu.unlock()
        return (nil, errors::new("plugin.Open(\"" + name + "\"): " + errstr))
    }
    let mutable p = &Plugin { pluginpath: pluginpath, loaded: Channel<struct {}>::new() }
    plugins[filepath] = p
    plugins_mu.unlock()
    do_init(init_tasks)
    let mutable updated_syms = ({string: any})::new()
    for (sym_name, sym) in syms {
        let is_func = sym_name[0] == '.'
        if is_func {
            syms.remove(sym_name)
            sym_name = sym_name[1..]
        }
        let full_name = pluginpath + "." + sym_name
        let mutable cname = ([byte])::with_length(full_name.length() + 1)
        cname.copy_from(full_name)
        let mutable p = c::plugin_lookup(h, (*c::char)((&cname[0]) as unsafe::Pointer), &c_err)
        if p == nil {
            return (nil, errors::new("plugin.Open(\"" + name + "\"): could not find symbol " + sym_name + ": " + c::go_string(c_err)))
        }
        let mutable valp = (&sym) as unsafe::Pointer as &[unsafe::Pointer; 2]
        if is_func {
            (*valp)[1] = (&p) as unsafe::Pointer
        } else {
            (*valp)[1] = p
        }
        updated_syms[sym_name] = sym
    }
    p.syms = updated_syms
    p.loaded.close()
    return (p, nil)
}

function lookup(p: &Plugin, sym_name: string) -> (Symbol, Error) {
    {
        let s = p.syms[sym_name]
        if s != nil {
            return (s, nil)
        }
    }
    return (nil, errors::new("plugin: symbol " + sym_name + " not found in plugin " + p.pluginpath))
}

//go:linkname plugins_mu plugin.pluginsMu
let mutable plugins_mu: sync::Mutex

let mutable plugins: {string: &Plugin}

// lastmoduleinit is defined in package runtime.
extern function lastmoduleinit() -> (string, {string: any}, [&InitTask], string)

// do_init is defined in package runtime.
//go:linkname do_init runtime.doInit
extern function do_init(t: [&InitTask])

struct InitTask {}
