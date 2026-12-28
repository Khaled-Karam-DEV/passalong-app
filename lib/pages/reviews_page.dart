import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/api.dart';
import '../data/models.dart';
import '../data/trusts.dart';
import '../l10n/made/texts.dart';
import '../parts/deal_text.dart';
import '../parts/format.dart';
import '../parts/look.dart';
import '../parts/problems.dart';
import '../parts/stars.dart';
import '../parts/status_rows.dart';

/// What others say about somebody.
class ReviewsPage extends StatefulWidget {
  const ReviewsPage({super.key, required this.api, required this.person});

  final Api api;
  final Person person;

  @override
  State<ReviewsPage> createState() => _ReviewsPageState();
}

class _ReviewsPageState extends State<ReviewsPage> {
  final List<Review> _rows = <Review>[];
  ReviewList? _newest;
  ApiProblem? _problem;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_loading) {
      return;
    }
    setState(() {
      _loading = true;
      _problem = null;
    });
    try {
      final list = await Trusts(
        widget.api,
      ).reviewsAbout(widget.person.id, cursor: _newest?.next);
      if (mounted) {
        setState(() {
          _newest = list;
          _rows.addAll(list.rows);
        });
      }
    } on ApiProblem catch (problem) {
      if (mounted) {
        setState(() => _problem = problem);
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: Look.of(context).ink.ink2,
    );
    final newest = _newest;
    final average = newest?.average;
    return Scaffold(
      appBar: AppBar(title: Text(nameOf(widget.person, texts))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsetsDirectional.all(16),
          children: <Widget>[
            Text(texts.reviewsHeading, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            if (newest != null)
              Text(
                average == null
                    ? texts.reviewsNone
                    : texts.reviewsAverage(newest.count, starsText(average)),
                style: quiet,
              )
            else if (_problem == null)
              Text(texts.loading, style: quiet),
            for (final review in _rows) ...<Widget>[
              const Divider(height: 32),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Stars(stars: review.stars),
              ),
              if (review.words.isNotEmpty)
                Text(own(review.words), style: theme.textTheme.bodyLarge),
              Text(
                review.afterBuying
                    ? texts.reviewByBuyer(
                        nameOf(review.by, texts),
                        formatMoment(review.at, locale),
                      )
                    : texts.reviewBySeller(
                        nameOf(review.by, texts),
                        formatMoment(review.at, locale),
                      ),
                style: quiet,
              ),
            ],
            if (_problem case final ApiProblem problem)
              RetryRow(
                message: problemText(problem, texts),
                onRetry: () => unawaited(_load()),
              )
            else if (newest?.next != null)
              TextButton(
                onPressed: _loading ? null : () => unawaited(_load()),
                child: Text(texts.talksOlder),
              ),
          ],
        ),
      ),
    );
  }
}
