// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/x509/verify.x
module x509

import bytes
import crypto
import crypto.sha256
import crypto.x509.pkix
import encoding.hex
import errors
import fmt
import iter
import maps
import net
import net.netip
import runtime
import slices
import strings
import time
import unicode.utf8

export type InvalidReason = integer

// NOT_AUTHORIZED_TO_SIGN results when a certificate is signed by another
// which isn't marked as a CA certificate.
export const NOT_AUTHORIZED_TO_SIGN: InvalidReason = 0

// EXPIRED results when a certificate has expired, based on the time
// given in the VerifyOptions.
export const EXPIRED: InvalidReason = 1

// CA_NOT_AUTHORIZED_FOR_THIS_NAME results when an intermediate or root
// certificate has a name constraint which doesn't permit a DNS or
// other name (including IP address) in the leaf certificate.
export const CA_NOT_AUTHORIZED_FOR_THIS_NAME: InvalidReason = 2

// TOO_MANY_INTERMEDIATES results when a path length constraint is
// violated.
export const TOO_MANY_INTERMEDIATES: InvalidReason = 3

// INCOMPATIBLE_USAGE results when the certificate's key usage indicates
// that it may only be used for a different purpose.
export const INCOMPATIBLE_USAGE: InvalidReason = 4

// NAME_MISMATCH results when the subject name of a parent certificate
// does not match the issuer name in the child.
export const NAME_MISMATCH: InvalidReason = 5

// NAME_CONSTRAINTS_WITHOUT_SA_NS is a legacy error and is no longer returned.
export const NAME_CONSTRAINTS_WITHOUT_SA_NS: InvalidReason = 6

// UNCONSTRAINED_NAME results when a CA certificate contains permitted
// name constraints, but leaf certificate contains a name of an
// unsupported or unconstrained type.
export const UNCONSTRAINED_NAME: InvalidReason = 7

// TOO_MANY_CONSTRAINTS results when the number of comparison operations
// needed to check a certificate exceeds the limit set by
// VerifyOptions.MaxConstraintComparisions. This limit exists to
// prevent pathological certificates can consuming excessive amounts of
// CPU time to verify.
export const TOO_MANY_CONSTRAINTS: InvalidReason = 8

// CA_NOT_AUTHORIZED_FOR_EXT_KEY_USAGE results when an intermediate or root
// certificate does not permit a requested extended key usage.
export const CA_NOT_AUTHORIZED_FOR_EXT_KEY_USAGE: InvalidReason = 9

// NO_VALID_CHAINS results when there are no valid chains to return.
export const NO_VALID_CHAINS: InvalidReason = 10

// CertificateInvalidError results when an odd error occurs. Users of this
// library probably want to handle all these errors uniformly.
export struct CertificateInvalidError {
    export cert: &Certificate,
    export reason: InvalidReason,
    export detail: string,
}

export function (e: CertificateInvalidError).error() -> string {
    when e.reason is {
        NOT_AUTHORIZED_TO_SIGN => {
            return "x509: certificate is not authorized to sign other certificates"
        }
        EXPIRED => {
            return "x509: certificate has expired or is not yet valid: " + e.detail
        }
        CA_NOT_AUTHORIZED_FOR_THIS_NAME => {
            return "x509: a root or intermediate certificate is not authorized to sign for this name: " + e.detail
        }
        CA_NOT_AUTHORIZED_FOR_EXT_KEY_USAGE => {
            return "x509: a root or intermediate certificate is not authorized for an extended key usage: " + e.detail
        }
        TOO_MANY_INTERMEDIATES => {
            return "x509: too many intermediates for path length constraint"
        }
        INCOMPATIBLE_USAGE => {
            return "x509: certificate specifies an incompatible key usage"
        }
        NAME_MISMATCH => {
            return "x509: issuer name does not match subject from issuing certificate"
        }
        NAME_CONSTRAINTS_WITHOUT_SA_NS => {
            return "x509: issuer has name constraints but leaf doesn't have a SAN extension"
        }
        UNCONSTRAINED_NAME => {
            return "x509: issuer has name constraints but leaf contains unknown or unconstrained name: " + e.detail
        }
        NO_VALID_CHAINS => {
            let mutable s = "x509: no valid chains built"
            if e.detail != "" {
                s = fmt::sprintf("%s: %s", s, e.detail)
            }
            return s
        }
    }
    return "x509: unknown error"
}

// HostnameError results when the set of authorized names doesn't match the
// requested name.
export struct HostnameError {
    export certificate: &Certificate,
    export host: string,
}

export function (h: HostnameError).error() -> string {
    let mutable c = h.certificate
    let max_names_included = 100
    if not c.has_san_extension() and match_hostnames(c.subject.common_name, split_hostname(h.host)) {
        return "x509: certificate relies on legacy Common Name field, use SANs instead"
    }
    let mutable valid = strings::Builder {}
    {
        let ip = net::parse_ip(h.host)
        if ip != nil {
            if c.ip_addresses.length() == 0 {
                return "x509: cannot validate certificate for " + h.host + " because it doesn't contain any IP SANs"
            }
            if c.ip_addresses.length() >= max_names_included {
                return fmt::sprintf("x509: certificate is valid for %d IP SANs, but none matched %s", c.ip_addresses.length(), h.host)
            }
            for san in c.ip_addresses {
                if valid.len() > 0 {
                    valid.write_string(", ")
                }
                valid.write_string(san.string())
            }
        } else {
            if c.dns_names.length() >= max_names_included {
                return fmt::sprintf("x509: certificate is valid for %d names, but none matched %s", c.dns_names.length(), h.host)
            }
            valid.write_string(strings::join(c.dns_names, ", "))
        }
    }
    if valid.len() == 0 {
        return "x509: certificate is not valid for any names, but wanted to match " + h.host
    }
    return "x509: certificate is valid for " + valid.string() + ", not " + h.host
}

