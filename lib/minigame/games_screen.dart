import 'package:flutter/material.dart';

import '../game/pet_controller.dart';
import '../l10n/app_localizations.dart';
import '../ui/bath_art.dart';
import '../ui/conga_art.dart';
import '../ui/escape_art.dart';
import '../ui/game_frame.dart';
import '../ui/pet_name.dart';
import '../ui/palette.dart';
import '../ui/sprites.dart';
import 'bath_screen.dart';
import 'catch_game.dart' show FruitKind;
import 'conga_screen.dart';
import 'escape_screen.dart';
import 'game_parts.dart';
import 'hide_screen.dart';
import 'math_screen.dart';
import 'memory_screen.dart';
import 'minigame_screen.dart';

/// Picks a minigame: big cards in a column on phones, in rows on wide
/// screens.
class GamesScreen extends StatelessWidget {
  const GamesScreen({super.key, required this.controller});

  final PetController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    // The first medal's announcement, if the child left before it showed.
    Future<void> announce() async {
      if (gamesAnnouncementOwed && context.mounted) {
        await showGamesUnlocked(context, controller);
      }
    }

    Future<void> open(Widget screen) async {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => screen));
      await announce();
    }

    if (gamesAnnouncementOwed) {
      WidgetsBinding.instance.addPostFrameCallback((_) => announce());
    }

    final games = [
      (
        l10n.minigameTitle,
        const FruitSprite(kind: FruitKind.watermelon, size: 56),
        () => open(MinigameScreen(controller: controller)),
      ),
      (
        l10n.memoryTitle,
        const _CardsIcon(),
        () => open(MemoryScreen(controller: controller)),
      ),
      (
        l10n.hideTitle,
        const HidingBox(size: 60),
        () => open(HideScreen(controller: controller)),
      ),
      (
        l10n.bathTitle,
        const _TubIcon(),
        () => open(BathScreen(controller: controller)),
      ),
      (
        l10n.mathTitle,
        const _SlateIcon(),
        () => open(MathScreen(controller: controller)),
      ),
    ];

    return MinigameScaffold(
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => LayoutBuilder(
          builder: (context, constraints) {
            final unlocked = controller.state.extraGamesUnlocked;
            final wide = isWide(constraints);
            final cards = [
              for (final (title, picture, onTap) in games)
                _GameCard(title: title, picture: picture, onTap: onTap),
              // Shown locked until the first minigame medal.
              _GameCard(
                title: l10n.congaTitle(l10n.petName(controller.state)),
                picture: CongaIcon(size: 60, locked: !unlocked),
                note: unlocked ? null : l10n.congaLocked,
                onTap: unlocked
                    ? () => open(CongaScreen(controller: controller))
                    : null,
              ),
              _GameCard(
                title: l10n.escapeTitle,
                picture: EscapeIcon(size: 60, locked: !unlocked),
                note: unlocked ? null : l10n.congaLocked,
                onTap: unlocked
                    ? () => open(EscapeScreen(controller: controller))
                    : null,
              ),
            ];
            return GameMenu(
              children: [
                Text(l10n.gamesTitle, style: gameTitleStyle(textTheme)),
                const SizedBox(height: 24),
                if (wide)
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      for (final card in cards)
                        SizedBox(width: 240, child: card),
                    ],
                  )
                else
                  SizedBox(
                    width: 300,
                    child: Column(spacing: 12, children: cards),
                  ),
                const SizedBox(height: 16),
                GameTextButton(
                  label: l10n.backHomeButton,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _GameCard extends StatelessWidget {
  const _GameCard({
    required this.title,
    required this.picture,
    required this.onTap,
    this.note,
  });

  final String title;
  final Widget picture;

  /// Null while the game is locked.
  final VoidCallback? onTap;

  /// Why the game is locked.
  final String? note;

  @override
  Widget build(BuildContext context) => Material(
    color: Palette.ink,
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 64,
              child: Center(child: ExcludeSemantics(child: picture)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: Palette.mint.withValues(
                        alpha: note == null ? 1 : 0.6,
                      ),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (note case final note?)
                    Text(
                      note,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Palette.mint.withValues(alpha: 0.8),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The bath's hinoki tub with a yuzu floating.
class _TubIcon extends StatelessWidget {
  const _TubIcon();

  @override
  Widget build(BuildContext context) => const Stack(
    children: [
      HinokiTub(part: TubPart.back, width: 60),
      HinokiTub(part: TubPart.front, width: 60, yuzus: 2),
    ],
  );
}

/// A little school slate with a sum in chalk.
class _SlateIcon extends StatelessWidget {
  const _SlateIcon();

  @override
  Widget build(BuildContext context) => Container(
    width: 58,
    height: 44,
    decoration: BoxDecoration(
      color: Palette.leaf,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: Palette.furOutline, width: 4),
    ),
    alignment: Alignment.center,
    child: const Text(
      '1+2',
      style: TextStyle(
        color: Palette.cloud,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// Two memory cards, one face down and one showing a fruit.
class _CardsIcon extends StatelessWidget {
  const _CardsIcon();

  @override
  Widget build(BuildContext context) {
    Widget card(Color color, Widget child, double angle) => Transform.rotate(
      angle: angle,
      child: Container(
        width: 34,
        height: 44,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: Palette.mint, width: 2),
        ),
        child: Center(child: child),
      ),
    );
    return SizedBox(
      width: 60,
      height: 56,
      child: Stack(
        children: [
          Positioned(
            left: 2,
            top: 4,
            child: card(
              Palette.ink,
              const Icon(Icons.question_mark_rounded, color: Palette.mint),
              -0.2,
            ),
          ),
          Positioned(
            right: 2,
            top: 6,
            child: card(
              Palette.cloud,
              const FruitSprite(kind: FruitKind.orange, size: 24),
              0.15,
            ),
          ),
        ],
      ),
    );
  }
}
