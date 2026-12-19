import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_code_scanner_generet/history_page.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

enum _QrMode { text, wifi, contact }

class GenerateQrCode extends StatefulWidget {
  const GenerateQrCode({super.key});

  @override
  State<GenerateQrCode> createState() => _GenerateQrCodeState();
}

class _GenerateQrCodeState extends State<GenerateQrCode> {
  static const MethodChannel _galleryChannel =
  MethodChannel('com.qrstudio/gallery');

  static const Color _amber = Color(0xFFF59E0B);
  static const Color _teal = Color(0xFF2DD4BF);
  static const Color _navy = Color(0xFF0B1021);

  final GlobalKey _qrKey = GlobalKey();

  // Text / URL
  final TextEditingController _textController = TextEditingController();

  // Wi-Fi
  final TextEditingController _wifiSsidController = TextEditingController();
  final TextEditingController _wifiPasswordController = TextEditingController();
  String _wifiSecurity = 'WPA'; // WPA, WEP, nopass
  bool _wifiHidden = false;
  bool _obscureWifiPassword = true;

  // Contact (vCard 3.0)
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _companyController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _websiteController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();

  _QrMode _mode = _QrMode.text;
  Color _selectedColor = const Color(0xFF0B1021);
  bool _isRoundedStyle = false;
  bool _isSaving = false;
  bool _isSharing = false;

  bool get _isBusy => _isSaving || _isSharing;

  // High-contrast dark tones for reliable camera scanning on white background
  final List<Color> _qrColors = const [
    Color(0xFF0B1021), // Deep Navy
    Color(0xFF0F766E), // Deep Teal
    Color(0xFF1E3A8A), // Slate Blue
    Color(0xFF92400E), // Amber Bronze
    Color(0xFF881337), // Deep Burgundy
  ];

