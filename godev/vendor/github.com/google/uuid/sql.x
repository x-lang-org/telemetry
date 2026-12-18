// Copyright 2016 Google Inc.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module uuid

import database.sql.driver
import fmt

// Scan implements sql.Scanner so UUIDs can be read from databases transparently.
// Currently, database types that map to string and []byte are supported. Please
// consult database-specific driver documentation for matching types.
export function (uuid: &UUID).scan(src: any) -> Error {
    when src is {
        nil => {
            return nil
        }
        string as src_1 => {
            if src_1 == "" {
                return nil
            }
            let (u, err) = parse(src_1)
            if err != nil {
                return fmt::errorf("Scan: %v", err)
            }
            *uuid = u
        }
        [byte] as src_1 => {
            if src_1.length() == 0 {
                return nil
            }
            if src_1.length() != 16 {
                return uuid.scan((src_1 as string))
            }
            (*uuid)[..].copy_from(src_1)
        }
        _ => {
            let src_1 = src
            return fmt::errorf("Scan: unable to scan type %T into UUID", src_1)
        }
    }
    return nil
}

// Value implements sql.Valuer so that UUIDs can be written to databases
// transparently. Currently, UUIDs map to strings. Please consult
// database-specific driver documentation for matching types.
export function (uuid: UUID).value() -> (driver::Value, Error) {
    return (uuid.string(), nil)
}
