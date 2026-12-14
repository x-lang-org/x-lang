// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// DNS client: see RFC 1035.
// Has to be linked into package net for Dial.
// TODO(rsc):
//	Could potentially handle many outstanding lookups faster.
//	Random UDP source port (net.Dial should do that for us).
//	Random request IDs.

// Translated from go1.27.5 src/net/dnsclient_unix.go
module net

import context
import errors
import internal.bytealg
import internal.godebug
import internal.strconv
import internal.stringslite
import io
import os
import runtime
import sync
import sync.atomic
import time
import "golang.org/x/net/dns/dnsmessage"

// to be used as a useTCP parameter to exchange
const USE_TCP_ONLY = true

const USE_UDP_OR_TCP = false

// Maximum DNS packet size.
// Value taken from https://dnsflagday.net/2020/.
const MAX_DNS_PACKET_SIZE = 1232

let err_lame_referral = errors::new("lame referral")

let err_cannot_unmarshal_dns_message = errors::new("cannot unmarshal DNS message")

let err_cannot_marshal_dns_message = errors::new("cannot marshal DNS message")

let err_server_misbehaving = errors::new("server misbehaving")

let err_invalid_dns_response = errors::new("invalid DNS response")

let err_no_answer_from_dns_server = errors::new("no answer from DNS server")

// err_server_temporarily_misbehaving is like errServerMisbehaving, except
// that when it gets translated to a DNSError, the IsTemporary field
// gets set to true.
let err_server_temporarily_misbehaving = &TemporaryError { s: "server misbehaving" }

// netedns0 controls whether we send an EDNS0 additional header.
let mutable netedns0 = godebug::new("netedns0")

function new_request(q: dnsmessage::Question, ad: boolean) -> (uint16, [byte], [byte], Error) {
    let mutable id: uint16 = 0
    let mutable udp_req: [byte] = nil
    let mutable tcp_req: [byte] = nil
    let mutable err: Error = nil
    id = rand_int() as uint16
    let mutable b = dnsmessage::new_builder(([byte])::with_length_and_capacity(2, 514), dnsmessage::Header { id: id, recursion_desired: true, authentic_data: ad })
    {
        let err = b.start_questions()
        if err != nil {
            return (0, nil, nil, err)
        }
    }
    {
        let err = b.question(q)
        if err != nil {
            return (0, nil, nil, err)
        }
    }
    if netedns0.value() == "0" {
        netedns0.inc_non_default()
    } else {
        {
            let err = b.start_additionals()
            if err != nil {
                return (0, nil, nil, err)
            }
        }
        let mutable rh = dnsmessage::ResourceHeader {}
        {
            let err = rh.set_edns0(MAX_DNS_PACKET_SIZE, dnsmessage::R_CODE_SUCCESS, false)
            if err != nil {
                return (0, nil, nil, err)
            }
        }
        {
            let err = b.opt_resource(rh, dnsmessage::OPTResource {})
            if err != nil {
                return (0, nil, nil, err)
            }
        }
    }
    (tcp_req, err) = b.finish()
    if err != nil {
        return (0, nil, nil, err)
    }
    udp_req = tcp_req[2..]
    let l = tcp_req.length() - 2
    tcp_req[0] = (l >> 8) as byte
    tcp_req[1] = l as byte
    return (id, udp_req, tcp_req, nil)
}

function check_response(req_id: uint16, req_ques: dnsmessage::Question, resp_hdr: dnsmessage::Header, resp_ques: dnsmessage::Question) -> boolean {
    if not resp_hdr.response {
        return false
    }
    if req_id != resp_hdr.id {
        return false
    }
    if req_ques.type != resp_ques.type or req_ques.class != resp_ques.class or not equal_ascii_name(req_ques.name, resp_ques.name) {
        return false
    }
    return true
}

function dns_packet_round_trip(c: Conn, id: uint16, query: dnsmessage::Question, mutable b: [byte]) -> (dnsmessage::Parser, dnsmessage::Header, Error) {
    {
        let (_, err) = c.write(b)
        if err != nil {
            return (dnsmessage::Parser {}, dnsmessage::Header {}, err)
        }
    }
    b = ([byte])::with_length(MAX_DNS_PACKET_SIZE)
    loop {
        let (n, mutable err) = c.read(b)
        if err != nil {
            return (dnsmessage::Parser {}, dnsmessage::Header {}, err)
        }
        let mutable p = dnsmessage::Parser {}
        let mutable h = dnsmessage::Header {}
        (h, err) = p.start(b[..<n])
        if err != nil {
            continue
        }
        let mutable q = dnsmessage::Question {}
        (q, err) = p.question()
        if err != nil or not check_response(id, query, h, q) {
            continue
        }
        return (p, h, nil)
    }
}

