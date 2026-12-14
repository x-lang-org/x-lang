// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/dns/dnsmessage/svcb.go
module dnsmessage

import slices

// An SVCBResource is an SVCB Resource record.
export struct SVCBResource {
    export priority: uint16,
    export target: Name,
    export params: [SVCParam],
}

function (r: &SVCBResource).real_type() -> Type {
    return TYPE_SVCB
}

// SVCBResource.go_string implements fmt.GoStringer.GoString.
export function (mutable r: &SVCBResource).go_string() -> string {
    let mutable b = ("dnsmessage.SVCBResource{" + "Priority: " + print_uint16(r.priority) + ", " + "Target: " + r.target.go_string() + ", " + "Params: []dnsmessage.SVCParam{") as [byte]
    if r.params.length() > 0 {
        b = b.extend(r.params[0].go_string())
        for p in r.params[1..] {
            b = b.extend(", " + p.go_string())
        }
    }
    b = b.extend("}}")
    return b as string
}

// An HTTPSResource is an HTTPS Resource record.
// It has the same format as the SVCB record.
export struct HTTPSResource {
    export svcb_resource: SVCBResource,
}

export function (self_recv: &HTTPSResource).delete_param(key: SVCParamKey) -> boolean {
    return self_recv.svcb_resource.delete_param(key)
}

export function (self_recv: &HTTPSResource).get_param(key: SVCParamKey) -> ([byte], boolean) {
    return self_recv.svcb_resource.get_param(key)
}

export function (self_recv: &HTTPSResource).set_param(key: SVCParamKey, value: [byte]) {
    self_recv.svcb_resource.set_param(key, value)
}

function (self_recv: &HTTPSResource).pack(msg: [byte], p_1: {string: uint16}, p_2: integer) -> ([byte], Error) {
    return self_recv.svcb_resource.pack(msg, p_1, p_2)
}

function (r: &HTTPSResource).real_type() -> Type {
    return TYPE_HTTPS
}

// HTTPSResource.go_string implements fmt.GoStringer.GoString.
export function (mutable r: &HTTPSResource).go_string() -> string {
    return "dnsmessage.HTTPSResource{SVCBResource: " + r.svcb_resource.go_string() + "}"
}

// SVCBResource.get_param returns a parameter value by key.
export function (r: &SVCBResource).get_param(key: SVCParamKey) -> ([byte], boolean) {
    for i in 0..<r.params.length() {
        if r.params[i].key == key {
            return (r.params[i].value, true)
        }
        if r.params[i].key > key {
            break
        }
    }
    return (nil, false)
}

// SVCBResource.set_param sets a parameter value by key.
// The Params list is kept sorted by key.
export function (mutable r: &SVCBResource).set_param(key: SVCParamKey, value: [byte]) {
    let mutable i = 0
    while i < r.params.length() {
        if r.params[i].key >= key {
            break
        }
        i += 1
    }
    if i < r.params.length() and r.params[i].key == key {
        r.params[i].value = value
        return
    }
    r.params = slices::insert(r.params, i, SVCParam { key: key, value: value })
}

// SVCBResource.delete_param deletes a parameter by key.
// It returns true if the parameter was present.
export function (mutable r: &SVCBResource).delete_param(key: SVCParamKey) -> boolean {
    for i in 0..<r.params.length() {
        if r.params[i].key == key {
            r.params = slices::delete(r.params, i, i + 1)
            return true
        }
        if r.params[i].key > key {
            break
        }
    }
    return false
}

// A SVCParam is a service parameter.
export struct SVCParam {
    export key: SVCParamKey,
    export value: [byte],
}

// SVCParam.go_string implements fmt.GoStringer.GoString.
export function (p: SVCParam).go_string() -> string {
    return "dnsmessage.SVCParam{" + "Key: " + p.key.go_string() + ", " + "Value: []byte{" + print_byte_slice(p.value) + "}}"
}

// A SVCParamKey is a key for a service parameter.
export type SVCParamKey = uint16

export const SVC_PARAM_MANDATORY: SVCParamKey = 0

export const SVC_PARAM_ALPN: SVCParamKey = 1

export const SVC_PARAM_NO_DEFAULT_ALPN: SVCParamKey = 2

