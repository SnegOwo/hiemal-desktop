import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('interest stack back pill: soft shadow over poster art', () {
    final src = File('lib/pages/animedetailed/intereststackwidget.dart')
        .readAsStringSync();
    final method =
        src.substring(src.indexOf('Widget _buildBackButton'));
    // Same shadow values as the bottom pill (bottomnavbar.dart).
    expect(method, contains('boxShadow'));
    expect(method, contains('Colors.black.withValues(alpha: .35)'));
    expect(method, contains('blurRadius: 18'));
    expect(method, contains('offset: const Offset(0, 6)'));
    expect(method, contains('borderRadius: HiemalShape.pill'));
    // Pill itself unchanged: flat FAB, back arrow, press-scale menu.
    expect(method, contains('elevation: 0'));
    expect(method, contains('Icons.arrow_back'));
    expect(method, contains('HiemalPressScale'));
  });
}
