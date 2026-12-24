// X standard library: network interface enumeration (module netif)
//
// Parses the runtime interface table into Go net.Interface-shaped records
// with addresses, flags, hardware address and MTU (queried per platform).

module netif

import bytes
import errors
import net
import netaddr
import netsock
import network
import parse
import strings

record NetfinalInterface {
    name: string,
    flags: integer,
    index: integer,
    mtu: integer,
    hardware_addr: NetHardwareAddr,
}

record NetfinalInterfaceAddr {
    network_name: string,
    text: string,
    ip: NetIP,
    mask: NetIPMask,
}

record NetifEntry {
    name: string,
    index: integer,
    flags: integer,
    family: string,
    addr_text: string,
    mask_text: string,
    bcast_text: string,
    mac_text: string,
    mtu: integer,
}

function netif_fetch_entries() -> Result<[NetifEntry], Error> {
    let (status, lines) = _runtime_net_interfaces()
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, lines))
    }
    let mutable entries: [NetifEntry] = []
    let mutable i = 0
    while i < lines.length() {
        let parts = strings.split(lines[i], "|")
        if parts.length() >= 9 then {
            let parsed_index = parse.integer(parts[1])
            let parsed_flags = parse.integer(parts[2])
            let parsed_mtu = parse.integer(parts[8])
            let mutable index = 0
            let mutable flags = 0
            let mutable mtu = 0
            when parsed_index is {
                Result.ok(value: n) => { index = n }
                Result.error(problem: _) => {}
            }
            when parsed_flags is {
                Result.ok(value: n) => { flags = n }
                Result.error(problem: _) => {}
            }
            when parsed_mtu is {
                Result.ok(value: n) => { mtu = n }
                Result.error(problem: _) => {}
            }
            entries.push(NetifEntry(
                name: parts[0],
                index: index,
                flags: flags,
                family: strings.to_lower(parts[3]),
                addr_text: parts[4],
                mask_text: parts[5],
                bcast_text: parts[6],
                mac_text: parts[7],
                mtu: mtu))
        }
        i += 1
    }
    return Result.ok(value: entries)
}

function netif_is_hex_text(text: string) -> boolean {
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        let is_digit = code >= 48 and code <= 57
        let is_upper = code >= 65 and code <= 70
        let is_lower = code >= 97 and code <= 102
        if not is_digit and not is_upper and not is_lower then {
            return false
        }
        i += 1
    }
    return true
}

function netif_normalize_mac(text: string) -> NetHardwareAddr {
    let trimmed = strings.trim(text)
    if trimmed.length() == 0 then {
        return NetHardwareAddr(text: "")
    }
    let mutable normalized = strings.replace(trimmed, "-", ":")
    if not strings.contains(normalized, ":") and normalized.length() == 12 and netif_is_hex_text(normalized) then {
        let mutable sb = new_string_builder()
        let mutable i = 0
        while i < 12 {
            if i > 0 and i % 2 == 0 then { sb.append_char(':') }
            sb.append_char(normalized[i])
            i += 1
        }
        normalized = sb.to_string()
    }
    when net.parse_mac(normalized) is {
        Result.ok(value: hw) => { return hw }
        Result.error(problem: _) => {}
    }
    return NetHardwareAddr(text: strings.to_lower(trimmed))
}

function netif_mask_from_text(mask_text: string) -> NetIPMask {
    let result = bytes.new()
    when net.parse_ip(mask_text) is {
        Result.ok(value: mask_ip) => {
            let octets = netaddr.ip_octets(mask_ip.address)
            let mutable i = 0
            while i < octets.length() {
                bytes.append(result, octets[i])
                i += 1
            }
        }
        Result.error(problem: _) => {}
    }
    return NetIPMask(octets: result)
}

function netif_mask_ones(mask: NetIPMask) -> integer {
    let mutable total = 0
    let data = mask.octets
    let mutable i = 0
    let mutable seen_zero = false
    while i < bytes.length(data) {
        when bytes.get(data, i) is {
            Option.some(value: octet) => {
                let mutable bit = 7
                while bit >= 0 {
                    let is_one = ((octet >> bit) & 1) == 1
                    if not seen_zero then {
                        if is_one then {
                            total += 1
                        } else {
                            seen_zero = true
                        }
                    } else if is_one then {
                        // Non-canonical mask: ones after a zero bit.
                        return -1
                    }
                    bit -= 1
                }
            }
            Option.none => {}
        }
        i += 1
    }
    return total
}

