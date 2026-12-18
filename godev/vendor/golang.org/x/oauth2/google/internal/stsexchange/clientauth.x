// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module stsexchange

import encoding.base64
import net.http
import net.url
import "golang.org/x/oauth2"

// ClientAuthentication represents an OAuth client ID and secret and the mechanism for passing these credentials as stated in rfc6749#2.3.1.
export struct ClientAuthentication {
    export auth_style: oauth2::AuthStyle `json:"AuthStyle" xml:"AuthStyle,xdefault"`,
    export client_id: string `json:"ClientID" xml:"ClientID,xdefault"`,
    export client_secret: string `json:"ClientSecret" xml:"ClientSecret,xdefault"`,
}

// InjectAuthentication is used to add authentication to a Secure Token Service exchange
// request.  It modifies either the passed url.Values or http.Header depending on the desired
// authentication format.
export function (c: &ClientAuthentication).inject_authentication(values: url::Values, headers: http::Header) {
    if (c.client_id == "") or (c.client_secret == "") or (values == nil) or (headers == nil) {
        return
    }
    when c.auth_style is {
        oauth2::AUTH_STYLE_IN_HEADER => {
            let plain_header = c.client_id + ":" + c.client_secret
            headers.add("Authorization", "Basic " + base64::std_encoding.encode_to_string((plain_header as [byte])))
        }
        oauth2::AUTH_STYLE_IN_PARAMS => {
            values.set("client_id", c.client_id)
            values.set("client_secret", c.client_secret)
        }
        oauth2::AUTH_STYLE_AUTO_DETECT => {
            values.set("client_id", c.client_id)
            values.set("client_secret", c.client_secret)
        }
        _ => {
            values.set("client_id", c.client_id)
            values.set("client_secret", c.client_secret)
        }
    }
}
