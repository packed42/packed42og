import 'package:flutter/foundation.dart';

class RefreshService with ChangeNotifier {
  void triggerRefresh() {
    notifyListeners();
  }
}
