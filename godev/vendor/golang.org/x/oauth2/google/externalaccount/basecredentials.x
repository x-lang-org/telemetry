// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

/*
Package externalaccount provides support for creating workload identity
federation and workforce identity federation token sources that can be
used to access Google Cloud resources from external identity providers.

# Workload Identity Federation

Using workload identity federation, your application can access Google Cloud
resources from Amazon Web Services (AWS), Microsoft Azure or any identity
provider that supports OpenID Connect (OIDC) or SAML 2.0.
Traditionally, applications running outside Google Cloud have used service
account keys to access Google Cloud resources. Using identity federation,
you can allow your workload to impersonate a service account.
This lets you access Google Cloud resources directly, eliminating the
maintenance and security burden associated with service account keys.

Follow the detailed instructions on how to configure Workload Identity Federation
in various platforms:

Amazon Web Services (AWS): https://cloud.google.com/iam/docs/workload-identity-federation-with-other-clouds#aws
Microsoft Azure: https://cloud.google.com/iam/docs/workload-identity-federation-with-other-clouds#azure
OIDC identity provider: https://cloud.google.com/iam/docs/workload-identity-federation-with-other-providers#oidc
SAML 2.0 identity provider: https://cloud.google.com/iam/docs/workload-identity-federation-with-other-providers#saml

For OIDC and SAML providers, the library can retrieve tokens in fours ways:
from a local file location (file-sourced credentials), from a server
(URL-sourced credentials), from a local executable (executable-sourced
credentials), or from a user defined function that returns an OIDC or SAML token.
For file-sourced credentials, a background process needs to be continuously
refreshing the file location with a new OIDC/SAML token prior to expiration.
For tokens with one hour lifetimes, the token needs to be updated in the file
every hour. The token can be stored directly as plain text or in JSON format.
For URL-sourced credentials, a local server needs to host a GET endpoint to
return the OIDC/SAML token. The response can be in plain text or JSON.
Additional required request headers can also be specified.
For executable-sourced credentials, an application needs to be available to
output the OIDC/SAML token and other information in a JSON format.
For more information on how these work (and how to implement
executable-sourced credentials), please check out:
https://cloud.google.com/iam/docs/workload-identity-federation-with-other-providers#create_a_credential_configuration

To use a custom function to supply the token, define a struct that implements the [SubjectTokenSupplier] interface for OIDC/SAML providers,
or one that implements [AwsSecurityCredentialsSupplier] for AWS providers. This can then be used when building a [Config].
The [golang.org/x/oauth2.TokenSource] created from the config using [NewTokenSource] can then be used to access Google
Cloud resources. For instance, you can create a new client from the
[cloud.google.com/go/storage] package and pass in option.WithTokenSource(yourTokenSource))

Note that this library does not perform any validation on the token_url, token_info_url,
or service_account_impersonation_url fields of the credential configuration.
It is not recommended to use a credential configuration that you did not generate with
the gcloud CLI unless you verify that the URL fields point to a googleapis.com domain.

# Workforce Identity Federation

Workforce identity federation lets you use an external identity provider (IdP) to
authenticate and authorize a workforce—a group of users, such as employees, partners,
and contractors—using IAM, so that the users can access Google Cloud services.
Workforce identity federation extends Google Cloud's identity capabilities to support
syncless, attribute-based single sign on.

With workforce identity federation, your workforce can access Google Cloud resources
using an external identity provider (IdP) that supports OpenID Connect (OIDC) or
SAML 2.0 such as Azure Active Directory (Azure AD), Active Directory Federation
Services (AD FS), Okta, and others.

Follow the detailed instructions on how to configure Workload Identity Federation
in various platforms:

Azure AD: https://cloud.google.com/iam/docs/workforce-sign-in-azure-ad
Okta: https://cloud.google.com/iam/docs/workforce-sign-in-okta
OIDC identity provider: https://cloud.google.com/iam/docs/configuring-workforce-identity-federation#oidc
SAML 2.0 identity provider: https://cloud.google.com/iam/docs/configuring-workforce-identity-federation#saml

For workforce identity federation, the library can retrieve tokens in four ways:
from a local file location (file-sourced credentials), from a server
(URL-sourced credentials), from a local executable (executable-sourced
credentials), or from a user supplied function that returns an OIDC or SAML token.
For file-sourced credentials, a background process needs to be continuously
refreshing the file location with a new OIDC/SAML token prior to expiration.
For tokens with one hour lifetimes, the token needs to be updated in the file
every hour. The token can be stored directly as plain text or in JSON format.
For URL-sourced credentials, a local server needs to host a GET endpoint to
return the OIDC/SAML token. The response can be in plain text or JSON.
Additional required request headers can also be specified.
For executable-sourced credentials, an application needs to be available to
output the OIDC/SAML token and other information in a JSON format.
For more information on how these work (and how to implement
executable-sourced credentials), please check out:
https://cloud.google.com/iam/docs/workforce-obtaining-short-lived-credentials#generate_a_configuration_file_for_non-interactive_sign-in

To use a custom function to supply the token, define a struct that implements the [SubjectTokenSupplier] interface for OIDC/SAML providers.
This can then be used when building a [Config].
The [golang.org/x/oauth2.TokenSource] created from the config using [NewTokenSource] can then be used access Google
Cloud resources. For instance, you can create a new client from the
[cloud.google.com/go/storage] package and pass in option.WithTokenSource(yourTokenSource))

# Security considerations

Note that this library does not perform any validation on the token_url, token_info_url,
or service_account_impersonation_url fields of the credential configuration.
It is not recommended to use a credential configuration that you did not generate with
the gcloud CLI unless you verify that the URL fields point to a googleapis.com domain.
*/

