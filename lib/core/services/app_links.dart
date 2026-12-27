import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../utils/localization_helper.dart';

/// Public pages reached from the app. App Store and Google Play require the
/// privacy policy to be readable from inside it.
abstract final class AppLinks {
  static final Uri terms = Uri.https('go.01supplies.com', '/conditions.html');
  static final Uri privacy = Uri.https(
    'go.01supplies.com',
    '/confidentialite.html',
  );
  static final Uri help = Uri.https('01supplies.com', '/contact');

  /// Address that receives the problems reported from the settings.
  static Uri report(String subject) => Uri.parse(
    'mailto:contact@01supplies.com?subject=${Uri.encodeComponent(subject)}',
  );
}

/// Launches a URL outside the app; replaceable in tests.
@visibleForTesting
Future<bool> Function(Uri uri) appLinkLauncher = (uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Opens [uri] outside the app and says so when nothing can open it.
Future<void> openAppLink(BuildContext context, Uri uri) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final failure = LocalizationHelper.of(context).linkOpenFailed;
  var opened = false;
  try {
    opened = await appLinkLauncher(uri);
  } catch (e) {
    debugPrint('[AppLinks] $uri not opened: $e');
  }
  if (!opened) messenger?.showSnackBar(SnackBar(content: Text(failure)));
}
