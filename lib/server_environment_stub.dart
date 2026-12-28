/// Outside a browser there is no panel: tests pass their own function.
Future<String> fetchServerEnvironment(Uri health) async =>
    throw UnsupportedError('The panel runs in a browser only.');
