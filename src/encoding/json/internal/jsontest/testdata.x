// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2
// Package jsontest contains functionality to assist in testing JSON.

// Translated from go1.27.5 src/encoding/json/internal/jsontest/testdata.go
module jsontest

import bytes
import embed
import errors
import internal.zstd
import io
import io.fs
import path
import slices
import strings
import sync
import time

// Embed the testdata directory as a fs.FS because this package is imported
// by other packages such that the location of testdata may change relative
// to the working directory of the test itself.
// Various tools assume that testdata directories are unnecessary if you don't
// need to run tests. This includes cmd/internal/bootstrap_test, which runs go
// install std on a GOROOT excluding testdata directories. Since this is an
// importable package rather than a test, to avoid breaking that case we must
// not actually name the directory testdata.
//go:embed _embed/*.json.zst
let mutable testdata_fs = embed::FS {}

export struct Entry {
    export name: string,
    export data: () -> [byte],
    export new: () -> any,
}

function must_get<T>(v: T, err: Error) -> T {
    if err != nil {
        panic(err)
    }
    return v
}

// data is a list of JSON testdata.
export let data = function() -> [Entry] {
    let mutable entries: [Entry] = nil
    let fis = must_get(fs::read_dir(testdata_fs, "_embed"))
    slices::sort_func(fis, function(x: fs::DirEntry, y: fs::DirEntry) -> integer {
        return strings::compare(x.name(), y.name())
    })
    for fi in fis {
        let mutable entry = Entry {}
        let mutable words = strings::split(strings::trim_suffix(fi.name(), ".json.zst"), "_")
        for i in 0..<words.length() {
            words[i] = strings::title(words[i])
        }
        entry.name = strings::join(words, "")
        entry.data = sync::once_value(function() -> [byte] {
            let file_path = path::join("_embed", fi.name())
            let b = must_get(fs::read_file(testdata_fs, file_path))
            let zr = zstd::new_reader(bytes::new_reader(b))
            return must_get(io::read_all(zr))
        })
        when entry.name is {
            "CanadaGeometry" => {
                entry.new = function() -> any {
                    return &CanadaRoot {}
                }
            }
            "CitmCatalog" => {
                entry.new = function() -> any {
                    return &CitmRoot {}
                }
            }
            "GolangSource" => {
                entry.new = function() -> any {
                    return &GolangRoot {}
                }
            }
            "StringEscaped" => {
                entry.new = function() -> any {
                    return &StringRoot {}
                }
            }
            "StringUnicode" => {
                entry.new = function() -> any {
                    return &StringRoot {}
                }
            }
            "SyntheaFhir" => {
                entry.new = function() -> any {
                    return &SyntheaRoot {}
                }
            }
            "TwitterStatus" => {
                entry.new = function() -> any {
                    return &TwitterRoot {}
                }
            }
        }
        entries = entries.appending(entry)
    }
    return entries
}()

struct CanadaRoot {
    export type: string,
    export features: [struct { export type: string, export properties: struct { export name: string }, export geometry: struct { export type: string, export coordinates: [[[float; 2]]] } }],
}

struct CitmRoot {
    export area_names: {int64: string},
    export audience_sub_category_names: {int64: string},
    export block_names: {int64: string},
    export events: {int64: struct { export description: string, export id: integer, export logo: string, export name: string, export sub_topic_ids: [integer], export subject_code: any, export subtitle: any, export topic_ids: [integer] }},
    export performances: [struct { export event_id: integer, export id: integer, export logo: any, export name: any, export prices: [struct { export amount: integer, export audience_sub_category_id: int64, export seat_category_id: int64 }], export seat_categories: [struct { export areas: [struct { export area_id: integer, export block_ids: [any] }], export seat_category_id: integer }], export seat_map_image: any, export start: int64, export venue_code: string }],
    export seat_category_names: {uint64: string},
    export sub_topic_names: {uint64: string},
    export subject_names: {uint64: string},
    export topic_names: {uint64: string},
    export topic_sub_topics: {uint64: [uint64]},
    export venue_names: {string: string},
}

struct GolangRoot {
    export tree: &GolangNode,
    export username: string,
}

struct GolangNode {
    export name: string,
    export kids: [GolangNode],
    export cl_weight: float,
    export touches: integer,
    export min_t: uint64,
    export max_t: uint64,
    export mean_t: uint64,
}

