// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module externalaccount

import bytes
import encoding.json
import errors
import fmt
import io
import os

struct FileCredentialSource {
    export file: string `json:"File" xml:"File,xdefault"`,
    export format: Format `json:"Format" xml:"Format,xdefault"`,
}

function (cs: FileCredentialSource).credential_source_type() -> string {
    return "file"
}

function (cs: FileCredentialSource).subject_token_1() -> (string, Error) {
    let (token_file, mutable err) = os::open(cs.file)
    if err != nil {
        return ("", fmt::errorf("oauth2/google/externalaccount: failed to open credential file %q", cs.file))
    }
    defer token_file.close()
    let (mutable token_bytes, _tmp) = io::read_all(io::limit_reader(token_file, 1 << 20))
    err = _tmp
    if err != nil {
        return ("", fmt::errorf("oauth2/google/externalaccount: failed to read credential file: %v", err))
    }
    token_bytes = bytes::trim_space(token_bytes)
    when cs.format.type is {
        "json" => {
            let json_data = ({string: any})::new()
            err = json::unmarshal(token_bytes, &json_data)
            if err != nil {
                return ("", fmt::errorf("oauth2/google/externalaccount: failed to unmarshal subject token file: %v", err))
            }
            let (val, mutable ok) = json_data[cs.format.subject_token_field_name]
            if not ok {
                return ("", errors::new("oauth2/google/externalaccount: provided subject_token_field_name not found in credentials"))
            }
            let (token, _tmp_1) = try_as<string>(val)
            ok = _tmp_1
            if not ok {
                return ("", errors::new("oauth2/google/externalaccount: improperly formatted subject token"))
            }
            return (token, nil)
        }
        "text" => {
            return ((token_bytes as string), nil)
        }
        "" => {
            return ((token_bytes as string), nil)
        }
        _ => {
            return ("", errors::new("oauth2/google/externalaccount: invalid credential_source file format type"))
        }
    }
}
