import 'package:flutter/foundation.dart';

abstract class DateTimeProvider extends ChangeNotifier {
  DateTime get localNow;
  void setDateTimeOverride(DateTime? dateTime);
  void clearOverride();
}

class RealDateTimeProvider extends ChangeNotifier implements DateTimeProvider {
  DateTime? _overrideDateTime;

  @override
  DateTime get localNow {
    return _overrideDateTime ?? DateTime.now();
  }

  @override
  void setDateTimeOverride(DateTime? dateTime) {
    _overrideDateTime = dateTime;
    notifyListeners();
  }

  @override
  void clearOverride() {
    _overrideDateTime = null;
    notifyListeners();
  }
}
