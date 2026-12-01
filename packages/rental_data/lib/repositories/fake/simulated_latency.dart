/// Simulates network delay. With zero latency no Timer is created, so widget
/// tests (which use a fake clock) never wait for a clock nobody advances.
Future<void> simulateLatency(Duration latency) => latency == Duration.zero
    ? Future<void>.value()
    : Future<void>.delayed(latency);
