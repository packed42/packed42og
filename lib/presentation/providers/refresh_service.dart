import 'package:flutter/foundation.dart';

/// Simple signal notifier to trigger data refreshes across the app.
/// Widgets listen to this and reload data when [refresh()] is called.
///
/// Used by: Profile, nutribar.dart
class RefreshService extends ChangeNotifier {
  void refresh() {
    notifyListeners();
  }
}
