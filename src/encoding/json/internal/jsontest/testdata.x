// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2
// Package jsontest contains functionality to assist in testing JSON.

// X 0.0.1 — src/encoding/json/internal/jsontest/testdata.x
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
//x:embed _embed/*.json.zst
let mutable testdata_fs: embed::FS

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
    export type: string `json:"type"`,
    export features: [struct { export type: string `json:"type"`, export properties: struct { export name: string `json:"name"` } `json:"properties"`, export geometry: struct { export type: string `json:"type"`, export coordinates: [[[float; 2]]] `json:"coordinates"` } `json:"geometry"` }] `json:"features"`,
}

struct CitmRoot {
    export area_names: {int64: string} `json:"areaNames"`,
    export audience_sub_category_names: {int64: string} `json:"audienceSubCategoryNames"`,
    export block_names: {int64: string} `json:"blockNames"`,
    export events: {int64: struct { export description: string `json:"description"`, export id: integer `json:"id"`, export logo: string `json:"logo"`, export name: string `json:"name"`, export sub_topic_ids: [integer] `json:"subTopicIds"`, export subject_code: any `json:"subjectCode"`, export subtitle: any `json:"subtitle"`, export topic_ids: [integer] `json:"topicIds"` }} `json:"events"`,
    export performances: [struct { export event_id: integer `json:"eventId"`, export id: integer `json:"id"`, export logo: any `json:"logo"`, export name: any `json:"name"`, export prices: [struct { export amount: integer `json:"amount"`, export audience_sub_category_id: int64 `json:"audienceSubCategoryId"`, export seat_category_id: int64 `json:"seatCategoryId"` }] `json:"prices"`, export seat_categories: [struct { export areas: [struct { export area_id: integer `json:"areaId"`, export block_ids: [any] `json:"blockIds"` }] `json:"areas"`, export seat_category_id: integer `json:"seatCategoryId"` }] `json:"seatCategories"`, export seat_map_image: any `json:"seatMapImage"`, export start: int64 `json:"start"`, export venue_code: string `json:"venueCode"` }] `json:"performances"`,
    export seat_category_names: {uint64: string} `json:"seatCategoryNames"`,
    export sub_topic_names: {uint64: string} `json:"subTopicNames"`,
    export subject_names: {uint64: string} `json:"subjectNames"`,
    export topic_names: {uint64: string} `json:"topicNames"`,
    export topic_sub_topics: {uint64: [uint64]} `json:"topicSubTopics"`,
    export venue_names: {string: string} `json:"venueNames"`,
}

struct GolangRoot {
    export tree: &GolangNode `json:"tree"`,
    export username: string `json:"username"`,
}

struct GolangNode {
    export name: string `json:"name"`,
    export kids: [GolangNode] `json:"kids"`,
    export cl_weight: float `json:"cl_weight"`,
    export touches: integer `json:"touches"`,
    export min_t: uint64 `json:"min_t"`,
    export max_t: uint64 `json:"max_t"`,
    export mean_t: uint64 `json:"mean_t"`,
}

