// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This code failed on arm64 in the register allocator.
// See issue 33355.

// X 0.0.1 — test/fixedbugs/issue33355.x
module server

import bytes
import sync

struct Client {
    junk: [integer; 4],
    mu: sync::Mutex,
    srv: &Server,
    gw: &Gateway,
    msgb: [byte; 100],
}

struct Gateway {
    cfg: &GatewayCfg,
    outsim: &sync::Map,
}

struct GatewayCfg {
    reply_pfx: [byte],
}

export struct Account {
    export name: string,
}

export struct Server {
    gateway: &SrvGateway,
}

struct SrvGateway {
    outo: [&Client],
}

struct Subscription {
    queue: [byte],
    client: &Client,
}

struct Outsie {
    ni: {string: struct {}},
    sl: &Sublist,
    qsubs: integer,
}

export struct Sublist {}

export struct SublistResult {
    psubs: [&Subscription],
    qsubs: [[&Subscription]],
}

let sub_pool = &sync::Pool {}

function (c: &Client).send_msg_to_gateways(acc: &Account, msg: [byte], subject: [byte], reply: [byte], mutable qgroups: [[byte]]) {
    let mutable gws: [&Client] = nil
    let gw = c.srv.gateway
    {
        let mutable i = 0
        while i < gw.outo.length() {
            gws = gws.appending(gw.outo[i])
            i += 1
        }
    }
    let subj = subject as string
    let queuesa = ([byte; 512])::zero()
    let mutable queues = queuesa[..<0]
    let mutable mreply: [byte] = nil
    let mutable dst_pfx: [byte] = nil
    let mutable check_reply = reply.length() > 0
    let mutable sub = assert_as<&Subscription>(sub_pool.get())
    if subject_starts_with_gateway_reply_prefix(subject) {
        dst_pfx = subject[..<8]
    }
    {
        let mutable i = 0
        while i < gws.length() {
            let mutable gwc = gws[i]
            if dst_pfx != nil {
                gwc.mu.lock()
                let ok = bytes::equal(dst_pfx, gwc.gw.cfg.reply_pfx)
                gwc.mu.unlock()
                if not ok {
                    i += 1
                    continue
                }
            } else {
                let qr = gwc.gateway_interest(acc.name, subj)
                queues = queuesa[..<0]
                {
                    let mutable i = 0
                    while i < qr.qsubs.length() {
                        let qsubs = qr.qsubs[i]
                        let queue = qsubs[0].queue
                        let mutable add = true
                        for qn in qgroups {
                            if bytes::equal(queue, qn) {
                                add = false
                                break
                            }
                        }
                        if add {
                            qgroups = qgroups.appending(queue)
                        }
                        i += 1
                    }
                }
                if queues.length() == 0 {
                    i += 1
                    continue
                }
            }
            if check_reply {
                check_reply = false
                mreply = reply
            }
            let mutable mh = c.msgb[..<10]
            mh = mh.extend(subject)
            if queues.length() > 0 {
                mh = mh.extend(mreply)
                mh = mh.extend(queues)
            }
            sub.client = gwc
            i += 1
        }
    }
    sub_pool.put(sub)
}

function subject_starts_with_gateway_reply_prefix(subj: [byte]) -> boolean {
    return subj.length() > 8 and subj[..<4] as string == "foob"
}

function (mutable c: &Client).gateway_interest(acc: string, subj: string) -> &SublistResult {
    let (ei, _) = c.gw.outsim.load(acc)
    let mutable r: &SublistResult = nil
    let mutable e = assert_as<&Outsie>(ei)
    r = e.sl.match(subj)
    return r
}

export function (s: &Sublist).match(subject: string) -> &SublistResult {
    return nil
}