struct StringRoot {
    export arabic: string,
    export arabic_presentation_forms_a: string,
    export arabic_presentation_forms_b: string,
    export armenian: string,
    export arrows: string,
    export bengali: string,
    export bopomofo: string,
    export box_drawing: string,
    export cjk_compatibility: string,
    export cjk_compatibility_forms: string,
    export cjk_compatibility_ideographs: string,
    export cjk_symbols_and_punctuation: string,
    export cjk_unified_ideographs: string,
    export cjk_unified_ideographs_extension_a: string,
    export cjk_unified_ideographs_extension_b: string,
    export cherokee: string,
    export currency_symbols: string,
    export cyrillic: string,
    export cyrillic_supplementary: string,
    export devanagari: string,
    export enclosed_alphanumerics: string,
    export enclosed_cjk_letters_and_months: string,
    export ethiopic: string,
    export geometric_shapes: string,
    export georgian: string,
    export greek_and_coptic: string,
    export gujarati: string,
    export gurmukhi: string,
    export hangul_compatibility_jamo: string,
    export hangul_jamo: string,
    export hangul_syllables: string,
    export hebrew: string,
    export hiragana: string,
    export ipa_extentions: string,
    export kangxi_radicals: string,
    export katakana: string,
    export khmer: string,
    export khmer_symbols: string,
    export latin: string,
    export latin_extended_additional: string,
    export latin1_supplement: string,
    export latin_extended_a: string,
    export latin_extended_b: string,
    export letterlike_symbols: string,
    export malayalam: string,
    export mathematical_alphanumeric_symbols: string,
    export mathematical_operators: string,
    export miscellaneous_symbols: string,
    export mongolian: string,
    export number_forms: string,
    export oriya: string,
    export phonetic_extensions: string,
    export supplemental_arrows_b: string,
    export syriac: string,
    export tamil: string,
    export thaana: string,
    export thai: string,
    export unified_canadian_aboriginal_syllabics: string,
    export yi_radicals: string,
    export yi_syllables: string,
}

struct SyntheaRoot {
    export entry: [struct { export full_url: string, export request: &struct { export method: string, export url: string }, export resource: &struct { export abatement_date_time: time::Time, export achievement_status: SyntheaCode, export active: boolean, export activity: [struct { export detail: &struct { export code: SyntheaCode, export location: SyntheaReference, export status: string } }], export address: [SyntheaAddress], export addresses: [SyntheaReference], export authored_on: time::Time, export billable_period: SyntheaRange, export birth_date: string, export care_team: [struct { export provider: SyntheaReference, export reference: string, export role: SyntheaCode, export sequence: int64 }], export category: [SyntheaCode], export claim: SyntheaReference, export class: SyntheaCoding, export clinical_status: SyntheaCode, export code: SyntheaCode, export communication: [struct { export language: SyntheaCode }], export component: [struct { export code: SyntheaCode, export value_quantity: SyntheaCoding }], export contained: [struct { export beneficiary: SyntheaReference, export id: string, export intent: string, export payor: [SyntheaReference], export performer: [SyntheaReference], export requester: SyntheaReference, export resource_type: string, export status: string, export subject: SyntheaReference, export type: SyntheaCode }], export created: time::Time, export deceased_date_time: time::Time, export description: SyntheaCode, export diagnosis: [struct { export diagnosis_reference: SyntheaReference, export sequence: int64, export type: [SyntheaCode] }], export dosage_instruction: [struct { export as_needed_boolean: boolean, export dose_and_rate: [struct { export dose_quantity: &struct { export value: float }, export type: SyntheaCode }], export sequence: int64, export timing: &struct { export repeat: &struct { export frequency: int64, export period: float, export period_unit: string } } }], export effective_date_time: time::Time, export encounter: SyntheaReference, export extension: [SyntheaExtension], export gender: string, export goal: [SyntheaReference], export id: string, export identifier: [struct { export system: string, export type: SyntheaCode, export use: string, export value: string }], export insurance: [struct { export coverage: SyntheaReference, export focal: boolean, export sequence: int64 }], export insurer: SyntheaReference, export intent: string, export issued: time::Time, export item: [struct { export adjudication: [struct { export amount: SyntheaCurrency, export category: SyntheaCode }], export category: SyntheaCode, export diagnosis_sequence: [int64], export encounter: [SyntheaReference], export information_sequence: [int64], export location_codeable_concept: SyntheaCode, export net: SyntheaCurrency, export procedure_sequence: [int64], export product_or_service: SyntheaCode, export sequence: int64, export serviced_period: SyntheaRange }], export lifecycle_status: string, export managing_organization: [SyntheaReference], export marital_status: SyntheaCode, export medication_codeable_concept: SyntheaCode, export multiple_birth_boolean: boolean, export name: RawValue, export number_of_instances: int64, export number_of_series: int64, export occurrence_date_time: time::Time, export onset_date_time: time::Time, export outcome: string, export participant: [struct { export individual: SyntheaReference, export member: SyntheaReference, export role: [SyntheaCode] }], export patient: SyntheaReference, export payment: &struct { export amount: SyntheaCurrency }, export performed_period: SyntheaRange, export period: SyntheaRange, export prescription: SyntheaReference, export primary_source: boolean, export priority: SyntheaCode, export procedure: [struct { export procedure_reference: SyntheaReference, export sequence: int64 }], export provider: SyntheaReference, export reason_code: [SyntheaCode], export reason_reference: [SyntheaReference], export recorded_date: time::Time, export referral: SyntheaReference, export requester: SyntheaReference, export resource_type: string, export result: [SyntheaReference], export series: [struct { export body_site: SyntheaCoding, export instance: [struct { export number: int64, export sop_class: SyntheaCoding, export title: string, export uid: string }], export modality: SyntheaCoding, export number: int64, export number_of_instances: int64, export started: string, export uid: string }], export service_provider: SyntheaReference, export started: time::Time, export status: string, export subject: SyntheaReference, export supporting_info: [struct { export category: SyntheaCode, export sequence: int64, export value_reference: SyntheaReference }], export telecom: [{string: string}], export text: {string: string}, export total: RawValue, export type: RawValue, export use: string, export vaccine_code: SyntheaCode, export value_codeable_concept: SyntheaCode, export value_quantity: SyntheaCoding, export verification_status: SyntheaCode } }],
    export resource_type: string,
    export type: string,
}

