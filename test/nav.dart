import 'package:community_app/app/app_state.dart';
import 'package:community_app/app/routes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The app's router, from its tree.
GoRouter routerOf(WidgetTester t) => GoRouter.of(t.element(find.byType(Navigator).first));

/// The address of the screen on top.
String where(WidgetTester t) => routerOf(t).topPath;

/// Where the state alone puts the app: Register with no society, Login with one and no session, else Home.
String at(AppState s) => s.client == null ? 'register' : (s.session == null ? 'login' : 'home');

Future<void> settle(WidgetTester t) async {
  await t.pump(); // a new animation starts its clock on this frame
  await t.pump(const Duration(seconds: 1));
}

Future<void> goTo(WidgetTester t, String path) async {
  routerOf(t).go(path);
  await settle(t);
}

Future<void> pushTo(WidgetTester t, String path) async {
  routerOf(t).push(path);
  await settle(t);
}

/// Android's Back.
Future<void> back(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await settle(t);
}
