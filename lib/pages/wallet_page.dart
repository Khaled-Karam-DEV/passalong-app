import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/api.dart';
import '../data/deals.dart';
import '../data/live_line.dart';
import '../data/models.dart';
import '../l10n/made/texts.dart';
import '../parts/acting.dart';
import '../parts/format.dart';
import '../parts/look.dart';
import '../parts/problems.dart';
import '../parts/small.dart';
import '../parts/status_rows.dart';
import 'order_page.dart';

class WalletPage extends StatefulWidget {
  const WalletPage({super.key, required this.deals});

  final Deals deals;

  @override
  State<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends State<WalletPage> with Acting<WalletPage> {
  late final StreamSubscription<LiveNews> _news;
  final TextEditingController _amount = TextEditingController();
  Wallet? _wallet;
  ApiProblem? _loadProblem;
  int _turn = 0;
  bool _wrong = false;
  int? _paidOut;

  @override
  void initState() {
    super.initState();
    _news = widget.deals.news.listen((LiveNews news) {
      if (news.kind == 'again' || news.kind == 'order') {
        unawaited(_load());
      }
    });
    unawaited(_load());
  }

  @override
  void dispose() {
    unawaited(_news.cancel());
    _amount.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final turn = ++_turn;
    try {
      final wallet = await widget.deals.wallet();
      if (mounted && turn == _turn) {
        setState(() {
          _wallet = wallet;
          _loadProblem = null;
        });
      }
    } on ApiProblem catch (problem) {
      if (mounted && turn == _turn) {
        setState(() => _loadProblem = problem);
      }
    }
  }

  Future<void> _payOut(int free) async {
    if (busy || (_paidOut != null && _amount.text.isEmpty)) {
      // Pressed twice. It went well, and that must stay to be read.
      return;
    }
    final amount = parseMoney(_amount.text, widget.deals.shop.rules.currency);
    final wrong = amount == null || amount <= 0 || amount > free;
    setState(() {
      _wrong = wrong;
      _paidOut = null;
    });
    if (wrong) {
      return;
    }
    Wallet? wallet;
    final done = await act('payout $amount', (String key) async {
      wallet = await widget.deals.payOut(amount, key);
    });
    if (!mounted) {
      return;
    }
    if (done) {
      // What is loading now was asked before the payout.
      _turn++;
      setState(() {
        _wallet = wallet;
        _paidOut = amount;
        _amount.clear();
      });
    } else if (problem?.code == 'too_little_money') {
      unawaited(_load());
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final wallet = _wallet;
    return Scaffold(
      appBar: AppBar(title: Text(texts.walletTitle)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsetsDirectional.all(16),
            children: <Widget>[
              if (_loadProblem != null) ...<Widget>[
                RetryRow(
                  message: problemText(_loadProblem!, texts),
                  onRetry: () => unawaited(_load()),
                ),
                const SizedBox(height: 16),
              ],
              if (wallet != null)
                ..._buildWallet(context, wallet)
              else if (_loadProblem == null)
                Text(texts.loading),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildWallet(BuildContext context, Wallet wallet) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    final rules = widget.deals.shop.rules;
    final quiet = theme.textTheme.bodyMedium?.copyWith(color: ink.ink2);
    const figures = <FontFeature>[FontFeature.tabularFigures()];

    return <Widget>[
      Text(texts.walletFree, style: quiet),
      Text(
        money(wallet.free, rules.currency),
        style: theme.textTheme.displaySmall?.copyWith(fontFeatures: figures),
      ),
      const SizedBox(height: 16),
      Text(texts.walletHeld, style: quiet),
      Text(
        money(wallet.held, rules.currency),
        style: theme.textTheme.titleLarge?.copyWith(
          color: ink.ink2,
          fontFeatures: figures,
        ),
      ),
      Text(texts.walletHeldHelp, style: quiet),
      if (rules.demo && wallet.free > 0) ...<Widget>[
        const SizedBox(height: 24),
        Text(texts.walletPayoutHeading, style: theme.textTheme.titleMedium),
        Text(texts.walletPayoutDemo, style: quiet),
        SizedBox(height: aboveField(context)),
        TextField(
          controller: _amount,
          scrollPadding: aboveKeyboard,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: texts.walletPayoutAmount,
            errorText: _wrong
                ? texts.buyPriceBetween(
                    money(1, rules.currency),
                    money(wallet.free, rules.currency),
                  )
                : null,
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            FilledButton(
              onPressed: busy ? null : () => unawaited(_payOut(wallet.free)),
              child: Text(texts.walletPayoutSend),
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () => _amount.text = formatMinorForInput(
                      wallet.free,
                      rules.currency,
                    ),
              child: Text(texts.walletPayoutAll),
            ),
          ],
        ),
        ProblemLine(problem: problem),
      ],
      if (_paidOut != null)
        Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(top: 12),
            child: Text(
              texts.walletPayoutDone(money(_paidOut!, rules.currency)),
              style: theme.textTheme.bodyMedium?.copyWith(color: ink.good),
            ),
          ),
        ),
      const SizedBox(height: 24),
      if (wallet.lines.isEmpty)
        Text(texts.walletEmpty, style: quiet)
      else ...<Widget>[
        Text(texts.walletLinesHeading, style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final line in wallet.lines) _line(context, line),
      ],
    ];
  }

  Widget _line(BuildContext context, WalletLine line) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    final orderId = line.orderId;
    final currency = widget.deals.shop.rules.currency;
    final sum = line.amount > 0
        ? gain(line.amount, currency)
        : money(line.amount, currency);
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 8),
      child: Sheet(
        padding: const EdgeInsetsDirectional.all(12),
        onTap: orderId == null
            ? null
            : () => openPageLater(
                context,
                OrderPage(
                  deals: widget.deals,
                  orderId: orderId,
                  withTalk: true,
                ),
              ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    line.kind == 'payout'
                        ? texts.walletPayout
                        : texts.walletSettle,
                    style: theme.textTheme.bodyLarge,
                  ),
                  Text(
                    formatMoment(line.at, Localizations.localeOf(context)),
                    style: theme.textTheme.bodySmall?.copyWith(color: ink.ink2),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              sum,
              textDirection: TextDirection.ltr,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: line.amount > 0 ? ink.good : ink.ink,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
