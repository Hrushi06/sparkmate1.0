import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sparkmate/data/profile_options.dart';
import 'package:sparkmate/screens/premium_paywall_screen.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';
import 'package:sparkmate/widgets/spark_ui.dart';

/// Discovery preferences. Saved under `filters` on the user's doc and read
/// by the swipe deck. Empty lists mean "anyone".
class FilterScreen extends StatefulWidget {
  const FilterScreen({super.key});

  @override
  State<FilterScreen> createState() => _FilterScreenState();
}

class _FilterScreenState extends State<FilterScreen> {
  static const _genders = ['Men', 'Women', 'Non-binary people', 'Everyone'];
  static const _ageMin = 18.0, _ageMax = 60.0;
  static const _distMin = 2.0, _distMax = ProfileOptions.anywhereKm; // km

  bool _loading = true;
  bool _saving = false;
  bool _isPremium = false;
  bool _showAllLanguages = false;

  String _interestedIn = 'Everyone';
  RangeValues _age = const RangeValues(18, 35);
  double _distance = 50;
  RangeValues _height = RangeValues(
      ProfileOptions.minHeightCm.toDouble(), ProfileOptions.maxHeightCm.toDouble());
  bool _verifiedOnly = false;
  bool _expandSearch = true;

  // Multi-select preferences, keyed by the field name under `filters`.
  final Map<String, Set<String>> _multi = {
    'goals': {},
    'religions': {},
    'languages': {},
    'smokingPrefs': {},
    'drinkingPrefs': {},
    'workoutPrefs': {},
    'dietPrefs': {},
    'familyPrefs': {},
    'educationPrefs': {},
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final data = doc.data() ?? {};
      final f = (data['filters'] as Map?)?.cast<String, dynamic>() ?? {};
      if (!mounted) return;
      setState(() {
        _isPremium = data['isPremium'] == true;
        _interestedIn = switch (f['interestedIn']) {
          'Man' => 'Men',
          'Woman' => 'Women',
          'Other' || 'Non-binary' => 'Non-binary people',
          final String s when _genders.contains(s) => s,
          _ => 'Everyone',
        };
        _age = RangeValues(
          ((f['minAge'] as num?) ?? 18).toDouble().clamp(_ageMin, _ageMax),
          ((f['maxAge'] as num?) ?? 35).toDouble().clamp(_ageMin, _ageMax),
        );
        _distance = ProfileOptions.maxDistanceKm(f, fallback: 50).clamp(_distMin, _distMax);
        _height = RangeValues(
          ((f['minHeight'] as num?) ?? ProfileOptions.minHeightCm)
              .toDouble()
              .clamp(ProfileOptions.minHeightCm.toDouble(), ProfileOptions.maxHeightCm.toDouble()),
          ((f['maxHeight'] as num?) ?? ProfileOptions.maxHeightCm)
              .toDouble()
              .clamp(ProfileOptions.minHeightCm.toDouble(), ProfileOptions.maxHeightCm.toDouble()),
        );
        _verifiedOnly = f['verifiedOnly'] == true;
        _expandSearch = f['expandSearch'] != false;
        for (final key in _multi.keys) {
          _multi[key] = ((f[key] as List?) ?? const []).map((e) => e.toString()).toSet();
        }
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final uid = FirebaseAuth.instance.currentUser!.uid;
    try {
      // merge:true deep-merges the map, so other keys (passport) are kept.
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'filters': {
          'interestedIn': _interestedIn,
          'minAge': _age.start.round(),
          'maxAge': _age.end.round(),
          'maxDistance': _distance.round(),
          'distanceUnit': 'km',
          'minHeight': _height.start.round(),
          'maxHeight': _height.end.round(),
          'verifiedOnly': _verifiedOnly,
          'expandSearch': _expandSearch,
          for (final e in _multi.entries) e.key: e.value.toList(),
          // Older single-value filters this screen replaced.
          'religion': FieldValue.delete(),
          'smoking': FieldValue.delete(),
          'education': FieldValue.delete(),
          'profession': FieldValue.delete(),
          'interest': FieldValue.delete(),
        }
      }, SetOptions(merge: true));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save preferences: $e'), backgroundColor: AppColors.error),
      );
    }
  }

  void _reset() {
    HapticFeedback.lightImpact();
    setState(() {
      _age = const RangeValues(18, 35);
      _distance = 50;
      _height = RangeValues(
          ProfileOptions.minHeightCm.toDouble(), ProfileOptions.maxHeightCm.toDouble());
      _verifiedOnly = false;
      _expandSearch = true;
      for (final s in _multi.values) {
        s.clear();
      }
    });
  }

  Future<void> _openPaywall() async {
    final bought = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const PremiumPaywallScreen()),
    );
    if (bought == true && mounted) setState(() => _isPremium = true);
  }

  void _toggle(String key, String value, {bool premium = true}) {
    if (premium && !_isPremium) {
      _openPaywall();
      return;
    }
    setState(() {
      final s = _multi[key]!;
      s.contains(value) ? s.remove(value) : s.add(value);
    });
  }

  int get _activeAdvanced => _multi.values.where((s) => s.isNotEmpty).length;

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(context),
      body: SafeArea(
        bottom: false,
        child: _loading
            ? Center(child: CircularProgressIndicator(color: AppColors.themePrimary(context)))
            : Column(
                children: [
                  _topBar(),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                      children: [
                        Text('Preferences', style: AppType.serif(context, size: 40, height: 1.05)),
                        const SizedBox(height: 6),
                        Text('Choose who shows up in your discovery.',
                            style: AppType.sans(context, size: 15, color: AppColors.textSecondary(context))),
                        const SizedBox(height: 30),

                        const SparkSectionTitle("I'm interested in"),
                        SparkChoiceWrap(
                          options: _genders,
                          isSelected: (o) => o == _interestedIn,
                          onTap: (o) => setState(() => _interestedIn = o),
                        ),
                        const SizedBox(height: 30),

                        _rangeCard(
                          title: 'Age range',
                          value: '${_age.start.round()} – ${_age.end.round()}${_age.end >= _ageMax ? '+' : ''}',
                          child: RangeSlider(
                            values: _age,
                            min: _ageMin,
                            max: _ageMax,
                            divisions: (_ageMax - _ageMin).round(),
                            onChanged: (v) {
                              if (v.end - v.start < 2) return;
                              setState(() => _age = v);
                            },
                          ),
                        ),
                        const SizedBox(height: 14),
                        _rangeCard(
                          title: 'Distance',
                          value: _distance >= _distMax ? 'Anywhere' : 'Up to ${_distance.round()} km',
                          child: Slider(
                            value: _distance,
                            min: _distMin,
                            max: _distMax,
                            divisions: (_distMax - _distMin).round(),
                            onChanged: (v) => setState(() => _distance = v),
                          ),
                        ),
                        const SizedBox(height: 14),
                        _rangeCard(
                          title: 'Height',
                          value: _heightLabel(),
                          child: RangeSlider(
                            values: _height,
                            min: ProfileOptions.minHeightCm.toDouble(),
                            max: ProfileOptions.maxHeightCm.toDouble(),
                            divisions: ProfileOptions.maxHeightCm - ProfileOptions.minHeightCm,
                            onChanged: (v) {
                              if (v.end - v.start < 5) return;
                              setState(() => _height = v);
                            },
                          ),
                        ),
                        const SizedBox(height: 14),
                        SparkCard(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          child: Column(children: [
                            _switchRow(
                              icon: Icons.verified_outlined,
                              title: 'Verified profiles only',
                              subtitle: 'People who passed selfie verification',
                              value: _verifiedOnly,
                              onChanged: (v) => setState(() => _verifiedOnly = v),
                            ),
                            Divider(height: 1, indent: 16, endIndent: 16, color: AppColors.divider(context)),
                            _switchRow(
                              icon: Icons.all_inclusive_rounded,
                              title: 'Expand when I run out',
                              subtitle: 'Show people just outside these preferences',
                              value: _expandSearch,
                              onChanged: (v) => setState(() => _expandSearch = v),
                            ),
                          ]),
                        ),

                        const SizedBox(height: 36),
                        _advancedHeader(),
                        const SizedBox(height: 22),

                        _multiSection('Relationship goals', 'goals', ProfileOptions.goals, premium: false),
                        _multiSection('Religion', 'religions', ProfileOptions.religions
                            .where((o) => o.value != 'Prefer not to say').toList()),
                        _languagesSection(),
                        _multiSection('Smoking', 'smokingPrefs', ProfileOptions.smoking),
                        _multiSection('Drinking', 'drinkingPrefs', ProfileOptions.drinking),
                        _multiSection('Workout', 'workoutPrefs', ProfileOptions.workout),
                        _multiSection('Diet', 'dietPrefs', ProfileOptions.diet),
                        _multiSection('Family plans', 'familyPrefs', ProfileOptions.familyPlans),
                        _multiSection('Education', 'educationPrefs', ProfileOptions.educationLevels),
                      ],
                    ),
                  ),
                  _bottomBar(),
                ],
              ),
      ),
    );
  }

  String _heightLabel() {
    final lo = _height.start.round(), hi = _height.end.round();
    final anyLo = lo <= ProfileOptions.minHeightCm, anyHi = hi >= ProfileOptions.maxHeightCm;
    if (anyLo && anyHi) return 'Any height';
    if (anyLo) return 'Up to $hi cm';
    if (anyHi) return '$lo cm and taller';
    return '$lo – $hi cm';
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 12, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
          const Spacer(),
          TextButton(
            onPressed: _reset,
            style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary(context)),
            child: Text('Reset',
                style: AppType.sans(context,
                    size: 14.5, weight: FontWeight.w600, color: AppColors.textSecondary(context))),
          ),
        ],
      ),
    );
  }

  Widget _rangeCard({required String title, required String value, required Widget child}) {
    return SparkCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(title, style: AppType.sans(context, size: 15, color: AppColors.textSecondary(context))),
              const Spacer(),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 120),
                child: Text(value,
                    key: ValueKey(value),
                    style: AppType.sans(context, size: 17, weight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              activeTrackColor: AppColors.cta(context),
              inactiveTrackColor: AppColors.surfaceAlt(context),
              thumbColor: AppColors.surface(context),
              overlayColor: AppColors.textPrimary(context).withValues(alpha: 0.06),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 13, elevation: 3, pressedElevation: 6),
              rangeThumbShape: const RoundRangeSliderThumbShape(enabledThumbRadius: 13, elevation: 3, pressedElevation: 6),
              showValueIndicator: ShowValueIndicator.never,
            ),
            child: child,
          ),
        ],
      ),
    );
  }

  Widget _switchRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile.adaptive(
      value: value,
      onChanged: onChanged,
      activeTrackColor: AppColors.cta(context),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      secondary: Icon(icon, color: AppColors.textPrimary(context)),
      title: Text(title, style: AppType.sans(context, size: 15, weight: FontWeight.w600)),
      subtitle: Text(subtitle, style: AppType.sans(context, size: 12.5, color: AppColors.textTertiary(context))),
    );
  }

  Widget _advancedHeader() {
    return Row(
      children: [
        Text('ADVANCED FILTERS', style: AppType.eyebrow(context)),
        if (_activeAdvanced > 0) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: AppColors.cta(context), borderRadius: BorderRadius.circular(99)),
            child: Text('$_activeAdvanced',
                style: AppType.sans(context, size: 11, weight: FontWeight.w700, color: AppColors.onCta(context))),
          ),
        ],
        const Spacer(),
        if (!_isPremium)
          GestureDetector(
            onTap: _openPaywall,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                gradient: AppColors.premiumGradient,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.lock_open_rounded, size: 13, color: Colors.black87),
                const SizedBox(width: 4),
                Text('Unlock',
                    style: AppType.sans(context, size: 12, weight: FontWeight.w700, color: Colors.black87)),
              ]),
            ),
          ),
      ],
    );
  }

  Widget _lockIcon() => Icon(Icons.lock_rounded, size: 18, color: AppColors.textTertiary(context));

  Widget _multiSection(String title, String key, List<ProfileOption> options, {bool premium = true}) {
    final locked = premium && !_isPremium;
    final selected = _multi[key]!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SparkSectionTitle(
            title,
            subtitle: selected.isEmpty ? 'Open to all' : '${selected.length} selected',
            trailing: locked ? _lockIcon() : null,
          ),
          SparkChoiceWrap(
            options: options.map((o) => o.value).toList(),
            emojis: {for (final o in options) o.value: o.emoji},
            isSelected: selected.contains,
            locked: locked,
            dense: true,
            onTap: (v) => _toggle(key, v, premium: premium),
          ),
        ],
      ),
    );
  }

  Widget _languagesSection() {
    final locked = !_isPremium;
    final selected = _multi['languages']!;
    final all = ProfileOptions.languages.where((l) => l != 'Other').toList();
    final shown = _showAllLanguages
        ? all
        : {...all.take(10), ...selected}.toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SparkSectionTitle(
            'Languages',
            subtitle: selected.isEmpty ? 'Open to all' : 'Speaks ${selected.join(', ')}',
            trailing: locked ? _lockIcon() : null,
          ),
          SparkChoiceWrap(
            options: shown,
            isSelected: selected.contains,
            locked: locked,
            dense: true,
            onTap: (v) => _toggle('languages', v),
          ),
          TextButton(
            onPressed: () => setState(() => _showAllLanguages = !_showAllLanguages),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.only(top: 8),
              foregroundColor: AppColors.textPrimary(context),
            ),
            child: Text(_showAllLanguages ? 'Show fewer' : 'Show all languages',
                style: AppType.sans(context, size: 13.5, weight: FontWeight.w600)
                    .copyWith(decoration: TextDecoration.underline)),
          ),
        ],
      ),
    );
  }

  Widget _bottomBar() {
    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        color: AppColors.background(context),
        border: Border(top: BorderSide(color: AppColors.divider(context))),
      ),
      child: SizedBox(
        width: double.infinity,
        height: 56,
        child: FilledButton(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.cta(context),
            foregroundColor: AppColors.onCta(context),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          ),
          child: _saving
              ? SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.onCta(context)),
                )
              : Text('Apply preferences',
                  style: AppType.sans(context, size: 16, weight: FontWeight.w700, color: AppColors.onCta(context))),
        ),
      ),
    );
  }
}
