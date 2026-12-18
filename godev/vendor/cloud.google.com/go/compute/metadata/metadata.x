// Copyright 2014 Google LLC
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

// Package metadata provides access to Google Compute Engine (GCE)
// metadata and API service accounts.
//
// This package is a wrapper around the GCE metadata service,
// as documented at https://cloud.google.com/compute/docs/metadata/overview.

module metadata

import context
import encoding.json
import errors
import fmt
import io
import log.slog
import net
import net.http
import net.url
import os
import strings
import sync
import time

// metadataIP is the documented metadata server IP address.
const METADATA_IP = "169.254.169.254"
// metadataHostEnv is the environment variable specifying the
// GCE metadata hostname.  If empty, the default value of
// metadataIP ("169.254.169.254") is used instead.
// This is variable name is not defined by any spec, as far as
// I know; it was made up for the Go package.
const METADATA_HOST_ENV = "GCE_METADATA_HOST"
const USER_AGENT = "gcloud-golang/0.1"

struct CachedValue {
    k: string,
    trim: boolean,
    mu: sync::Mutex,
    v: string,
}

let proj_id = &CachedValue { k: "project/project-id", trim: true }
let proj_num = &CachedValue { k: "project/numeric-project-id", trim: true }
let inst_id = &CachedValue { k: "instance/id", trim: true }

let default_client = &Client { hc: new_default_http_client(true), sub_client: new_default_http_client(false), logger: slog::new(NoOpHandler {}) }

function new_default_http_client(enable_timeouts: boolean) -> &http::Client {
    let mutable transport = &http::Transport { dial: (&net::Dialer { timeout: 2 * time::SECOND, keep_alive: 30 * time::SECOND }).dial }
    let mutable c = &http::Client { transport: transport }
    if enable_timeouts {
        transport.idle_conn_timeout = 60 * time::SECOND
        c.timeout = 5 * time::SECOND
    }
    return c
}

// NotDefinedError is returned when requested metadata is not defined.
//
// The underlying string is the suffix after "/computeMetadata/v1/".
//
// This error is not returned if the value is defined to be the empty
// string.
export type NotDefinedError = string

export function (suffix: NotDefinedError).error() -> string {
    return fmt::sprintf("metadata: GCE metadata %q not defined", (suffix as string))
}

function (mutable c: &CachedValue).get_1(ctx: context::Context, cl: &Client) -> (string, Error) {
    let mutable v: string = ""
    let mutable err: Error = nil
    function() {
        defer c.mu.unlock()
        c.mu.lock()
        if c.v != "" {
            (v, err) = (c.v, nil)
            return
        }
        if c.trim {
            (v, err) = cl.get_trimmed(ctx, c.k)
        } else {
            (v, err) = cl.get_with_context(ctx, c.k)
        }
        if err == nil {
            c.v = v
        }
        return
    }()
    return (v, err)
}

let mutable on_gce_once: sync::Once
let mutable on_gce_1: boolean

// OnGCE reports whether this process is running on Google Compute Platforms.
// NOTE: True returned from `OnGCE` does not guarantee that the metadata server
// is accessible from this process and have all the metadata defined.
export function on_gce() -> boolean {
    return on_gce_with_context(context::background())
}

// OnGCEWithContext reports whether this process is running on Google Compute Platforms.
// This function's return value is memoized for better performance.
// NOTE: True returned from `OnGCEWithContext` does not guarantee that the metadata server
// is accessible from this process and have all the metadata defined.
export function on_gce_with_context(ctx: context::Context) -> boolean {
    on_gce_once.do(function() {
        on_gce_1 = default_client.on_gce_with_context(ctx)
    })
    return on_gce_1
}

// Subscribe calls Client.SubscribeWithContext on the default client.
//
// Deprecated: Please use the context aware variant [SubscribeWithContext].
export function subscribe(suffix: string, fn: (v: string, ok: boolean) -> Error) -> Error {
    return default_client.subscribe_with_context(context::background(), suffix, function(ctx: context::Context, v: string, ok: boolean) -> Error {
        return fn(v, ok)
    })
}

