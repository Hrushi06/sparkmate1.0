import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sparkmate/widgets/pulse_widgets.dart';
import 'package:sparkmate/data/profile_options.dart';
import 'package:sparkmate/services/trust_safety_service.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';

/// Full profile: photo gallery on top, then everything the person shared,
/// with their other photos woven between the sections.
///
/// Pull down from the top to close. With [showActions] it pops with
/// "nope", "like" or (when [allowSuperLike]) "superlike".
class ProfileDetailScreen extends StatefulWidget {
  const ProfileDetailScreen({
    super.key,
    required this.user,
    this.showActions = true,
    this.allowSuperLike = false,
    this.initialPhoto = 0,
    this.score,
    this.sharedInterests = const [],
  });

  final Map<String, dynamic> user;
  final bool showActions;
  final bool allowSuperLike;
  final int initialPhoto;
  final int? score;
  final List<String> sharedInterests;

  static String heroTag(Map<String, dynamic> user) => 'profile-photo-${user['uid'] ?? user['name']}';

  /// Slides the profile up from the bottom, like pulling a card open.
  static Route<String> route(ProfileDetailScreen screen) {
    return PageRouteBuilder<String>(
      transitionDuration: const Duration(milliseconds: 420),
      reverseTransitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (_, __, ___) => screen,
      transitionsBuilder: (context, anim, _, child) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: Tween(begin: 0.0, end: 1.0).animate(
            CurvedAnimation(parent: anim, curve: const Interval(0, 0.6, curve: Curves.easeOut)),
          ),
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.12), end: Offset.zero).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  @override
  State<ProfileDetailScreen> createState() => _ProfileDetailScreenState();
}

class _ProfileDetailScreenState extends State<ProfileDetailScreen> {
  late final PageController _pages = PageController(initialPage: _startPhoto);
  late int _photo = _startPhoto;
  bool _closing = false;

  Map<String, dynamic> get u => widget.user;

  int get _startPhoto =>
      widget.initialPhoto.clamp(0, _photos.isEmpty ? 0 : _photos.length - 1);

