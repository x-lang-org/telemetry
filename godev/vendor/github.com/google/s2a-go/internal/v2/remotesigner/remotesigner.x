/*
 *
 * Copyright 2022 Google LLC
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     https://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

// Package remotesigner offloads private key operations to S2Av2.

module remotesigner

import crypto
import crypto.rsa
import crypto.x509
import fmt
import io
import "github.com/google/s2a-go/stream"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/grpclog"
import "github.com/google/s2a-go/internal/proto/v2/s2a_go_proto" as s2av2pb

// remoteSigner implementes the crypto.Signer interface.
struct RemoteSigner {
    leaf_cert: &x509::Certificate,
    s2_a_stream: stream::S2AStream,
}

// New returns an instance of RemoteSigner, an implementation of the
// crypto.Signer interface.
export function new(leaf_cert: &x509::Certificate, s2_a_stream: stream::S2AStream) -> crypto::Signer {
    return &RemoteSigner { leaf_cert: leaf_cert, s2_a_stream: s2_a_stream }
}

export function (s: &RemoteSigner).public() -> crypto::PublicKey {
    return s.leaf_cert.public_key
}

export function (s: &RemoteSigner).sign(rand: io::Reader, digest: [byte], opts: crypto::SignerOpts) -> ([byte], Error) {
    let mutable err: Error = nil
    _ = err
    let (signature_algorithm, _tmp) = get_signature_algorithm(opts, s.leaf_cert)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    let (req, _tmp_1) = get_sign_req(signature_algorithm, digest)
    err = _tmp_1
    if err != nil {
        return (nil, err)
    }
    if grpclog::v(1) {
        grpclog::infof("Sending request to S2Av2 for signing operation.")
    }
    {
        let mutable err_1 = s.s2_a_stream.send(&s2av2pb::SessionReq { req_oneof: &s2av2pb::SessionReq_OffloadPrivateKeyOperationReq { offload_private_key_operation_req: req } })
        if err_1 != nil {
            grpclog::infof("Failed to send request to S2Av2 for signing operation.")
            return (nil, err_1)
        }
    }
    let (resp, _tmp_2) = s.s2_a_stream.recv()
    err = _tmp_2
    if err != nil {
        grpclog::infof("Failed to receive signing operation response from S2Av2.")
        return (nil, err)
    }
    if (resp.get_status() != nil) and (resp.get_status().code != (codes::OK as uint32)) {
        return (nil, fmt::errorf("failed to offload signing with private key to S2A: %d, %v", resp.get_status().code, resp.get_status().details))
    }
    return (resp.get_offload_private_key_operation_resp().get_out_bytes(), nil)
}

// getCert returns the leafCert field in s.
function (s: &RemoteSigner).get_cert() -> &x509::Certificate {
    return s.leaf_cert
}

// getStream returns the s2AStream field in s.
function (s: &RemoteSigner).get_stream() -> stream::S2AStream {
    return s.s2_a_stream
}

function get_sign_req(signature_algorithm: s2av2pb::SignatureAlgorithm, digest: [byte]) -> (&s2av2pb::OffloadPrivateKeyOperationReq, Error) {
    if (signature_algorithm == s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_RSA_PKCS1_SHA256) or (signature_algorithm == s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_ECDSA_SECP256_R1_SHA256) or (signature_algorithm == s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_RSA_PSS_RSAE_SHA256) {
        return (&s2av2pb::OffloadPrivateKeyOperationReq { operation: s2av2pb::OFFLOAD_PRIVATE_KEY_OPERATION_REQ_SIGN, signature_algorithm: signature_algorithm, in_bytes: &s2av2pb::OffloadPrivateKeyOperationReq_Sha256Digest { sha256_digest: digest } }, nil)
    } else if (signature_algorithm == s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_RSA_PKCS1_SHA384) or (signature_algorithm == s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_ECDSA_SECP384_R1_SHA384) or (signature_algorithm == s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_RSA_PSS_RSAE_SHA384) {
        return (&s2av2pb::OffloadPrivateKeyOperationReq { operation: s2av2pb::OFFLOAD_PRIVATE_KEY_OPERATION_REQ_SIGN, signature_algorithm: signature_algorithm, in_bytes: &s2av2pb::OffloadPrivateKeyOperationReq_Sha384Digest { sha384_digest: digest } }, nil)
    } else if (signature_algorithm == s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_RSA_PKCS1_SHA512) or (signature_algorithm == s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_ECDSA_SECP521_R1_SHA512) or (signature_algorithm == s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_RSA_PSS_RSAE_SHA512) or (signature_algorithm == s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_ED25519) {
        return (&s2av2pb::OffloadPrivateKeyOperationReq { operation: s2av2pb::OFFLOAD_PRIVATE_KEY_OPERATION_REQ_SIGN, signature_algorithm: signature_algorithm, in_bytes: &s2av2pb::OffloadPrivateKeyOperationReq_Sha512Digest { sha512_digest: digest } }, nil)
    } else {
        return (nil, fmt::errorf("unknown signature algorithm: %v", signature_algorithm))
    }
}

// getSignatureAlgorithm returns the signature algorithm that S2A must use when
// performing a signing operation that has been offloaded by an application
// using the crypto/tls libraries.
function get_signature_algorithm(opts: crypto::SignerOpts, leaf_cert: &x509::Certificate) -> (s2av2pb::SignatureAlgorithm, Error) {
    if (opts == nil) or (leaf_cert == nil) {
        return (s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_UNSPECIFIED, fmt::errorf("unknown signature algorithm"))
    }
    when leaf_cert.public_key_algorithm is {
        x509::RSA => {
            {
                let (rsa_pss_opts, ok) = try_as<&rsa::PSSOptions>(opts)
                if ok {
                    return rsa_pss_algorithm(rsa_pss_opts)
                }
            }
            return rsa_ppkcs1_algorithm(opts)
        }
        x509::ECDSA => {
            return ecdsa_algorithm(opts)
        }
        x509::ED25519 => {
            return (s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_ED25519, nil)
        }
        _ => {
            return (s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_UNSPECIFIED, fmt::errorf("unknown signature algorithm: %q", leaf_cert.public_key_algorithm))
        }
    }
}

function rsa_pss_algorithm(opts: &rsa::PSSOptions) -> (s2av2pb::SignatureAlgorithm, Error) {
    when opts.hash_func() is {
        crypto::SHA256 => {
            return (s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_RSA_PSS_RSAE_SHA256, nil)
        }
        crypto::SHA384 => {
            return (s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_RSA_PSS_RSAE_SHA384, nil)
        }
        crypto::SHA512 => {
            return (s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_RSA_PSS_RSAE_SHA512, nil)
        }
        _ => {
            return (s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_UNSPECIFIED, fmt::errorf("unknown signature algorithm"))
        }
    }
}

function rsa_ppkcs1_algorithm(opts: crypto::SignerOpts) -> (s2av2pb::SignatureAlgorithm, Error) {
    when opts.hash_func() is {
        crypto::SHA256 => {
            return (s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_RSA_PKCS1_SHA256, nil)
        }
        crypto::SHA384 => {
            return (s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_RSA_PKCS1_SHA384, nil)
        }
        crypto::SHA512 => {
            return (s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_RSA_PKCS1_SHA512, nil)
        }
        _ => {
            return (s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_UNSPECIFIED, fmt::errorf("unknown signature algorithm"))
        }
    }
}

function ecdsa_algorithm(opts: crypto::SignerOpts) -> (s2av2pb::SignatureAlgorithm, Error) {
    when opts.hash_func() is {
        crypto::SHA256 => {
            return (s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_ECDSA_SECP256_R1_SHA256, nil)
        }
        crypto::SHA384 => {
            return (s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_ECDSA_SECP384_R1_SHA384, nil)
        }
        crypto::SHA512 => {
            return (s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_ECDSA_SECP521_R1_SHA512, nil)
        }
        _ => {
            return (s2av2pb::SIGNATURE_ALGORITHM_S2_A_SSL_SIGN_UNSPECIFIED, fmt::errorf("unknown signature algorithm"))
        }
    }
}