// SubscribeWithContext calls Client.SubscribeWithContext on the default client.
export function subscribe_with_context(ctx: context::Context, suffix: string, fn: (ctx: context::Context, v: string, ok: boolean) -> Error) -> Error {
    return default_client.subscribe_with_context(ctx, suffix, fn)
}

// Get calls Client.GetWithContext on the default client.
//
// Deprecated: Please use the context aware variant [GetWithContext].
export function get(suffix: string) -> (string, Error) {
    return default_client.get_with_context(context::background(), suffix)
}

// GetWithContext calls Client.GetWithContext on the default client.
export function get_with_context(ctx: context::Context, suffix: string) -> (string, Error) {
    return default_client.get_with_context(ctx, suffix)
}

// ProjectID returns the current instance's project ID string.
//
// Deprecated: Please use the context aware variant [ProjectIDWithContext].
export function project_id() -> (string, Error) {
    return default_client.project_id_with_context(context::background())
}

// ProjectIDWithContext returns the current instance's project ID string.
export function project_id_with_context(ctx: context::Context) -> (string, Error) {
    return default_client.project_id_with_context(ctx)
}

// NumericProjectID returns the current instance's numeric project ID.
//
// Deprecated: Please use the context aware variant [NumericProjectIDWithContext].
export function numeric_project_id() -> (string, Error) {
    return default_client.numeric_project_id_with_context(context::background())
}

// NumericProjectIDWithContext returns the current instance's numeric project ID.
export function numeric_project_id_with_context(ctx: context::Context) -> (string, Error) {
    return default_client.numeric_project_id_with_context(ctx)
}

// InternalIP returns the instance's primary internal IP address.
//
// Deprecated: Please use the context aware variant [InternalIPWithContext].
export function internal_ip() -> (string, Error) {
    return default_client.internal_ip_with_context(context::background())
}

// InternalIPWithContext returns the instance's primary internal IP address.
export function internal_ip_with_context(ctx: context::Context) -> (string, Error) {
    return default_client.internal_ip_with_context(ctx)
}

// ExternalIP returns the instance's primary external (public) IP address.
//
// Deprecated: Please use the context aware variant [ExternalIPWithContext].
export function external_ip() -> (string, Error) {
    return default_client.external_ip_with_context(context::background())
}

// ExternalIPWithContext returns the instance's primary external (public) IP address.
export function external_ip_with_context(ctx: context::Context) -> (string, Error) {
    return default_client.external_ip_with_context(ctx)
}

// Email calls Client.EmailWithContext on the default client.
//
// Deprecated: Please use the context aware variant [EmailWithContext].
export function email(service_account: string) -> (string, Error) {
    return default_client.email_with_context(context::background(), service_account)
}

// EmailWithContext calls Client.EmailWithContext on the default client.
export function email_with_context(ctx: context::Context, service_account: string) -> (string, Error) {
    return default_client.email_with_context(ctx, service_account)
}

// Hostname returns the instance's hostname. This will be of the form
// "<instanceID>.c.<projID>.internal".
//
// Deprecated: Please use the context aware variant [HostnameWithContext].
export function hostname() -> (string, Error) {
    return default_client.hostname_with_context(context::background())
}

// HostnameWithContext returns the instance's hostname. This will be of the form
// "<instanceID>.c.<projID>.internal".
export function hostname_with_context(ctx: context::Context) -> (string, Error) {
    return default_client.hostname_with_context(ctx)
}

// InstanceTags returns the list of user-defined instance tags,
// assigned when initially creating a GCE instance.
//
// Deprecated: Please use the context aware variant [InstanceTagsWithContext].
export function instance_tags() -> ([string], Error) {
    return default_client.instance_tags_with_context(context::background())
}

// InstanceTagsWithContext returns the list of user-defined instance tags,
// assigned when initially creating a GCE instance.
export function instance_tags_with_context(ctx: context::Context) -> ([string], Error) {
    return default_client.instance_tags_with_context(ctx)
}

// InstanceID returns the current VM's numeric instance ID.
//
// Deprecated: Please use the context aware variant [InstanceIDWithContext].
export function instance_id() -> (string, Error) {
    return default_client.instance_id_with_context(context::background())
}