function dns_stream_round_trip(c: Conn, id: uint16, query: dnsmessage::Question, mutable b: [byte]) -> (dnsmessage::Parser, dnsmessage::Header, Error) {
    {
        let (_, err) = c.write(b)
        if err != nil {
            return (dnsmessage::Parser {}, dnsmessage::Header {}, err)
        }
    }
    b = ([byte])::with_length(1280)
    {
        let (_, err) = io::read_full(c, b[..<2])
        if err != nil {
            return (dnsmessage::Parser {}, dnsmessage::Header {}, err)
        }
    }
    let l = ((b[0] as integer) << 8) | (b[1] as integer)
    if l > b.length() {
        b = ([byte])::with_length(l)
    }
    let (n, mutable err) = io::read_full(c, b[..<l])
    if err != nil {
        return (dnsmessage::Parser {}, dnsmessage::Header {}, err)
    }
    let mutable p = dnsmessage::Parser {}
    let mutable h = dnsmessage::Header {}
    (h, err) = p.start(b[..<n])
    if err != nil {
        return (dnsmessage::Parser {}, dnsmessage::Header {}, err_cannot_unmarshal_dns_message)
    }
    let mutable q = dnsmessage::Question {}
    (q, err) = p.question()
    if err != nil {
        return (dnsmessage::Parser {}, dnsmessage::Header {}, err_cannot_unmarshal_dns_message)
    }
    if not check_response(id, query, h, q) {
        return (dnsmessage::Parser {}, dnsmessage::Header {}, err_invalid_dns_response)
    }
    return (p, h, nil)
}

// Resolver.exchange sends a query on the connection and hopes for a response.
function (mutable r: &Resolver).exchange(ctx: context::Context, server: string, mutable q: dnsmessage::Question, timeout: time::Duration, use_tcp: boolean, ad: boolean) -> (dnsmessage::Parser, dnsmessage::Header, Error) {
    q.class = dnsmessage::CLASS_INET
    let (id, udp_req, tcp_req, err) = new_request(q, ad)
    if err != nil {
        return (dnsmessage::Parser {}, dnsmessage::Header {}, err_cannot_marshal_dns_message)
    }
    let mutable networks: [string] = nil
    if use_tcp {
        networks = ["tcp"]
    } else {
        networks = ["udp", "tcp"]
    }
    for network in networks {
        let (ctx, cancel) = context::with_deadline(ctx, time::now().add(timeout))
        defer cancel()
        let (c, mutable err) = r.dial_inner(ctx, network, server)
        if err != nil {
            return (dnsmessage::Parser {}, dnsmessage::Header {}, err)
        }
        {
            let (d, ok) = ctx.deadline()
            if ok and not d.is_zero() {
                c.set_deadline(d)
            }
        }
        let mutable p = dnsmessage::Parser {}
        let mutable h = dnsmessage::Header {}
        {
            let (_, ok) = try_as<PacketConn>(c)
            if ok {
                (p, h, err) = dns_packet_round_trip(c, id, q, udp_req)
            } else {
                (p, h, err) = dns_stream_round_trip(c, id, q, tcp_req)
            }
        }
        c.close()
        if err != nil {
            return (dnsmessage::Parser {}, dnsmessage::Header {}, map_err(err))
        }
        {
            let err = p.skip_question()
            if err != dnsmessage::err_section_done {
                return (dnsmessage::Parser {}, dnsmessage::Header {}, err_invalid_dns_response)
            }
        }
        if h.truncated and network == "udp" {
            continue
        }
        return (p, h, nil)
    }
    return (dnsmessage::Parser {}, dnsmessage::Header {}, err_no_answer_from_dns_server)
}

