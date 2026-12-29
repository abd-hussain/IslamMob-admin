import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/quran_copy.dart';

import 'pretend_server.dart';
import 'quran_edit_test.dart' hide main;

const path = '/v1/admin/mushafs/one';
const withdraw = 'Withdraw a wrong copy';
const permanent = 'Phones will delete this Quran copy. This cannot be undone.';
const publishing =
    "Apps reading this server show it to everyone. File, pages and texts can never change; it can't be deleted.";
const shared =
    'This PDF belongs to a withdrawn copy. Is the file itself correct?';

Map<String, Object?> one(String state) => copyJson(
  'one',
  state: state,
  review: state == 'draft' ? null : passed,
  replacementComing: state == 'withdrawn' ? true : null,
  preview: null,
  description: '',
);

Map<String, Object?> old(String id, String target) => copyJson(
  id,
  name: 'Old $id',
  state: 'withdrawn',
  replacedBy: target,
  replacementComing: true,
  file: '2',
);

Future<void> start(
  WidgetTester tester,
  PretendServer server,
  String action, {
  bool live = false,
}) async {
  await open(
    tester,
    server,
    settings: live ? production : development,
    size: const Size(1280, 800),
  );
  await press(tester, 'Example Mushaf');
  await press(tester, action);
}

Future<void> confirmStep(WidgetTester tester, String action) async {
  if (action == 'Move') {
    await type(tester, 'position', '7');
    await press(tester, 'Continue');
  }
  if (action == withdraw || action == 'Update replacement') {
    await press(tester, 'No replacement');
    await press(tester, 'Continue');
  }
}

