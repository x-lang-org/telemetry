module ast

import fmt
import "github.com/yuin/goldmark/ast" as gast

// A TaskCheckBox struct represents a checkbox of a task list.
export struct TaskCheckBox {
    export gast::BaseInline,
    export is_checked: boolean `json:"IsChecked" xml:"IsChecked,xdefault"`,
}

// Dump implements Node.Dump.
export function (n: &TaskCheckBox).dump(source: [byte], level: integer) {
    let m = ({string: string}) { "Checked": fmt::sprintf("%v", n.is_checked) }
    gast::dump_helper(n, source, level, m, nil)
}

// KindTaskCheckBox is a NodeKind of the TaskCheckBox node.
export let kind_task_check_box = gast::new_node_kind("TaskCheckBox")

// Kind implements Node.Kind.
export function (n: &TaskCheckBox).kind() -> gast::NodeKind {
    return kind_task_check_box
}

// NewTaskCheckBox returns a new TaskCheckBox node.
export function new_task_check_box(checked: boolean) -> &TaskCheckBox {
    return &TaskCheckBox { is_checked: checked }
}
