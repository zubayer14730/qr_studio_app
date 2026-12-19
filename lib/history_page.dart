import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

enum _HistoryFilter { all, scanned, generated }

enum _QrContentKind { text, url, wifi, contact }

class HistoryEntry {
  final String id;
  final String data;
  final String type; // 'Scanned' or 'Generated'
  final DateTime timestamp;

  const HistoryEntry({
    required this.id,
    required this.data,
    required this.type,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'data': data,
    'type': type,
    'timestamp': timestamp.toIso8601String(),
  };

  factory HistoryEntry.fromJson(Map<String, dynamic> json) {
    final String data = (json['data'] ?? '').toString();
    final String type = (json['type'] ?? 'Scanned').toString();
    final DateTime timestamp =
        DateTime.tryParse((json['timestamp'] ?? '').toString()) ??
            DateTime.now();
    final String id = (json['id'] ??
        '${timestamp.microsecondsSinceEpoch}_${data.hashCode}')
        .toString();

    return HistoryEntry(
      id: id,
      data: data,
      type: type,
      timestamp: timestamp,
    );
  }
}

class HistoryService {
  static const String _storageKey = 'qr_studio_history_v1';
  static const int _maxItems = 100;

  static Future<List<HistoryEntry>> loadHistory() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return [];

      final dynamic decoded = jsonDecode(raw);
      if (decoded is! List) return [];

      final List<HistoryEntry> entries = [];
      for (final dynamic item in decoded) {
        if (item is Map<String, dynamic>) {
          entries.add(HistoryEntry.fromJson(item));
        } else if (item is Map) {
          entries.add(
            HistoryEntry.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
      return entries;
    } catch (_) {
      return [];
    }
  }

  static Future<void> _saveEntries(List<HistoryEntry> entries) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String encoded = jsonEncode(entries.map((e) => e.toJson()).toList());
    await prefs.setString(_storageKey, encoded);
  }

  static Future<void> addHistory(String data, String type) async {
    final String trimmed = data.trim();
    if (trimmed.isEmpty) return;

    final List<HistoryEntry> entries = await loadHistory();
    final DateTime now = DateTime.now();

    if (entries.isNotEmpty &&
        entries.first.data == trimmed &&
        entries.first.type == type) {
      entries[0] = HistoryEntry(
        id: entries.first.id,
        data: trimmed,
        type: type,
        timestamp: now,
      );
      await _saveEntries(entries);
      return;
    }

    entries.insert(
      0,
      HistoryEntry(
        id: '${now.microsecondsSinceEpoch}_${trimmed.hashCode}',
        data: trimmed,
        type: type,
        timestamp: now,
      ),
    );

    if (entries.length > _maxItems) {
      entries.removeRange(_maxItems, entries.length);
    }

    await _saveEntries(entries);
  }

  static Future<void> deleteById(String id) async {
    final List<HistoryEntry> entries = await loadHistory();
    entries.removeWhere((entry) => entry.id == id);
    await _saveEntries(entries);
  }

  static Future<void> clearAll() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
  }
}

class _ParsedQrData {
  final _QrContentKind kind;
  final String title;
  final String subtitle;
  final Map<String, String> fields;

