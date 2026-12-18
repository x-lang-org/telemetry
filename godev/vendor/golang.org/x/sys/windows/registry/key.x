// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build windows

// Package registry provides access to the Windows registry.
//
// Here is a simple example, opening a registry key and reading a string value from it.
//
//	k, err := registry.OpenKey(registry.LOCAL_MACHINE, `SOFTWARE\Microsoft\Windows NT\CurrentVersion`, registry.QUERY_VALUE)
//	if err != nil {
//		log.Fatal(err)
//	}
//	defer k.Close()
//
//	s, _, err := k.GetStringValue("SystemRoot")
//	if err != nil {
//		log.Fatal(err)
//	}
//	fmt.Printf("Windows system root is %q\n", s)

module registry

import io
import runtime
import syscall
import time

// Registry key security and access rights.
// See https://msdn.microsoft.com/en-us/library/windows/desktop/ms724878.aspx
// for details.
export const ALL_ACCESS = 0xf003f
export const CREATE_LINK = 0x00020
export const CREATE_SUB_KEY = 0x00004
export const ENUMERATE_SUB_KEYS = 0x00008
export const EXECUTE = 0x20019
export const NOTIFY = 0x00010
export const QUERY_VALUE = 0x00001
export const READ = 0x20019
export const SET_VALUE = 0x00002
export const WOW64_32_KEY = 0x00200
export const WOW64_64_KEY = 0x00100
export const WRITE = 0x20006

// Key is a handle to an open Windows registry key.
// Keys can be obtained by calling OpenKey; there are
// also some predefined root keys such as CURRENT_USER.
// Keys can be used directly in the Windows API.
export type Key = syscall::Handle

// Windows defines some predefined root keys that are always open.
// An application can use these keys as entry points to the registry.
// Normally these keys are used in OpenKey to open new keys,
// but they can also be used anywhere a Key is required.
export const CLASSES_ROOT = (syscall::HKEY_CLASSES_ROOT as Key)
export const CURRENT_USER = (syscall::HKEY_CURRENT_USER as Key)
export const LOCAL_MACHINE = (syscall::HKEY_LOCAL_MACHINE as Key)
export const USERS = (syscall::HKEY_USERS as Key)
export const CURRENT_CONFIG = (syscall::HKEY_CURRENT_CONFIG as Key)
export const PERFORMANCE_DATA = (syscall::HKEY_PERFORMANCE_DATA as Key)

// Close closes open key k.
export function (k: Key).close() -> Error {
    return syscall::reg_close_key((k as syscall::Handle))
}

// OpenKey opens a new key with path name relative to key k.
// It accepts any open key, including CURRENT_USER and others,
// and returns the new key and an error.
// The access parameter specifies desired access rights to the
// key to be opened.
export function open_key(k: Key, path: string, access: uint32) -> (Key, Error) {
    let (p, mutable err) = syscall::utf16_ptr_from_string(path)
    if err != nil {
        return (0, err)
    }
    let subkey: syscall::Handle = 0
    err = syscall::reg_open_key_ex((k as syscall::Handle), p, 0, access, &subkey)
    if err != nil {
        return (0, err)
    }
    return ((subkey as Key), nil)
}

// OpenRemoteKey opens a predefined registry key on another
// computer pcname. The key to be opened is specified by k, but
// can only be one of LOCAL_MACHINE, PERFORMANCE_DATA or USERS.
// If pcname is "", OpenRemoteKey returns local computer key.
export function open_remote_key(pcname: string, k: Key) -> (Key, Error) {
    let mutable err: Error = nil
    let mutable p: &uint16 = nil
    if pcname != "" {
        (p, err) = syscall::utf16_ptr_from_string("\\\\" + pcname)
        if err != nil {
            return (0, err)
        }
    }
    let remote_key: syscall::Handle = 0
    err = reg_connect_registry(p, (k as syscall::Handle), &remote_key)
    if err != nil {
        return (0, err)
    }
    return ((remote_key as Key), nil)
}

