import 'dart:async';
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:sparkmate/screens/match_popup_screen.dart';
import 'package:sparkmate/screens/premium_paywall_screen.dart';
import 'package:sparkmate/screens/profile_detail_screen.dart';
import 'package:sparkmate/services/match_service.dart';
import 'package:sparkmate/services/pulse_service.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';
import 'package:sparkmate/widgets/pulse_widgets.dart';
import 'package:sparkmate/widgets/spark_ui.dart';

/// The Daily Pulse tab: today's either/or question, a countdown, and once
/// you've answered, everyone else's answers to react to.
class PulseScreen extends StatefulWidget {
  const PulseScreen({super.key});

  @override
  State<PulseScreen> createState() => _PulseScreenState();
}

enum _Filter { all, matched, clashed }

class _PulseScreenState extends State<PulseScreen> {
  final _myUid = FirebaseAuth.instance.currentUser!.uid;
  final _takeController = TextEditingController();
  String? _pick; // "A" / "B" while composing
  bool _submitting = false;
  bool _loading = false;
  String? _error;
  _Filter _filter = _Filter.all;
  final Set<String> _sending = {};

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _takeController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await PulseService.refresh();
    } catch (e) {
      debugPrint('Pulse load failed: $e');
      if (mounted) setState(() => _error = "Couldn't load today's Pulse.");
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _message(Object e, String fallback) =>
      e is FirebaseFunctionsException && (e.message ?? '').isNotEmpty ? e.message! : fallback;

  void _toast(String text, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), action: action));
  }

  Future<void> _submit(PulseFeed feed) async {
    final pick = _pick;
    if (pick == null || _submitting) return;
    if (!_takeValid(_takeController.text)) {
      _toast('Add a short take to share why you picked that side.');
      return;
    }
    setState(() => _submitting = true);
    try {
      await PulseService.submit(feed.prompt.id, pick, _takeController.text);
      HapticFeedback.mediumImpact();
      await PulseService.refresh();
      _takeController.clear();
      _pick = null;
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'already-exists' || e.code == 'failed-precondition') {
        await PulseService.refresh().catchError((_) => feed);
      }
      _toast(_message(e, "Couldn't send your answer. Try again."));
    } catch (e) {
      _toast("Couldn't send your answer. Try again.");
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _react(PulseFeed feed, PulseCard card, String reaction) async {
    if (_sending.contains(card.uid)) return;
    if (feed.likesLeft <= 0) {
      _toast(
        "You've used today's ${feed.likesLimit} Pulse Likes.",
        action: SnackBarAction(
          label: 'Get more',
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PremiumPaywallScreen()),
          ).then((v) {
            if (v == true) _refresh();
          }),
        ),
      );
      return;
    }
    setState(() => _sending.add(card.uid));
    HapticFeedback.lightImpact();
    try {
      final left = await PulseService.like(card.uid, reaction);
      final current = PulseService.feed.value;
      if (current != null) {
        PulseService.feed.value = current.copyWith(
          likesLeft: left,
          cards: current.cards.where((c) => c.uid != card.uid).toList(),
        );
      }
      final matched = await MatchService()
          .waitForMatch(_myUid, card.uid, timeout: const Duration(seconds: 6));
      if (!mounted) return;
      if (matched) {
        HapticFeedback.heavyImpact();
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MatchPopupScreen(
              name: card.name.isEmpty ? 'Your match' : card.name,
              photoUrl: card.photoUrl,
              otherUserId: card.uid,
            ),
          ),
        );
      } else {
        _toast('Pulse Like sent to ${card.name.isEmpty ? 'them' : card.name} ⚡');
      }
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'already-exists' || e.code == 'not-found') {
        final current = PulseService.feed.value;
        if (current != null) {
          PulseService.feed.value = current.copyWith(
            cards: current.cards.where((c) => c.uid != card.uid).toList(),
          );
        }
      } else if (e.code == 'resource-exhausted') {
        final current = PulseService.feed.value;
        if (current != null) PulseService.feed.value = current.copyWith(likesLeft: 0);
      }
      _toast(_message(e, "Couldn't send your like. Try again."));
    } catch (_) {
      _toast("Couldn't send your like. Try again.");
    } finally {
      if (mounted) setState(() => _sending.remove(card.uid));
    }
  }

  Future<void> _peek(PulseCard card) async {
    var user = <String, dynamic>{
      'uid': card.uid,
      'name': card.name,
      'age': card.age,
      'photoUrl': card.photoUrl,
    };
    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(card.uid).get();
      if (doc.exists) user = {...doc.data()!, 'uid': card.uid};
    } catch (_) {}
    if (!mounted) return;
    Navigator.push(
      context,
      ProfileDetailScreen.route(ProfileDetailScreen(user: user, showActions: false)),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(context),
      body: SafeArea(
        bottom: false,
        child: ValueListenableBuilder<PulseFeed?>(
          valueListenable: PulseService.feed,
          builder: (context, feed, _) {
            if (feed == null) {
              return Center(
                child: _error == null
                    ? CircularProgressIndicator(color: AppColors.themePrimary(context))
                    : _errorView(),
              );
            }
            return RefreshIndicator(
              onRefresh: _refresh,
              color: AppColors.themePrimary(context),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                slivers: [
                  SliverToBoxAdapter(child: _header(feed)),
                  if (!feed.answered) ...[
                    SliverToBoxAdapter(child: _composer(feed)),
                    SliverToBoxAdapter(child: _lockedPreview(feed)),
                  ] else ...[
                    SliverToBoxAdapter(child: _myAnswer(feed)),
                    SliverToBoxAdapter(child: _filterBar(feed)),
                    ..._feedSlivers(feed),
                  ],
                  const SliverToBoxAdapter(child: SizedBox(height: 40)),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _errorView() {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_error!, style: AppType.sans(context, size: 15, color: AppColors.textSecondary(context))),
          const SizedBox(height: 14),
          OutlinedButton(onPressed: _refresh, child: const Text('Try again')),
        ],
      ),
    );
  }

  Widget _header(PulseFeed feed) {
    final answered = feed.prompt.answerCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
                decoration: BoxDecoration(
                  color: AppColors.cta(context),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bolt_rounded, size: 14, color: AppColors.onCta(context)),
                    const SizedBox(width: 3),
                    Text('DAILY PULSE', style: AppType.eyebrow(context, color: AppColors.onCta(context))),
                  ],
                ),
              ),
              const Spacer(),
              _Countdown(until: feed.prompt.expiresAt, onDone: _refresh),
            ],
          ),
          const SizedBox(height: 22),
          Text(feed.prompt.question, style: AppType.serif(context, size: 36, height: 1.08))
              .animate(key: ValueKey(feed.prompt.id))
              .fadeIn(duration: 400.ms)
              .slideY(begin: 0.15, end: 0, curve: Curves.easeOutCubic),
          if (answered > 0) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const _LiveDot(),
                const SizedBox(width: 8),
                Text(
                  '$answered ${answered == 1 ? 'person has' : 'people have'} answered tonight',
                  style: AppType.sans(context, size: 12.5, color: AppColors.textSecondary(context)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ── Before answering ───────────────────────────────────────────────────

  bool _takeValid(String text) => text.trim().characters.length >= PulseService.takeMinLength;

  Widget _composer(PulseFeed feed) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_pick == null ? 'PICK A SIDE' : 'NICE PICK', style: AppType.eyebrow(context)),
          const SizedBox(height: 10),
          SizedBox(
            height: 148,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Row(
                  children: [
                    Expanded(child: _sideButton('A', feed.prompt.optionA)),
                    const SizedBox(width: 10),
                    Expanded(child: _sideButton('B', feed.prompt.optionB)),
                  ],
                ),
                IgnorePointer(
                  child: Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.background(context),
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.divider(context)),
                    ),
                    child: Text('or',
                        style: AppType.serif(context, size: 14, italic: true, color: AppColors.textSecondary(context))),
                  ),
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            child: _pick == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _takeController,
                      builder: (context, value, _) => _takeComposer(feed, value.text),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// The required short take and the submit button.
  Widget _takeComposer(PulseFeed feed, String text) {
    final length = text.trim().characters.length;
    final valid = _takeValid(text);
    OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: color, width: width),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('YOUR TAKE', style: AppType.eyebrow(context)),
            const SizedBox(width: 6),
            Text('· required', style: AppType.sans(context, size: 11, color: AppColors.textTertiary(context))),
            const Spacer(),
            Text('$length/${PulseService.takeMaxLength}',
                style: AppType.sans(context, size: 11.5, color: AppColors.textTertiary(context))
                    .copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _takeController,
          maxLength: PulseService.takeMaxLength,
          maxLines: 3,
          minLines: 2,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) {
            if (valid) _submit(feed);
          },
          style: AppType.serif(context, size: 18, height: 1.35),
          decoration: InputDecoration(
            hintText: 'Defend your pick in one line…',
            hintStyle: AppType.serif(context, size: 18, italic: true, color: AppColors.textTertiary(context)),
            counterText: '',
            filled: true,
            fillColor: AppColors.surface(context),
            contentPadding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            border: border(AppColors.divider(context)),
            enabledBorder: border(AppColors.divider(context)),
            focusedBorder: border(AppColors.textPrimary(context), 1.2),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 54,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 180),
            opacity: valid ? 1 : 0.4,
            child: ElevatedButton(
              onPressed: _submitting || !valid ? null : () => _submit(feed),
              style: ElevatedButton.styleFrom(
                elevation: 0,
                backgroundColor: AppColors.cta(context),
                foregroundColor: AppColors.onCta(context),
                disabledBackgroundColor: AppColors.cta(context),
                disabledForegroundColor: AppColors.onCta(context),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
              ),
              child: _submitting
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.onCta(context)),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('Lock it in',
                            style: AppType.sans(context,
                                size: 16, weight: FontWeight.w700, color: AppColors.onCta(context))),
                        const SizedBox(width: 8),
                        Icon(Icons.arrow_forward_rounded, size: 18, color: AppColors.onCta(context)),
                      ],
                    ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            valid ? "You'll see everyone's answers next." : 'Write a short take to unlock the answers.',
            style: AppType.sans(context, size: 12, color: AppColors.textTertiary(context)),
          ),
        ),
      ],
    );
  }

  Widget _sideButton(String side, PulseOption option) {
    final selected = _pick == side;
    final dimmed = _pick != null && !selected;
    return Semantics(
      button: true,
      selected: selected,
      label: option.label,
      child: GestureDetector(
        onTap: _submitting
            ? null
            : () {
                HapticFeedback.selectionClick();
                setState(() => _pick = side);
              },
        child: AnimatedScale(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutBack,
          scale: dimmed ? 0.96 : 1.0,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: dimmed ? 0.55 : 1,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              height: 148,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              decoration: BoxDecoration(
                color: selected ? AppColors.cta(context) : AppColors.surface(context),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(
                  color: selected ? AppColors.cta(context) : AppColors.divider(context),
                  width: 1.2,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ]
                    : const [],
              ),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.topRight,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                      child: selected
                          ? Icon(Icons.check_circle_rounded,
                              key: const ValueKey('on'), size: 18, color: AppColors.onCta(context))
                          : Icon(Icons.circle_outlined,
                              key: const ValueKey('off'), size: 18, color: AppColors.divider(context)),
                    ),
                  ),
                  const Spacer(),
                  Text(option.emoji, style: const TextStyle(fontSize: 34)),
                  const SizedBox(height: 10),
                  Text(
                    option.label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.sans(context,
                        size: 14,
                        height: 1.25,
                        weight: FontWeight.w700,
                        color: selected ? AppColors.onCta(context) : AppColors.textPrimary(context)),
                  ),
                  const Spacer(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _lockedPreview(PulseFeed feed) {
    final n = feed.count;
    final title = n == 0
        ? 'Be one of the first to answer tonight'
        : '$n ${n == 1 ? 'person' : 'people'} ${feed.expanded ? 'around' : 'near'} you answered today';
    final photos = feed.previews;
    final tiles = photos.isEmpty ? 3 : photos.length.clamp(1, 6);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppType.sans(context, size: 16, weight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text('Answer to unlock their takes and send Pulse Likes.',
              style: AppType.sans(context, size: 13, color: AppColors.textSecondary(context))),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.78,
            children: [
              for (var i = 0; i < tiles; i++)
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (i < photos.length)
                        ImageFiltered(
                          imageFilter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                          child: CachedNetworkImage(
                            imageUrl: photos[i],
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) => Container(color: AppColors.surfaceAlt(context)),
                          ),
                        )
                      else
                        Container(color: AppColors.surfaceAlt(context)),
                      Container(color: Colors.black.withValues(alpha: 0.18)),
                      const Center(child: Icon(Icons.lock_rounded, color: Colors.white, size: 22)),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ── After answering ────────────────────────────────────────────────────

  Widget _myAnswer(PulseFeed feed) {
    final option = feed.prompt.option(feed.myOption!);
    final muted = AppColors.onCta(context).withValues(alpha: 0.6);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(
          color: AppColors.cta(context),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('YOUR PICK', style: AppType.eyebrow(context, color: muted)),
                const Spacer(),
                Icon(Icons.lock_rounded, size: 13, color: muted),
                const SizedBox(width: 4),
                Text('Locked in', style: AppType.sans(context, size: 11.5, color: muted)),
              ],
            ),
            const SizedBox(height: 10),
            Text(option.text,
                style: AppType.sans(context, size: 15, weight: FontWeight.w700, color: AppColors.onCta(context))),
            if (feed.myTake.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('“${feed.myTake}”',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.serif(context, size: 18, italic: true, height: 1.3, color: AppColors.onCta(context))),
            ],
          ],
        ),
      ),
    ).animate().fadeIn(duration: 300.ms).scaleXY(begin: 0.97, end: 1, curve: Curves.easeOutCubic);
  }

  Widget _filterBar(PulseFeed feed) {
    Widget chip(_Filter f, String label) => SparkChip(
          label: label,
          dense: true,
          selected: _filter == f,
          onTap: () => setState(() => _filter = f),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                chip(_Filter.all, 'All'),
                const SizedBox(width: 8),
                chip(_Filter.matched, '🟢 Matched Vibes'),
                const SizedBox(width: 8),
                chip(_Filter.clashed, '🟠 Clashed'),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '⚡ ${feed.likesLeft} of ${feed.likesLimit} Pulse Likes left today',
            style: AppType.sans(context, size: 12.5, color: AppColors.textTertiary(context)),
          ),
          if (feed.expanded) ...[
            const SizedBox(height: 10),
            const SparkNote("Not many answers nearby yet, so we're showing people further away too.",
                icon: Icons.travel_explore_rounded),
          ],
        ],
      ),
    );
  }

  List<Widget> _feedSlivers(PulseFeed feed) {
    final cards = feed.cards.where((c) {
      switch (_filter) {
        case _Filter.all:
          return true;
        case _Filter.matched:
          return c.matched;
        case _Filter.clashed:
          return !c.matched;
      }
    }).toList();

    if (cards.isEmpty) {
      final text = feed.cards.isEmpty
          ? "You're all caught up. More answers roll in through the night, so check back soon."
          : _filter == _Filter.matched
              ? 'Nobody picked your side yet.'
              : 'Nobody picked the other side yet.';
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 48, 32, 0),
            child: Column(
              children: [
                const Text('🌙', style: TextStyle(fontSize: 44)),
                const SizedBox(height: 12),
                Text(text,
                    textAlign: TextAlign.center,
                    style: AppType.sans(context, size: 14.5, height: 1.45, color: AppColors.textSecondary(context))),
              ],
            ),
          ),
        ),
      ];
    }

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        sliver: SliverList.separated(
          itemCount: cards.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, i) {
            final card = cards[i];
            return _PulseAnswerCard(
              key: ValueKey(card.uid),
              card: card,
              option: feed.prompt.option(card.option),
              sending: _sending.contains(card.uid),
              onPeek: () => _peek(card),
              onReact: (r) => _react(feed, card, r),
            ).animate().fadeIn(duration: 300.ms, delay: (i.clamp(0, 6) * 40).ms).slideY(begin: 0.06, end: 0);
          },
        ),
      ),
    ];
  }
}

