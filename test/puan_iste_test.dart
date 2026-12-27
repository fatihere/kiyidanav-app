import 'package:flutter_test/flutter_test.dart';
import 'package:kiyidanav/puan_iste.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late int acilan;
  final t0 = DateTime(2027, 1, 5, 8);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    acilan = 0;
    PuanIste.magazaPenceresi = () async {
      acilan++;
      return true;
    };
  });

  Future<void> oku(DateTime t, {bool uygun = true}) => PuanIste.raporOkundu(simdi: t, sorulabilir: () => uygun);

  test('ilk iki okumada sormaz, üçüncüde bir kez sorar', () async {
    await oku(t0);
    await oku(t0.add(const Duration(days: 1)));
    expect(acilan, 0);
    await oku(t0.add(const Duration(days: 2)));
    expect(acilan, 1);
    await oku(t0.add(const Duration(days: 3)));
    expect(acilan, 1);
  });

  test('yarım saat içindeki girişler tek okuma sayılır', () async {
    for (var i = 0; i < 5; i++) {
      await oku(t0.add(Duration(minutes: i * 5)));
    }
    expect(acilan, 0);
  });

  test('120 gün geçmeden yeniden sormaz', () async {
    for (var i = 0; i < 3; i++) {
      await oku(t0.add(Duration(days: i)));
    }
    await oku(t0.add(const Duration(days: 121)));
    expect(acilan, 1);
    await oku(t0.add(const Duration(days: 123)));
    expect(acilan, 2);
  });

  test('üstte başka sayfa varsa sonraki okumaya kalır', () async {
    for (var i = 0; i < 3; i++) {
      await oku(t0.add(Duration(days: i)), uygun: false);
    }
    expect(acilan, 0);
    await oku(t0.add(const Duration(days: 3)));
    expect(acilan, 1);
  });

  test('mağaza yoksa ya da hata verirse rapor etkilenmez, sonra yeniden denenir', () async {
    PuanIste.magazaPenceresi = () async => throw StateError('mağaza yok');
    for (var i = 0; i < 3; i++) {
      await oku(t0.add(Duration(days: i)));
    }
    PuanIste.magazaPenceresi = () async {
      acilan++;
      return true;
    };
    await oku(t0.add(const Duration(days: 3)));
    expect(acilan, 1);
  });
}