// check_header performs basic sanity checks on the header.
function check_header(mutable p: &dnsmessage::Parser, h: dnsmessage::Header) -> Error {
    let (rcode, has_add) = extract_extended_r_code(*p, h)
    if rcode == dnsmessage::R_CODE_NAME_ERROR {
        return err_no_such_host
    }
    let (_, err) = p.answer_header()
    if err != nil and err != dnsmessage::err_section_done {
        return err_cannot_unmarshal_dns_message
    }
    if rcode == dnsmessage::R_CODE_SUCCESS and not h.authoritative and not h.recursion_available and err == dnsmessage::err_section_done and not has_add {
        return err_lame_referral
    }
    if rcode != dnsmessage::R_CODE_SUCCESS and rcode != dnsmessage::R_CODE_NAME_ERROR {
        if rcode == dnsmessage::R_CODE_SERVER_FAILURE {
            return err_server_temporarily_misbehaving
        }
        return err_server_misbehaving
    }
    return nil
}

function skip_to_answer(mutable p: &dnsmessage::Parser, qtype: dnsmessage::Type) -> Error {
    loop {
        let (h, err) = p.answer_header()
        if err == dnsmessage::err_section_done {
            return err_no_such_host
        }
        if err != nil {
            return err_cannot_unmarshal_dns_message
        }
        if h.type == qtype {
            return nil
        }
        {
            let err = p.skip_answer()
            if err != nil {
                return err_cannot_unmarshal_dns_message
            }
        }
    }
}

// extract_extended_r_code extracts the extended RCode from the OPT resource (EDNS(0))
// If an OPT record is not found, the RCode from the hdr is returned.
// Another return value indicates whether an additional resource was found.
function extract_extended_r_code(mutable p: dnsmessage::Parser, hdr: dnsmessage::Header) -> (dnsmessage::RCode, boolean) {
    p.skip_all_answers()
    p.skip_all_authorities()
    let mutable has_add = false
    loop {
        let (mutable ahdr, err) = p.additional_header()
        if err != nil {
            return (hdr.r_code, has_add)
        }
        has_add = true
        if ahdr.type == dnsmessage::TYPE_OPT {
            return (ahdr.extended_r_code(hdr.r_code), has_add)
        }
        {
            let err = p.skip_additional()
            if err != nil {
                return (hdr.r_code, has_add)
            }
        }
    }
}

// Do a lookup for a single name, which must be rooted
// (otherwise answer will not find the answers).
function (mutable r: &Resolver).try_one_name(ctx: context::Context, mutable cfg: &DnsConfig, name: string, qtype: dnsmessage::Type) -> (dnsmessage::Parser, string, Error) {
    let mutable last_err: Error = nil
    let server_offset = cfg.server_offset()
    let s_len = cfg.servers.length() as uint32
    let (n, err) = dnsmessage::new_name(name)
    if err != nil {
        return (dnsmessage::Parser {}, "", &DNSError { err: err_cannot_marshal_dns_message.error(), name: name })
    }
    let q = dnsmessage::Question { name: n, type: qtype, class: dnsmessage::CLASS_INET }
    {
        let mutable i = 0
        while i < cfg.attempts {
            {
                let mutable j = 0 as uint32
                while j < s_len {
                    let server = cfg.servers[(server_offset + j) % s_len]
                    let (mutable p, h, err) = r.exchange(ctx, server, q, cfg.timeout, cfg.use_tcp, cfg.trust_ad)
                    if err != nil {
                        let mutable dns_err = new_dns_error(err, name, server)
                        {
                            let (_, ok) = try_as<&OpError>(err)
                            if ok {
                                dns_err.is_temporary = true
                            }
                        }
                        last_err = dns_err
                        j += 1
                        continue
                    }
                    {
                        let err = check_header(&p, h)
                        if err != nil {
                            if err == err_no_such_host {
                                return (p, server, new_dns_error(err_no_such_host, name, server))
                            }
                            last_err = new_dns_error(err, name, server)
                            j += 1
                            continue
                        }
                    }
                    {
                        let err = skip_to_answer(&p, qtype)
                        if err != nil {
                            if err == err_no_such_host {
                                return (p, server, new_dns_error(err_no_such_host, name, server))
                            }
                            last_err = new_dns_error(err, name, server)
                            j += 1
                            continue
                        }
                    }
                    return (p, server, nil)
                    j += 1
                }
            }
            i += 1
        }
    }
    return (dnsmessage::Parser {}, "", last_err)
}