struct SyntheaCode {
    export coding: [SyntheaCoding],
    export text: string,
}

struct SyntheaCoding {
    export code: string,
    export display: string,
    export system: string,
    export unit: string,
    export value: float,
}

struct SyntheaReference {
    export display: string,
    export reference: string,
}

struct SyntheaAddress {
    export city: string,
    export country: string,
    export extension: [SyntheaExtension],
    export line: [string],
    export postal_code: string,
    export state: string,
}

struct SyntheaExtension {
    export url: string,
    export value_address: SyntheaAddress,
    export value_code: string,
    export value_decimal: float,
    export value_string: string,
    export extension: [SyntheaExtension],
}

struct SyntheaRange {
    export end: time::Time,
    export start: time::Time,
}

struct SyntheaCurrency {
    export currency: string,
    export value: float,
}

struct TwitterRoot {
    export statuses: [TwitterStatus],
    export search_metadata: struct { export completed_in: float, export max_id: int64, export max_id_str: int64, export next_results: string, export query: string, export refresh_url: string, export count: integer, export since_id: integer, export since_id_str: integer },
}

struct TwitterStatus {
    export metadata: struct { export result_type: string, export iso_language_code: string },
    export created_at: string,
    export id: int64,
    export id_str: int64,
    export text: string,
    export source: string,
    export truncated: boolean,
    export in_reply_to_status_id: int64,
    export in_reply_to_status_id_str: int64,
    export in_reply_to_user_id: int64,
    export in_reply_to_user_id_str: int64,
    export in_reply_to_screen_name: string,
    export user: TwitterUser,
    export geo: any,
    export coordinates: any,
    export place: any,
    export contributors: any,
    export retweeted_status: &TwitterStatus,
    export retweet_count: integer,
    export favorite_count: integer,
    export entities: TwitterEntities,
    export favorited: boolean,
    export retweeted: boolean,
    export possibly_sensitive: boolean,
    export lang: string,
}

struct TwitterUser {
    export id: int64,
    export id_str: string,
    export name: string,
    export screen_name: string,
    export location: string,
    export description: string,
    export url: any,
    export entities: TwitterEntities,
    export protected: boolean,
    export followers_count: integer,
    export friends_count: integer,
    export listed_count: integer,
    export created_at: string,
    export favourites_count: integer,
    export utc_offset: integer,
    export time_zone: string,
    export geo_enabled: boolean,
    export verified: boolean,
    export statuses_count: integer,
    export lang: string,
    export contributors_enabled: boolean,
    export is_translator: boolean,
    export is_translation_enabled: boolean,
    export profile_background_color: string,
    export profile_background_image_url: string,
    export profile_background_image_urlhttps: string,
    export profile_background_tile: boolean,
    export profile_image_url: string,
    export profile_image_urlhttps: string,
    export profile_banner_url: string,
    export profile_link_color: string,
    export profile_sidebar_border_color: string,
    export profile_sidebar_fill_color: string,
    export profile_text_color: string,
    export profile_use_background_image: boolean,
    export default_profile: boolean,
    export default_profile_image: boolean,
    export following: boolean,
    export follow_request_sent: boolean,
    export notifications: boolean,
}

struct TwitterEntities {
    export hashtags: [any],
    export symbols: [any],
    export url: &TwitterURL,
    export ur_ls: [TwitterURL],
    export user_mentions: [struct { export screen_name: string, export name: string, export id: int64, export id_str: int64, export indices: [integer] }],
    export description: struct { export ur_ls: [TwitterURL] },
    export media: [struct { export id: int64, export id_str: string, export indices: [integer], export media_url: string, export media_urlhttps: string, export url: string, export display_url: string, export expanded_url: string, export type: string, export sizes: {string: struct { export w: integer, export h: integer, export resize: string }}, export source_status_id: int64, export source_status_id_str: int64 }],
}

struct TwitterURL {
    export url: string,
    export ur_ls: [TwitterURL],
    export expanded_url: string,
    export display_url: string,
    export indices: [integer],
}

// RawValue is the raw encoded JSON value.
type RawValue = [byte]

export function (v: RawValue).marshal_json() -> ([byte], Error) {
    if v == nil {
        return ("null" as [byte], nil)
    }
    return (v, nil)
}

export function (mutable v: &RawValue).unmarshal_json(b: [byte]) -> Error {
    if v == nil {
        return errors::new("jsontest.rawValue: UnmarshalJSON on nil pointer")
    }
    *v = (*v)[..<0].extend(b)
    return nil
}
