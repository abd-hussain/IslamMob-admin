/// Page 3 of `docs/plan.md`: the announced start of each Hijri month, as
/// `IslamMob-backend/docs/api.md` section 5 describes it.
library;

import 'dart:convert';

import 'package:flutter/material.dart';

import 'api.dart';
import 'hijri.dart';
import 'quran_parts.dart';
import 'server_check.dart';
import 'states.dart';

const _path = '/v1/admin/hijri';
const _unreadable = 'The panel cannot read the server\'s answer.';

Future<List<HijriAuthority>> _read(Api api) async =>
    hijriFromJson(await api.get('/v1/hijri'));

DateTime _now() => DateTime.now().toUtc();

class HijriPage extends StatelessWidget {
  const HijriPage(this.api, {super.key, this.today = _now});

  final Api api;

  /// The day it is, in UTC as the server counts. Tests give their own.
  final DateTime Function() today;

  @override
  Widget build(BuildContext context) {
    return LoadView<List<HijriAuthority>>(
      load: () => _read(api),
      builder: (context, loaded, _) =>
          _HijriBody(api: api, loaded: loaded, coming: comingMonth(today())),
    );
  }
}

class _HijriBody extends StatefulWidget {
  const _HijriBody({
    required this.api,
    required this.loaded,
    required this.coming,
  });

  final Api api;
  final List<HijriAuthority> loaded;
  final HijriMonth coming;

  @override
  State<_HijriBody> createState() => _HijriBodyState();
}

class _HijriBodyState extends State<_HijriBody> {
  /// What the server held when it was last read.
  late List<HijriAuthority> _all = widget.loaded;

  String? _country;
  String? _authority;
  late HijriMonth _month = widget.coming;
  final _day = TextEditingController();
  final _dayFocus = FocusNode();

  bool _busy = false;
  String? _message;
  bool _failed = false;

  /// Names typed for an authority that is not saved yet, by country.
  final _drafts = <String, ({String en, String ar})>{};

  /// The authorities whose older months are shown too.
  final _opened = <String>{};

  final _formKey = GlobalKey();
  final _messageKey = GlobalKey();

  @override
  void dispose() {
    _day.dispose();
    _dayFocus.dispose();
    super.dispose();
  }

  List<HijriAuthority> _of(String? country) => [
    for (final authority in _all)
      if (authority.country == country) authority,
  ];

  /// The authority in the form. An only one needs no choosing.
  HijriAuthority? get _chosen {
    final found = _of(_country);
    return found.where((one) => one.id == _authority).firstOrNull ??
        (found.length == 1 ? found.single : null);
  }

  /// Makes a change, and empties the day box if the country or authority it
  /// was typed for is no longer the one in the form.
  void _update(VoidCallback change) {
    final country = _country;
    final authority = _chosen?.id;
    setState(() {
      change();
      // A first choice is no change: the day was typed for nobody else.
      if ((country != null && _country != country) ||
          (authority != null && _chosen?.id != authority)) {
        _day.clear();
      }
    });
  }

