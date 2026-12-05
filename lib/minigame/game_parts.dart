import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../game/achievements.dart';
import '../game/pet_controller.dart';
import '../l10n/app_localizations.dart';
import '../ui/achievements_screen.dart';
import '../ui/conga_art.dart';
import '../ui/escape_art.dart';
import '../ui/game_frame.dart';
import '../ui/palette.dart';
import '../ui/pet_name.dart';
import '../ui/sprites.dart';

/// What a finished round gave: coins can be fewer than it was worth when the
/// daily limit is reached, and a flawless round may unlock an achievement
/// (the first minigame medal also unlocks the conga and the Capyscape).
typedef RoundPay = ({
  int earned,
  bool piggyBankFull,
  Achievement? unlocked,
  List<Achievement> alsoUnlocked,
  bool unlocksGames,
});

const noPay = (
  earned: 0,
  piggyBankFull: false,
  unlocked: null,
  alsoUnlocked: <Achievement>[],
  unlocksGames: false,
);

/// Ends a round worth [coins]: Chigüi has more fun and gets the coins the
/// daily limit (shared by all minigames) still allows. A flawless round
/// earns its [achievement], announced only the first time (and any
/// [alsoEarned] are kept quietly). A conga round passes the longest line it
/// reached ([congaLength]); a Capyscape run its score, furthest stage, and
/// whether it got home.
RoundPay payRound(
  PetController pet,
  int coins, {
  Achievement? achievement,
  Set<Achievement> alsoEarned = const {},
  int congaLength = 0,
  int escapeScore = 0,
  int escapeStage = 0,
  bool escapedHome = false,
}) {
  final earned = math.min(coins, math.max(0, pet.minigameCoinsLeft));
  final isNew =
      achievement != null && !pet.state.achievements.contains(achievement);
  final unlocksGames =
      isNew &&
      minigameAchievements.contains(achievement) &&
      !pet.state.extraGamesUnlocked;
  final more = [
    for (final a in alsoEarned)
      if (!pet.state.achievements.contains(a)) a,
  ];
  pet.finishRound(
    coins,
    achievement: achievement,
    alsoEarned: alsoEarned,
    congaLength: congaLength,
    escapeScore: escapeScore,
    escapeStage: escapeStage,
    escapedHome: escapedHome,
  );
  return (
    earned: earned,
    piggyBankFull: earned < coins,
    unlocked: isNew ? achievement : null,
    alsoUnlocked: more,
    unlocksGames: unlocksGames,
  );
}

/// The first minigame medal is waiting to be announced (see
/// [showGamesUnlocked]).
bool gamesAnnouncementOwed = false;

/// "New games unlocked!", once: the first minigame medal opens the conga and
/// the Capyscape. True if the child chose to play.
Future<bool?> showGamesUnlocked(BuildContext context, PetController pet) {
  gamesAnnouncementOwed = false;
  return showDialog<bool>(
    context: context,
    builder: (context) {
      final l10n = AppLocalizations.of(context);
      return AlertDialog(
        title: Text(l10n.gamesUnlockedTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            for (final (icon, title) in [
              (
                const CongaIcon(size: 72),
                l10n.congaTitle(l10n.petName(pet.state)),
              ),
              (const EscapeIcon(size: 72), l10n.escapeTitle),
            ])
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 12,
                children: [
                  ExcludeSemantics(child: icon),
                  Flexible(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Palette.ink,
              foregroundColor: Palette.mint,
              minimumSize: const Size(64, 48),
            ),
            child: Text(l10n.congaUnlockedPlay),
          ),
        ],
      );
    },
  );
}

/// The mint play area every minigame screen sits on.
class MinigameScaffold extends StatelessWidget {
  const MinigameScaffold({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Palette.outside,
    body: GameFrame(
      child: ColoredBox(
        color: Palette.mint,
        child: SafeArea(child: child),
      ),
    ),
  );
}

/// A centered column, for a minigame's intro and results.
class GameMenu extends StatelessWidget {
  const GameMenu({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    ),
  );
}

class GameButton extends StatelessWidget {
  const GameButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;

  /// Null shows the button disabled.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: onPressed,
    icon: Icon(icon),
    label: Text(label),
    style: FilledButton.styleFrom(
      backgroundColor: Palette.ink,
      foregroundColor: Palette.mint,
      minimumSize: const Size(180, 52),
    ),
  );
}

