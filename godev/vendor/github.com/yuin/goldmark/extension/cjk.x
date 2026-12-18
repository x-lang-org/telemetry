module extension

import "github.com/yuin/goldmark"
import "github.com/yuin/goldmark/parser"
import "github.com/yuin/goldmark/renderer/html"

// A CJKOption sets options for CJK support mostly for HTML based renderers.
export type CJKOption = (&Cjk) -> unit

// WithEastAsianLineBreaks is a functional option that indicates whether softline breaks
// between east asian wide characters should be ignored.
export function with_east_asian_line_breaks() -> CJKOption {
    return function(mutable c: &Cjk) {
        c.east_asian_line_breaks = true
    }
}

// WithEscapedSpace is a functional option that indicates that a '\' escaped half-space(0x20) should not be rendered.
export function with_escaped_space() -> CJKOption {
    return function(mutable c: &Cjk) {
        c.escaped_space = true
    }
}

struct Cjk {
    export east_asian_line_breaks: boolean `json:"EastAsianLineBreaks" xml:"EastAsianLineBreaks,xdefault"`,
    export escaped_space: boolean `json:"EscapedSpace" xml:"EscapedSpace,xdefault"`,
}

export let cjk = new_cjk(with_east_asian_line_breaks(), with_escaped_space())

// NewCJK returns a new extension with given options.
export function new_cjk(opts: [CJKOption]...) -> goldmark::Extender {
    let e = &Cjk {}
    for opt in opts {
        opt(e)
    }
    return e
}

export function (e: &Cjk).extend(m: goldmark::Markdown) {
    if e.east_asian_line_breaks {
        m.renderer().add_options(html::with_east_asian_line_breaks())
    }
    if e.escaped_space {
        m.renderer().add_options(html::with_writer(html::new_writer(html::with_escaped_space())))
        m.parser().add_options(parser::with_escaped_space())
    }
}
