import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sparkmate/providers/theme_provider.dart';
import 'package:sparkmate/services/chat_prefs_service.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';

/// A chat wallpaper: a soft gradient with a scattered emoji pattern.
/// Drawn in code, so there are no image files to download or ship.
class ChatTheme {
  const ChatTheme({
    required this.id,
    required this.name,
    required this.category,
    required this.colors,
    this.emojis = const [],
    this.dark = false,
    this.stars = false,
    this.patternOpacity,
  });

  final String id;
  final String name;
  final String category;
  final List<Color> colors;
  final List<String> emojis;

  /// A dark wallpaper: the chat on top switches to dark bubbles and text.
  final bool dark;

  /// Adds a field of tiny stars (space themes).
  final bool stars;
  final double? patternOpacity;

  double get opacity => patternOpacity ?? (dark ? 0.55 : 0.42);

  static const categories = [
    'Nature',
    'Love',
    'Couple',
    'Space',
    'Good vibes',
    'Funny',
    'Colorful',
  ];

  static ChatTheme? byId(String? id) {
    if (id == null) return null;
    for (final t in all) {
      if (t.id == id) return t;
    }
    return null;
  }

  static const all = <ChatTheme>[
    // ── Nature ──
    ChatTheme(id: 'forest', name: 'Forest', category: 'Nature',
        colors: [Color(0xFFE3F4E1), Color(0xFFC3E3C6)], emojis: ['🌿', '🍃', '🌱', '🌲']),
    ChatTheme(id: 'ocean', name: 'Ocean', category: 'Nature',
        colors: [Color(0xFFDDF3FA), Color(0xFFA9DCEB)], emojis: ['🌊', '🐚', '🐠', '🐬']),
    ChatTheme(id: 'sakura', name: 'Sakura', category: 'Nature',
        colors: [Color(0xFFFFF1F4), Color(0xFFFAD3DE)], emojis: ['🌸', '💮', '🌷']),
    ChatTheme(id: 'sunflower', name: 'Sunflower field', category: 'Nature',
        colors: [Color(0xFFFFF8D9), Color(0xFFFCE7A1)], emojis: ['🌻', '🌼', '🐝']),
    ChatTheme(id: 'autumn', name: 'Autumn', category: 'Nature',
        colors: [Color(0xFFFCEBD9), Color(0xFFF2C9A0)], emojis: ['🍂', '🍁', '🍄', '🌰']),
    ChatTheme(id: 'rainy', name: 'Rainy day', category: 'Nature',
        colors: [Color(0xFFE6ECF2), Color(0xFFC4D1DE)], emojis: ['🌧️', '💧', '☔', '🌈']),

    // ── Love ──
    ChatTheme(id: 'hearts', name: 'Hearts', category: 'Love',
        colors: [Color(0xFFFFEEF1), Color(0xFFFFCCD6)], emojis: ['❤️', '💕', '💗', '💞']),
    ChatTheme(id: 'roses', name: 'Red roses', category: 'Love', dark: true,
        colors: [Color(0xFF5A0F1E), Color(0xFF2A060E)], emojis: ['🌹', '🥀', '❤️']),
    ChatTheme(id: 'love_letters', name: 'Love letters', category: 'Love',
        colors: [Color(0xFFFFF0F5), Color(0xFFF7D0E2)], emojis: ['💌', '💋', '💘', '🎀']),
    ChatTheme(id: 'candlelight', name: 'Candlelight', category: 'Love', dark: true,
        colors: [Color(0xFF3B1A22), Color(0xFF160A0D)], emojis: ['🕯️', '✨', '🍷', '🌹']),

    // ── Couple ──
    ChatTheme(id: 'date_night', name: 'Date night', category: 'Couple',
        colors: [Color(0xFFF1EBFF), Color(0xFFD9CCF7)], emojis: ['🍝', '🍷', '🎬', '🍿']),
    ChatTheme(id: 'coffee_date', name: 'Coffee date', category: 'Couple',
        colors: [Color(0xFFFAF1E6), Color(0xFFE9D4BB)], emojis: ['☕', '🥐', '🍰', '🤎']),
    ChatTheme(id: 'travel', name: 'Travel together', category: 'Couple',
        colors: [Color(0xFFE5F2FF), Color(0xFFBFDDFB)], emojis: ['✈️', '🗺️', '📸', '🏝️']),
    ChatTheme(id: 'us_two', name: 'Us two', category: 'Couple',
        colors: [Color(0xFFFCEAF6), Color(0xFFE6D3F5)], emojis: ['💑', '🫶', '👩‍❤️‍👨', '💍']),

    // ── Space ──
    ChatTheme(id: 'galaxy', name: 'Galaxy', category: 'Space', dark: true, stars: true,
        colors: [Color(0xFF2B1452), Color(0xFF0B0620)], emojis: ['🪐', '🌙', '⭐', '☄️']),
    ChatTheme(id: 'astronaut', name: 'Astronaut', category: 'Space', dark: true, stars: true,
        colors: [Color(0xFF0F1F45), Color(0xFF050A18)], emojis: ['🚀', '👩‍🚀', '🛸', '🌍']),
    ChatTheme(id: 'moonlight', name: 'Moonlight', category: 'Space', dark: true, stars: true,
        colors: [Color(0xFF1C2B4A), Color(0xFF0A1122)], emojis: ['🌙', '✨', '🌌']),
    ChatTheme(id: 'aurora', name: 'Aurora', category: 'Space', dark: true, stars: true,
        colors: [Color(0xFF0D3B3A), Color(0xFF1A1440), Color(0xFF070B1A)], emojis: ['✨', '🌠']),

    // ── Good vibes ──
    ChatTheme(id: 'sunshine', name: 'Sunshine', category: 'Good vibes',
        colors: [Color(0xFFFFF7CF), Color(0xFFFFE3A3)], emojis: ['☀️', '😊', '🌈', '🌼']),
    ChatTheme(id: 'beach', name: 'Beach chill', category: 'Good vibes',
        colors: [Color(0xFFE0FAF5), Color(0xFFFFEBC9)], emojis: ['🌴', '🥥', '🎧', '🏄']),
    ChatTheme(id: 'peace', name: 'Peace & love', category: 'Good vibes',
        colors: [Color(0xFFEFF7E6), Color(0xFFD9ECF7)], emojis: ['☮️', '🕊️', '🍀', '✌️']),
    ChatTheme(id: 'sparkle', name: 'Good energy', category: 'Good vibes',
        colors: [Color(0xFFFFEFE5), Color(0xFFF8D6EE)], emojis: ['💫', '🌟', '✨', '🦋']),

    // ── Funny ──
    ChatTheme(id: 'pizza', name: 'Pizza party', category: 'Funny',
        colors: [Color(0xFFFFF3DF), Color(0xFFFFD9B0)], emojis: ['🍕', '🍟', '🌮', '🍔']),
    ChatTheme(id: 'cats', name: 'Cat chaos', category: 'Funny',
        colors: [Color(0xFFF6F0E8), Color(0xFFE8DCCB)], emojis: ['🐱', '🐾', '🧶', '😹']),
    ChatTheme(id: 'silly', name: 'Silly faces', category: 'Funny',
        colors: [Color(0xFFFFFBE0), Color(0xFFFFEFB0)], emojis: ['😜', '🤪', '😂', '🙃']),
    ChatTheme(id: 'aliens', name: 'Alien invasion', category: 'Funny',
        colors: [Color(0xFFE9FBE5), Color(0xFFC7F0C0)], emojis: ['👽', '🛸', '🦖', '🤖']),

    // ── Colorful ──
    ChatTheme(id: 'candy', name: 'Candy', category: 'Colorful',
        colors: [Color(0xFFFFE3F1), Color(0xFFE3F0FF), Color(0xFFE8FFE9)], emojis: ['🍭', '🍬', '🧁', '🍩']),
    ChatTheme(id: 'rainbow', name: 'Rainbow', category: 'Colorful',
        colors: [Color(0xFFFFD6D6), Color(0xFFFFF1C7), Color(0xFFD5F5D7), Color(0xFFD3E7FF), Color(0xFFE7D6FF)],
        emojis: ['🌈', '☁️']),
    ChatTheme(id: 'confetti', name: 'Confetti', category: 'Colorful',
        colors: [Color(0xFFFFF6EC), Color(0xFFF1E9FF)], emojis: ['🎉', '🎊', '🎈', '🪅']),
    ChatTheme(id: 'neon', name: 'Neon', category: 'Colorful', dark: true,
        colors: [Color(0xFF3A0B57), Color(0xFF0B1B4D), Color(0xFF02303A)], emojis: ['💜', '💙', '💚', '⚡']),
  ];
}

