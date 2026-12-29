import 'transport.dart';

/// Outside a browser there is no panel: tests pass their own function.
Future<ApiResponse> sendRequest(ApiRequest request) async =>
    throw UnsupportedError('The panel runs in a browser only.');

void openInNewTab(Uri url) =>
    throw UnsupportedError('The panel runs in a browser only.');

Future<PickedFile?> pickFile(String accept) async =>
    throw UnsupportedError('The panel runs in a browser only.');
