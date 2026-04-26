import 'package:auto_updater/auto_updater.dart';

class UpdateService {
  bool get configured => _feedUrl != null && _feedUrl!.isNotEmpty;

  String? _feedUrl;

  Future<void> configure({String? feedUrl}) async {
    _feedUrl = feedUrl;
    if (configured) {
      await autoUpdater.setFeedURL(_feedUrl!);
      await autoUpdater.setScheduledCheckInterval(0);
    }
  }

  Future<bool> checkForUpdates() async {
    if (!configured) return false;
    await autoUpdater.checkForUpdates(inBackground: false);
    return true;
  }
}
