module api

import fmt
import math.rand
import os
import sync
import sync.atomic
import time
import "github.com/evanw/esbuild/internal/fs"
import "github.com/evanw/esbuild/internal/logger"
import "github.com/evanw/esbuild/internal/resolver"

// The time to wait between watch intervals
const WATCH_INTERVAL_SLEEP = 100 * time::MILLISECOND

// The maximum number of recently-edited items to check every interval
const MAX_RECENT_ITEM_COUNT = 16

// The minimum number of non-recent items to check every interval
const MIN_ITEM_COUNT_PER_ITER = 64

// The maximum number of intervals before a change is detected
const MAX_INTERVALS_BEFORE_UPDATE = 20

struct Watcher {
    data: fs::WatchData,
    fs: fs::FS,
    rebuild: () -> fs::WatchData,
    recent_items: [string],
    items_to_scan: [string],
    mutex: sync::Mutex,
    items_per_iteration: integer,
    should_stop: int32,
    stop_wait_group: sync::WaitGroup,
}

function (mutable w: &Watcher).set_watch_data(data: fs::WatchData) {
    defer w.mutex.unlock()
    w.mutex.lock()
    w.data = data
    w.items_to_scan = w.items_to_scan[..<0]
    let mutable end = 0
    for path in w.recent_items {
        if data.paths[path] != nil {
            w.recent_items[end] = path
            end += 1
        }
    }
    w.recent_items = w.recent_items[..<end]
}

function (w: &Watcher).start(log_level: logger::LogLevel, use_color: logger::UseColor) {
    w.stop_wait_group.add(1)
    concurrently { function() {
        let should_log = (log_level == logger::LEVEL_INFO) or (log_level == logger::LEVEL_DEBUG) or (log_level == logger::LEVEL_VERBOSE)
        if should_log {
            logger::print_text_with_color(os::stderr, use_color, function(colors: logger::Colors) -> string {
                return fmt::sprintf("%s[watch] build finished, watching for changes...%s\n", colors.dim, colors.reset)
            })
        }
        while atomic::load_int32(&w.should_stop) == 0 {
            time::sleep(WATCH_INTERVAL_SLEEP)
            {
                let abs_path = w.try_to_find_dirty_path()
                if abs_path != "" {
                    if should_log {
                        logger::print_text_with_color(os::stderr, use_color, function(colors_1: logger::Colors) -> string {
                            let pretty_path = resolver::pretty_path(w.fs, logger::Path { text: abs_path, namespace: "file" })
                            return fmt::sprintf("%s[watch] build started (change: %q)%s\n", colors_1.dim, pretty_path, colors_1.reset)
                        })
                    }
                    w.set_watch_data(w.rebuild())
                    if should_log {
                        logger::print_text_with_color(os::stderr, use_color, function(colors_2: logger::Colors) -> string {
                            return fmt::sprintf("%s[watch] build finished%s\n", colors_2.dim, colors_2.reset)
                        })
                    }
                }
            }
        }
        w.stop_wait_group.done()
    }() }
}

function (w: &Watcher).stop() {
    atomic::store_int32(&w.should_stop, 1)
    w.stop_wait_group.wait()
}

function (mutable w: &Watcher).try_to_find_dirty_path() -> string {
    defer w.mutex.unlock()
    w.mutex.lock()
    if w.items_to_scan.length() == 0 {
        let mutable items = w.items_to_scan[..<0]
        for (path, _) in w.data.paths {
            items = items.appending(path)
        }
        rand::seed(time::now().unix_nano())
        {
            let mutable i = ((items.length() - 1) as int32)
            while i > 0 {
                let j = rand::int31n(i + 1)
                (items[i], items[j]) = (items[j], items[i])
                i -= 1
            }
        }
        w.items_to_scan = items
        let mutable per_iter = ((items.length() + MAX_INTERVALS_BEFORE_UPDATE) - 1) / MAX_INTERVALS_BEFORE_UPDATE
        if per_iter < MIN_ITEM_COUNT_PER_ITER {
            per_iter = MIN_ITEM_COUNT_PER_ITER
        }
        w.items_per_iteration = per_iter
    }
    for (i_1, path_1) in w.recent_items {
        {
            let dirty_path = w.data.paths[path_1]()
            if dirty_path != "" {
                w.recent_items[i_1..].copy_from(w.recent_items[i_1 + 1..])
                w.recent_items[w.recent_items.length() - 1] = path_1
                return dirty_path
            }
        }
    }
    let mutable remaining_count = w.items_to_scan.length() - w.items_per_iteration
    if remaining_count < 0 {
        remaining_count = 0
    }
    let (to_check, remaining) = (w.items_to_scan[remaining_count..], w.items_to_scan[..<remaining_count])
    w.items_to_scan = remaining
    for path_2 in to_check {
        {
            let dirty_path_1 = w.data.paths[path_2]()
            if dirty_path_1 != "" {
                w.recent_items = w.recent_items.appending(path_2)
                if w.recent_items.length() > MAX_RECENT_ITEM_COUNT {
                    w.recent_items.copy_from(w.recent_items[1..])
                    w.recent_items = w.recent_items[..<MAX_RECENT_ITEM_COUNT]
                }
                return dirty_path_1
            }
        }
    }
    return ""
}