// UnknownAuthorityError results when the certificate issuer is unknown
export struct UnknownAuthorityError {
    export cert: &Certificate,
    hint_err: Error,
    hint_cert: &Certificate,
}

export function (mutable e: UnknownAuthorityError).error() -> string {
    let mutable s = "x509: certificate signed by unknown authority"
    if e.hint_err != nil {
        let mutable cert_name = e.hint_cert.subject.common_name
        if cert_name.length() == 0 {
            if e.hint_cert.subject.organization.length() > 0 {
                cert_name = e.hint_cert.subject.organization[0]
            } else {
                cert_name = "serial:" + e.hint_cert.serial_number.string()
            }
        }
        s += fmt::sprintf(" (possibly because of %q while trying to verify candidate authority certificate %q)", e.hint_err, cert_name)
    }
    return s
}

// SystemRootsError results when we fail to load the system root certificates.
export struct SystemRootsError {
    export err: Error,
}

export function (se: SystemRootsError).error() -> string {
    let msg = "x509: failed to load system roots and no roots provided"
    if se.err != nil {
        return msg + "; " + se.err.error()
    }
    return msg
}

export function (se: SystemRootsError).unwrap() -> Error {
    return se.err
}

// err_not_parsed is returned when a certificate without ASN.1 contents is
// verified. Platform-specific verification needs the ASN.1 contents.
let err_not_parsed = errors::new("x509: missing ASN.1 contents; use ParseCertificate")

// VerifyOptions contains parameters for Certificate.Verify.
export struct VerifyOptions {
    export dns_name: string,
    export intermediates: &CertPool,
    export roots: &CertPool,
    export current_time: time::Time,
    export key_usages: [ExtKeyUsage],
    export max_constraint_comparisions: integer,
    export certificate_policies: [OID],
    inhibit_policy_mapping: boolean,
    require_explicit_policy: boolean,
    inhibit_any_policy: boolean,
}

const LEAF_CERTIFICATE = 0

const INTERMEDIATE_CERTIFICATE = 1

const ROOT_CERTIFICATE = 2

// Rfc2821Mailbox represents a “mailbox” (which is an email address to most
// people) by breaking it into the “local” (i.e. before the '@') and “domain”
// parts.
struct Rfc2821Mailbox {
    local: string,
    domain: string,
}

export function (s: Rfc2821Mailbox).string() -> string {
    return fmt::sprintf("%s@%s", s.local, s.domain)
}

// parse_rfc2821_mailbox parses an email address into local and domain parts,
// based on the ABNF for a “Mailbox” from RFC 2821. According to RFC 5280,
// Section 4.2.1.6 that's correct for an rfc822Name from a certificate: “The
// format of an rfc822Name is a "Mailbox" as defined in RFC 2821, Section 4.1.2”.
function parse_rfc2821_mailbox(mutable in: string) -> (Rfc2821Mailbox, boolean) {
    let mutable mailbox = Rfc2821Mailbox {}
    if in.length() == 0 {
        return (mailbox, false)
    }
    let mutable local_part_bytes = ([byte])::with_capacity(in.length() / 2)
    if in[0] == '"' {
        in = in[1..]
        label 'quoted_string:
        loop {
            if in.length() == 0 {
                return (mailbox, false)
            }
            let c = in[0]
            in = in[1..]
            when {
                c == '"' => {
                    break 'quoted_string
                }
                c == '\\' => {
                    if in.length() == 0 {
                        return (mailbox, false)
                    }
                    if in[0] == 11 or in[0] == 12 or (1 <= in[0] and in[0] <= 9) or (14 <= in[0] and in[0] <= 127) {
                        local_part_bytes = local_part_bytes.appending(in[0])
                        in = in[1..]
                    } else {
                        return (mailbox, false)
                    }
                }
                c == 11 or c == 12 or c == 32 or c == 33 or c == 127 or (1 <= c and c <= 8) or (14 <= c and c <= 31) or (35 <= c and c <= 91) or (93 <= c and c <= 126) => {
                    local_part_bytes = local_part_bytes.appending(c)
                }
                _ => {
                    return (mailbox, false)
                }
            }
        }
    } else {
        label 'next_char:
        while in.length() > 0 {
            let c = in[0]
            when {
                c == '\\' => {
                    in = in[1..]
                    if in.length() == 0 {
                        return (mailbox, false)
                    }
                    {
                        local_part_bytes = local_part_bytes.appending(in[0])
                        in = in[1..]
                    }
                }
                ('0' <= c and c <= '9') or ('a' <= c and c <= 'z') or ('A' <= c and c <= 'Z') or c == '!' or c == '#' or c == '$' or c == '%' or c == '&' or c == '\'' or c == '*' or c == '+' or c == '-' or c == '/' or c == '=' or c == '?' or c == '^' or c == '_' or c == '`' or c == '{' or c == '|' or c == '}' or c == '~' or c == '.' => {
                    local_part_bytes = local_part_bytes.appending(in[0])
                    in = in[1..]
                }
                _ => {
                    break 'next_char
                }
            }
        }
        if local_part_bytes.length() == 0 {
            return (mailbox, false)
        }
        let two_dots: [byte] = ['.', '.']
        if local_part_bytes[0] == '.' or local_part_bytes[local_part_bytes.length() - 1] == '.' or bytes::contains(local_part_bytes, two_dots) {
            return (mailbox, false)
        }
    }
    if in.length() == 0 or in[0] != '@' {
        return (mailbox, false)
    }
    in = in[1..]
    if not domain_name_valid(in, false) {
        return (mailbox, false)
    }
    if strings::contains_rune(in, '@') {
        return (mailbox, false)
    }
    mailbox.local = local_part_bytes as string
    mailbox.domain = in
    return (mailbox, true)
}

