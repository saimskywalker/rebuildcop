import 'package:flutter/widgets.dart';

/// BEFORE: the checkout screen asks for the whole [MediaQueryData] to know
/// how wide it is, so it rebuilds, with its summary, on every frame in
/// which the keyboard moves.
class CheckoutSlow extends StatelessWidget {
  /// Creates the slow screen.
  const CheckoutSlow({super.key});

  @override
  Widget build(BuildContext context) =>
      CheckoutColumns(wide: MediaQuery.of(context).size.width > 600);
}

/// AFTER: `MediaQuery.sizeOf` depends on the size alone, which the keyboard
/// does not change.
class CheckoutFast extends StatelessWidget {
  /// Creates the fast screen.
  const CheckoutFast({super.key});

  @override
  Widget build(BuildContext context) =>
      CheckoutColumns(wide: MediaQuery.sizeOf(context).width > 600);
}

/// The address and the summary, side by side on a wide screen.
class CheckoutColumns extends StatelessWidget {
  /// Creates the layout.
  const CheckoutColumns({super.key, required this.wide});

  /// Whether there is room for two columns.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Flex(
      direction: wide ? Axis.horizontal : Axis.vertical,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Address'),
        OrderSummary(compact: !wide),
      ],
    );
  }
}

/// What the customer is about to pay.
class OrderSummary extends StatelessWidget {
  /// Creates the summary.
  const OrderSummary({super.key, required this.compact});

  /// Whether to leave out the details.
  final bool compact;

  @override
  Widget build(BuildContext context) =>
      Text(compact ? 'Total: 42' : 'Total: 42, shipping included');
}