// A resolverConfig represents a DNS stub resolver configuration.
struct ResolverConfig {
    init_once: sync::Once,
    ch: Channel<struct {}>,
    last_checked: time::Time,
    dns_config: atomic::Pointer<DnsConfig>,
}

let mutable resolv_conf: ResolverConfig

function get_system_dns_config() -> &DnsConfig {
    return get_system_dns_config_named("/etc/resolv.conf")
}

function get_system_dns_config_named(path: string) -> &DnsConfig {
    resolv_conf.try_update(path)
    return resolv_conf.dns_config.load()
}

// ResolverConfig.init initializes conf and is only called via conf.initOnce.
function (mutable conf: &ResolverConfig).init() {
    conf.dns_config.store(dns_read_config("/etc/resolv.conf"))
    conf.last_checked = time::now()
    conf.ch = Channel<struct {}>::new(1)
}

// distant_future is a sentinel time used for tests to signal that
// resolv.conf should not be rechecked.
let distant_future = time::date(3000, 1, 2, 3, 4, 5, 6, time::utc)

// ResolverConfig.try_update tries to update conf with the named resolv.conf file.
// The name variable only exists for testing. It is otherwise always
// "/etc/resolv.conf".
function (mutable conf: &ResolverConfig).try_update(name: string) {
    conf.init_once.do(conf.init)
    let mutable dc = conf.dns_config.load()
    if dc.servers.length() == 0 {
        panic("unreachable")
    }
    if dc.no_reload {
        return
    }
    if not conf.try_acquire_sema() {
        return
    }
    defer conf.release_sema()
    let now = time::now()
    let expired = now.after(conf.last_checked.add(5 * time::SECOND))
    let rechecks_enabled = conf.last_checked != distant_future
    let recheck = (expired or dc.is_default_ns()) and rechecks_enabled
    if not recheck {
        return
    }
    conf.last_checked = now
    when runtime::GOOS is {
        "windows" => {
        }
        _ => {
            let mutable mtime = time::Time {}
            {
                let (fi, err) = os::stat(name)
                if err == nil {
                    mtime = fi.mod_time()
                }
            }
            if mtime.equal(conf.dns_config.load().mtime) {
                return
            }
        }
    }
    let dns_conf = dns_read_config(name)
    conf.dns_config.store(dns_conf)
}

function (conf: &ResolverConfig).try_acquire_sema() -> boolean {
    wait race {
        conf.ch.send(struct {}) => {
            return true
        }
        _ => {
            return false
        }
    }
}

function (conf: &ResolverConfig).release_sema() {
    conf.ch.receive()
}

function (mutable r: &Resolver).lookup(ctx: context::Context, name: string, qtype: dnsmessage::Type, mutable conf: &DnsConfig) -> (dnsmessage::Parser, string, Error) {
    if not is_domain_name(name) {
        return (dnsmessage::Parser {}, "", new_dns_error(err_no_such_host, name, ""))
    }
    if conf == nil {
        conf = get_system_dns_config()
    }
    let mutable p = dnsmessage::Parser {}
    let mutable server: string = ""
    let mutable err: Error = nil
    for fqdn in conf.name_list(name) {
        (p, server, err) = r.try_one_name(ctx, conf, fqdn, qtype)
        if err == nil {
            break
        }
        {
            let (nerr, ok) = try_as<ErrorValue>(err)
            if ok and nerr.temporary() and r.strict_errors_inner() {
                break
            }
        }
    }
    if err == nil {
        return (p, server, nil)
    }
    {
        let (mutable err, ok) = try_as<&DNSError>(err)
        if ok {
            err.name = name
        }
    }
    return (dnsmessage::Parser {}, "", err)
}

// avoid_dns reports whether this is a hostname for which we should not
// use DNS. Currently this includes only .onion, per RFC 7686. See
// golang.org/issue/13705. Does not cover .local names (RFC 6762),
// see golang.org/issue/16739.
function avoid_dns(mutable name: string) -> boolean {
    if name == "" {
        return true
    }
    name = stringslite::trim_suffix(name, ".")
    return strings_has_suffix_fold(name, ".onion")
}

