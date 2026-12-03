import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

const _background = Color(0xff121510);
const _panel = Color(0xff20251c);
const _border = Color(0xff343c2f);
const _accent = Color(0xffd8efab);
const _ink = Color(0xff242e18);
const _text = Color(0xfff1f4e9);
const _muted = Color(0xffaab3a0);
const _historyKey = 'vani.recents.v1';

void main() => runApp(const VaniApp());

class VaniApp extends StatelessWidget {
  const VaniApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Vani',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: const ColorScheme.dark(
          primary: _accent,
          onPrimary: _ink,
          surface: _background,
          onSurface: _text,
        ),
        scaffoldBackgroundColor: _background,
      ),
      home: const Dialer(),
    );
  }
}

enum _Tab { keypad, recents, contacts }

enum _ContactsStatus {
  idle,
  loading,
  granted,
  denied,
  blocked,
  restricted,
  error,
}

class _DialEntry {
  const _DialEntry(this.number, {this.name, this.date});

  final String number;
  final String? name;
  final DateTime? date;

  factory _DialEntry.fromJson(Map<String, dynamic> json) => _DialEntry(
    json['number'] as String,
    name: json['name'] as String?,
    date: DateTime.fromMillisecondsSinceEpoch(json['date'] as int),
  );

  Map<String, Object?> toJson() => {
    'number': number,
    'name': name,
    'date': date?.millisecondsSinceEpoch,
  };
}

String _normalize(String number) => number.replaceAll(RegExp(r'[\s().-]'), '');

class Dialer extends StatefulWidget {
  const Dialer({super.key});

  @override
  State<Dialer> createState() => _DialerState();
}

class _DialerState extends State<Dialer> {
  final _number = TextEditingController();
  final _search = TextEditingController();
  final _preferences = SharedPreferencesAsync();
  List<_DialEntry> _recents = [];
  List<_DialEntry> _contacts = [];
  _Tab _tab = _Tab.keypad;
  _ContactsStatus _contactsStatus = _ContactsStatus.idle;
  bool _historyReady = false;
  bool _calling = false;
  String? _notice;
  static const _keys = [
    ('1', ''),
    ('2', 'ABC'),
    ('3', 'DEF'),
    ('4', 'GHI'),
    ('5', 'JKL'),
    ('6', 'MNO'),
    ('7', 'PQRS'),
    ('8', 'TUV'),
    ('9', 'WXYZ'),
    ('*', ''),
    ('0', '+'),
    ('#', ''),
  ];