export const SVC_PARAM_PORT: SVCParamKey = 3

export const SVC_PARAM_I_PV4_HINT: SVCParamKey = 4

export const SVC_PARAM_ECH: SVCParamKey = 5

export const SVC_PARAM_I_PV6_HINT: SVCParamKey = 6

export const SVC_PARAM_DOH_PATH: SVCParamKey = 7

export const SVC_PARAM_OHTTP: SVCParamKey = 8

export const SVC_PARAM_TLS_SUPPORTED_GROUPS: SVCParamKey = 9

let svc_param_key_names = {
    SVC_PARAM_MANDATORY: "Mandatory",
    SVC_PARAM_ALPN: "ALPN",
    SVC_PARAM_NO_DEFAULT_ALPN: "NoDefaultALPN",
    SVC_PARAM_PORT: "Port",
    SVC_PARAM_I_PV4_HINT: "IPv4Hint",
    SVC_PARAM_ECH: "ECH",
    SVC_PARAM_I_PV6_HINT: "IPv6Hint",
    SVC_PARAM_DOH_PATH: "DOHPath",
    SVC_PARAM_OHTTP: "OHTTP",
    SVC_PARAM_TLS_SUPPORTED_GROUPS: "TLSSupportedGroups",
}

// SVCParamKey.string implements fmt.Stringer.String.
export function (k: SVCParamKey).string() -> string {
    {
        let (n, ok) = svc_param_key_names[k]
        if ok {
            return n
        }
    }
    return print_uint16(k as uint16)
}

// SVCParamKey.go_string implements fmt.GoStringer.GoString.
export function (k: SVCParamKey).go_string() -> string {
    {
        let (n, ok) = svc_param_key_names[k]
        if ok {
            return "dnsmessage.SVCParam" + n
        }
    }
    return print_uint16(k as uint16)
}

function (mutable r: &SVCBResource).pack(mutable msg: [byte], _: {string: uint16}, _: integer) -> ([byte], Error) {
    let old_msg = msg
    msg = pack_uint16(msg, r.priority)
    let mutable err: Error = nil
    (msg, err) = r.target.pack(msg, nil, 0)
    if err != nil {
        return (old_msg, &NestedError { s: "SVCBResource.Target", err: err })
    }
    let previous_key: SVCParamKey = 0
    for (i, param) in r.params {
        if i > 0 and param.key <= previous_key {
            return (old_msg, &NestedError { s: "SVCBResource.Params", err: err_param_out_of_order })
        }
        if param.value.length() > (1 << 16) - 1 {
            return (old_msg, &NestedError { s: "SVCBResource.Params", err: err_too_long_svcb_value })
        }
        msg = pack_uint16(msg, param.key as uint16)
        msg = pack_uint16(msg, param.value.length() as uint16)
        msg = msg.extend(param.value)
    }
    return (msg, nil)
}

