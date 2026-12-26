import 'package:hiddify/core/haptic/haptic_service.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/preferences/general_preferences.dart';
import 'package:hiddify/features/auto_start/notifier/auto_start_notifier.dart';
import 'package:hiddify/features/common/general_pref_tiles.dart';
import 'package:hiddify/features/hotkeys/widget/hotkeys_section.dart';
import 'package:hiddify/hiddifycore/core_interface/core_interface_mobile.dart';
import 'package:hiddify/utils/utils.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class GeneralPage extends HookConsumerWidget {
  const GeneralPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;

    return Scaffold(
      appBar: AppBar(title: Text(t.pages.settings.general.title)),
      body: ListView(
        children: [
          const LocalePrefTile(),
          const ThemeModePrefTile(),
          if (PlatformUtils.isAndroid) ...[
            SwitchListTile.adaptive(
              title: Text(t.pages.settings.general.dynamicNotification),
              secondary: const Icon(Icons.speed_rounded),
              value: ref.watch(Preferences.dynamicNotification),
              onChanged: ref.read(Preferences.dynamicNotification.notifier).update,
            ),
            SwitchListTile.adaptive(
              title: Text(t.pages.settings.general.hapticFeedback),
              secondary: const Icon(Icons.vibration_rounded),
              value: ref.watch(hapticServiceProvider),
              onChanged: ref.read(hapticServiceProvider.notifier).updatePreference,
            ),
          ],
          if (PlatformUtils.isIOS)
            SwitchListTile.adaptive(
              title: Text(t.pages.settings.general.alwaysOnVpn),
              secondary: const Icon(Icons.vpn_lock_rounded),
              value: ref.watch(Preferences.alwaysOnVpn),
              onChanged: (value) async {
                await ref.read(Preferences.alwaysOnVpn.notifier).update(value);
                await CoreInterfaceMobile.methodChannel.invokeMethod("set_always_on", value);
              },
            ),
          if (PlatformUtils.isDesktop) ...[
            const ClosingPrefTile(),
            SwitchListTile.adaptive(
              title: Text(t.pages.settings.general.autoStart),
              secondary: const Icon(Icons.auto_mode_rounded),
              value: ref.watch(autoStartNotifierProvider).asData!.value,
              onChanged: (value) async => value
                  ? await ref.read(autoStartNotifierProvider.notifier).enable()
                  : await ref.read(autoStartNotifierProvider.notifier).disable(),
            ),
            SwitchListTile.adaptive(
              title: Text(t.pages.settings.general.silentStart),
              secondary: const Icon(Icons.visibility_off_rounded),
              value: ref.watch(Preferences.silentStart),
              onChanged: ref.read(Preferences.silentStart.notifier).update,
            ),
            SwitchListTile.adaptive(
              title: Text(
                PlatformUtils.isMacOS ? t.pages.settings.general.keepInDock : t.pages.settings.general.keepInTaskbar,
              ),
              subtitle: Text(t.pages.settings.general.keepInDockMsg),
              secondary: const Icon(Icons.push_pin_rounded),
              value: ref.watch(Preferences.keepInDock),
              onChanged: ref.read(Preferences.keepInDock.notifier).update,
            ),
          ],
          // last: it has a header of its own, which the tiles after it would seem to be under
          if (PlatformUtils.isDesktop) const HotkeysSection(),
        ],
      ),
    );
  }
}
