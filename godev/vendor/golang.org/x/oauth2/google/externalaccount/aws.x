// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module externalaccount

import context
import crypto.hmac
import crypto.sha256
import encoding.hex
import encoding.json
import errors
import fmt
import io
import net.http
import net.url
import os
import path
import sort
import strings
import time
import "golang.org/x/oauth2"

// AwsSecurityCredentials models AWS security credentials.
export struct AwsSecurityCredentials {
    export access_key_id: string `json:"AccessKeyID" xml:"AccessKeyID,xdefault"`,
    export secret_access_key: string `json:"SecretAccessKey" xml:"SecretAccessKey,xdefault"`,
    export session_token: string `json:"Token" xml:"SessionToken,xdefault"`,
}

// awsRequestSigner is a utility class to sign http requests using a AWS V4 signature.
struct AwsRequestSigner {
    export region_name: string `json:"RegionName" xml:"RegionName,xdefault"`,
    export aws_security_credentials: &AwsSecurityCredentials `json:"AwsSecurityCredentials" xml:"AwsSecurityCredentials,xdefault"`,
}

// getenv aliases os.Getenv for testing
let getenv = os::getenv

const DEFAULT_REGIONAL_CREDENTIAL_VERIFICATION_URL = "https://sts.{region}.amazonaws.com?Action=GetCallerIdentity&Version=2011-06-15"
// AWS Signature Version 4 signing algorithm identifier.
const AWS_ALGORITHM = "AWS4-HMAC-SHA256"
// The termination string for the AWS credential scope value as defined in
// https://docs.aws.amazon.com/general/latest/gr/sigv4-create-string-to-sign.html
const AWS_REQUEST_TYPE = "aws4_request"
// The AWS authorization header name for the security session token if available.
const AWS_SECURITY_TOKEN_HEADER = "x-amz-security-token"
// The name of the header containing the session token for metadata endpoint calls
const AWS_IMD_SV2_SESSION_TOKEN_HEADER = "X-aws-ec2-metadata-token"
const AWS_IMD_SV2_SESSION_TTL_HEADER = "X-aws-ec2-metadata-token-ttl-seconds"
const AWS_IMD_SV2_SESSION_TTL = "300"
// The AWS authorization header name for the auto-generated date.
const AWS_DATE_HEADER = "x-amz-date"
// Supported AWS configuration environment variables.
const AWS_ACCESS_KEY_ID = "AWS_ACCESS_KEY_ID"
const AWS_DEFAULT_REGION = "AWS_DEFAULT_REGION"
const AWS_REGION = "AWS_REGION"
const AWS_SECRET_ACCESS_KEY = "AWS_SECRET_ACCESS_KEY"
const AWS_SESSION_TOKEN = "AWS_SESSION_TOKEN"
const AWS_TIME_FORMAT_LONG = "20060102T150405Z"
const AWS_TIME_FORMAT_SHORT = "20060102"

function get_sha256(input: [byte]) -> (string, Error) {
    let hash = sha256::new()
    {
        let (_, err) = hash.write(input)
        if err != nil {
            return ("", err)
        }
    }
    return (hex::encode_to_string(hash.sum(nil)), nil)
}

function get_hmac_sha256(key: [byte], input: [byte]) -> ([byte], Error) {
    let hash = hmac::new(sha256::new, key)
    {
        let (_, err) = hash.write(input)
        if err != nil {
            return (nil, err)
        }
    }
    return (hash.sum(nil), nil)
}

function clone_request(r: &http::Request) -> &http::Request {
    let mutable r2 = &http::Request {}
    *r2 = *r
    if r.header != nil {
        r2.header = http::Header::with_capacity(r.header.length())
        let mutable header_count = 0
        for (_, header_values) in r.header {
            header_count += header_values.length()
        }
        let mutable copied_headers = ([string])::with_length(header_count)
        for (header_key, header_values_1) in r.header {
            header_count = copied_headers.copy_from(header_values_1)
            r2.header[header_key] = copied_headers[..<header_count].with_max_capacity(header_count)
            copied_headers = copied_headers[header_count..]
        }
    }
    return r2
}