  void _say(String message, {bool failed = true}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _failed = failed;
    });
    // The button pressed can be far below the message.
    _show(_messageKey);
  }

  void _show(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = key.currentContext;
      if (at != null && at.mounted) {
        Scrollable.ensureVisible(
          at,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
        Scrollable.ensureVisible(
          at,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      }
    });
  }

  void _pick(HijriAuthority authority, HijriMonth month) {
    setState(() {
      _country = authority.country;
      _authority = authority.id;
      _month = month;
      _day.text = authority.months[month.code] ?? '';
      _message = null;
    });
    _show(_formKey);
    _dayFocus.requestFocus();
  }

  Future<void> _reload() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final all = await _read(widget.api);
      if (mounted) _update(() => _all = all);
    } on ApiError catch (error) {
      _say(error.message);
    } on FormatException {
      _say(_unreadable);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveMonth() async {
    if (_busy) return;
    final country = _country;
    final authority = _chosen;
    final month = _month;
    final day = _day.text.trim();
    if (country == null) return _say('Choose a country. Nothing was sent.');
    if (authority == null) {
      return _say(
        _of(country).isEmpty
            ? 'Add an authority for ${countryName(country)} first. '
                  'Nothing was sent.'
            : 'Choose an authority. Nothing was sent.',
      );
    }
    if (parseDay(day) == null) {
      return _say(
        'Write the day as year-month-day, such as 2027-01-09. '
        'Nothing was sent.',
      );
    }
    final saved = authority.months[month.code];
    if (saved == day) {
      return _say('Nothing changed, so nothing was sent.', failed: false);
    }

    final name = countryName(country);
    final count = _of(country).length;
    await _change(
      country: country,
      lines: [
        'Authority: ${authority.nameEn}',
        if (saved == null)
          '${month.name} starts on ${dayInWords(day)}.'
        else
          '${month.name}\nSaved now: ${dayInWords(saved)}\n'
              'Change to: ${dayInWords(day)}',
        'Has this authority announced it?',
        if (count > 1)
          'People in $name who chose this authority see this date.'
        else if ((listedAuthorities[country]?.length ?? 1) > 1)
          '$name has only this authority here, so everyone in $name gets '
              'its dates without being asked.'
        else
          'Everyone in $name who reads this server sees this date.',
      ],
      yes: saved == null ? 'Yes, it is announced' : 'Yes, change it',
      method: 'PUT',
      path: '$_path/$country/${authority.id}/months/${month.code}',
      body: {'starts_on': day},
      isDone: (all) =>
          _find(all, country, authority.id)?.months[month.code] == day,
      done:
          'Saved: $name, ${authority.nameEn}, ${month.name} starts on '
          '${dayInWords(day)}.',
      // The next country must not get this date by accident.
      onDone: _day.clear,
    );
  }

  Future<void> _removeMonth(HijriAuthority authority, HijriMonth month) =>
      _change(
        country: authority.country,
        lines: [
          'Remove ${month.name}, '
              '${dayInWords(authority.months[month.code]!)}, '
              'of ${authority.nameEn}?',
          'Readers then see the calculated Umm al-Qura date for it.',
        ],
        yes: 'Remove month',
        method: 'DELETE',
        path:
            '$_path/${authority.country}/${authority.id}/months/${month.code}',
        isDone: (all) {
          final now = _find(all, authority.country, authority.id);
          return now != null && !now.months.containsKey(month.code);
        },
        done: 'Removed ${month.name} of ${authority.nameEn}.',
        // Saving the day left in the box would put the month back.
        onDone: _day.clear,
      );

  Future<void> _removeAuthority(HijriAuthority authority) {
    final name = countryName(authority.country);
    final left = [
      for (final one in _of(authority.country))
        if (one.id != authority.id) one,
    ];
    return _change(
      country: authority.country,
      lines: [
        'Remove ${authority.nameEn} from $name?',
        'Anybody who chose it loses that choice.',
        if (left.length == 1)
          '$name then has only ${left.single.nameEn}, so everyone in $name '
              'gets its dates without being asked.',
      ],
      yes: 'Remove authority',
      method: 'DELETE',
      path: '$_path/${authority.country}/${authority.id}',
      isDone: (all) => _find(all, authority.country, authority.id) == null,
      done: 'Removed ${authority.nameEn}.',
    );
  }

  /// Adds an authority to [country], or changes the names of [old].
  Future<void> _editAuthority(String country, [HijriAuthority? old]) async {
    if (_busy) return;
    final key = old == null ? country : '$country/${old.id}';
    final names = await showDialog<({String en, String ar})>(
      context: context,
      builder: (_) => _NamesDialog(
        where: whereFor(widget.api.settings, countryName(country)),
        country: country,
        old: old,
        draft: _drafts[key],
        there: _of(country),
      ),
    );
    if (names == null || !mounted) return;
    _drafts[key] = names;
    if (old != null && names.en == old.nameEn && names.ar == old.nameAr) {
      return _say('Nothing changed, so nothing was sent.', failed: false);
    }

    final id = old?.id ?? authorityId(names.en)!;
    final name = countryName(country);
    final count = _of(country).length + 1;
    final listed = listedAuthorities[country]?.length ?? 1;
    await _change(
      country: country,
      lines: [
        if (old == null)
          'Add this authority to $name?'
        else
          'Was: ${old.nameEn}\n${old.nameAr}\nChange to:',
        'English: ${names.en}\nArabic: ${names.ar}',
        if (old == null) 'ID: $id. It can never change.',
        if (old == null && count > 1)
          '$name then has $count authorities: the app asks each person to '
              'choose one.',
        if (old == null && count < listed)
          '$name needs $listed. With only one, the app shows its dates to '
              'everyone there without asking: add the other before you enter '
              'months.',
        'Apps reading this server show these names.',
      ],
      yes: old == null ? 'Add authority' : 'Change names',
      method: 'PUT',
      path: '$_path/$country/$id',
      body: {'name_ar': names.ar, 'name_en': names.en},
      isDone: (all) {
        final now = _find(all, country, id);
        return now != null &&
            now.nameEn == names.en &&
            now.nameAr == names.ar;
      },
      done: old == null ? 'Added ${names.en}.' : 'Saved the names.',
      onDone: () {
        _drafts.remove(key);
        _country = country;
        _authority = id;
      },
    );
  }

  static HijriAuthority? _find(
    List<HijriAuthority> all,
    String country,
    String id,
  ) => all
      .where((one) => one.country == country && one.id == id)
      .firstOrNull;

  /// Everything saved for one country, to see whether it changed.
  static String _stamp(List<HijriAuthority> all, String country) => jsonEncode([
    for (final one in all)
      if (one.country == country)
        [
          one.id,
          one.nameAr,
          one.nameEn,
          for (final code in one.months.keys.toList()..sort())
            [code, one.months[code]],
        ],
  ]);

  /// Asks once more, reads again and only then changes. What the server holds
  /// afterwards says whether it worked.
  Future<void> _change({
    required String country,
    required List<String> lines,
    required String yes,
    required String method,
    required String path,
    Map<String, Object?>? body,
    required bool Function(List<HijriAuthority> all) isDone,
    required String done,
    VoidCallback? onDone,
  }) async {
    if (_busy) return;
    final shown = _stamp(_all, country);
    setState(() {
      _busy = true;
      _message = null;
    });

    void succeed(List<HijriAuthority> now) {
      _update(() {
        _all = now;
        onDone?.call();
      });
      _say(done, failed: false);
    }

    try {
      final confirmed = await askToConfirm(
        context,
        where: whereFor(widget.api.settings, countryName(country)),
        lines: lines,
        yes: yes,
      );
      if (!confirmed || !mounted) return;

      // The server takes no revision here, so read again just before.
      final List<HijriAuthority> before;
      try {
        await widget.api.confirmServer();
        before = await _read(widget.api);
      } on ApiError catch (error) {
        return _say('Nothing was saved. ${error.message}');
      } on FormatException {
        return _say('Nothing was saved. $_unreadable');
      }
      // Leaving the page is not a yes: nothing is sent out of sight.
      if (!mounted) return;
      if (_stamp(before, country) != shown) {
        _update(() => _all = before);
        return _say(
          '${countryName(country)} changed meanwhile, so nothing was saved. '
          'Check what is saved, then try again.',
        );
      }

      ApiError? failure;
      try {
        await widget.api.change(method, path, body: body);
      } on ApiError catch (error) {
        failure = error;
      }

      final status = failure?.status;
      // Nothing to read with after a 401, and a server that could not be
      // confirmed was sent nothing and must not be read.
      if (failure != null &&
          (status == 401 || widget.api.server.state != ServerState.same)) {
        return _say(failure.message);
      }
      List<HijriAuthority>? after;
      try {
        after = await _read(widget.api);
      } on ApiError {
        // Said below.
      } on FormatException {
        // Said below.
      }
      if (!mounted) return;

      if (failure == null) {
        if (after == null) {
          return _say(
            'The server took the change, but the page could not read it '
            'back. Press Reload and check.',
          );
        }
        if (isDone(after)) return succeed(after);
        _update(() => _all = after!);
        return _say(
          'The server does not show this change. Check what is saved before '
          'you try again.',
        );
      }
      if (after == null) return _say(_plain(failure.message));
      // No answer, a server fault or an unreadable success.
      final mayHaveSaved = status == null || status < 300 || status >= 500;
      if (mayHaveSaved && isDone(after)) return succeed(after);
      _update(() => _all = after!);
      _say(_plain(failure.message));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The server's refusals, without its field names and month numbers.
  String _plain(String message) => message
      .replaceAll('starts_on: ', 'First day: ')
      .replaceAll('name_ar: ', 'Arabic name: ')
      .replaceAll('name_en: ', 'English name: ')
      .replaceAllMapped(
        RegExp(r'\b1[45][0-9]{2}-(0[1-9]|1[0-2])\b'),
        (code) => HijriMonth.parse(code[0]!).name,
      );

  /// The countries where [month] is not fully entered.
  List<String> _missing(HijriMonth month) => [
    for (final MapEntry(key: country, value: name) in hijriCountries.entries)
      if (_of(country).length < listedAuthorities[country]!.length ||
          _of(country).any((one) => !one.months.containsKey(month.code)))
        name,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final coming = widget.coming;
    final before = coming.plus(-1);
    final missing = _missing(coming);
    final missedBefore = _missing(before);
    final wrong = [
      for (final one in _all)
        if (leftOutCountries.containsKey(one.country)) one,
    ];
    // A double would make the app ask people to choose between the two.
    final tooMany = [
      for (final MapEntry(key: country, value: name) in hijriCountries.entries)
        if (_of(country).length > listedAuthorities[country]!.length) name,
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            const InfoNote(
              'Enter a month only after the authority has announced it. A '
              'month not entered shows the calculated Umm al-Qura date. '
              'Version 2.1.0 of the app does not read this server.',
            ),
            if (wrong.isNotEmpty)
              Text(
                'Entered but should not be: '
                '${{for (final one in wrong) countryName(one.country)}.join(', ')}'
                '. Remove it under "Saved on the server".',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            if (tooMany.isNotEmpty)
              Text(
                'More authorities than the Reviewer\'s list names, so people '
                'are asked to choose: ${tooMany.join(', ')}. Check for a '
                'double.',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            _form(theme),
            Text(
              'Coming month: ${coming.name}',
              style: theme.textTheme.titleLarge,
            ),
            Text(
              missing.isEmpty
                  ? 'All ${hijriCountries.length} countries are entered.'
                  : 'Still missing, ${missing.length} of '
                        '${hijriCountries.length}: ${missing.join(', ')}.',
              key: const Key('hijri-missing'),
            ),
            if (missedBefore.isNotEmpty)
              Text(
                'The month before, ${before.name}, is also missing for: '
                '${missedBefore.join(', ')}.',
                key: const Key('hijri-missing-before'),
              ),
            _table(theme),
            Text(
              'Not entered on purpose (decided 30 December 2026): '
              '${leftOutCountries.values.join(', ')}. Apps show the calculated '
              'date there.',
              style: theme.textTheme.bodySmall,
            ),
            const Divider(),
            Text('Saved on the server', style: theme.textTheme.titleLarge),
            if (_all.isEmpty)
              const Text(
                'Nothing entered yet. Start with "Add authority" beside a '
                'country.',
              ),
            for (final authority in _all) _saved(theme, authority),
          ],
        ),
      ),
    );
  }

  Widget _form(ThemeData theme) {
    final country = _country;
    final chosen = _chosen;
    final saved = chosen?.months[_month.code];
    final day = _day.text.trim();
    final months = {
      for (var back = 0; back < 12; back++) widget.coming.plus(-back),
      _month,
    };
    return Card(
      key: _formKey,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Text('Enter a month', style: theme.textTheme.titleLarge),
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                _Choice(
                  field: const Key('hijri-country'),
                  label: 'Country',
                  width: 260,
                  value: country,
                  items: {
                    ...hijriCountries,
                    // One the server has and the list does not.
                    if (country != null) country: countryName(country),
                  },
                  onChanged: _busy
                      ? null
                      : (value) => _update(() {
                          _country = value;
                          _authority = null;
                          _message = null;
                        }),
                ),
                _Choice(
                  field: const Key('hijri-authority'),
                  label: 'Authority',
                  width: 420,
                  value: chosen?.id,
                  items: {for (final one in _of(country)) one.id: one.nameEn},
                  onChanged: _busy || _of(country).isEmpty
                      ? null
                      : (value) => _update(() {
                          _authority = value;
                          _message = null;
                        }),
                ),
                _Choice(
                  field: const Key('hijri-month'),
                  label: 'Hijri month',
                  width: 260,
                  value: _month.code,
                  items: {
                    for (final month in months)
                      month.code: month == widget.coming
                          ? '${month.name} (coming)'
                          : month.name,
                  },
                  onChanged: _busy
                      ? null
                      : (value) => setState(() {
                          _month = HijriMonth.parse(value!);
                          _message = null;
                        }),
                ),
                SizedBox(
                  width: 420,
                  child: TextField(
                    key: const Key('hijri-day'),
                    controller: _day,
                    focusNode: _dayFocus,
                    enabled: !_busy,
                    onChanged: (_) => setState(() => _message = null),
                    onSubmitted: (_) => _saveMonth(),
                    decoration: InputDecoration(
                      labelText: '1st day of the month (Gregorian)',
                      hintText: '2027-01-09',
                      helperText: parseDay(day) == null
                          ? 'Year-month-day'
                          : dayInWords(day),
                    ),
                  ),
                ),
              ],
            ),
            if (saved != null) Text('Saved now: ${dayInWords(saved)}'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  key: const Key('hijri-save'),
                  onPressed: _busy ? null : _saveMonth,
                  child: const Text('Save month'),
                ),
                if (country != null && !leftOutCountries.containsKey(country))
                  OutlinedButton(
                    key: const Key('hijri-add-authority'),
                    onPressed: _busy ? null : () => _editAuthority(country),
                    child: Text('Add an authority to ${countryName(country)}'),
                  ),
                TextButton(
                  key: const Key('hijri-reload'),
                  onPressed: _busy ? null : _reload,
                  child: const Text('Reload'),
                ),
              ],
            ),
            if (_message case final message?)
              Text(
                message,
                key: _messageKey,
                style: TextStyle(
                  color: _failed ? theme.colorScheme.error : null,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Every country and authority, with what the coming month has.
  Widget _table(ThemeData theme) {
    final month = widget.coming;
    final missing = TextStyle(color: theme.colorScheme.error);
    DataRow row(String country, String authority, Widget day, Widget button) =>
        DataRow(
          cells: [
            DataCell(Text(countryName(country))),
            DataCell(
              SizedBox(
                width: 340,
                child: Text(
                  authority,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            DataCell(day),
            DataCell(button),
          ],
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columnSpacing: 24,
        columns: [
          const DataColumn(label: Text('Country')),
          const DataColumn(label: Text('Authority')),
          DataColumn(label: Text('${month.name} starts')),
          const DataColumn(label: Text('')),
        ],
        rows: [
          for (final country in hijriCountries.keys) ...[
            for (final one in _of(country))
              row(
                country,
                one.nameEn,
                switch (one.months[month.code]) {
                  null => Text('Missing', style: missing),
                  final day => Text(dayInWords(day)),
                },
                TextButton(
                  key: Key('hijri-enter-$country-${one.id}'),
                  onPressed: _busy ? null : () => _pick(one, month),
                  child: Text(
                    one.months.containsKey(month.code) ? 'Correct' : 'Enter',
                  ),
                ),
              ),
            if (_of(country).length < listedAuthorities[country]!.length)
              row(
                country,
                _of(country).isEmpty
                    ? 'No authority added yet'
                    : 'One more authority to add',
                Text('Missing', style: missing),
                TextButton(
                  key: Key('hijri-add-$country'),
                  onPressed: _busy ? null : () => _editAuthority(country),
                  child: const Text('Add authority'),
                ),
              ),
          ],
        ],
      ),
    );
  }

  /// One authority with its names and entered months, newest first.
  Widget _saved(ThemeData theme, HijriAuthority authority) {
    final key = '${authority.country}-${authority.id}';
    final leftOut = leftOutCountries.containsKey(authority.country);
    final codes = authority.months.keys.toList()..sort((a, b) => b.compareTo(a));
    final shown = _opened.contains(key) ? codes : codes.take(3).toList();
    return Card(
      key: Key('hijri-saved-$key'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text(
              '${countryName(authority.country)} · ${authority.nameEn}',
              style: theme.textTheme.titleMedium,
            ),
            Text(
              authority.nameAr,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.left,
            ),
            Text('ID: ${authority.id}', style: theme.textTheme.bodySmall),
            if (codes.isEmpty) const Text('No month entered.'),
            for (final code in shown)
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 440,
                    child: Text(
                      '${HijriMonth.parse(code).name}: '
                      '${dayInWords(authority.months[code]!)}',
                    ),
                  ),
                  if (!leftOut)
                    TextButton(
                      key: Key('hijri-correct-$key-$code'),
                      onPressed: _busy
                          ? null
                          : () => _pick(authority, HijriMonth.parse(code)),
                      child: const Text('Correct'),
                    ),
                  TextButton(
                    key: Key('hijri-remove-$key-$code'),
                    onPressed: _busy
                        ? null
                        : () => _removeMonth(authority, HijriMonth.parse(code)),
                    child: const Text('Remove'),
                  ),
                ],
              ),
            if (codes.length > 3)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: Key('hijri-all-$key'),
                  onPressed: () => setState(() {
                    if (!_opened.remove(key)) _opened.add(key);
                  }),
                  child: Text(
                    _opened.contains(key)
                        ? 'Show fewer'
                        : 'Show all ${codes.length} months',
                  ),
                ),
              ),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (!leftOut)
                  OutlinedButton(
                    key: Key('hijri-rename-$key'),
                    onPressed: _busy
                        ? null
                        : () => _editAuthority(authority.country, authority),
                    child: const Text('Change names'),
                  ),
                OutlinedButton(
                  key: Key('hijri-remove-authority-$key'),
                  // The server refuses one that still has months.
                  onPressed: _busy || codes.isNotEmpty
                      ? null
                      : () => _removeAuthority(authority),
                  child: const Text('Remove authority'),
                ),
                if (codes.isNotEmpty)
                  Text(
                    'Remove its months first.',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A list to choose one from, looking like the panel's text fields.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.field,
    required this.label,
    required this.width,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final Key field;
  final String label;
  final double width;
  final String? value;

  /// The words shown, by value.
  final Map<String, String> items;
  final ValueChanged<String?>? onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            key: field,
            isDense: true,
            isExpanded: true,
            value: value,
            hint: const Text('Choose'),
            disabledHint: Text(items[value] ?? 'None yet'),
            items: [
              for (final MapEntry(:key, value: words) in items.entries)
                DropdownMenuItem(
                  value: key,
                  child: Text(words, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}

/// Asks for the two names of an authority. It sends nothing itself.
class _NamesDialog extends StatefulWidget {
  const _NamesDialog({
    required this.where,
    required this.country,
    required this.old,
    required this.draft,
    required this.there,
  });

  final String where;
  final String country;
  final HijriAuthority? old;
  final ({String en, String ar})? draft;

  /// The authorities this country has already.
  final List<HijriAuthority> there;

  @override
  State<_NamesDialog> createState() => _NamesDialogState();
}

class _NamesDialogState extends State<_NamesDialog> {
  /// Every authority there but the one being renamed.
  late final _others = [
    for (final one in widget.there)
      if (one.id != widget.old?.id) one,
  ];
  late final _suggested = widget.old == null
      ? nextListed(widget.country, widget.there)
      : null;
  late final _en = TextEditingController(
    text: widget.draft?.en ?? widget.old?.nameEn ?? _suggested?.en,
  );
  late final _ar = TextEditingController(
    text: widget.draft?.ar ?? widget.old?.nameAr ?? _suggested?.ar,
  );
  String? _problem;

  @override
  void dispose() {
    _en.dispose();
    _ar.dispose();
    super.dispose();
  }

  /// Where no English name is confirmed, what is typed there stays.
  void _fill(ListedName name) => setState(() {
    if (name.en case final en?) _en.text = en;
    _ar.text = name.ar;
    _problem = null;
  });

  void _continue() {
    final en = _en.text.trim();
    final ar = _ar.text.trim();
    var problem = namesProblem(en, ar);
    if (problem == null && widget.old == null) {
      final id = authorityId(en);
      if (id == null) {
        problem = 'The English name needs at least two letters or digits.';
      } else if (widget.there.any((one) => one.id == id)) {
        // Saving it would rename the one that is there.
        problem =
            'This country already has an authority with the ID $id. Use '
            '"Change names" to correct it.';
      }
    }
    // The same one twice would make the app ask people to choose between them.
    if (problem == null &&
        _others.any((one) => one.nameEn == en || one.nameAr == ar)) {
      problem = 'This country already has an authority with this name.';
    }
    if (problem != null) return setState(() => _problem = problem);
    Navigator.of(context).pop((en: en, ar: ar));
  }

  /// One name of the Reviewer's list, with a button that types it in.
  Widget _listed(int index, ListedName name) {
    final added = isAdded(name, _others);
    return Row(
      spacing: 8,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(name.en ?? 'No official English name confirmed'),
              Text(
                name.ar,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
              ),
            ],
          ),
        ),
        TextButton(
          key: Key('authority-fill-$index'),
          onPressed: added ? null : () => _fill(name),
          child: Text(added ? 'Added' : 'Fill in'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final listed = listedAuthorities[widget.country];
    return AlertDialog(
      title: Text(widget.where),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              if (listed != null) ...[
                const Text("The Reviewer's list names:"),
                for (final (index, name) in listed.indexed)
                  _listed(index, name),
                if (listed.any((name) => name.en == null))
                  const Text(
                    'The English name is still your open decision. The ID is '
                    'made from it and never changes.',
                  ),
              ],
              if (authorityWarning(widget.country) case final warning?)
                Text(warning),
              TextField(
                key: const Key('authority-en'),
                controller: _en,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'English name'),
              ),
              TextField(
                key: const Key('authority-ar'),
                controller: _ar,
                textDirection: TextDirection.rtl,
                onSubmitted: (_) => _continue(),
                decoration: const InputDecoration(labelText: 'Arabic name'),
              ),
              if (_problem case final problem?)
                Text(
                  problem,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('authority-continue'),
          onPressed: _continue,
          child: const Text('Continue'),
        ),
      ],
    );
  }
}
