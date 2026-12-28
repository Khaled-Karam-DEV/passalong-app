import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/api.dart';
import '../data/deals.dart';
import '../data/live_line.dart';
import '../data/models.dart';
import '../l10n/made/texts.dart';
import 'look.dart';
import 'problems.dart';
import 'status_rows.dart';

/// A list that loads page by page and loads again when the server says that
/// something changed.
class LiveList<T> extends StatefulWidget {
  const LiveList({
    super.key,
    required this.deals,
    required this.load,
    required this.idOf,
    required this.row,
    required this.empty,
    this.header = const <Widget>[],
    this.onLoaded,
  });

  final Deals deals;
  final Future<RowPage<T>> Function(String? cursor) load;
  final String Function(T one) idOf;
  final Widget Function(BuildContext context, T one) row;
  final String empty;
  final List<Widget> header;
  final VoidCallback? onLoaded;

  @override
  State<LiveList<T>> createState() => _LiveListState<T>();
}

class _LiveListState<T> extends State<LiveList<T>> {
  late final StreamSubscription<LiveNews> _news;
  List<T> _rows = <T>[];
  String? _next;
  ApiProblem? _problem;
  bool _loaded = false;
  bool _loadingMore = false;
  int _turn = 0;

  @override
  void initState() {
    super.initState();
    _news = widget.deals.news.listen((_) => unawaited(_load()));
    unawaited(_load());
  }

  @override
  void dispose() {
    unawaited(_news.cancel());
    super.dispose();
  }

  Future<void> _load() async {
    final turn = ++_turn;
    try {
      final page = await widget.load(null);
      if (!mounted || turn != _turn) {
        return;
      }
      setState(() {
        _rows = page.rows;
        _next = page.next;
        _problem = null;
        _loaded = true;
        _loadingMore = false;
      });
      widget.onLoaded?.call();
    } on ApiProblem catch (problem) {
      if (mounted && turn == _turn) {
        setState(() {
          _problem = problem;
          _loadingMore = false;
        });
      }
    }
  }

  Future<void> _more() async {
    final cursor = _next;
    if (cursor == null || _loadingMore) {
      return;
    }
    final turn = _turn;
    setState(() => _loadingMore = true);
    try {
      final page = await widget.load(cursor);
      if (!mounted || turn != _turn) {
        return;
      }
      final known = _rows.map(widget.idOf).toSet();
      setState(() {
        _rows = <T>[
          ..._rows,
          ...page.rows.where((T one) => !known.contains(widget.idOf(one))),
        ];
        _next = page.next;
        _loadingMore = false;
      });
    } on ApiProblem catch (problem) {
      if (mounted && turn == _turn) {
        setState(() {
          _problem = problem;
          _loadingMore = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: Look.of(context).ink.ink2,
    );
    final before = <Widget>[
      ...widget.header,
      if (_problem != null) ...<Widget>[
        RetryRow(
          message: problemText(_problem!, texts),
          onRetry: () => unawaited(_load()),
        ),
        const SizedBox(height: 12),
      ] else if (!_loaded)
        Text(texts.loading, style: quiet)
      else if (_rows.isEmpty)
        Text(widget.empty, style: quiet),
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsetsDirectional.all(16),
        itemCount: before.length + _rows.length + (_next == null ? 0 : 1),
        itemBuilder: (BuildContext context, int index) {
          if (index < before.length) {
            return before[index];
          }
          final at = index - before.length;
          if (at < _rows.length) {
            return Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 8),
              child: widget.row(context, _rows[at]),
            );
          }
          return Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: _loadingMore ? null : () => unawaited(_more()),
              child: Text(_loadingMore ? texts.loading : texts.talksOlder),
            ),
          );
        },
      ),
    );
  }
}