/// A quiet text button, e.g. to go back.
class GameTextButton extends StatelessWidget {
  const GameTextButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: Palette.ink,
      minimumSize: const Size(120, 48),
    ),
    child: Text(label),
  );
}

/// A minigame's title, how to play, and how to start.
class GameIntro extends StatelessWidget {
  const GameIntro({
    super.key,
    required this.title,
    required this.hint,
    required this.start,
  });

  final String title;
  final String hint;

  /// The start button, or several (e.g. one per board size).
  final List<Widget> start;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return GameMenu(
      children: [
        Text(title, style: gameTitleStyle(textTheme)),
        const SizedBox(height: 16),
        Text(hint, textAlign: TextAlign.center, style: textTheme.titleMedium),
        const SizedBox(height: 32),
        ...start,
        const SizedBox(height: 12),
        GameTextButton(
          label: l10n.otherGamesButton,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// The results: what the round was about, the coins, and what next.
class RoundResult extends StatefulWidget {
  const RoundResult({
    super.key,
    required this.summary,
    required this.pay,
    required this.onPlayAgain,
    required this.name,
    required this.controller,
    this.above = const [],
    this.againLabel,
    this.leaveLabel,
  });

  final String summary;

  /// Shown between the title and the summary (e.g. a new record).
  final List<Widget> above;

  /// Custom texts for the buttons; with [leaveLabel] there is a single way
  /// out, which goes back to the list of games.
  final String? againLabel;
  final String? leaveLabel;

  /// For the new games' unlock announcement.
  final PetController controller;

  /// The pet's name, for the texts.
  final String name;
  final RoundPay pay;
  final VoidCallback onPlayAgain;

  @override
  State<RoundResult> createState() => _RoundResultState();
}

class _RoundResultState extends State<RoundResult> {
  @override
  void initState() {
    super.initState();
    // A moment later, so the round's own medal is seen first. If the child
    // leaves before that, the announcement is still owed: the list of games
    // shows it when it comes back.
    if (widget.pay.unlocksGames) {
      gamesAnnouncementOwed = true;
      _announce = Timer(const Duration(seconds: 1), () async {
        if (!mounted || !gamesAnnouncementOwed) return;
        final navigator = Navigator.of(context);
        final play = await showGamesUnlocked(context, widget.controller);
        // Back to the list of games, where both are unlocked now.
        if (play == true && mounted) navigator.pop();
      });
    }
  }

  Timer? _announce;

  @override
  void dispose() {
    _announce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final summary = widget.summary;
    final name = widget.name;
    final pay = widget.pay;
    final onPlayAgain = widget.onPlayAgain;
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final navigator = Navigator.of(context);
    return GameMenu(
      children: [
        Text(l10n.roundDone, style: gameTitleStyle(textTheme)),
        const SizedBox(height: 16),
        ...widget.above,
        Text(
          summary,
          textAlign: TextAlign.center,
          style: textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (pay.earned > 0) ...[
              const Coin(size: 28),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                l10n.coinsEarned(pay.earned, name),
                textAlign: TextAlign.center,
                style: textTheme.titleMedium,
              ),
            ),
          ],
        ),
        if (pay.piggyBankFull) ...[
          const SizedBox(height: 12),
          Text(
            l10n.piggyBankFull(name),
            textAlign: TextAlign.center,
            style: textTheme.bodyLarge,
          ),
        ],
        for (final achievement in [?pay.unlocked, ...pay.alsoUnlocked]) ...[
          const SizedBox(height: 16),
          AchievementMedal(achievement: achievement, size: 88),
          Text(
            '${l10n.achievementUnlocked} ${l10n.achievementName(achievement)}',
            textAlign: TextAlign.center,
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(
            l10n.achievementWhere,
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium,
          ),
        ],
        const SizedBox(height: 32),
        GameButton(
          icon: Icons.replay,
          label: widget.againLabel ?? l10n.playAgainButton,
          onPressed: onPlayAgain,
        ),
        const SizedBox(height: 12),
        if (widget.leaveLabel case final leave?)
          GameTextButton(label: leave, onPressed: navigator.pop)
        else ...[
          GameTextButton(
            label: l10n.otherGamesButton,
            onPressed: navigator.pop,
          ),
          GameTextButton(
            label: l10n.backHomeButton,
            onPressed: () => navigator.popUntil((route) => route.isFirst),
          ),
        ],
      ],
    );
  }
}

TextStyle? gameTitleStyle(TextTheme textTheme) => textTheme.headlineMedium
    ?.copyWith(color: Palette.ink, fontWeight: FontWeight.w700);
