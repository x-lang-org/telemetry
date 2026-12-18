//x:build !darwin && !freebsd && !linux

module fs

import os
import time

let mutable zero_time: time::Time

function mod_key(path: string) -> (ModKey, Error) {
    let (info, err) = os::stat(path)
    if err != nil {
        return (ModKey {}, err)
    }
    let mtime = info.mod_time()
    if (mtime == zero_time) or (mtime.unix() == 0) {
        return (ModKey {}, mod_key_unusable)
    }
    if mtime.add(MOD_KEY_SAFETY_GAP * time::SECOND).after(time::now()) {
        return (ModKey {}, mod_key_unusable)
    }
    return (ModKey { size: info.size(), mtime_sec: mtime.unix(), mode: (info.mode() as uint32) }, nil)
}