// InstanceIDWithContext returns the current VM's numeric instance ID.
export function instance_id_with_context(ctx: context::Context) -> (string, Error) {
    return default_client.instance_id_with_context(ctx)
}

// InstanceName returns the current VM's instance ID string.
//
// Deprecated: Please use the context aware variant [InstanceNameWithContext].
export function instance_name() -> (string, Error) {
    return default_client.instance_name_with_context(context::background())
}

// InstanceNameWithContext returns the current VM's instance ID string.
export function instance_name_with_context(ctx: context::Context) -> (string, Error) {
    return default_client.instance_name_with_context(ctx)
}

// Zone returns the current VM's zone, such as "us-central1-b".
//
// Deprecated: Please use the context aware variant [ZoneWithContext].
export function zone() -> (string, Error) {
    return default_client.zone_with_context(context::background())
}

// ZoneWithContext returns the current VM's zone, such as "us-central1-b".
export function zone_with_context(ctx: context::Context) -> (string, Error) {
    return default_client.zone_with_context(ctx)
}

// InstanceAttributes calls Client.InstanceAttributesWithContext on the default client.
//
// Deprecated: Please use the context aware variant [InstanceAttributesWithContext.
export function instance_attributes() -> ([string], Error) {
    return default_client.instance_attributes_with_context(context::background())
}

// InstanceAttributesWithContext calls Client.ProjectAttributesWithContext on the default client.
export function instance_attributes_with_context(ctx: context::Context) -> ([string], Error) {
    return default_client.instance_attributes_with_context(ctx)
}

// ProjectAttributes calls Client.ProjectAttributesWithContext on the default client.
//
// Deprecated: Please use the context aware variant [ProjectAttributesWithContext].
export function project_attributes() -> ([string], Error) {
    return default_client.project_attributes_with_context(context::background())
}

// ProjectAttributesWithContext calls Client.ProjectAttributesWithContext on the default client.
export function project_attributes_with_context(ctx: context::Context) -> ([string], Error) {
    return default_client.project_attributes_with_context(ctx)
}

// InstanceAttributeValue calls Client.InstanceAttributeValueWithContext on the default client.
//
// Deprecated: Please use the context aware variant [InstanceAttributeValueWithContext].
export function instance_attribute_value(attr: string) -> (string, Error) {
    return default_client.instance_attribute_value_with_context(context::background(), attr)
}

// InstanceAttributeValueWithContext calls Client.InstanceAttributeValueWithContext on the default client.
export function instance_attribute_value_with_context(ctx: context::Context, attr: string) -> (string, Error) {
    return default_client.instance_attribute_value_with_context(ctx, attr)
}

// ProjectAttributeValue calls Client.ProjectAttributeValueWithContext on the default client.
//
// Deprecated: Please use the context aware variant [ProjectAttributeValueWithContext].
export function project_attribute_value(attr: string) -> (string, Error) {
    return default_client.project_attribute_value_with_context(context::background(), attr)
}

// ProjectAttributeValueWithContext calls Client.ProjectAttributeValueWithContext on the default client.
export function project_attribute_value_with_context(ctx: context::Context, attr: string) -> (string, Error) {
    return default_client.project_attribute_value_with_context(ctx, attr)
}

// Scopes calls Client.ScopesWithContext on the default client.
//
// Deprecated: Please use the context aware variant [ScopesWithContext].
export function scopes(service_account: string) -> ([string], Error) {
    return default_client.scopes_with_context(context::background(), service_account)
}

// ScopesWithContext calls Client.ScopesWithContext on the default client.
export function scopes_with_context(ctx: context::Context, service_account: string) -> ([string], Error) {
    return default_client.scopes_with_context(ctx, service_account)
}

function strs_contains(ss: [string], s: string) -> boolean {
    for v in ss {
        if v == s {
            return true
        }
    }
    return false
}

// A Client provides metadata.
export struct Client {
    hc: &http::Client,
    sub_client: &http::Client,
    logger: &slog::Logger,
}