// DnsConfig.name_list returns a list of names for sequential DNS queries.
function (conf: &DnsConfig).name_list(mutable name: string) -> [string] {
    let rooted = name.length() > 0 and name[name.length() - 1] == '.'
    if name.length() > 254 or (name.length() == 254 and not rooted) {
        return nil
    }
    if rooted {
        if avoid_dns(name) {
            return nil
        }
        return [name]
    }
    let has_ndots = bytealg::count_string(name, '.') >= conf.ndots
    name += "."
    let mutable names = ([string])::with_capacity(1 + conf.search.length())
    if has_ndots and not avoid_dns(name) {
        names = names.appending(name)
    }
    for suffix in conf.search {
        let fqdn = name + suffix
        if not avoid_dns(fqdn) and fqdn.length() <= 254 {
            names = names.appending(fqdn)
        }
    }
    if not has_ndots and not avoid_dns(name) {
        names = names.appending(name)
    }
    return names
}

// HostLookupOrder specifies the order of LookupHost lookup strategies.
// It is basically a simplified representation of nsswitch.conf.
// "files" means /etc/hosts.
type HostLookupOrder = integer

// HOST_LOOKUP_CGO means defer to cgo.
const HOST_LOOKUP_CGO: HostLookupOrder = 0

const HOST_LOOKUP_FILES_DNS: HostLookupOrder = 1

const HOST_LOOKUP_DNS_FILES: HostLookupOrder = 2

const HOST_LOOKUP_FILES: HostLookupOrder = 3

const HOST_LOOKUP_DNS: HostLookupOrder = 4

let lookup_order_name = {
    HOST_LOOKUP_CGO: "cgo",
    HOST_LOOKUP_FILES_DNS: "files,dns",
    HOST_LOOKUP_DNS_FILES: "dns,files",
    HOST_LOOKUP_FILES: "files",
    HOST_LOOKUP_DNS: "dns",
}

export function (o: HostLookupOrder).string() -> string {
    {
        let (s, ok) = lookup_order_name[o]
        if ok {
            return s
        }
    }
    return "hostLookupOrder=" + strconv::itoa(o as integer) + "??"
}

function (mutable r: &Resolver).go_lookup_host_order(ctx: context::Context, name: string, order: HostLookupOrder, conf: &DnsConfig) -> ([string], Error) {
    let mutable addrs: [string] = nil
    let mutable err: Error = nil
    if order == HOST_LOOKUP_FILES_DNS or order == HOST_LOOKUP_FILES {
        (addrs, _) = lookup_static_host(name)
        if addrs.length() > 0 {
            return (addrs, err)
        }
        if order == HOST_LOOKUP_FILES {
            return (nil, new_dns_error(err_no_such_host, name, ""))
        }
    }
    let mutable ips: [IPAddr] = nil
    (ips, _, err) = r.go_lookup_ipcname_order(ctx, "ip", name, order, conf)
    if err != nil {
        return (addrs, err)
    }
    addrs = ([string])::with_capacity(ips.length())
    for ip in ips {
        addrs = addrs.appending(ip.string())
    }
    return (addrs, err)
}

// lookup entries from /etc/hosts
function go_lookup_ip_files(name: string) -> ([IPAddr], string) {
    let mutable addrs: [IPAddr] = nil
    let mutable canonical: string = ""
    let mutable addr: [string] = nil
    (addr, canonical) = lookup_static_host(name)
    for haddr in addr {
        let (haddr, zone) = split_host_zone(haddr)
        {
            let ip = parse_ip(haddr)
            if ip != nil {
                let addr = IPAddr { ip: ip, zone: zone }
                addrs = addrs.appending(addr)
            }
        }
    }
    sort_by_rfc6724(addrs)
    return (addrs, canonical)
}

// Resolver.go_lookup_ip is the native Go implementation of LookupIP.
// The libc versions are in cgo_*.go.
function (mutable r: &Resolver).go_lookup_ip(ctx: context::Context, network: string, host: string, order: HostLookupOrder, conf: &DnsConfig) -> ([IPAddr], Error) {
    let mutable addrs: [IPAddr] = nil
    let mutable err: Error = nil
    (addrs, _, err) = r.go_lookup_ipcname_order(ctx, network, host, order, conf)
    return (addrs, err)
}

