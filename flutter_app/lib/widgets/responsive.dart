import 'package:flutter/material.dart';

/// Window width from which the app switches to its computer layout (side
/// menu, wide grids, two-pane expenses). Phones and narrow windows keep the
/// mobile layout.
const kWideBreakpoint = 900.0;

bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= kWideBreakpoint;

/// Keeps a page's content at a comfortable reading width on big screens,
/// centred, while still filling the height. No effect on phones.
class ReadableWidth extends StatelessWidget {
  final double maxWidth;
  final Widget child;
  const ReadableWidth({super.key, this.maxWidth = 760, required this.child});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SizedBox.expand(child: child),
      ),
    );
  }
}
