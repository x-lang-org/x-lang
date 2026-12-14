// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/cache.go
module tls

import crypto.x509
import runtime
import sync
import weak

// WeakCertCache provides a cache of *x509.Certificates, allowing multiple
// connections to reuse parsed certificates, instead of re-parsing the
// certificate for every connection, which is an expensive operation.
struct WeakCertCache {
    export map: sync::Map,
}

export function (self_recv: &WeakCertCache).clear() {
    self_recv.map.clear()
}

export function (self_recv: &WeakCertCache).compare_and_delete(key: any, old: any) -> boolean {
    return self_recv.map.compare_and_delete(key, old)
}

export function (self_recv: &WeakCertCache).compare_and_swap(key: any, old: any, new: any) -> boolean {
    return self_recv.map.compare_and_swap(key, old, new)
}

export function (self_recv: &WeakCertCache).delete(key: any) {
    self_recv.map.delete(key)
}

export function (self_recv: &WeakCertCache).load(key: any) -> (any, boolean) {
    return self_recv.map.load(key)
}

export function (self_recv: &WeakCertCache).load_and_delete(key: any) -> (any, boolean) {
    return self_recv.map.load_and_delete(key)
}

export function (self_recv: &WeakCertCache).load_or_store(key: any, value: any) -> (any, boolean) {
    return self_recv.map.load_or_store(key, value)
}

export function (self_recv: &WeakCertCache).range(f: (any, any) -> boolean) {
    self_recv.map.range(f)
}

export function (self_recv: &WeakCertCache).store(key: any, value: any) {
    self_recv.map.store(key, value)
}

export function (self_recv: &WeakCertCache).swap(key: any, value: any) -> (any, boolean) {
    return self_recv.map.swap(key, value)
}

function (mutable wcc: &WeakCertCache).new_cert(der: [byte]) -> (&x509::Certificate, Error) {
    {
        let (entry, ok) = wcc.map.load(der as string)
        if ok {
            {
                let v = (assert_as<weak::Pointer<x509::Certificate>>(entry)).value()
                if v != nil {
                    return (v, nil)
                }
            }
        }
    }
    let (cert, err) = x509::parse_certificate(der)
    if err != nil {
        return (nil, err)
    }
    let wp = weak::make(cert)
    {
        let (entry, loaded) = wcc.map.load_or_store(der as string, wp)
        if not loaded {
            runtime::add_cleanup(cert, function(_: any) {
                wcc.map.compare_and_delete(der as string, entry)
            }, der as string as any)
        } else {
            {
                let v = (assert_as<weak::Pointer<x509::Certificate>>(entry)).value()
                if v != nil {
                    return (v, nil)
                } else {
                    if wcc.map.compare_and_swap(der as string, entry, wp) {
                        runtime::add_cleanup(cert, function(_: any) {
                            wcc.map.compare_and_delete(der as string, wp)
                        }, der as string as any)
                    }
                }
            }
        }
    }
    return (cert, nil)
}

let mutable global_cert_cache = &WeakCertCache {}