function (mutable r: &Resolver).go_lookup_ipcname_order(ctx: context::Context, network: string, name: string, order: HostLookupOrder, mutable conf: &DnsConfig) -> ([IPAddr], dnsmessage::Name, Error) {
    let mutable addrs: [IPAddr] = nil
    let mutable cname = dnsmessage::Name {}
    if order == HOST_LOOKUP_FILES_DNS or order == HOST_LOOKUP_FILES {
        let mutable canonical: string = ""
        (addrs, canonical) = go_lookup_ip_files(name)
        if addrs.length() > 0 {
            let mutable err: Error = nil
            (cname, err) = dnsmessage::new_name(canonical)
            if err != nil {
                return (nil, dnsmessage::Name {}, err)
            }
            return (addrs, cname, nil)
        }
        if order == HOST_LOOKUP_FILES {
            return (nil, dnsmessage::Name {}, new_dns_error(err_no_such_host, name, ""))
        }
    }
    if not is_domain_name(name) {
        return (nil, dnsmessage::Name {}, new_dns_error(err_no_such_host, name, ""))
    }
    struct Result {
        p: dnsmessage::Parser,
        server: string,
        error: Error,
    }
    if conf == nil {
        conf = get_system_dns_config()
    }
    let lane = Channel<Result>::new(1)
    let mutable qtypes: [dnsmessage::Type] = [dnsmessage::TYPE_A, dnsmessage::TYPE_AAAA]
    if network == "CNAME" {
        qtypes = qtypes.appending(dnsmessage::TYPE_CNAME)
    }
    when ip_version(network) is {
        '4' => {
            qtypes = [dnsmessage::TYPE_A]
        }
        '6' => {
            qtypes = [dnsmessage::TYPE_AAAA]
        }
    }
    let mutable query_fn: (string, dnsmessage::Type) -> unit = nil
    let mutable response_fn: (string, dnsmessage::Type) -> Result = nil
    if conf.single_request {
        query_fn = function(fqdn: string, qtype: dnsmessage::Type) {
        }
        response_fn = function(fqdn: string, qtype: dnsmessage::Type) -> Result {
            dns_wait_group.add(1)
            defer dns_wait_group.done()
            let (p, server, err) = r.try_one_name(ctx, conf, fqdn, qtype)
            return Result { p: p, server: server, error: err }
        }
    } else {
        query_fn = function(fqdn: string, qtype: dnsmessage::Type) {
            dns_wait_group.add(1)
            concurrently { function(qtype: dnsmessage::Type) {
                let (p, server, err) = r.try_one_name(ctx, conf, fqdn, qtype)
                lane.send(Result { p: p, server: server, error: err })
                dns_wait_group.done()
            }(qtype) }
        }
        response_fn = function(fqdn: string, qtype: dnsmessage::Type) -> Result {
            return lane.receive()
        }
    }
    let mutable last_err: Error = nil
    for fqdn in conf.name_list(name) {
        for qtype in qtypes {
            query_fn(fqdn, qtype)
        }
        let mutable hit_strict_error = false
        for qtype in qtypes {
            let mutable result = response_fn(fqdn, qtype)
            if result.error != nil {
                {
                    let (nerr, ok) = try_as<ErrorValue>(result.error)
                    if ok and nerr.temporary() and r.strict_errors_inner() {
                        hit_strict_error = true
                        last_err = result.error
                    } else if last_err == nil or fqdn == name + "." {
                        last_err = result.error
                    }
                }
                continue
            }
            label 'loop:
            loop {
                let (h, err) = result.p.answer_header()
                if err != nil and err != dnsmessage::err_section_done {
                    last_err = &DNSError { err: err_cannot_unmarshal_dns_message.error(), name: name, server: result.server }
                }
                if err != nil {
                    break
                }
                when h.type is {
                    dnsmessage::TYPE_A => {
                        let (a, err) = result.p.a_resource()
                        if err != nil {
                            last_err = &DNSError { err: err_cannot_unmarshal_dns_message.error(), name: name, server: result.server }
                            break 'loop
                        }
                        addrs = addrs.appending(IPAddr { ip: a.a[..] as IP })
                        if cname.length == 0 and h.name.length != 0 {
                            cname = h.name
                        }
                    }
                    dnsmessage::TYPE_AAAA => {
                        let (aaaa, err) = result.p.aaaa_resource()
                        if err != nil {
                            last_err = &DNSError { err: err_cannot_unmarshal_dns_message.error(), name: name, server: result.server }
                            break 'loop
                        }
                        addrs = addrs.appending(IPAddr { ip: aaaa.aaaa[..] as IP })
                        if cname.length == 0 and h.name.length != 0 {
                            cname = h.name
                        }
                    }
                    dnsmessage::TYPE_CNAME => {
                        let (c, err) = result.p.cname_resource()
                        if err != nil {
                            last_err = &DNSError { err: err_cannot_unmarshal_dns_message.error(), name: name, server: result.server }
                            break 'loop
                        }
                        if cname.length == 0 and c.cname.length > 0 {
                            cname = c.cname
                        }
                    }
                    _ => {
                        {
                            let err = result.p.skip_answer()
                            if err != nil {
                                last_err = &DNSError { err: err_cannot_unmarshal_dns_message.error(), name: name, server: result.server }
                                break 'loop
                            }
                        }
                        continue
                    }
                }
            }
        }
        if hit_strict_error {
            addrs = nil
            break
        }
        if addrs.length() > 0 or (network == "CNAME" and cname.length > 0) {
            break
        }
    }
    {
        let (mutable last_err, ok) = try_as<&DNSError>(last_err)
        if ok {
            last_err.name = name
        }
    }
    sort_by_rfc6724(addrs)
    if addrs.length() == 0 and not (network == "CNAME" and cname.length > 0) {
        if order == HOST_LOOKUP_DNS_FILES {
            let mutable canonical: string = ""
            (addrs, canonical) = go_lookup_ip_files(name)
            if addrs.length() > 0 {
                let mutable err: Error = nil
                (cname, err) = dnsmessage::new_name(canonical)
                if err != nil {
                    return (nil, dnsmessage::Name {}, err)
                }
                return (addrs, cname, nil)
            }
        }
        if last_err != nil {
            return (nil, dnsmessage::Name {}, last_err)
        }
    }
    return (addrs, cname, nil)
}

