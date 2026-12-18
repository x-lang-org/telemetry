// Copyright 2021 Google Inc.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module uuid

import bytes
import database.sql.driver
import encoding.json
import fmt

let json_null = ("null" as [byte])

// NullUUID represents a UUID that may be null.
// NullUUID implements the SQL driver.Scanner interface so
// it can be used as a scan destination:
//
//  var u uuid.NullUUID
//  err := db.QueryRow("SELECT name FROM foo WHERE id=?", id).Scan(&u)
//  ...
//  if u.Valid {
//     // use u.UUID
//  } else {
//     // NULL value
//  }
//
export struct NullUUID {
    export uuid: UUID `json:"UUID" xml:"UUID,xdefault"`,
    export valid: boolean `json:"Valid" xml:"Valid,xdefault"`,
}

// Scan implements the SQL driver.Scanner interface.
export function (mutable nu: &NullUUID).scan(value: any) -> Error {
    if value == nil {
        (nu.uuid, nu.valid) = (nil_, false)
        return nil
    }
    let err = nu.uuid.scan(value)
    if err != nil {
        nu.valid = false
        return err
    }
    nu.valid = true
    return nil
}

// Value implements the driver Valuer interface.
export function (nu: NullUUID).value() -> (driver::Value, Error) {
    if not nu.valid {
        return (nil, nil)
    }
    return nu.uuid.value()
}

// MarshalBinary implements encoding.BinaryMarshaler.
export function (nu: NullUUID).marshal_binary() -> ([byte], Error) {
    if nu.valid {
        return (nu.uuid[..], nil)
    }
    return ((nil as [byte]), nil)
}

// UnmarshalBinary implements encoding.BinaryUnmarshaler.
export function (mutable nu: &NullUUID).unmarshal_binary(data: [byte]) -> Error {
    if data.length() != 16 {
        return fmt::errorf("invalid UUID (got %d bytes)", data.length())
    }
    nu.uuid[..].copy_from(data)
    nu.valid = true
    return nil
}

// MarshalText implements encoding.TextMarshaler.
export function (nu: NullUUID).marshal_text() -> ([byte], Error) {
    if nu.valid {
        return nu.uuid.marshal_text()
    }
    return (json_null, nil)
}

// UnmarshalText implements encoding.TextUnmarshaler.
export function (mutable nu: &NullUUID).unmarshal_text(data: [byte]) -> Error {
    let (id, err) = parse_bytes(data)
    if err != nil {
        nu.valid = false
        return err
    }
    nu.uuid = id
    nu.valid = true
    return nil
}

// MarshalJSON implements json.Marshaler.
export function (nu: NullUUID).marshal_json() -> ([byte], Error) {
    if nu.valid {
        return json::marshal(nu.uuid)
    }
    return (json_null, nil)
}

// UnmarshalJSON implements json.Unmarshaler.
export function (mutable nu: &NullUUID).unmarshal_json(data: [byte]) -> Error {
    if bytes::equal(data, json_null) {
        *nu = NullUUID {}
        return nil
    }
    let err = json::unmarshal(data, &nu.uuid)
    nu.valid = err == nil
    return err
}
