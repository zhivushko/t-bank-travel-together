import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('renders trip expenses preview screen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(TravelTogetherApp(prefs: prefs));
    await tester.pumpAndSettle();

    expect(find.text('Сочи'), findsOneWidget);
    expect(find.text('Расходы'), findsOneWidget);
    expect(find.text('Итоговые расходы'), findsOneWidget);
    expect(find.text('Отель Бархатные сезоны'), findsOneWidget);
    expect(find.text('⚠️ Спорный расход'), findsOneWidget);
  });
}
