// 1.20.1: mesajdaki bağlantılar doğru parçalanır
import 'package:flutter_test/flutter_test.dart';
import 'package:kiyidanav/linkli_metin.dart';

void main() {
  test('https, www ve kiyidanav.com bağlantıları ayrılır; noktalama dışarıda kalır', () {
    final p = LinkliMetin.parcala('Bak: https://www.kiyidanav.com/stanley?k=1. Ayrıca www.ornek.com ve kiyidanav.com/kamp!');
    final linkler = p.where((e) => e.$2 != null).map((e) => e.$2.toString()).toList();
    expect(linkler, ['https://www.kiyidanav.com/stanley?k=1', 'https://www.ornek.com', 'https://kiyidanav.com/kamp']);
    expect(p.map((e) => e.$1).join(), 'Bak: https://www.kiyidanav.com/stanley?k=1. Ayrıca www.ornek.com ve kiyidanav.com/kamp!');
  });
  test('bağlantısız metin tek parça', () {
    expect(LinkliMetin.parcala('Merhaba balıkçı').length, 1);
  });
}