// Resolver.go_lookup_cname is the native Go (non-cgo) implementation of LookupCNAME.
function (mutable r: &Resolver).go_lookup_cname(ctx: context::Context, host: string, order: HostLookupOrder, conf: &DnsConfig) -> (string, Error) {
    let (_, cname, err) = r.go_lookup_ipcname_order(ctx, "CNAME", host, order, conf)
    return (cname.string(), err)
}

// Resolver.go_lookup_ptr is the native Go implementation of LookupAddr.
function (mutable r: &Resolver).go_lookup_ptr(ctx: context::Context, addr: string, order: HostLookupOrder, conf: &DnsConfig) -> ([string], Error) {
    if order == HOST_LOOKUP_FILES or order == HOST_LOOKUP_FILES_DNS {
        let names = lookup_static_addr(addr)
        if names.length() > 0 {
            return (names, nil)
        }
        if order == HOST_LOOKUP_FILES {
            return (nil, new_dns_error(err_no_such_host, addr, ""))
        }
    }
    let (arpa, mutable err) = reverseaddr(addr)
    if err != nil {
        return (nil, err)
    }
    let mutable p = dnsmessage::Parser {}
    let mutable server: string = ""
    (p, server, err) = r.lookup(ctx, arpa, dnsmessage::TYPE_PTR, conf)
    if err != nil {
        {
            let (dns_err, ok) = errors::as_type<&DNSError>(err)
            if ok and dns_err.is_not_found {
                if order == HOST_LOOKUP_DNS_FILES {
                    let names = lookup_static_addr(addr)
                    if names.length() > 0 {
                        return (names, nil)
                    }
                }
            }
        }
        return (nil, err)
    }
    let mutable ptrs: [string] = nil
    loop {
        let (h, mutable err) = p.answer_header()
        if err == dnsmessage::err_section_done {
            break
        }
        if err != nil {
            return (nil, &DNSError { err: err_cannot_unmarshal_dns_message.error(), name: addr, server: server })
        }
        if h.type != dnsmessage::TYPE_PTR {
            let err = p.skip_answer()
            if err != nil {
                return (nil, &DNSError { err: err_cannot_unmarshal_dns_message.error(), name: addr, server: server })
            }
            continue
        }
        let mutable ptr = dnsmessage::PTRResource {}
        (ptr, err) = p.ptr_resource()
        if err != nil {
            return (nil, &DNSError { err: err_cannot_unmarshal_dns_message.error(), name: addr, server: server })
        }
        ptrs = ptrs.appending(ptr.ptr.string())
    }
    return (ptrs, nil)
}
