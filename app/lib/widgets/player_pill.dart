import 'package:flutter/material.dart';

import '../models/room_state.dart';
import '../theme/app_theme.dart';

class AvatarPreset {
  const AvatarPreset({required this.label, required this.icon});
  final String label;
  final IconData icon;
}

const List<AvatarPreset> kAvatarPresets = <AvatarPreset>[
  AvatarPreset(label: 'Initial', icon: Icons.person_rounded),
  AvatarPreset(label: 'King', icon: Icons.workspace_premium_rounded),
  AvatarPreset(label: 'Dice', icon: Icons.casino_rounded),
  AvatarPreset(label: 'Ninja', icon: Icons.flash_on_rounded),
  AvatarPreset(label: 'Robot', icon: Icons.smart_toy_rounded),
  AvatarPreset(label: 'Star', icon: Icons.star_rounded),
  AvatarPreset(label: 'Shield', icon: Icons.shield_rounded),
  AvatarPreset(label: 'Champ', icon: Icons.emoji_events_rounded),
];

class AvatarCircle extends StatelessWidget {
  const AvatarCircle({
    super.key,
    required this.name,
    required this.seat,
    this.size = 44,
    this.showBadge = false,
    this.badgeIcon = Icons.smart_toy_outlined,
    this.avatarId = 0,
  });

  final String name;
  final int seat;
  final double size;
  final bool showBadge;
  final IconData badgeIcon;
  final int avatarId;

  @override
  Widget build(BuildContext context) {
    final Color color = AppColors.seat(seat);
    final String initial = name.trim().isEmpty
        ? '?'
        : String.fromCharCode(name.trim().runes.first).toUpperCase();
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  Color.lerp(color, Colors.white, 0.18)!,
                  color,
                ],
              ),
              border: Border.all(color: Colors.white, width: size * 0.045),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: color.withValues(alpha: 0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: avatarId > 0 && avatarId < kAvatarPresets.length
                ? Icon(
                    kAvatarPresets[avatarId].icon,
                    color: Colors.white,
                    size: size * 0.52,
                  )
                : Text(
                    initial,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: size * 0.44,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
          ),
          if (showBadge)
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: size * 0.44,
                height: size * 0.44,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.2),
                  ),
                ),
                child: Icon(
                  badgeIcon,
                  size: size * 0.26,
                  color: AppColors.primary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Compact card showing one player's seat colour, name and progress.
class PlayerPill extends StatelessWidget {
  const PlayerPill({
    super.key,
    required this.player,
    required this.tokens,
    this.active = false,
    this.homeCount = 0,
    this.turnLeft = 0,
    this.compact = false,
  });

  final RoomPlayer player;
  final List<int> tokens;
  final bool active;
  final int homeCount;
  final int turnLeft;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final Color color = AppColors.seat(player.seat);
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    final int inPlay = tokens.where((int t) => t >= 0).length;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 12,
        vertical: compact ? 8 : 10,
      ),
      decoration: BoxDecoration(
        color: active
            ? color.withValues(alpha: dark ? 0.28 : 0.14)
            : (dark ? AppColors.darkSurface : Colors.white),
        borderRadius: BorderRadius.circular(compact ? 14 : 16),
        border: Border.all(
          color: active ? color : (dark ? Colors.white12 : AppColors.primary.withValues(alpha: 0.1)),
          width: active ? 2 : 1,
        ),
        boxShadow: <BoxShadow>[
          if (!dark)
            BoxShadow(
              color: color.withValues(alpha: active ? 0.22 : 0.06),
              blurRadius: active ? 16 : 8,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AvatarCircle(
                name: player.name,
                seat: player.seat,
                size: compact ? 26 : 32,
                showBadge: player.bot,
              ),
              if (!compact) ...<Widget>[
                const SizedBox(width: 8),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        player.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        player.uid.isEmpty
                            ? 'Empty seat'
                            : (player.connected ? 'Online' : 'Reconnecting'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          if (!compact) ...<Widget>[
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                _dot(color, '●'),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '$homeCount/4 home',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if (active)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      turnLeft > 0 ? '${turnLeft}s' : 'turn',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '$inPlay·$homeCount',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _dot(Color color, String text) => Text(
        text,
        style: TextStyle(color: color, fontSize: 12),
      );
}

/// Empty lobby seat placeholder.
class EmptySeatCard extends StatelessWidget {
  const EmptySeatCard({super.key, required this.seat, this.compact = false});

  final int seat;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final Color color = AppColors.seat(seat);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 12,
        vertical: compact ? 8 : 10,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(compact ? 14 : 16),
        border: Border.all(
          color: color.withValues(alpha: 0.25),
          style: BorderStyle.solid,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.person_add_alt_1_outlined, color: color, size: compact ? 22 : 28),
          if (!compact) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              'Waiting…',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}
