// Renders the frames of the 30-second Google Play / YouTube video from the
// real app: a title card, home, the Capyscape, the conga, the bath, a walk,
// the shop and an end card, each scene with a short caption. Landscape
// 1920 x 1080 at 30 fps, in the language given by VIDEO_LANG (es or en),
// into build/video/<lang>/frames/, plus the sound effects the game played
// and when (cues.json) for the soundtrack. Run with `make video`.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:chigui_game/app.dart';
import 'package:chigui_game/data/json_game_repository.dart';
import 'package:chigui_game/game/achievements.dart';
import 'package:chigui_game/game/catalog.dart';
import 'package:chigui_game/game/pet_controller.dart';
import 'package:chigui_game/game/pet_state.dart';
import 'package:chigui_game/l10n/app_localizations.dart';
import 'package:chigui_game/minigame/catch_game.dart' show FruitKind;
import 'package:chigui_game/minigame/conga_game.dart';
import 'package:chigui_game/minigame/conga_screen.dart';
import 'package:chigui_game/minigame/escape_game.dart';
import 'package:chigui_game/minigame/escape_screen.dart';
import 'package:chigui_game/sound/sound_effects.dart';
import 'package:chigui_game/ui/chigui_view.dart';
import 'package:chigui_game/ui/dev_panel.dart';
import 'package:chigui_game/ui/palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _fps = 30;
const _frame = Duration(microseconds: 1000000 ~/ _fps);
const _width = 1920.0;
const _height = 1080.0;

final _lang = Platform.environment['VIDEO_LANG'] ?? 'es';
final _es = _lang == 'es';

/// Captions, in the video's language.
String _t(String es, String en) => _es ? es : en;

Future<void> _loadFonts() async {
  final roboto = FontLoader('Roboto');
  for (final weight in ['Regular', 'Medium', 'Bold']) {
    roboto.addFont(rootBundle.load('assets/fonts/Roboto-$weight.ttf'));
  }
  await roboto.load();
  final sdk =
      Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.path;
  final icons = File(
    '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  await (FontLoader('MaterialIcons')..addFont(
        Future.value(ByteData.sublistView(icons.readAsBytesSync())),
      ))
      .load();
}