// ReadSubKeyNames returns the names of subkeys of key k.
// The parameter n controls the number of returned names,
// analogous to the way os.File.Readdirnames works.
export function (k: Key).read_sub_key_names(n: integer) -> ([string], Error) {
    runtime::lock_os_thread()
    defer runtime::unlock_os_thread()
    let mutable names = ([string])::with_length(0)
    let mutable buf = ([uint16])::with_length(256)
    {
        let mutable i = (0 as uint32)
        label 'loop_items:
        loop {
            if n > 0 {
                if names.length() == n {
                    return (names, nil)
                }
            }
            let mutable l = (buf.length() as uint32)
            loop {
                let err = syscall::reg_enum_key_ex((k as syscall::Handle), i, &buf[0], &l, nil, nil, nil, nil)
                if err == nil {
                    break
                }
                if err == syscall::ERROR_MORE_DATA {
                    l = ((2 * buf.length()) as uint32)
                    buf = ([uint16])::with_length(l)
                    continue
                }
                if err == ERROR_NO_MORE_ITEMS {
                    break 'loop_items
                }
                return (names, err)
            }
            names = names.appending(syscall::utf16_to_string(buf[..<l]))
            i += 1
        }
    }
    if n > names.length() {
        return (names, io::eof)
    }
    return (names, nil)
}

// CreateKey creates a key named path under open key k.
// CreateKey returns the new key and a boolean flag that reports
// whether the key already existed.
// The access parameter specifies the access rights for the key
// to be created.
export function create_key(k: Key, path: string, access: uint32) -> (Key, boolean, Error) {
    let mutable err: Error = nil
    _ = err
    let h: syscall::Handle = 0
    let d: uint32 = 0
    let mutable path_pointer: &uint16 = nil
    (path_pointer, err) = syscall::utf16_ptr_from_string(path)
    if err != nil {
        return (0, false, err)
    }
    err = reg_create_key_ex((k as syscall::Handle), path_pointer, 0, nil, REG_OPTION_NON_VOLATILE, access, nil, &h, &d)
    if err != nil {
        return (0, false, err)
    }
    return ((h as Key), d == REG_OPENED_EXISTING_KEY, nil)
}

// DeleteKey deletes the subkey path of key k and its values.
export function delete_key(k: Key, path: string) -> Error {
    let (path_pointer, err) = syscall::utf16_ptr_from_string(path)
    if err != nil {
        return err
    }
    return reg_delete_key((k as syscall::Handle), path_pointer)
}

// A KeyInfo describes the statistics of a key. It is returned by Stat.
export struct KeyInfo {
    export sub_key_count: uint32 `json:"SubKeyCount" xml:"SubKeyCount,xdefault"`,
    export max_sub_key_len: uint32 `json:"MaxSubKeyLen" xml:"MaxSubKeyLen,xdefault"`,
    export value_count: uint32 `json:"ValueCount" xml:"ValueCount,xdefault"`,
    export max_value_name_len: uint32 `json:"MaxValueNameLen" xml:"MaxValueNameLen,xdefault"`,
    export max_value_len: uint32 `json:"MaxValueLen" xml:"MaxValueLen,xdefault"`,
    last_write_time: syscall::Filetime,
}

// ModTime returns the key's last write time.
export function (ki: &KeyInfo).mod_time() -> time::Time {
    let (last_high, last_low) = (ki.last_write_time.high_date_time, ki.last_write_time.low_date_time)
    let hsec = ((last_high as uint64) << 32) + (last_low as uint64)
    let sec = ((hsec / 1e7) as int64) - 11644473600
    let nsec = ((hsec % 1e7) as int64) * 100
    return time::unix(sec, nsec)
}

// modTimeZero reports whether the key's last write time is zero.
function (ki: &KeyInfo).mod_time_zero() -> boolean {
    return (ki.last_write_time.low_date_time == 0) and (ki.last_write_time.high_date_time == 0)
}

// Stat retrieves information about the open key k.
export function (k: Key).stat() -> (&KeyInfo, Error) {
    let ki: KeyInfo = KeyInfo {}
    let err = syscall::reg_query_info_key((k as syscall::Handle), nil, nil, nil, &ki.sub_key_count, &ki.max_sub_key_len, nil, &ki.value_count, &ki.max_value_name_len, &ki.max_value_len, nil, &ki.last_write_time)
    if err != nil {
        return (nil, err)
    }
    return (&ki, nil)
}