function canonical_path(req: &http::Request) -> string {
    let result = req.url.escaped_path()
    if result == "" {
        return "/"
    }
    return path::clean(result)
}

function canonical_query(req: &http::Request) -> string {
    let query_values = req.url.query()
    for (query_key, _) in query_values {
        sort::strings(query_values[query_key])
    }
    return query_values.encode()
}

function canonical_headers(req: &http::Request) -> (string, string) {
    let mutable headers: [string] = nil
    let mutable lower_case_headers = http::Header::new()
    for (k, v) in req.header {
        let k_1 = strings::to_lower(k)
        {
            let (_, ok) = lower_case_headers[k_1]
            if ok {
                lower_case_headers[k_1] = lower_case_headers[k_1].extend(v)
            } else {
                headers = headers.appending(k_1)
                lower_case_headers[k_1] = v
            }
        }
    }
    sort::strings(headers)
    let full_headers: strings::Builder = strings::Builder {}
    for header in headers {
        let header_value = strings::join(lower_case_headers[header], ",")
        full_headers.write_string(header)
        full_headers.write_byte(':')
        full_headers.write_string(header_value)
        full_headers.write_byte('\n')
    }
    return (strings::join(headers, ";"), full_headers.string())
}

function request_data_hash(req: &http::Request) -> (string, Error) {
    let mutable request_data: [byte] = nil
    if req.body != nil {
        let (request_body, mutable err) = req.get_body()
        if err != nil {
            return ("", err)
        }
        defer request_body.close()
        (request_data, err) = io::read_all(io::limit_reader(request_body, 1 << 20))
        if err != nil {
            return ("", err)
        }
    }
    return get_sha256(request_data)
}

function request_host(req: &http::Request) -> string {
    if req.host != "" {
        return req.host
    }
    return req.url.host
}

function canonical_request(req: &http::Request, canonical_header_columns: string, canonical_header_data: string) -> (string, Error) {
    let (data_hash, err) = request_data_hash(req)
    if err != nil {
        return ("", err)
    }
    return (fmt::sprintf("%s\n%s\n%s\n%s\n%s\n%s", req.method, canonical_path(req), canonical_query(req), canonical_header_data, canonical_header_columns, data_hash), nil)
}

// SignRequest adds the appropriate headers to an http.Request
// or returns an error if something prevented this.
export function (rs: &AwsRequestSigner).sign_request(mutable req: &http::Request) -> Error {
    let signed_request = clone_request(req)
    let timestamp = now()
    signed_request.header.add("host", request_host(req))
    if rs.aws_security_credentials.session_token != "" {
        signed_request.header.add(AWS_SECURITY_TOKEN_HEADER, rs.aws_security_credentials.session_token)
    }
    if signed_request.header.get("date") == "" {
        signed_request.header.add(AWS_DATE_HEADER, timestamp.format(AWS_TIME_FORMAT_LONG))
    }
    let (authorization_code, err) = rs.generate_authentication(signed_request, timestamp)
    if err != nil {
        return err
    }
    signed_request.header.set("Authorization", authorization_code)
    req.header = signed_request.header
    return nil
}

