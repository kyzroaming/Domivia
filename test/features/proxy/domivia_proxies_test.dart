import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/features/connection/notifier/connection_notifier.dart';
import 'package:hiddify/features/proxy/active/active_proxy_notifier.dart';
import 'package:hiddify/features/proxy/data/proxy_data_providers.dart';
import 'package:hiddify/features/proxy/data/proxy_repository.dart';
import 'package:hiddify/features/proxy/model/proxy_entity.dart';
import 'package:hiddify/features/proxy/model/proxy_failure.dart';
import 'package:hiddify/features/proxy/widget/proxy_tile.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

OutboundInfo node(String tag, {String type = 'VLESS', String? display, bool group = false}) =>
    OutboundInfo(tag: tag, tagDisplay: display ?? tag, type: type, isGroup: group, urlTestDelay: 100);

final tcp = node('tcp-tag', display: 'TCP US Residential IP', type: 'VLESS · TCP · REALITY');
final udp = node('udp-tag', display: 'UDP US Residential IP', type: 'Hysteria2');
final fastest = node('lowest', type: 'URLTest', group: true);
final auto = node('balance', type: 'Balancer', group: true);

class _Repository implements ProxyRepository {
  final active = StreamController<Either<ProxyFailure, OutboundGroupList>>.broadcast();
  final selected = <(String, String)>[];

  @override
  Stream<Either<ProxyFailure, OutboundGroupList>> watchActiveProxies() => active.stream;

  @override
  Stream<Either<ProxyFailure, OutboundGroupList>> watchProxies() => Stream.value(
    right(
      OutboundGroupList(
        items: [
          OutboundGroup(tag: 'select', selected: 'balance', items: [fastest, auto, tcp, udp]),
        ],
      ),
    ),
  );

  @override
  TaskEither<ProxyFailure, Unit> selectProxy(String groupTag, String outboundTag) {
    selected.add((groupTag, outboundTag));
    return TaskEither.right(unit);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  group('Domivia proxies list', () {
    test('Fastest and Auto are hidden, TCP above UDP', () {
      final shown = domiviaDisplayProxies([fastest, auto, udp, tcp]);
      expect(shown.map((e) => e.tag), ['tcp-tag', 'udp-tag']);
    });

    test("a routing rule's auto groups are hidden too", () {
      final ruleFastest = node('lowest §rule-1§', display: 'lowest', group: true);
      expect(domiviaDisplayProxies([ruleFastest, tcp, udp]).map((e) => e.tag), ['tcp-tag', 'udp-tag']);
    });

    test('the UDP node is the default while an auto group is selected', () {
      for (final selected in ['lowest', 'balance', '']) {
        final group = OutboundGroup(tag: 'select', selected: selected, items: [fastest, auto, tcp, udp]);
        expect(domiviaDefaultUdpTag(group), 'udp-tag', reason: 'selected=$selected');
      }
    });

    test('a node picked by hand is never overridden', () {
      for (final selected in ['tcp-tag', 'udp-tag']) {
        final group = OutboundGroup(tag: 'select', selected: selected, items: [fastest, auto, tcp, udp]);
        expect(domiviaDefaultUdpTag(group), isNull, reason: 'selected=$selected');
      }
    });

    test('the UDP node is found by protocol even under another name', () {
      final renamed = node('x', display: 'US Residential IP', type: 'Hysteria2');
      final group = OutboundGroup(tag: 'select', selected: 'balance', items: [auto, tcp, renamed]);
      expect(domiviaDefaultUdpTag(group), 'x');
    });
  });

  group('Domivia default selection', () {
    late _Repository repository;
    late ProviderContainer container;

    Future<void> open(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({'haptic_feedback': false});
      repository = _Repository();
      container = ProviderContainer(
        overrides: [
          serviceRunningProvider.overrideWithValue(true),
          proxyRepositoryProvider.overrideWithValue(repository),
          translationsProvider.overrideWith((ref) => AppLocale.en.build()),
        ],
      );
      addTearDown(container.dispose);
      await tester.runAsync(() => container.read(sharedPreferencesProvider.future));
      await tester.runAsync(() => container.read(translationsProvider.future));
      container.listen(mainOutboundsNotifierProvider, (_, _) {});
      await tester.pump();
    }

    Future<void> emitActive(WidgetTester tester, OutboundInfo picked, String selected) async {
      repository.active.add(
        right(
          OutboundGroupList(
            items: [
              OutboundGroup(tag: 'select', selected: selected, items: [picked]),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }

    testWidgets('connecting on Auto moves the selection to the UDP node once', (tester) async {
      await open(tester);
      await emitActive(tester, auto, 'balance');
      expect(repository.selected, [('select', 'udp-tag')]);
      // the core streams the same pick again before it applies: no second move
      await emitActive(tester, auto, 'balance');
      expect(repository.selected, [('select', 'udp-tag')]);
    });

    testWidgets('connecting on the TCP node leaves the selection alone', (tester) async {
      await open(tester);
      await emitActive(tester, tcp, 'tcp-tag');
      expect(repository.selected, isEmpty);
    });

    testWidgets('the UDP row shows its full name and no Insecure mark', (tester) async {
      await open(tester);
      final insecureUdp = node('udp-tag', display: 'UDP US Residential IP', type: 'Hysteria2')
        ..insecureReason = 'tls_insecure';
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(body: ProxyTile(insecureUdp, selected: true, onTap: () {})),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('UDP US Residential IP'), findsOneWidget);
      expect(find.textContaining('Insecure'), findsNothing);
      expect(find.byIcon(Icons.lock_open_rounded), findsNothing);
    });
  });
}
