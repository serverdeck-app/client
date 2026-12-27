var requested = 0
var visible = true
if previewShouldClose(requestTermination: { requested += 1 }) { visible = false }
precondition(requested == 1 && visible)
