/// What the panel was built with. There are no defaults: a missing value stays
/// empty and blocks the panel.
class PanelSettings {
  const PanelSettings({required this.environment, required this.api});

  /// From `--dart-define-from-file=config/dev.json` or `config/prod.json`.
  static const fromBuild = PanelSettings(
    environment: String.fromEnvironment('ENVIRONMENT'),
    api: String.fromEnvironment('API'),
  );

  static const environments = ['development', 'production'];

  final String environment;
  final String api;

  /// Why these settings cannot be used, or null when they can.
  /// Never repeats the address: somebody could have put a password in it.
  String? problem({required bool release}) {
    if (environment.isEmpty) return 'ENVIRONMENT is not set.';
    if (!environments.contains(environment)) {
      return 'ENVIRONMENT must be development or production.';
    }
    if (api.isEmpty) return 'API is not set.';
    final uri = Uri.tryParse(api);
    if (uri == null ||
        !(uri.isScheme('http') || uri.isScheme('https')) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return 'API is not a server address such as https://api.example.org';
    }
    if ((release || environment == 'production') && !uri.isScheme('https')) {
      return 'API must start with https:// in production and in release builds.';
    }
    return null;
  }

  /// The address of a route, such as `/health`.
  Uri url(String path) =>
      Uri.parse('${api.replaceFirst(RegExp(r'/+$'), '')}$path');

  Uri get healthUrl => url('/health');
}
