//x:build darwin || freebsd || linux

module fs

import time
import "golang.org/x/sys/unix"

function mod_key(path: string) -> (ModKey, Error) {
    let stat = unix::Stat_t {}
    {
        let err = unix::stat(path, &stat)
        if err != nil {
            return (ModKey {}, err)
        }
    }
    if (stat.mtim.sec == 0) and (stat.mtim.nsec == 0) {
        return (ModKey {}, mod_key_unusable)
    }
    let (now, err_1) = unix::time_to_timespec(time::now())
    if err_1 != nil {
        return (ModKey {}, err_1)
    }
    let mtime_sec = stat.mtim.sec + MOD_KEY_SAFETY_GAP
    if (mtime_sec > now.sec) or ((mtime_sec == now.sec) and (stat.mtim.nsec > now.nsec)) {
        return (ModKey {}, mod_key_unusable)
    }
    return (ModKey { inode: stat.ino, size: stat.size, mtime_sec: (stat.mtim.sec as int64), mtime_nsec: (stat.mtim.nsec as int64), mode: (stat.mode as uint32), uid: stat.uid }, nil)
}
