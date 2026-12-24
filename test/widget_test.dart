import 'package:flutter_test/flutter_test.dart';
import 'package:ibrix/app.dart';

void main() {
  test('Arabic and English labels are available', () {
    expect(const AppStrings(true).connectionTitle, 'تعذّر الاتصال بالإنترنت');
    expect(const AppStrings(false).connectionTitle, 'You’re offline');
    expect(const AppStrings(false).appName, 'IBRIX');
  });
}
