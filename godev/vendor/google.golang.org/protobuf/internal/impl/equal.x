// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import bytes
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/runtime/protoiface"

function equal(in: protoiface::EqualInput) -> protoiface::EqualOutput {
    return protoiface::EqualOutput { equal: equal_message(in.message_a, in.message_b) }
}

// equalMessage is a fast-path variant of protoreflect.equalMessage.
// It takes advantage of the internal messageState type to avoid
// unnecessary allocations, type assertions.
function equal_message(mx: protoreflect::Message, my: protoreflect::Message) -> boolean {
    if (mx == nil) or (my == nil) {
        return mx == my
    }
    if mx.descriptor() != my.descriptor() {
        return false
    }
    let (msx, mutable ok) = try_as<&MessageState_1>(mx)
    if not ok {
        return protoreflect::value_of_message(mx).equal(protoreflect::value_of_message(my))
    }
    let (msy, _tmp) = try_as<&MessageState_1>(my)
    ok = _tmp
    if not ok {
        return protoreflect::value_of_message(mx).equal(protoreflect::value_of_message(my))
    }
    let mi = msx.message_info()
    let miy = msy.message_info()
    if mi != miy {
        return protoreflect::value_of_message(mx).equal(protoreflect::value_of_message(my))
    }
    mi.init_1()
    for ri in mi.range_infos {
        let mutable fd: protoreflect::FieldDescriptor = nil
        let mutable vx: protoreflect::Value = protoreflect::Value {}
        let mutable vy: protoreflect::Value = protoreflect::Value {}
        when ri is {
            &FieldInfo as ri_1 => {
                let hx = ri_1.has(msx.pointer())
                let hy = ri_1.has(msy.pointer())
                if hx != hy {
                    return false
                }
                if not hx {
                    continue
                }
                fd = ri_1.field_desc
                vx = ri_1.get(msx.pointer())
                vy = ri_1.get(msy.pointer())
            }
            &OneofInfo as ri_1 => {
                let fnx = ri_1.which(msx.pointer())
                let fny = ri_1.which(msy.pointer())
                if fnx != fny {
                    return false
                }
                if fnx <= 0 {
                    continue
                }
                let fi = mi.fields[fnx]
                fd = fi.field_desc
                vx = fi.get(msx.pointer())
                vy = fi.get(msy.pointer())
            }
        }
        if not equal_value(fd, vx, vy) {
            return false
        }
    }
    let emx = mi.extension_map(msx.pointer())
    let emy = mi.extension_map(msy.pointer())
    if emx != nil {
        for (k, x) in (*emx) {
            let xd = x.type().type_descriptor()
            let xv = x.value()
            let mutable y: ExtensionField = ExtensionField {}
            let mutable ok_1 = false
            if emy != nil {
                (y, ok_1) = (*emy)[k]
            }
            if (emy == nil) or not ok_1 {
                if xd.is_list() and (xv.list().len() == 0) {
                    continue
                }
                return false
            }
            if not equal_value(xd, xv, y.value()) {
                return false
            }
        }
    }
    if emy != nil {
        for (k_1, y_1) in (*emy) {
            if emx != nil {
                {
                    let (_, mutable ok_2) = (*emx)[k_1]
                    if ok_2 {
                        continue
                    }
                }
            }
            if y_1.type().type_descriptor().is_list() and (y_1.value().list().len() == 0) {
                continue
            }
            return false
        }
    }
    return equal_unknown(mx.get_unknown(), my.get_unknown())
}

function equal_value(fd: protoreflect::FieldDescriptor, vx: protoreflect::Value, vy: protoreflect::Value) -> boolean {
    if fd.kind() != protoreflect::MESSAGE_KIND {
        return vx.equal(vy)
    }
    if fd.is_map() {
        if fd.map_value().kind() == protoreflect::MESSAGE_KIND {
            return equal_message_map(vx.map(), vy.map())
        }
        return vx.equal(vy)
    }
    if fd.is_list() {
        return equal_message_list(vx.list(), vy.list())
    }
    return equal_message(vx.message(), vy.message())
}

// Mostly copied from protoreflect.equalMap.
// This variant only works for messages as map types.
// All other map types should be handled via Value.Equal.
function equal_message_map(mx: protoreflect::Map, my: protoreflect::Map) -> boolean {
    if mx.len() != my.len() {
        return false
    }
    let mutable equal_1 = true
    mx.range(function(k: protoreflect::MapKey, vx: protoreflect::Value) -> boolean {
        if not my.has(k) {
            equal_1 = false
            return false
        }
        let vy = my.get(k)
        equal_1 = equal_message(vx.message(), vy.message())
        return equal_1
    })
    return equal_1
}

// Mostly copied from protoreflect.equalList.
// The only change is the usage of equalImpl instead of protoreflect.equalValue.
function equal_message_list(lx: protoreflect::List, ly: protoreflect::List) -> boolean {
    if lx.len() != ly.len() {
        return false
    }
    {
        let mutable i = 0
        while i < lx.len() {
            if not equal_message(lx.get(i).message(), ly.get(i).message()) {
                return false
            }
            i += 1
        }
    }
    return true
}

// equalUnknown compares unknown fields by direct comparison on the raw bytes
// of each individual field number.
// Copied from protoreflect.equalUnknown.
function equal_unknown(mutable x: protoreflect::RawFields, mutable y: protoreflect::RawFields) -> boolean {
    if x.length() != y.length() {
        return false
    }
    if bytes::equal((x as [byte]), (y as [byte])) {
        return true
    }
    let mutable mx = ({protoreflect::FieldNumber: protoreflect::RawFields})::new()
    let mutable my = ({protoreflect::FieldNumber: protoreflect::RawFields})::new()
    while x.length() > 0 {
        let (fnum, _, n) = protowire::consume_field(x)
        mx[fnum] = mx[fnum].extend(x[..<n])
        x = x[n..]
    }
    while y.length() > 0 {
        let (fnum_1, _, n_1) = protowire::consume_field(y)
        my[fnum_1] = my[fnum_1].extend(y[..<n_1])
        y = y[n_1..]
    }
    if mx.length() != my.length() {
        return false
    }
    for (k, v1) in mx {
        {
            let (v2, ok) = my[k]
            if not ok or not bytes::equal((v1 as [byte]), (v2 as [byte])) {
                return false
            }
        }
    }
    return true
}