struct StringRoot {
    export arabic: string `json:"Arabic"`,
    export arabic_presentation_forms_a: string `json:"Arabic Presentation Forms-A"`,
    export arabic_presentation_forms_b: string `json:"Arabic Presentation Forms-B"`,
    export armenian: string `json:"Armenian"`,
    export arrows: string `json:"Arrows"`,
    export bengali: string `json:"Bengali"`,
    export bopomofo: string `json:"Bopomofo"`,
    export box_drawing: string `json:"Box Drawing"`,
    export cjk_compatibility: string `json:"CJK Compatibility"`,
    export cjk_compatibility_forms: string `json:"CJK Compatibility Forms"`,
    export cjk_compatibility_ideographs: string `json:"CJK Compatibility Ideographs"`,
    export cjk_symbols_and_punctuation: string `json:"CJK Symbols and Punctuation"`,
    export cjk_unified_ideographs: string `json:"CJK Unified Ideographs"`,
    export cjk_unified_ideographs_extension_a: string `json:"CJK Unified Ideographs Extension A"`,
    export cjk_unified_ideographs_extension_b: string `json:"CJK Unified Ideographs Extension B"`,
    export cherokee: string `json:"Cherokee"`,
    export currency_symbols: string `json:"Currency Symbols"`,
    export cyrillic: string `json:"Cyrillic"`,
    export cyrillic_supplementary: string `json:"Cyrillic Supplementary"`,
    export devanagari: string `json:"Devanagari"`,
    export enclosed_alphanumerics: string `json:"Enclosed Alphanumerics"`,
    export enclosed_cjk_letters_and_months: string `json:"Enclosed CJK Letters and Months"`,
    export ethiopic: string `json:"Ethiopic"`,
    export geometric_shapes: string `json:"Geometric Shapes"`,
    export georgian: string `json:"Georgian"`,
    export greek_and_coptic: string `json:"Greek and Coptic"`,
    export gujarati: string `json:"Gujarati"`,
    export gurmukhi: string `json:"Gurmukhi"`,
    export hangul_compatibility_jamo: string `json:"Hangul Compatibility Jamo"`,
    export hangul_jamo: string `json:"Hangul Jamo"`,
    export hangul_syllables: string `json:"Hangul Syllables"`,
    export hebrew: string `json:"Hebrew"`,
    export hiragana: string `json:"Hiragana"`,
    export ipa_extentions: string `json:"IPA Extentions"`,
    export kangxi_radicals: string `json:"Kangxi Radicals"`,
    export katakana: string `json:"Katakana"`,
    export khmer: string `json:"Khmer"`,
    export khmer_symbols: string `json:"Khmer Symbols"`,
    export latin: string `json:"Latin"`,
    export latin_extended_additional: string `json:"Latin Extended Additional"`,
    export latin1_supplement: string `json:"Latin-1 Supplement"`,
    export latin_extended_a: string `json:"Latin-Extended A"`,
    export latin_extended_b: string `json:"Latin-Extended B"`,
    export letterlike_symbols: string `json:"Letterlike Symbols"`,
    export malayalam: string `json:"Malayalam"`,
    export mathematical_alphanumeric_symbols: string `json:"Mathematical Alphanumeric Symbols"`,
    export mathematical_operators: string `json:"Mathematical Operators"`,
    export miscellaneous_symbols: string `json:"Miscellaneous Symbols"`,
    export mongolian: string `json:"Mongolian"`,
    export number_forms: string `json:"Number Forms"`,
    export oriya: string `json:"Oriya"`,
    export phonetic_extensions: string `json:"Phonetic Extensions"`,
    export supplemental_arrows_b: string `json:"Supplemental Arrows-B"`,
    export syriac: string `json:"Syriac"`,
    export tamil: string `json:"Tamil"`,
    export thaana: string `json:"Thaana"`,
    export thai: string `json:"Thai"`,
    export unified_canadian_aboriginal_syllabics: string `json:"Unified Canadian Aboriginal Syllabics"`,
    export yi_radicals: string `json:"Yi Radicals"`,
    export yi_syllables: string `json:"Yi Syllables"`,
}

