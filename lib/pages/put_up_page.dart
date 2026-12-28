import 'dart:async';

import 'package:flutter/material.dart' hide Ink;
import 'package:flutter/services.dart';

import '../data/api.dart';
import '../data/draft_controller.dart';
import '../data/models.dart';
import '../data/photo_picker.dart';
import '../data/shop.dart';
import '../l10n/made/texts.dart';
import '../parts/put_up_form.dart';
import '../parts/put_up_widgets.dart';
import '../parts/small.dart';
import 'item_page.dart';
import 'sign_in_page.dart';

class PutUpPage extends StatefulWidget {
  const PutUpPage({
    super.key,
    required this.shop,
    required this.photoPicker,
    this.editingItem,
    this.initialFieldErrors,
    this.isTab = false,
    this.recoveredPhotos,
  });

  final Shop shop;
  final PhotoPicker photoPicker;
  final Item? editingItem;
  final Map<String, String>? initialFieldErrors;
  final bool isTab;
  final ValueNotifier<List<PickedPhoto>>? recoveredPhotos;

  @override
  State<PutUpPage> createState() => _PutUpPageState();
}

class _PutUpPageState extends State<PutUpPage> {
  static const List<String> _fieldOrder = <String>[
    'photos',
    'title',
    'category',
    'condition',
    'details',
    'price',
    'postage',
    'description',
  ];

  late final DraftController _controller;
  final Map<String, GlobalKey> _fieldKeys = <String, GlobalKey>{
    for (final name in _fieldOrder) name: GlobalKey(),
  };

  String? _lastMemberId;
  String? _ownerMemberId;
  String? _priceError;
  String? _postageError;
  bool _submitting = false;
  bool _askingLeave = false;
  int _formVersion = 0;