// domain_to_reverse_labels converts a textual domain name like foo.example.com to
// the list of labels in reverse order, e.g. ["com", "example", "foo"].
function domain_to_reverse_labels(mutable domain: string) -> ([string], boolean) {
    let mutable reverse_labels: [string] = nil
    reverse_labels = ([string])::with_capacity(strings::count(domain, ".") + 1)
    while domain.length() > 0 {
        {
            let i = strings::last_index_byte(domain, '.')
            if i == -1 {
                reverse_labels = reverse_labels.appending(domain)
                domain = ""
            } else {
                reverse_labels = reverse_labels.appending(domain[i + 1..])
                domain = domain[..<i]
                if i == 0 {
                    reverse_labels = reverse_labels.appending("")
                }
            }
        }
    }
    if reverse_labels.length() > 0 and reverse_labels[0].length() == 0 {
        return (nil, false)
    }
    for label in reverse_labels {
        if label.length() == 0 {
            return (nil, false)
        }
        for c in label {
            if c < 33 or c > 126 {
                return (nil, false)
            }
        }
    }
    return (reverse_labels, true)
}

// Certificate.is_valid performs validity checks on c given that it is a candidate to append
// to the chain in currentChain.
function (c: &Certificate).is_valid(cert_type: integer, current_chain: [&Certificate], opts: &VerifyOptions) -> Error {
    if c.unhandled_critical_extensions.length() > 0 {
        return UnhandledCriticalExtension {}
    }
    if current_chain.length() > 0 {
        let child = current_chain[current_chain.length() - 1]
        if not bytes::equal(child.raw_issuer, c.raw_subject) {
            return CertificateInvalidError { cert: c, reason: NAME_MISMATCH, detail: "" }
        }
    }
    let mutable now = opts.current_time
    if now.is_zero() {
        now = time::now()
    }
    if now.before(c.not_before) {
        return CertificateInvalidError { cert: c, reason: EXPIRED, detail: fmt::sprintf("current time %s is before %s", now.format(time::RFC3339), c.not_before.format(time::RFC3339)) }
    } else if now.after(c.not_after) {
        return CertificateInvalidError { cert: c, reason: EXPIRED, detail: fmt::sprintf("current time %s is after %s", now.format(time::RFC3339), c.not_after.format(time::RFC3339)) }
    }
    if cert_type == INTERMEDIATE_CERTIFICATE or cert_type == ROOT_CERTIFICATE {
        if current_chain.length() == 0 {
            return errors::new("x509: internal error: empty chain when appending CA cert")
        }
    }
    if cert_type == INTERMEDIATE_CERTIFICATE and (not c.basic_constraints_valid or not c.is_ca) {
        return CertificateInvalidError { cert: c, reason: NOT_AUTHORIZED_TO_SIGN, detail: "" }
    }
    if c.basic_constraints_valid and c.max_path_len >= 0 {
        let num_intermediates = current_chain.length() - 1
        if num_intermediates > c.max_path_len {
            return CertificateInvalidError { cert: c, reason: TOO_MANY_INTERMEDIATES, detail: "" }
        }
    }
    return nil
}