void main() {
  // Monday 16:00: after school, before the evening routine.
  final now = DateTime(2026, 10, 12, 16);
  final out = Directory('build/video/$_lang/frames');
  final cues = <Map<String, Object>>[];
  var frame = 0;

  late GlobalKey screen;
  late PetController pet;
  final caption = ValueNotifier<String?>(null);

  /// Captions go at the top in scenes with controls along the bottom.
  var captionOnTop = false;

  /// A full-screen card over the app (title and end), or null.
  final card = ValueNotifier<Widget?>(null);

  setUpAll(() async {
    DevPanel.enabled = false;
    await _loadFonts();
    if (out.existsSync()) out.deleteSync(recursive: true);
    out.createSync(recursive: true);
    // Every effect the game plays becomes a cue for the soundtrack.
    sfx = SoundEffects(
      player: (_, asset) => cues.add({'frame': frame, 'asset': asset}),
    );
  });

  tearDownAll(() {
    File(
      'build/video/$_lang/cues.json',
    ).writeAsStringSync(
      jsonEncode({'fps': _fps, 'frames': frame, 'cues': cues}),
    );
  });

  Future<void> start(WidgetTester tester, {bool top = false}) async {
    captionOnTop = top;
    screen = GlobalKey();
    tester.view.physicalSize = const Size(_width, _height);
    tester.view.devicePixelRatio = 1.5;
    addTearDown(tester.view.reset);
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    final repo = await JsonGameRepository.open();
    await repo.saveState(
      PetState(
        needs: const {Need.food: 0.35, Need.affection: 0.6, Need.fun: 0.7},
        updatedAt: now,
        seed: 42,
        coins: 85,
        owned: {'headphones', 'geekGlasses', 'scarf', ..._stickers},
        equipped: const {Slot.head: 'headphones', Slot.face: 'geekGlasses'},
        stuckStickers: _stickers.toSet(),
        achievements: const {Achievement.fruitMuncher},
        escapeFurthest: 2,
      ),
    );
    pet = await PetController.load(repo, clock: () => now);
    await tester.pumpWidget(
      RepaintBoundary(
        key: screen,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            children: [
              ChiguiApp(controller: pet, locale: Locale(_lang)),
              Positioned.fill(
                child: ValueListenableBuilder(
                  valueListenable: card,
                  builder: (_, card, _) => card == null
                      ? const SizedBox()
                      : Localizations(
                          locale: Locale(_lang),
                          delegates: AppLocalizations.localizationsDelegates,
                          child: card,
                        ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: captionOnTop ? 24 : null,
                bottom: captionOnTop ? null : 36,
                child: IgnorePointer(
                  child: ValueListenableBuilder(
                    valueListenable: caption,
                    builder: (_, text, _) => text == null
                        ? const SizedBox()
                        : Center(child: _Caption(text)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  /// Plays [duration] at 30 fps, saving every frame; [each] runs before each
  /// frame with the time since the start of this stretch.
  Future<void> record(
    WidgetTester tester,
    Duration duration, {
    Future<void> Function(Duration t)? each,
  }) async {
    final count = duration.inMicroseconds * _fps ~/ 1000000;
    for (var i = 0; i < count; i++) {
      await each?.call(_frame * i);
      await tester.pump(_frame);
      await tester.runAsync(() async {
        final boundary =
            screen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1.5);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File(
          '${out.path}/${frame.toString().padLeft(4, '0')}.png',
        ).writeAsBytesSync(png!.buffer.asUint8List());
        image.dispose();
      });
      frame++;
    }
  }

  Future<void> push(WidgetTester tester, Widget screen) async {
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => screen));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> open(WidgetTester tester, String button) async {
    await tester.tap(find.text(button));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  /// Runs [action] at the frame when [t] reaches [at].
  bool at(Duration t, double seconds) =>
      (t - Duration(microseconds: (seconds * 1000000).round())).abs() <
      _frame ~/ 2;

  testWidgets('title', (tester) async {
    await start(tester);
    card.value = _Card(
      title: 'Chigüi',
      subtitle: _t('Tu mascota capibara', 'Your capybara pet'),
      reaction: Reaction.love,
    );
    sfx.play(Sfx.start);
    await record(tester, const Duration(milliseconds: 3000));
    card.value = null;
  });

  testWidgets('home', (tester) async {
    await start(tester);
    caption.value = _t(
      'Cuida de Chigüi cada día',
      'Look after Chigüi every day',
    );
    final chigui = find.byType(ChiguiView).first;
    await record(
      tester,
      const Duration(milliseconds: 3500),
      each: (t) async {
        if (at(t, 0.3) || at(t, 1.0)) await tester.tap(chigui);
        if (at(t, 2.0)) {
          await tester.tap(find.text(_t('Dar de comer', 'Feed')));
        }
      },
    );
    caption.value = null;
  });

  testWidgets('capyscape', (tester) async {
    await start(tester);
    final game = EscapeGame(random: Random(3), startStage: 1)
      ..update(escapeStageIntro + 0.1)
      ..score = 6400
      ..boss = (Boss(Beast.hyena, 12)
        ..hp = 9
        ..enter = 1)
      ..phase = EscapePhase.boss;
    for (final (x, y) in [(2.0, 4.0), (7.5, 5.5)]) {
      game.enemies.add(Enemy(Beast.lion, x: x, y: y));
    }
    for (final (i, y) in [9.0, 7.0, 5.0].indexed) {
      game.shots.add(Shot(FruitKind.values[i], game.px, y));
    }
    await push(tester, EscapeScreen(controller: pet, game: game));
    await tester.tap(find.text(_t('El zoo', 'The zoo')));
    await tester.pump();
    caption.value = _t(
      '¡Escapa del zoo lanzando fruta!',
      'Escape the zoo throwing fruit!',
    );
    // Fire held all along, while Chigüi sways left and right.
    final fire = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('escape-fire'))),
    );
    final pad = tester.getCenter(find.byKey(const ValueKey('escape-pad')));
    final steer = await tester.startGesture(pad);
    await record(
      tester,
      const Duration(milliseconds: 4500),
      each: (t) async {
        final side = sin(t.inMilliseconds / 700) * 40;
        await steer.moveTo(pad + Offset(side, 0));
      },
    );
    await fire.up();
    await steer.up();
    caption.value = null;
  });

  testWidgets('conga', (tester) async {
    await start(tester);
    final game = CongaGame(cols: 20, rows: 11, random: Random(5));
    game.line
      ..clear()
      ..addAll([
        for (var x = 8; x >= 2; x--) (x, 3),
        for (var y = 4; y <= 7; y++) (2, y),
        for (var x = 3; x <= 7; x++) (x, 7),
      ]);
    game
      ..previous = List.of(game.line)
      ..started = true
      ..fruit = (11, 3)
      ..fruitEaten = game.line.length - 1
      ..longest = game.line.length
      ..stones.addAll(const [(6, 1), (14, 8)]);
    await push(tester, CongaScreen(controller: pet, game: game));
    await tester.tap(find.text(_t('¡A jugar!', 'Start')));
    await tester.pump();
    caption.value = _t('Monta la conga más larga', 'Build the longest conga');
    await record(tester, const Duration(milliseconds: 4000));
    caption.value = null;
  });

  testWidgets('bath', (tester) async {
    await start(tester, top: true);
    await open(tester, _t('Jugar', 'Play'));
    await open(tester, _t('Bañito', 'Bath time'));
    await tester.tap(find.text(_t('¡A jugar!', 'Start')));
    for (var i = 0; i < 120; i++) {
      await tester.pump(_frame);
    }
    final chiguiKey = find.byKey(const ValueKey('bath-chigui'));
    await tester.tapAt(tester.getCenter(chiguiKey));
    for (var i = 0; i < 40; i++) {
      await tester.pump(_frame);
    }
    caption.value = _t(
      'Deja a Chigüi reluciente',
      'Scrub Chigüi sparkling clean',
    );
    final box = tester.getRect(chiguiKey);
    Offset on(double x, double y) =>
        box.topLeft + Offset(box.width * x, box.height * y);
    final spots = [
      for (var x = 0.2; x < 0.85; x += 0.08)
        for (var y = 0.28; y < 0.6; y += 0.08) on(x, y),
    ];
    var soaped = 0;
    TestGesture? rub;
    await record(
      tester,
      const Duration(milliseconds: 4000),
      each: (t) async {
        if (at(t, 0.1)) {
          await tester.tap(find.byKey(const ValueKey('tool-soap')));
        }
        if (t > const Duration(milliseconds: 300) &&
            t < const Duration(milliseconds: 1800) &&
            soaped < spots.length) {
          await tester.tapAt(spots[soaped++]);
          if (soaped < spots.length) await tester.tapAt(spots[soaped++]);
        }
        if (at(t, 1.9)) {
          await tester.tap(find.byKey(const ValueKey('tool-brush')));
          rub = await tester.startGesture(on(0.3, 0.35));
        }
        final r = rub;
        if (r != null && t > const Duration(milliseconds: 1950)) {
          final k = t.inMilliseconds / 90;
          await r.moveTo(on(0.5 + 0.3 * sin(k), 0.44 + 0.14 * sin(k * 1.7)));
        }
      },
    );
    await rub?.up();
    caption.value = null;
  });

  testWidgets('walk', (tester) async {
    await start(tester, top: true);
    await open(tester, _t('Pasear', 'Walk'));
    await tester.tap(find.text(_t('¡Vamos!', "Let's go!")));
    await tester.pump(const Duration(seconds: 1));
    caption.value = _t(
      'Sal de paseo y gana monedas',
      'Go for walks and earn coins',
    );
    var foot = 0;
    await record(
      tester,
      const Duration(milliseconds: 3500),
      each: (t) async {
        if (t.inMilliseconds % 233 < _frame.inMilliseconds) {
          final left = (foot++).isEven;
          await tester.tap(
            find.bySemanticsLabel(
              _es
                  ? (left ? 'pie izquierdo' : 'pie derecho')
                  : (left ? 'left foot' : 'right foot'),
            ),
          );
        }
      },
    );
    caption.value = null;
  });

  testWidgets('shop', (tester) async {
    await start(tester, top: true);
    await open(tester, _t('Tienda', 'Shop'));
    caption.value = _t('Viste a Chigüi a tu estilo', 'Dress Chigüi your way');
    await record(
      tester,
      const Duration(milliseconds: 3000),
      each: (t) async {
        if (at(t, 0.6)) {
          await tester.tap(find.text(_t('Bufanda', 'Scarf')).first);
        }
      },
    );
    caption.value = null;
  });

  testWidgets('end', (tester) async {
    await start(tester);
    card.value = _Card(
      title: _t('Chigüi: Mascota capibara', 'Chigüi: Capybara Pet'),
      subtitle: _t(
        '7 minijuegos · Sin anuncios · Sin internet',
        '7 minigames · No ads · Works offline',
      ),
      footer: _t('Gratis en Google Play', 'Free on Google Play'),
      reaction: Reaction.cleaned,
    );
    sfx.play(Sfx.reward);
    await record(tester, const Duration(milliseconds: 4500));
    card.value = null;
  });
}

/// The caption: dark rounded label with large mint text.
class _Caption extends StatelessWidget {
  const _Caption(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Palette.ink,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
        child: Text(
          text,
          style: const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 40,
            fontWeight: FontWeight.w700,
            color: Palette.mint,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}

/// The title and end cards: Chigüi big in the middle, a title and a line.
class _Card extends StatefulWidget {
  const _Card({
    required this.title,
    required this.subtitle,
    required this.reaction,
    this.footer,
  });

  final String title;
  final String subtitle;
  final String? footer;
  final Reaction reaction;

  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  var _reactionId = 0;

  @override
  void initState() {
    super.initState();
    // Starts on the next frame, so the reaction plays from its start.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _reactionId++);
    });
  }

  @override
  Widget build(BuildContext context) {
    const ink = TextStyle(
      fontFamily: 'Roboto',
      color: Palette.ink,
      decoration: TextDecoration.none,
    );
    return ColoredBox(
      color: Palette.mint,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ChiguiView(
              size: 330,
              face: Face.happy,
              wearing: const {
                Slot.head: 'headphones',
                Slot.face: 'geekGlasses',
              },
              reaction: widget.reaction,
              reactionId: _reactionId,
            ),
            const SizedBox(height: 8),
            Text(
              widget.title,
              style: ink.copyWith(fontSize: 64, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              widget.subtitle,
              style: ink.copyWith(fontSize: 34, fontWeight: FontWeight.w500),
            ),
            if (widget.footer case final footer?) ...[
              const SizedBox(height: 24),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Palette.ink,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 12,
                  ),
                  child: Text(
                    footer,
                    style: ink.copyWith(
                      fontSize: 34,
                      fontWeight: FontWeight.w700,
                      color: Palette.mint,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Stickers in the sample save, all stuck.
const _stickers = [
  'stickerRocket',
  'stickerGamepad',
  'stickerStar',
  'stickerHeart',
  'stickerMusic',
  'stickerMoon',
  'stickerEarth',
  'stickerGalaxy',
];