function (rs: &AwsRequestSigner).generate_authentication(req: &http::Request, timestamp: time::Time) -> (string, Error) {
    let (canonical_header_columns, canonical_header_data) = canonical_headers(req)
    let date_stamp = timestamp.format(AWS_TIME_FORMAT_SHORT)
    let mutable service_name = ""
    {
        let split_host = strings::split(request_host(req), ".")
        if split_host.length() > 0 {
            service_name = split_host[0]
        }
    }
    let credential_scope = fmt::sprintf("%s/%s/%s/%s", date_stamp, rs.region_name, service_name, AWS_REQUEST_TYPE)
    let (request_string, mutable err) = canonical_request(req, canonical_header_columns, canonical_header_data)
    if err != nil {
        return ("", err)
    }
    let (request_hash, _tmp) = get_sha256((request_string as [byte]))
    err = _tmp
    if err != nil {
        return ("", err)
    }
    let string_to_sign = fmt::sprintf("%s\n%s\n%s\n%s", AWS_ALGORITHM, timestamp.format(AWS_TIME_FORMAT_LONG), credential_scope, request_hash)
    let mutable signing_key = (("AWS4" + rs.aws_security_credentials.secret_access_key) as [byte])
    for signing_input in ([string]) { date_stamp, rs.region_name, service_name, AWS_REQUEST_TYPE, string_to_sign } {
        (signing_key, err) = get_hmac_sha256(signing_key, (signing_input as [byte]))
        if err != nil {
            return ("", err)
        }
    }
    return (fmt::sprintf("%s Credential=%s/%s, SignedHeaders=%s, Signature=%s", AWS_ALGORITHM, rs.aws_security_credentials.access_key_id, credential_scope, canonical_header_columns, hex::encode_to_string(signing_key)), nil)
}

struct AwsCredentialSource {
    environment_id: string,
    region_url: string,
    regional_cred_verification_url: string,
    cred_verification_url: string,
    imdsv2_session_token_url: string,
    target_resource: string,
    request_signer: &AwsRequestSigner,
    region: string,
    ctx: context::Context,
    client: &http::Client,
    aws_security_credentials_supplier: AwsSecurityCredentialsSupplier,
    supplier_options: SupplierOptions,
}

struct AwsRequestHeader {
    export key: string `json:"key" xml:"Key,xdefault"`,
    export value: string `json:"value" xml:"Value,xdefault"`,
}

struct AwsRequest {
    export url: string `json:"url" xml:"URL,xdefault"`,
    export method: string `json:"method" xml:"Method,xdefault"`,
    export headers: [AwsRequestHeader] `json:"headers" xml:"Headers,xdefault"`,
}

function (mutable cs: AwsCredentialSource).do_request(req: &http::Request) -> (&http::Response, Error) {
    if cs.client == nil {
        cs.client = oauth2::new_client(cs.ctx, nil)
    }
    return cs.client.do(req.with_context(cs.ctx))
}

function can_retrieve_region_from_environment() -> boolean {
    return (getenv(AWS_REGION) != "") or (getenv(AWS_DEFAULT_REGION) != "")
}

function can_retrieve_security_credential_from_environment() -> boolean {
    return (getenv(AWS_ACCESS_KEY_ID) != "") and (getenv(AWS_SECRET_ACCESS_KEY) != "")
}

function (cs: AwsCredentialSource).should_use_metadata_server() -> boolean {
    return (cs.aws_security_credentials_supplier == nil) and (not can_retrieve_region_from_environment() or not can_retrieve_security_credential_from_environment())
}

function (cs: AwsCredentialSource).credential_source_type() -> string {
    if cs.aws_security_credentials_supplier != nil {
        return "programmatic"
    }
    return "aws"
}

