import 'package:another_iptv_player/tv/tv_focus.dart';
import 'package:another_iptv_player/tv/tv_mode.dart';
import 'package:another_iptv_player/tv/tv_shell.dart';
import 'package:another_iptv_player/ui/guide/guide_banner.dart';
import 'package:another_iptv_player/ui/home/main_shell.dart';
import 'package:another_iptv_player/ui/widgets/media_row.dart';
import 'package:another_iptv_player/ui/widgets/poster_card.dart';
import 'package:another_iptv_player/utils/app_themes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Navigation à la télécommande, données fictives.
void main() {
  setUp(() => debugIsTv = true);
  tearDown(() => debugIsTv = false);

  const up = LogicalKeyboardKey.arrowUp;
  const down = LogicalKeyboardKey.arrowDown;
  const left = LogicalKeyboardKey.arrowLeft;
  const right = LogicalKeyboardKey.arrowRight;
  const ok = LogicalKeyboardKey.select;

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> show(WidgetTester t, Widget home, {double ratio = 2}) async {
    t.view.physicalSize = const Size(1920, 1080);
    t.view.devicePixelRatio = ratio;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppThemes.darkTheme,
        builder: (_, child) => TvFrame(child: child!),
        home: home,
      ),
    );
    await settle(t);
  }

  Future<void> press(WidgetTester t, List<LogicalKeyboardKey> keys) async {
    for (final k in keys) {
      await t.sendKeyEvent(k);
      await settle(t);
    }
  }

  /// Texte de l'élément sélectionné.
  String focused() {
    final context = FocusManager.instance.primaryFocus!.context!;
    String? text;
    void visit(Element e) {
      if (text == null && e.widget is Text) text = (e.widget as Text).data;
      e.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
    final card = context.findAncestorWidgetOfExactType<PosterCard>();
    return card?.title ?? text ?? '';
  }

  Widget row(String name, int count, List<String> opened) => MediaRow<int>(
    title: name,
    items: [for (var i = 1; i <= count; i++) i],
    onSeeAll: () => opened.add('$name tout'),
    itemBuilder: (_, i, width) => PosterCard(
      title: '$name $i',
      imageUrl: null,
      width: width,
      onTap: () => opened.add('$name $i'),
      onLongPress: () => opened.add('long $name $i'),
    ),
  );

  Widget shell(List<String> opened) => MainShell(
    onSearch: () => opened.add('recherche'),
    onProfile: () => opened.add('profil'),
    profileInitial: 'T',
    tabs: [
      ShellTab(
        label: 'Accueil',
        icon: Icons.home,
        selectedIcon: Icons.home,
        builder: (_) => ListView(
          children: [
            GuideBanner(onTap: () => opened.add('guide')),
            row('A', 20, opened),
            row('B', 1, opened),
            row('C', 20, opened),
          ],
        ),
      ),
      ShellTab(
        label: 'Films',
        icon: Icons.movie,
        selectedIcon: Icons.movie,
        builder: (_) => ListView(children: [row('F', 20, opened)]),
      ),
    ],
  );

  testWidgets('un élément est sélectionné dès l’ouverture', (t) async {
    await show(t, shell([]));
    expect(focused(), 'Guide et replay');
  });

  testWidgets('descendre passe par chaque rangée, même courte', (t) async {
    final opened = <String>[];
    await show(t, shell(opened));
    await press(t, [down]);
    expect(focused(), startsWith('A '));
    await press(t, [right, right, right, right]);
    await press(t, [down]);
    // La rangée B n'a qu'une vignette, puis « Tout voir ».
    expect(focused(), anyOf('B 1', 'Tout voir'));
    await press(t, [down]);
    expect(focused(), startsWith('C '));
    await press(t, [up, up]);
    expect(focused(), startsWith('A '));
  });

  testWidgets('la vignette choisie reste à l’écran', (t) async {
    final opened = <String>[];
    await show(t, shell(opened));
    await press(t, [down, for (var i = 0; i < 25; i++) right]);
    expect(focused(), 'Tout voir');
    await press(t, [ok]);
    expect(opened, ['A tout']);
    await press(t, [left]);
    expect(focused(), 'A 20');
    final rect = FocusManager.instance.primaryFocus!.rect;
    expect(rect.left, greaterThan(TvShell.railWidth * 2 - 1));
  });

  testWidgets('la page suit la vignette choisie en hauteur', (t) async {
    await show(t, shell([]));
    await press(t, [down]);
    for (final move in [down, right, down, right, right, up, up]) {
      await press(t, [move]);
      final rect = FocusManager.instance.primaryFocus!.rect;
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(1080));
    }
  });

  testWidgets('menu : gauche l’ouvre, OK change d’onglet', (t) async {
    final opened = <String>[];
    await show(t, shell(opened));
    await press(t, [down, left, left, left, left, left]);
    expect(focused(), 'Accueil');
    await press(t, [down]);
    expect(focused(), 'Films');
    await press(t, [ok]);
    expect(focused(), startsWith('F '));
    await press(t, [ok]);
    expect(opened.single, startsWith('F '));
  });

  testWidgets('Retour : menu, accueil, puis question avant de quitter', (
    t,
  ) async {
    await show(t, shell([]));
    await press(t, [left, down, ok]);
    expect(focused(), startsWith('F '));
    Future<void> back() async {
      await t.binding.handlePopRoute();
      await settle(t);
    }

    await back();
    expect(focused(), 'Films');
    await back();
    expect(focused(), 'Accueil');
    await back();
    expect(find.text('Quitter Lemaire TV ?'), findsOneWidget);
    expect(focused(), 'Quitter');
  });

  testWidgets('OK maintenu = appui long, sans ouvrir la vignette', (t) async {
    final opened = <String>[];
    await show(t, shell(opened));
    await press(t, [down]);
    final name = focused();
    await t.sendKeyDownEvent(ok);
    await t.sendKeyRepeatEvent(ok);
    await t.sendKeyRepeatEvent(ok);
    await t.sendKeyUpEvent(ok);
    expect(opened, ['long $name']);
    await press(t, [ok]);
    expect(opened, ['long $name', name]);
  });

  testWidgets('champ de saisie : clavier sur OK seulement', (t) async {
    await show(
      t,
      Scaffold(
        body: Column(
          children: [
            for (final name in ['un', 'deux'])
              TvField(
                builder: (_, node, readOnly) => TextField(
                  focusNode: node,
                  readOnly: readOnly,
                  decoration: InputDecoration(hintText: name),
                ),
              ),
            FilledButton(onPressed: () {}, child: const Text('Valider')),
          ],
        ),
      ),
    );
    expect(t.testTextInput.isVisible, isFalse);
    await press(t, [down]);
    expect(t.testTextInput.isVisible, isFalse);
    await press(t, [ok]);
    expect(t.testTextInput.isVisible, isTrue);
    t.testTextInput.enterText('abc');
    await settle(t);
    expect(find.text('abc'), findsOneWidget);
    await press(t, [down]);
    expect(t.testTextInput.isVisible, isFalse);
    expect(focused(), 'Valider');
  });

  testWidgets('même taille quelle que soit la densité de la télé', (t) async {
    for (final ratio in [1.0, 1.5, 2.0]) {
      await show(t, const Scaffold(body: Text('x')), ratio: ratio);
      final size = MediaQuery.sizeOf(t.element(find.text('x')));
      expect(size, const Size(960, 540));
    }
  });

  testWidgets('hors télé, rien ne change', (t) async {
    debugIsTv = false;
    const child = Text('x');
    await t.pumpWidget(
      MaterialApp(
        home: TvFocusRing(
          child: TvField(
            builder: (_, node, readOnly) {
              expect(node, isNull);
              expect(readOnly, isFalse);
              return child;
            },
          ),
        ),
      ),
    );
    expect(find.byType(AnimatedScale), findsNothing);
    expect(AppThemes.darkTheme.focusColor, isNot(Colors.transparent));
  });
}
