// Copyright 2022 Google LLC.
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     https://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

// Package client is a cross-platform client for the signer binary (a.k.a."EnterpriseCertSigner").
//
// The signer binary is OS-specific, but exposes a standard set of APIs for the client to use.

module client

import crypto
import crypto.ecdsa
import crypto.rsa
import crypto.x509
import encoding.gob
import errors
import fmt
import io
import net.rpc
import os
import os.exec
import "github.com/googleapis/enterprise-certificate-proxy/client/util"

const SIGN_API = "EnterpriseCertSigner.Sign"

const CERTIFICATE_CHAIN_API = "EnterpriseCertSigner.CertificateChain"

const PUBLIC_KEY_API = "EnterpriseCertSigner.Public"

const ENCRYPT_API = "EnterpriseCertSigner.Encrypt"

const DECRYPT_API = "EnterpriseCertSigner.Decrypt"

// A Connection wraps a pair of unidirectional streams as an io.ReadWriteCloser.
export struct Connection {
    export io::ReadCloser,
    export io::WriteCloser,
}

// Close closes c's underlying ReadCloser and WriteCloser.
export function (c: &Connection).close() -> Error {
    let rerr = c.ReadCloser.close()
    let werr = c.WriteCloser.close()
    if rerr != nil {
        return rerr
    }
    return werr
}

function init() {
    gob::register(crypto::SHA256)
    gob::register(crypto::SHA384)
    gob::register(crypto::SHA512)
    gob::register(&rsa::PSSOptions {})
    gob::register(&rsa::OAEPOptions {})
}

// SignArgs contains arguments for a Sign API call.
export struct SignArgs {
    export digest: [byte] `json:"Digest" xml:"Digest,xdefault"`,
    export opts: crypto::SignerOpts `json:"Opts" xml:"Opts,xdefault"`,
}

// EncryptArgs contains arguments for an Encrypt API call.
export struct EncryptArgs {
    export plaintext: [byte] `json:"Plaintext" xml:"Plaintext,xdefault"`,
    export opts: any `json:"Opts" xml:"Opts,xdefault"`,
}

// DecryptArgs contains arguments to for a Decrypt API call.
export struct DecryptArgs {
    export ciphertext: [byte] `json:"Ciphertext" xml:"Ciphertext,xdefault"`,
    export opts: crypto::DecrypterOpts `json:"Opts" xml:"Opts,xdefault"`,
}

// Key implements credential.Credential by holding the executed signer subprocess.
export struct Key {
    cmd: &exec::Cmd,
    client: &rpc::Client,
    public_key: crypto::PublicKey,
    chain: [[byte]],
}

// CertificateChain returns the credential as a raw X509 cert chain. This contains the public key.
export function (k: &Key).certificate_chain() -> [[byte]] {
    return k.chain
}

// Close closes the RPC connection and kills the signer subprocess.
// Call this to free up resources when the Key object is no longer needed.
export function (k: &Key).close() -> Error {
    {
        let err = k.cmd.process.kill()
        if err != nil {
            return fmt::errorf("failed to kill signer process: %w", err)
        }
    }
    _ = k.cmd.wait()
    {
        let err_1 = k.client.close()
        if err_1.error() != "close |0: file already closed" {
            return fmt::errorf("failed to close RPC connection: %w", err_1)
        }
    }
    return nil
}

// Public returns the public key for this Key.
export function (k: &Key).public() -> crypto::PublicKey {
    return k.public_key
}

// Sign signs a message digest, using the specified signer opts. Implements crypto.Signer interface.
export function (k: &Key).sign(_: io::Reader, digest: [byte], opts: crypto::SignerOpts) -> ([byte], Error) {
    let mutable signed: [byte] = nil
    _ = signed
    let mutable err: Error = nil
    _ = err
    if (opts != nil) and (opts.hash_func() != 0) and (digest.length() != opts.hash_func().size()) {
        return (nil, fmt::errorf("Digest length of %v bytes does not match Hash function size of %v bytes", digest.length(), opts.hash_func().size()))
    }
    err = k.client.call(SIGN_API, SignArgs { digest: digest, opts: opts }, &signed)
    return (signed, err)
}