// Options for configuring a [Client].
export struct Options {
    export client: &http::Client `json:"Client" xml:"Client,xdefault"`,
    export logger: &slog::Logger `json:"Logger" xml:"Logger,xdefault"`,
    export use_default_client: boolean `json:"UseDefaultClient" xml:"UseDefaultClient,xdefault"`,
}

// NewClient returns a Client that can be used to fetch metadata.
// Returns the client that uses the specified http.Client for HTTP requests.
// If nil is specified, returns the default internal Client that is
// also used in functions such as GetWithContext. This is useful for sharing
// a single TCP connection pool across requests.
export function new_client(c: &http::Client) -> &Client {
    if c == nil {
        return default_client
    }
    return &Client { hc: c, sub_client: c, logger: slog::new(NoOpHandler {}) }
}

// NewWithOptions returns a Client that is configured with the provided Options.
export function new_with_options(opts: &Options) -> &Client {
    if opts == nil {
        return default_client
    }
    if opts.use_default_client {
        let mutable logger = opts.logger
        if logger == nil {
            logger = slog::new(NoOpHandler {})
        }
        return &Client { hc: default_client.hc, sub_client: default_client.sub_client, logger: logger }
    }
    let mutable client = opts.client
    let mutable sub_client = opts.client
    if client == nil {
        client = new_default_http_client(true)
        sub_client = new_default_http_client(false)
    }
    let mutable logger_1 = opts.logger
    if logger_1 == nil {
        logger_1 = slog::new(NoOpHandler {})
    }
    return &Client { hc: client, sub_client: sub_client, logger: logger_1 }
}

// NOTE: metadataRequestStrategy is assigned to a variable for test stubbing purposes.
let metadata_request_strategy = function(ctx: context::Context, http_client: &http::Client, mutable resc: Channel<boolean>) {
    let (req, _) = http::new_request("GET", "http://" + METADATA_IP, nil)
    req.header.set("User-Agent", USER_AGENT)
    let (res, err) = http_client.do(req.with_context(ctx))
    if err != nil {
        resc.send(false)
        return
    }
    defer res.body.close()
    resc.send(res.header.get("Metadata-Flavor") == "Google")
}

// NOTE: dnsRequestStrategy is assigned to a variable for test stubbing purposes.
let dns_request_strategy = function(ctx_1: context::Context, mutable resc_1: Channel<boolean>) {
    let resolver = &net::Resolver {}
    let (addrs, err_1) = resolver.lookup_host(ctx_1, "metadata.google.internal.")
    if (err_1 != nil) or (addrs.length() == 0) {
        resc_1.send(false)
        return
    }
    resc_1.send(strs_contains(addrs, METADATA_IP))
}

// OnGCEWithContext reports whether this process is running on Google Compute Platforms.
// NOTE: True returned from `OnGCEWithContext` does not guarantee that the metadata server
// is accessible from this process and have all the metadata defined.
export function (c: &Client).on_gce_with_context(mutable ctx: context::Context) -> boolean {
    if os::getenv(METADATA_HOST_ENV) != "" {
        return true
    }
    let (_tmp, cancel) = context::with_cancel(ctx)
    ctx = _tmp
    defer cancel()
    let resc = Channel<boolean>::new(2)
    concurrently { metadata_request_strategy(ctx, c.hc, resc) }
    concurrently { dns_request_strategy(ctx, resc) }
    let try_harder = system_info_suggests_gce()
    if try_harder {
        let mutable res = resc.receive()
        if res {
            return true
        }
        let (wait_context, cancel_wait) = context::with_timeout(ctx, 5 * time::SECOND)
        defer cancel_wait()
        wait race {
            res = resc.receive() => {
                return res
            }
            wait_context.done().receive() => {
                return false
            }
        }
    }
    return resc.receive()
}

// getETag returns a value from the metadata service as well as the associated ETag.
// This func is otherwise equivalent to Get.
function (c: &Client).get_e_tag(ctx: context::Context, suffix: string) -> (string, string, Error) {
    return c.get_e_tag_with_sub_client(ctx, suffix, false)
}

