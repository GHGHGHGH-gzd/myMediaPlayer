import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:museplay/core/theme.dart';
import 'package:museplay/ui/pages/splash_page.dart';

void main() {
  testWidgets('SplashPage 启动失败时展示错误信息并可重试', (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: SplashPage(
          errorMessage: '初始化失败，请重试',
          onRetry: () => retries++,
        ),
      ),
    );

    expect(find.text('MusePlay'), findsOneWidget);
    expect(find.text('初始化失败，请重试'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.tap(find.text('重新加载'));
    await tester.pump();
    expect(retries, 1);
  });

  testWidgets('SplashPage 加载态展示进度指示器', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const SplashPage(),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('重新加载'), findsNothing);
  });
}