// Encrypt encrypts a plaintext msg into ciphertext, using the specified encrypt opts.
export function (k: &Key).encrypt(_: io::Reader, msg: [byte], opts: any) -> ([byte], Error) {
    let mutable ciphertext: [byte] = nil
    _ = ciphertext
    let mutable err: Error = nil
    _ = err
    err = k.client.call(ENCRYPT_API, EncryptArgs { plaintext: msg, opts: opts }, &ciphertext)
    return (ciphertext, err)
}

// Decrypt decrypts a ciphertext msg into plaintext, using the specified decrypter opts. Implements crypto.Decrypter interface.
export function (k: &Key).decrypt(_: io::Reader, msg: [byte], opts: crypto::DecrypterOpts) -> ([byte], Error) {
    let mutable plaintext: [byte] = nil
    _ = plaintext
    let mutable err: Error = nil
    _ = err
    err = k.client.call(DECRYPT_API, DecryptArgs { ciphertext: msg, opts: opts }, &plaintext)
    return (plaintext, err)
}

// ErrCredUnavailable is a sentinel error that indicates ECP Cred is unavailable,
// possibly due to missing config or missing binary path.
export let err_cred_unavailable = errors::new("Cred is unavailable")

// Cred spawns a signer subprocess that listens on stdin/stdout to perform certificate
// related operations, including signing messages with the private key.
//
// The signer binary path is read from the specified configFilePath, if provided.
// Otherwise, use the default config file path.
//
// The config file also specifies which certificate the signer should use.
export function cred(mutable config_file_path: string) -> (&Key, Error) {
    if config_file_path == "" {
        let env_file_path = util::get_config_file_path_from_env()
        if env_file_path != "" {
            config_file_path = env_file_path
        } else {
            config_file_path = util::get_default_config_file_path()
        }
    }
    let (enterprise_cert_signer_path, mutable err) = util::load_signer_binary_path(config_file_path)
    if err != nil {
        if errors::is(err, util::err_config_unavailable) {
            return (nil, err_cred_unavailable)
        }
        return (nil, err)
    }
    let mutable k = &Key { cmd: exec::command(enterprise_cert_signer_path, config_file_path) }
    k.cmd.stderr = os::stderr
    let (kin, _tmp) = k.cmd.stdin_pipe()
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    let (kout, _tmp_1) = k.cmd.stdout_pipe()
    err = _tmp_1
    if err != nil {
        return (nil, err)
    }
    k.client = rpc::new_client(&Connection { ReadCloser: kout, WriteCloser: kin })
    {
        let mutable err_1 = k.cmd.start()
        if err_1 != nil {
            return (nil, fmt::errorf("starting enterprise cert signer subprocess: %w", err_1))
        }
    }
    {
        let mutable err_2 = k.client.call(CERTIFICATE_CHAIN_API, struct {} {}, &k.chain)
        if err_2 != nil {
            return (nil, fmt::errorf("failed to retrieve certificate chain: %w", err_2))
        }
    }
    let public_key_bytes: [byte] = nil
    {
        let mutable err_3 = k.client.call(PUBLIC_KEY_API, struct {} {}, &public_key_bytes)
        if err_3 != nil {
            return (nil, fmt::errorf("failed to retrieve public key: %w", err_3))
        }
    }
    let (public_key, _tmp_2) = x509::parse_pkix_public_key(public_key_bytes)
    err = _tmp_2
    if err != nil {
        return (nil, fmt::errorf("failed to parse public key: %w", err))
    }
    let mutable ok: boolean = false
    (k.public_key, ok) = assert_as<crypto::PublicKey>(public_key)
    if not ok {
        return (nil, fmt::errorf("invalid public key type: %T", public_key))
    }
    when k.public_key is {
        &rsa::PublicKey as pub => {
            if pub.size() < 256 {
                return (nil, fmt::errorf("RSA modulus size is less than 2048 bits: %v", pub.size() * 8))
            }
        }
        &ecdsa::PublicKey => {
        }
        _ => {
            let pub = k.public_key
            return (nil, fmt::errorf("unsupported public key type: %v", pub))
        }
    }
    return (k, nil)
}
