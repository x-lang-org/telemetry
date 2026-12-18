/*
 *
 * Copyright 2022 gRPC authors.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

module googlecloud

import errors
import os.exec
import regexp
import strings

const WINDOWS_CHECK_COMMAND = "powershell.exe"
const WINDOWS_CHECK_COMMAND_ARGS = "Get-WmiObject -Class Win32_BIOS"
const POWERSHELL_OUTPUT_FILTER = "Manufacturer"
const WINDOWS_MANUFACTURER_REGEX = ":(.*)"

function manufacturer() -> ([byte], Error) {
    let cmd = exec::command(WINDOWS_CHECK_COMMAND, WINDOWS_CHECK_COMMAND_ARGS)
    let (out, err) = cmd.output()
    if err != nil {
        return (nil, err)
    }
    for line in strings::split(strings::trim_suffix((out as string), "\n"), "\n") {
        if strings::has_prefix(line, POWERSHELL_OUTPUT_FILTER) {
            let re = regexp::must_compile(WINDOWS_MANUFACTURER_REGEX)
            let mutable name = re.find_string(line)
            name = strings::trim_left(name, ":")
            return ((name as [byte]), nil)
        }
    }
    return (nil, errors::new("cannot determine the machine's manufacturer"))
}