  List<String> get _photos {
    final list = ((u['photos'] as List?) ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    final main = u['photoUrl'] as String?;
    if (list.isEmpty && main != null && main.isNotEmpty) list.add(main);
    return list;
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _close([String? result]) {
    if (_closing) return;
    _closing = true;
    Navigator.pop(context, result);
  }

  /// Pulling down past the top closes the profile.
  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (!_closing && n is ScrollUpdateNotification && n.dragDetails != null && n.metrics.pixels < -90) {
      HapticFeedback.lightImpact();
      _close();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final photos = _photos;
    final size = MediaQuery.of(context).size;
    final extraPhotos = photos.length > 1
        ? [for (var i = 0; i < photos.length; i++) if (i != _startPhoto) photos[i]]
        : <String>[];

    final sections = <Widget?>[
      _goalCard(),
      _aboutCard(),
      _basicsCard(),
      if (extraPhotos.isNotEmpty) _inlinePhoto(extraPhotos[0]),
      _lifestyleCard(),
      _interestsCard(),
      _pinnedPulsesCard(),
      ..._promptCards(),
      for (final p in extraPhotos.skip(1)) _inlinePhoto(p),
    ].whereType<Widget>().toList();

    return Scaffold(
      backgroundColor: AppColors.background(context),
      body: Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
              slivers: [
                SliverToBoxAdapter(child: _header(photos, size.height * 0.64)),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, widget.showActions ? 130 : 40),
                  sliver: SliverList.separated(
                    itemCount: sections.length + 1,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, i) => i < sections.length ? sections[i] : _safetyFooter(),
                  ),
                ),
              ],
            ),
          ),
          // Top controls stay put while scrolling.
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 12,
            right: 12,
            child: Row(
              children: [
                _glassButton(Icons.keyboard_arrow_down_rounded, 'Close', () => _close()),
                const Spacer(),
                _glassButton(Icons.more_horiz_rounded, 'Report or block', () {
                  TrustSafetyService.showBlockReportMenu(
                      context, (u['uid'] ?? '').toString(), (u['name'] ?? 'User').toString());
                }),
              ],
            ),
          ),
          if (widget.showActions) _actionBar(),
        ],
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────

  Widget _header(List<String> photos, double height) {
    final name = (u['name'] ?? 'User').toString();
    final age = u['age']?.toString() ?? '';
    final verified = u['verificationStatus'] == 'verified';
    final location = ProfileOptions.str(u, 'location');
    final distance = u['distance_miles'] as String?;
    final where = [
      if (location.isNotEmpty) location,
      if (distance != null) '$distance mi away',
    ].join('  ·  ');

    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (photos.isEmpty)
              _noPhoto(name)
            else
              Hero(
                tag: ProfileDetailScreen.heroTag(u),
                // Fly a plain image so the PageView is only ever built once.
                flightShuttleBuilder: (_, __, ___, ____, _____) => CachedNetworkImage(
                  imageUrl: photos[_photo.clamp(0, photos.length - 1)],
                  fit: BoxFit.cover,
                ),
                child: PageView.builder(
                  controller: _pages,
                  itemCount: photos.length,
                  onPageChanged: (i) {
                    HapticFeedback.selectionClick();
                    setState(() => _photo = i);
                  },
                  itemBuilder: (_, i) => CachedNetworkImage(
                    imageUrl: photos[i],
                    fit: BoxFit.cover,
                    placeholder: (_, __) => Container(color: AppColors.surfaceAlt(context)),
                    errorWidget: (_, __, ___) => _noPhoto(name),
                  ),
                ),
              ),
            const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0, 0.2, 0.55, 1],
                    colors: [Color(0x55000000), Color(0x00000000), Color(0x00000000), Color(0xCC000000)],
                  ),
                ),
              ),
            ),
            if (photos.length > 1)
              Positioned(
                top: MediaQuery.of(context).padding.top + 64,
                left: 16,
                right: 16,
                child: Row(
                  children: [
                    for (var i = 0; i < photos.length; i++)
                      Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          height: 3,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: i == _photo ? 0.95 : 0.35),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            Positioned(
              left: 22,
              right: 22,
              bottom: 24,
              child: IgnorePointer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.score != null) ...[
                      _glassPill('${widget.score}% match', Icons.auto_awesome_rounded),
                      const SizedBox(height: 10),
                    ],
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Flexible(
                          child: Text(name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.serif(context, size: 40, color: Colors.white, height: 1)),
                        ),
                        if (age.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Text(age,
                              style: AppType.serif(context,
                                  size: 30, italic: true, color: Colors.white70, height: 1.05)),
                        ],
                        if (verified) ...[
                          const SizedBox(width: 8),
                          const Padding(
                            padding: EdgeInsets.only(bottom: 5),
                            child: Icon(Icons.verified_rounded, color: Colors.white, size: 22),
                          ),
                        ],
                      ],
                    ),
                    if (where.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(children: [
                        const Icon(Icons.location_on_outlined, size: 16, color: Colors.white70),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(where,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.sans(context, size: 14, color: Colors.white.withValues(alpha: 0.88))),
                        ),
                      ]),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Sections ──────────────────────────────────────────────────────────

  Widget _card({String? label, required Widget child}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(24),
        border: dark ? Border.all(color: AppColors.divider(context)) : null,
        boxShadow: dark
            ? null
            : [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 18, offset: const Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label != null) ...[
            Text(label.toUpperCase(), style: AppType.eyebrow(context)),
            const SizedBox(height: 12),
          ],
          child,
        ],
      ),
    );
  }

  Widget? _goalCard() {
    final goal = ProfileOptions.str(u, 'lookingFor');
    if (goal.isEmpty) return null;
    final emoji = ProfileOptions.emojiFor(ProfileOptions.goals, goal);
    return _card(
      label: 'Looking for',
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt(context),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(emoji.isEmpty ? '💞' : emoji, style: const TextStyle(fontSize: 22)),
          ),
          const SizedBox(width: 14),
          Expanded(child: Text(goal, style: AppType.serif(context, size: 22, height: 1.2))),
        ],
      ),
    );
  }

  Widget? _aboutCard() {
    final bio = ProfileOptions.str(u, 'bio');
    if (bio.isEmpty) return null;
    return _card(
      label: 'About me',
      child: Text(bio, style: AppType.serif(context, size: 20, height: 1.4)),
    );
  }

  Widget? _basicsCard() {
    final facts = ProfileOptions.facts(u);
    if (facts.isEmpty) return null;
    return _card(
      label: 'The basics',
      child: Column(
        children: [
          for (var i = 0; i < facts.length; i++) ...[
            if (i > 0) Divider(height: 22, color: AppColors.divider(context)),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(facts[i].icon, size: 20, color: AppColors.textSecondary(context)),
                const SizedBox(width: 14),
                SizedBox(
                  width: 96,
                  child: Text(facts[i].label,
                      style: AppType.sans(context, size: 14, color: AppColors.textSecondary(context))),
                ),
                Expanded(
                  child: Text(facts[i].value,
                      style: AppType.sans(context, size: 14.5, weight: FontWeight.w600)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget? _lifestyleCard() {
    final habits = ProfileOptions.habitChips(u);
    final personality = ProfileOptions.list(u, 'personality');
    if (habits.isEmpty && personality.isEmpty) return null;
    return _card(
      label: 'Lifestyle',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (habits.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: habits.map(_chip).toList()),
          if (habits.isNotEmpty && personality.isNotEmpty) const SizedBox(height: 16),
          if (personality.isNotEmpty) ...[
            Text('Personality', style: AppType.sans(context, size: 13, color: AppColors.textTertiary(context))),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: personality.map((p) {
                final e = ProfileOptions.emojiFor(ProfileOptions.personality, p);
                return _chip(e.isEmpty ? p : '$e $p');
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget? _interestsCard() {
    final interests = [...ProfileOptions.list(u, 'interests'), ...ProfileOptions.list(u, 'hobbies')];
    if (interests.isEmpty) return null;
    final shared = widget.sharedInterests.map((e) => e.toLowerCase()).toSet();
    return _card(
      label: shared.isEmpty ? 'Interests' : 'Interests · ${shared.length} in common',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: interests.map((i) => _chip(i, highlight: shared.contains(i.toLowerCase()))).toList(),
      ),
    );
  }

  Widget? _pinnedPulsesCard() {
    final pinned = ((u['pinnedPulses'] as List?) ?? const []).whereType<Map>().toList();
    if (pinned.isEmpty) return null;
    return _card(
      label: 'Pinned Pulses',
      child: Column(
        children: [
          for (var i = 0; i < pinned.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            PulseQuote(
              question: (pinned[i]['question'] ?? '').toString(),
              option: '${pinned[i]['optionEmoji'] ?? ''} ${pinned[i]['optionLabel'] ?? ''}'.trim(),
              take: (pinned[i]['take'] ?? '').toString(),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _promptCards() {
    final prompts = (u['prompts'] as List?) ?? const [];
    return [
      for (final p in prompts)
        if (p is Map && (p['answer'] ?? '').toString().trim().isNotEmpty)
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text((p['question'] ?? '').toString(),
                    style: AppType.sans(context, size: 13.5, weight: FontWeight.w600, color: AppColors.textSecondary(context))),
                const SizedBox(height: 10),
                Text(p['answer'].toString(), style: AppType.serif(context, size: 24, height: 1.25)),
              ],
            ),
          ),
    ];
  }

  Widget _inlinePhoto(String url) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: AspectRatio(
        aspectRatio: 3 / 4,
        child: CachedNetworkImage(
          imageUrl: url,
          fit: BoxFit.cover,
          placeholder: (_, __) => Container(color: AppColors.surfaceAlt(context)),
          errorWidget: (_, __, ___) => Container(color: AppColors.surfaceAlt(context)),
        ),
      ),
    );
  }

  Widget _safetyFooter() {
    final name = (u['name'] ?? 'this person').toString();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Center(
        child: TextButton.icon(
          onPressed: () => TrustSafetyService.showBlockReportMenu(
              context, (u['uid'] ?? '').toString(), name),
          icon: Icon(Icons.flag_outlined, size: 18, color: AppColors.textTertiary(context)),
          label: Text('Report or block $name',
              style: AppType.sans(context, size: 13.5, color: AppColors.textTertiary(context))),
        ),
      ),
    );
  }

  Widget _chip(String label, {bool highlight = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
      decoration: BoxDecoration(
        color: highlight ? AppColors.cta(context) : AppColors.surfaceAlt(context),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(label,
          style: AppType.sans(context,
              size: 13.5,
              weight: highlight ? FontWeight.w600 : FontWeight.w500,
              color: highlight ? AppColors.onCta(context) : AppColors.textPrimary(context))),
    );
  }

  // ── Controls ──────────────────────────────────────────────────────────

  Widget _glassButton(IconData icon, String tooltip, VoidCallback onTap) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.35),
        shape: const CircleBorder(side: BorderSide(color: Colors.white24)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 42, height: 42, child: Icon(icon, color: Colors.white, size: 24)),
        ),
      ),
    );
  }

  Widget _glassPill(String text, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: Colors.white),
        const SizedBox(width: 5),
        Text(text, style: AppType.sans(context, size: 12.5, weight: FontWeight.w600, color: Colors.white)),
      ]),
    );
  }

  /// Same Pass / Super like / Like set as the swipe deck.
  Widget _actionBar() {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Container(
        padding: EdgeInsets.fromLTRB(16, 28, 16, 14 + MediaQuery.of(context).padding.bottom),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.background(context).withValues(alpha: 0),
              AppColors.background(context).withValues(alpha: 0.95),
              AppColors.background(context),
            ],
            stops: const [0, 0.35, 1],
          ),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 10,
              child: _pill(Icons.close_rounded, 'Pass', AppColors.surface(context),
                  AppColors.textPrimary(context), () => _close('nope'),
                  border: AppColors.divider(context)),
            ),
            if (widget.allowSuperLike) ...[
              const SizedBox(width: 10),
              _circle(Icons.star_rounded, 'Super like', () => _close('superlike')),
            ],
            const SizedBox(width: 10),
            Expanded(
              flex: 14,
              child: _pill(Icons.favorite_rounded, 'Like', AppColors.cta(context), AppColors.onCta(context),
                  () => _close('like')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pill(IconData icon, String label, Color bg, Color fg, VoidCallback onTap, {Color? border}) {
    return Material(
      color: bg,
      shape: StadiumBorder(side: border != null ? BorderSide(color: border) : BorderSide.none),
      elevation: 0,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: SizedBox(
          height: 54,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: fg),
              const SizedBox(width: 8),
              Text(label, style: AppType.sans(context, size: 15, weight: FontWeight.w600, color: fg)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _circle(IconData icon, String tooltip, VoidCallback onTap) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.surface(context),
        shape: CircleBorder(side: BorderSide(color: AppColors.divider(context))),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          child: SizedBox(
            width: 54,
            height: 54,
            child: Icon(icon, color: AppColors.textPrimary(context), size: 25),
          ),
        ),
      ),
    );
  }

  Widget _noPhoto(String name) {
    return Container(
      color: AppColors.surfaceAlt(context),
      alignment: Alignment.center,
      child: Text(name.isNotEmpty ? name.characters.first.toUpperCase() : '?',
          style: AppType.serif(context, size: 120, italic: true, color: AppColors.textTertiary(context))),
    );
  }
}