void main() {
  for (final (action, state, route, warning) in [
    ('Publish', 'checked', 'POST $path/publish', publishing),
    ('Republish', 'hidden', 'POST $path/publish', publishing),
    ('Hide', 'published', 'POST $path/hide', 'Downloads stay on phones.'),
    ('Move', 'published', 'PUT $path', "Everyone's order changes."),
    (
      'Delete',
      'draft',
      'DELETE $path',
      'Removed for good; uploaded files stay.',
    ),
    (withdraw, 'published', 'POST $path/withdraw', permanent),
    (
      'Update replacement',
      'withdrawn',
      'POST $path/withdraw',
      'This changes only the replacement. The withdrawal is permanent.',
    ),
  ]) {
    testWidgets(
      '$action names the environment and copy, cancel sends nothing',
      (tester) async {
        final server = serverWith([one(state)]);
        await start(tester, server, action);
        await confirmStep(tester, action);
        expect(find.text('DEVELOPMENT · one'), findsOneWidget);
        expect(find.text(warning), findsOneWidget);
        await press(tester, 'Cancel');
        expect(count(server, route), 0);
        expect(server.copies['one']!['state'], state);
      },
    );

    for (final reason in switch (action) {
      'Publish' || 'Republish' => [
        'The copy needs a passed review first',
        'A withdrawn copy is never shown again',
        'This PDF belongs to a withdrawn copy: confirm that the file itself is correct',
        'No confirmation is needed: send none',
        'The copy has changed since you looked at it: load it again',
      ],
      'Hide' => ['This copy was never published'],
      'Delete' => ['A copy that was published is never deleted'],
      'Move' => [
        'A published copy is never changed: save the correction as a new copy',
        'The copy was changed at the same time',
      ],
      _ => [
        'This copy was never published: delete it instead',
        'confirm_id is not the id of this copy',
        'The replacement must be published, with a passed review',
        'The copy has changed since you looked at it: load it again',
      ],
    }) {
      testWidgets('$action reloads after 409 and shows "$reason"', (
        tester,
      ) async {
        final server = serverWith([one(state)]);
        server.answers[route] = () => reply(409, {'detail': reason});
        await start(tester, server, action);
        await confirmStep(tester, action);
        await yes(tester);
        expect(count(server, route), 1);
        expect(server.routes.last, list);
        expect(find.text(reason), findsOneWidget);
        expect(server.copies['one']!['state'], state);
        if (action == 'Move') expect(typed(tester, 'position'), '7');
      });
    }

    testWidgets('$action checks the server and gives manual production steps', (
      tester,
    ) async {
      final server = serverWith([one(state)]);
      await start(tester, server, action, live: true);
      await confirmStep(tester, action);
      expect(find.text('PRODUCTION · one'), findsOneWidget);
      if (action == 'Hide') {
        expect(find.text('Apps show no Quran copies.'), findsOneWidget);
      }
      await yes(tester);
      expect(count(server, route), 1);
      expect(server.routes[server.routes.indexOf(route) - 1], 'GET /health');
      expect(find.textContaining('./scripts.sh compare'), findsOneWidget);
      expect(find.textContaining('Firebase by hand'), findsOneWidget);
      final saved = server.copies['one'];
      switch (action) {
        case 'Publish':
        case 'Republish':
          expect(server.sent('POST', '/publish'), [
            {'revision': 3},
          ]);
          expect(saved!['state'], 'published');
          expect(find.textContaining('Only if missing'), findsOneWidget);
          expect(find.textContaining('hidden to false'), findsOneWidget);
        case 'Delete':
          expect(server.sent('DELETE', path), [null]);
          expect(saved, isNull);
          expect(server.files, contains('${hash('1')}.pdf'));
        case 'Hide':
          expect(server.sent('POST', '/hide'), [null]);
          expect(saved!['state'], 'hidden');
          expect(find.textContaining('set hidden to true'), findsOneWidget);
          // Hiding to relabel must not take the copy from version 2.1.0.
          expect(
            find.textContaining('only to change its riwayah, leave Firebase'),
            findsOneWidget,
          );
        case 'Move':
          expect(server.saved.single, {
            ...QuranCopy.fromJson(one(state)).content,
            'position': 7,
          });
          expect(saved!['state'], state);
          expect(saved['review'], passed);
          expect(find.textContaining('no position field'), findsOneWidget);
        default:
          expect(server.sent('POST', '/withdraw').single, {
            'revision': 3,
            'confirm_id': 'one',
            'replaced_by': null,
            'replacement_coming': false,
          });
          expect(saved!['state'], 'withdrawn');
          expect(find.textContaining('set hidden to true'), findsOneWidget);
      }
    });
  }

  for (final (state, action) in [
    ('checked', 'Publish'),
    ('hidden', 'Republish'),
  ]) {
    testWidgets('$action asks separately about a withdrawn PDF', (
      tester,
    ) async {
      final server = serverWith([
        one(state),
        copyJson('bad', name: 'Wrong pages', state: 'withdrawn'),
      ]);
      await start(tester, server, action);
      expect(find.text(shared), findsOneWidget);
      await press(tester, 'No, cancel');
      expect(server.sent('POST', '/publish'), isEmpty);
      await press(tester, action);
      await yes(tester);
      expect(find.text(publishing), findsOneWidget);
      expect(server.sent('POST', '/publish'), isEmpty);
      await yes(tester);
      expect(server.sent('POST', '/publish').single, {
        'revision': 3,
        'confirm_pdf_sha256': hash('1'),
      });
      expect(find.textContaining('Never copy development'), findsOneWidget);
      expect(find.textContaining('./scripts.sh compare'), findsNothing);
    });
  }

  testWidgets('no passed review means no publish or republish', (tester) async {
    final server = serverWith([
      copyJson('one', state: 'hidden'),
      copyJson('other', name: 'Other draft'),
    ]);
    await open(tester, server);
    await press(tester, 'Example Mushaf');
    expect(find.text('Republish'), findsNothing);
    expect(find.text('Delete'), findsNothing);
    expect(find.text(withdraw), findsOneWidget);
    await tap(tester, find.byType(BackButton));
    await press(tester, 'Other draft');
    expect(find.text('Publish'), findsNothing);
    expect(find.text(withdraw), findsNothing);
    expect(find.text('Delete'), findsOneWidget);
  });

  testWidgets('hide follows two withdrawals and offers to repair each first', (
    tester,
  ) async {
    final server = serverWith([
      one('published'),
      old('first', 'second'),
      old('second', 'one'),
      copyJson(
        'fix',
        name: 'Better',
        state: 'published',
        file: '2',
        review: passed,
      ),
    ]);
    await start(tester, server, 'Hide');
    expect(find.text('Apps show no Quran copies.'), findsNothing);
    expect(
      find.textContaining('Affected copies: first, second.'),
      findsOneWidget,
    );
    expect(find.text('Update replacement for first'), findsOneWidget);
    await press(tester, 'Update replacement for second');
    expect(find.textContaining('without a correction: first.'), findsOneWidget);
    await press(tester, 'Correction ready');
    expect(find.text('one · Example Mushaf'), findsNothing);
    await press(tester, 'fix · Better');
    await press(tester, 'Continue');
    expect(find.text('This also applies to: first.'), findsOneWidget);
    await yes(tester);
    expect(server.copies['second']!['replaced_by'], 'fix');
    expect(server.sent('POST', '/hide'), isEmpty);
    await press(tester, 'Back');
    await press(tester, 'Hide');
    expect(find.textContaining('Affected copies'), findsNothing);
    await yes(tester);
    expect(server.copies['one']!['state'], 'hidden');
  });

  testWidgets('gone names all earlier copies even when the target points on', (
    tester,
  ) async {
    final server = serverWith([
      {...one('withdrawn'), 'replaced_by': 'fix'},
      old('first', 'second'),
      old('second', 'one'),
      copyJson('fix', name: 'Fix', state: 'published', review: passed),
    ]);
    await start(tester, server, 'Update replacement');
    expect(
      find.textContaining('without a correction: first, second.'),
      findsOneWidget,
    );
    await confirmStep(tester, 'Update replacement');
    expect(find.text('This also applies to: first, second.'), findsOneWidget);
    await yes(tester);
    expect(server.copies['one']!['replacement_coming'], false);
    expect(server.copies['one']!['replaced_by'], isNull);
  });

  testWidgets('same PDF requires individual answers and separate withdrawals', (
    tester,
  ) async {
    final server = serverWith([
      one('hidden'),
      copyJson('also', state: 'published', name: 'Also wrong', review: passed),
      copyJson('keep', state: 'published', name: 'Right pages', review: passed),
      copyJson('draft', name: 'Draft'),
      copyJson('import', state: 'published', name: 'Unchecked', file: '2'),
      copyJson(
        'hidden',
        state: 'hidden',
        name: 'Hidden',
        file: '2',
        review: passed,
      ),
    ]);
    await start(tester, server, withdraw);
    expect(find.text('draft · Draft (Draft)'), findsOneWidget);
    await press(tester, 'Continue');
    expect(find.textContaining('Answer for each copy'), findsOneWidget);
    await tap(tester, find.byKey(const Key('peer-also-true')));
    await tap(tester, find.byKey(const Key('peer-keep-false')));
    await press(tester, 'Correction ready');
    for (final wrong in [
      'also · Also wrong',
      'import · Unchecked',
      'hidden · Hidden',
    ]) {
      expect(find.text(wrong), findsNothing);
    }
    await press(tester, 'keep · Right pages');
    await press(tester, 'Continue');
    expect(find.text(permanent), findsOneWidget);
    await yes(tester);
    expect(server.sent('POST', '/withdraw').single, {
      'revision': 3,
      'confirm_id': 'one',
      'replaced_by': 'keep',
      'replacement_coming': true,
    });
    await press(tester, 'Still to withdraw: also');
    await press(tester, 'Fix coming');
    await press(tester, 'Continue');
    expect(find.text('DEVELOPMENT · also'), findsOneWidget);
    expect(find.text(permanent), findsOneWidget);
    expect(server.sent('POST', '/withdraw'), hasLength(1));
    await yes(tester);
    expect(server.sent('POST', '/withdraw').last, {
      'revision': 3,
      'confirm_id': 'also',
      'replaced_by': null,
      'replacement_coming': true,
    });
    expect(server.copies['keep']!['state'], 'published');
  });

  testWidgets('leaving names a copy that is still to withdraw', (tester) async {
    final server = serverWith([
      one('published'),
      copyJson('also', state: 'published', name: 'Also wrong', review: passed),
    ]);
    await start(tester, server, withdraw);
    await tap(tester, find.byKey(const Key('peer-also-true')));
    await press(tester, 'Fix coming');
    await press(tester, 'Continue');
    await yes(tester);
    const warning = 'Not withdrawn yet: also. Phones keep it. Leave anyway?';
    await press(tester, 'Back');
    expect(find.text(warning), findsOneWidget);
    await press(tester, 'Stay');
    // Also from its own page, before anything is chosen there.
    await press(tester, 'Still to withdraw: also');
    await press(tester, 'Back');
    expect(find.text(warning), findsOneWidget);
    await press(tester, 'Stay');
    await press(tester, 'Sign out');
    expect(find.text(warning), findsOneWidget);
    await press(tester, 'Stay');
    await press(tester, 'Fix coming');
    await press(tester, 'Continue');
    await yes(tester);
    expect(server.copies['also']!['state'], 'withdrawn');
    await press(tester, 'Back');
    expect(find.textContaining('Not withdrawn yet'), findsNothing);
    expect(find.text('Update replacement'), findsOneWidget);
  });

  for (final live in [true, false]) {
    testWidgets('an answer that cannot be checked, production: $live', (
      tester,
    ) async {
      final server = serverWith([one('published')]);
      server.answers['POST $path/withdraw'] = () {
        server.down = true;
        throw StateError('lost');
      };
      await start(tester, server, withdraw, live: live);
      await confirmStep(tester, withdraw);
      await yes(tester);
      // The panel is blocked while the server is gone, then shows the page again.
      expect(find.textContaining('Cannot confirm the'), findsOneWidget);
      server.down = false;
      await press(tester, 'Retry');
      expect(find.textContaining('It may have saved'), findsOneWidget);
      expect(find.text('Continue'), findsNothing);
      expect(
        find.textContaining('Only if it was saved'),
        live ? findsOneWidget : findsNothing,
      );
      expect(count(server, 'POST $path/withdraw'), 1);
    });
  }

  testWidgets('production Firebase steps keep naming every copy withdrawn', (
    tester,
  ) async {
    final server = serverWith([
      one('published'),
      copyJson('also', state: 'published', name: 'Also wrong', review: passed),
      copyJson('third', state: 'hidden', name: 'Third', review: passed),
    ]);
    Finder hideAll(String ids) =>
        find.textContaining('set hidden to true: $ids.');
    await start(tester, server, withdraw, live: true);
    await tap(tester, find.byKey(const Key('peer-also-true')));
    await tap(tester, find.byKey(const Key('peer-third-true')));
    await confirmStep(tester, withdraw);
    await yes(tester);
    expect(find.textContaining('fieldName one, set hidden'), findsOneWidget);

    await press(tester, 'Still to withdraw: also');
    expect(find.textContaining('Already withdrawn: one.'), findsOneWidget);
    await confirmStep(tester, withdraw);
    await yes(tester);
    expect(hideAll('one, also'), findsOneWidget);

    await press(tester, 'Still to withdraw: third');
    expect(find.textContaining('Already withdrawn: one, also.'), findsOneWidget);
    await confirmStep(tester, withdraw);
    await yes(tester);
    expect(hideAll('one, also, third'), findsOneWidget);
  });

  for (final refused in [true, false]) {
    testWidgets('a second withdrawal that fails keeps the first step, '
        'refused: $refused', (tester) async {
      final server = serverWith([
        one('published'),
        copyJson('also', state: 'published', name: 'Also wrong', review: passed),
        copyJson('third', state: 'published', name: 'Third', review: passed),
      ]);
      server.answers['POST /v1/admin/mushafs/also/withdraw'] = () {
        if (refused) {
          server.copies['also']!['revision'] = 9;
          return reply(409, {'detail': 'Changed'});
        }
        server.down = true;
        throw StateError('lost');
      };
      await start(tester, server, withdraw, live: true);
      await tap(tester, find.byKey(const Key('peer-also-true')));
      await tap(tester, find.byKey(const Key('peer-third-true')));
      await confirmStep(tester, withdraw);
      await yes(tester);
      await press(tester, 'Still to withdraw: also');
      await confirmStep(tester, withdraw);
      await yes(tester);
      if (!refused) {
        server.down = false;
        await press(tester, 'Retry');
      }
      expect(find.text('Continue'), findsNothing);
      expect(find.textContaining('Already withdrawn: one.'), findsOneWidget);
      expect(find.textContaining('fieldName one, set hidden'), findsOneWidget);
      await press(tester, 'Back');
      // An unclear answer is not called "not withdrawn".
      expect(
        find.text(
          refused
              ? 'Not withdrawn yet: also, third. Phones keep it. Leave anyway?'
              : 'Not withdrawn yet: third. Phones keep it. '
                    'Check also: it may not be withdrawn. Leave anyway?',
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('an unclear first answer still names the other copies', (
    tester,
  ) async {
    final server = serverWith([
      one('published'),
      copyJson('also', state: 'published', name: 'Also wrong', review: passed),
    ]);
    server.answers['POST $path/withdraw'] = () {
      server.down = true;
      throw StateError('lost');
    };
    await start(tester, server, withdraw);
    await tap(tester, find.byKey(const Key('peer-also-true')));
    await confirmStep(tester, withdraw);
    await yes(tester);
    server.down = false;
    await press(tester, 'Retry');
    const warning =
        'Not withdrawn yet: also. Phones keep it. '
        'Check one: it may not be withdrawn. Leave anyway?';
    await press(tester, 'Back');
    expect(find.text(warning), findsOneWidget);
    await press(tester, 'Stay');
    await press(tester, 'Sign out');
    expect(find.text(warning), findsOneWidget);
    await press(tester, 'Stay');
    expect(count(server, 'POST $path/withdraw'), 1);
  });

  for (final (name, state, other, last) in [
    ('the only published copy', 'published', null, true),
    ('one of two published copies', 'published', 'published', false),
    ('a hidden copy', 'hidden', 'published', false),
    ('a hidden copy with nothing published', 'hidden', null, false),
  ]) {
    testWidgets('withdrawing $name says if apps show none', (tester) async {
      final server = serverWith([
        one(state),
        if (other != null)
          copyJson('fix', name: 'Fix', state: other, file: '2', review: passed),
      ]);
      await start(tester, server, withdraw);
      await confirmStep(tester, withdraw);
      expect(find.text(permanent), findsOneWidget);
      expect(
        find.text('Apps show no Quran copies.'),
        last ? findsOneWidget : findsNothing,
      );
    });
  }

  testWidgets('the review result stays until a withdrawal is saved', (
    tester,
  ) async {
    final server = serverWith([copyJson('one', state: 'published')]);
    await openReview(tester, server, settings: production);
    await judge(tester, 'Failed', pages: false);
    await record(tester);
    await yes(tester);
    const offer = 'Yes, withdraw a wrong copy';
    const recorded = 'Recorded for one: Failed on 2026-01-05.';

    // Left without choosing anything.
    await press(tester, offer);
    await press(tester, 'Back');
    expect(find.text(recorded), findsOneWidget);
    expect(find.textContaining('Now Firebase, by hand'), findsOneWidget);

    // Cancelled at the last question, then left.
    await press(tester, offer);
    await confirmStep(tester, withdraw);
    await press(tester, 'Cancel');
    await press(tester, 'Back');
    await press(tester, 'Leave');
    expect(find.text(recorded), findsOneWidget);

    // Refused by the server, then left.
    server.answers['POST $path/withdraw'] = () =>
        reply(409, {'detail': 'Not now'});
    await press(tester, offer);
    await confirmStep(tester, withdraw);
    await yes(tester);
    await press(tester, 'Back');
    await press(tester, 'Leave');
    expect(find.text(recorded), findsOneWidget);
    expect(server.copies['one']!['state'], 'hidden');

    server.answers.clear();
    await press(tester, offer);
    await confirmStep(tester, withdraw);
    await yes(tester);
    await press(tester, 'Back');
    expect(find.text(recorded), findsNothing);
    expect(find.text('Update replacement'), findsOneWidget);
  });

  testWidgets('failed first review offers withdrawal immediately', (
    tester,
  ) async {
    final server = serverWith([copyJson('one', state: 'published')]);
    await openReview(tester, server);
    await judge(tester, 'Failed', pages: false);
    await record(tester);
    expect(find.text('Apps show no Quran copies.'), findsOneWidget);
    await yes(tester);
    await press(tester, 'Yes, withdraw a wrong copy');
    await press(tester, 'Fix coming');
    await press(tester, 'Continue');
    await yes(tester);
    expect(server.sent('POST', '/withdraw').single, {
      'revision': 4,
      'confirm_id': 'one',
      'replaced_by': null,
      'replacement_coming': true,
    });
  });

  testWidgets('fix an earlier withdrawal without losing the failed review', (
    tester,
  ) async {
    final server = serverWith([
      copyJson('one', state: 'published'),
      old('earlier', 'one'),
    ]);
    await openReview(tester, server);
    await judge(tester, 'Failed', pages: false, note: 'Page 4');
    await record(tester);
    await press(tester, 'Update replacement for earlier');
    await confirmStep(tester, 'Update replacement');
    await yes(tester);
    await press(tester, 'Back');
    expect(server.sent('POST', '/review'), isEmpty);
    expect(typed(tester, 'note'), 'Page 4');
    expect(server.copies['earlier']!['replacement_coming'], false);
    await record(tester);
    expect(find.textContaining('Affected copies'), findsNothing);
    await yes(tester);
    expect(server.copies['one']!['state'], 'hidden');
  });

  for (final state in ['withdrawn', 'hidden']) {
    testWidgets('move a $state import changes position alone', (tester) async {
      final server = serverWith([one(state)]);
      await start(tester, server, 'Move');
      await type(tester, 'position', '1001');
      await press(tester, 'Continue');
      expect(find.textContaining('Enter a whole number'), findsOneWidget);
      expect(server.saved, isEmpty);
      await type(tester, 'position', '1000');
      await press(tester, 'Continue');
      expect(find.text("Everyone's order changes."), findsNothing);
      await yes(tester);
      expect(server.copies['one']!['position'], 1000);
      expect(server.copies['one']!['state'], state);
    });
  }

  for (final (state, action) in [
    ('checked', 'Delete'),
    ('published', 'Hide'),
    ('published', 'Move'),
  ]) {
    testWidgets('$action stops if the copy changes during confirmation', (
      tester,
    ) async {
      final server = serverWith([one(state)]);
      await start(tester, server, action);
      await confirmStep(tester, action);
      server.copies['one']!['name'] = 'Different record with same revision';
      await yes(tester);
      expect(find.textContaining('changed or was removed'), findsOneWidget);
      expect(
        server.routes.where((r) => r.contains(path) && !r.startsWith('GET')),
        isEmpty,
      );
    });
  }

  testWidgets('lost withdrawal answer is checked without repeating it', (
    tester,
  ) async {
    final server = serverWith([one('published')])
      ..lost.add('POST $path/withdraw');
    await start(tester, server, withdraw);
    await confirmStep(tester, withdraw);
    await yes(tester);
    expect(server.sent('POST', '/withdraw'), hasLength(1));
    expect(find.textContaining('Withdrawn. Version'), findsOneWidget);
  });

  testWidgets('a new withdrawal during Hide needs fresh consent', (
    tester,
  ) async {
    final server = serverWith([one('published')]);
    await start(tester, server, 'Hide');
    server.hold([old('affected', 'one')]);
    await yes(tester);
    expect(server.sent('POST', '/hide'), isEmpty);
    await press(tester, 'Try again');
    expect(find.text('Update replacement for affected'), findsOneWidget);
    await press(tester, 'Cancel');
    expect(server.copies['one']!['state'], 'published');
  });

  testWidgets('a competing change at publish cannot use the old review', (
    tester,
  ) async {
    final server = serverWith([one('checked')]);
    server.answers['POST $path/publish'] = () {
      server.hold([one('draft')..['revision'] = 4]);
      return reply(409, {'detail': 'Old revision'});
    };
    await start(tester, server, 'Publish');
    await yes(tester);
    expect(find.textContaining('changed or was removed'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    await press(tester, 'Back');
    expect(find.text('Publish'), findsNothing);
    expect(count(server, 'POST $path/publish'), 1);
  });

  testWidgets('wrong environment after confirmation blocks withdrawal', (
    tester,
  ) async {
    final server = serverWith([one('hidden')]);
    await start(tester, server, withdraw);
    await confirmStep(tester, withdraw);
    server.environment = 'production';
    await yes(tester);
    expect(find.textContaining('Wrong server'), findsOneWidget);
    expect(server.sent('POST', '/withdraw'), isEmpty);
  });

  testWidgets('lost review followed by deletion does not claim no save', (
    tester,
  ) async {
    final server = serverWith([one('checked')]);
    server.answers[review('one')] = () {
      server.copies.clear();
      throw StateError('lost');
    };
    await openReview(tester, server);
    await judge(tester, 'Failed', pages: false);
    await record(tester);
    await yes(tester);
    expect(find.textContaining('It may have saved'), findsOneWidget);
    expect(find.textContaining('Nothing was recorded'), findsNothing);
  });

  testWidgets('401 keeps the typed position through sign-in', (tester) async {
    final server = serverWith([one('published')]);
    await start(tester, server, 'Move');
    await type(tester, 'position', '9');
    server.endSessions();
    await press(tester, 'Continue');
    await signIn(tester);
    expect(typed(tester, 'position'), '9');
    expect(server.saved, isEmpty);
  });
}
