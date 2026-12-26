import 'package:fpdart/fpdart.dart';
import 'package:hiddify/core/utils/exception_handler.dart';
import 'package:hiddify/features/proxy/model/proxy_failure.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hiddify/hiddifycore/hiddify_core_service.dart';
import 'package:hiddify/utils/custom_loggers.dart';

abstract interface class ProxyRepository {
  /// Every group of the core: the main one first, then the others, such as the groups of the
  /// routing rules' proxy filters.
  Stream<Either<ProxyFailure, OutboundGroupList>> watchProxies();
  Stream<Either<ProxyFailure, OutboundGroupList>> watchActiveProxies();
  TaskEither<ProxyFailure, Unit> selectProxy(String groupTag, String outboundTag);
  TaskEither<ProxyFailure, Unit> urlTest(String groupTag);

  /// Tests the proxies [tags], a few at a time, also the ones keep top left at rest.
  TaskEither<ProxyFailure, Unit> urlTestProxies(List<String> tags);

  /// Tests the upload speed of [tag], or of each proxy of a group; [parallel] is how many proxies
  /// the core measures at once. More than one share the link, and each shows less than it can.
  TaskEither<ProxyFailure, Unit> uploadTest(String tag, int bytes, {int parallel = 1});
  TaskEither<ProxyFailure, Unit> downloadTest(String tag, int bytes, {int parallel = 1});
  TaskEither<ProxyFailure, Unit> clearSpeedTests();

  /// Forgets which proxies the user picked before (OutboundInfo.lastUse).
  TaskEither<ProxyFailure, Unit> clearUsedMarks();

  /// Asks the search of [tag] (WARP endpoint, Psiphon route), which found nothing in its time, to
  /// search on with no time limit.
  TaskEither<ProxyFailure, Unit> startDeepSearch(String tag);

  /// Checks which services work through [tag], on request only; the report comes again as each
  /// service answers.
  Stream<ServiceCheckReport> checkServices(String tag);
}

class ProxyRepositoryImpl with ExceptionHandler, InfraLogger implements ProxyRepository {
  ProxyRepositoryImpl({required this.singbox});

  final HiddifyCoreService singbox;

  @override
  Stream<Either<ProxyFailure, OutboundGroupList>> watchProxies() {
    return singbox.watchGroups().handleExceptions((error, stackTrace) {
      loggy.error("error watching proxies", error, stackTrace);
      return ProxyUnexpectedFailure(error, stackTrace);
    });
  }

  @override
  Stream<Either<ProxyFailure, OutboundGroupList>> watchActiveProxies() {
    return singbox.watchActiveGroups().handleExceptions((error, stackTrace) {
      loggy.error("error watching active proxies", error, stackTrace);
      return ProxyUnexpectedFailure(error, stackTrace);
    });
  }

  @override
  TaskEither<ProxyFailure, Unit> selectProxy(String groupTag, String outboundTag) {
    return exceptionHandler(
      () => singbox.selectOutbound(groupTag, outboundTag).mapLeft(ProxyUnexpectedFailure.new).run(),
      ProxyUnexpectedFailure.new,
    );
  }

  @override
  TaskEither<ProxyFailure, Unit> urlTest(String groupTag) {
    return exceptionHandler(
      () => singbox.urlTest(groupTag).mapLeft(ProxyUnexpectedFailure.new).run(),
      ProxyUnexpectedFailure.new,
    );
  }

  @override
  TaskEither<ProxyFailure, Unit> urlTestProxies(List<String> tags) {
    return exceptionHandler(
      () => singbox.urlTest('', tags: tags).mapLeft(ProxyUnexpectedFailure.new).run(),
      ProxyUnexpectedFailure.new,
    );
  }

  @override
  TaskEither<ProxyFailure, Unit> uploadTest(String tag, int bytes, {int parallel = 1}) {
    return exceptionHandler(
      () =>
          singbox.speedTest(tag, bytes, download: false, parallel: parallel).mapLeft(ProxyUnexpectedFailure.new).run(),
      ProxyUnexpectedFailure.new,
    );
  }

  @override
  TaskEither<ProxyFailure, Unit> downloadTest(String tag, int bytes, {int parallel = 1}) {
    return exceptionHandler(
      () => singbox.speedTest(tag, bytes, download: true, parallel: parallel).mapLeft(ProxyUnexpectedFailure.new).run(),
      ProxyUnexpectedFailure.new,
    );
  }

  @override
  TaskEither<ProxyFailure, Unit> clearSpeedTests() {
    return exceptionHandler(
      () => singbox.clearSpeedTests().mapLeft(ProxyUnexpectedFailure.new).run(),
      ProxyUnexpectedFailure.new,
    );
  }

  @override
  TaskEither<ProxyFailure, Unit> clearUsedMarks() {
    return exceptionHandler(
      () => singbox.clearUsedMarks().mapLeft(ProxyUnexpectedFailure.new).run(),
      ProxyUnexpectedFailure.new,
    );
  }

  @override
  TaskEither<ProxyFailure, Unit> startDeepSearch(String tag) {
    return exceptionHandler(
      () => singbox.startDeepSearch(tag).mapLeft(ProxyUnexpectedFailure.new).run(),
      ProxyUnexpectedFailure.new,
    );
  }

  @override
  /// Service checks can time out under load (EOF) even when the service is
  /// reachable. Retry the whole check once and keep the better result per
  /// service, so a slow answer is not shown as unavailable.
  Stream<ServiceCheckReport> checkServices(String tag) async* {
    ServiceCheckReport? last;
    await for (final report in singbox.checkServices(tag)) {
      last = report;
      yield report;
    }
    final first = last;
    if (first == null || !first.results.any((r) => r.status == ServiceStatus.SERVICE_STATUS_FAILED)) {
      return;
    }
    await for (final report in singbox.checkServices(tag)) {
      final merged = ServiceCheckReport(
        tag: report.tag,
        done: report.done,
        ip: report.ip,
        address: report.hasAddress() ? report.address : (first.hasAddress() ? first.address : null),
        results: [
          for (final r in report.results)
            if (r.status == ServiceStatus.SERVICE_STATUS_FAILED &&
                first.results.any((f) => f.id == r.id && f.status != ServiceStatus.SERVICE_STATUS_FAILED))
              first.results.firstWhere((f) => f.id == r.id)
            else
              r,
        ],
      );
      yield merged;
    }
  }
}
