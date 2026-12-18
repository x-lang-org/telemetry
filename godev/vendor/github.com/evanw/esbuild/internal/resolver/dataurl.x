module resolver

import encoding.base64
import fmt
import net.url
import strings

export struct DataURL {
    mime_type: string,
    data: string,
    is_base64: boolean,
}

export function parse_data_url(url_1: string) -> (DataURL, boolean) {
    let mutable parsed: DataURL = DataURL {}
    _ = parsed
    let mutable ok: boolean = false
    _ = ok
    if strings::has_prefix(url_1, "data:") {
        {
            let comma = strings::index_byte(url_1, ',')
            if comma != -1 {
                parsed.mime_type = url_1["data:".length()..<comma]
                parsed.data = url_1[comma + 1..]
                if strings::has_suffix(parsed.mime_type, ";base64") {
                    parsed.mime_type = parsed.mime_type[..<parsed.mime_type.length() - ";base64".length()]
                    parsed.is_base64 = true
                }
                ok = true
            }
        }
    }
    return (parsed, ok)
}

export type MIMEType = uint8

export const MIME_TYPE_UNSUPPORTED: MIMEType = 0
export const MIME_TYPE_TEXT_CSS: MIMEType = 1
export const MIME_TYPE_TEXT_JAVA_SCRIPT: MIMEType = 2
export const MIME_TYPE_APPLICATION_JSON: MIMEType = 3

export function (parsed: DataURL).decode_mime_type() -> MIMEType {
    let mutable mime_type = parsed.mime_type
    {
        let semicolon = strings::index_byte(mime_type, ';')
        if semicolon != -1 {
            mime_type = mime_type[..<semicolon]
        }
    }
    when mime_type is {
        "text/css" => {
            return MIME_TYPE_TEXT_CSS
        }
        "text/javascript" => {
            return MIME_TYPE_TEXT_JAVA_SCRIPT
        }
        "application/json" => {
            return MIME_TYPE_APPLICATION_JSON
        }
        _ => {
            return MIME_TYPE_UNSUPPORTED
        }
    }
}

export function (parsed: DataURL).decode_data() -> (string, Error) {
    if parsed.is_base64 {
        let (bytes, err) = base64::std_encoding.decode_string(parsed.data)
        if err != nil {
            return ("", fmt::errorf("could not decode base64 data: %s", err.error()))
        }
        return ((bytes as string), nil)
    }
    let (content, err_1) = url::path_unescape(parsed.data)
    if err_1 != nil {
        return ("", fmt::errorf("could not decode percent-escaped data: %s", err_1.error()))
    }
    return (content, nil)
}
