import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:hiddify/core/app_info/app_info_provider.dart';
import 'package:hiddify/core/diagnostics/domivia_diag.dart';
import 'package:hiddify/core/directories/directories_provider.dart';
import 'package:hiddify/core/localization/locale_preferences.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/core/model/failures.dart';
import 'package:hiddify/core/notification/in_app_notification_controller.dart';
import 'package:hiddify/core/router/dialog/dialog_notifier.dart';
import 'package:hiddify/core/widget/adaptive_icon.dart';
import 'package:hiddify/features/about/widget/build_versions.dart';
import 'package:hiddify/features/app_update/notifier/app_update_notifier.dart';
import 'package:hiddify/features/app_update/notifier/app_update_state.dart';
import 'package:hiddify/features/intro/widget/domivia_agreement.dart';
import 'package:hiddify/gen/assets.gen.dart';
import 'package:hiddify/utils/utils.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class AboutPage extends HookConsumerWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final appInfo = ref.watch(appInfoProvider).requireValue;
    final appUpdate = ref.watch(appUpdateNotifierProvider);
    final reporting = useState(false);

    ref.listen(appUpdateNotifierProvider, (_, next) async {
      if (!context.mounted) return;
      switch (next) {
        case AppUpdateStateAvailable(:final versionInfo) || AppUpdateStateIgnored(:final versionInfo):
          return await ref
              .read(dialogNotifierProvider.notifier)
              .showNewVersion(currentVersion: appInfo.presentVersion, newVersion: versionInfo, canIgnore: false);
        case AppUpdateStateError(:final error):
          return ref.read(inAppNotificationControllerProvider).showErrorToast(t.presentShortError(error));
        case AppUpdateStateNotAvailable():
          return ref.read(inAppNotificationControllerProvider).showSuccessToast(t.pages.about.notAvailableMsg);
        default:
          break;
      }
    });

    final conditionalTiles = [
      if (appInfo.release.allowCustomUpdateChecker)
        ListTile(
          title: Text(t.pages.about.checkForUpdate),
          trailing: switch (appUpdate) {
            AppUpdateStateChecking() => const SizedBox(width: 24, height: 24, child: CircularProgressIndicator()),
            _ => const Icon(Icons.sync_rounded),
          },
          // Domivia: check our own update sources in the app; the
          // listener above shows the new-version dialog or the result.
          onTap: () => ref.read(appUpdateNotifierProvider.notifier).check(),
        ),
      if (PlatformUtils.isDesktop)
        ListTile(
          title: Text(t.pages.about.openWorkingDir),
          trailing: const Icon(Icons.folder_open_rounded),
          onTap: () async {
            final path = ref.watch(appDirectoriesProvider).requireValue.workingDir.uri;
            await UriUtils.tryLaunch(path);
          },
        ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(t.pages.about.title),
        actions: [
          PopupMenuButton(
            icon: Icon(AdaptiveIcon(context).more),
            itemBuilder: (context) {
              return [
                PopupMenuItem(
                  child: Text(t.common.addToClipboard),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: appInfo.format()));
                  },
                ),
              ];
            },
          ),
          const Gap(8),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Assets.images.logo.svg(width: 72, height: 72),
                  const Gap(16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.common.appTitle, style: Theme.of(context).textTheme.titleLarge),
                      const Gap(2),
                      Text("KYZRoaming", style: Theme.of(context).textTheme.titleSmall),
                      Text("铠泽漫游", style: Theme.of(context).textTheme.titleSmall),
                      const Gap(4),
                      Text("${t.common.version} ${appInfo.presentVersion}"),
                      const Gap(2),
                      const BuildVersions(),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SliverList(
            delegate: SliverChildListDelegate([
              ...conditionalTiles,
              if (conditionalTiles.isNotEmpty) const Divider(),
              // One tap: scrubbed recent logs go to our server, which forwards
              // them to the support bot; then Telegram opens. No Telegram on
              // the phone is fine: the report already arrived in background.
              ListTile(
                title: Text(t.pages.about.reportProblem),
                subtitle: Text(t.pages.about.reportProblemMsg),
                trailing: reporting.value
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.feedback_outlined),
                onTap: reporting.value
                    ? null
                    : () async {
                        reporting.value = true;
                        final notification = ref.read(inAppNotificationControllerProvider);
                        try {
                          final workingDir = ref.read(appDirectoriesProvider).requireValue.workingDir.path;
                          final sent = await DomiviaDiag.sendReport(workingDir);
                          if (!sent) {
                            notification.showErrorToast(t.pages.about.reportFailed);
                            return;
                          }
                          notification.showSuccessToast(t.pages.about.reportSent);
                          await UriUtils.tryLaunchAppOrWeb(
                            Uri.parse(Constants.telegramChannelAppUrl),
                            Uri.parse(Constants.telegramChannelUrl),
                          );
                        } finally {
                          reporting.value = false;
                        }
                      },
              ),
              ListTile(
                title: Text(t.pages.logs.title),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.go(context.namedLocation('logs')),
              ),
              ListTile(
                title: Text(t.pages.about.sourceCode),
                trailing: const Icon(Icons.open_in_new_rounded),
                onTap: () async {
                  await UriUtils.tryLaunch(Uri.parse(Constants.githubUrl));
                },
              ),
              ListTile(
                title: Text(t.pages.about.telegramChannel),
                trailing: const Icon(Icons.open_in_new_rounded),
                onTap: () async {
                  await UriUtils.tryLaunchAppOrWeb(
                    Uri.parse(Constants.telegramChannelAppUrl),
                    Uri.parse(Constants.telegramChannelUrl),
                  );
                },
              ),
              // Full agreement in the app; there is no external terms page.
              ListTile(
                title: Text(t.pages.about.termsAndConditions),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showDomiviaAgreementDialog(context, ref.read(localePreferencesProvider)),
              ),
              ListTile(
                title: Text(t.pages.about.privacyPolicy),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showDomiviaAgreementDialog(context, ref.read(localePreferencesProvider)),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}
