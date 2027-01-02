import 'dart:io';

/// Global desktop HTTP client defaults capping concurrent TLS sockets per host
/// and shortening idle keep-alive lifetimes so multi-server image bursts do not
/// leave dozens of idle BoringSSL buffers retained in native memory.
class PikoHttpOverrides extends HttpOverrides {
  PikoHttpOverrides({
    this.maxConnectionsPerHost = defaultMaxConnectionsPerHost,
    this.idleTimeout = defaultIdleTimeout,
  });

  static const int defaultMaxConnectionsPerHost = 6;
  static const Duration defaultIdleTimeout = Duration(seconds: 6);

  final int maxConnectionsPerHost;
  final Duration idleTimeout;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.maxConnectionsPerHost = maxConnectionsPerHost;
    client.idleTimeout = idleTimeout;
    client.autoUncompress = true;
    return client;
  }
}
