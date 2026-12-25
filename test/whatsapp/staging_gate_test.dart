import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/flavors.dart';

void main() {
  test('WhatsApp pilot stays disabled on staging', () {
    FlavorConfig.flavor = Flavor.staging;
    expect(FlavorConfig.whatsappEnabled, isFalse);
    expect(FlavorConfig.wattisendOrigin, 'https://api-dev.wattisend.com');
  });
}