function netif_interface_from_entry(entry: NetifEntry) -> NetfinalInterface {
    let mutable mtu = entry.mtu
    if mtu <= 0 then {
        mtu = netsock.interface_mtu(entry.name, entry.index)
    }
    return NetfinalInterface(
        name: entry.name,
        flags: entry.flags,
        index: entry.index,
        mtu: mtu,
        hardware_addr: netif_normalize_mac(entry.mac_text))
}

function netif_find_interface(entries: [NetifEntry], index: integer) -> Option<NetifEntry> {
    let mutable i = 0
    while i < entries.length() {
        if entries[i].index == index then {
            return Option.some(value: entries[i])
        }
        i += 1
    }
    return Option.none
}

function netif_interfaces() -> Result<[NetfinalInterface], Error> {
    when netif_fetch_entries() is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: entries) => {
            let mutable result: [NetfinalInterface] = []
            let mutable seen: [integer] = []
            let mutable i = 0
            while i < entries.length() {
                let entry = entries[i]
                let mutable known = false
                let mutable j = 0
                while j < seen.length() {
                    if seen[j] == entry.index then { known = true }
                    j += 1
                }
                if not known and entry.family != "multicast" then {
                    seen.push(entry.index)
                    result.push(netif_interface_from_entry(entry))
                }
                i += 1
            }
            return Result.ok(value: result)
        }
    }
}

function netif_interface_by_index(index: integer) -> Result<NetfinalInterface, Error> {
    when netif_fetch_entries() is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: entries) => {
            when netif_find_interface(entries, index) is {
                Option.some(value: entry) => {
                    return Result.ok(value: netif_interface_from_entry(entry))
                }
                Option.none => {}
            }
        }
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.not_found,
        message: "route ip+net: no such network interface"))
}

function netif_interface_by_name(name: string) -> Result<NetfinalInterface, Error> {
    when netif_fetch_entries() is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: entries) => {
            let mutable i = 0
            while i < entries.length() {
                if entries[i].name == name then {
                    return Result.ok(value: netif_interface_from_entry(entries[i]))
                }
                i += 1
            }
        }
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.not_found,
        message: "route ip+net: no such network interface"))
}

function netif_entry_to_addr(entry: NetifEntry) -> Option<NetfinalInterfaceAddr> {
    let family = strings.to_lower(entry.family)
    if family != "ipv4" and family != "ipv6" then {
        return Option.none
    }
    let parsed = net.parse_ip(entry.addr_text)
    let mutable ip = NetIP(address: net.ipv4_zero().address)
    when parsed is {
        Result.ok(value: value) => { ip = value }
        Result.error(problem: _) => { return Option.none }
    }
    let mask = netif_mask_from_text(entry.mask_text)
    let ones = netif_mask_ones(mask)
    let text = ip.address.text + "/" + string(ones)
    return Option.some(value: NetfinalInterfaceAddr(
        network_name: "ip+net",
        text: text,
        ip: ip,
        mask: mask))
}

function netif_collect_addrs(entries: [NetifEntry], index_filter: integer, use_filter: boolean) -> [NetfinalInterfaceAddr] {
    let mutable result: [NetfinalInterfaceAddr] = []
    let mutable i = 0
    while i < entries.length() {
        let entry = entries[i]
        if not use_filter or entry.index == index_filter then {
            when netif_entry_to_addr(entry) is {
                Option.some(value: address) => { result.push(address) }
                Option.none => {}
            }
        }
        i += 1
    }
    return result
}

function netif_interface_addrs_all() -> Result<[NetfinalInterfaceAddr], Error> {
    when netif_fetch_entries() is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: entries) => {
            return Result.ok(value: netif_collect_addrs(entries, 0, false))
        }
    }
}

function netif_interface_addrs(iface: NetfinalInterface) -> Result<[NetfinalInterfaceAddr], Error> {
    when netif_fetch_entries() is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: entries) => {
            return Result.ok(value: netif_collect_addrs(entries, iface.index, true))
        }
    }
}

function netif_interface_multicast_addrs(iface: NetfinalInterface) -> Result<[NetfinalInterfaceAddr], Error> {
    when netif_fetch_entries() is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: entries) => {
            let mutable result: [NetfinalInterfaceAddr] = []
            let mutable i = 0
            while i < entries.length() {
                let entry = entries[i]
                if entry.index == iface.index and strings.to_lower(entry.family) == "multicast" then {
                    when net.parse_ip(entry.addr_text) is {
                        Result.ok(value: ip) => {
                            result.push(NetfinalInterfaceAddr(
                                network_name: "ip",
                                text: ip.address.text,
                                ip: ip,
                                mask: NetIPMask(octets: bytes.new())))
                        }
                        Result.error(problem: _) => {}
                    }
                }
                i += 1
            }
            return Result.ok(value: result)
        }
    }
}
