import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/flavors.dart';

void main() {
  // Also run with --dart-define=WATTISEND_READ_ENABLED=false, which closes it.
  const closed = String.fromEnvironment('WATTISEND_READ_ENABLED') == 'false';

  test('WhatsApp is open on production unless the build closes it', () {
    FlavorConfig.flavor = Flavor.production;
    expect(FlavorConfig.whatsappEnabled, !closed);
    expect(FlavorConfig.wattisendOrigin, 'https://api.wattisend.com');
  });
}