function (mutable cs: AwsCredentialSource).subject_token_1() -> (string, Error) {
    if cs.regional_cred_verification_url == "" {
        cs.regional_cred_verification_url = DEFAULT_REGIONAL_CREDENTIAL_VERIFICATION_URL
    }
    if cs.request_signer == nil {
        let mutable headers = ({string: string})::new()
        if cs.should_use_metadata_server() {
            let (aws_session_token, mutable err) = cs.get_aws_session_token()
            if err != nil {
                return ("", err)
            }
            if aws_session_token != "" {
                headers[AWS_IMD_SV2_SESSION_TOKEN_HEADER] = aws_session_token
            }
        }
        let (aws_security_credentials, mutable err_1) = cs.get_security_credentials(headers)
        if err_1 != nil {
            return ("", err_1)
        }
        (cs.region, err_1) = cs.get_region(headers)
        if err_1 != nil {
            return ("", err_1)
        }
        cs.request_signer = &AwsRequestSigner { region_name: cs.region, aws_security_credentials: aws_security_credentials }
    }
    let (req, mutable err_2) = http::new_request("POST", strings::replace(cs.regional_cred_verification_url, "{region}", cs.region, 1), nil)
    if err_2 != nil {
        return ("", err_2)
    }
    if cs.target_resource != "" {
        req.header.add("x-goog-cloud-target-resource", cs.target_resource)
    }
    cs.request_signer.sign_request(req)
    let mutable aws_signed_req = AwsRequest { url: req.url.string(), method: "POST" }
    for (header_key, header_list) in req.header {
        for header_value in header_list {
            aws_signed_req.headers = aws_signed_req.headers.appending(AwsRequestHeader { key: header_key, value: header_value })
        }
    }
    sort::slice(aws_signed_req.headers, function(i: integer, j: integer) -> boolean {
        let header_compare = strings::compare(aws_signed_req.headers[i].key, aws_signed_req.headers[j].key)
        if header_compare == 0 {
            return strings::compare(aws_signed_req.headers[i].value, aws_signed_req.headers[j].value) < 0
        }
        return header_compare < 0
    })
    let (result, _tmp) = json::marshal(aws_signed_req)
    err_2 = _tmp
    if err_2 != nil {
        return ("", err_2)
    }
    return (url::query_escape((result as string)), nil)
}

function (cs: &AwsCredentialSource).get_aws_session_token() -> (string, Error) {
    if cs.imdsv2_session_token_url == "" {
        return ("", nil)
    }
    let (req, mutable err) = http::new_request("PUT", cs.imdsv2_session_token_url, nil)
    if err != nil {
        return ("", err)
    }
    req.header.add(AWS_IMD_SV2_SESSION_TTL_HEADER, AWS_IMD_SV2_SESSION_TTL)
    let (resp, _tmp) = cs.do_request(req)
    err = _tmp
    if err != nil {
        return ("", err)
    }
    defer resp.body.close()
    let (resp_body, _tmp_1) = io::read_all(io::limit_reader(resp.body, 1 << 20))
    err = _tmp_1
    if err != nil {
        return ("", err)
    }
    if resp.status_code != 200 {
        return ("", fmt::errorf("oauth2/google/externalaccount: unable to retrieve AWS session token - %s", (resp_body as string)))
    }
    return ((resp_body as string), nil)
}

function (mutable cs: &AwsCredentialSource).get_region(headers: {string: string}) -> (string, Error) {
    if cs.aws_security_credentials_supplier != nil {
        return cs.aws_security_credentials_supplier.aws_region(cs.ctx, cs.supplier_options)
    }
    if can_retrieve_region_from_environment() {
        {
            let env_aws_region = getenv(AWS_REGION)
            if env_aws_region != "" {
                cs.region = env_aws_region
                return (env_aws_region, nil)
            }
        }
        return (getenv("AWS_DEFAULT_REGION"), nil)
    }
    if cs.region_url == "" {
        return ("", errors::new("oauth2/google/externalaccount: unable to determine AWS region"))
    }
    let (req, mutable err) = http::new_request("GET", cs.region_url, nil)
    if err != nil {
        return ("", err)
    }
    for (name, value) in headers {
        req.header.add(name, value)
    }
    let (resp, _tmp) = cs.do_request(req)
    err = _tmp
    if err != nil {
        return ("", err)
    }
    defer resp.body.close()
    let (resp_body, _tmp_1) = io::read_all(io::limit_reader(resp.body, 1 << 20))
    err = _tmp_1
    if err != nil {
        return ("", err)
    }
    if resp.status_code != 200 {
        return ("", fmt::errorf("oauth2/google/externalaccount: unable to retrieve AWS region - %s", (resp_body as string)))
    }
    let mutable resp_body_end = 0
    if resp_body.length() > 1 {
        resp_body_end = resp_body.length() - 1
    }
    return ((resp_body[..<resp_body_end] as string), nil)
}

