// Renders the Google Play phone screenshots from the real app (home, the
// Capyscape, the conga, the bath, a walk, the shop, the album and maths
// class) with a sample save, in Spanish, for phones and for tablets. Play wants
// 9:16, so the phone-shaped screen (9:19.5, 360 dp wide) is drawn 1920 px
// tall and centred on a 1080 x 1920 mint image. Run with `make screenshots`;
// it overwrites store/screenshots/.
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:chigui_game/app.dart';
import 'package:chigui_game/data/json_game_repository.dart';
import 'package:chigui_game/game/achievements.dart';
import 'package:chigui_game/game/catalog.dart';
import 'package:chigui_game/game/pet_controller.dart';
import 'package:chigui_game/game/pet_state.dart';
import 'package:chigui_game/game/rules.dart' show stepsPerFootTap, stepsPerWalk;
import 'package:chigui_game/minigame/catch_game.dart' show FruitKind;
import 'package:chigui_game/minigame/conga_game.dart';
import 'package:chigui_game/minigame/conga_screen.dart';
import 'package:chigui_game/minigame/escape_game.dart';
import 'package:chigui_game/minigame/escape_screen.dart';
import 'package:chigui_game/ui/dev_panel.dart';
import 'package:chigui_game/ui/game_frame.dart';
import 'package:chigui_game/ui/palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tests draw text with a placeholder font: load the app's and the icons'.
Future<void> _loadFonts() async {
  final roboto = FontLoader('Roboto');
  for (final weight in ['Regular', 'Medium', 'Bold']) {
    roboto.addFont(
      rootBundle.load('assets/fonts/Roboto-$weight.ttf'),
    );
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

const _width = 1080.0;
const _height = 1920.0;

void main() {
  // Monday 16:00: after school, before the evening routine.
  final now = DateTime(2026, 10, 12, 16);

  late GlobalKey screen;
  late PetController pet;

  /// Shooting tablet screenshots: landscape 1920 x 1080 (1280 x 720 dp,
  /// the wide layout), saved whole into store/screenshots/tablet/.
  var tablet = false;

  Future<void> start(WidgetTester tester) async {
    screen = GlobalKey();
    if (tablet) {
      tester.view.physicalSize = const Size(_height, _width);
      tester.view.devicePixelRatio = 1.5;
    } else {
      // 640 dp tall makes the phone frame 360 dp wide, a usual phone width.
      tester.view.physicalSize = const Size(_width, _height);
      tester.view.devicePixelRatio =
          _height / (360 / GameFrame.phoneAspectRatio);
    }
    addTearDown(tester.view.reset);
    // A test after all, but outside test/, where the analyzer looks.
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    final repo = await JsonGameRepository.open();
    await repo.saveState(
      PetState(
        needs: {for (final n in Need.values) n: 0.8},
        updatedAt: now,
        seed: 42,
        coins: 85,
        owned: {'headphones', 'geekGlasses', 'scarf', ..._stickers},
        equipped: const {Slot.head: 'headphones', Slot.face: 'geekGlasses'},
        stuckStickers: _stickers.skip(2).toSet(),
        achievements: const {
          Achievement.fruitMuncher,
          Achievement.cleanestInPond,
          Achievement.capybaraMemory,
        },
        escapeFurthest: 2,
      ),
    );
    pet = await PetController.load(repo, clock: () => now);
    await tester.pumpWidget(
      RepaintBoundary(
        key: screen,
        child: ChiguiApp(controller: pet, locale: const Locale('es')),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> shoot(
    WidgetTester tester,
    String name, {
    bool crop = true,
  }) async {
    await tester.runAsync(() async {
      final boundary =
          screen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(
        pixelRatio: tester.view.devicePixelRatio,
      );
      // The frame's dark sides become mint, the game's own background.
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..drawColor(Palette.mint, BlendMode.src);
      final phone = crop ? _height * GameFrame.phoneAspectRatio : _width + 2;
      // One pixel in from each edge, where the dark sides blend in.
      final side = Rect.fromLTWH(
        (_width - phone) / 2 + 1,
        0,
        phone - 2,
        _height,
      );
      canvas.drawImageRect(image, side, side, Paint());
      final framed = await recorder.endRecording().toImage(
        _width.toInt(),
        _height.toInt(),
      );
      final png = await (tablet ? image : framed).toByteData(
        format: ui.ImageByteFormat.png,
      );
      File('store/screenshots/${tablet ? 'tablet/' : ''}$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Future<void> open(WidgetTester tester, String button) async {
    await tester.tap(find.text(button));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  setUpAll(() async {
    DevPanel.enabled = false;
    await _loadFonts();
  });

  /// Opens [screen] over home, as the games menu would.
  Future<void> push(WidgetTester tester, Widget screen) async {
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => screen));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> frames(WidgetTester tester, Duration duration) async {
    for (var t = Duration.zero; t < duration; t += _frame) {
      await tester.pump(_frame);
    }
  }

  for (final device in ['phone', 'tablet']) {
    group(device, () {
      setUp(() => tablet = device == 'tablet');

      testWidgets('home', (tester) async {
        await start(tester);
        await shoot(tester, '1-casa');
      });

      testWidgets('capyscape', (tester) async {
        await start(tester);
        // The forest's boss, with lions coming down and fruit flying up.
        final game = EscapeGame(random: Random(3), startStage: 1)
          ..update(escapeStageIntro + 0.1)
          ..score = 6400
          ..boss = (Boss(Beast.hyena, 12)
            ..hp = 7
            ..enter = 1)
          ..phase = EscapePhase.boss;
        for (final (x, y) in [(2.0, 4.0), (7.5, 5.5)]) {
          game.enemies.add(Enemy(Beast.lion, x: x, y: y));
        }
        for (final (i, y) in [9.0, 7.0, 5.0].indexed) {
          game.shots.add(Shot(FruitKind.values[i], game.px, y));
        }
        await push(tester, EscapeScreen(controller: pet, game: game));
        await tester.tap(find.text('El zoo'));
        await tester.pump();
        await frames(tester, const Duration(milliseconds: 300));
        await shoot(tester, '2-capiescapada');
      });

      testWidgets('conga', (tester) async {
        await start(tester);
        // A long line winding across the lawn, already on its way (a board not
        // started would be remade for the screen's size).
        final (cols, rows) = tablet ? (20, 11) : (12, 18);
        // Clear of the turn pad on the short tablet board.
        final up = tablet ? 3 : 0;
        final game = CongaGame(cols: cols, rows: rows, random: Random(5));
        game.line
          ..clear()
          ..addAll([
            for (var x = 8; x >= 2; x--) (x, 6 - up),
            for (var y = 7; y <= 10; y++) (2, y - up),
            for (var x = 3; x <= 7; x++) (x, 10 - up),
          ]);
        game
          ..previous = List.of(game.line)
          ..started = true
          ..fruit = (10, 6 - up)
          ..fruitEaten = game.line.length - 1
          ..longest = game.line.length
          ..stones.addAll(
            tablet ? const [(6, 1), (14, 8)] : const [(5, 3), (9, 13)],
          );
        await push(tester, CongaScreen(controller: pet, game: game));
        await tester.tap(find.text('¡A jugar!'));
        await frames(tester, const Duration(milliseconds: 600));
        // The board fills the whole screen, so nothing is cropped.
        await shoot(tester, '3-conga', crop: false);
      });

      testWidgets('bath', (tester) async {
        await start(tester);
        await open(tester, 'Jugar');
        await open(tester, 'Bañito');
        await tester.tap(find.text('¡A jugar!'));
        await frames(tester, const Duration(seconds: 2));
        // Hop in, then soap a few spots.
        await tester.tapAt(
          tester.getCenter(find.byKey(const ValueKey('bath-chigui'))),
        );
        await frames(tester, const Duration(seconds: 1));
        await tester.tap(find.byKey(const ValueKey('tool-soap')));
        await tester.pump();
        final chigui = tester.getRect(
          find.byKey(const ValueKey('bath-chigui')),
        );
        for (final (x, y) in [
          (0.5, 0.35),
          (0.65, 0.45),
          (0.35, 0.55),
          (0.7, 0.3),
        ]) {
          await tester.tapAt(
            chigui.topLeft + Offset(chigui.width * x, chigui.height * y),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        await frames(tester, const Duration(milliseconds: 600));
        await shoot(tester, '4-bano');
      });

      testWidgets('walk', (tester) async {
        await start(tester);
        await open(tester, 'Pasear');
        await tester.tap(find.text('¡Vamos!'));
        await tester.pump(const Duration(seconds: 1));
        // Halfway through a walk, tapping the feet in turn.
        for (var i = 0; i < stepsPerWalk ~/ stepsPerFootTap ~/ 2; i++) {
          await tester.tap(
            find.bySemanticsLabel(i.isEven ? 'pie izquierdo' : 'pie derecho'),
          );
          await tester.pump(const Duration(milliseconds: 200));
        }
        await tester.pump(const Duration(seconds: 1));
        await shoot(tester, '5-paseo');
      });

      testWidgets('shop', (tester) async {
        await start(tester);
        await open(tester, 'Tienda');
        await shoot(tester, '6-tienda');
      });

      testWidgets('album', (tester) async {
        await start(tester);
        await tester.tap(find.byTooltip('Álbum de pegatinas'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await shoot(tester, '7-album');
      });

      testWidgets('maths', (tester) async {
        await start(tester);
        await open(tester, 'Jugar');
        await open(tester, 'Clase de mates');
        await open(tester, 'Fracciones y decimales');
        await shoot(tester, '8-mates');
      });
    });
  }
}

const _frame = Duration(milliseconds: 16);

/// Stickers in the sample save: the first two still loose.
const _stickers = [
  'stickerRocket',
  'stickerGamepad',
  'stickerStar',
  'stickerHeart',
  'stickerMusic',
  'stickerIceCream',
  'stickerPizza',
  'stickerRamen',
  'stickerMoon',
  'stickerEarth',
  'stickerGalaxy',
  'stickerRobot',
  'stickerDice',
  'stickerLeaf',
  'stickerFlower',
];
