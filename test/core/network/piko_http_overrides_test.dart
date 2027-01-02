import 'package:flutter_test/flutter_test.dart';
import 'package:piko/core/network/piko_http_overrides.dart';

void main() {
  test('PikoHttpOverrides caps connections per host and idle timeout', () {
    final overrides = PikoHttpOverrides();
    final client = overrides.createHttpClient(null);
    addTearDown(() => client.close(force: true));

    expect(
      client.maxConnectionsPerHost,
      PikoHttpOverrides.defaultMaxConnectionsPerHost,
    );
    expect(client.maxConnectionsPerHost, 6);
    expect(client.idleTimeout, PikoHttpOverrides.defaultIdleTimeout);
    expect(client.idleTimeout, const Duration(seconds: 6));
    expect(client.autoUncompress, isTrue);
  });
}
