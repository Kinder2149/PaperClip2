import 'package:flutter/material.dart';

class NavigationService {
  final GlobalKey<NavigatorState> navigatorKey;

  const NavigationService(this.navigatorKey);

  Future<T?> pushReplacement<T, TO>(Route<T> route, {TO? result}) {
    return navigatorKey.currentState?.pushReplacement(route, result: result) ?? Future.value(null);
  }
}
