import 'package:flutter_test/flutter_test.dart';
import 'package:esterahaati/main.dart';

void main() {
  testWidgets('shows the Esterahti welcome screen', (tester) async {
    await tester.pumpWidget(const EsterahtiApp());
    expect(find.text('استراحتي'), findsOneWidget);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    expect(find.text('إنشاء حساب جديد'), findsOneWidget);
  });
}