class _PulseAnswerCard extends StatelessWidget {
  const _PulseAnswerCard({
    super.key,
    required this.card,
    required this.option,
    required this.sending,
    required this.onPeek,
    required this.onReact,
  });

  final PulseCard card;
  final PulseOption option;
  final bool sending;
  final VoidCallback onPeek;
  final ValueChanged<String> onReact;

  static const _short = {
    'agree': ('💯', '100% Agree'),
    'laugh': ('😂', 'Made me laugh'),
    'disagree': ('🤨', 'Hard disagree'),
  };

  @override
  Widget build(BuildContext context) {
    final distance = card.distanceKm;
    final details = [
      if (card.age != null) '${card.age}',
      if (distance != null) '${distance < 10 ? distance.toStringAsFixed(1) : distance.round()} km away',
    ].join(' · ');

    return SparkCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: onPeek,
                child: CircleAvatar(
                  radius: 22,
                  backgroundColor: AppColors.surfaceAlt(context),
                  backgroundImage: card.photoUrl.isEmpty ? null : CachedNetworkImageProvider(card.photoUrl),
                  child: card.photoUrl.isEmpty
                      ? Text(card.name.isEmpty ? '?' : card.name[0].toUpperCase(),
                          style: AppType.sans(context, size: 16, weight: FontWeight.w700))
                      : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: onPeek,
                  behavior: HitTestBehavior.opaque,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(card.name.isEmpty ? 'Someone' : card.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.sans(context, size: 15.5, weight: FontWeight.w700)),
                          ),
                          if (card.verified) ...[
                            const SizedBox(width: 4),
                            Icon(Icons.verified_rounded, size: 15, color: AppColors.textSecondary(context)),
                          ],
                        ],
                      ),
                      if (details.isNotEmpty)
                        Text(details,
                            style: AppType.sans(context, size: 12.5, color: AppColors.textTertiary(context))),
                    ],
                  ),
                ),
              ),
              VibeBadge(matched: card.matched, compact: true),
            ],
          ),
          const SizedBox(height: 14),
          Text(option.text,
              style: AppType.sans(context, size: 13, weight: FontWeight.w600, color: AppColors.textSecondary(context))),
          if (card.take.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(card.take, style: AppType.serif(context, size: 21, weight: FontWeight.w500, height: 1.3)),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              for (final entry in _short.entries) ...[
                if (entry.key != 'agree') const SizedBox(width: 8),
                Expanded(
                  child: _ReactionButton(
                    emoji: entry.value.$1,
                    label: entry.value.$2,
                    enabled: !sending,
                    onTap: () => onReact(entry.key),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ReactionButton extends StatelessWidget {
  const _ReactionButton({
    required this.emoji,
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final String emoji;
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceAlt(context).withValues(alpha: enabled ? 0.7 : 0.35),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Column(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 18)),
              const SizedBox(height: 3),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.sans(context, size: 11.5, weight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Ends in 4h 12m 09s", ticking every second.
class _Countdown extends StatefulWidget {
  const _Countdown({required this.until, required this.onDone});
  final DateTime until;
  final VoidCallback onDone;

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  Timer? _timer;
  bool _fired = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void didUpdateWidget(covariant _Countdown old) {
    super.didUpdateWidget(old);
    if (old.until != widget.until) _fired = false;
  }

  void _tick() {
    if (!mounted) return;
    if (!_fired && !widget.until.isAfter(DateTime.now())) {
      _fired = true;
      widget.onDone();
    }
    setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    var left = widget.until.difference(DateTime.now());
    if (left.isNegative) left = Duration.zero;
    String two(int n) => n.toString().padLeft(2, '0');
    final text = 'Ends in ${left.inHours}h ${two(left.inMinutes % 60)}m ${two(left.inSeconds % 60)}s';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.divider(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.timer_outlined, size: 14, color: AppColors.textSecondary(context)),
          const SizedBox(width: 5),
          Text(text,
              style: AppType.sans(context,
                  size: 12, weight: FontWeight.w600, color: AppColors.textSecondary(context))
                  .copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      ),
    );
  }
}

/// A small, softly pulsing dot for live counts.
class _LiveDot extends StatelessWidget {
  const _LiveDot();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 10,
      height: 10,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(color: AppColors.success, shape: BoxShape.circle),
          )
              .animate(onPlay: (c) => c.repeat())
              .scaleXY(begin: 0.6, end: 1.6, duration: 1400.ms, curve: Curves.easeOut)
              .fadeOut(duration: 1400.ms),
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(color: AppColors.success, shape: BoxShape.circle),
          ),
        ],
      ),
    );
  }
}
