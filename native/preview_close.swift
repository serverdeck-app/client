// Keep the window open until the Flutter termination delegate approves exit.
func previewShouldClose(requestTermination: () -> Void) -> Bool {
  requestTermination()
  return false
}