module externalaccount

import context
import fmt
import net.http
import regexp
import strconv
import strings
import time
import "golang.org/x/oauth2"
import "golang.org/x/oauth2/google/internal/impersonate"
import "golang.org/x/oauth2/google/internal/stsexchange"

const UNIVERSE_DOMAIN_PLACEHOLDER = "UNIVERSE_DOMAIN"
const DEFAULT_TOKEN_URL = "https://sts.UNIVERSE_DOMAIN/v1/token"
const DEFAULT_UNIVERSE_DOMAIN = "googleapis.com"

// now aliases time.Now for testing
let now = function() -> time::Time {
    return time::now().utc()
}

// Config stores the configuration for fetching tokens with external credentials.
export struct Config {
    export audience: string `json:"Audience" xml:"Audience,xdefault"`,
    export subject_token_type: string `json:"SubjectTokenType" xml:"SubjectTokenType,xdefault"`,
    export token_url_field: string `json:"TokenURL" xml:"TokenURL,xdefault"`,
    export token_info_url: string `json:"TokenInfoURL" xml:"TokenInfoURL,xdefault"`,
    export service_account_impersonation_url: string `json:"ServiceAccountImpersonationURL" xml:"ServiceAccountImpersonationURL,xdefault"`,
    export service_account_impersonation_lifetime_seconds: integer `json:"ServiceAccountImpersonationLifetimeSeconds" xml:"ServiceAccountImpersonationLifetimeSeconds,xdefault"`,
    export client_secret: string `json:"ClientSecret" xml:"ClientSecret,xdefault"`,
    export client_id: string `json:"ClientID" xml:"ClientID,xdefault"`,
    export credential_source: &CredentialSource `json:"CredentialSource" xml:"CredentialSource,xdefault"`,
    export quota_project_id: string `json:"QuotaProjectID" xml:"QuotaProjectID,xdefault"`,
    export scopes: [string] `json:"Scopes" xml:"Scopes,xdefault"`,
    export workforce_pool_user_project: string `json:"WorkforcePoolUserProject" xml:"WorkforcePoolUserProject,xdefault"`,
    export subject_token_supplier: SubjectTokenSupplier `json:"SubjectTokenSupplier" xml:"SubjectTokenSupplier,xdefault"`,
    export aws_security_credentials_supplier: AwsSecurityCredentialsSupplier `json:"AwsSecurityCredentialsSupplier" xml:"AwsSecurityCredentialsSupplier,xdefault"`,
    export universe_domain: string `json:"UniverseDomain" xml:"UniverseDomain,xdefault"`,
}

let valid_workforce_audience_pattern: &regexp::Regexp = regexp::must_compile("//iam\\.googleapis\\.com/locations/[^/]+/workforcePools/")

function validate_workforce_audience(input: string) -> boolean {
    return valid_workforce_audience_pattern.match_string(input)
}

// NewTokenSource Returns an external account TokenSource using the provided external account config.
export function new_token_source(ctx: context::Context, conf: Config) -> (oauth2::TokenSource, Error) {
    if conf.audience == "" {
        return (nil, fmt::errorf("oauth2/google/externalaccount: Audience must be set"))
    }
    if conf.subject_token_type == "" {
        return (nil, fmt::errorf("oauth2/google/externalaccount: Subject token type must be set"))
    }
    if conf.workforce_pool_user_project != "" {
        let valid = validate_workforce_audience(conf.audience)
        if not valid {
            return (nil, fmt::errorf("oauth2/google/externalaccount: Workforce pool user project should not be set for non-workforce pool credentials"))
        }
    }
    let mutable count = 0
    if conf.credential_source != nil {
        count += 1
    }
    if conf.subject_token_supplier != nil {
        count += 1
    }
    if conf.aws_security_credentials_supplier != nil {
        count += 1
    }
    if count == 0 {
        return (nil, fmt::errorf("oauth2/google/externalaccount: One of CredentialSource, SubjectTokenSupplier, or AwsSecurityCredentialsSupplier must be set"))
    }
    if count > 1 {
        return (nil, fmt::errorf("oauth2/google/externalaccount: Only one of CredentialSource, SubjectTokenSupplier, or AwsSecurityCredentialsSupplier must be set"))
    }
    return conf.token_source(ctx, "https")
}

