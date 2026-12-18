module oauth2

import context
import encoding.json
import errors
import fmt
import io
import math
import mime
import net.http
import net.url
import strings
import time
import "golang.org/x/oauth2/internal"

// https://datatracker.ietf.org/doc/html/rfc8628#section-3.5
const ERR_AUTHORIZATION_PENDING = "authorization_pending"
const ERR_SLOW_DOWN = "slow_down"
const ERR_ACCESS_DENIED = "access_denied"
const ERR_EXPIRED_TOKEN = "expired_token"

// DeviceAuthResponse describes a successful RFC 8628 Device Authorization Response
// https://datatracker.ietf.org/doc/html/rfc8628#section-3.2
export struct DeviceAuthResponse {
    export device_code: string `json:"device_code" xml:"DeviceCode,xdefault"`,
    export user_code: string `json:"user_code" xml:"UserCode,xdefault"`,
    export verification_uri: string `json:"verification_uri" xml:"VerificationURI,xdefault"`,
    export verification_uri_complete: string `json:"verification_uri_complete,omitempty" xml:"VerificationURIComplete,xdefault"`,
    export expiry: time::Time `json:"expires_in,omitempty" xml:"Expiry,xdefault"`,
    export interval: int64 `json:"interval,omitempty" xml:"Interval,xdefault"`,
}

export function (d: DeviceAuthResponse).marshal_json() -> ([byte], Error) {
    type Alias = DeviceAuthResponse
    let mutable expires_in: int64 = 0
    if not d.expiry.is_zero() {
        expires_in = (time::until(d.expiry).seconds() as int64)
    }
    return json::marshal(&struct { export expires_in: int64 `json:"expires_in,omitempty" xml:"ExpiresIn,xdefault"`, export &Alias } { expires_in: expires_in, Alias: ((&d) as (&Alias)) })
}

export function (mutable c: &DeviceAuthResponse).unmarshal_json(data: [byte]) -> Error {
    type Alias = DeviceAuthResponse
    let aux = &struct { export expires_in: int64 `json:"expires_in" xml:"ExpiresIn,xdefault"`, export verification_url: string `json:"verification_url" xml:"VerificationURL,xdefault"`, export &Alias } { Alias: (c as (&Alias)) }
    {
        let err = json::unmarshal(data, &aux)
        if err != nil {
            return err
        }
    }
    if aux.expires_in != 0 {
        c.expiry = time::now().utc().add(time::SECOND * (aux.expires_in as time::Duration))
    }
    if c.verification_uri == "" {
        c.verification_uri = aux.verification_url
    }
    return nil
}

// DeviceAuth returns a device auth struct which contains a device code
// and authorization information provided for users to enter on another device.
export function (c: &Config).device_auth(ctx: context::Context, opts: [AuthCodeOption]...) -> (&DeviceAuthResponse, Error) {
    let v = url::Values { "client_id": ([string]) { c.client_id } }
    if c.scopes.length() > 0 {
        v.set("scope", strings::join(c.scopes, " "))
    }
    for opt in opts {
        opt.set_value(v)
    }
    return retrieve_device_auth(ctx, c, v)
}

