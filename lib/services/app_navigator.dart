import 'package:flutter/material.dart';

/// Root navigator, so services (notifications, calls) can show UI and open
/// screens without a BuildContext.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();
