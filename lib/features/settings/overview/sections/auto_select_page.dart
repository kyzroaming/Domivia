import 'package:dartx/dartx.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/router/dialog/dialog_notifier.dart';
import 'package:hiddify/features/proxy/active/active_proxy_notifier.dart';
import 'package:hiddify/features/settings/data/config_option_repository.dart';
import 'package:hiddify/features/settings/widget/preference_tile.dart';
import 'package:hiddify/singbox/model/singbox_config_enum.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:humanizer/humanizer.dart';
import 'package:material_ui/material_ui.dart';

/// Auto select: the goal the server is picked for, and how often the servers are tested, on one
/// page (#2522). It replaces the default proxy and balancer strategy settings of the routing page
/// and the URL test interval of the general page.
class AutoSelectPage extends ConsumerWidget {
  const AutoSelectPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final a = t.pages.settings.autoSelect;
    final theme = Theme.of(context);
    final mode = ref.watch(ConfigOptions.defaultProxy);
    return Scaffold(
      appBar: AppBar(title: Text(a.title)),
      body: ListView(
        children: [
          _Header(a.goal),
          RadioGroup<DefaultProxy>(
            groupValue: mode,
            onChanged: (value) async {
              if (value == null) return;
              await ref.read(mainOutboundsNotifierProvider.notifier).chooseAutoMode(value);
            },
            child: Column(
              children: [
                for (final choice in const [DefaultProxy.lowest, DefaultProxy.stable, DefaultProxy.firstAlive])
                  RadioListTile<DefaultProxy>.adaptive(
                    value: choice,
                    // the goal's icon first and the radio last, so the text lines up with the other rows
                    controlAffinity: ListTileControlAffinity.trailing,
                    secondary: Icon(choice.icon),
                    title: Text(choice.present(t)),
                    subtitle: Text(choice.describe(t)),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(a.manualNote, style: theme.textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 4),
      child: Text(text, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
    );
  }
}

extension DefaultProxyIcon on DefaultProxy {
  IconData get icon => switch (this) {
    DefaultProxy.lowest => Icons.bolt_rounded,
    DefaultProxy.stable => Icons.anchor_rounded,
    DefaultProxy.spread => Icons.call_split_rounded,
    DefaultProxy.firstAlive => Icons.looks_one_rounded,
    DefaultProxy.gaming => Icons.sports_esports_rounded,
    DefaultProxy.streaming => Icons.live_tv_rounded,
    DefaultProxy.speed => Icons.speed_rounded,
  };
}