function retrieve_device_auth(ctx: context::Context, c: &Config, v: url::Values) -> (&DeviceAuthResponse, Error) {
    if c.endpoint.device_auth_url == "" {
        return (nil, errors::new("endpoint missing DeviceAuthURL"))
    }
    let (req, mutable err) = http::new_request("POST", c.endpoint.device_auth_url, strings::new_reader(v.encode()))
    if err != nil {
        return (nil, err)
    }
    req.header.set("Content-Type", "application/x-www-form-urlencoded")
    req.header.set("Accept", "application/json")
    let t = time::now()
    let (r, _tmp) = internal::context_client(ctx).do(req)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    let (body, _tmp_1) = io::read_all(io::limit_reader(r.body, 1 << 20))
    err = _tmp_1
    if err != nil {
        return (nil, fmt::errorf("oauth2: cannot auth device: %v", err))
    }
    {
        let code = r.status_code
        if (code < 200) or (code > 299) {
            let mutable retrieve_error = &RetrieveError { response: r, body: body }
            let (content, _, _) = mime::parse_media_type(r.header.get("Content-Type"))
            when content is {
                "application/x-www-form-urlencoded" | "text/plain" => {
                    let (vals, mutable err_1) = url::parse_query((body as string))
                    if err_1 != nil {
                        return (nil, retrieve_error)
                    }
                    retrieve_error.error_code = vals.get("error")
                    retrieve_error.error_description = vals.get("error_description")
                    retrieve_error.error_uri = vals.get("error_uri")
                }
                _ => {
                    let tj: struct { export error_code: string `json:"error" xml:"ErrorCode,xdefault"`, export error_description: string `json:"error_description" xml:"ErrorDescription,xdefault"`, export error_uri: string `json:"error_uri" xml:"ErrorURI,xdefault"` } = struct { export error_code: string `json:"error" xml:"ErrorCode,xdefault"`, export error_description: string `json:"error_description" xml:"ErrorDescription,xdefault"`, export error_uri: string `json:"error_uri" xml:"ErrorURI,xdefault"` } {}
                    if json::unmarshal(body, &tj) != nil {
                        return (nil, retrieve_error)
                    }
                    retrieve_error.error_code = tj.error_code
                    retrieve_error.error_description = tj.error_description
                    retrieve_error.error_uri = tj.error_uri
                }
            }
            return (nil, retrieve_error)
        }
    }
    let mutable da = &DeviceAuthResponse {}
    err = json::unmarshal(body, &da)
    if err != nil {
        return (nil, fmt::errorf("unmarshal %s", err))
    }
    if not da.expiry.is_zero() {
        da.expiry = da.expiry.add(-time::since(t))
    }
    return (da, nil)
}

// DeviceAccessToken polls the server to exchange a device code for a token.
export function (c: &Config).device_access_token(mutable ctx: context::Context, da: &DeviceAuthResponse, opts: [AuthCodeOption]...) -> (&Token, Error) {
    if not da.expiry.is_zero() {
        let mutable cancel: context::CancelFunc = nil
        (ctx, cancel) = context::with_deadline(ctx, da.expiry)
        defer cancel()
    }
    let v = url::Values { "client_id": ([string]) { c.client_id }, "grant_type": ([string]) { "urn:ietf:params:oauth:grant-type:device_code" }, "device_code": ([string]) { da.device_code } }
    if c.scopes.length() > 0 {
        v.set("scope", strings::join(c.scopes, " "))
    }
    for opt in opts {
        opt.set_value(v)
    }
    let mutable interval = da.interval
    if (interval <= 0) or (interval > (math::MAX_INT64 / (time::SECOND as int64))) {
        interval = 5
    }
    let ticker = time::new_ticker((interval as time::Duration) * time::SECOND)
    defer ticker.stop()
    loop {
        wait race {
            ctx.done().receive() => {
                return (nil, ctx.err())
            }
            ticker.c.receive() => {
                let (tok, err) = retrieve_token(ctx, c, v)
                if err == nil {
                    return (tok, nil)
                }
                let (e, ok) = try_as<&RetrieveError>(err)
                if not ok {
                    return (nil, err)
                }
                when e.error_code is {
                    ERR_SLOW_DOWN => {
                        interval += 5
                        ticker.reset((interval as time::Duration) * time::SECOND)
                    }
                    ERR_AUTHORIZATION_PENDING => {
                    }
                    ERR_ACCESS_DENIED | ERR_EXPIRED_TOKEN => {
                        {
                            return (tok, err)
                        }
                    }
                    _ => {
                        return (tok, err)
                    }
                }
            }
        }
    }
}