function (c: &Client).get_e_tag_with_sub_client(ctx: context::Context, mutable suffix: string, enable_sub_client: boolean) -> (string, string, Error) {
    let mutable err: Error = nil
    _ = err
    let mutable host = os::getenv(METADATA_HOST_ENV)
    if host == "" {
        host = METADATA_IP
    }
    suffix = strings::trim_left(suffix, "/")
    let u = "http://" + host + "/computeMetadata/v1/" + suffix
    let (req, _tmp) = http::new_request_with_context(ctx, "GET", u, nil)
    err = _tmp
    if err != nil {
        return ("", "", err)
    }
    req.header.set("Metadata-Flavor", "Google")
    req.header.set("User-Agent", USER_AGENT)
    let mutable res: &http::Response = nil
    let mutable req_err: Error = nil
    let mutable body: [byte] = nil
    let retryer = new_retryer()
    let mutable hc = c.hc
    if enable_sub_client {
        hc = c.sub_client
    }
    loop {
        c.logger.debug_context(ctx, "metadata request", "request", http_request(req, nil))
        (res, req_err) = hc.do(req)
        let mutable code: integer = 0
        if res != nil {
            code = res.status_code
            (body, err) = io::read_all(res.body)
            if err != nil {
                res.body.close()
                return ("", "", err)
            }
            c.logger.debug_context(ctx, "metadata response", "response", http_response(res, body))
            res.body.close()
        }
        {
            let (delay, should_retry_1) = retryer.retry(code, req_err)
            if should_retry_1 {
                if (res != nil) and (res.body != nil) {
                    res.body.close()
                }
                {
                    let mutable err_1 = sleep(ctx, delay)
                    if err_1 != nil {
                        return ("", "", err_1)
                    }
                }
                continue
            }
        }
        break
    }
    if req_err != nil {
        return ("", "", req_err)
    }
    if res.status_code == http::STATUS_NOT_FOUND {
        return ("", "", (suffix as NotDefinedError))
    }
    if res.status_code != 200 {
        return ("", "", &ErrorValue { code: res.status_code, message: (body as string) })
    }
    return ((body as string), res.header.get("Etag"), nil)
}

// Get returns a value from the metadata service.
// The suffix is appended to "http://${GCE_METADATA_HOST}/computeMetadata/v1/".
//
// If the GCE_METADATA_HOST environment variable is not defined, a default of
// 169.254.169.254 will be used instead.
//
// If the requested metadata is not defined, the returned error will
// be of type NotDefinedError.
//
// Deprecated: Please use the context aware variant [Client.GetWithContext].
export function (c: &Client).get(suffix: string) -> (string, Error) {
    return c.get_with_context(context::background(), suffix)
}

// GetWithContext returns a value from the metadata service.
// The suffix is appended to "http://${GCE_METADATA_HOST}/computeMetadata/v1/".
//
// If the GCE_METADATA_HOST environment variable is not defined, a default of
// 169.254.169.254 will be used instead.
//
// If the requested metadata is not defined, the returned error will
// be of type NotDefinedError.
//
// NOTE: Without an extra deadline in the context this call can take in the
// worst case, with internal backoff retries, up to 15 seconds (e.g. when server
// is responding slowly). Pass context with additional timeouts when needed.
export function (c: &Client).get_with_context(ctx: context::Context, suffix: string) -> (string, Error) {
    let (val, _, err) = c.get_e_tag(ctx, suffix)
    return (val, err)
}

function (c: &Client).get_trimmed(ctx: context::Context, suffix: string) -> (string, Error) {
    let mutable s: string = ""
    _ = s
    let mutable err: Error = nil
    _ = err
    (s, err) = c.get_with_context(ctx, suffix)
    s = strings::trim_space(s)
    return (s, err)
}

function (c: &Client).lines(ctx: context::Context, suffix: string) -> ([string], Error) {
    let (j, err) = c.get_with_context(ctx, suffix)
    if err != nil {
        return (nil, err)
    }
    let mutable s = strings::split(strings::trim_space(j), "\n")
    for i in 0..<s.length() {
        s[i] = strings::trim_space(s[i])
    }
    return (s, nil)
}