  bool get _supportsContacts =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    unawaited(_restoreHistory());
  }

  @override
  void dispose() {
    _number.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _restoreHistory() async {
    try {
      final saved = await _preferences.getString(_historyKey);
      if (!mounted || saved == null) return;
      final entries = jsonDecode(saved) as List<dynamic>;
      _recents = entries
          .cast<Map<String, dynamic>>()
          .map(_DialEntry.fromJson)
          .toList();
    } on Object {
      if (mounted) _notice = 'Recent calls could not be loaded.';
    } finally {
      if (mounted) setState(() => _historyReady = true);
    }
  }

  Future<void> _call() async {
    if (_calling || !_historyReady) return;
    final dialed = _normalize(_number.text);
    if (!RegExp(r'^\+?[0-9*#]*[0-9][0-9*#]*$').hasMatch(dialed)) {
      setState(() => _notice = 'Enter a valid phone number.');
      return;
    }

    setState(() {
      _notice = null;
      _calling = true;
    });
    try {
      final accepted = await launchUrl(
        Uri(scheme: 'tel', path: dialed),
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
      if (!mounted) return;
      if (!accepted) {
        setState(() => _notice = 'Could not open calling on this device.');
        return;
      }
      final match = _contacts
          .where((entry) => _normalize(entry.number) == dialed)
          .firstOrNull;
      final entry = _DialEntry(dialed, name: match?.name, date: DateTime.now());
      setState(() => _recents = [entry, ..._recents.take(49)]);
      try {
        await _preferences.setString(_historyKey, jsonEncode(_recents));
      } on Object {
        if (mounted) {
          setState(
            () => _notice = 'This number could not be saved to recents.',
          );
        }
      }
    } on PlatformException {
      if (mounted) {
        setState(() => _notice = 'Could not open calling on this device.');
      }
    } finally {
      if (mounted) setState(() => _calling = false);
    }
  }

  Future<void> _loadContacts() async {
    if (_contactsStatus == _ContactsStatus.loading) return;
    setState(() => _contactsStatus = _ContactsStatus.loading);
    try {
      final permission = await FlutterContacts.permissions.request(
        PermissionType.read,
      );
      if (!mounted) return;
      if (permission != PermissionStatus.granted &&
          permission != PermissionStatus.limited) {
        setState(() {
          _contacts = [];
          _contactsStatus = switch (permission) {
            PermissionStatus.permanentlyDenied => _ContactsStatus.blocked,
            PermissionStatus.restricted => _ContactsStatus.restricted,
            _ => _ContactsStatus.denied,
          };
        });
        return;
      }
      final contacts = await FlutterContacts.getAll(
        properties: {ContactProperty.phone},
      );
      contacts.sort(
        (a, b) => (a.displayName ?? '').toLowerCase().compareTo(
          (b.displayName ?? '').toLowerCase(),
        ),
      );
      if (!mounted) return;
      setState(() {
        _contacts = [
          for (final contact in contacts)
            for (final phone in contact.phones)
              if (phone.number.isNotEmpty)
                _DialEntry(phone.number, name: contact.displayName),
        ];
        _contactsStatus = _ContactsStatus.granted;
      });
    } on Object {
      if (mounted) setState(() => _contactsStatus = _ContactsStatus.error);
    }
  }

  void _setNumber(String value) {
    _number.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    setState(() => _notice = null);
  }

  void _addKey(String key) {
    if (_number.text.length < 40) _setNumber(_number.text + key);
  }

  void _selectEntry(_DialEntry entry) {
    _setNumber(entry.number);
    setState(() => _tab = _Tab.keypad);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 450),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Column(
                children: [
                  const _Brand(),
                  Expanded(
                    child: switch (_tab) {
                      _Tab.keypad => _keypad(),
                      _Tab.recents => _recentPage(),
                      _Tab.contacts => _contactsPage(),
                    },
                  ),
                  const Divider(height: 1, color: _border),
                  NavigationBar(
                    backgroundColor: _background,
                    indicatorColor: _panel,
                    selectedIndex: _tab.index,
                    onDestinationSelected: (index) {
                      FocusScope.of(context).unfocus();
                      setState(() => _tab = _Tab.values[index]);
                    },
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.dialpad),
                        label: 'Keypad',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.schedule),
                        label: 'Recents',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.people_outline),
                        label: 'Contacts',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _keypad() {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 16),
              TextField(
                controller: _number,
                keyboardType: kIsWeb ? TextInputType.phone : TextInputType.none,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 30),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9+*#().\s-]')),
                  LengthLimitingTextInputFormatter(40),
                ],
                decoration: const InputDecoration(
                  hintText: 'Enter a number',
                  hintStyle: TextStyle(color: _muted),
                  border: InputBorder.none,
                ),
                onChanged: (_) => setState(() => _notice = null),
                onSubmitted: (_) {
                  if (_number.text.isNotEmpty) unawaited(_call());
                },
              ),
              if (_notice case final notice?) ...[
                Semantics(
                  liveRegion: true,
                  child: Text(notice, textAlign: TextAlign.center),
                ),
              ],
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: 3,
                mainAxisExtent: 62,
                mainAxisSpacing: 9,
                crossAxisSpacing: 9,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (final (digit, letters) in _keys)
                    _DialKey(
                      digit: digit,
                      letters: letters,
                      onTap: () => _addKey(digit),
                      onLongPress: digit == '0' ? () => _addKey('+') : null,
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const SizedBox(width: 60),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed:
                          _number.text.isEmpty || !_historyReady || _calling
                          ? null
                          : _call,
                      icon: const Icon(Icons.call),
                      label: const Text('Call'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 52),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 48,
                    child: IconButton(
                      tooltip: 'Delete digit',
                      onPressed: _number.text.isEmpty
                          ? null
                          : () => _setNumber(
                              _number.text.substring(
                                0,
                                _number.text.length - 1,
                              ),
                            ),
                      icon: GestureDetector(
                        onLongPress: _number.text.isEmpty
                            ? null
                            : () => _setNumber(''),
                        child: const Icon(Icons.backspace_outlined),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _recentPage() => _page(
    'Recents',
    _recents.isEmpty
        ? _empty(
            Icons.schedule,
            _historyReady ? 'No recent numbers' : 'Loading recents…',
            _historyReady
                ? 'Numbers opened for calling in Vani appear here.'
                : null,
          )
        : _entries(_recents, Icons.north_east),
  );

  Widget _contactsPage() {
    if (!_supportsContacts) {
      return _page(
        'Contacts',
        _empty(
          Icons.people_outline,
          'Contacts are available on mobile',
          'Open Vani on Android or iOS to access device contacts.',
        ),
      );
    }
    if (_contactsStatus != _ContactsStatus.granted) {
      final (title, description) = switch (_contactsStatus) {
        _ContactsStatus.loading => ('Loading contacts…', null),
        _ContactsStatus.denied => (
          'Contact access is off',
          'Allow read access to find and dial saved numbers.',
        ),
        _ContactsStatus.blocked => (
          'Contact access is off',
          'Allow access in your device settings, then try again.',
        ),
        _ContactsStatus.restricted => (
          'Contact access is restricted',
          'Your device restricts access to contacts.',
        ),
        _ContactsStatus.error => ('Could not load contacts', null),
        _ => (
          'Connect your contacts',
          'Allow read access to find and dial saved numbers.',
        ),
      };
      return _page(
        'Contacts',
        Column(
          children: [
            _empty(Icons.people_outline, title, description),
            if (_contactsStatus != _ContactsStatus.loading &&
                _contactsStatus != _ContactsStatus.restricted)
              FilledButton(
                onPressed: _loadContacts,
                child: Text(
                  _contactsStatus == _ContactsStatus.idle
                      ? 'Allow access'
                      : 'Try again',
                ),
              ),
            if (_contactsStatus == _ContactsStatus.blocked)
              TextButton(
                onPressed: () async {
                  try {
                    await FlutterContacts.permissions.openSettings();
                  } on PlatformException {
                    if (mounted) {
                      setState(() => _contactsStatus = _ContactsStatus.error);
                    }
                  }
                },
                child: const Text('Open settings'),
              ),
          ],
        ),
      );
    }
    final query = _search.text.trim().toLowerCase();
    final results = _contacts
        .where(
          (entry) =>
              entry.number.contains(query) ||
              (entry.name?.toLowerCase().contains(query) ?? false),
        )
        .toList();
    return _page(
      'Contacts',
      Column(
        children: [
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Search contacts',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: results.isEmpty
                ? _empty(
                    Icons.people_outline,
                    query.isEmpty
                        ? 'No contacts with numbers'
                        : 'No matching contacts',
                    null,
                  )
                : _entries(results, Icons.person_outline),
          ),
        ],
      ),
    );
  }

  Widget _page(String title, Widget content) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 22),
      Semantics(
        header: true,
        child: Text(
          title,
          style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
        ),
      ),
      const SizedBox(height: 16),
      Expanded(child: content),
    ],
  );

  Widget _entries(
    List<_DialEntry> entries,
    IconData icon,
  ) => ListView.separated(
    itemCount: entries.length,
    separatorBuilder: (_, _) => const Divider(height: 1, color: _border),
    itemBuilder: (context, index) {
      final entry = entries[index];
      final date = entry.date;
      final localizations = MaterialLocalizations.of(context);
      final details = [
        if (entry.name?.isNotEmpty ?? false) entry.number,
        if (date != null)
          '${localizations.formatShortDate(date)} · ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(date))}',
      ];
      return ListTile(
        leading: _EntryIcon(icon),
        title: Text(
          (entry.name?.isNotEmpty ?? false) ? entry.name! : entry.number,
        ),
        subtitle: details.isEmpty ? null : Text(details.join('\n')),
        trailing: const Icon(Icons.chevron_right, color: _muted),
        onTap: () => _selectEntry(entry),
      );
    },
  );

  Widget _empty(IconData icon, String title, String? description) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _EntryIcon(icon),
        const SizedBox(height: 10),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        if (description != null) ...[
          const SizedBox(height: 8),
          Text(
            description,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted),
          ),
        ],
      ],
    ),
  );
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 17),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: _border)),
    ),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: _accent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.call, size: 19, color: _ink),
        ),
        const SizedBox(width: 12),
        const Text(
          'Vani',
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
        ),
      ],
    ),
  );
}

class _EntryIcon extends StatelessWidget {
  const _EntryIcon(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: _panel,
      borderRadius: BorderRadius.circular(15),
    ),
    child: SizedBox(width: 44, height: 44, child: Icon(icon, color: _accent)),
  );
}

class _DialKey extends StatelessWidget {
  const _DialKey({
    required this.digit,
    required this.letters,
    required this.onTap,
    this.onLongPress,
  });

  final String digit;
  final String letters;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(19);
    return Semantics(
      button: true,
      label: digit,
      hint: onLongPress == null ? null : 'Hold to enter plus',
      child: Material(
        color: _panel,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: _border),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          onLongPress: onLongPress,
          child: ExcludeSemantics(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(digit, style: const TextStyle(fontSize: 27, height: 1.1)),
                Text(
                  letters,
                  style: const TextStyle(
                    fontSize: 9,
                    color: _muted,
                    letterSpacing: 2,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