/// Paints [theme] behind [child]. Null theme leaves the plain background.
///
/// A dark wallpaper gives the chat on top the dark color scheme so bubbles
/// and labels stay readable; in dark mode a light wallpaper is dimmed.
class ChatWallpaper extends StatelessWidget {
  const ChatWallpaper({super.key, required this.theme, required this.child});

  final ChatTheme? theme;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    if (t == null) return child;
    final appDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        ChatWallpaperPaint(theme: t),
        if (appDark && !t.dark) ColoredBox(color: Colors.black.withValues(alpha: 0.55)),
        if (t.dark && !appDark) Theme(data: ThemeProvider.darkTheme, child: child) else child,
      ],
    );
  }
}

/// Just the wallpaper (also used for the picker thumbnails).
class ChatWallpaperPaint extends StatelessWidget {
  const ChatWallpaperPaint({super.key, required this.theme, this.scale = 1});

  final ChatTheme theme;

  /// Shrinks the pattern for small previews.
  final double scale;

  @override
  Widget build(BuildContext context) {
    final colors = theme.colors.length == 1 ? [theme.colors[0], theme.colors[0]] : theme.colors;
    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
        ),
        child: CustomPaint(
          painter: _PatternPainter(theme, scale),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _PatternPainter extends CustomPainter {
  _PatternPainter(this.theme, this.scale);

  final ChatTheme theme;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final rand = math.Random(theme.id.hashCode);

    if (theme.stars) {
      final star = Paint()..color = Colors.white;
      final count = (size.width * size.height / (900 * scale * scale)).round().clamp(10, 600);
      for (var i = 0; i < count; i++) {
        star.color = Colors.white.withValues(alpha: 0.25 + rand.nextDouble() * 0.6);
        canvas.drawCircle(
          Offset(rand.nextDouble() * size.width, rand.nextDouble() * size.height),
          (0.4 + rand.nextDouble() * 1.1) * scale,
          star,
        );
      }
    }

    if (theme.emojis.isEmpty) return;
    // A staggered grid with a little jitter and tilt reads as "scattered"
    // without clumping. Same seed each time, so it never jumps around.
    final cell = 70.0 * scale;
    canvas.saveLayer(Offset.zero & size, Paint()..color = Colors.black.withValues(alpha: theme.opacity));
    var row = 0;
    for (var y = -cell / 2; y < size.height + cell; y += cell, row++) {
      final shift = row.isOdd ? cell / 2 : 0.0;
      for (var x = -cell / 2 + shift; x < size.width + cell; x += cell) {
        final emoji = theme.emojis[rand.nextInt(theme.emojis.length)];
        final fontSize = (17 + rand.nextDouble() * 9) * scale;
        final tp = TextPainter(
          text: TextSpan(text: emoji, style: TextStyle(fontSize: fontSize)),
          textDirection: TextDirection.ltr,
        )..layout();
        final dx = x + (rand.nextDouble() - 0.5) * cell * 0.35;
        final dy = y + (rand.nextDouble() - 0.5) * cell * 0.35;
        canvas.save();
        canvas.translate(dx, dy);
        canvas.rotate((rand.nextDouble() - 0.5) * 0.7);
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        canvas.restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PatternPainter old) => old.theme.id != theme.id || old.scale != scale;
}

/// Bottom sheet to pick a wallpaper for the chat with [otherUid] only.
Future<void> showChatThemePicker(
  BuildContext context, {
  required String otherUid,
  required String otherName,
  required String? currentId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface(context),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _ChatThemeSheet(otherUid: otherUid, otherName: otherName, currentId: currentId),
  );
}

class _ChatThemeSheet extends StatefulWidget {
  const _ChatThemeSheet({required this.otherUid, required this.otherName, required this.currentId});

  final String otherUid;
  final String otherName;
  final String? currentId;

  @override
  State<_ChatThemeSheet> createState() => _ChatThemeSheetState();
}

class _ChatThemeSheetState extends State<_ChatThemeSheet> {
  String _category = 'All';

  Future<void> _apply(ChatTheme? theme) async {
    HapticFeedback.selectionClick();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    try {
      await ChatPrefsService.setTheme(widget.otherUid, theme?.id);
      messenger.showSnackBar(SnackBar(
        content: Text(theme == null
            ? 'Chat theme removed'
            : '${theme.name} set for your chat with ${widget.otherName}'),
      ));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't change the theme. Try again.")));
    }
  }

  @override
  Widget build(BuildContext context) {
    final themes = _category == 'All'
        ? ChatTheme.all
        : ChatTheme.all.where((t) => t.category == _category).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.divider(context),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 2),
            child: Row(
              children: [
                Expanded(child: Text('Chat theme', style: AppType.serif(context, size: 26))),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Only for your chat with ${widget.otherName}. They won\'t see it.',
                style: AppType.sans(context, size: 13, color: AppColors.textSecondary(context)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final c in ['All', ...ChatTheme.categories])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(c),
                      selected: _category == c,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _category = c),
                      selectedColor: AppColors.cta(context),
                      labelStyle: AppType.sans(context,
                          size: 13,
                          weight: FontWeight.w600,
                          color: _category == c ? AppColors.onCta(context) : AppColors.textPrimary(context)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: GridView.builder(
              controller: scroll,
              padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.of(context).padding.bottom),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 12,
                mainAxisSpacing: 14,
                childAspectRatio: 0.56,
              ),
              itemCount: themes.length + (_category == 'All' ? 1 : 0),
              itemBuilder: (context, i) {
                if (_category == 'All' && i == 0) {
                  return _tile(null, widget.currentId == null);
                }
                final t = themes[_category == 'All' ? i - 1 : i];
                return _tile(t, widget.currentId == t.id);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(ChatTheme? t, bool selected) {
    return GestureDetector(
      onTap: () => _apply(t),
      child: Column(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: selected ? AppColors.themePrimary(context) : AppColors.divider(context),
                  width: selected ? 2.5 : 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(selected ? 13.5 : 15),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (t == null)
                      ColoredBox(color: AppColors.background(context))
                    else
                      ChatWallpaperPaint(theme: t, scale: 0.55),
                    // Two sample bubbles so you can judge readability.
                    Theme(
                      data: t != null && t.dark ? ThemeProvider.darkTheme : Theme.of(context),
                      child: Builder(builder: (context) {
                        return Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              _sampleBubble(context, false),
                              const SizedBox(height: 4),
                              _sampleBubble(context, true),
                            ],
                          ),
                        );
                      }),
                    ),
                    if (selected)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: CircleAvatar(
                          radius: 11,
                          backgroundColor: AppColors.themePrimary(context),
                          child: Icon(Icons.check_rounded, size: 15, color: AppColors.onThemePrimary(context)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            t?.name ?? 'Default',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.sans(context, size: 12.5, weight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _sampleBubble(BuildContext context, bool me) {
    return Align(
      alignment: me ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        width: me ? 46 : 54,
        height: 14,
        decoration: BoxDecoration(
          color: me ? AppColors.themePrimary(context) : AppColors.surface(context),
          borderRadius: BorderRadius.circular(7),
        ),
      ),
    );
  }
}