// tokenSource is a private function that's directly called by some of the tests,
// because the unit test URLs are mocked, and would otherwise fail the
// validity check.
function (c: &Config).token_source(ctx: context::Context, scheme: string) -> (oauth2::TokenSource, Error) {
    let mutable ts = TokenSource { ctx: ctx, conf: c }
    if c.service_account_impersonation_url == "" {
        return (oauth2::reuse_token_source(nil, ts), nil)
    }
    let scopes = c.scopes
    ts.conf.scopes = ([string]) { "https://www.googleapis.com/auth/cloud-platform" }
    let imp = impersonate::ImpersonateTokenSource { ctx: ctx, url: c.service_account_impersonation_url, scopes: scopes, ts: oauth2::reuse_token_source(nil, ts), token_lifetime_seconds: c.service_account_impersonation_lifetime_seconds }
    return (oauth2::reuse_token_source(nil, imp), nil)
}

// Subject token file types.
const FILE_TYPE_TEXT = "text"
const FILE_TYPE_JSON = "json"

// Format contains information needed to retrieve a subject token for URL or File sourced credentials.
export struct Format {
    export type: string `json:"type" xml:"Type,xdefault"`,
    export subject_token_field_name: string `json:"subject_token_field_name" xml:"SubjectTokenFieldName,xdefault"`,
}

// CredentialSource stores the information necessary to retrieve the credentials for the STS exchange.
export struct CredentialSource {
    export file: string `json:"file" xml:"File,xdefault"`,
    export url: string `json:"url" xml:"URL,xdefault"`,
    export headers: {string: string} `json:"headers" xml:"Headers,xdefault"`,
    export executable: &ExecutableConfig `json:"executable" xml:"Executable,xdefault"`,
    export environment_id: string `json:"environment_id" xml:"EnvironmentID,xdefault"`,
    export region_url: string `json:"region_url" xml:"RegionURL,xdefault"`,
    export regional_cred_verification_url: string `json:"regional_cred_verification_url" xml:"RegionalCredVerificationURL,xdefault"`,
    export imd_sv2_session_token_url: string `json:"imdsv2_session_token_url" xml:"IMDSv2SessionTokenURL,xdefault"`,
    export format: Format `json:"format" xml:"Format,xdefault"`,
}

// ExecutableConfig contains information needed for executable sourced credentials.
export struct ExecutableConfig {
    export command: string `json:"command" xml:"Command,xdefault"`,
    export timeout_millis: &integer `json:"timeout_millis" xml:"TimeoutMillis,xdefault"`,
    export output_file: string `json:"output_file" xml:"OutputFile,xdefault"`,
}

// SubjectTokenSupplier can be used to supply a subject token to exchange for a GCP access token.
export interface SubjectTokenSupplier {
    function subject_token(ctx: context::Context, options: SupplierOptions) -> (string, Error)
}

// AWSSecurityCredentialsSupplier can be used to supply AwsSecurityCredentials and an AWS Region to
// exchange for a GCP access token.
export interface AwsSecurityCredentialsSupplier {
    function aws_region(ctx: context::Context, options: SupplierOptions) -> (string, Error)
    function aws_security_credentials(ctx: context::Context, options: SupplierOptions) -> (&AwsSecurityCredentials, Error)
}

// SupplierOptions contains information about the requested subject token or AWS security credentials from the
// Google external account credential.
export struct SupplierOptions {
    export audience: string `json:"Audience" xml:"Audience,xdefault"`,
    export subject_token_type: string `json:"SubjectTokenType" xml:"SubjectTokenType,xdefault"`,
}

// tokenURL returns the default STS token endpoint with the configured universe
// domain.
function (c: &Config).token_url() -> string {
    if c.universe_domain == "" {
        return strings::replace(DEFAULT_TOKEN_URL, UNIVERSE_DOMAIN_PLACEHOLDER, DEFAULT_UNIVERSE_DOMAIN, 1)
    }
    return strings::replace(DEFAULT_TOKEN_URL, UNIVERSE_DOMAIN_PLACEHOLDER, c.universe_domain, 1)
}

