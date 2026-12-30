import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/draft_controller.dart';
import '../data/models.dart';
import '../data/shop.dart';
import '../l10n/made/texts.dart';
import 'category_details_fields.dart';
import 'choice_box.dart';
import 'format.dart';
import 'look.dart';
import 'own_direction.dart';
import 'photo_strip.dart';
import 'problems.dart';
import 'put_up_widgets.dart';
import 'small.dart';

class PutUpForm extends StatefulWidget {
  const PutUpForm({
    super.key,
    required this.shop,
    required this.controller,
    required this.fieldKeys,
    required this.onPickCategory,
    required this.onTakePhoto,
    required this.onPickGallery,
    required this.onMoneyErrorChanged,
    required this.onSubmit,
    required this.submitting,
  });

  final Shop shop;
  final DraftController controller;
  final Map<String, GlobalKey> fieldKeys;
  final VoidCallback onPickCategory;
  final VoidCallback onTakePhoto;
  final VoidCallback onPickGallery;
  final void Function(String? priceError, String? postageError)
  onMoneyErrorChanged;
  final VoidCallback onSubmit;
  final bool submitting;

  @override
  State<PutUpForm> createState() => _PutUpFormState();
}

class _PutUpFormState extends State<PutUpForm> {
  late final TextEditingController _title;
  late final TextEditingController _price;
  late final TextEditingController _postage;
  late final TextEditingController _description;
  String? _priceError;
  String? _postageError;

  /// The fields of the details keep their own text. A new number makes them new.
  int _loaded = 0;

  @override
  void initState() {
    super.initState();
    final initial = widget.controller.draft;
    final currency = widget.shop.rules.currency;
    _title = TextEditingController(text: initial.title);
    _price = TextEditingController(
      text: initial.price == null
          ? ''
          : formatMinorForInput(initial.price!, currency),
    );
    _postage = TextEditingController(
      text: initial.postage == 0
          ? ''
          : formatMinorForInput(initial.postage, currency),
    );
    _description = TextEditingController(text: initial.description);
  }

  Future<void> _loadLatest() async {
    if (!await widget.controller.reloadVersion() || !mounted) {
      return;
    }
    final now = widget.controller.draft;
    final currency = widget.shop.rules.currency;
    void show(TextEditingController field, String text) {
      if (field.text != text) {
        field.text = text;
      }
    }

    show(_title, now.title);
    show(_description, now.description);
    if (_priceError != null || parseMoney(_price.text, currency) != now.price) {
      show(
        _price,
        now.price == null ? '' : formatMinorForInput(now.price!, currency),
      );
    }
    if (_postageError != null ||
        (parseMoney(_postage.text, currency) ?? 0) != now.postage) {
      show(
        _postage,
        now.postage == 0 ? '' : formatMinorForInput(now.postage, currency),
      );
    }
    setState(() => _loaded++);
    _setMoneyError(isPostage: false, code: null);
    _setMoneyError(isPostage: true, code: null);
  }

  @override
  void dispose() {
    _title.dispose();
    _price.dispose();
    _postage.dispose();
    _description.dispose();
    super.dispose();
  }

