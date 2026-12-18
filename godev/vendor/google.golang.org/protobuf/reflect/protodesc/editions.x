// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module protodesc

import fmt
import os
import sync
import "google.golang.org/protobuf/internal/editiondefaults"
import "google.golang.org/protobuf/internal/filedesc"
import "google.golang.org/protobuf/internal/genid"
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/types/descriptorpb"
import "google.golang.org/protobuf/types/gofeaturespb"

let defaults = &descriptorpb::FeatureSetDefaults {}

let mutable defaults_cache_mu: sync::Mutex

let mutable defaults_cache = ({filedesc::Edition: &descriptorpb::FeatureSet})::new()

function init() {
    let err = proto::unmarshal(editiondefaults::defaults, defaults)
    if err != nil {
        fmt::fprintf(os::stderr, "unmarshal editions defaults: %v\n", err)
        os::exit(1)
    }
}

function from_edition_proto(epb: descriptorpb::Edition) -> filedesc::Edition {
    return (epb as filedesc::Edition)
}

function to_edition_proto(ed: filedesc::Edition) -> descriptorpb::Edition {
    when ed is {
        filedesc::EDITION_UNKNOWN => {
            return descriptorpb::EDITION_EDITION_UNKNOWN
        }
        filedesc::EDITION_PROTO2 => {
            return descriptorpb::EDITION_EDITION_PROTO2
        }
        filedesc::EDITION_PROTO3 => {
            return descriptorpb::EDITION_EDITION_PROTO3
        }
        filedesc::EDITION2023 => {
            return descriptorpb::EDITION_EDITION2023
        }
        filedesc::EDITION2024 => {
            return descriptorpb::EDITION_EDITION2024
        }
        filedesc::EDITION_UNSTABLE => {
            return descriptorpb::EDITION_EDITION_UNSTABLE
        }
        _ => {
            panic(fmt::sprintf("unknown value for edition: %v", ed))
        }
    }
}

function get_feature_set_for(ed: filedesc::Edition) -> &descriptorpb::FeatureSet {
    defaults_cache_mu.lock()
    defer defaults_cache_mu.unlock()
    {
        let (def, ok) = defaults_cache[ed]
        if ok {
            return def
        }
    }
    let edpb = to_edition_proto(ed)
    if ((defaults.get_minimum_edition() > edpb) or (defaults.get_maximum_edition() < edpb)) and (edpb != descriptorpb::EDITION_EDITION_UNSTABLE) {
        fmt::fprintf(os::stderr, "internal error: unsupported edition %v (did you forget to update the embedded defaults (i.e. the bootstrap descriptor proto)?)\n", edpb)
        os::exit(1)
    }
    let mutable fsed = defaults.get_defaults()[0]
    for def_1 in defaults.get_defaults() {
        if def_1.get_edition() <= edpb {
            fsed = def_1
        } else {
            break
        }
    }
    let fs = assert_as<&descriptorpb::FeatureSet>(proto::clone(fsed.get_fixed_features()))
    proto::merge(fs, fsed.get_overridable_features())
    defaults_cache[ed] = fs
    return fs
}

// mergeEditionFeatures merges the parent and child feature sets. This function
// should be used when initializing Go descriptors from descriptor protos which
// is why the parent is a filedesc.EditionsFeatures (Go representation) while
// the child is a descriptorproto.FeatureSet (protoc representation).
// Any feature set by the child overwrites what is set by the parent.
function merge_edition_features(parent_desc: protoreflect::Descriptor, child: &descriptorpb::FeatureSet) -> filedesc::EditionFeatures {
    let mutable parent_fs: filedesc::EditionFeatures = filedesc::EditionFeatures {}
    when parent_desc is {
        &filedesc::File as p => {
            parent_fs = p.l1.edition_features
        }
        &filedesc::Message as p => {
            parent_fs = p.l1.edition_features
        }
        _ => {
            panic(fmt::sprintf("unknown parent type %T", parent_desc))
        }
    }
    if child == nil {
        return parent_fs
    }
    {
        let fp = child.field_presence
        if fp != nil {
            parent_fs.is_field_presence = (*fp == descriptorpb::FEATURE_SET_LEGACY_REQUIRED) or (*fp == descriptorpb::FEATURE_SET_EXPLICIT)
            parent_fs.is_legacy_required = *fp == descriptorpb::FEATURE_SET_LEGACY_REQUIRED
        }
    }
    {
        let et = child.enum_type
        if et != nil {
            parent_fs.is_open_enum = *et == descriptorpb::FEATURE_SET_OPEN
        }
    }
    {
        let rfe = child.repeated_field_encoding
        if rfe != nil {
            parent_fs.is_packed = *rfe == descriptorpb::FEATURE_SET_PACKED
        }
    }
    {
        let utf8val = child.utf8_validation
        if utf8val != nil {
            parent_fs.is_utf8_validated = *utf8val == descriptorpb::FEATURE_SET_VERIFY
        }
    }
    {
        let me = child.message_encoding
        if me != nil {
            parent_fs.is_delimited_encoded = *me == descriptorpb::FEATURE_SET_DELIMITED
        }
    }
    {
        let jf = child.json_format
        if jf != nil {
            parent_fs.is_json_compliant = *jf == descriptorpb::FEATURE_SET_ALLOW
        }
    }
    let go_features = child.proto_reflect().get(gofeaturespb::e_go.type_descriptor())
    if not go_features.is_valid() {
        return parent_fs
    }
    let (gf, ok) = try_as<protoreflect::Message>(go_features.interface())
    if not ok {
        return parent_fs
    }
    let fields = gf.descriptor().fields()
    {
        let fd = fields.by_number(genid::GO_FEATURES_LEGACY_UNMARSHAL_JSON_ENUM_FIELD_NUMBER)
        if (fd != nil) and not fd.is_list() and (fd.kind() == protoreflect::BOOL_KIND) and gf.has(fd) {
            parent_fs.generate_legacy_unmarshal_json = gf.get(fd).bool()
        }
    }
    {
        let fd_1 = fields.by_number(genid::GO_FEATURES_STRIP_ENUM_PREFIX_FIELD_NUMBER)
        if (fd_1 != nil) and not fd_1.is_list() and (fd_1.kind() == protoreflect::ENUM_KIND) and gf.has(fd_1) {
            parent_fs.strip_enum_prefix = (gf.get(fd_1).enum() as integer)
        }
    }
    {
        let fd_2 = fields.by_number(genid::GO_FEATURES_API_LEVEL_FIELD_NUMBER)
        if (fd_2 != nil) and not fd_2.is_list() and (fd_2.kind() == protoreflect::ENUM_KIND) and gf.has(fd_2) {
            parent_fs.api_level = (gf.get(fd_2).enum() as integer)
        }
    }
    return parent_fs
}

// initFileDescFromFeatureSet initializes editions related fields in fd based
// on fs. If fs is nil it is assumed to be an empty featureset and all fields
// will be initialized with the appropriate default. fd.L1.Edition must be set
// before calling this function.
function init_file_desc_from_feature_set(mutable fd: &filedesc::File, fs: &descriptorpb::FeatureSet) {
    let dfs = get_feature_set_for(fd.l1.edition)
    fd.l1.edition_features = merge_edition_features(fd, dfs)
    fd.l1.edition_features = merge_edition_features(fd, fs)
}
