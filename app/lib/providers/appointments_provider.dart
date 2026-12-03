import 'package:flutter/foundation.dart';

/// Tells screens that show appointments (Home, My appointments) to reload
/// after a booking or a cancellation anywhere in the app.
class AppointmentsProvider extends ChangeNotifier {
  int _revision = 0;
  int get revision => _revision;

  void changed() {
    _revision++;
    notifyListeners();
  }
}
