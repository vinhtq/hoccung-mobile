import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../api/models.dart';
import '../state/rewards.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Bộ sưu tập sticker: the stars earned for right answers and the stickers they bought.
class AlbumScreen extends ConsumerStatefulWidget {
  const AlbumScreen({super.key});

  @override
  ConsumerState<AlbumScreen> createState() => _AlbumScreenState();
}

class _AlbumScreenState extends ConsumerState<AlbumScreen> {
  Album? _album;
  String? _error;

  @override
  void initState() {
    super.initState();
    ref.read(apiProvider).rewards().then((a) {
      Rewards.stars.value = a.stars;
      if (mounted) setState(() => _album = a);
    }, onError: (Object e) => mounted ? setState(() => _error = errorText(e)) : null);
  }

  @override
  Widget build(BuildContext context) {
    final a = _album;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Bộ sưu tập sticker',
                      style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      'Mỗi câu trả lời đúng được 1 ⭐. Đủ ${a?.starsPerSticker ?? 10} ⭐ là có một sticker mới!',
                      style: const TextStyle(color: C.sub),
                    ),
                  ],
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: Rewards.soundOn,
                builder: (_, on, _) => OutlinedButton.icon(
                  onPressed: () => Rewards.setSound(!on),
                  icon: Icon(on ? Icons.volume_up : Icons.volume_off),
                  label: Text(on ? 'Âm thanh: bật' : 'Âm thanh: tắt'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (_error != null) Notice(_error!),
          if (a == null && _error == null) const Center(child: CircularProgressIndicator()),
          if (a != null) ...[
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(
                children: [
                  Text(
                    '⭐ ${a.stars}',
                    style: const TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFD97706),
                    ),
                  ),
                  const SizedBox(width: 28),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Thêm ${a.nextStickerIn} ⭐ nữa là có sticker mới',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: (a.starsPerSticker - a.nextStickerIn) / a.starsPerSticker,
                            minHeight: 12,
                            backgroundColor: Colors.white,
                            color: const Color(0xFFFBBF24),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 28),
                  Text(
                    'Đã có ${a.stickers.where((s) => s.count > 0).length}/${a.stickers.length} sticker',
                    style: const TextStyle(color: C.sub, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            GridView.count(
              crossAxisCount: 6,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              children: [for (final s in a.stickers) _StickerTile(s)],
            ),
          ],
        ],
      ),
    );
  }
}

class _StickerTile extends StatelessWidget {
  const _StickerTile(this.s);
  final Sticker s;

  @override
  Widget build(BuildContext context) {
    final owned = s.count > 0;
    return Container(
      decoration: BoxDecoration(
        color: owned ? Colors.white : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: C.line),
      ),
      child: Stack(
        children: [
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Opacity(
                  opacity: owned ? 1 : 0.25,
                  child: Text(owned ? s.emoji : '❔', style: const TextStyle(fontSize: 48)),
                ),
                const SizedBox(height: 6),
                Text(
                  owned ? s.name : 'Chưa mở',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: owned ? C.ink : C.sub),
                ),
              ],
            ),
          ),
          if (s.count > 1)
            Positioned(
              top: 8,
              right: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: C.violet, borderRadius: BorderRadius.circular(10)),
                child: Text(
                  '×${s.count}',
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
