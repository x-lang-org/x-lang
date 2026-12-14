// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/netip/export_test.go
module netip

import unique

export let z0 = z0_inner

export let z4 = z4_inner

export let z6noz = z6noz_inner

export alias Uint128 = Uint128_inner

export alias AddrDetail = AddrDetail_inner

export function make_addr_detail(is_v6: boolean, zone_v6: string) -> AddrDetail {
    return AddrDetail { is_v6: is_v6, zone_v6: zone_v6 }
}

export function mk128(hi: uint64, lo: uint64) -> Uint128 {
    return Uint128_inner { hi: hi, lo: lo }
}

export function mk_addr(u: Uint128, z: unique::Handle<AddrDetail>) -> Addr {
    return Addr { addr: u, z: z }
}

export function i_pv4(a: uint8, b: uint8, c: uint8, d: uint8) -> Addr {
    return addr_from4(([byte; 4]) { a, b, c, d })
}

export let test_append_to_marshal = test_append_to_marshal_inner

export function (a: Addr).is_zero() -> boolean {
    return a.is_zero_inner()
}

export function (p: Prefix).is_zero() -> boolean {
    return p.is_zero_inner()
}
