import Testing

/// Wait for something to become true, for up to five seconds.
@MainActor
func wait(
    for what: Comment, sourceLocation: SourceLocation = #_sourceLocation, until condition: () -> Bool
) async throws {
    for _ in 0..<500 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
    try #require(condition(), what, sourceLocation: sourceLocation)
}