  const _ParsedQrData({
    required this.kind,
    required this.title,
    required this.subtitle,
    this.fields = const {},
  });
}

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  static const Color _amber = Color(0xFFF59E0B);
  static const Color _teal = Color(0xFF2DD4BF);
  static const Color _navy = Color(0xFF0B1021);

  List<HistoryEntry> _entries = [];
  bool _isLoading = true;
  _HistoryFilter _filter = _HistoryFilter.all;

  @override
  void initState() {
    super.initState();
    _loadEntries();
  }

  Future<void> _loadEntries() async {
    final List<HistoryEntry> items = await HistoryService.loadHistory();
    if (!mounted) return;
    setState(() {
      _entries = items;
      _isLoading = false;
    });
  }

  List<HistoryEntry> get _filteredEntries {
    switch (_filter) {
      case _HistoryFilter.all:
        return _entries;
      case _HistoryFilter.scanned:
        return _entries
            .where((e) => e.type.toLowerCase() == 'scanned')
            .toList();
      case _HistoryFilter.generated:
        return _entries
            .where((e) => e.type.toLowerCase() == 'generated')
            .toList();
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF1E293B),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _deleteEntry(HistoryEntry entry) async {
    HapticFeedback.selectionClick();
    await HistoryService.deleteById(entry.id);
    if (!mounted) return;
    setState(() {
      _entries.removeWhere((item) => item.id == entry.id);
    });
    _showMessage('Item removed from history.');
  }

  Future<void> _confirmClearAll() async {
    if (_entries.isEmpty) return;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF131C38),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0x2EFFFFFF)),
        ),
        title: const Text(
          'Clear All History?',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'This will permanently remove all saved scanned and generated QR entries.',
          style: TextStyle(color: Color(0xFFCBD5E1), height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Color(0xFF94A3B8)),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await HistoryService.clearAll();
    if (!mounted) return;
    setState(() => _entries.clear());
    _showMessage('History cleared.');
  }

  Future<void> _openUrl(String rawUrl) async {
    final String trimmed = rawUrl.trim();
    final String normalized =
    trimmed.contains('://') ? trimmed : 'https://$trimmed';
    final Uri? uri = Uri.tryParse(normalized);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      _showMessage('Invalid URL.');
      return;
    }
    try {
      final bool launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        _showMessage('Could not open the link.');
      }
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not open the link.');
    }
  }

  Map<String, String> _parseWifiFields(String raw) {
    final String content = raw.trim().substring(5); // strip 'WIFI:'
    final Map<String, String> fields = {};
    final StringBuffer keyBuf = StringBuffer();
    final StringBuffer valBuf = StringBuffer();
    bool readingKey = true;
    bool escaped = false;

    for (int i = 0; i < content.length; i++) {
      final String ch = content[i];
      if (escaped) {
        if (readingKey) {
          keyBuf.write(ch);
        } else {
          valBuf.write(ch);
        }
        escaped = false;
      } else if (ch == '\\') {
        escaped = true;
      } else if (ch == ':' && readingKey) {
        readingKey = false;
      } else if (ch == ';') {
        final String key = keyBuf.toString().trim().toUpperCase();
        if (key.isNotEmpty) {
          fields[key] = valBuf.toString();
        }
        keyBuf.clear();
        valBuf.clear();
        readingKey = true;
      } else {
        if (readingKey) {
          keyBuf.write(ch);
        } else {
          valBuf.write(ch);
        }
      }
    }

    if (!readingKey && keyBuf.isNotEmpty) {
      fields[keyBuf.toString().trim().toUpperCase()] = valBuf.toString();
    }
    return fields;
  }

  String _unescapeVCard(String value) {
    final StringBuffer out = StringBuffer();
    bool escaped = false;

    for (int i = 0; i < value.length; i++) {
      final String ch = value[i];
      if (escaped) {
        if (ch == 'n' || ch == 'N') {
          out.write('\n');
        } else {
          out.write(ch);
        }
        escaped = false;
      } else if (ch == '\\') {
        escaped = true;
      } else {
        out.write(ch);
      }
    }
    return out.toString();
  }

  String _formatVCardAddress(String rawValue) {
    final List<String> parts = [];
    final StringBuffer current = StringBuffer();
    bool escaped = false;

    for (int i = 0; i < rawValue.length; i++) {
      final String ch = rawValue[i];
      if (escaped) {
        current.write(ch == 'n' || ch == 'N' ? ' ' : ch);
        escaped = false;
      } else if (ch == '\\') {
        escaped = true;
      } else if (ch == ';') {
        final String piece = current.toString().trim();
        if (piece.isNotEmpty) parts.add(piece);
        current.clear();
      } else {
        current.write(ch);
      }
    }
    final String last = current.toString().trim();
    if (last.isNotEmpty) parts.add(last);
    return parts.join(', ');
  }

  Map<String, String> _parseVCardFields(String raw) {
    final Map<String, String> fields = {};
    final List<String> lines = raw.split(RegExp(r'\r?\n'));

    for (final String line in lines) {
      final int colonIndex = line.indexOf(':');
      if (colonIndex <= 0) continue;

      final String header = line.substring(0, colonIndex).trim();
      final String rawVal = line.substring(colonIndex + 1).trim();
      if (rawVal.isEmpty) continue;

      final String key = header.split(';').first.trim().toUpperCase();
      switch (key) {
        case 'FN':
          fields['name'] = _unescapeVCard(rawVal);
          break;
        case 'N':
          if (!fields.containsKey('name')) {
            final List<String> nameParts =
            rawVal.split(';').map(_unescapeVCard).toList();
            final String lastName = nameParts.isNotEmpty ? nameParts[0] : '';
            final String firstName = nameParts.length > 1 ? nameParts[1] : '';
            final String full = '$firstName $lastName'.trim();
            if (full.isNotEmpty) fields['name'] = full;
          }
          break;
        case 'TEL':
          fields.putIfAbsent('phone', () => _unescapeVCard(rawVal));
          break;
        case 'EMAIL':
          fields.putIfAbsent('email', () => _unescapeVCard(rawVal));
          break;
        case 'ORG':
          fields.putIfAbsent('company', () => _unescapeVCard(rawVal));
          break;
        case 'TITLE':
          fields.putIfAbsent('title', () => _unescapeVCard(rawVal));
          break;
        case 'URL':
          fields.putIfAbsent('website', () => _unescapeVCard(rawVal));
          break;
        case 'ADR':
          final String addr = _formatVCardAddress(rawVal);
          if (addr.isNotEmpty) fields.putIfAbsent('address', () => addr);
          break;
      }
    }
    return fields;
  }

  _ParsedQrData _parseQrData(String raw) {
    final String trimmed = raw.trim();
    final String upper = trimmed.toUpperCase();

    if (upper.startsWith('WIFI:')) {
      final Map<String, String> wifi = _parseWifiFields(trimmed);
      final String ssid = (wifi['S'] ?? '').trim();
      final String secRaw = (wifi['T'] ?? 'WPA').trim();
      final String pass = wifi['P'] ?? '';
      final bool isHidden = (wifi['H'] ?? '').toLowerCase() == 'true';

      final String secLabel = secRaw.toLowerCase() == 'nopass'
          ? 'Open Network'
          : (secRaw.toUpperCase() == 'WEP' ? 'WEP' : 'WPA / WPA2');
      final String subtitle = pass.isNotEmpty
          ? '$secLabel • Password hidden'
          : (isHidden ? '$secLabel • Hidden' : secLabel);

      return _ParsedQrData(
        kind: _QrContentKind.wifi,
        title: ssid.isNotEmpty ? ssid : 'Wi-Fi Network',
        subtitle: subtitle,
        fields: {
          'ssid': ssid,
          'security': secLabel,
          'password': pass,
          'hidden': isHidden ? 'Yes' : 'No',
        },
      );
    }

    if (upper.startsWith('BEGIN:VCARD')) {
      final Map<String, String> contact = _parseVCardFields(trimmed);
      final String title = contact['name'] ??
          contact['phone'] ??
          contact['email'] ??
          'Contact Card';
      final List<String> previewParts = [
        if ((contact['phone'] ?? '').isNotEmpty) contact['phone']!,
        if ((contact['email'] ?? '').isNotEmpty) contact['email']!,
        if ((contact['company'] ?? '').isNotEmpty) contact['company']!,
      ];

      return _ParsedQrData(
        kind: _QrContentKind.contact,
        title: title,
        subtitle: previewParts.isNotEmpty
            ? previewParts.take(2).join(' • ')
            : 'vCard contact details',
        fields: contact,
      );
    }

    final Uri? uri = Uri.tryParse(trimmed);
    if (uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty) {
      return _ParsedQrData(
        kind: _QrContentKind.url,
        title: uri.host,
        subtitle: trimmed,
      );
    }

    return _ParsedQrData(
      kind: _QrContentKind.text,
      title: trimmed.replaceAll(RegExp(r'\s+'), ' '),
      subtitle: 'Text content',
    );
  }

  String _formatTimestamp(DateTime dt) {
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    final DateTime target = DateTime(dt.year, dt.month, dt.day);
    final int dayDiff = today.difference(target).inDays;

    final int hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final String minute = dt.minute.toString().padLeft(2, '0');
    final String period = dt.hour >= 12 ? 'PM' : 'AM';
    final String timeStr = '$hour12:$minute $period';

    if (dayDiff == 0) return 'Today • $timeStr';
    if (dayDiff == 1) return 'Yesterday • $timeStr';

    const List<String> months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year} • $timeStr';
  }

  String _kindLabel(_QrContentKind kind) {
    switch (kind) {
      case _QrContentKind.wifi:
        return 'Wi-Fi';
      case _QrContentKind.contact:
        return 'Contact';
      case _QrContentKind.url:
        return 'Link';
      case _QrContentKind.text:
        return 'Text';
    }
  }

  IconData _kindIcon(_QrContentKind kind) {
    switch (kind) {
      case _QrContentKind.wifi:
        return Icons.wifi_rounded;
      case _QrContentKind.contact:
        return Icons.contact_page_rounded;
      case _QrContentKind.url:
        return Icons.link_rounded;
      case _QrContentKind.text:
        return Icons.notes_rounded;
    }
  }

  Color _kindColor(_QrContentKind kind) {
    switch (kind) {
      case _QrContentKind.wifi:
      case _QrContentKind.url:
        return _teal;
      case _QrContentKind.contact:
        return _amber;
      case _QrContentKind.text:
        return const Color(0xFF94A3B8);
    }
  }

  Future<void> _showEntryDetails(HistoryEntry entry) async {
    final _ParsedQrData parsed = _parseQrData(entry.data);
    final Color accent = _kindColor(parsed.kind);
    bool showPassword = false;
    String? copiedKey;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            Future<void> copyValue(String key, String value) async {
              await Clipboard.setData(ClipboardData(text: value));
              HapticFeedback.selectionClick();
              if (!sheetContext.mounted) return;
              setSheetState(() => copiedKey = key);
              Future.delayed(const Duration(seconds: 2), () {
                if (sheetContext.mounted && copiedKey == key) {
                  setSheetState(() => copiedKey = null);
                }
              });
            }

            Widget buildFieldRow({
              required String keyId,
              required String label,
              required String value,
              bool isSecret = false,
              Widget? trailingExtra,
            }) {
              final bool isCopied = copiedKey == keyId;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0x660B1021),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0x26FFFFFF)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF94A3B8),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            isSecret && !showPassword ? '••••••••••' : value,
                            style: const TextStyle(
                              fontSize: 14.5,
                              color: Colors.white,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (trailingExtra != null) trailingExtra,
                    IconButton(
                      onPressed: () => copyValue(keyId, value),
                      tooltip: 'Copy $label',
                      icon: Icon(
                        isCopied ? Icons.check_rounded : Icons.copy_rounded,
                        size: 18,
                        color: isCopied ? _teal : const Color(0xFFCBD5E1),
                      ),
                    ),
                  ],
                ),
              );
            }

            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.78,
              ),
              padding: EdgeInsets.fromLTRB(
                20,
                12,
                20,
                20 + MediaQuery.of(context).viewPadding.bottom,
              ),
              decoration: const BoxDecoration(
                color: Color(0xFF131C38),
                borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                border: Border(top: BorderSide(color: Color(0x2EFFFFFF))),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 18),
                        decoration: BoxDecoration(
                          color: const Color(0x40FFFFFF),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Icon(
                            _kindIcon(parsed.kind),
                            color: accent,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                parsed.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${_kindLabel(parsed.kind)} • ${entry.type} • ${_formatTimestamp(entry.timestamp)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF94A3B8),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    if (parsed.kind == _QrContentKind.wifi) ...[
                      if ((parsed.fields['ssid'] ?? '').isNotEmpty)
                        buildFieldRow(
                          keyId: 'ssid',
                          label: 'Network Name (SSID)',
                          value: parsed.fields['ssid']!,
                        ),
                      buildFieldRow(
                        keyId: 'security',
                        label: 'Security',
                        value: parsed.fields['security'] ?? 'WPA / WPA2',
                      ),
                      if ((parsed.fields['password'] ?? '').isNotEmpty)
                        buildFieldRow(
                          keyId: 'password',
                          label: 'Password',
                          value: parsed.fields['password']!,
                          isSecret: true,
                          trailingExtra: IconButton(
                            onPressed: () {
                              setSheetState(
                                    () => showPassword = !showPassword,
                              );
                            },
                            tooltip: showPassword
                                ? 'Hide Password'
                                : 'Show Password',
                            icon: Icon(
                              showPassword
                                  ? Icons.visibility_off_rounded
                                  : Icons.visibility_rounded,
                              size: 19,
                              color: _teal,
                            ),
                          ),
                        ),
                      if (parsed.fields['hidden'] == 'Yes')
                        buildFieldRow(
                          keyId: 'hidden',
                          label: 'Hidden Network',
                          value: 'Yes',
                        ),
                    ] else if (parsed.kind == _QrContentKind.contact) ...[
                      if ((parsed.fields['name'] ?? '').isNotEmpty)
                        buildFieldRow(
                          keyId: 'name',
                          label: 'Full Name',
                          value: parsed.fields['name']!,
                        ),
                      if ((parsed.fields['phone'] ?? '').isNotEmpty)
                        buildFieldRow(
                          keyId: 'phone',
                          label: 'Phone',
                          value: parsed.fields['phone']!,
                        ),
                      if ((parsed.fields['email'] ?? '').isNotEmpty)
                        buildFieldRow(
                          keyId: 'email',
                          label: 'Email',
                          value: parsed.fields['email']!,
                        ),
                      if ((parsed.fields['company'] ?? '').isNotEmpty)
                        buildFieldRow(
                          keyId: 'company',
                          label: 'Company',
                          value: parsed.fields['company']!,
                        ),
                      if ((parsed.fields['title'] ?? '').isNotEmpty)
                        buildFieldRow(
                          keyId: 'title',
                          label: 'Job Title',
                          value: parsed.fields['title']!,
                        ),
                      if ((parsed.fields['website'] ?? '').isNotEmpty)
                        buildFieldRow(
                          keyId: 'website',
                          label: 'Website',
                          value: parsed.fields['website']!,
                          trailingExtra: IconButton(
                            onPressed: () =>
                                _openUrl(parsed.fields['website']!),
                            tooltip: 'Open Website',
                            icon: const Icon(
                              Icons.open_in_new_rounded,
                              size: 18,
                              color: _teal,
                            ),
                          ),
                        ),
                      if ((parsed.fields['address'] ?? '').isNotEmpty)
                        buildFieldRow(
                          keyId: 'address',
                          label: 'Address',
                          value: parsed.fields['address']!,
                        ),
                    ] else ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0x660B1021),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0x26FFFFFF)),
                        ),
                        child: SelectableText(
                          entry.data,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => copyValue('raw', entry.data),
                            icon: Icon(
                              copiedKey == 'raw'
                                  ? Icons.check_rounded
                                  : Icons.copy_rounded,
                              size: 18,
                            ),
                            label: Text(
                              copiedKey == 'raw'
                                  ? 'Copied!'
                                  : (parsed.kind == _QrContentKind.contact
                                  ? 'Copy vCard'
                                  : 'Copy Raw Data'),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _teal,
                              side: BorderSide(
                                color: _teal.withValues(alpha: 0.6),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                        if (parsed.kind == _QrContentKind.url) ...[
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => _openUrl(entry.data),
                              icon: const Icon(
                                Icons.open_in_new_rounded,
                                size: 18,
                              ),
                              label: const Text(
                                'Open Link',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _amber,
                                foregroundColor: _navy,
                                padding:
                                const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildFilterChip(String label, _HistoryFilter value) {
    final bool isSelected = _filter == value;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (!isSelected) {
            HapticFeedback.selectionClick();
            setState(() => _filter = value);
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? _amber : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isSelected ? _navy : const Color(0xFFCBD5E1),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHistoryCard(HistoryEntry entry) {
    final _ParsedQrData parsed = _parseQrData(entry.data);
    final Color kindColor = _kindColor(parsed.kind);
    final bool isScanned = entry.type.toLowerCase() == 'scanned';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x26FFFFFF)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showEntryDetails(entry),
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: kindColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: kindColor.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Icon(
                    _kindIcon(parsed.kind),
                    color: kindColor,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: (isScanned ? _teal : _amber)
                                  .withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              isScanned ? 'Scanned' : 'Generated',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: isScanned ? _teal : _amber,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _kindLabel(parsed.kind),
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF94A3B8),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        parsed.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        parsed.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.2,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _formatTimestamp(entry.timestamp),
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => _deleteEntry(entry),
                  tooltip: 'Delete',
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Color(0xFF94A3B8),
                    size: 20,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final String title = switch (_filter) {
      _HistoryFilter.all => 'No History Yet',
      _HistoryFilter.scanned => 'No Scanned QR Codes',
      _HistoryFilter.generated => 'No Generated QR Codes',
    };
    final String subtitle = switch (_filter) {
      _HistoryFilter.all =>
      'Scanned and saved QR codes will appear neatly here.',
      _HistoryFilter.scanned =>
      'Use the camera or gallery scanner to build your scan log.',
      _HistoryFilter.generated =>
      'Save or share a QR code from the Generator to store it here.',
    };

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0x14FFFFFF),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0x26FFFFFF)),
              ),
              child: const Icon(
                Icons.history_rounded,
                size: 40,
                color: Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                color: Color(0xFF94A3B8),
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<HistoryEntry> visibleEntries = _filteredEntries;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text(
          'History',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          if (_entries.isNotEmpty)
            IconButton(
              onPressed: _confirmClearAll,
              tooltip: 'Clear All',
              icon: const Icon(
                Icons.delete_sweep_rounded,
                color: Color(0xFFCBD5E1),
              ),
            ),
        ],
      ),
      body: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF0B1021),
                  Color(0xFF131C38),
                  Color(0xFF080C18),
                ],
              ),
            ),
          ),
          Positioned(
            top: -60,
            right: -50,
            child: Container(
              width: 220,
              height: 220,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0x1A2DD4BF),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: const Color(0x14FFFFFF),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0x26FFFFFF)),
                    ),
                    child: Row(
                      children: [
                        _buildFilterChip('All', _HistoryFilter.all),
                        _buildFilterChip('Scanned', _HistoryFilter.scanned),
                        _buildFilterChip('Generated', _HistoryFilter.generated),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: _isLoading
                        ? const Center(
                      child: CircularProgressIndicator(color: _amber),
                    )
                        : visibleEntries.isEmpty
                        ? _buildEmptyState()
                        : RefreshIndicator(
                      color: _amber,
                      backgroundColor: const Color(0xFF131C38),
                      onRefresh: _loadEntries,
                      child: ListView.builder(
                        physics:
                        const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: visibleEntries.length,
                        itemBuilder: (context, index) =>
                            _buildHistoryCard(visibleEntries[index]),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}