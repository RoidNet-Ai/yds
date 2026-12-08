import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Android back handling for a root screen.
///
/// [onBack] runs first and returns true when it handled the press (a tab or
/// an onboarding step went back one step). Otherwise the first press shows
/// [message] and a second press within two seconds exits the app.
class BackScope extends StatefulWidget {
  const BackScope({
    super.key,
    required this.message,
    required this.child,
    this.onBack,
  });

  final String message;
  final Widget child;
  final bool Function()? onBack;

  /// Replaced in tests.
  static void Function() exit = SystemNavigator.pop;

  @override
  State<BackScope> createState() => _BackScopeState();
}

class _BackScopeState extends State<BackScope> {
  bool _armed = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _back() {
    if (widget.onBack?.call() ?? false) return;
    if (_armed) {
      _timer?.cancel();
      _armed = false;
      BackScope.exit();
      return;
    }
    _armed = true;
    _timer = Timer(const Duration(seconds: 2), () => _armed = false);
    final m = ScaffoldMessenger.maybeOf(context);
    m?.hideCurrentSnackBar();
    m?.showSnackBar(
      SnackBar(
        content: Text(widget.message),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: widget.child,
  );
}
