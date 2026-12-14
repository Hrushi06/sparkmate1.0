import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sparkmate/theme/app_colors.dart';
import 'package:sparkmate/theme/app_type.dart';

/// Emoji keyboard for the chat composer (and the "more reactions" sheet).
/// Category tabs, a "Recent" tab that remembers what you use, and a
/// backspace key. Uses the phone's own emoji font, so nothing to download.
class EmojiPanel extends StatefulWidget {
  const EmojiPanel({
    super.key,
    required this.onEmoji,
    this.onBackspace,
    this.height = 280,
  });

  final ValueChanged<String> onEmoji;

  /// Shows a backspace key when set.
  final VoidCallback? onBackspace;
  final double height;

  /// Remembers [emoji] as recently used (the panel does this itself).
  static Future<void> remember(String emoji) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_recentKey) ?? [];
    list
      ..remove(emoji)
      ..insert(0, emoji);
    await prefs.setStringList(_recentKey, list.take(32).toList());
  }

  static const _recentKey = 'recent_emojis';

  @override
  State<EmojiPanel> createState() => _EmojiPanelState();
}

class _Category {
  const _Category(this.icon, this.label, this.emojis);
  final IconData icon;
  final String label;
  final List<String> emojis;
}

List<String> _split(String s) => s.split(' ').where((e) => e.isNotEmpty).toList();

final _categories = <_Category>[
  _Category(Icons.emoji_emotions_outlined, 'Smileys', _split(
      '😀 😃 😄 😁 😆 😅 🤣 😂 🙂 🙃 😉 😊 😇 🥰 😍 🤩 😘 😗 ☺️ 😚 😙 🥲 😋 😛 😜 🤪 😝 🤑 🤗 🤭 🫢 🤫 🤔 🫡 🤐 🤨 😐 😑 😶 🫥 😏 😒 🙄 😬 😮‍💨 🤥 😌 😔 😪 🤤 😴 😷 🤒 🤕 🤢 🥵 🥶 🥴 😵 🤯 🤠 🥳 🥸 😎 🤓 🧐 😕 🫤 😟 🙁 ☹️ 😮 😯 😲 😳 🥺 🥹 😦 😧 😨 😰 😥 😢 😭 😱 😖 😣 😞 😓 😩 😫 🥱 😤 😡 😠 🤬 😈 👿 💀 🤡 👻 👽 🤖 💩 🙈 🙉 🙊')),
  _Category(Icons.favorite_border_rounded, 'Love', _split(
      '❤️ 🧡 💛 💚 💙 💜 🖤 🤍 🤎 🩷 🩵 🩶 💔 ❤️‍🔥 ❤️‍🩹 ❣️ 💕 💞 💓 💗 💖 💘 💝 💟 😍 🥰 😘 💋 💌 💐 🌹 🥀 🌷 🌸 💍 💑 👩‍❤️‍👨 💏 🫶 🤟 😻 💯 ✨ 🔥 💫 ⭐ 🌟')),
  _Category(Icons.waving_hand_outlined, 'People', _split(
      '👋 🤚 🖐️ ✋ 🖖 🫱 🫲 👌 🤌 🤏 ✌️ 🤞 🫰 🤟 🤘 🤙 👈 👉 👆 👇 ☝️ 👍 👎 ✊ 👊 🤛 🤜 👏 🙌 🫶 👐 🤲 🤝 🙏 ✍️ 💅 🤳 💪 🦾 👀 👁️ 👅 👄 🫦 🧠 🙋 🙋‍♂️ 🙋‍♀️ 🤷 🤷‍♂️ 🤷‍♀️ 🤦 🤦‍♂️ 🤦‍♀️ 🙆 🙅 💁 🙇 🧍 🚶 🏃 💃 🕺 👯 🧘 🛀 👫 👬 👭')),
  _Category(Icons.celebration_outlined, 'Fun', _split(
      '🎉 🎊 🎈 🎁 🎂 🍾 🥂 🍻 🎶 🎵 🎤 🎧 🎸 🎹 🎮 🕹️ 🎲 🎯 🎳 🎬 📸 🎨 🧩 ⚽ 🏀 🏏 🏸 🎾 🏐 🏓 🥊 🏋️ 🚴 🏊 🧗 🏆 🥇 🎖️ 🪩 🎭 🎟️ 🛍️ 💸 💰 🎀 🪅')),
  _Category(Icons.local_cafe_outlined, 'Food', _split(
      '☕ 🍵 🧋 🥤 🍹 🍸 🍷 🍺 🍕 🍔 🍟 🌭 🥪 🌮 🌯 🥗 🍝 🍜 🍲 🍛 🍣 🍱 🥟 🍤 🍙 🍚 🥘 🧆 🥙 🍳 🥞 🧇 🥐 🍞 🧀 🍿 🍩 🍪 🎂 🍰 🧁 🍫 🍬 🍭 🍦 🍨 🍧 🍓 🍒 🍑 🥭 🍍 🍌 🍉 🍇 🍎 🥑 🌶️ 🌽')),
  _Category(Icons.flight_outlined, 'Travel', _split(
      '🚗 🚕 🛵 🏍️ 🚲 🛺 🚌 🚆 🚇 ✈️ 🛫 🚀 🛸 🚢 ⛵ 🏖️ 🏝️ 🏕️ ⛰️ 🏔️ 🌋 🗻 🏙️ 🌆 🌃 🌉 🎡 🎢 🗽 🗼 🕌 🛕 ⛪ 🏰 🏯 🌅 🌄 🌠 🎇 🎆 🗺️ 🧳 🏨 🏠 🏡')),
  _Category(Icons.wb_sunny_outlined, 'Nature', _split(
      '🐶 🐱 🐭 🐹 🐰 🦊 🐻 🐼 🐨 🐯 🦁 🐮 🐷 🐸 🐵 🐔 🐧 🐦 🐤 🦄 🐝 🦋 🐌 🐞 🐢 🐍 🐙 🐬 🐳 🦈 🐘 🦒 🌵 🌲 🌴 🌱 🌿 🍀 🍁 🍂 🍄 🌾 💐 🌹 🌺 🌻 🌼 🌸 🌞 🌝 🌛 🌙 🌎 ⭐ ⚡ 🌈 ☀️ ⛅ ☁️ 🌧️ ⛈️ ❄️ ☃️ 🌊 💧')),
  _Category(Icons.lightbulb_outline_rounded, 'Objects', _split(
      '📱 💻 ⌚ 📷 🎥 📺 📻 ⏰ 🕯️ 💡 🔦 📚 📖 ✏️ 📝 📌 📎 ✂️ 🔒 🔑 🗝️ 🛏️ 🛋️ 🪑 🚿 🧴 🧸 🪞 💄 💎 👑 👒 🎩 🧢 👓 🕶️ 👔 👕 👖 👗 👙 👠 👟 🎒 👜 ☂️ 💊 🩹 🧿 🔮 🪄 ✅ ❌ ❓ ❗ 💤 💬 💭 🆗 🆒 🆕 🔝')),
];