struct SyntheaRoot {
    export entry: [struct { export full_url: string `json:"fullUrl"`, export request: &struct { export method: string `json:"method"`, export url: string `json:"url"` } `json:"request"`, export resource: &struct { export abatement_date_time: time::Time `json:"abatementDateTime"`, export achievement_status: SyntheaCode `json:"achievementStatus"`, export active: boolean `json:"active"`, export activity: [struct { export detail: &struct { export code: SyntheaCode `json:"code"`, export location: SyntheaReference `json:"location"`, export status: string `json:"status"` } `json:"detail"` }] `json:"activity"`, export address: [SyntheaAddress] `json:"address"`, export addresses: [SyntheaReference] `json:"addresses"`, export authored_on: time::Time `json:"authoredOn"`, export billable_period: SyntheaRange `json:"billablePeriod"`, export birth_date: string `json:"birthDate"`, export care_team: [struct { export provider: SyntheaReference `json:"provider"`, export reference: string `json:"reference"`, export role: SyntheaCode `json:"role"`, export sequence: int64 `json:"sequence"` }] `json:"careTeam"`, export category: [SyntheaCode] `json:"category"`, export claim: SyntheaReference `json:"claim"`, export class: SyntheaCoding `json:"class"`, export clinical_status: SyntheaCode `json:"clinicalStatus"`, export code: SyntheaCode `json:"code"`, export communication: [struct { export language: SyntheaCode `json:"language"` }] `json:"communication"`, export component: [struct { export code: SyntheaCode `json:"code"`, export value_quantity: SyntheaCoding `json:"valueQuantity"` }] `json:"component"`, export contained: [struct { export beneficiary: SyntheaReference `json:"beneficiary"`, export id: string `json:"id"`, export intent: string `json:"intent"`, export payor: [SyntheaReference] `json:"payor"`, export performer: [SyntheaReference] `json:"performer"`, export requester: SyntheaReference `json:"requester"`, export resource_type: string `json:"resourceType"`, export status: string `json:"status"`, export subject: SyntheaReference `json:"subject"`, export type: SyntheaCode `json:"type"` }] `json:"contained"`, export created: time::Time `json:"created"`, export deceased_date_time: time::Time `json:"deceasedDateTime"`, export description: SyntheaCode `json:"description"`, export diagnosis: [struct { export diagnosis_reference: SyntheaReference `json:"diagnosisReference"`, export sequence: int64 `json:"sequence"`, export type: [SyntheaCode] `json:"type"` }] `json:"diagnosis"`, export dosage_instruction: [struct { export as_needed_boolean: boolean `json:"asNeededBoolean"`, export dose_and_rate: [struct { export dose_quantity: &struct { export value: float `json:"value"` } `json:"doseQuantity"`, export type: SyntheaCode `json:"type"` }] `json:"doseAndRate"`, export sequence: int64 `json:"sequence"`, export timing: &struct { export repeat: &struct { export frequency: int64 `json:"frequency"`, export period: float `json:"period"`, export period_unit: string `json:"periodUnit"` } `json:"repeat"` } `json:"timing"` }] `json:"dosageInstruction"`, export effective_date_time: time::Time `json:"effectiveDateTime"`, export encounter: SyntheaReference `json:"encounter"`, export extension: [SyntheaExtension] `json:"extension"`, export gender: string `json:"gender"`, export goal: [SyntheaReference] `json:"goal"`, export id: string `json:"id"`, export identifier: [struct { export system: string `json:"system"`, export type: SyntheaCode `json:"type"`, export use: string `json:"use"`, export value: string `json:"value"` }] `json:"identifier"`, export insurance: [struct { export coverage: SyntheaReference `json:"coverage"`, export focal: boolean `json:"focal"`, export sequence: int64 `json:"sequence"` }] `json:"insurance"`, export insurer: SyntheaReference `json:"insurer"`, export intent: string `json:"intent"`, export issued: time::Time `json:"issued"`, export item: [struct { export adjudication: [struct { export amount: SyntheaCurrency `json:"amount"`, export category: SyntheaCode `json:"category"` }] `json:"adjudication"`, export category: SyntheaCode `json:"category"`, export diagnosis_sequence: [int64] `json:"diagnosisSequence"`, export encounter: [SyntheaReference] `json:"encounter"`, export information_sequence: [int64] `json:"informationSequence"`, export location_codeable_concept: SyntheaCode `json:"locationCodeableConcept"`, export net: SyntheaCurrency `json:"net"`, export procedure_sequence: [int64] `json:"procedureSequence"`, export product_or_service: SyntheaCode `json:"productOrService"`, export sequence: int64 `json:"sequence"`, export serviced_period: SyntheaRange `json:"servicedPeriod"` }] `json:"item"`, export lifecycle_status: string `json:"lifecycleStatus"`, export managing_organization: [SyntheaReference] `json:"managingOrganization"`, export marital_status: SyntheaCode `json:"maritalStatus"`, export medication_codeable_concept: SyntheaCode `json:"medicationCodeableConcept"`, export multiple_birth_boolean: boolean `json:"multipleBirthBoolean"`, export name: RawValue `json:"name"`, export number_of_instances: int64 `json:"numberOfInstances"`, export number_of_series: int64 `json:"numberOfSeries"`, export occurrence_date_time: time::Time `json:"occurrenceDateTime"`, export onset_date_time: time::Time `json:"onsetDateTime"`, export outcome: string `json:"outcome"`, export participant: [struct { export individual: SyntheaReference `json:"individual"`, export member: SyntheaReference `json:"member"`, export role: [SyntheaCode] `json:"role"` }] `json:"participant"`, export patient: SyntheaReference `json:"patient"`, export payment: &struct { export amount: SyntheaCurrency `json:"amount"` } `json:"payment"`, export performed_period: SyntheaRange `json:"performedPeriod"`, export period: SyntheaRange `json:"period"`, export prescription: SyntheaReference `json:"prescription"`, export primary_source: boolean `json:"primarySource"`, export priority: SyntheaCode `json:"priority"`, export procedure: [struct { export procedure_reference: SyntheaReference `json:"procedureReference"`, export sequence: int64 `json:"sequence"` }] `json:"procedure"`, export provider: SyntheaReference `json:"provider"`, export reason_code: [SyntheaCode] `json:"reasonCode"`, export reason_reference: [SyntheaReference] `json:"reasonReference"`, export recorded_date: time::Time `json:"recordedDate"`, export referral: SyntheaReference `json:"referral"`, export requester: SyntheaReference `json:"requester"`, export resource_type: string `json:"resourceType"`, export result: [SyntheaReference] `json:"result"`, export series: [struct { export body_site: SyntheaCoding `json:"bodySite"`, export instance: [struct { export number: int64 `json:"number"`, export sop_class: SyntheaCoding `json:"sopClass"`, export title: string `json:"title"`, export uid: string `json:"uid"` }] `json:"instance"`, export modality: SyntheaCoding `json:"modality"`, export number: int64 `json:"number"`, export number_of_instances: int64 `json:"numberOfInstances"`, export started: string `json:"started"`, export uid: string `json:"uid"` }] `json:"series"`, export service_provider: SyntheaReference `json:"serviceProvider"`, export started: time::Time `json:"started"`, export status: string `json:"status"`, export subject: SyntheaReference `json:"subject"`, export supporting_info: [struct { export category: SyntheaCode `json:"category"`, export sequence: int64 `json:"sequence"`, export value_reference: SyntheaReference `json:"valueReference"` }] `json:"supportingInfo"`, export telecom: [{string: string}] `json:"telecom"`, export text: {string: string} `json:"text"`, export total: RawValue `json:"total"`, export type: RawValue `json:"type"`, export use: string `json:"use"`, export vaccine_code: SyntheaCode `json:"vaccineCode"`, export value_codeable_concept: SyntheaCode `json:"valueCodeableConcept"`, export value_quantity: SyntheaCoding `json:"valueQuantity"`, export verification_status: SyntheaCode `json:"verificationStatus"` } `json:"resource"` }] `json:"entry"`,
    export resource_type: string `json:"resourceType"`,
    export type: string `json:"type"`,
}

