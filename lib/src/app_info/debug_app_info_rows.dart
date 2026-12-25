import 'package:devscope/src/config/devscope_config.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// The commit a build was made from: `--dart-define=GIT_COMMIT=<sha>`.
const String debugGitCommit = String.fromEnvironment('GIT_COMMIT');

/// When a build was made: `--dart-define=BUILD_DATE=<date>`.
const String debugBuildDate = String.fromEnvironment('BUILD_DATE');

const String _notSet = 'not set';

/// How the panel names [environment]: its name, and "switched" when the
/// panel changed it for this run.
String debugEnvironmentSummary(DebugKitEnvironmentInfo environment) =>
    environment.isSwitched ? '${environment.name}, switched' : environment.name;

/// The rows of the debug App info screen; [packageInfo] is null when the
/// platform did not give it, and the other rows stay.
Map<String, String> debugAppInfoRows({
  required PackageInfo? packageInfo,
  required DebugKitEnvironmentInfo environment,
  required String dartVersion,
  String gitCommit = debugGitCommit,
  String buildDate = debugBuildDate,
}) {
  return {
    if (packageInfo == null)
      'Version': 'could not be read (see Logs)'
    else ...{
      'App': packageInfo.appName,
      'Package': packageInfo.packageName,
      'Version': packageInfo.version,
      'Build number': packageInfo.buildNumber,
    },
    'Environment': debugEnvironmentSummary(environment),
    'Build environment': ?environment.buildName,
    if (environment.baseUrl.isNotEmpty) 'Base URL': environment.baseUrl,
    'Git commit': gitCommit.isEmpty ? '$_notSet (GIT_COMMIT)' : gitCommit,
    'Build date': buildDate.isEmpty ? '$_notSet (BUILD_DATE)' : buildDate,
    'Dart': dartVersion.split(' ').first,
  };
}