// Certificate.verify attempts to verify c by building one or more chains from c to a
// certificate in opts.Roots, using certificates in opts.Intermediates if
// needed. If successful, it returns one or more chains where the first
// element of the chain is c and the last element is from opts.Roots.
// If opts.Roots is nil, the platform verifier might be used, and
// verification details might differ from what is described below. If system
// roots are unavailable the returned error will be of type SystemRootsError.
// Name constraints in the intermediates will be applied to all names claimed
// in the chain, not just opts.DNSName. Thus it is invalid for a leaf to claim
// example.com if an intermediate doesn't permit it, even if example.com is not
// the name being validated. Note that DirectoryName constraints are not
// supported.
// Name constraint validation follows the rules from RFC 5280, with the
// addition that DNS name constraints may use the leading period format
// defined for emails and URIs. When a constraint has a leading period
// it indicates that at least one additional label must be prepended to
// the constrained name to be considered valid.
// Extended Key Usage values are enforced nested down a chain, so an intermediate
// or root that enumerates EKUs prevents a leaf from asserting an EKU not in that
// list. (While this is not specified, it is common practice in order to limit
// the types of certificates a CA can issue.)
// Certificates that use SHA1WithRSA and ECDSAWithSHA1 signatures are not supported,
// and will not be used to build chains.
// Certificates other than c in the returned chains should not be modified.
// WARNING: this function doesn't do any revocation checking.
export function (mutable c: &Certificate).verify(mutable opts: VerifyOptions) -> ([[&Certificate]], Error) {
    if c.raw.length() == 0 {
        return (nil, err_not_parsed)
    }
    {
        let mutable i = 0
        while i < opts.intermediates.len() {
            let (c, _, err) = opts.intermediates.cert(i)
            if err != nil {
                return (nil, fmt::errorf("crypto/x509: error fetching intermediate: %w", err))
            }
            if c.raw.length() == 0 {
                return (nil, err_not_parsed)
            }
            i += 1
        }
    }
    if runtime::GOOS == "windows" or runtime::GOOS == "darwin" or runtime::GOOS == "ios" {
        let system_pool = system_roots_pool()
        if opts.roots == nil and (system_pool == nil or system_pool.system_pool) {
            return c.system_verify(&opts)
        }
        if opts.roots != nil and opts.roots.system_pool {
            let (platform_chains, err) = c.system_verify(&opts)
            if err == nil or opts.roots.len() == 0 {
                return (platform_chains, err)
            }
        }
    }
    if opts.roots == nil {
        opts.roots = system_roots_pool()
        if opts.roots == nil {
            return (nil, SystemRootsError { err: system_roots_err })
        }
    }
    let mutable err = c.is_valid(LEAF_CERTIFICATE, nil, &opts)
    if err != nil {
        return (nil, err)
    }
    if opts.dns_name.length() > 0 {
        err = c.verify_hostname(opts.dns_name)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable candidate_chains: [[&Certificate]] = nil
    if opts.roots.contains(c) {
        candidate_chains = [[c]]
    } else {
        (candidate_chains, err) = c.build_chains([c], nil, &opts)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable any_key_usage = false
    for eku in opts.key_usages {
        if eku == EXT_KEY_USAGE_ANY {
            any_key_usage = true
            break
        }
    }
    if opts.key_usages.length() == 0 {
        opts.key_usages = [EXT_KEY_USAGE_SERVER_AUTH]
    }
    let mutable invalid_policies_chains: integer = 0
    let mutable incompatible_key_usage_chains: integer = 0
    let mutable constraints_hint_err: Error = nil
    candidate_chains = slices::delete_func(candidate_chains, function(chain: [&Certificate]) -> boolean {
        if not policies_valid(chain, opts) {
            invalid_policies_chains += 1
            return true
        }
        if not any_key_usage and not check_chain_for_key_usage(chain, opts.key_usages) {
            incompatible_key_usage_chains += 1
            return true
        }
        {
            let err = check_chain_constraints(chain)
            if err != nil {
                if constraints_hint_err == nil {
                    constraints_hint_err = CertificateInvalidError { cert: c, reason: CA_NOT_AUTHORIZED_FOR_THIS_NAME, detail: err.error() }
                }
                return true
            }
        }
        if contains_distrusted_spki_hash(chain) {
            return true
        }
        return false
    })
    if candidate_chains.length() == 0 {
        if constraints_hint_err != nil {
            return (nil, constraints_hint_err)
        }
        let mutable details: [string] = nil
        if incompatible_key_usage_chains > 0 {
            if invalid_policies_chains == 0 {
                return (nil, CertificateInvalidError { cert: c, reason: INCOMPATIBLE_USAGE, detail: "" })
            }
            details = details.appending(fmt::sprintf("%d candidate chains with incompatible key usage", incompatible_key_usage_chains))
        }
        if invalid_policies_chains > 0 {
            details = details.appending(fmt::sprintf("%d candidate chains with invalid policies", invalid_policies_chains))
        }
        err = CertificateInvalidError { cert: c, reason: NO_VALID_CHAINS, detail: strings::join(details, ", ") }
        return (nil, err)
    }
    return (candidate_chains, nil)
}

function append_to_fresh_chain(chain: [&Certificate], cert: &Certificate) -> [&Certificate] {
    let mutable n = ([&Certificate])::with_length(chain.length() + 1)
    n.copy_from(chain)
    n[chain.length()] = cert
    return n
}

// already_in_chain checks whether a candidate certificate is present in a chain.
// Rather than doing a direct byte for byte equivalency check, we check if the
// subject, public key, and SAN, if present, are equal. This prevents loops that
// are created by mutual cross-signatures, or other cross-signature bridge
// oddities.
function already_in_chain(candidate: &Certificate, chain: [&Certificate]) -> boolean {
    interface PubKeyEqual {
        function equal(_: crypto::PublicKey) -> boolean
    }
    let mutable candidate_san: &pkix::Extension = nil
    for ext in candidate.extensions {
        if ext.id.equal(oid_extension_subject_alt_name) {
            candidate_san = &ext
            break
        }
    }
    for cert in chain {
        if not bytes::equal(candidate.raw_subject, cert.raw_subject) {
            continue
        }
        if not bytes::equal(candidate.raw_subject_public_key_info, cert.raw_subject_public_key_info) {
            continue
        }
        let mutable cert_san: &pkix::Extension = nil
        for ext in cert.extensions {
            if ext.id.equal(oid_extension_subject_alt_name) {
                cert_san = &ext
                break
            }
        }
        if candidate_san == nil and cert_san == nil {
            return true
        } else if candidate_san == nil or cert_san == nil {
            return false
        }
        if bytes::equal(candidate_san.value, cert_san.value) {
            return true
        }
    }
    return false
}

// MAX_CHAIN_SIGNATURE_CHECKS is the maximum number of CheckSignatureFrom calls
// that an invocation of buildChains will (transitively) make. Most chains are
// less than 15 certificates long, so this leaves space for multiple chains and
// for failed checks due to different intermediates having the same Subject.
const MAX_CHAIN_SIGNATURE_CHECKS = 100

let err_signature_limit = errors::new("x509: signature check attempts limit reached while verifying certificate chain")

function (mutable c: &Certificate).build_chains(current_chain: [&Certificate], mutable sig_checks: &integer, mutable opts: &VerifyOptions) -> ([[&Certificate]], Error) {
    let mutable chains: [[&Certificate]] = nil
    let mutable err: Error = nil
    let mutable hint_err: Error = nil
    let mutable hint_cert: &Certificate = nil
    let consider_candidate = function(cert_type: integer, mutable candidate: PotentialParent) {
        if sig_checks == nil {
            sig_checks = &integer::zero()
        }
        *sig_checks += 1
        if *sig_checks > MAX_CHAIN_SIGNATURE_CHECKS {
            err = err_signature_limit
            return
        }
        if candidate.cert.public_key == nil or already_in_chain(candidate.cert, current_chain) {
            return
        }
        {
            let err = c.check_signature_from(candidate.cert)
            if err != nil {
                if hint_err == nil {
                    hint_err = err
                    hint_cert = candidate.cert
                }
                return
            }
        }
        err = candidate.cert.is_valid(cert_type, current_chain, opts)
        if err != nil {
            if hint_err == nil {
                hint_err = err
                hint_cert = candidate.cert
            }
            return
        }
        if candidate.constraint != nil {
            {
                let err = candidate.constraint(current_chain)
                if err != nil {
                    if hint_err == nil {
                        hint_err = err
                        hint_cert = candidate.cert
                    }
                    return
                }
            }
        }
        when cert_type is {
            ROOT_CERTIFICATE => {
                chains = chains.appending(append_to_fresh_chain(current_chain, candidate.cert))
            }
            INTERMEDIATE_CERTIFICATE => {
                let mutable child_chains: [[&Certificate]] = nil
                (child_chains, err) = candidate.cert.build_chains(append_to_fresh_chain(current_chain, candidate.cert), sig_checks, opts)
                chains = chains.extend(child_chains)
            }
        }
    }
    label 'candidate_loop:
    for parents in (([struct { cert_type: integer, potentials: [PotentialParent] }]) { struct { cert_type: integer, potentials: [PotentialParent] } { cert_type: ROOT_CERTIFICATE, potentials: opts.roots.find_potential_parents(c) }, struct { cert_type: integer, potentials: [PotentialParent] } { cert_type: INTERMEDIATE_CERTIFICATE, potentials: opts.intermediates.find_potential_parents(c) } }) {
        for parent in parents.potentials {
            consider_candidate(parents.cert_type, parent)
            if err == err_signature_limit {
                break 'candidate_loop
            }
        }
    }
    if chains.length() > 0 {
        err = nil
    }
    if chains.length() == 0 and err == nil {
        err = UnknownAuthorityError { cert: c, hint_err: hint_err, hint_cert: hint_cert }
    }
    return (chains, err)
}

function valid_hostname_pattern(host: string) -> boolean {
    return valid_hostname(host, true)
}

function valid_hostname_input(host: string) -> boolean {
    return valid_hostname(host, false)
}

// valid_hostname reports whether host is a valid hostname that can be matched or
// matched against according to RFC 6125 2.2, with some leniency to accommodate
// legacy values.
function valid_hostname(mutable host: string, is_pattern: boolean) -> boolean {
    if not is_pattern {
        host = strings::trim_suffix(host, ".")
    }
    if host.length() == 0 {
        return false
    }
    if host == "*" {
        return false
    }
    for (i, part) in strings::split(host, ".") {
        if part == "" {
            return false
        }
        if is_pattern and i == 0 and part == "*" {
            continue
        }
        for (j, c) in part {
            if 'a' <= c and c <= 'z' {
                continue
            }
            if '0' <= c and c <= '9' {
                continue
            }
            if 'A' <= c and c <= 'Z' {
                continue
            }
            if c == '-' and j != 0 {
                continue
            }
            if c == '_' {
                continue
            }
            return false
        }
    }
    return true
}

function match_exactly(host_a: string, host_b: string) -> boolean {
    if host_a == "" or host_a == "." or host_b == "" or host_b == "." {
        return false
    }
    return to_lower_case_ascii(host_a) == to_lower_case_ascii(host_b)
}

function match_hostnames(mutable pattern: string, host_parts: [string]) -> boolean {
    pattern = to_lower_case_ascii(pattern)
    if pattern.length() == 0 or host_parts.length() == 0 {
        return false
    }
    let pattern_parts = strings::split(pattern, ".")
    if pattern_parts.length() != host_parts.length() {
        return false
    }
    for (i, pattern_part) in pattern_parts {
        if i == 0 and pattern_part == "*" {
            continue
        }
        if pattern_part != host_parts[i] {
            return false
        }
    }
    return true
}

// to_lower_case_ascii returns a lower-case version of in. See RFC 6125 6.4.1. We use
// an explicitly ASCII function to avoid any sharp corners resulting from
// performing Unicode operations on DNS labels.
function to_lower_case_ascii(in: string) -> string {
    let mutable is_already_lower_case = true
    for c in in {
        if c == utf8::RUNE_ERROR {
            is_already_lower_case = false
            break
        }
        if 'A' <= c and c <= 'Z' {
            is_already_lower_case = false
            break
        }
    }
    if is_already_lower_case {
        return in
    }
    let mutable out = in as [byte]
    for (i, c) in out {
        if 'A' <= c and c <= 'Z' {
            out[i] += 'a' - 'A'
        }
    }
    return out as string
}

// Certificate.verify_hostname returns nil if c is a valid certificate for the named host.
// Otherwise it returns an error describing the mismatch.
// IP addresses can be optionally enclosed in square brackets and are checked
// against the IPAddresses field. Other names are checked case insensitively
// against the DNSNames field. If the names are valid hostnames, the certificate
// fields can have a wildcard as the complete left-most label (e.g. *.example.com).
// Note that the legacy Common Name field is ignored.
export function (c: &Certificate).verify_hostname(h: string) -> Error {
    let mutable candidate_ip = h
    if h.length() >= 3 and h[0] == '[' and h[h.length() - 1] == ']' {
        candidate_ip = h[1..<h.length() - 1]
    }
    {
        let (addr, err) = netip::parse_addr(candidate_ip)
        if err == nil {
            let ip = addr.as_slice() as net::IP
            for candidate in c.ip_addresses {
                if ip.equal(candidate) {
                    return nil
                }
            }
            return HostnameError { certificate: c, host: ip.string() }
        }
    }
    let candidate_name = to_lower_case_ascii(h)
    let valid_candidate_name = valid_hostname_input(candidate_name)
    let host_parts = split_hostname(candidate_name)
    for match in c.dns_names {
        if valid_candidate_name and valid_hostname_pattern(match) {
            if match_hostnames(match, host_parts) {
                return nil
            }
        } else {
            if match_exactly(match, candidate_name) {
                return nil
            }
        }
    }
    return HostnameError { certificate: c, host: h }
}

function split_hostname(host: string) -> [string] {
    return strings::split(to_lower_case_ascii(strings::trim_suffix(host, ".")), ".")
}

function check_chain_for_key_usage(chain: [&Certificate], key_usages: [ExtKeyUsage]) -> boolean {
    let mutable usages = ([ExtKeyUsage])::with_length(key_usages.length())
    usages.copy_from(key_usages)
    if chain.length() == 0 {
        return false
    }
    let mutable usages_remaining = usages.length()
    label 'next_cert:
    let mutable i = chain.length() - 1
    while i >= 0 {
        let cert = chain[i]
        if cert.ext_key_usage.length() == 0 and cert.unknown_ext_key_usage.length() == 0 {
            i -= 1
            continue
        }
        for usage in cert.ext_key_usage {
            if usage == EXT_KEY_USAGE_ANY {
                i -= 1
                continue 'next_cert
            }
        }
        const INVALID_USAGE = -1
        label 'next_requested_usage:
        for (i, requested_usage) in usages {
            if requested_usage == INVALID_USAGE {
                continue
            }
            for usage in cert.ext_key_usage {
                if requested_usage == usage {
                    continue 'next_requested_usage
                }
            }
            usages[i] = INVALID_USAGE
            usages_remaining -= 1
            if usages_remaining == 0 {
                return false
            }
        }
        i -= 1
    }
    return true
}

function must_new_oid_from_ints(ints: [uint64]) -> OID {
    let (oid, err) = oid_from_ints(ints)
    if err != nil {
        panic(fmt::sprintf("OIDFromInts(%v) unexpected error: %v", ints, err))
    }
    return oid
}

struct PolicyGraphNode {
    valid_policy: OID,
    expected_policy_set: [OID],
    parents: {&PolicyGraphNode: boolean},
    children: {&PolicyGraphNode: boolean},
}

function new_policy_graph_node(valid: OID, parents: [&PolicyGraphNode]) -> &PolicyGraphNode {
    let mutable n = &PolicyGraphNode {
        valid_policy: valid,
        expected_policy_set: [valid],
        children: ({&PolicyGraphNode: boolean})::new(),
        parents: ({&PolicyGraphNode: boolean})::new(),
    }
    for p in parents {
        p.children[n] = true
        n.parents[p] = true
    }
    return n
}

struct PolicyGraph {
    strata: [{string: &PolicyGraphNode}],
    parent_index: {string: [&PolicyGraphNode]},
    depth: integer,
}

let any_policy_oid = must_new_oid_from_ints([2, 5, 29, 32, 0])

function new_policy_graph() -> &PolicyGraph {
    let mutable root = PolicyGraphNode {
        valid_policy: any_policy_oid,
        expected_policy_set: [any_policy_oid],
        children: ({&PolicyGraphNode: boolean})::new(),
        parents: ({&PolicyGraphNode: boolean})::new(),
    }
    return &PolicyGraph { depth: 0, strata: [{ any_policy_oid.der as string: &root }] }
}

function (mutable pg: &PolicyGraph).insert(n: &PolicyGraphNode) {
    pg.strata[pg.depth][n.valid_policy.der as string] = n
}

function (pg: &PolicyGraph).parents_with_expected(expected: OID) -> [&PolicyGraphNode] {
    if pg.depth == 0 {
        return nil
    }
    return pg.parent_index[expected.der as string]
}

function (pg: &PolicyGraph).parent_with_any_policy() -> &PolicyGraphNode {
    if pg.depth == 0 {
        return nil
    }
    return pg.strata[pg.depth - 1][any_policy_oid.der as string]
}

function (pg: &PolicyGraph).parents() -> iter::Seq<&PolicyGraphNode> {
    if pg.depth == 0 {
        return nil
    }
    return maps::values(pg.strata[pg.depth - 1])
}

function (pg: &PolicyGraph).leaves() -> {string: &PolicyGraphNode} {
    return pg.strata[pg.depth]
}

function (pg: &PolicyGraph).leaf_with_policy(policy: OID) -> &PolicyGraphNode {
    return pg.strata[pg.depth][policy.der as string]
}

function (pg: &PolicyGraph).delete_leaf(policy: OID) {
    let n = pg.strata[pg.depth][policy.der as string]
    if n == nil {
        return
    }
    for p in n.parents.keys() {
        p.children.remove(n)
    }
    for c in n.children.keys() {
        c.parents.remove(n)
    }
    pg.strata[pg.depth].remove(policy.der as string)
}

function (pg: &PolicyGraph).valid_policy_nodes() -> [&PolicyGraphNode] {
    let mutable valid_nodes: [&PolicyGraphNode] = nil
    {
        let mutable i = pg.depth
        while i >= 0 {
            for n in pg.strata[i].values() {
                if n.valid_policy.equal(any_policy_oid) {
                    continue
                }
                if n.parents.length() == 1 {
                    for p in n.parents.keys() {
                        if p.valid_policy.equal(any_policy_oid) {
                            valid_nodes = valid_nodes.appending(n)
                        }
                    }
                }
            }
            i -= 1
        }
    }
    return valid_nodes
}

function (pg: &PolicyGraph).prune() {
    {
        let mutable i = pg.depth - 1
        while i > 0 {
            for n in pg.strata[i].values() {
                if n.children.length() == 0 {
                    for p in n.parents.keys() {
                        p.children.remove(n)
                    }
                    pg.strata[i].remove(n.valid_policy.der as string)
                }
            }
            i -= 1
        }
    }
}

function (mutable pg: &PolicyGraph).incr_depth() {
    pg.parent_index = ({string: [&PolicyGraphNode]})::new()
    for n in pg.strata[pg.depth].values() {
        for e in n.expected_policy_set {
            pg.parent_index[e.der as string] = pg.parent_index[e.der as string].appending(n)
        }
    }
    pg.depth += 1
    pg.strata = pg.strata.appending(({string: &PolicyGraphNode})::new())
}

function policies_valid(chain: [&Certificate], opts: VerifyOptions) -> boolean {
    if chain.length() == 1 {
        return true
    }
    let n = chain.length() - 1
    let mutable pg = new_policy_graph()
    let mutable inhibit_any_policy: integer = 0
    let mutable explicit_policy: integer = 0
    let mutable policy_mapping: integer = 0
    if not opts.inhibit_any_policy {
        inhibit_any_policy = n + 1
    }
    if not opts.require_explicit_policy {
        explicit_policy = n + 1
    }
    if not opts.inhibit_policy_mapping {
        policy_mapping = n + 1
    }
    let mutable initial_user_policy_set = ({string: boolean})::new()
    for p in opts.certificate_policies {
        initial_user_policy_set[p.der as string] = true
    }
    if initial_user_policy_set.length() == 0 {
        initial_user_policy_set[any_policy_oid.der as string] = true
    }
    {
        let mutable i = n - 1
        while i >= 0 {
            let cert = chain[i]
            let is_self_signed = bytes::equal(cert.raw_issuer, cert.raw_subject)
            if cert.policies.length() == 0 {
                pg = nil
            }
            if explicit_policy == 0 and pg == nil {
                return false
            }
            if pg != nil {
                pg.incr_depth()
                let mutable policies = ({string: boolean})::new()
                for policy in cert.policies {
                    policies[policy.der as string] = true
                    if policy.equal(any_policy_oid) {
                        continue
                    }
                    let mutable parents = pg.parents_with_expected(policy)
                    if parents.length() == 0 {
                        {
                            let any_parent = pg.parent_with_any_policy()
                            if any_parent != nil {
                                parents = [any_parent]
                            }
                        }
                    }
                    if parents.length() > 0 {
                        pg.insert(new_policy_graph_node(policy, parents))
                    }
                }
                if policies[any_policy_oid.der as string] and (inhibit_any_policy > 0 or (n - i < n and is_self_signed)) {
                    let mutable missing = ({string: [&PolicyGraphNode]})::new()
                    let leaves = pg.leaves()
                    for p in pg.parents() {
                        for expected in p.expected_policy_set {
                            if leaves[expected.der as string] == nil {
                                missing[expected.der as string] = missing[expected.der as string].appending(p)
                            }
                        }
                    }
                    for (oid_str, parents) in missing {
                        pg.insert(new_policy_graph_node(OID { der: oid_str as [byte] }, parents))
                    }
                }
                pg.prune()
                if i != 0 {
                    if cert.policy_mappings.length() > 0 {
                        let mutable mappings = ({string: [OID]})::new()
                        for mapping in cert.policy_mappings {
                            if policy_mapping > 0 {
                                if mapping.issuer_domain_policy.equal(any_policy_oid) or mapping.subject_domain_policy.equal(any_policy_oid) {
                                    return false
                                }
                                mappings[mapping.issuer_domain_policy.der as string] = mappings[mapping.issuer_domain_policy.der as string].appending(mapping.subject_domain_policy)
                            } else {
                                pg.delete_leaf(mapping.issuer_domain_policy)
                            }
                        }
                        pg.prune()
                        for (issuer_str, subject_policies) in mappings {
                            {
                                let mutable matching = pg.leaf_with_policy(OID { der: issuer_str as [byte] })
                                if matching != nil {
                                    matching.expected_policy_set = subject_policies
                                } else {
                                    {
                                        let matching = pg.leaf_with_policy(any_policy_oid)
                                        if matching != nil {
                                            let mutable n = new_policy_graph_node(OID { der: issuer_str as [byte] }, [matching])
                                            n.expected_policy_set = subject_policies
                                            pg.insert(n)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            if i != 0 {
                if not is_self_signed {
                    if explicit_policy > 0 {
                        explicit_policy -= 1
                    }
                    if policy_mapping > 0 {
                        policy_mapping -= 1
                    }
                    if inhibit_any_policy > 0 {
                        inhibit_any_policy -= 1
                    }
                }
                if (cert.require_explicit_policy > 0 or cert.require_explicit_policy_zero) and cert.require_explicit_policy < explicit_policy {
                    explicit_policy = cert.require_explicit_policy
                }
                if (cert.inhibit_policy_mapping > 0 or cert.inhibit_policy_mapping_zero) and cert.inhibit_policy_mapping < policy_mapping {
                    policy_mapping = cert.inhibit_policy_mapping
                }
                if (cert.inhibit_any_policy > 0 or cert.inhibit_any_policy_zero) and cert.inhibit_any_policy < inhibit_any_policy {
                    inhibit_any_policy = cert.inhibit_any_policy
                }
            }
            i -= 1
        }
    }
    if explicit_policy > 0 {
        explicit_policy -= 1
    }
    if chain[0].require_explicit_policy_zero {
        explicit_policy = 0
    }
    let mutable valid_policy_node_set: [&PolicyGraphNode] = nil
    if pg != nil {
        valid_policy_node_set = pg.valid_policy_nodes()
        {
            let current_any = pg.leaf_with_policy(any_policy_oid)
            if current_any != nil {
                valid_policy_node_set = valid_policy_node_set.appending(current_any)
            }
        }
    }
    let mutable authority_constrained_policy_set = ({string: boolean})::new()
    for n in valid_policy_node_set {
        authority_constrained_policy_set[n.valid_policy.der as string] = true
    }
    let mutable user_constrained_policy_set = maps::clone(authority_constrained_policy_set)
    if initial_user_policy_set.length() != 1 or not initial_user_policy_set[any_policy_oid.der as string] {
        for p in user_constrained_policy_set.keys() {
            if not initial_user_policy_set[p] {
                user_constrained_policy_set.remove(p)
            }
        }
        if authority_constrained_policy_set[any_policy_oid.der as string] {
            for policy in initial_user_policy_set.keys() {
                user_constrained_policy_set[policy] = true
            }
        }
    }
    if explicit_policy == 0 and user_constrained_policy_set.length() == 0 {
        return false
    }
    return true
}

// distrusted_spki_hashes contains hashes of SPKIs from certificates which
// we don't consider to be trustworthy. We use these hashes to filter out
// chains returned by Verify
let distrusted_spki_hashes: {string: struct {}} = {
    "ebed6475c2c2d80fcb199f3fe8dd6e6b3ce60b77eb15d4e42c3dec0c6f5b5105": struct {},
    "49dd353dc2b919a3770645117d0e60c16115e7d1bc259eefe734b00ea434fe5f": struct {},
    "e0254c7fcdc265e2f0f8a428dabb75ab4ae039b4872d62f5ee57f0877d5a8a41": struct {},
    "5c0660a2b164910d8ff589c18e14552e9e0ec237dcefe2cb736d41a4811f81a0": struct {},
    "43bffa19d6ef651451f6841e019931e96f6f2eaeff28ab4b6f1ce4576de2717b": struct {},
    "63ecefee431d49523bc1136c4e72d0206a477086caf606cd5cf025686c109cf8": struct {},
    "ec4ffa1ad0ac88081314b7aaffef6a91f97cd57291bb5ba686c5415f5eb4f6b6": struct {},
    "92c063d67e8f14db71d288e11266ffdaf69cbf115f7bab14f3bc2f68d25e0e30": struct {},
}

// contains_distrusted_spki_hash checks if any of the certificates in the chain
// have an SPKI whose hash is present in the distrustedSPKIHashes map.
function contains_distrusted_spki_hash(chain: [&Certificate]) -> boolean {
    for c in chain {
        let h = sha256::sum256(c.raw_subject_public_key_info)
        {
            let (_, ok) = distrusted_spki_hashes[hex::encode_to_string(h[..])]
            if ok {
                return true
            }
        }
    }
    return false
}