struct SyntheaCode {
    export coding: [SyntheaCoding] `json:"coding"`,
    export text: string `json:"text"`,
}

struct SyntheaCoding {
    export code: string `json:"code"`,
    export display: string `json:"display"`,
    export system: string `json:"system"`,
    export unit: string `json:"unit"`,
    export value: float `json:"value"`,
}

struct SyntheaReference {
    export display: string `json:"display"`,
    export reference: string `json:"reference"`,
}

struct SyntheaAddress {
    export city: string `json:"city"`,
    export country: string `json:"country"`,
    export extension: [SyntheaExtension] `json:"extension"`,
    export line: [string] `json:"line"`,
    export postal_code: string `json:"postalCode"`,
    export state: string `json:"state"`,
}

struct SyntheaExtension {
    export url: string `json:"url"`,
    export value_address: SyntheaAddress `json:"valueAddress"`,
    export value_code: string `json:"valueCode"`,
    export value_decimal: float `json:"valueDecimal"`,
    export value_string: string `json:"valueString"`,
    export extension: [SyntheaExtension] `json:"extension"`,
}

struct SyntheaRange {
    export end: time::Time `json:"end"`,
    export start: time::Time `json:"start"`,
}

struct SyntheaCurrency {
    export currency: string `json:"currency"`,
    export value: float `json:"value"`,
}

struct TwitterRoot {
    export statuses: [TwitterStatus] `json:"statuses"`,
    export search_metadata: struct { export completed_in: float `json:"completed_in"`, export max_id: int64 `json:"max_id"`, export max_id_str: int64 `json:"max_id_str,string"`, export next_results: string `json:"next_results"`, export query: string `json:"query"`, export refresh_url: string `json:"refresh_url"`, export count: integer `json:"count"`, export since_id: integer `json:"since_id"`, export since_id_str: integer `json:"since_id_str,string"` } `json:"search_metadata"`,
}

struct TwitterStatus {
    export metadata: struct { export result_type: string `json:"result_type"`, export iso_language_code: string `json:"iso_language_code"` } `json:"metadata"`,
    export created_at: string `json:"created_at"`,
    export id: int64 `json:"id"`,
    export id_str: int64 `json:"id_str,string"`,
    export text: string `json:"text"`,
    export source: string `json:"source"`,
    export truncated: boolean `json:"truncated"`,
    export in_reply_to_status_id: int64 `json:"in_reply_to_status_id"`,
    export in_reply_to_status_id_str: int64 `json:"in_reply_to_status_id_str,string"`,
    export in_reply_to_user_id: int64 `json:"in_reply_to_user_id"`,
    export in_reply_to_user_id_str: int64 `json:"in_reply_to_user_id_str,string"`,
    export in_reply_to_screen_name: string `json:"in_reply_to_screen_name"`,
    export user: TwitterUser `json:"user,omitempty"`,
    export geo: any `json:"geo"`,
    export coordinates: any `json:"coordinates"`,
    export place: any `json:"place"`,
    export contributors: any `json:"contributors"`,
    export retweeted_status: &TwitterStatus `json:"retweeted_status"`,
    export retweet_count: integer `json:"retweet_count"`,
    export favorite_count: integer `json:"favorite_count"`,
    export entities: TwitterEntities `json:"entities,omitempty"`,
    export favorited: boolean `json:"favorited"`,
    export retweeted: boolean `json:"retweeted"`,
    export possibly_sensitive: boolean `json:"possibly_sensitive"`,
    export lang: string `json:"lang"`,
}

