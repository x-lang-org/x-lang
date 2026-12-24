// X standard library: ASN.1 structures shared with X.509 certificates
// (module pkix, after crypto/x509/pkix)

module pkix

import bigint
import bytes

constant PKIX_OID_COMMON_NAME = "2.5.4.3"
constant PKIX_OID_SERIAL_NUMBER = "2.5.4.5"
constant PKIX_OID_COUNTRY = "2.5.4.6"
constant PKIX_OID_LOCALITY = "2.5.4.7"
constant PKIX_OID_PROVINCE = "2.5.4.8"
constant PKIX_OID_STREET_ADDRESS = "2.5.4.9"
constant PKIX_OID_ORGANIZATION = "2.5.4.10"
constant PKIX_OID_ORGANIZATIONAL_UNIT = "2.5.4.11"
constant PKIX_OID_POSTAL_CODE = "2.5.4.17"

record PkixAlgorithmIdentifier {
    algorithm: string,
    parameters: Bytes,
}

record PkixAttributeTypeAndValue {
    type: string,
    value: string,
}

record PkixExtension {
    id: string,
    critical: boolean,
    value: Bytes,
}

record PkixName {
    common_name: string,
    country: string,
    locality: string,
    province: string,
    organization: string,
    organizational_unit: string,
    serial_number: string,
    street_address: string,
    postal_code: string,
    names: [PkixAttributeTypeAndValue],
    extra_names: [PkixAttributeTypeAndValue],
    raw: Bytes,
}

record PkixRDNSequence {
    items: [[PkixAttributeTypeAndValue]],
}

record PkixRelativeDistinguishedNameSET {
    items: [PkixAttributeTypeAndValue],
}

record PkixRevokedCertificate {
    serial_number: BigInt,
    revocation_time: string,
    extensions: [PkixExtension],
}

record PkixAttributeTypeAndValueSET {
    type: string,
    value: [[PkixAttributeTypeAndValue]],
}

record PkixTBSCertificateList {
    raw: Bytes,
    version: integer,
    signature: PkixAlgorithmIdentifier,
    issuer: PkixName,
    this_update: string,
    next_update: string,
    revoked_certificates: [PkixRevokedCertificate],
    extensions: [PkixExtension],
}

record PkixCertificateList {
    raw_tbs: Bytes,
    signature_algorithm: PkixAlgorithmIdentifier,
    signature_value: Bytes,
    revoked_certificates: [PkixRevokedCertificate],
    this_update: string,
    next_update: string,
    issuer: PkixName,
    tbs_cert_list: PkixTBSCertificateList,
}

function pkix_name_new() -> PkixName {
    let mutable empty_attrs: [PkixAttributeTypeAndValue] = []
    let mutable empty_extra: [PkixAttributeTypeAndValue] = []
    return PkixName(
        common_name: "", country: "", locality: "", province: "",
        organization: "", organizational_unit: "", serial_number: "",
        street_address: "", postal_code: "", names: empty_attrs,
        extra_names: empty_extra, raw: bytes.new())
}

function pkix_name_string(name: PkixName) -> string {
    let mutable parts: [string] = []
    if name.country.length() > 0 then { parts.push("C=" + name.country) }
    if name.province.length() > 0 then { parts.push("ST=" + name.province) }
    if name.locality.length() > 0 then { parts.push("L=" + name.locality) }
    if name.street_address.length() > 0 then { parts.push("STREET=" + name.street_address) }
    if name.postal_code.length() > 0 then { parts.push("POSTALCODE=" + name.postal_code) }
    if name.organization.length() > 0 then { parts.push("O=" + name.organization) }
    if name.organizational_unit.length() > 0 then { parts.push("OU=" + name.organizational_unit) }
    if name.common_name.length() > 0 then { parts.push("CN=" + name.common_name) }
    if name.serial_number.length() > 0 then { parts.push("SERIALNUMBER=" + name.serial_number) }
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < parts.length() {
        if i > 0 then { out.append(",") }
        out.append(parts[i])
        i += 1
    }
    return out.to_string()
}

function pkix_attribute_list_to_rdn(attributes: [PkixAttributeTypeAndValue]) -> [[PkixAttributeTypeAndValue]] {
    let mutable items: [[PkixAttributeTypeAndValue]] = []
    let mutable i = 0
    while i < attributes.length() {
        let mutable single: [PkixAttributeTypeAndValue] = []
        single.push(attributes[i])
        items.push(single)
        i += 1
    }
    return items
}

function pkix_name_to_rdn_sequence(name: PkixName) -> PkixRDNSequence {
    let mutable attributes: [PkixAttributeTypeAndValue] = []
    if name.country.length() > 0 then { attributes.push(PkixAttributeTypeAndValue(type: PKIX_OID_COUNTRY, value: name.country)) }
    if name.province.length() > 0 then { attributes.push(PkixAttributeTypeAndValue(type: PKIX_OID_PROVINCE, value: name.province)) }
    if name.locality.length() > 0 then { attributes.push(PkixAttributeTypeAndValue(type: PKIX_OID_LOCALITY, value: name.locality)) }
    if name.street_address.length() > 0 then { attributes.push(PkixAttributeTypeAndValue(type: PKIX_OID_STREET_ADDRESS, value: name.street_address)) }
    if name.postal_code.length() > 0 then { attributes.push(PkixAttributeTypeAndValue(type: PKIX_OID_POSTAL_CODE, value: name.postal_code)) }
    if name.organization.length() > 0 then { attributes.push(PkixAttributeTypeAndValue(type: PKIX_OID_ORGANIZATION, value: name.organization)) }
    if name.organizational_unit.length() > 0 then { attributes.push(PkixAttributeTypeAndValue(type: PKIX_OID_ORGANIZATIONAL_UNIT, value: name.organizational_unit)) }
    if name.common_name.length() > 0 then { attributes.push(PkixAttributeTypeAndValue(type: PKIX_OID_COMMON_NAME, value: name.common_name)) }
    if name.serial_number.length() > 0 then { attributes.push(PkixAttributeTypeAndValue(type: PKIX_OID_SERIAL_NUMBER, value: name.serial_number)) }
    let mutable i = 0
    while i < name.extra_names.length() {
        attributes.push(name.extra_names[i])
        i += 1
    }
    return PkixRDNSequence(items: pkix_attribute_list_to_rdn(attributes))
}

