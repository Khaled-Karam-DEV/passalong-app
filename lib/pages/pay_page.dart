import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/api.dart';
import '../data/deals.dart';
import '../data/models.dart';
import '../l10n/made/texts.dart';
import '../parts/acting.dart';
import '../parts/format.dart';
import '../parts/look.dart';
import '../parts/order_sums.dart';
import '../parts/small.dart';

const Map<String, Address> _invented = <String, Address>{
  'en': Address(
    name: 'Omar Example',
    street: '12 Invented Street',
    town: 'Alexandria',
    postcode: '21500',
    country: 'Egypt',
  ),
  'ar': Address(
    name: 'عمر مثال',
    street: '12 شارع الخيال',
    town: 'الإسكندرية',
    postcode: '21500',
    country: 'مصر',
  ),
};

/// The demo payment. It ends with the order as it is afterwards, or null.
class PayPage extends StatefulWidget {
  const PayPage({super.key, required this.deals, required this.order});

  final Deals deals;
  final Order order;

  @override
  State<PayPage> createState() => _PayPageState();
}

class _PayPageState extends State<PayPage> with Acting<PayPage> {
  final Map<String, TextEditingController> _fields =
      <String, TextEditingController>{
        for (final name in <String>[
          'name',
          'street',
          'town',
          'postcode',
          'country',
        ])
          name: TextEditingController(),
      };
  bool _refuse = false;
  bool _tried = false;
  bool _gone = false;
  bool _looking = false;

  /// The server does not take it. Perhaps because it already has: an answer
  /// can get lost on its way, and then nobody here knows that it is paid.
  @override
  void onOldView() => unawaited(_look());

  Future<void> _look() async {
    setState(() => _looking = true);
    try {
      final now = await widget.deals.order(widget.order.id);
      if (!mounted) {
        return;
      }
      if (now.paidAt != null) {
        closePage(context, now);
      } else {
        setState(() => _gone = true);
      }
    } on ApiProblem catch (error) {
      // Still not known. The button asks again.
      if (mounted) {
        setState(() => problem = error);
      }
    } finally {
      if (mounted) {
        setState(() => _looking = false);
      }
    }
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  String _text(String name) => _fields[name]!.text.trim();

  bool _missing(String name) => name != 'postcode' && _text(name).isEmpty;

  void _fill() {
    final language = Localizations.localeOf(context).languageCode;
    final address = _invented[language] ?? _invented['en']!;
    setState(() {
      _fields['name']!.text = address.name;
      _fields['street']!.text = address.street;
      _fields['town']!.text = address.town;
      _fields['postcode']!.text = address.postcode;
      _fields['country']!.text = address.country;
    });
  }

  Future<void> _pay() async {
    final order = widget.order;
    if (!order.handedOver && _fields.keys.any(_missing)) {
      setState(() => _tried = true);
      return;
    }
    final address = order.handedOver
        ? null
        : Address(
            name: _text('name'),
            street: _text('street'),
            town: _text('town'),
            postcode: _text('postcode'),
            country: _text('country'),
          );
    Order? paid;
    final done = await act('pay ${order.id} $_refuse ${address?.toJson()}', (
      String key,
    ) async {
      paid = await widget.deals.payOrder(
        order.id,
        address: address,
        refuseCard: _refuse,
        key: key,
      );
    });
    if (done && mounted) {
      closePage(context, paid);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    final order = widget.order;
    final currency = widget.deals.shop.rules.currency;
    final quiet = theme.textTheme.bodyMedium?.copyWith(color: ink.ink2);

    return Scaffold(
      appBar: AppBar(title: Text(texts.payTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsetsDirectional.all(16),
          children: <Widget>[
            Text(order.item.title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            OrderSums(order: order, currency: currency),
            const SizedBox(height: 8),
            Text(
              texts.payUntil(
                formatMoment(order.payBy, Localizations.localeOf(context)),
              ),
              style: quiet,
            ),
            Text(texts.buyHeld, style: quiet),
            const SizedBox(height: 24),
            if (_gone)
              Text(texts.payGone, style: theme.textTheme.bodyLarge)
            else ...<Widget>[
              if (order.handedOver)
                Text(texts.payHandOver, style: theme.textTheme.bodyLarge)
              else ...<Widget>[
                Text(
                  texts.payAddressHeading,
                  style: theme.textTheme.titleMedium,
                ),
                SizedBox(height: aboveField(context)),
                _field('name', texts.payName, 100, AutofillHints.name),
                _field(
                  'street',
                  texts.payStreet,
                  200,
                  AutofillHints.fullStreetAddress,
                ),
                _field('town', texts.payTown, 100, AutofillHints.addressCity),
                _field(
                  'postcode',
                  texts.payPostcode,
                  20,
                  AutofillHints.postalCode,
                ),
                _field(
                  'country',
                  texts.payCountry,
                  60,
                  AutofillHints.countryName,
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: busy ? null : _fill,
                    child: Text(texts.payFill),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(texts.payDemo, style: quiet),
              CheckboxListTile(
                value: _refuse,
                onChanged: busy
                    ? null
                    : (bool? value) => setState(() => _refuse = value ?? false),
                contentPadding: EdgeInsetsDirectional.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(texts.payRefuse, style: theme.textTheme.bodyMedium),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: busy || _looking ? null : () => unawaited(_pay()),
                child: Text(texts.orderPay(money(order.total, currency))),
              ),
              if (!_looking) ProblemLine(problem: problem),
            ],
          ],
        ),
      ),
    );
  }

  Widget _field(String name, String label, int most, String hint) {
    return Padding(
      padding: EdgeInsetsDirectional.only(bottom: aboveField(context)),
      child: TextField(
        controller: _fields[name],
        maxLength: most,
        autofillHints: <String>[hint],
        textInputAction: TextInputAction.next,
        onChanged: (_) {
          if (_tried) {
            setState(() {});
          }
        },
        decoration: InputDecoration(
          labelText: label,
          counterText: '',
          errorText: _tried && _missing(name)
              ? Texts.of(context).payMissing
              : null,
        ),
      ),
    );
  }
}
