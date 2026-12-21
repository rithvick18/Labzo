import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Shared reading width and masthead for setup and sample capture.
class MeasurementPage extends StatelessWidget {
  const MeasurementPage({
    super.key,
    required this.child,
    this.action,
    this.maxWidth = 600,
    this.showBack = false,
  });

  final Widget child;
  final Widget? action;
  final double maxWidth;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 40),
              children: [
                Row(
                  children: [
                    if (showBack && Navigator.canPop(context))
                      const BackButton(),
                    SvgPicture.asset('assets/logo.svg', width: 24, height: 30),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('Labzo', style: theme.textTheme.titleLarge),
                    ),
                    ?action,
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 32),
                child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
