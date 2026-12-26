import "package:flutter_test/flutter_test.dart";
import "package:hiddify/core/localization/locale_preferences.dart";
import "package:hiddify/gen/translations.g.dart";

void main() {
  test("country to language", () {
    expect(localeForCountry("CN"), AppLocale.zhCn);
    expect(localeForCountry("TW"), AppLocale.zhTw);
    expect(localeForCountry("HK"), AppLocale.zhTw);
    expect(localeForCountry("SG"), AppLocale.zhTw);
    expect(localeForCountry("US"), AppLocale.en);
    expect(localeForCountry("DE"), AppLocale.de);
    expect(localeForCountry("JP"), AppLocale.en);
  });
}
