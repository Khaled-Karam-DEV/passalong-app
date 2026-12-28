import 'package:flutter/material.dart' hide Ink;

import '../data/models.dart';
import '../l10n/made/texts.dart';
import 'deal_text.dart';
import 'format.dart';
import 'small.dart';

/// One price, between the lowest that is allowed and the full one.
class PriceForm extends StatefulWidget {
  const PriceForm({
    super.key,
    required this.full,
    required this.rules,
    required this.busy,
    required this.onPrice,
    required this.onLeave,
  });

  final int full;
  final Rules rules;
  final bool busy;
  final void Function(int amount) onPrice;
  final VoidCallback onLeave;

  @override
  State<PriceForm> createState() => _PriceFormState();
}

class _PriceFormState extends State<PriceForm> {
  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode();
  bool _wrong = false;

  @override
  void initState() {
    super.initState();
    // `autofocus` does nothing while another field is active, and then the
    // price would be typed into the message.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focus.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final amount = parseMoney(_text.text, widget.rules.currency);
    final low = lowestOffer(widget.full, widget.rules);
    final wrong = amount == null || amount < low || amount > widget.full;
    setState(() => _wrong = wrong);
    if (!wrong) {
      widget.onPrice(amount);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final currency = widget.rules.currency;
    final between = texts.buyPriceBetween(
      money(lowestOffer(widget.full, widget.rules), currency),
      money(widget.full, currency),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          controller: _text,
          focusNode: _focus,
          scrollPadding: aboveKeyboard,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.done,
          onSubmitted: widget.busy ? null : (_) => _submit(),
          decoration: InputDecoration(
            labelText: texts.buyPriceLabel,
            helperText: between,
            helperMaxLines: 3,
            errorText: _wrong ? between : null,
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            FilledButton(
              onPressed: widget.busy ? null : _submit,
              child: Text(texts.buySendPrice),
            ),
            TextButton(
              onPressed: widget.busy ? null : widget.onLeave,
              child: Text(texts.buyNever),
            ),
          ],
        ),
      ],
    );
  }
}
