module extension

import "github.com/yuin/goldmark"

struct Gfm {
}

// GFM is an extension that provides Github Flavored markdown functionalities.
export let gfm = &Gfm {}

export function (e: &Gfm).extend(m: goldmark::Markdown) {
    linkify.extend(m)
    table.extend(m)
    strikethrough.extend(m)
    task_list.extend(m)
}