// ProjectID returns the current instance's project ID string.
//
// Deprecated: Please use the context aware variant [Client.ProjectIDWithContext].
export function (c: &Client).project_id() -> (string, Error) {
    return c.project_id_with_context(context::background())
}

// ProjectIDWithContext returns the current instance's project ID string.
export function (c: &Client).project_id_with_context(ctx: context::Context) -> (string, Error) {
    return proj_id.get_1(ctx, c)
}

// NumericProjectID returns the current instance's numeric project ID.
//
// Deprecated: Please use the context aware variant [Client.NumericProjectIDWithContext].
export function (c: &Client).numeric_project_id() -> (string, Error) {
    return c.numeric_project_id_with_context(context::background())
}

// NumericProjectIDWithContext returns the current instance's numeric project ID.
export function (c: &Client).numeric_project_id_with_context(ctx: context::Context) -> (string, Error) {
    return proj_num.get_1(ctx, c)
}

// InstanceID returns the current VM's numeric instance ID.
//
// Deprecated: Please use the context aware variant [Client.InstanceIDWithContext].
export function (c: &Client).instance_id() -> (string, Error) {
    return c.instance_id_with_context(context::background())
}

// InstanceIDWithContext returns the current VM's numeric instance ID.
export function (c: &Client).instance_id_with_context(ctx: context::Context) -> (string, Error) {
    return inst_id.get_1(ctx, c)
}

// InternalIP returns the instance's primary internal IP address.
//
// Deprecated: Please use the context aware variant [Client.InternalIPWithContext].
export function (c: &Client).internal_ip() -> (string, Error) {
    return c.internal_ip_with_context(context::background())
}

// InternalIPWithContext returns the instance's primary internal IP address.
export function (c: &Client).internal_ip_with_context(ctx: context::Context) -> (string, Error) {
    return c.get_trimmed(ctx, "instance/network-interfaces/0/ip")
}

// Email returns the email address associated with the service account.
//
// Deprecated: Please use the context aware variant [Client.EmailWithContext].
export function (c: &Client).email(service_account: string) -> (string, Error) {
    return c.email_with_context(context::background(), service_account)
}

// EmailWithContext returns the email address associated with the service account.
// The serviceAccount parameter default value (empty string or "default" value)
// will use the instance's main account.
export function (c: &Client).email_with_context(ctx: context::Context, mutable service_account: string) -> (string, Error) {
    if service_account == "" {
        service_account = "default"
    }
    return c.get_trimmed(ctx, "instance/service-accounts/" + service_account + "/email")
}

// ExternalIP returns the instance's primary external (public) IP address.
//
// Deprecated: Please use the context aware variant [Client.ExternalIPWithContext].
export function (c: &Client).external_ip() -> (string, Error) {
    return c.external_ip_with_context(context::background())
}

// ExternalIPWithContext returns the instance's primary external (public) IP address.
export function (c: &Client).external_ip_with_context(ctx: context::Context) -> (string, Error) {
    return c.get_trimmed(ctx, "instance/network-interfaces/0/access-configs/0/external-ip")
}

// Hostname returns the instance's hostname. This will be of the form
// "<instanceID>.c.<projID>.internal".
//
// Deprecated: Please use the context aware variant [Client.HostnameWithContext].
export function (c: &Client).hostname() -> (string, Error) {
    return c.hostname_with_context(context::background())
}

// HostnameWithContext returns the instance's hostname. This will be of the form
// "<instanceID>.c.<projID>.internal".
export function (c: &Client).hostname_with_context(ctx: context::Context) -> (string, Error) {
    return c.get_trimmed(ctx, "instance/hostname")
}

// InstanceTags returns the list of user-defined instance tags.
//
// Deprecated: Please use the context aware variant [Client.InstanceTagsWithContext].
export function (c: &Client).instance_tags() -> ([string], Error) {
    return c.instance_tags_with_context(context::background())
}

