import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/api.dart';
import '../data/deals.dart';
import '../data/models.dart';
import 'format.dart';
import 'tag.dart';

/// The sale is over: the tag of the thing swings, and the stamp of the new
/// owner comes down next to those who had it before.
class OrderTag extends StatefulWidget {
  const OrderTag({
    super.key,
    required this.deals,
    required this.order,
    this.endedNow = false,
  });

  final Deals deals;
  final Order order;

  /// Somebody is looking right now, so the tag comes to their eyes.
  final bool endedNow;

  @override
  State<OrderTag> createState() => _OrderTagState();
}

class _OrderTagState extends State<OrderTag> {
  List<Owner>? _before;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    unawaited(_ask());
  }

  /// The page was loaded again. What is known does not change any more.
  @override
  void didUpdateWidget(OrderTag old) {
    super.didUpdateWidget(old);
    unawaited(_ask());
  }

  Future<void> _ask() async {
    if (_before != null || _asking) {
      return;
    }
    _asking = true;
    try {
      final item = await widget.deals.shop.getItem(widget.order.item.id);
      if (mounted) {
        setState(() => _before = item.owners);
        if (widget.endedNow) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _comeInSight());
        }
      }
    } on ApiProblem {
      // The thing may be gone. The order says all that matters without a tag.
    } finally {
      _asking = false;
    }
  }

  void _comeInSight() {
    if (!mounted) {
      return;
    }
    // Only one of the two moves the page, and none when all of it is seen.
    for (final edge in const <ScrollPositionAlignmentPolicy>[
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ]) {
      unawaited(
        Scrollable.ensureVisible(
          context,
          alignmentPolicy: edge,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final before = _before;
    if (before == null) {
      return const SizedBox.shrink();
    }
    final order = widget.order;
    final events = order.events;
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 24, bottom: 8),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Tag(
          text: money(order.price, widget.deals.shop.rules.currency),
          size: TagSize.large,
          owners: <Owner>[
            ...before,
            Owner(
              name: order.buyer.name.trim().split(' ').first,
              town: order.buyer.town,
              since: events.isEmpty ? order.payBy : events.last.at,
            ),
          ],
        ),
      ),
    );
  }
}
