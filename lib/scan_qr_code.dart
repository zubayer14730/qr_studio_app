import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_code_scanner_generet/history_page.dart';
import 'package:url_launcher/url_launcher.dart';

class ScanQrCode extends StatefulWidget {
  const ScanQrCode({super.key});

  @override
  State<ScanQrCode> createState() => _ScanQrCodeState();
}

class _ScanQrCodeState extends State<ScanQrCode> {
  static const Color _amber = Color(0xFFF59E0B);
  static const Color _teal = Color(0xFF2DD4BF);
  static const Color _navy = Color(0xFF0B1021);

  String qrResult = 'Scanned data will appear here';
  bool hasScannedData = false;
  _ParsedContact? _parsedContact;
  _ParsedWifi? _parsedWifi;
  bool _showWifiPassword = true;

  void _showMessage(String message, {bool isError = false}) {
    final Color accentColor = isError ? _amber : _teal;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF16213E),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: accentColor.withValues(alpha: 0.65),
              width: 1.2,
            ),
          ),
          content: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isError
                    ? Icons.error_outline_rounded
                    : Icons.check_circle_rounded,
                color: accentColor,
                size: 20,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }

  void _applyScanResult(String value) {
    final _ParsedContact? contact = _ParsedContact.tryParse(value);
    final _ParsedWifi? wifi =
    contact == null ? _ParsedWifi.tryParse(value) : null;

    setState(() {
      qrResult = value;
      hasScannedData = true;
      _parsedContact = contact;
      _parsedWifi = wifi;
      _showWifiPassword = true;
    });
  }

  String _normalizeUrl(String text) {
    final String trimmed = text.trim();
    return trimmed.contains('://') ? trimmed : 'https://$trimmed';
  }

  bool _isValidUrl(String text) {
    final Uri? uri = Uri.tryParse(text.trim());
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty &&
        uri.host.contains('.') &&
        !uri.host.startsWith('.') &&
        !uri.host.endsWith('.');
  }

  Future<void> _launchExternalUri(Uri uri, String errorMessage) async {
    try {
      final bool launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        _showMessage(errorMessage, isError: true);
      }
    } catch (_) {
      if (!mounted) return;
      _showMessage(errorMessage, isError: true);
    }
  }

  Future<void> _openUrl(String url) async {
    final String normalized = _normalizeUrl(url);
    if (!_isValidUrl(normalized)) {
      _showMessage('Invalid URL', isError: true);
      return;
    }
    final Uri? uri = Uri.tryParse(normalized);
    if (uri == null) {
      _showMessage('Invalid URL', isError: true);
      return;
    }
    await _launchExternalUri(uri, 'Could not open the link');
  }

  Future<void> _callPhone(String phone) async {
    final String cleaned = phone.replaceAll(RegExp(r'[^0-9+*#]'), '');
    if (cleaned.isEmpty) {
      _showMessage('Invalid phone number', isError: true);
      return;
    }
    await _launchExternalUri(
      Uri(scheme: 'tel', path: cleaned),
      'Could not open phone dialer',
    );
  }

  Future<void> _sendEmail(String email) async {
    final String trimmed = email.trim();
    if (trimmed.isEmpty) {
      _showMessage('Invalid email address', isError: true);
      return;
    }
    await _launchExternalUri(
      Uri(scheme: 'mailto', path: trimmed),
      'Could not open email app',
    );
  }

  Future<void> _copyText(String text, {String message = 'Copied'}) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    _showMessage(message);
  }

  Future<void> scanQr() async {
    try {
      final qrCode = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (context) => const _CameraScannerScreen(),
        ),
      );
      if (!mounted) return;
      if (qrCode != null && qrCode.isNotEmpty) {
        _applyScanResult(qrCode);
        await HistoryService.addHistory(qrCode, 'Scanned');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        qrResult = 'Failed to scan QR code';
        hasScannedData = false;
        _parsedContact = null;
        _parsedWifi = null;
      });
    }
  }

  Future<void> _scanFromGallery() async {
    MobileScannerController? controller;
    try {
      final XFile? image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
      );
      if (image == null) return;

      controller = MobileScannerController();
      final BarcodeCapture? capture = await controller.analyzeImage(image.path);

      if (!mounted) return;
      if (capture != null && capture.barcodes.isNotEmpty) {
        final value = capture.barcodes.first.rawValue;
        if (value != null && value.isNotEmpty) {
          _applyScanResult(value);
          await HistoryService.addHistory(value, 'Scanned');
          if (!mounted) return;
          _showMessage('Scanned from gallery');
          return;
        }
      }
      _showMessage('No QR code found in this image', isError: true);
    } catch (_) {
      if (!mounted) return;
      _showMessage('Failed to scan image', isError: true);
    } finally {
      await controller?.dispose();
    }
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
    required Color accentColor,
    required List<Widget> actions,
    bool showDivider = true,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9.5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.34),
                  ),
                ),
                child: Icon(icon, color: accentColor, size: 16.5),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 9.5,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      softWrap: true,
                      style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.32,
                        fontWeight: FontWeight.w500,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              if (actions.isNotEmpty) ...[
                const SizedBox(width: 4),
                Row(mainAxisSize: MainAxisSize.min, children: actions),
              ],
            ],
          ),
        ),
        if (showDivider)
          const Divider(
            height: 1,
            thickness: 1,
            indent: 12,
            endIndent: 12,
            color: Color(0x18FFFFFF),
          ),
      ],
    );
  }

  Widget _buildRowActionIcon({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback onPressed,
    bool tinted = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: tinted ? color.withValues(alpha: 0.14) : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(9),
            splashColor: color.withValues(alpha: 0.2),
            child: Container(
              width: 30,
              height: 30,
              decoration: tinted
                  ? BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: color.withValues(alpha: 0.34),
                ),
              )
                  : null,
              child: Icon(icon, size: tinted ? 16 : 16.5, color: color),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContactCard(_ParsedContact contact) {
    final List<Widget> rows = [];

    void addRow({
      required IconData icon,
      required String label,
      required String value,
      required Color accentColor,
      required List<Widget> actions,
    }) {
      rows.add(
        _buildInfoRow(
          icon: icon,
          label: label,
          value: value,
          accentColor: accentColor,
          actions: actions,
          showDivider: false,
        ),
      );
    }

    // 1. Full Name (matches Generate QR form order)
    if (contact.name.isNotEmpty) {
      addRow(
        icon: Icons.person_outline_rounded,
        label: 'Full Name',
        value: contact.name,
        accentColor: _teal,
        actions: [
          _buildRowActionIcon(
            icon: Icons.copy_rounded,
            color: const Color(0xFF94A3B8),
            tooltip: 'Copy Name',
            onPressed: () => _copyText(contact.name, message: 'Name copied'),
          ),
        ],
      );
    }

    // 2. Phone Number
    for (final String phone in contact.phones) {
      addRow(
        icon: Icons.phone_outlined,
        label: 'Phone',
        value: phone,
        accentColor: _teal,
        actions: [
          _buildRowActionIcon(
            icon: Icons.call_rounded,
            color: _teal,
            tooltip: 'Call',
            tinted: true,
            onPressed: () => _callPhone(phone),
          ),
          _buildRowActionIcon(
            icon: Icons.copy_rounded,
            color: const Color(0xFF94A3B8),
            tooltip: 'Copy Phone',
            onPressed: () => _copyText(phone, message: 'Phone copied'),
          ),
        ],
      );
    }

    // 3. Email Address
    for (final String email in contact.emails) {
      addRow(
        icon: Icons.email_outlined,
        label: 'Email',
        value: email,
        accentColor: _teal,
        actions: [
          _buildRowActionIcon(
            icon: Icons.mail_outline_rounded,
            color: _teal,
            tooltip: 'Send Email',
            tinted: true,
            onPressed: () => _sendEmail(email),
          ),
          _buildRowActionIcon(
            icon: Icons.copy_rounded,
            color: const Color(0xFF94A3B8),
            tooltip: 'Copy Email',
            onPressed: () => _copyText(email, message: 'Email copied'),
          ),
        ],
      );
    }

    // 4. Company
    if (contact.organization.isNotEmpty) {
      addRow(
        icon: Icons.business_outlined,
        label: 'Company',
        value: contact.organization,
        accentColor: _amber,
        actions: [
          _buildRowActionIcon(
            icon: Icons.copy_rounded,
            color: const Color(0xFF94A3B8),
            tooltip: 'Copy Company',
            onPressed: () =>
                _copyText(contact.organization, message: 'Company copied'),
          ),
        ],
      );
    }

    // 5. Job Title
    if (contact.title.isNotEmpty) {
      addRow(
        icon: Icons.badge_outlined,
        label: 'Job Title',
        value: contact.title,
        accentColor: _amber,
        actions: [
          _buildRowActionIcon(
            icon: Icons.copy_rounded,
            color: const Color(0xFF94A3B8),
            tooltip: 'Copy Title',
            onPressed: () => _copyText(contact.title, message: 'Title copied'),
          ),
        ],
      );
    }

    // 6. Website
    for (final String url in contact.websites) {
      final bool canOpen = _isValidUrl(_normalizeUrl(url));
      addRow(
        icon: Icons.language_rounded,
        label: 'Website',
        value: url,
        accentColor: _amber,
        actions: [
          if (canOpen)
            _buildRowActionIcon(
              icon: Icons.open_in_new_rounded,
              color: _teal,
              tooltip: 'Open Website',
              tinted: true,
              onPressed: () => _openUrl(url),
            ),
          _buildRowActionIcon(
            icon: Icons.copy_rounded,
            color: const Color(0xFF94A3B8),
            tooltip: 'Copy Website',
            onPressed: () => _copyText(url, message: 'Website copied'),
          ),
        ],
      );
    }

    // 7. Address
    for (final String address in contact.addresses) {
      addRow(
        icon: Icons.location_on_outlined,
        label: 'Address',
        value: address,
        accentColor: _amber,
        actions: [
          _buildRowActionIcon(
            icon: Icons.copy_rounded,
            color: const Color(0xFF94A3B8),
            tooltip: 'Copy Address',
            onPressed: () => _copyText(address, message: 'Address copied'),
          ),
        ],
      );
    }

    // 8. Note (if present in external vCards)
    if (contact.note.isNotEmpty) {
      addRow(
        icon: Icons.notes_rounded,
        label: 'Note',
        value: contact.note,
        accentColor: _teal,
        actions: [
          _buildRowActionIcon(
            icon: Icons.copy_rounded,
            color: const Color(0xFF94A3B8),
            tooltip: 'Copy Note',
            onPressed: () => _copyText(contact.note, message: 'Note copied'),
          ),
        ],
      );
    }

    final List<Widget> dividedRows = [];
    for (int i = 0; i < rows.length; i++) {
      dividedRows.add(rows[i]);
      if (i < rows.length - 1) {
        dividedRows.add(
          const Divider(
            height: 1,
            thickness: 1,
            indent: 12,
            endIndent: 12,
            color: Color(0x18FFFFFF),
          ),
        );
      }
    }

    final String displayName =
    contact.name.isNotEmpty ? contact.name : 'Contact';
    final String initial = contact.name.isNotEmpty
        ? String.fromCharCode(contact.name.runes.first).toUpperCase()
        : '';

    final bool hasPhone = contact.phones.isNotEmpty;
    final bool hasEmail = contact.emails.isNotEmpty;

    return Column(
      children: [
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                _teal.withValues(alpha: 0.22),
                _teal.withValues(alpha: 0.08),
              ],
            ),
            border: Border.all(
              color: _teal.withValues(alpha: 0.55),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: _teal.withValues(alpha: 0.16),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Center(
            child: initial.isNotEmpty
                ? Text(
              initial,
              style: const TextStyle(
                fontFamily: 'SpaceGrotesk',
                fontSize: 23,
                fontWeight: FontWeight.w700,
                color: _teal,
              ),
            )
                : const Icon(Icons.person_rounded, color: _teal, size: 28),
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: _teal.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _teal.withValues(alpha: 0.35)),
          ),
          child: const Text(
            'CONTACT CARD',
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.0,
              color: _teal,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          displayName,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'SpaceGrotesk',
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            color: Colors.white,
          ),
        ),
        if (dividedRows.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: const Color(0x660B1021),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0x26FFFFFF)),
            ),
            child: Column(children: dividedRows),
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _copyText(
                  contact.toReadableText(),
                  message: 'Contact details copied',
                ),
                icon: const Icon(Icons.copy_rounded, size: 17),
                label: const Text(
                  'Copy All',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _teal,
                  side: BorderSide(color: _teal.withValues(alpha: 0.65)),
                  padding: const EdgeInsets.symmetric(vertical: 11.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            if (hasPhone || hasEmail) ...[
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    if (hasPhone) {
                      _callPhone(contact.phones.first);
                    } else {
                      _sendEmail(contact.emails.first);
                    }
                  },
                  icon: Icon(
                    hasPhone ? Icons.call_rounded : Icons.mail_outline_rounded,
                    size: 18,
                  ),
                  label: Text(
                    hasPhone ? 'Call' : 'Email',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _teal,
                    foregroundColor: _navy,
                    padding: const EdgeInsets.symmetric(vertical: 11.5),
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
    );
  }

  Widget _buildWifiCard(_ParsedWifi wifi) {
    final List<Widget> rows = [
      _buildInfoRow(
        icon: Icons.wifi_rounded,
        label: 'Network (SSID)',
        value: wifi.ssid,
        accentColor: _teal,
        actions: [
          _buildRowActionIcon(
            icon: Icons.copy_rounded,
            color: const Color(0xFF94A3B8),
            tooltip: 'Copy Network Name',
            onPressed: () => _copyText(wifi.ssid, message: 'Network copied'),
          ),
        ],
        showDivider: true,
      ),
      _buildInfoRow(
        icon: Icons.shield_outlined,
        label: 'Security',
        value: wifi.securityLabel,
        accentColor: _amber,
        actions: const [],
        showDivider: wifi.password.isNotEmpty || wifi.hidden,
      ),
      if (wifi.password.isNotEmpty)
        _buildInfoRow(
          icon: Icons.lock_outline_rounded,
          label: 'Password',
          value: _showWifiPassword ? wifi.password : '••••••••',
          accentColor: _teal,
          actions: [
            _buildRowActionIcon(
              icon: _showWifiPassword
                  ? Icons.visibility_off_rounded
                  : Icons.visibility_rounded,
              color: const Color(0xFF94A3B8),
              tooltip: _showWifiPassword ? 'Hide Password' : 'Show Password',
              onPressed: () {
                setState(() => _showWifiPassword = !_showWifiPassword);
              },
            ),
            _buildRowActionIcon(
              icon: Icons.copy_rounded,
              color: _teal,
              tooltip: 'Copy Password',
              tinted: true,
              onPressed: () =>
                  _copyText(wifi.password, message: 'Password copied'),
            ),
          ],
          showDivider: wifi.hidden,
        ),
      if (wifi.hidden)
        _buildInfoRow(
          icon: Icons.visibility_off_outlined,
          label: 'Hidden Network',
          value: 'Yes',
          accentColor: _amber,
          actions: const [],
          showDivider: false,
        ),
    ];

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _teal.withValues(alpha: 0.12),
            shape: BoxShape.circle,
            border: Border.all(color: _teal.withValues(alpha: 0.38)),
          ),
          child: const Icon(Icons.wifi_rounded, color: _teal, size: 32),
        ),
        const SizedBox(height: 12),
        const Text(
          'Wi-Fi Network',
          style: TextStyle(
            fontFamily: 'SpaceGrotesk',
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0x660B1021),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0x26FFFFFF)),
          ),
          child: Column(children: rows),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _copyText(
                  wifi.toReadableText(),
                  message: 'Wi-Fi details copied',
                ),
                icon: const Icon(Icons.copy_rounded, size: 17),
                label: const Text(
                  'Copy Details',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _teal,
                  side: BorderSide(color: _teal.withValues(alpha: 0.65)),
                  padding: const EdgeInsets.symmetric(vertical: 11.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            if (wifi.password.isNotEmpty) ...[
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () =>
                      _copyText(wifi.password, message: 'Password copied'),
                  icon: const Icon(Icons.key_rounded, size: 18),
                  label: const Text(
                    'Copy Pass',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _teal,
                    foregroundColor: _navy,
                    padding: const EdgeInsets.symmetric(vertical: 11.5),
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
    );
  }

  Widget _buildPlainResultCard(bool isLink) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _teal.withValues(alpha: 0.12),
            shape: BoxShape.circle,
            border: Border.all(
              color: _teal.withValues(alpha: 0.38),
            ),
          ),
          child: const Icon(
            Icons.qr_code_scanner_rounded,
            color: _teal,
            size: 34,
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Scanned Result',
          style: TextStyle(
            fontSize: 13,
            color: Color(0xFF94A3B8),
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0x660B1021),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: const Color(0x26FFFFFF),
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 160),
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: SizedBox(
                width: double.infinity,
                child: SelectableText(
                  qrResult,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: hasScannedData ? 14 : 15,
                    height: 1.45,
                    color: hasScannedData
                        ? Colors.white
                        : const Color(0xFF94A3B8),
                    fontWeight:
                    hasScannedData ? FontWeight.w500 : FontWeight.normal,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (hasScannedData) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () =>
                      _copyText(qrResult, message: 'Copied to clipboard'),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text(
                    'Copy',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _teal,
                    side: BorderSide(color: _teal.withValues(alpha: 0.65)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              if (isLink) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _openUrl(qrResult),
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text(
                      'Open Link',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _teal,
                      foregroundColor: _navy,
                      padding: const EdgeInsets.symmetric(vertical: 12),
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
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isLink = hasScannedData &&
        _parsedContact == null &&
        _parsedWifi == null &&
        _isValidUrl(qrResult);

    Widget resultCardContent;
    if (_parsedContact != null) {
      resultCardContent = _buildContactCard(_parsedContact!);
    } else if (_parsedWifi != null) {
      resultCardContent = _buildWifiCard(_parsedWifi!);
    } else {
      resultCardContent = _buildPlainResultCard(isLink);
    }

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text(
          'Smart QR Scanner',
          style: TextStyle(
            fontFamily: 'SpaceGrotesk',
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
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
            top: -90,
            left: -70,
            child: IgnorePointer(
              child: Container(
                width: 300,
                height: 300,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Color(0x2E2DD4BF),
                      Color(0x002DD4BF),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0x21FFFFFF),
                            Color(0x0DFFFFFF),
                          ],
                        ),
                        border: Border.all(color: const Color(0x2EFFFFFF)),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x4D000000),
                            blurRadius: 14,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: resultCardContent,
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: scanQr,
                        icon: const Icon(Icons.camera_alt_rounded, size: 22),
                        label: const Text(
                          'Scan with Camera',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _amber,
                          foregroundColor: _navy,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          elevation: 8,
                          shadowColor: const Color(0x55F59E0B),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _scanFromGallery,
                        icon: const Icon(Icons.photo_library_rounded, size: 20),
                        label: const Text(
                          'Scan from Gallery',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor: const Color(0x14FFFFFF),
                          side: const BorderSide(color: Color(0x33FFFFFF)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

List<String> _splitUnescaped(String input, String delimiter) {
  final List<String> parts = [];
  final StringBuffer current = StringBuffer();
  bool escaped = false;

  for (int i = 0; i < input.length; i++) {
    final String ch = input[i];
    if (escaped) {
      current.write('\\');
      current.write(ch);
      escaped = false;
    } else if (ch == '\\') {
      escaped = true;
    } else if (ch == delimiter) {
      parts.add(current.toString());
      current.clear();
    } else {
      current.write(ch);
    }
  }
  if (escaped) {
    current.write('\\');
  }
  parts.add(current.toString());
  return parts;
}

String _unescapeVCard(String input) {
  final StringBuffer out = StringBuffer();
  bool escaped = false;
  for (int i = 0; i < input.length; i++) {
    final String ch = input[i];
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
  if (escaped) {
    out.write('\\');
  }
  return out.toString().trim();
}

String _unescapeWifi(String input) {
  final StringBuffer out = StringBuffer();
  bool escaped = false;
  for (int i = 0; i < input.length; i++) {
    final String ch = input[i];
    if (escaped) {
      out.write(ch);
      escaped = false;
    } else if (ch == '\\') {
      escaped = true;
    } else {
      out.write(ch);
    }
  }
  if (escaped) {
    out.write('\\');
  }
  return out.toString();
}

class _ParsedContact {
  final String name;
  final String organization;
  final String title;
  final List<String> phones;
  final List<String> emails;
  final List<String> websites;
  final List<String> addresses;
  final String note;

  const _ParsedContact({
    required this.name,
    required this.organization,
    required this.title,
    required this.phones,
    required this.emails,
    required this.websites,
    required this.addresses,
    required this.note,
  });

  static _ParsedContact? tryParse(String raw) {
    final String normalized =
    raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
    if (!normalized.toUpperCase().startsWith('BEGIN:VCARD')) {
      return null;
    }

    // RFC line unfolding support for external vCards
    final List<String> lines = [];
    for (final String rawLine in normalized.split('\n')) {
      if ((rawLine.startsWith(' ') || rawLine.startsWith('\t')) &&
          lines.isNotEmpty) {
        lines[lines.length - 1] =
            lines[lines.length - 1] + rawLine.substring(1);
      } else {
        lines.add(rawLine);
      }
    }

    String fullName = '';
    List<String> nParts = [];
    String organization = '';
    String title = '';
    final List<String> phones = [];
    final List<String> emails = [];
    final List<String> websites = [];
    final List<String> addresses = [];
    String note = '';

    for (final String line in lines) {
      final String upper = line.trim().toUpperCase();
      if (upper.isEmpty ||
          upper == 'BEGIN:VCARD' ||
          upper == 'END:VCARD' ||
          upper.startsWith('VERSION:')) {
        continue;
      }

      final int colonIdx = line.indexOf(':');
      if (colonIdx <= 0) continue;

      String key = line.substring(0, colonIdx).trim().toUpperCase();
      final String rawValue = line.substring(colonIdx + 1);

      final int semiIdx = key.indexOf(';');
      if (semiIdx != -1) {
        key = key.substring(0, semiIdx);
      }
      final int dotIdx = key.indexOf('.');
      if (dotIdx != -1) {
        key = key.substring(dotIdx + 1);
      }

      switch (key) {
        case 'FN':
          final String val = _unescapeVCard(rawValue);
          if (val.isNotEmpty) fullName = val;
          break;
        case 'N':
          nParts =
              _splitUnescaped(rawValue, ';').map(_unescapeVCard).toList();
          break;
        case 'ORG':
          final String val = _splitUnescaped(rawValue, ';')
              .map(_unescapeVCard)
              .where((p) => p.isNotEmpty)
              .join(', ');
          if (val.isNotEmpty) organization = val;
          break;
        case 'TITLE':
          final String val = _unescapeVCard(rawValue);
          if (val.isNotEmpty) title = val;
          break;
        case 'TEL':
          final String val = _unescapeVCard(rawValue);
          if (val.isNotEmpty && !phones.contains(val)) phones.add(val);
          break;
        case 'EMAIL':
          final String val = _unescapeVCard(rawValue);
          if (val.isNotEmpty && !emails.contains(val)) emails.add(val);
          break;
        case 'URL':
          final String val = _unescapeVCard(rawValue);
          if (val.isNotEmpty && !websites.contains(val)) websites.add(val);
          break;
        case 'ADR':
          final String val = _splitUnescaped(rawValue, ';')
              .map(_unescapeVCard)
              .where((p) => p.isNotEmpty)
              .join(', ');
          if (val.isNotEmpty && !addresses.contains(val)) addresses.add(val);
          break;
        case 'NOTE':
          final String val = _unescapeVCard(rawValue);
          if (val.isNotEmpty) note = val;
          break;
      }
    }

    String resolvedName = fullName;
    if (resolvedName.isEmpty && nParts.isNotEmpty) {
      final List<String> ordered = [
        if (nParts.length > 3 && nParts[3].isNotEmpty) nParts[3],
        if (nParts.length > 1 && nParts[1].isNotEmpty) nParts[1],
        if (nParts.length > 2 && nParts[2].isNotEmpty) nParts[2],
        if (nParts[0].isNotEmpty) nParts[0],
        if (nParts.length > 4 && nParts[4].isNotEmpty) nParts[4],
      ];
      resolvedName = ordered.join(' ').trim();
    }

    final bool hasAnyData = resolvedName.isNotEmpty ||
        organization.isNotEmpty ||
        title.isNotEmpty ||
        phones.isNotEmpty ||
        emails.isNotEmpty ||
        websites.isNotEmpty ||
        addresses.isNotEmpty ||
        note.isNotEmpty;

    if (!hasAnyData) return null;

    return _ParsedContact(
      name: resolvedName,
      organization: organization,
      title: title,
      phones: phones,
      emails: emails,
      websites: websites,
      addresses: addresses,
      note: note,
    );
  }

  String toReadableText() {
    final List<String> out = [];
    if (name.isNotEmpty) out.add('Name: $name');
    for (final String p in phones) {
      out.add('Phone: $p');
    }
    for (final String e in emails) {
      out.add('Email: $e');
    }
    if (organization.isNotEmpty) out.add('Company: $organization');
    if (title.isNotEmpty) out.add('Title: $title');
    for (final String w in websites) {
      out.add('Website: $w');
    }
    for (final String a in addresses) {
      out.add('Address: $a');
    }
    if (note.isNotEmpty) out.add('Note: $note');
    return out.join('\n');
  }
}

class _ParsedWifi {
  final String ssid;
  final String security;
  final String password;
  final bool hidden;

  const _ParsedWifi({
    required this.ssid,
    required this.security,
    required this.password,
    required this.hidden,
  });

  String get securityLabel {
    switch (security.trim().toUpperCase()) {
      case 'WPA':
      case 'WPA2':
      case 'WPA/WPA2':
        return 'WPA / WPA2';
      case 'WEP':
        return 'WEP';
      case 'NOPASS':
      case '':
        return 'Open (No Password)';
      default:
        return security;
    }
  }

  static _ParsedWifi? tryParse(String raw) {
    final String trimmed = raw.trim();
    if (!trimmed.toUpperCase().startsWith('WIFI:')) return null;

    final String body = trimmed.substring(5);
    String ssid = '';
    String security = 'nopass';
    String password = '';
    bool hidden = false;

    for (final String token in _splitUnescaped(body, ';')) {
      final int colonIdx = token.indexOf(':');
      if (colonIdx <= 0) continue;

      final String key = token.substring(0, colonIdx).trim().toUpperCase();
      final String value = _unescapeWifi(token.substring(colonIdx + 1));

      switch (key) {
        case 'S':
          ssid = value;
          break;
        case 'T':
          security = value.trim().isEmpty ? 'nopass' : value.trim();
          break;
        case 'P':
          password = value;
          break;
        case 'H':
          hidden = value.trim().toLowerCase() == 'true';
          break;
      }
    }

    if (ssid.trim().isEmpty) return null;

    return _ParsedWifi(
      ssid: ssid,
      security: security,
      password: password,
      hidden: hidden,
    );
  }

  String toReadableText() {
    final List<String> out = [
      'Network: $ssid',
      'Security: $securityLabel',
      if (password.isNotEmpty) 'Password: $password',
      if (hidden) 'Hidden Network: Yes',
    ];
    return out.join('\n');
  }
}

class _CameraScannerScreen extends StatefulWidget {
  const _CameraScannerScreen();

  @override
  State<_CameraScannerScreen> createState() => _CameraScannerScreenState();
}

class _CameraScannerScreenState extends State<_CameraScannerScreen>
    with SingleTickerProviderStateMixin {
  final MobileScannerController _scannerController = MobileScannerController();
  late final AnimationController _animationController;
  bool _isScanned = false;
  bool _isTorchOn = false;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _animationController.dispose();
    _scannerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const double scanBoxSize = 260;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          MobileScanner(
            controller: _scannerController,
            onDetect: (capture) {
              if (_isScanned) return;
              final barcodes = capture.barcodes;
              if (barcodes.isNotEmpty) {
                final rawValue = barcodes.first.rawValue;
                if (rawValue != null && rawValue.isNotEmpty) {
                  _isScanned = true;
                  Navigator.pop(context, rawValue);
                }
              }
            },
          ),
          CustomPaint(
            size: Size.infinite,
            painter: _ScannerOverlayPainter(scanBoxSize: scanBoxSize),
          ),
          Center(
            child: SizedBox(
              width: scanBoxSize,
              height: scanBoxSize,
              child: AnimatedBuilder(
                animation: _animationController,
                builder: (context, child) {
                  return Stack(
                    children: [
                      Positioned(
                        top: _animationController.value * (scanBoxSize - 4),
                        left: 8,
                        right: 8,
                        child: Container(
                          height: 3,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            gradient: const LinearGradient(
                              colors: [
                                Colors.transparent,
                                Color(0xFF2DD4BF),
                                Colors.transparent,
                              ],
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x992DD4BF),
                                blurRadius: 10,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_ios_new_rounded),
                    color: Colors.white,
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0x66000000),
                    ),
                  ),
                  const Text(
                    'Scan QR Code',
                    style: TextStyle(
                      fontFamily: 'SpaceGrotesk',
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Row(
                    children: [
                      IconButton(
                        onPressed: () async {
                          await _scannerController.toggleTorch();
                          if (!mounted) return;
                          setState(() => _isTorchOn = !_isTorchOn);
                        },
                        icon: Icon(
                          _isTorchOn
                              ? Icons.flash_on_rounded
                              : Icons.flash_off_rounded,
                        ),
                        color: _isTorchOn
                            ? const Color(0xFFF59E0B)
                            : Colors.white,
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0x66000000),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        onPressed: () => _scannerController.switchCamera(),
                        icon: const Icon(Icons.cameraswitch_rounded),
                        color: Colors.white,
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0x66000000),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: 48,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0x990B1021),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0x33FFFFFF)),
                ),
                child: const Text(
                  'Align the QR code inside the frame',
                  style: TextStyle(color: Colors.white, fontSize: 13.5),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScannerOverlayPainter extends CustomPainter {
  final double scanBoxSize;

  _ScannerOverlayPainter({required this.scanBoxSize});

  @override
  void paint(Canvas canvas, Size size) {
    final outerPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final scanRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: scanBoxSize,
      height: scanBoxSize,
    );
    final innerPath = Path()
      ..addRRect(RRect.fromRectAndRadius(scanRect, const Radius.circular(20)));

    final dimPaint = Paint()..color = const Color(0x99000000);
    canvas.drawPath(
      Path.combine(PathOperation.difference, outerPath, innerPath),
      dimPaint,
    );

    final cornerPaint = Paint()
      ..color = const Color(0xFF2DD4BF)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const double len = 28;
    const double r = 16;

    // Top-Left
    canvas.drawPath(
      Path()
        ..moveTo(scanRect.left, scanRect.top + len)
        ..lineTo(scanRect.left, scanRect.top + r)
        ..arcToPoint(
          Offset(scanRect.left + r, scanRect.top),
          radius: const Radius.circular(r),
        )
        ..lineTo(scanRect.left + len, scanRect.top),
      cornerPaint,
    );

    // Top-Right
    canvas.drawPath(
      Path()
        ..moveTo(scanRect.right - len, scanRect.top)
        ..lineTo(scanRect.right - r, scanRect.top)
        ..arcToPoint(
          Offset(scanRect.right, scanRect.top + r),
          radius: const Radius.circular(r),
        )
        ..lineTo(scanRect.right, scanRect.top + len),
      cornerPaint,
    );

    // Bottom-Left
    canvas.drawPath(
      Path()
        ..moveTo(scanRect.left, scanRect.bottom - len)
        ..lineTo(scanRect.left, scanRect.bottom - r)
        ..arcToPoint(
          Offset(scanRect.left + r, scanRect.bottom),
          radius: const Radius.circular(r),
          clockwise: false,
        )
        ..lineTo(scanRect.left + len, scanRect.bottom),
      cornerPaint,
    );

    // Bottom-Right
    canvas.drawPath(
      Path()
        ..moveTo(scanRect.right - len, scanRect.bottom)
        ..lineTo(scanRect.right - r, scanRect.bottom)
        ..arcToPoint(
          Offset(scanRect.right, scanRect.bottom - r),
          radius: const Radius.circular(r),
          clockwise: false,
        )
        ..lineTo(scanRect.right, scanRect.bottom - len),
      cornerPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}