// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package pkix contains shared, low level structures used for ASN.1 parsing
// and serialization of X.509 certificates, CRL and OCSP.

// X 0.0.3 — src/crypto/x509/pkix/pkix.x
module pkix

import encoding.asn1
import encoding.hex
import fmt
import math.big
import strings
import time

// AlgorithmIdentifier represents the ASN.1 structure of the same name. See RFC
// 5280, section 4.1.1.2.
export struct AlgorithmIdentifier {
    export algorithm: asn1::ObjectIdentifier,
    export parameters: asn1::RawValue `asn1:"optional"`,
}

export type RDNSequence = [RelativeDistinguishedNameSET]

let attribute_type_names: {string: string} = {
    "2.5.4.6": "C",
    "2.5.4.10": "O",
    "2.5.4.11": "OU",
    "2.5.4.3": "CN",
    "2.5.4.5": "SERIALNUMBER",
    "2.5.4.7": "L",
    "2.5.4.8": "ST",
    "2.5.4.9": "STREET",
    "2.5.4.17": "POSTALCODE",
}

// RDNSequence.string returns a string representation of the sequence r,
// roughly following the RFC 2253 Distinguished Names syntax.
export function (r: RDNSequence).string() -> string {
    let mutable buf = strings::Builder {}
    {
        let mutable i = 0
        while i < r.length() {
            let rdn = r[r.length() - 1 - i]
            if i > 0 {
                buf.write_byte(',')
            }
            for (j, tv) in rdn {
                if j > 0 {
                    buf.write_byte('+')
                }
                let oid_string = tv.type.string()
                let (mutable type_name, ok) = attribute_type_names[oid_string]
                if not ok {
                    {
                        let (_, ok) = try_as<string>(tv.value)
                        if not ok {
                            let (der_bytes, err) = asn1::marshal(tv.value)
                            if err == nil {
                                buf.write_string(oid_string)
                                buf.write_string("=#")
                                buf.write_string(hex::encode_to_string(der_bytes))
                                continue
                            }
                        }
                    }
                    type_name = oid_string
                }
                let value_string = fmt::sprint(tv.value)
                let mutable escaped = ([character])::with_capacity(value_string.length())
                for (k, c) in value_string {
                    let mutable escape = false
                    when c is {
                        ',' | '+' | '"' | '\\' | '<' | '>' | ';' => {
                            escape = true
                        }
                        ' ' => {
                            escape = k == 0 or k == value_string.length() - 1
                        }
                        '#' => {
                            escape = k == 0
                        }
                    }
                    if escape {
                        escaped = escaped.appending_all(['\\', c])
                    } else {
                        escaped = escaped.appending(c)
                    }
                }
                buf.write_string(type_name)
                buf.write_byte('=')
                buf.write_string(escaped as string)
            }
            i += 1
        }
    }
    return buf.string()
}

export type RelativeDistinguishedNameSET = [AttributeTypeAndValue]

// AttributeTypeAndValue mirrors the ASN.1 structure of the same name in
// RFC 5280, Section 4.1.2.4.
// When parsed as part of a pkix.Name structure in a crypto/x509 type,
// the Value will be
// - a string if the ASN.1 type is PrintableString, IA5String,
// NumericString, BMPString, T61String, or UTF8String;
// - an int64 if the ASN.1 type is INTEGER;
// - an asn1.BitString if the ASN.1 type is BIT STRING;
// - a [byte] if the ASN.1 type is OCTET STRING;
// - an asn1.ObjectIdentifier if the ASN.1 type is OBJECT IDENTIFIER;
// - a time.Time if the ASN.1 type is UTCTIME or GENERALIZEDTIME;
// - a bool if the ASN.1 type is BOOLEAN;
// - nil if the ASN.1 type is NULL;
// - an asn1.RawValue otherwise.
export struct AttributeTypeAndValue {
    export type: asn1::ObjectIdentifier,
    export value: any,
}

// AttributeTypeAndValueSET represents a set of ASN.1 sequences of
// `AttributeTypeAndValue` sequences from RFC 2986 (PKCS #10).
export struct AttributeTypeAndValueSET {
    export type: asn1::ObjectIdentifier,
    export value: [[AttributeTypeAndValue]] `asn1:"set"`,
}

// Extension represents the ASN.1 structure of the same name. See RFC
// 5280, section 4.2.
export struct Extension {
    export id: asn1::ObjectIdentifier,
    export critical: boolean `asn1:"optional"`,
    export value: [byte],
}

// Name represents an X.509 distinguished name. This only includes the common
// elements of a DN. Note that Name is only an approximation of the X.509
// structure. If an accurate representation is needed, asn1.Unmarshal the raw
// subject or issuer as an `RDNSequence`.
export struct Name {
    export country: [string],
    export organization: [string],
    export organizational_unit: [string],
    export locality: [string],
    export province: [string],
    export street_address: [string],
    export postal_code: [string],
    export serial_number: string,
    export common_name: string,
    export names: [AttributeTypeAndValue],
    export extra_names: [AttributeTypeAndValue],
}