  void _onMoneyChanged(String raw, {required bool isPostage}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      _setMoneyError(isPostage: isPostage, code: null);
      widget.controller.updateDraft(
        isPostage
            ? widget.controller.draft.copyWith(postage: 0)
            : widget.controller.draft.copyWith(clearPrice: true),
        clearFieldError: isPostage ? 'postage' : 'price',
      );
      return;
    }
    final parsed = parseMoney(trimmed, widget.shop.rules.currency);
    if (parsed == null) {
      _setMoneyError(isPostage: isPostage, code: 'format');
      return;
    }
    _setMoneyError(isPostage: isPostage, code: null);
    widget.controller.updateDraft(
      isPostage
          ? widget.controller.draft.copyWith(postage: parsed)
          : widget.controller.draft.copyWith(price: parsed),
      clearFieldError: isPostage ? 'postage' : 'price',
    );
  }

  void _setMoneyError({required bool isPostage, required String? code}) {
    setState(() {
      if (isPostage) {
        _postageError = code;
      } else {
        _priceError = code;
      }
    });
    widget.onMoneyErrorChanged(_priceError, _postageError);
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    final locale = Localizations.localeOf(context);
    final rules = widget.shop.rules;
    final draft = widget.controller.draft;
    final errors = widget.controller.fieldErrors;
    final category = widget.shop.categoryBySlug(draft.category);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SaveStatusBar(
          status: widget.controller.status,
          problem: widget.controller.lastProblem,
          onReloadVersion: () => unawaited(_loadLatest()),
        ),
        const SizedBox(height: 12),
        KeyedSubtree(
          key: widget.fieldKeys['photos'],
          child: PhotoStrip(
            shop: widget.shop,
            controller: widget.controller,
            onTakePhoto: widget.onTakePhoto,
            onPickGallery: widget.onPickGallery,
            errorText: fieldErrorText(errors['photos'], texts),
          ),
        ),
        const SizedBox(height: 16),
        KeyedSubtree(
          key: widget.fieldKeys['title'],
          child: OwnDirection(
            controller: _title,
            builder: (direction, align) => TextField(
              controller: _title,
              textDirection: direction,
              textAlign: align,
              maxLength: rules.titleMax,
              decoration: InputDecoration(
                labelText: texts.fieldTitle,
                errorText: fieldErrorText(errors['title'], texts),
              ),
              onChanged: (String v) => widget.controller.updateDraft(
                widget.controller.draft.copyWith(title: v),
                clearFieldError: 'title',
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        KeyedSubtree(
          key: widget.fieldKeys['category'],
          child: CategoryPickerRow(
            label: texts.fieldCategory,
            value: category?.names.forLocale(locale) ?? texts.chooseCategory,
            hasValue: category != null,
            errorText: fieldErrorText(errors['category'], texts),
            onTap: widget.onPickCategory,
          ),
        ),
        const SizedBox(height: 16),
        KeyedSubtree(
          key: widget.fieldKeys['condition'],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(texts.fieldCondition, style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final cond in ItemCondition.values)
                    ChoiceBox(
                      label: conditionLabel(cond, texts),
                      selected: draft.condition == cond,
                      onTap: () => widget.controller.updateDraft(
                        widget.controller.draft.copyWith(condition: cond),
                        clearFieldError: 'condition',
                      ),
                    ),
                ],
              ),
              if (errors['condition'] != null) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  fieldErrorText(errors['condition'], texts)!,
                  style: theme.textTheme.bodySmall?.copyWith(color: ink.bad),
                ),
              ],
            ],
          ),
        ),
        if (category != null && category.details.isNotEmpty)
          KeyedSubtree(
            key: widget.fieldKeys['details'],
            child: CategoryDetailsFields(
              key: ValueKey<int>(_loaded),
              category: category,
              values: draft.details,
              fieldErrors: errors,
              onChanged: (String key, String value) {
                final next = Map<String, String>.from(
                  widget.controller.draft.details,
                );
                if (value.trim().isEmpty) {
                  next.remove(key);
                } else {
                  next[key] = value;
                }
                widget.controller.updateDraft(
                  widget.controller.draft.copyWith(details: next),
                  clearFieldError: 'details.$key',
                );
              },
            ),
          ),
        SizedBox(height: aboveField(context)),
        KeyedSubtree(
          key: widget.fieldKeys['price'],
          child: TextField(
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: texts.fieldPrice(rules.currency),
              errorText: fieldErrorText(_priceError ?? errors['price'], texts),
            ),
            onChanged: (String v) => _onMoneyChanged(v, isPostage: false),
          ),
        ),
        SizedBox(height: aboveField(context)),
        KeyedSubtree(
          key: widget.fieldKeys['postage'],
          child: TextField(
            controller: _postage,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: texts.fieldPostage(rules.currency),
              errorText: fieldErrorText(
                _postageError ?? errors['postage'],
                texts,
              ),
            ),
            onChanged: (String v) => _onMoneyChanged(v, isPostage: true),
          ),
        ),
        SizedBox(height: aboveField(context)),
        KeyedSubtree(
          key: widget.fieldKeys['description'],
          child: OwnDirection(
            controller: _description,
            builder: (direction, align) => TextField(
              controller: _description,
              textDirection: direction,
              textAlign: align,
              maxLines: 4,
              maxLength: rules.descriptionMax,
              decoration: InputDecoration(
                labelText: texts.fieldDescription,
                errorText: fieldErrorText(errors['description'], texts),
              ),
              onChanged: (String v) => widget.controller.updateDraft(
                widget.controller.draft.copyWith(description: v),
                clearFieldError: 'description',
              ),
            ),
          ),
        ),
        if (widget.controller.lastProblem != null &&
            widget.controller.fieldErrors.isEmpty &&
            widget.controller.status != SaveStatus.conflict &&
            widget.controller.status != SaveStatus.failed) ...<Widget>[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(
              problemText(widget.controller.lastProblem!, texts),
              style: theme.textTheme.bodyMedium?.copyWith(color: ink.bad),
            ),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: widget.submitting ? null : widget.onSubmit,
          child: Text(
            widget.controller.isLive ? texts.saveChanges : texts.putItUp,
          ),
        ),
      ],
    );
  }
}