class _EmojiPanelState extends State<EmojiPanel> {
  List<String> _recent = const [];
  int _tab = 0; // 0 = recent

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      final list = prefs.getStringList(EmojiPanel._recentKey) ?? const [];
      if (!mounted) return;
      setState(() {
        _recent = list;
        // Nothing used yet: open on Smileys instead of an empty tab.
        if (list.isEmpty) _tab = 1;
      });
    });
  }

  void _pick(String emoji) {
    widget.onEmoji(emoji);
    EmojiPanel.remember(emoji);
  }

  @override
  Widget build(BuildContext context) {
    final emojis = _tab == 0 ? _recent : _categories[_tab - 1].emojis;
    final muted = AppColors.textTertiary(context);
    final active = AppColors.textPrimary(context);

    return Container(
      height: widget.height,
      color: AppColors.surface(context),
      child: Column(
        children: [
          SizedBox(
            height: 44,
            child: Row(
              children: [
                Expanded(
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    children: [
                      _tabButton(0, Icons.history_rounded, 'Recent', muted, active),
                      for (var i = 0; i < _categories.length; i++)
                        _tabButton(i + 1, _categories[i].icon, _categories[i].label, muted, active),
                    ],
                  ),
                ),
                if (widget.onBackspace != null)
                  IconButton(
                    tooltip: 'Backspace',
                    icon: Icon(Icons.backspace_outlined, color: muted, size: 22),
                    onPressed: widget.onBackspace,
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: AppColors.divider(context)),
          Expanded(
            child: emojis.isEmpty
                ? Center(
                    child: Text('Emojis you use show up here',
                        style: AppType.sans(context, size: 13, color: muted)),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(6, 6, 6, 10),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 46,
                      mainAxisSpacing: 2,
                      crossAxisSpacing: 2,
                    ),
                    itemCount: emojis.length,
                    itemBuilder: (_, i) => InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _pick(emojis[i]),
                      child: Center(
                        child: Text(emojis[i], style: const TextStyle(fontSize: 27)),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _tabButton(int index, IconData icon, String label, Color muted, Color active) {
    final selected = _tab == index;
    return Tooltip(
      message: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _tab = index),
        child: Container(
          width: 42,
          margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 1),
          decoration: BoxDecoration(
            color: selected ? AppColors.surfaceAlt(context) : null,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 21, color: selected ? active : muted),
        ),
      ),
    );
  }
}

/// True when [text] is only emoji (1–3 of them), to show it big.
bool isJumboEmoji(String text) {
  final t = text.trim();
  if (t.isEmpty || t.length > 24) return false;
  // Letters, digits or punctuation mean it's a normal message.
  if (RegExp(r'[A-Za-z0-9ऀ-ॿ.,!?@#%&*()\-_=+;:"/\\<>\[\]{}|~`^$]').hasMatch(t)) {
    return false;
  }
  final count = t.characters.where((c) => c.trim().isNotEmpty).length;
  return count >= 1 && count <= 3;
}