// Name.fill_from_rdn_sequence populates n from the provided `RDNSequence`.
// Multi-entry RDNs are flattened, all entries are added to the
// relevant n fields, and the grouping is not preserved.
export function (mutable n: &Name).fill_from_rdn_sequence(rdns: &RDNSequence) {
    for rdn in *rdns {
        if rdn.length() == 0 {
            continue
        }
        for atv in rdn {
            n.names = n.names.appending(atv)
            let (value, ok) = try_as<string>(atv.value)
            if not ok {
                continue
            }
            let t = atv.type
            if t.length() == 4 and t[0] == 2 and t[1] == 5 and t[2] == 4 {
                when t[3] is {
                    3 => {
                        n.common_name = value
                    }
                    5 => {
                        n.serial_number = value
                    }
                    6 => {
                        n.country = n.country.appending(value)
                    }
                    7 => {
                        n.locality = n.locality.appending(value)
                    }
                    8 => {
                        n.province = n.province.appending(value)
                    }
                    9 => {
                        n.street_address = n.street_address.appending(value)
                    }
                    10 => {
                        n.organization = n.organization.appending(value)
                    }
                    11 => {
                        n.organizational_unit = n.organizational_unit.appending(value)
                    }
                    17 => {
                        n.postal_code = n.postal_code.appending(value)
                    }
                }
            }
        }
    }
}

let oid_country = [2, 5, 4, 6]

let oid_organization = [2, 5, 4, 10]

let oid_organizational_unit = [2, 5, 4, 11]

let oid_common_name = [2, 5, 4, 3]

let oid_serial_number = [2, 5, 4, 5]

let oid_locality = [2, 5, 4, 7]

let oid_province = [2, 5, 4, 8]

let oid_street_address = [2, 5, 4, 9]

let oid_postal_code = [2, 5, 4, 17]

// Name.append_rd_ns appends a relativeDistinguishedNameSET to the given RDNSequence
// and returns the new value. The relativeDistinguishedNameSET contains an
// attributeTypeAndValue for each of the given values. See RFC 5280, A.1, and
// search for AttributeTypeAndValue.
function (n: Name).append_rd_ns(in: RDNSequence, values: [string], oid: asn1::ObjectIdentifier) -> RDNSequence {
    if values.length() == 0 or oid_in_attribute_type_and_value(oid, n.extra_names) {
        return in
    }
    let mutable s = ([AttributeTypeAndValue])::with_length(values.length())
    for (i, value) in values {
        s[i].type = oid
        s[i].value = value
    }
    return in.appending(s)
}

// Name.to_rdn_sequence converts n into a single `RDNSequence`. The following
// attributes are encoded as multi-value RDNs:
// - Country
// - Organization
// - OrganizationalUnit
// - Locality
// - Province
// - StreetAddress
// - PostalCode
// Each ExtraNames entry is encoded as an individual RDN.
export function (n: Name).to_rdn_sequence() -> RDNSequence {
    let mutable ret: RDNSequence = nil
    ret = n.append_rd_ns(ret, n.country, oid_country)
    ret = n.append_rd_ns(ret, n.province, oid_province)
    ret = n.append_rd_ns(ret, n.locality, oid_locality)
    ret = n.append_rd_ns(ret, n.street_address, oid_street_address)
    ret = n.append_rd_ns(ret, n.postal_code, oid_postal_code)
    ret = n.append_rd_ns(ret, n.organization, oid_organization)
    ret = n.append_rd_ns(ret, n.organizational_unit, oid_organizational_unit)
    if n.common_name.length() > 0 {
        ret = n.append_rd_ns(ret, [n.common_name], oid_common_name)
    }
    if n.serial_number.length() > 0 {
        ret = n.append_rd_ns(ret, [n.serial_number], oid_serial_number)
    }
    for atv in n.extra_names {
        ret = ret.appending(([AttributeTypeAndValue]) { atv })
    }
    return ret
}

// Name.string returns the string form of n, roughly following
// the RFC 2253 Distinguished Names syntax.
export function (n: Name).string() -> string {
    let mutable rdns: RDNSequence = nil
    if n.extra_names == nil {
        for atv in n.names {
            let t = atv.type
            if t.length() == 4 and t[0] == 2 and t[1] == 5 and t[2] == 4 {
                when t[3] is {
                    3 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 17 => {
                        continue
                    }
                }
            }
            rdns = rdns.appending(([AttributeTypeAndValue]) { atv })
        }
    }
    rdns = rdns.extend(n.to_rdn_sequence())
    return rdns.string()
}

// oid_in_attribute_type_and_value reports whether a type with the given OID exists
// in atv.
function oid_in_attribute_type_and_value(oid: asn1::ObjectIdentifier, atv: [AttributeTypeAndValue]) -> boolean {
    for a in atv {
        if a.type.equal(oid) {
            return true
        }
    }
    return false
}

// CertificateList represents the ASN.1 structure of the same name. See RFC
// 5280, section 5.1. Use Certificate.CheckCRLSignature to verify the
// signature.
// Deprecated: x509.RevocationList should be used instead.
export struct CertificateList {
    export tbs_cert_list: TBSCertificateList,
    export signature_algorithm: AlgorithmIdentifier,
    export signature_value: asn1::BitString,
}

// CertificateList.has_expired reports whether certList should have been updated by now.
export function (cert_list: &CertificateList).has_expired(now: time::Time) -> boolean {
    return not now.before(cert_list.tbs_cert_list.next_update)
}

// TBSCertificateList represents the ASN.1 structure of the same name. See RFC
// 5280, section 5.1.
// Deprecated: x509.RevocationList should be used instead.
export struct TBSCertificateList {
    export raw: asn1::RawContent,
    export version: integer `asn1:"optional,default:0"`,
    export signature: AlgorithmIdentifier,
    export issuer: RDNSequence,
    export this_update: time::Time,
    export next_update: time::Time `asn1:"optional"`,
    export revoked_certificates: [RevokedCertificate] `asn1:"optional"`,
    export extensions: [Extension] `asn1:"tag:0,optional,explicit"`,
}

// RevokedCertificate represents the ASN.1 structure of the same name. See RFC
// 5280, section 5.1.
export struct RevokedCertificate {
    export serial_number: &big::Int,
    export revocation_time: time::Time,
    export extensions: [Extension] `asn1:"optional"`,
}
