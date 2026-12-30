import 'package:flutter_test/flutter_test.dart';
import 'package:museplay/core/debouncer.dart';

void main() {
  test('持续触发时只在停止输入后执行一次', () async {
    final debouncer = Debouncer(const Duration(milliseconds: 40));
    var count = 0;

    debouncer.run(() => count++);
    expect(debouncer.isPending, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 15));
    debouncer.run(() => count++);
    await Future<void>.delayed(const Duration(milliseconds: 15));
    debouncer.run(() => count++);
    expect(count, 0);

    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(count, 1);
    expect(debouncer.isPending, isFalse);
  });

  test('cancel 后不再执行', () async {
    final debouncer = Debouncer(const Duration(milliseconds: 30));
    var count = 0;
    debouncer.run(() => count++);
    debouncer.cancel();
    expect(debouncer.isPending, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(count, 0);
  });

  test('每次触发使用最新回调', () async {
    final debouncer = Debouncer(const Duration(milliseconds: 20));
    final log = <String>[];
    debouncer.run(() => log.add('旧'));
    debouncer.run(() => log.add('新'));
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(log, ['新']);
    debouncer.dispose();
  });
}