function pkix_rdn_sequence_string(sequence: PkixRDNSequence) -> string {
    let mutable out = new_string_builder()
    let mutable first = true
    let mutable i = 0
    while i < sequence.items.length() {
        let set = sequence.items[i]
        let mutable j = 0
        while j < set.length() {
            if not first then { out.append(",") }
            out.append(set[j].type)
            out.append("=")
            out.append(set[j].value)
            first = false
            j += 1
        }
        i += 1
    }
    return out.to_string()
}

function pkix_name_fill_from_rdn_sequence(mutable name: PkixName, sequence: PkixRDNSequence) -> PkixName {
    let mutable i = 0
    while i < sequence.items.length() {
        let set = sequence.items[i]
        let mutable j = 0
        while j < set.length() {
            let attr = set[j]
            if attr.type == PKIX_OID_COMMON_NAME then { name.common_name = attr.value }
            else { if attr.type == PKIX_OID_COUNTRY then { name.country = attr.value }
            else { if attr.type == PKIX_OID_LOCALITY then { name.locality = attr.value }
            else { if attr.type == PKIX_OID_PROVINCE then { name.province = attr.value }
            else { if attr.type == PKIX_OID_ORGANIZATION then { name.organization = attr.value }
            else { if attr.type == PKIX_OID_ORGANIZATIONAL_UNIT then { name.organizational_unit = attr.value }
            else { if attr.type == PKIX_OID_SERIAL_NUMBER then { name.serial_number = attr.value }
            else { if attr.type == PKIX_OID_STREET_ADDRESS then { name.street_address = attr.value }
            else { if attr.type == PKIX_OID_POSTAL_CODE then { name.postal_code = attr.value } } } } } } } } }
            name.names.push(attr)
            j += 1
        }
        i += 1
    }
    return name
}

function pkix_tbs_certificate_list_new() -> PkixTBSCertificateList {
    let mutable revoked: [PkixRevokedCertificate] = []
    let mutable extensions: [PkixExtension] = []
    return PkixTBSCertificateList(
        raw: bytes.new(),
        version: 0,
        signature: PkixAlgorithmIdentifier(algorithm: "", parameters: bytes.new()),
        issuer: pkix_name_new(),
        this_update: "",
        next_update: "",
        revoked_certificates: revoked,
        extensions: extensions)
}

function pkix_certificate_list_has_expired(cert_list: PkixCertificateList, now: string) -> boolean {
    let mutable next = cert_list.next_update
    if cert_list.tbs_cert_list.next_update.length() > 0 then {
        next = cert_list.tbs_cert_list.next_update
    }
    if next.length() == 0 then {
        return true
    }
    return now >= next
}


// ---- RFC 4518-style DN attribute value canonicalization (partial) ----
//
// Legacy (LdapDN/NETSCAPE) stringprep and full Unicode normalization are not
// implemented; the helpers below apply the ASCII/case-insensitive rules used
// by the local X.509 name comparison: collapse runs of ASCII whitespace to a
// single space, trim leading/trailing ASCII whitespace, and lowercase ASCII
// letters.  Non-ASCII characters are preserved.

function pkix_is_ascii_space(ch: character) -> boolean {
    let code = ch as integer
    return code == 32 or code == 9 or code == 10 or code == 13
}

function pkix_canonical_value(value: string) -> string {
    let mutable out = new_string_builder()
    let mutable pending_space = false
    let mutable i = 0
    while i < value.length() {
        let ch = value[i]
        if pkix_is_ascii_space(ch) then {
            if out.length() > 0 then { pending_space = true }
        } else {
            if pending_space then { out.append_char(' ') }
            pending_space = false
            let code = ch as integer
            if code >= 65 and code <= 90 then {
                out.append_char((code + 32) as character)
            } else {
                out.append_char(ch)
            }
        }
        i += 1
    }
    return out.to_string()
}

function pkix_name_canonical_equal(first: PkixName, second: PkixName) -> boolean {
    if pkix_canonical_value(first.common_name) != pkix_canonical_value(second.common_name) then { return false }
    if pkix_canonical_value(first.country) != pkix_canonical_value(second.country) then { return false }
    if pkix_canonical_value(first.locality) != pkix_canonical_value(second.locality) then { return false }
    if pkix_canonical_value(first.province) != pkix_canonical_value(second.province) then { return false }
    if pkix_canonical_value(first.organization) != pkix_canonical_value(second.organization) then { return false }
    if pkix_canonical_value(first.organizational_unit) != pkix_canonical_value(second.organizational_unit) then { return false }
    if pkix_canonical_value(first.serial_number) != pkix_canonical_value(second.serial_number) then { return false }
    if pkix_canonical_value(first.street_address) != pkix_canonical_value(second.street_address) then { return false }
    if pkix_canonical_value(first.postal_code) != pkix_canonical_value(second.postal_code) then { return false }
    return true
}