struct TwitterUser {
    export id: int64 `json:"id"`,
    export id_str: string `json:"id_str"`,
    export name: string `json:"name"`,
    export screen_name: string `json:"screen_name"`,
    export location: string `json:"location"`,
    export description: string `json:"description"`,
    export url: any `json:"url"`,
    export entities: TwitterEntities `json:"entities"`,
    export protected: boolean `json:"protected"`,
    export followers_count: integer `json:"followers_count"`,
    export friends_count: integer `json:"friends_count"`,
    export listed_count: integer `json:"listed_count"`,
    export created_at: string `json:"created_at"`,
    export favourites_count: integer `json:"favourites_count"`,
    export utc_offset: integer `json:"utc_offset"`,
    export time_zone: string `json:"time_zone"`,
    export geo_enabled: boolean `json:"geo_enabled"`,
    export verified: boolean `json:"verified"`,
    export statuses_count: integer `json:"statuses_count"`,
    export lang: string `json:"lang"`,
    export contributors_enabled: boolean `json:"contributors_enabled"`,
    export is_translator: boolean `json:"is_translator"`,
    export is_translation_enabled: boolean `json:"is_translation_enabled"`,
    export profile_background_color: string `json:"profile_background_color"`,
    export profile_background_image_url: string `json:"profile_background_image_url"`,
    export profile_background_image_urlhttps: string `json:"profile_background_image_url_https"`,
    export profile_background_tile: boolean `json:"profile_background_tile"`,
    export profile_image_url: string `json:"profile_image_url"`,
    export profile_image_urlhttps: string `json:"profile_image_url_https"`,
    export profile_banner_url: string `json:"profile_banner_url"`,
    export profile_link_color: string `json:"profile_link_color"`,
    export profile_sidebar_border_color: string `json:"profile_sidebar_border_color"`,
    export profile_sidebar_fill_color: string `json:"profile_sidebar_fill_color"`,
    export profile_text_color: string `json:"profile_text_color"`,
    export profile_use_background_image: boolean `json:"profile_use_background_image"`,
    export default_profile: boolean `json:"default_profile"`,
    export default_profile_image: boolean `json:"default_profile_image"`,
    export following: boolean `json:"following"`,
    export follow_request_sent: boolean `json:"follow_request_sent"`,
    export notifications: boolean `json:"notifications"`,
}

struct TwitterEntities {
    export hashtags: [any] `json:"hashtags"`,
    export symbols: [any] `json:"symbols"`,
    export url: &TwitterURL `json:"url"`,
    export ur_ls: [TwitterURL] `json:"urls"`,
    export user_mentions: [struct { export screen_name: string `json:"screen_name"`, export name: string `json:"name"`, export id: int64 `json:"id"`, export id_str: int64 `json:"id_str,string"`, export indices: [integer] `json:"indices"` }] `json:"user_mentions"`,
    export description: struct { export ur_ls: [TwitterURL] `json:"urls"` } `json:"description"`,
    export media: [struct { export id: int64 `json:"id"`, export id_str: string `json:"id_str"`, export indices: [integer] `json:"indices"`, export media_url: string `json:"media_url"`, export media_urlhttps: string `json:"media_url_https"`, export url: string `json:"url"`, export display_url: string `json:"display_url"`, export expanded_url: string `json:"expanded_url"`, export type: string `json:"type"`, export sizes: {string: struct { export w: integer `json:"w"`, export h: integer `json:"h"`, export resize: string `json:"resize"` }} `json:"sizes"`, export source_status_id: int64 `json:"source_status_id"`, export source_status_id_str: int64 `json:"source_status_id_str,string"` }] `json:"media"`,
}

struct TwitterURL {
    export url: string `json:"url"`,
    export ur_ls: [TwitterURL] `json:"urls"`,
    export expanded_url: string `json:"expanded_url"`,
    export display_url: string `json:"display_url"`,
    export indices: [integer] `json:"indices"`,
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