function (cs: &AwsCredentialSource).get_security_credentials(headers: {string: string}) -> (&AwsSecurityCredentials, Error) {
    let mutable result: &AwsSecurityCredentials = nil
    _ = result
    let mutable err: Error = nil
    _ = err
    if cs.aws_security_credentials_supplier != nil {
        return cs.aws_security_credentials_supplier.aws_security_credentials(cs.ctx, cs.supplier_options)
    }
    if can_retrieve_security_credential_from_environment() {
        return (&AwsSecurityCredentials { access_key_id: getenv(AWS_ACCESS_KEY_ID), secret_access_key: getenv(AWS_SECRET_ACCESS_KEY), session_token: getenv(AWS_SESSION_TOKEN) }, nil)
    }
    let (role_name, _tmp) = cs.get_metadata_role_name(headers)
    err = _tmp
    if err != nil {
        return (result, err)
    }
    let (credentials, _tmp_1) = cs.get_metadata_security_credentials(role_name, headers)
    err = _tmp_1
    if err != nil {
        return (result, err)
    }
    if credentials.access_key_id == "" {
        return (result, errors::new("oauth2/google/externalaccount: missing AccessKeyId credential"))
    }
    if credentials.secret_access_key == "" {
        return (result, errors::new("oauth2/google/externalaccount: missing SecretAccessKey credential"))
    }
    return (&credentials, nil)
}

function (cs: &AwsCredentialSource).get_metadata_security_credentials(role_name: string, headers: {string: string}) -> (AwsSecurityCredentials, Error) {
    let result: AwsSecurityCredentials = AwsSecurityCredentials {}
    let (req, mutable err) = http::new_request("GET", fmt::sprintf("%s/%s", cs.cred_verification_url, role_name), nil)
    if err != nil {
        return (result, err)
    }
    for (name, value) in headers {
        req.header.add(name, value)
    }
    let (resp, _tmp) = cs.do_request(req)
    err = _tmp
    if err != nil {
        return (result, err)
    }
    defer resp.body.close()
    let (resp_body, _tmp_1) = io::read_all(io::limit_reader(resp.body, 1 << 20))
    err = _tmp_1
    if err != nil {
        return (result, err)
    }
    if resp.status_code != 200 {
        return (result, fmt::errorf("oauth2/google/externalaccount: unable to retrieve AWS security credentials - %s", (resp_body as string)))
    }
    err = json::unmarshal(resp_body, &result)
    return (result, err)
}

function (cs: &AwsCredentialSource).get_metadata_role_name(headers: {string: string}) -> (string, Error) {
    if cs.cred_verification_url == "" {
        return ("", errors::new("oauth2/google/externalaccount: unable to determine the AWS metadata server security credentials endpoint"))
    }
    let (req, mutable err) = http::new_request("GET", cs.cred_verification_url, nil)
    if err != nil {
        return ("", err)
    }
    for (name, value) in headers {
        req.header.add(name, value)
    }
    let (resp, _tmp) = cs.do_request(req)
    err = _tmp
    if err != nil {
        return ("", err)
    }
    defer resp.body.close()
    let (resp_body, _tmp_1) = io::read_all(io::limit_reader(resp.body, 1 << 20))
    err = _tmp_1
    if err != nil {
        return ("", err)
    }
    if resp.status_code != 200 {
        return ("", fmt::errorf("oauth2/google/externalaccount: unable to retrieve AWS role name - %s", (resp_body as string)))
    }
    return ((resp_body as string), nil)
}