// InstanceTagsWithContext returns the list of user-defined instance tags,
// assigned when initially creating a GCE instance.
export function (c: &Client).instance_tags_with_context(ctx: context::Context) -> ([string], Error) {
    let s: [string] = nil
    let (j, err) = c.get_with_context(ctx, "instance/tags")
    if err != nil {
        return (nil, err)
    }
    {
        let err_1 = json::new_decoder(strings::new_reader(j)).decode(&s)
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    return (s, nil)
}

// InstanceName returns the current VM's instance ID string.
//
// Deprecated: Please use the context aware variant [Client.InstanceNameWithContext].
export function (c: &Client).instance_name() -> (string, Error) {
    return c.instance_name_with_context(context::background())
}

// InstanceNameWithContext returns the current VM's instance ID string.
export function (c: &Client).instance_name_with_context(ctx: context::Context) -> (string, Error) {
    return c.get_trimmed(ctx, "instance/name")
}

// Zone returns the current VM's zone, such as "us-central1-b".
//
// Deprecated: Please use the context aware variant [Client.ZoneWithContext].
export function (c: &Client).zone() -> (string, Error) {
    return c.zone_with_context(context::background())
}

// ZoneWithContext returns the current VM's zone, such as "us-central1-b".
export function (c: &Client).zone_with_context(ctx: context::Context) -> (string, Error) {
    let (zone_1, err) = c.get_trimmed(ctx, "instance/zone")
    if err != nil {
        return ("", err)
    }
    return (zone_1[strings::last_index(zone_1, "/") + 1..], nil)
}

// InstanceAttributes returns the list of user-defined attributes,
// assigned when initially creating a GCE VM instance. The value of an
// attribute can be obtained with InstanceAttributeValue.
//
// Deprecated: Please use the context aware variant [Client.InstanceAttributesWithContext].
export function (c: &Client).instance_attributes() -> ([string], Error) {
    return c.instance_attributes_with_context(context::background())
}

// InstanceAttributesWithContext returns the list of user-defined attributes,
// assigned when initially creating a GCE VM instance. The value of an
// attribute can be obtained with InstanceAttributeValue.
export function (c: &Client).instance_attributes_with_context(ctx: context::Context) -> ([string], Error) {
    return c.lines(ctx, "instance/attributes/")
}

// ProjectAttributes returns the list of user-defined attributes
// applying to the project as a whole, not just this VM.  The value of
// an attribute can be obtained with ProjectAttributeValue.
//
// Deprecated: Please use the context aware variant [Client.ProjectAttributesWithContext].
export function (c: &Client).project_attributes() -> ([string], Error) {
    return c.project_attributes_with_context(context::background())
}

// ProjectAttributesWithContext returns the list of user-defined attributes
// applying to the project as a whole, not just this VM.  The value of
// an attribute can be obtained with ProjectAttributeValue.
export function (c: &Client).project_attributes_with_context(ctx: context::Context) -> ([string], Error) {
    return c.lines(ctx, "project/attributes/")
}

// InstanceAttributeValue returns the value of the provided VM
// instance attribute.
//
// If the requested attribute is not defined, the returned error will
// be of type NotDefinedError.
//
// InstanceAttributeValue may return ("", nil) if the attribute was
// defined to be the empty string.
//
// Deprecated: Please use the context aware variant [Client.InstanceAttributeValueWithContext].
export function (c: &Client).instance_attribute_value(attr: string) -> (string, Error) {
    return c.instance_attribute_value_with_context(context::background(), attr)
}

// InstanceAttributeValueWithContext returns the value of the provided VM
// instance attribute.
//
// If the requested attribute is not defined, the returned error will
// be of type NotDefinedError.
//
// InstanceAttributeValue may return ("", nil) if the attribute was
// defined to be the empty string.
export function (c: &Client).instance_attribute_value_with_context(ctx: context::Context, attr: string) -> (string, Error) {
    return c.get_with_context(ctx, "instance/attributes/" + attr)
}

// ProjectAttributeValue returns the value of the provided
// project attribute.
//
// If the requested attribute is not defined, the returned error will
// be of type NotDefinedError.
//
// ProjectAttributeValue may return ("", nil) if the attribute was
// defined to be the empty string.
//
// Deprecated: Please use the context aware variant [Client.ProjectAttributeValueWithContext].
export function (c: &Client).project_attribute_value(attr: string) -> (string, Error) {
    return c.project_attribute_value_with_context(context::background(), attr)
}

// ProjectAttributeValueWithContext returns the value of the provided
// project attribute.
//
// If the requested attribute is not defined, the returned error will
// be of type NotDefinedError.
//
// ProjectAttributeValue may return ("", nil) if the attribute was
// defined to be the empty string.
export function (c: &Client).project_attribute_value_with_context(ctx: context::Context, attr: string) -> (string, Error) {
    return c.get_with_context(ctx, "project/attributes/" + attr)
}

// Scopes returns the service account scopes for the given account.
// The account may be empty or the string "default" to use the instance's
// main account.
//
// Deprecated: Please use the context aware variant [Client.ScopesWithContext].
export function (c: &Client).scopes(service_account: string) -> ([string], Error) {
    return c.scopes_with_context(context::background(), service_account)
}

// ScopesWithContext returns the service account scopes for the given account.
// The account may be empty or the string "default" to use the instance's
// main account.
export function (c: &Client).scopes_with_context(ctx: context::Context, mutable service_account: string) -> ([string], Error) {
    if service_account == "" {
        service_account = "default"
    }
    return c.lines(ctx, "instance/service-accounts/" + service_account + "/scopes")
}

// Subscribe subscribes to a value from the metadata service.
// The suffix is appended to "http://${GCE_METADATA_HOST}/computeMetadata/v1/".
// The suffix may contain query parameters.
//
// Deprecated: Please use the context aware variant [Client.SubscribeWithContext].
export function (c: &Client).subscribe(suffix: string, fn: (v: string, ok: boolean) -> Error) -> Error {
    return c.subscribe_with_context(context::background(), suffix, function(ctx: context::Context, v: string, ok: boolean) -> Error {
        return fn(v, ok)
    })
}

// SubscribeWithContext subscribes to a value from the metadata service.
// The suffix is appended to "http://${GCE_METADATA_HOST}/computeMetadata/v1/".
// The suffix may contain query parameters.
//
// SubscribeWithContext calls fn with the latest metadata value indicated by the
// provided suffix. If the metadata value is deleted, fn is called with the
// empty string and ok false. Subscribe blocks until fn returns a non-nil error
// or the value is deleted. Subscribe returns the error value returned from the
// last call to fn, which may be nil when ok == false.
export function (c: &Client).subscribe_with_context(ctx: context::Context, mutable suffix: string, fn: (ctx: context::Context, v: string, ok: boolean) -> Error) -> Error {
    const FAILED_SUBSCRIBE_SLEEP = time::SECOND * 5
    let (val, mutable last_e_tag, err) = c.get_e_tag_with_sub_client(ctx, suffix, true)
    if err != nil {
        return err
    }
    {
        let err_1 = fn(ctx, val, true)
        if err_1 != nil {
            return err_1
        }
    }
    let mutable ok = true
    if strings::contains_rune(suffix, '?') {
        suffix += "&wait_for_change=true&last_etag="
    } else {
        suffix += "?wait_for_change=true&last_etag="
    }
    loop {
        let (val_1, etag, err_2) = c.get_e_tag_with_sub_client(ctx, suffix + url::query_escape(last_e_tag), true)
        if err_2 != nil {
            if errors::is(err_2, context::canceled) or errors::is(err_2, context::deadline_exceeded) {
                return err_2
            }
            {
                let (_, deleted) = try_as<NotDefinedError>(err_2)
                if not deleted {
                    time::sleep(FAILED_SUBSCRIBE_SLEEP)
                    continue
                }
            }
            ok = false
        }
        last_e_tag = etag
        {
            let err_3 = fn(ctx, val_1, ok)
            if (err_3 != nil) or not ok {
                return err_3
            }
        }
    }
}

// Error contains an error response from the server.
export struct ErrorValue {
    export code: integer `json:"Code" xml:"Code,xdefault"`,
    export message: string `json:"Message" xml:"Message,xdefault"`,
}

export function (e: &ErrorValue).error() -> string {
    return fmt::sprintf("compute: Received %d `%s`", e.code, e.message)
}