  @override
  void dispose() {
    _textController.dispose();
    _wifiSsidController.dispose();
    _wifiPasswordController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _companyController.dispose();
    _titleController.dispose();
    _websiteController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  String _escapeWifiValue(String value) {
    return value
        .replaceAll('\\', '\\\\')
        .replaceAll(';', '\\;')
        .replaceAll(',', '\\,')
        .replaceAll(':', '\\:')
        .replaceAll('"', '\\"');
  }

  String _escapeVCardValue(String value) {
    return value
        .replaceAll('\\', '\\\\')
        .replaceAll('\r\n', '\\n')
        .replaceAll('\n', '\\n')
        .replaceAll('\r', '\\n')
        .replaceAll(';', '\\;')
        .replaceAll(',', '\\,');
  }

  String _buildQrPayload() {
    switch (_mode) {
      case _QrMode.text:
        return _textController.text.trim();

      case _QrMode.wifi:
        final String ssid = _wifiSsidController.text.trim();
        final String password = _wifiPasswordController.text;
        if (ssid.isEmpty) return '';
        if (_wifiSecurity != 'nopass' && password.isEmpty) return '';

        final String escapedSsid = _escapeWifiValue(ssid);
        final String hiddenFlag = _wifiHidden ? 'true' : 'false';

        if (_wifiSecurity == 'nopass') {
          return 'WIFI:T:nopass;S:$escapedSsid;H:$hiddenFlag;;';
        }
        final String escapedPass = _escapeWifiValue(password);
        return 'WIFI:T:$_wifiSecurity;S:$escapedSsid;P:$escapedPass;H:$hiddenFlag;;';

      case _QrMode.contact:
        final String name = _nameController.text.trim();
        final String phone = _phoneController.text.trim();
        final String email = _emailController.text.trim();
        final String company = _companyController.text.trim();
        final String title = _titleController.text.trim();
        final String website = _websiteController.text.trim();
        final String address = _addressController.text.trim();

        if (name.isEmpty && phone.isEmpty && email.isEmpty) return '';

        final String displayName =
        name.isNotEmpty ? name : (phone.isNotEmpty ? phone : email);

        final List<String> lines = ['BEGIN:VCARD', 'VERSION:3.0'];

        if (name.isNotEmpty) {
          final List<String> parts = name.split(RegExp(r'\s+'));
          final String firstName = parts.length > 1
              ? parts.sublist(0, parts.length - 1).join(' ')
              : name;
          final String lastName = parts.length > 1 ? parts.last : '';
          lines.add(
            'N:${_escapeVCardValue(lastName)};${_escapeVCardValue(firstName)};;;',
          );
        } else {
          lines.add('N:;${_escapeVCardValue(displayName)};;;');
        }

        lines.add('FN:${_escapeVCardValue(displayName)}');

        if (company.isNotEmpty) {
          lines.add('ORG:${_escapeVCardValue(company)}');
        }
        if (title.isNotEmpty) {
          lines.add('TITLE:${_escapeVCardValue(title)}');
        }
        if (phone.isNotEmpty) {
          lines.add('TEL;TYPE=CELL:${phone.replaceAll('\n', '')}');
        }
        if (email.isNotEmpty) {
          lines.add('EMAIL:${email.replaceAll('\n', '')}');
        }
        if (website.isNotEmpty) {
          final String cleanUrl = website.replaceAll('\n', '');
          final String normalizedUrl =
          cleanUrl.contains('://') ? cleanUrl : 'https://$cleanUrl';
          lines.add('URL:$normalizedUrl');
        }
        if (address.isNotEmpty) {
          lines.add('ADR;TYPE=WORK:;;${_escapeVCardValue(address)};;;;');
        }

        lines.add('END:VCARD');
        return lines.join('\n');
    }
  }

  String _buildShareCaption() {
    switch (_mode) {
      case _QrMode.text:
        return 'QR Code: ${_textController.text.trim()}';
      case _QrMode.wifi:
      // Keep the Wi-Fi password out of plain share text for privacy
        return 'Wi-Fi QR Code: ${_wifiSsidController.text.trim()}';
      case _QrMode.contact:
        final String name = _nameController.text.trim();
        return name.isNotEmpty ? 'Contact Card: $name' : 'Contact QR Code';
    }
  }

  String _buildFileName() {
    final String prefix = switch (_mode) {
      _QrMode.text => 'qr_text',
      _QrMode.wifi => 'qr_wifi',
      _QrMode.contact => 'qr_contact',
    };
    return '${prefix}_${DateTime.now().millisecondsSinceEpoch}.png';
  }

  String _emptyPreviewMessage() {
    switch (_mode) {
      case _QrMode.text:
        return 'Enter text or a URL below\nto generate your QR code';
      case _QrMode.wifi:
        if (_wifiSsidController.text.trim().isNotEmpty &&
            _wifiSecurity != 'nopass' &&
            _wifiPasswordController.text.isEmpty) {
          return 'Enter the Wi-Fi password\nto generate your QR code';
        }
        return 'Enter network details below\nto create a Wi-Fi QR code';
      case _QrMode.contact:
        return 'Enter at least a name, phone,\nor email to create a vCard QR';
    }
  }

  bool _currentModeHasInput() {
    switch (_mode) {
      case _QrMode.text:
        return _textController.text.isNotEmpty;
      case _QrMode.wifi:
        return _wifiSsidController.text.isNotEmpty ||
            _wifiPasswordController.text.isNotEmpty ||
            _wifiHidden;
      case _QrMode.contact:
        return _nameController.text.isNotEmpty ||
            _phoneController.text.isNotEmpty ||
            _emailController.text.isNotEmpty ||
            _companyController.text.isNotEmpty ||
            _titleController.text.isNotEmpty ||
            _websiteController.text.isNotEmpty ||
            _addressController.text.isNotEmpty;
    }
  }

  void _clearCurrentMode() {
    HapticFeedback.selectionClick();
    setState(() {
      switch (_mode) {
        case _QrMode.text:
          _textController.clear();
          break;
        case _QrMode.wifi:
          _wifiSsidController.clear();
          _wifiPasswordController.clear();
          _wifiSecurity = 'WPA';
          _wifiHidden = false;
          _obscureWifiPassword = true;
          break;
        case _QrMode.contact:
          _nameController.clear();
          _phoneController.clear();
          _emailController.clear();
          _companyController.clear();
          _titleController.clear();
          _websiteController.clear();
          _addressController.clear();
          break;
      }
    });
  }

  void _showMessage(String message) {
    final bool isSuccess = message.startsWith('Saved to Gallery');
    final Color accentColor = isSuccess ? _teal : _amber;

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
                isSuccess
                    ? Icons.check_circle_rounded
                    : Icons.error_outline_rounded,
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

  Future<Uint8List?> _captureQrPngBytes() async {
    final RenderRepaintBoundary? boundary =
    _qrKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;

    final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return null;

    return byteData.buffer.asUint8List();
  }

  Future<void> _saveToGallery() async {
    final String qrData = _buildQrPayload();
    if (qrData.isEmpty || _isBusy) return;

    if (!Platform.isAndroid) {
      _showMessage('Direct Gallery save is currently configured for Android.');
      return;
    }

    HapticFeedback.lightImpact();
    setState(() => _isSaving = true);
    try {
      final pngBytes = await _captureQrPngBytes();
      if (pngBytes == null) {
        if (!mounted) return;
        _showMessage('Failed to prepare QR image. Please try again.');
        return;
      }

      final bool? saved = await _galleryChannel.invokeMethod<bool>(
        'saveImage',
        {
          'bytes': pngBytes,
          'fileName': _buildFileName(),
        },
      );

      if (saved == true) {
        await HistoryService.addHistory(qrData, 'Generated');
        if (!mounted) return;
        _showMessage('Saved to Gallery');
      } else {
        if (!mounted) return;
        _showMessage('Could not save image to Gallery.');
      }
    } on MissingPluginException {
      if (!mounted) return;
      _showMessage('Stop and re-run the app once to enable Gallery save.');
    } on PlatformException catch (e) {
      if (!mounted) return;
      _showMessage(e.message ?? 'Could not save image to Gallery.');
    } catch (_) {
      if (!mounted) return;
      _showMessage('Failed to save QR image. Please try again.');
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _shareQr() async {
    final String qrData = _buildQrPayload();
    if (qrData.isEmpty || _isBusy) return;

    HapticFeedback.lightImpact();
    setState(() => _isSharing = true);
    try {
      final pngBytes = await _captureQrPngBytes();
      if (pngBytes == null) {
        if (!mounted) return;
        _showMessage('Failed to prepare QR image. Please try again.');
        return;
      }

      final Directory tempDir = await getTemporaryDirectory();
      final File file = File('${tempDir.path}/${_buildFileName()}');
      await file.writeAsBytes(pngBytes, flush: true);

      await HistoryService.addHistory(qrData, 'Generated');

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text: _buildShareCaption(),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      _showMessage('Failed to share QR image. Please try again.');
    } finally {
      if (mounted) {
        setState(() => _isSharing = false);
      }
    }
  }

  Widget _buildModeSwitcher() {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x26FFFFFF)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildModeTab(
              label: 'Text / URL',
              icon: Icons.link_rounded,
              mode: _QrMode.text,
            ),
          ),
          Expanded(
            child: _buildModeTab(
              label: 'Wi-Fi',
              icon: Icons.wifi_rounded,
              mode: _QrMode.wifi,
            ),
          ),
          Expanded(
            child: _buildModeTab(
              label: 'Contact',
              icon: Icons.contact_page_rounded,
              mode: _QrMode.contact,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModeTab({
    required String label,
    required IconData icon,
    required _QrMode mode,
  }) {
    final bool isSelected = _mode == mode;
    return GestureDetector(
      onTap: () {
        if (!isSelected) {
          HapticFeedback.selectionClick();
          setState(() => _mode = mode);
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? _amber : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? _navy : const Color(0xFF94A3B8),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: isSelected ? _navy : const Color(0xFFCBD5E1),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization textCapitalization = TextCapitalization.none,
    bool obscureText = false,
    bool enableSuggestions = true,
    bool autocorrect = true,
    int maxLines = 1,
    Widget? suffixIcon,
  }) {
    return TextField(
      controller: controller,
      onChanged: (_) => setState(() {}),
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      obscureText: obscureText,
      enableSuggestions: enableSuggestions,
      autocorrect: autocorrect,
      maxLines: obscureText ? 1 : maxLines,
      style: const TextStyle(color: Colors.white, fontSize: 14.5),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF475569), fontSize: 13.5),
        filled: true,
        fillColor: const Color(0x14FFFFFF),
        prefixIcon: Icon(icon, color: _teal, size: 20),
        suffixIcon: suffixIcon,
        contentPadding:
        const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0x2EFFFFFF)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _teal, width: 1.5),
        ),
      ),
    );
  }

  Widget _buildSecurityChip(String label, String value) {
    final bool isSelected = _wifiSecurity == value;
    return Expanded(
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() {
            _wifiSecurity = value;
            if (value == 'nopass') {
              _wifiPasswordController.clear();
            }
          });
        },
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected
                ? _teal.withValues(alpha: 0.18)
                : const Color(0x0DFFFFFF),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? _teal : const Color(0x26FFFFFF),
              width: isSelected ? 1.4 : 1,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: isSelected ? _teal : const Color(0xFFCBD5E1),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModeForm() {
    switch (_mode) {
      case _QrMode.text:
        return _buildTextField(
          controller: _textController,
          label: 'Text or URL',
          hint: 'https://example.com or any message...',
          icon: Icons.edit_note_rounded,
          keyboardType: TextInputType.url,
          maxLines: 2,
          suffixIcon: _textController.text.isNotEmpty
              ? IconButton(
            onPressed: () {
              _textController.clear();
              setState(() {});
            },
            icon: const Icon(
              Icons.close_rounded,
              color: Color(0xFF94A3B8),
              size: 19,
            ),
          )
              : null,
        );

      case _QrMode.wifi:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildTextField(
              controller: _wifiSsidController,
              label: 'Network Name (SSID)',
              hint: 'e.g. Home_WiFi_5G',
              icon: Icons.wifi_rounded,
              enableSuggestions: false,
              autocorrect: false,
            ),
            const SizedBox(height: 12),
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                'Security Type',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF94A3B8),
                ),
              ),
            ),
            Row(
              children: [
                _buildSecurityChip('WPA / WPA2', 'WPA'),
                const SizedBox(width: 8),
                _buildSecurityChip('WEP', 'WEP'),
                const SizedBox(width: 8),
                _buildSecurityChip('None', 'nopass'),
              ],
            ),
            if (_wifiSecurity != 'nopass') ...[
              const SizedBox(height: 12),
              _buildTextField(
                controller: _wifiPasswordController,
                label: 'Password',
                hint: 'Enter network password',
                icon: Icons.lock_outline_rounded,
                obscureText: _obscureWifiPassword,
                enableSuggestions: false,
                autocorrect: false,
                suffixIcon: IconButton(
                  onPressed: () {
                    setState(
                          () => _obscureWifiPassword = !_obscureWifiPassword,
                    );
                  },
                  tooltip:
                  _obscureWifiPassword ? 'Show Password' : 'Hide Password',
                  icon: Icon(
                    _obscureWifiPassword
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded,
                    color: const Color(0xFF94A3B8),
                    size: 20,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0x14FFFFFF),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0x26FFFFFF)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.visibility_off_outlined,
                        color: _teal,
                        size: 19,
                      ),
                      SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Hidden Network',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            'Enable if SSID is not broadcast',
                            style: TextStyle(
                              color: Color(0xFF94A3B8),
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Switch(
                    value: _wifiHidden,
                    onChanged: (value) {
                      setState(() => _wifiHidden = value);
                    },
                    activeTrackColor: _amber,
                    thumbColor: const WidgetStatePropertyAll(Colors.white),
                  ),
                ],
              ),
            ),
          ],
        );

      case _QrMode.contact:
        return Column(
          children: [
            _buildTextField(
              controller: _nameController,
              label: 'Full Name',
              hint: 'e.g. Alex Morgan',
              icon: Icons.person_outline_rounded,
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 12),
            _buildTextField(
              controller: _phoneController,
              label: 'Phone Number',
              hint: 'e.g. +1 555 019 2834',
              icon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 12),
            _buildTextField(
              controller: _emailController,
              label: 'Email Address',
              hint: 'e.g. alex@company.com',
              icon: Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 12),
            _buildTextField(
              controller: _companyController,
              label: 'Company (Optional)',
              hint: 'e.g. Northstar Studio',
              icon: Icons.business_outlined,
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 12),
            _buildTextField(
              controller: _titleController,
              label: 'Job Title (Optional)',
              hint: 'e.g. Product Designer',
              icon: Icons.badge_outlined,
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 12),
            _buildTextField(
              controller: _websiteController,
              label: 'Website (Optional)',
              hint: 'e.g. https://example.com',
              icon: Icons.language_rounded,
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: 12),
            _buildTextField(
              controller: _addressController,
              label: 'Address (Optional)',
              hint: 'e.g. 240 Market St, San Francisco',
              icon: Icons.location_on_outlined,
              textCapitalization: TextCapitalization.words,
              maxLines: 2,
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final String qrData = _buildQrPayload();
    final bool hasData = qrData.isNotEmpty;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text(
          'QR Studio Generator',
          style: TextStyle(
            fontFamily: 'SpaceGrotesk',
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          if (_currentModeHasInput())
            IconButton(
              onPressed: _clearCurrentMode,
              tooltip: 'Clear Fields',
              icon: const Icon(
                Icons.cleaning_services_rounded,
                color: Color(0xFFCBD5E1),
                size: 20,
              ),
            ),
        ],
      ),
      body: Stack(
        children: [
          // Executive dark navy gradient background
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
                color: Color(0x1FF59E0B),
              ),
            ),
          ),

          SafeArea(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Mode Switcher (Text/URL, Wi-Fi, Contact)
                  _buildModeSwitcher(),
                  const SizedBox(height: 18),

                  // 2. QR Preview Card (light glass gradient, no blur)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(22),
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
                    child: Column(
                      children: [
                        if (hasData)
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(
                                  color: _selectedColor.withValues(
                                    alpha: 0.32,
                                  ),
                                  blurRadius: 18,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: RepaintBoundary(
                                key: _qrKey,
                                child: Container(
                                  padding: const EdgeInsets.all(16),
                                  color: Colors.white,
                                  child: QrImageView(
                                    data: qrData,
                                    version: QrVersions.auto,
                                    errorCorrectionLevel:
                                    QrErrorCorrectLevel.M,
                                    size: 196,
                                    gapless: true,
                                    backgroundColor: Colors.white,
                                    eyeStyle: QrEyeStyle(
                                      eyeShape: _isRoundedStyle
                                          ? QrEyeShape.circle
                                          : QrEyeShape.square,
                                      color: _selectedColor,
                                    ),
                                    dataModuleStyle: QrDataModuleStyle(
                                      dataModuleShape: _isRoundedStyle
                                          ? QrDataModuleShape.circle
                                          : QrDataModuleShape.square,
                                      color: _selectedColor,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          )
                        else
                          Container(
                            width: 212,
                            height: 212,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0x660B1021),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: const Color(0x26FFFFFF),
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  _mode == _QrMode.wifi
                                      ? Icons.wifi_rounded
                                      : (_mode == _QrMode.contact
                                      ? Icons.contact_page_rounded
                                      : Icons.qr_code_2_rounded),
                                  size: 48,
                                  color: const Color(0xFF475569),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  _emptyPreviewMessage(),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Color(0xFF94A3B8),
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),

                        const SizedBox(height: 20),

                        // 3. Color Picker & Module Style Toggle
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: _qrColors.map((color) {
                                    final bool isSelected =
                                        _selectedColor == color;
                                    return GestureDetector(
                                      onTap: () {
                                        setState(
                                              () => _selectedColor = color,
                                        );
                                      },
                                      child: Container(
                                        margin: const EdgeInsets.only(
                                          right: 10,
                                        ),
                                        width: 28,
                                        height: 28,
                                        decoration: BoxDecoration(
                                          color: color,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: isSelected
                                                ? _amber
                                                : Colors.white70,
                                            width: isSelected ? 2.5 : 1.4,
                                          ),
                                          boxShadow: isSelected
                                              ? const [
                                            BoxShadow(
                                              color: Color(0x66F59E0B),
                                              blurRadius: 8,
                                            ),
                                          ]
                                              : null,
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            InkWell(
                              onTap: () {
                                setState(() {
                                  _isRoundedStyle = !_isRoundedStyle;
                                });
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: _teal.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: _teal.withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _isRoundedStyle
                                          ? Icons.circle_outlined
                                          : Icons.grid_view_rounded,
                                      size: 16,
                                      color: _teal,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      _isRoundedStyle ? 'Dots' : 'Square',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: _teal,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  // 4. Dynamic Input Form for the Selected Mode
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: KeyedSubtree(
                      key: ValueKey<_QrMode>(_mode),
                      child: _buildModeForm(),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // 5. Save to Gallery & Share Buttons
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: ElevatedButton.icon(
                          onPressed: hasData && !_isBusy ? _saveToGallery : null,
                          icon: _isSaving
                              ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _navy,
                            ),
                          )
                              : const Icon(Icons.save_alt_rounded, size: 19),
                          label: Text(
                            _isSaving ? 'Saving...' : 'Save to Gallery',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _amber,
                            foregroundColor: _navy,
                            disabledBackgroundColor: const Color(0x1FFFFFFF),
                            disabledForegroundColor: const Color(0xFF64748B),
                            padding: const EdgeInsets.symmetric(
                              vertical: 15,
                              horizontal: 10,
                            ),
                            elevation: 8,
                            shadowColor: const Color(0x55F59E0B),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: OutlinedButton.icon(
                          onPressed: hasData && !_isBusy ? _shareQr : null,
                          icon: _isSharing
                              ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _teal,
                            ),
                          )
                              : const Icon(Icons.share_rounded, size: 19),
                          label: Text(
                            _isSharing ? 'Sharing...' : 'Share',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _teal,
                            disabledForegroundColor: const Color(0xFF64748B),
                            backgroundColor: hasData
                                ? _teal.withValues(alpha: 0.12)
                                : const Color(0x14FFFFFF),
                            side: BorderSide(
                              color: hasData && !_isBusy
                                  ? _teal.withValues(alpha: 0.65)
                                  : const Color(0x26FFFFFF),
                              width: 1.4,
                            ),
                            padding: const EdgeInsets.symmetric(
                              vertical: 15,
                              horizontal: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                    ],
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