  @override
  void initState() {
    super.initState();
    _lastMemberId = widget.shop.session.member?.id;
    _ownerMemberId = _lastMemberId;
    _controller = DraftController(
      shop: widget.shop,
      initialItem: widget.editingItem,
    );
    final errors = widget.initialFieldErrors;
    if (errors != null && errors.isNotEmpty) {
      _controller.setFieldErrors(errors);
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToFirst());
    }
    widget.shop.session.addListener(_onSessionChanged);
    widget.recoveredPhotos?.addListener(_consumeRecovered);
    _consumeRecovered();
  }

  void _onSessionChanged() {
    final memberId = widget.shop.session.member?.id;
    if (memberId == _lastMemberId) return;
    _lastMemberId = memberId;
    final switchedOther =
        !widget.isTab &&
        memberId != null &&
        _ownerMemberId != null &&
        memberId != _ownerMemberId;
    if (widget.isTab || switchedOther) {
      _ownerMemberId = memberId;
      _controller.resetForNewDraft();
      setState(() {
        _priceError = null;
        _postageError = null;
        _submitting = false;
        _formVersion++;
      });
    } else if (memberId == null) {
      _controller.pauseTimers();
    } else {
      _ownerMemberId ??= memberId;
    }
    if (memberId != null) _consumeRecovered();
  }

  void _consumeRecovered() {
    final notifier = widget.recoveredPhotos;
    if (notifier == null ||
        notifier.value.isEmpty ||
        !widget.shop.session.isSignedIn) {
      return;
    }
    final batch = List<PickedPhoto>.from(notifier.value);
    notifier.value = const <PickedPhoto>[];
    unawaited(_controller.addPhotos(batch));
  }

  @override
  void dispose() {
    widget.shop.session.removeListener(_onSessionChanged);
    widget.recoveredPhotos?.removeListener(_consumeRecovered);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickCategory() async {
    final chosen = await showCategoryPicker(context, widget.shop.categories);
    if (chosen != null && mounted) {
      _controller.updateDraft(
        _controller.draft.copyWith(
          category: chosen,
          details: const <String, String>{},
        ),
        clearFieldError: 'category',
      );
    }
  }

  Future<void> _pickPhotos(Future<List<PickedPhoto>> Function() pick) async {
    try {
      final photos = await pick();
      if (photos.isNotEmpty && mounted) {
        await _controller.addPhotos(photos);
      }
    } on PhotoPickException {
      if (mounted) {
        _controller.setProblem(ApiProblem(status: 0, code: 'photo_denied'));
      }
    } on PlatformException {
      if (mounted) {
        _controller.setProblem(ApiProblem(status: 0, code: 'photo_denied'));
      }
    }
  }

  Future<void> _takePhoto() => _pickPhotos(() async {
    final photo = await widget.photoPicker.pickFromCamera();
    return photo == null ? const <PickedPhoto>[] : <PickedPhoto>[photo];
  });

  Future<void> _pickGallery() {
    final remaining =
        widget.shop.rules.photosMax -
        _controller.photos.length -
        _controller.uploads.length;
    if (remaining <= 0) return Future<void>.value();
    return _pickPhotos(
      () => widget.photoPicker.pickFromGallery(limit: remaining),
    );
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (_priceError != null || _postageError != null) {
      _scrollToFirst();
      return;
    }
    setState(() => _submitting = true);
    if (_controller.isLive) {
      await _controller.waitForActiveUploads();
      final ok = await _controller.flushSave();
      if (!mounted) return;
      setState(() => _submitting = false);
      if (ok && !widget.isTab && Navigator.of(context).canPop()) {
        Navigator.of(context).pop(_controller.item);
      } else {
        _scrollToFirst();
      }
      return;
    }

    final published = await _controller.publish();
    if (!mounted) return;
    setState(() => _submitting = false);
    if (published == null) {
      _scrollToFirst();
      return;
    }
    if (widget.isTab) {
      _controller.resetForNewDraft();
      setState(() {
        _priceError = null;
        _postageError = null;
        _formVersion++;
      });
      openPageLater(
        context,
        ItemPage(
          itemId: published.id,
          shop: widget.shop,
          photoPicker: widget.photoPicker,
        ),
      );
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(published);
    }
  }

  void _scrollToFirst() {
    final errors = <String, String>{
      ..._controller.fieldErrors,
      'price': ?_priceError,
      'postage': ?_postageError,
    };
    final duration = mounted && MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 250);
    for (final field in _fieldOrder) {
      final hasMatch =
          errors.containsKey(field) ||
          (field == 'details' &&
              errors.keys.any((String k) => k.startsWith('details.')));
      if (!hasMatch) continue;
      final ctx = _fieldKeys[field]?.currentContext;
      if (ctx != null) {
        unawaited(
          Scrollable.ensureVisible(ctx, duration: duration, alignment: 0.1),
        );
      }
      return;
    }
  }

  Future<void> _handlePop(bool didPop) async {
    if (didPop || _askingLeave) return;
    if (_priceError != null || _postageError != null) {
      _askingLeave = true;
      final texts = Texts.of(context);
      final leave = await askSure(
        context,
        question: texts.putUpInvalidLeave,
        yes: texts.putUpLeave,
      );
      _askingLeave = false;
      if (!mounted) return;
      if (!leave) {
        _scrollToFirst();
        return;
      }
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(_controller.item);
      }
      return;
    }
    if (_controller.hasDirtyChanges) await _controller.flushSave();
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(_controller.item);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final listenable = Listenable.merge(<Listenable>[
      _controller,
      widget.shop.session,
      widget.shop,
    ]);

    return ListenableBuilder(
      listenable: listenable,
      builder: (BuildContext context, Widget? child) {
        if (!widget.shop.session.isSignedIn) {
          return SignInToPutUp(
            isTab: widget.isTab,
            onSignIn: () => openPageLater(
              context,
              SignInPage(session: widget.shop.session, shop: widget.shop),
            ),
          );
        }
        final heading = widget.editingItem != null
            ? texts.editItemHeading
            : texts.putUpHeading;
        final body = SingleChildScrollView(
          padding: const EdgeInsetsDirectional.all(16),
          child: PutUpForm(
            key: ValueKey<int>(_formVersion),
            shop: widget.shop,
            controller: _controller,
            fieldKeys: _fieldKeys,
            onPickCategory: () => unawaited(_pickCategory()),
            onTakePhoto: () => unawaited(_takePhoto()),
            onPickGallery: () => unawaited(_pickGallery()),
            onMoneyErrorChanged: (String? p, String? post) {
              _priceError = p;
              _postageError = post;
              _controller.setLocalInputBlocked(p != null || post != null);
            },
            onSubmit: () => unawaited(_submit()),
            submitting: _submitting,
          ),
        );

        if (widget.isTab) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 0),
                child: Text(heading, style: theme.textTheme.headlineMedium),
              ),
              Expanded(child: body),
            ],
          );
        }

        return PopScope<Item?>(
          canPop: false,
          onPopInvokedWithResult: (bool didPop, Item? result) =>
              unawaited(_handlePop(didPop)),
          child: Scaffold(
            appBar: AppBar(title: Text(heading)),
            body: SafeArea(child: body),
          ),
        );
      },
    );
  }
}
