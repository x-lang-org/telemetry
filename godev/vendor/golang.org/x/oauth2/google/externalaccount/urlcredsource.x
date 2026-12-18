// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module externalaccount

import context
import encoding.json
import errors
import fmt
import io
import net.http
import "golang.org/x/oauth2"

struct UrlCredentialSource {
    export url: string `json:"URL" xml:"URL,xdefault"`,
    export headers: {string: string} `json:"Headers" xml:"Headers,xdefault"`,
    export format: Format `json:"Format" xml:"Format,xdefault"`,
    ctx: context::Context,
}

function (cs: UrlCredentialSource).credential_source_type() -> string {
    return "url"
}

function (cs: UrlCredentialSource).subject_token_1() -> (string, Error) {
    let client = oauth2::new_client(cs.ctx, nil)
    let (mutable req, mutable err) = http::new_request("GET", cs.url, nil)
    if err != nil {
        return ("", fmt::errorf("oauth2/google/externalaccount: HTTP request for URL-sourced credential failed: %v", err))
    }
    req = req.with_context(cs.ctx)
    for (key, val) in cs.headers {
        req.header.add(key, val)
    }
    let (resp, _tmp) = client.do(req)
    err = _tmp
    if err != nil {
        return ("", fmt::errorf("oauth2/google/externalaccount: invalid response when retrieving subject token: %v", err))
    }
    defer resp.body.close()
    let (resp_body, _tmp_1) = io::read_all(io::limit_reader(resp.body, 1 << 20))
    err = _tmp_1
    if err != nil {
        return ("", fmt::errorf("oauth2/google/externalaccount: invalid body in subject token URL query: %v", err))
    }
    {
        let c = resp.status_code
        if (c < 200) or (c > 299) {
            return ("", fmt::errorf("oauth2/google/externalaccount: status code %d: %s", c, resp_body))
        }
    }
    when cs.format.type is {
        "json" => {
            let json_data = ({string: any})::new()
            err = json::unmarshal(resp_body, &json_data)
            if err != nil {
                return ("", fmt::errorf("oauth2/google/externalaccount: failed to unmarshal subject token file: %v", err))
            }
            let (val_1, mutable ok) = json_data[cs.format.subject_token_field_name]
            if not ok {
                return ("", errors::new("oauth2/google/externalaccount: provided subject_token_field_name not found in credentials"))
            }
            let (token, _tmp_2) = try_as<string>(val_1)
            ok = _tmp_2
            if not ok {
                return ("", errors::new("oauth2/google/externalaccount: improperly formatted subject token"))
            }
            return (token, nil)
        }
        "text" => {
            return ((resp_body as string), nil)
        }
        "" => {
            return ((resp_body as string), nil)
        }
        _ => {
            return ("", errors::new("oauth2/google/externalaccount: invalid credential_source file format type"))
        }
    }
}