// parse determines the type of CredentialSource needed.
function (mutable c: &Config).parse(ctx: context::Context) -> (BaseCredentialSource, Error) {
    if c.token_url_field == "" {
        c.token_url_field = c.token_url()
    }
    let supplier_options = SupplierOptions { audience: c.audience, subject_token_type: c.subject_token_type }
    if c.aws_security_credentials_supplier != nil {
        let mutable aws_cred_source = AwsCredentialSource { aws_security_credentials_supplier: c.aws_security_credentials_supplier, target_resource: c.audience, supplier_options: supplier_options, ctx: ctx }
        return (aws_cred_source, nil)
    } else if c.subject_token_supplier != nil {
        return (ProgrammaticRefreshCredentialSource { subject_token_supplier: c.subject_token_supplier, supplier_options: supplier_options, ctx: ctx }, nil)
    } else if (c.credential_source.environment_id.length() > 3) and (c.credential_source.environment_id[..<3] == "aws") {
        {
            let (aws_version, err) = strconv::atoi(c.credential_source.environment_id[3..])
            if err == nil {
                if aws_version != 1 {
                    return (nil, fmt::errorf("oauth2/google/externalaccount: aws version '%d' is not supported in the current build", aws_version))
                }
                let mutable aws_cred_source_1 = AwsCredentialSource { environment_id: c.credential_source.environment_id, region_url: c.credential_source.region_url, regional_cred_verification_url: c.credential_source.regional_cred_verification_url, cred_verification_url: c.credential_source.url, target_resource: c.audience, ctx: ctx }
                if c.credential_source.imd_sv2_session_token_url != "" {
                    aws_cred_source_1.imdsv2_session_token_url = c.credential_source.imd_sv2_session_token_url
                }
                return (aws_cred_source_1, nil)
            }
        }
    } else if c.credential_source.file != "" {
        return (FileCredentialSource { file: c.credential_source.file, format: c.credential_source.format }, nil)
    } else if c.credential_source.url != "" {
        return (UrlCredentialSource { url: c.credential_source.url, headers: c.credential_source.headers, format: c.credential_source.format, ctx: ctx }, nil)
    } else if c.credential_source.executable != nil {
        return create_executable_credential(ctx, c.credential_source.executable, c)
    }
    return (nil, fmt::errorf("oauth2/google/externalaccount: unable to parse credential source"))
}

interface BaseCredentialSource {
    private function credential_source_type() -> string
    private function subject_token_1() -> (string, Error)
}

// tokenSource is the source that handles external credentials. It is used to retrieve Tokens.
struct TokenSource {
    ctx: context::Context,
    conf: &Config,
}

function get_metrics_header_value(conf: &Config, cred_source: BaseCredentialSource) -> string {
    return fmt::sprintf("gl-go/%s auth/%s google-byoid-sdk source/%s sa-impersonation/%t config-lifetime/%t", go_version(), "unknown", cred_source.credential_source_type(), conf.service_account_impersonation_url != "", conf.service_account_impersonation_lifetime_seconds != 0)
}

// Token allows tokenSource to conform to the oauth2.TokenSource interface.
export function (ts: TokenSource).token() -> (&oauth2::Token, Error) {
    let conf = ts.conf
    let (cred_source, mutable err) = conf.parse(ts.ctx)
    if err != nil {
        return (nil, err)
    }
    let (subject_token, _tmp) = cred_source.subject_token_1()
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    let sts_request = stsexchange::TokenExchangeRequest { grant_type: "urn:ietf:params:oauth:grant-type:token-exchange", audience: conf.audience, scope: conf.scopes, requested_token_type: "urn:ietf:params:oauth:token-type:access_token", subject_token: subject_token, subject_token_type: conf.subject_token_type }
    let header = http::Header::new()
    header.add("Content-Type", "application/x-www-form-urlencoded")
    header.add("x-goog-api-client", get_metrics_header_value(conf, cred_source))
    let client_auth = stsexchange::ClientAuthentication { auth_style: oauth2::AUTH_STYLE_IN_HEADER, client_id: conf.client_id, client_secret: conf.client_secret }
    let mutable options: {string: any} = nil
    if (conf.workforce_pool_user_project != "") and (conf.client_id == "") {
        options = ({string: any}) { "userProject": conf.workforce_pool_user_project }
    }
    let (sts_resp, _tmp_1) = stsexchange::exchange_token(ts.ctx, conf.token_url_field, &sts_request, client_auth, header, options)
    err = _tmp_1
    if err != nil {
        return (nil, err)
    }
    let mutable access_token = &oauth2::Token { access_token: sts_resp.access_token, token_type: sts_resp.token_type }
    if sts_resp.expires_in <= 0 {
        return (nil, fmt::errorf("oauth2/google/externalaccount: got invalid expiry from security token service"))
    }
    access_token.expiry = now().add((sts_resp.expires_in as time::Duration) * time::SECOND)
    if sts_resp.refresh_token != "" {
        access_token.refresh_token = sts_resp.refresh_token
    }
    return (access_token, nil)
}
