import 'package:flutter/material.dart' hide Ink;

import '../data/models.dart';
import '../l10n/made/texts.dart';
import 'choice_box.dart';
import 'format.dart';
import 'small.dart';
import 'problems.dart';

class FilterSheet extends StatefulWidget {
  const FilterSheet({
    super.key,
    required this.initial,
    required this.categories,
    required this.currency,
  });

  final SearchQuery initial;
  final List<Category> categories;
  final String currency;

  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> {
  late String? _category;
  late Set<ItemCondition> _conditions;
  late ItemSort _sort;
  late final TextEditingController _priceFrom;
  late final TextEditingController _priceTo;
  late final TextEditingController _town;
  String? _priceFromError;
  String? _priceToError;

  @override
  void initState() {
    super.initState();
    _category = widget.initial.category;
    _conditions = Set<ItemCondition>.from(widget.initial.conditions);
    _sort = widget.initial.sort;
    _priceFrom = TextEditingController(
      text: widget.initial.priceFrom == null
          ? ''
          : formatMinorForInput(widget.initial.priceFrom!, widget.currency),
    );
    _priceTo = TextEditingController(
      text: widget.initial.priceTo == null
          ? ''
          : formatMinorForInput(widget.initial.priceTo!, widget.currency),
    );
    _town = TextEditingController(text: widget.initial.town);
  }

  @override
  void dispose() {
    _priceFrom.dispose();
    _priceTo.dispose();
    _town.dispose();
    super.dispose();
  }

  void _clear() {
    setState(() {
      _category = null;
      _conditions.clear();
      _sort = ItemSort.newest;
      _priceFrom.clear();
      _priceTo.clear();
      _priceFromError = null;
      _priceToError = null;
      _town.clear();
    });
  }

  void _apply() {
    final fromRaw = _priceFrom.text.trim();
    final toRaw = _priceTo.text.trim();
    final from = fromRaw.isEmpty ? null : parseMoney(fromRaw, widget.currency);
    final to = toRaw.isEmpty ? null : parseMoney(toRaw, widget.currency);
    final fromError = fromRaw.isNotEmpty && from == null ? 'format' : null;
    var toError = toRaw.isNotEmpty && to == null ? 'format' : null;
    if (fromError == null &&
        toError == null &&
        from != null &&
        to != null &&
        from > to) {
      toError = 'too_small';
    }
    if (fromError != null || toError != null) {
      setState(() {
        _priceFromError = fromError;
        _priceToError = toError;
      });
      return;
    }
    final result = SearchQuery(
      q: widget.initial.q,
      category: _category,
      conditions: Set<ItemCondition>.unmodifiable(_conditions),
      priceFrom: from,
      priceTo: to,
      town: _town.text.trim(),
      seller: widget.initial.seller,
      sort: _sort,
    );
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(16, 16, 16, 16 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(texts.filters, style: theme.textTheme.titleLarge),
              const SizedBox(height: 16),
              Text(texts.sortBy, style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  ChoiceBox(
                    label: texts.sortNewest,
                    selected: _sort == ItemSort.newest,
                    onTap: () => setState(() => _sort = ItemSort.newest),
                  ),
                  ChoiceBox(
                    label: texts.sortCheap,
                    selected: _sort == ItemSort.cheap,
                    onTap: () => setState(() => _sort = ItemSort.cheap),
                  ),
                  ChoiceBox(
                    label: texts.sortDear,
                    selected: _sort == ItemSort.dear,
                    onTap: () => setState(() => _sort = ItemSort.dear),
                  ),
                ],
              ),
              if (widget.categories.isNotEmpty) ...<Widget>[
                const SizedBox(height: 16),
                Text(texts.fieldCategory, style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    ChoiceBox(
                      label: texts.allCategories,
                      selected: _category == null,
                      onTap: () => setState(() => _category = null),
                    ),
                    for (final cat in widget.categories)
                      ChoiceBox(
                        label: cat.names.forLocale(locale),
                        selected: _category == cat.slug,
                        onTap: () => setState(() => _category = cat.slug),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Text(texts.fieldCondition, style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final cond in ItemCondition.values)
                    ChoiceBox(
                      label: conditionLabel(cond, texts),
                      selected: _conditions.contains(cond),
                      onTap: () {
                        setState(() {
                          if (!_conditions.remove(cond)) {
                            _conditions.add(cond);
                          }
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 16),
              _buildPriceFields(context, texts),
              const SizedBox(height: 12),
              TextField(
                controller: _town,
                maxLength: 60,
                decoration: InputDecoration(
                  labelText: texts.fieldTown,
                  counterText: '',
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: <Widget>[
                  OutlinedButton(onPressed: _clear, child: Text(texts.clear)),
                  FilledButton(
                    onPressed: _apply,
                    child: Text(texts.showResults),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPriceFields(BuildContext context, Texts texts) {
    final fromField = TextField(
      controller: _priceFrom,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) {
        if (_priceFromError != null || _priceToError == 'too_small') {
          setState(() {
            _priceFromError = null;
            if (_priceToError == 'too_small') {
              _priceToError = null;
            }
          });
        }
      },
      decoration: InputDecoration(
        labelText: texts.priceFrom,
        errorText: fieldErrorText(_priceFromError, texts),
      ),
    );
    final toField = TextField(
      controller: _priceTo,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) {
        if (_priceToError != null) {
          setState(() => _priceToError = null);
        }
      },
      decoration: InputDecoration(
        labelText: texts.priceTo,
        errorText: fieldErrorText(_priceToError, texts),
      ),
    );
    final stack =
        MediaQuery.sizeOf(context).width < 380 ||
        MediaQuery.textScalerOf(context).scale(16) > 22;
    if (stack) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          fromField,
          SizedBox(height: aboveField(context)),
          toField,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(child: fromField),
        const SizedBox(width: 12),
        Expanded(child: toField),
      ],
    );
  }
}