function unpack_svcb_resource(msg: [byte], mutable off: integer, length: uint16) -> (SVCBResource, Error) {
    let mutable r = SVCBResource {}
    let mutable params_off = off
    let body_end = off + (length as integer)
    let mutable err: Error = nil
    {
        (r.priority, params_off, err) = unpack_uint16(msg, params_off)
        if err != nil {
            return (SVCBResource {}, &NestedError { s: "Priority", err: err })
        }
    }
    {
        (params_off, err) = r.target.unpack(msg, params_off)
        if err != nil {
            return (SVCBResource {}, &NestedError { s: "Target", err: err })
        }
    }
    let mutable n = 0
    let mutable total_value_len: uint16 = 0
    off = params_off
    let previous_key: uint16 = 0
    while off < body_end {
        let mutable key: uint16 = 0
        let mutable size: uint16 = 0
        {
            (key, off, err) = unpack_uint16(msg, off)
            if err != nil {
                return (SVCBResource {}, &NestedError { s: "Params key", err: err })
            }
        }
        if n > 0 and key <= previous_key {
            return (SVCBResource {}, &NestedError { s: "Params", err: err_param_out_of_order })
        }
        {
            (size, off, err) = unpack_uint16(msg, off)
            if err != nil {
                return (SVCBResource {}, &NestedError { s: "Params value length", err: err })
            }
        }
        if off + (size as integer) > body_end {
            return (SVCBResource {}, err_resource_len)
        }
        total_value_len += size
        off += size as integer
        n += 1
    }
    if off != body_end {
        return (SVCBResource {}, err_resource_len)
    }
    r.params = ([SVCParam])::with_length(n)
    let mutable values_buf = ([byte])::with_length(total_value_len)
    off = params_off
    {
        let mutable i = 0
        while i < n {
            let mutable p = &r.params[i]
            let mutable key: uint16 = 0
            let mutable size: uint16 = 0
            {
                (key, off, err) = unpack_uint16(msg, off)
                if err != nil {
                    return (SVCBResource {}, &NestedError { s: "param key", err: err })
                }
            }
            p.key = key as SVCParamKey
            {
                (size, off, err) = unpack_uint16(msg, off)
                if err != nil {
                    return (SVCBResource {}, &NestedError { s: "param length", err: err })
                }
            }
            if msg[off..].length() < size as integer {
                return (SVCBResource {}, &NestedError { s: "param value", err: err_calc_len })
            }
            if values_buf.copy_from(msg[off..][..<size as integer]) != size as integer {
                return (SVCBResource {}, &NestedError { s: "param value", err: err_calc_len })
            }
            p.value = values_buf[..<size].clip()
            values_buf = values_buf[size..]
            off += size as integer
            i += 1
        }
    }
    return (r, nil)
}

// Parser.generic_svcb_resource parses a single Resource Record compatible with SVCB.
function (mutable p: &Parser).generic_svcb_resource(svcb_type: Type) -> (SVCBResource, Error) {
    if not p.res_header_valid or p.res_header_type != svcb_type {
        return (SVCBResource {}, err_not_started)
    }
    let (r, err) = unpack_svcb_resource(p.msg, p.off, p.res_header_length)
    if err != nil {
        return (SVCBResource {}, err)
    }
    p.off += p.res_header_length as integer
    p.res_header_valid = false
    p.index += 1
    return (r, nil)
}

// Parser.svcb_resource parses a single SVCBResource.
// One of the XXXHeader methods must have been called before calling this
// method.
export function (mutable p: &Parser).svcb_resource() -> (SVCBResource, Error) {
    return p.generic_svcb_resource(TYPE_SVCB)
}

// Parser.https_resource parses a single HTTPSResource.
// One of the XXXHeader methods must have been called before calling this
// method.
export function (mutable p: &Parser).https_resource() -> (HTTPSResource, Error) {
    let (svcb, err) = p.generic_svcb_resource(TYPE_HTTPS)
    if err != nil {
        return (HTTPSResource {}, err)
    }
    return (HTTPSResource { svcb_resource: svcb }, nil)
}

// Builder.generic_svcb_resource is the generic implementation for adding SVCB-like resources.
function (mutable b: &Builder).generic_svcb_resource(mutable h: ResourceHeader, mutable r: SVCBResource) -> Error {
    {
        let err = b.check_resource_section()
        if err != nil {
            return err
        }
    }
    let (mutable msg, len_off, mutable err) = h.pack(b.msg, b.compression, b.start)
    if err != nil {
        return &NestedError { s: "ResourceHeader", err: err }
    }
    let pre_len = msg.length()
    {
        (msg, err) = r.pack(msg, b.compression, b.start)
        if err != nil {
            return &NestedError { s: "ResourceBody", err: err }
        }
    }
    {
        let err = h.fix_len(msg, len_off, pre_len)
        if err != nil {
            return err
        }
    }
    {
        let err = b.increment_section_count()
        if err != nil {
            return err
        }
    }
    b.msg = msg
    return nil
}

// Builder.svcb_resource adds a single SVCBResource.
export function (mutable b: &Builder).svcb_resource(mutable h: ResourceHeader, mutable r: SVCBResource) -> Error {
    h.type = r.real_type()
    return b.generic_svcb_resource(h, r)
}

// Builder.https_resource adds a single HTTPSResource.
export function (mutable b: &Builder).https_resource(mutable h: ResourceHeader, mutable r: HTTPSResource) -> Error {
    h.type = r.real_type()
    return b.generic_svcb_resource(h, r.svcb_resource)
}
