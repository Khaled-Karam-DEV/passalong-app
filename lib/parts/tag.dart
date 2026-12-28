import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Ink;

import '../data/models.dart';
import '../l10n/made/texts.dart';
import 'format.dart';
import 'look.dart';
import 'stamp.dart';
import 'tag_painter.dart';
import 'tokens.dart';

export 'tag_painter.dart' show TagPainter, TagSize;

class Tag extends StatefulWidget {
  const Tag({
    super.key,
    required this.text,
    this.oldPrice,
    this.size = TagSize.small,
    this.owners = const <Owner>[],
  });

  final String text;
  final String? oldPrice;
  final TagSize size;
  final List<Owner> owners;

  @override
  State<Tag> createState() => _TagState();
}

class _TagState extends State<Tag> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _swing;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    const maxRadians = 4 * math.pi / 180;
    _swing = TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
        tween: Tween<double>(
          begin: 0,
          end: maxRadians,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 45,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(
          begin: maxRadians,
          end: 0,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 55,
      ),
    ]).animate(_controller);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || widget.size != TagSize.large) {
      return;
    }
    _started = true;
    if (!MediaQuery.disableAnimationsOf(context)) {
      unawaited(_controller.forward());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _semanticsLabel(BuildContext context) {
    final texts = Localizations.of<Texts>(context, Texts);
    final locale = Localizations.localeOf(context);
    final old = widget.oldPrice;
    final String base;
    if (old != null && old.isNotEmpty) {
      base = texts != null
          ? texts.tagPriceBefore(widget.text, old)
          : 'Price ${widget.text}, before $old';
    } else {
      base = texts != null
          ? texts.tagPrice(widget.text)
          : 'Price ${widget.text}';
    }
    if (widget.owners.isEmpty) {
      return base;
    }
    final names = widget.owners
        .map((Owner o) {
          final who = o.name.trim().isEmpty
              ? (texts?.tagSomebody ?? 'Somebody')
              : o.name.trim();
          return '$who ${formatMonthYear(o.since, locale)}';
        })
        .join(', ');
    final ownersPart = texts != null
        ? texts.tagOwners(names)
        : 'Owners: $names';
    return '$base. $ownersPart';
  }

  @override
  Widget build(BuildContext context) {
    final ink = Look.of(context).ink;
    final direction = Directionality.of(context);
    final isLarge = widget.size == TagSize.large;
    final old = widget.oldPrice;
    final hasOld = old != null && old.isNotEmpty;

    final padding = EdgeInsetsDirectional.only(
      start: isLarge ? 58 : 38,
      end: isLarge ? 20 : 12,
      top: isLarge ? 10 : 6,
      bottom: isLarge ? 10 : 6,
    );

    final priceStyle = TextStyle(
      fontFamily: 'Kalam',
      fontWeight: FontWeight.w700,
      fontSize: isLarge ? Sizes.textXl2 : Sizes.textBase,
      height: 1.15,
      color: ink.tagInk,
    );

    final oldStyle = TextStyle(
      fontFamily: 'Kalam',
      fontWeight: FontWeight.w700,
      fontSize: isLarge ? Sizes.textLg : Sizes.textXs,
      height: 1.1,
      color: ink.tagInk,
    );

    final tagBody = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: CustomPaint(
        painter: TagPainter(
          ink: ink,
          tagSize: widget.size,
          textDirection: direction,
        ),
        child: Padding(
          padding: padding,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              _WrittenPrice(
                key: ValueKey<String>('$old ${widget.text}'),
                old: hasOld ? old : null,
                price: widget.text,
                oldStyle: oldStyle,
                priceStyle: priceStyle,
                gap: isLarge ? 10 : 6,
              ),
              if (widget.owners.isNotEmpty) ...<Widget>[
                SizedBox(width: isLarge ? 12 : 8),
                for (var i = 0; i < widget.owners.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: 6),
                  StampDown(
                    still: i < widget.owners.length - 1,
                    child: OwnerStamp(
                      owner: widget.owners[i],
                      index: i,
                      onManila: true,
                      diameter: isLarge ? 56 : 40,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );

    final animated = AnimatedBuilder(
      animation: _swing,
      builder: (BuildContext context, Widget? child) {
        final angle = direction == TextDirection.rtl
            ? -_swing.value
            : _swing.value;
        return Transform(
          alignment: const AlignmentDirectional(-0.65, 0),
          transform: Matrix4.identity()..rotateZ(angle),
          child: child,
        );
      },
      child: tagBody,
    );

    return Semantics(
      label: _semanticsLabel(context),
      excludeSemantics: true,
      child: animated,
    );
  }
}

/// The old price is crossed out, then the new one is written.
class _WrittenPrice extends StatelessWidget {
  const _WrittenPrice({
    super.key,
    required this.old,
    required this.price,
    required this.oldStyle,
    required this.priceStyle,
    required this.gap,
  });

  final String? old;
  final String price;
  final TextStyle oldStyle;
  final TextStyle priceStyle;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final written = Text(
      price,
      maxLines: 1,
      softWrap: false,
      style: priceStyle,
    );
    final before = old;
    if (before == null) {
      return written;
    }
    final ring = Look.of(context).ink.ring;
    final crossed = Padding(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 2),
      child: Text(before, maxLines: 1, softWrap: false, style: oldStyle),
    );
    Widget at(double now) => Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Stack(
          children: <Widget>[
            crossed,
            Positioned.fill(
              child: ClipRect(
                clipper: _FromTheLeft((now * 700 / 250).clamp(0, 1).toDouble()),
                child: CustomPaint(
                  foregroundPainter: StrikePainter(color: ring),
                ),
              ),
            ),
          ],
        ),
        SizedBox(width: gap),
        ClipRect(
          clipper: _FromTheLeft(
            ((now * 700 - 250) / 450).clamp(0, 1).toDouble(),
          ),
          child: written,
        ),
      ],
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      return at(1);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 700),
      builder: (BuildContext context, double now, Widget? child) => at(now),
    );
  }
}

/// Digits are written from the left in both languages.
class _FromTheLeft extends CustomClipper<Rect> {
  const _FromTheLeft(this.part);

  final double part;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-8, -8, -8 + (size.width + 16) * part, size.height + 8);

  @override
  bool shouldReclip(_FromTheLeft oldClipper) => oldClipper.part != part;
}
