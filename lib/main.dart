import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SafeTextEncryptorApp());
}

class SafeTextEncryptorApp extends StatelessWidget {
  const SafeTextEncryptorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'آمن | تشفير الرسائل',
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Roboto',
        scaffoldBackgroundColor: const Color(0xFFF6F1E6),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFB7975A),
          surface: const Color(0xFFF6F1E6),
        ),
      ),
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const EncryptorHomeScreen(),
    );
  }
}

/// محرك تشفير ثلاثي الطبقات:
/// 1) عكس بايتات UTF-8 ثم ترميز Base64
/// 2) تشفير AES-256-CBC مع IV عشوائي لكل رسالة (16 بايت)
/// 3) تغليف JSON بصيغة Base64
class TripleLayerCipher {
  // 32 بايت بالضبط لمفتاح AES-256
  static final enc.Key _key = enc.Key.fromUtf8('SafeText3LayerKey_2026_GroupABC!');

  static enc.IV _randomIv() {
    final rng = Random.secure();
    final bytes = Uint8List.fromList(
      List<int>.generate(16, (_) => rng.nextInt(256)),
    );
    return enc.IV(bytes);
  }

  static String encryptText(String plainText) {
    if (plainText.trim().isEmpty) {
      throw const FormatException('النص فارغ.');
    }

    // الطبقة 1: عكس بايتات النص الأصلي ثم Base64
    final reversedBytes = Uint8List.fromList(
      utf8.encode(plainText).reversed.toList(),
    );
    final layer1Str = base64Encode(reversedBytes);

    // الطبقة 2: AES-256-CBC
    final iv = _randomIv();
    final encrypter = enc.Encrypter(enc.AES(_key, mode: enc.AESMode.cbc));
    final encrypted = encrypter.encrypt(layer1Str, iv: iv);

    // الطبقة 3: حزمة JSON مرمزة Base64
    final payload = jsonEncode({
      'v': 3,
      'iv': iv.base64,
      'd': encrypted.base64,
    });
    return base64Encode(utf8.encode(payload));
  }

  static String decryptText(String cipherText) {
    final cleaned = cipherText.trim();
    if (cleaned.isEmpty) {
      throw const FormatException('النص المشفر فارغ.');
    }

    final decodedJsonStr = utf8.decode(base64Decode(cleaned));
    final map = jsonDecode(decodedJsonStr) as Map<String, dynamic>;

    final ivBase64 = map['iv'] as String?;
    final dataBase64 = map['d'] as String?;
    if (ivBase64 == null || dataBase64 == null) {
      throw const FormatException('صيغة التشفير غير صالحة.');
    }

    final iv = enc.IV.fromBase64(ivBase64);
    final encrypter = enc.Encrypter(enc.AES(_key, mode: enc.AESMode.cbc));
    final layer1Str = encrypter.decrypt64(dataBase64, iv: iv);

    final layer1Bytes = base64Decode(layer1Str);
    final originalBytes = Uint8List.fromList(layer1Bytes.reversed.toList());
    return utf8.decode(originalBytes);
  }
}

class EncryptorHomeScreen extends StatefulWidget {
  const EncryptorHomeScreen({super.key});

  @override
  State<EncryptorHomeScreen> createState() => _EncryptorHomeScreenState();
}

class _EncryptorHomeScreenState extends State<EncryptorHomeScreen> {
  static const _storage = FlutterSecureStorage();
  static const _pinKey = 'app_lock_pin_v1';

  final TextEditingController _inputController = TextEditingController();
  final TextEditingController _outputController = TextEditingController();

  bool _isLockEnabled = false;
  String? _savedPin;

  @override
  void initState() {
    super.initState();
    _loadLockState();
  }

  Future<void> _loadLockState() async {
    final pin = await _storage.read(key: _pinKey);
    if (!mounted) return;
    setState(() {
      _savedPin = pin;
      _isLockEnabled = pin != null && pin.isNotEmpty;
    });
  }

  @override
  void dispose() {
    _inputController.dispose();
    _outputController.dispose();
    super.dispose();
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message, textDirection: TextDirection.rtl),
        backgroundColor:
            isError ? const Color(0xFF4A2522) : const Color(0xFF3E3525),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _handleEncrypt() {
    try {
      final result = TripleLayerCipher.encryptText(_inputController.text);
      setState(() {
        _outputController.text = result;
      });
      _showSnack('تم تشفير النص بـ 3 طبقات.');
    } catch (e) {
      _showSnack('تعذر تشفير النص: $e', isError: true);
    }
  }

  void _handleDecrypt() {
    try {
      final source = _inputController.text.trim().isNotEmpty
          ? _inputController.text
          : _outputController.text;
      final result = TripleLayerCipher.decryptText(source);
      setState(() {
        _outputController.text = result;
      });
      _showSnack('تم فك التشفير بنجاح.');
    } catch (e) {
      _showSnack('تعذر فك التشفير: $e', isError: true);
    }
  }

  Future<void> _copyOutput() async {
    if (_outputController.text.trim().isEmpty) {
      _showSnack('لا يوجد نص لنسخه.', isError: true);
      return;
    }
    await Clipboard.setData(ClipboardData(text: _outputController.text));
    _showSnack('تم نسخ النص.');
  }

  void _showDeveloperDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFFFAF6EE),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.verified_user_rounded, color: Color(0xFF7A5E2E)),
            SizedBox(width: 8),
            Text(
              'بيانات المطور',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Color(0xFF3E3525),
              ),
            ),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('اسم المطور: basilahmed'),
            SizedBox(height: 6),
            Text('التطبيق والإصدار: آمن | تشفير الرسائل — v1.0.0+1'),
            SizedBox(height: 6),
            Text('سنة الحقوق: © 2026'),
            SizedBox(height: 10),
            Text(
              'تم تطوير هذا الكود وتصميم الواجهة بواسطة basilahmed، وجميع الحقوق محفوظة للمطور.',
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: Color(0xFF5A4826),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  Future<void> _openPinDialog() async {
    final pinController = TextEditingController(text: _savedPin ?? '');
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFFFAF6EE),
        title: const Text('حماية التطبيق بكلمة مرور'),
        content: TextField(
          controller: pinController,
          keyboardType: TextInputType.number,
          obscureText: true,
          maxLength: 8,
          decoration: const InputDecoration(
            hintText: 'أدخل رمز PIN (4 أرقام على الأقل)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          if (_isLockEnabled)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'disable'),
              child: const Text('إلغاء القفل'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );

    if (action == 'disable') {
      await _storage.delete(key: _pinKey);
      await _loadLockState();
      _showSnack('تم إيقاف كلمة المرور.');
    } else if (action == 'save') {
      final pin = pinController.text.trim();
      if (pin.length < 4) {
        _showSnack(
          'يجب أن تتكون كلمة المرور من 4 أرقام على الأقل.',
          isError: true,
        );
        return;
      }
      await _storage.write(key: _pinKey, value: pin);
      await _loadLockState();
      _showSnack('تم تفعيل حماية كلمة المرور.');
    }
  }

  Future<void> _lockNow() async {
    if (!_isLockEnabled || _savedPin == null) {
      await _openPinDialog();
      return;
    }
    final unlocked = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => LockScreen(expectedPin: _savedPin!)),
    );
    if (unlocked == true) {
      _showSnack('تم فتح القفل.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFF9F5EC),
              Color(0xFFF0E7D4),
              Color(0xFFCBB282),
            ],
            stops: [0.0, 0.72, 1.0],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // العنوان الرئيسي + زر بيانات المطور
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.lock_rounded,
                      size: 24,
                      color: Color(0xFF7A5E2E),
                    ),
                    const SizedBox(width: 8),
                    const Flexible(
                      child: Text(
                        'آمن | تشفير الرسائل',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF3E3525),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      onPressed: _showDeveloperDialog,
                      tooltip: 'بيانات المطور',
                      icon: const Icon(
                        Icons.info_outline_rounded,
                        color: Color(0xFF7A5E2E),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // شارة الطبقات الثلاث
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFAF6EE).withOpacity(0.85),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFD5BE8A)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.verified_user_rounded,
                          size: 15,
                          color: Color(0xFF7A5E2E),
                        ),
                        SizedBox(width: 6),
                        Text(
                          'محمي بـ 3 طبقات تشفير',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF4C402B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // بطاقة النص المشفر / النتيجة
                IvoryGlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ResultHeaderBar(
                        title: 'النص المشفر',
                        onCopy: _copyOutput,
                        onShare: _copyOutput,
                      ),
                      const SizedBox(height: 10),
                      Container(
                        constraints: const BoxConstraints(minHeight: 118),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFDF9),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE2D3B3)),
                        ),
                        child: SelectableText(
                          _outputController.text.isEmpty
                              ? 'سيظهر النص المشفر أو المفكوك هنا...'
                              : _outputController.text,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.5,
                            color: _outputController.text.isEmpty
                                ? const Color(0xFF8C7E65)
                                : const Color(0xFF2F281C),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // بطاقة نص الرسالة
                IvoryGlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'نص الرسالة',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF3E3525),
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () {
                              _inputController.clear();
                              _outputController.clear();
                              setState(() {});
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.delete_outline_rounded,
                                    size: 17,
                                    color: Color(0xFF7A5E2E),
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'حذف',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF3E3525),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _inputController,
                        maxLines: 4,
                        minLines: 3,
                        decoration: InputDecoration(
                          hintText: 'اكتب أو الصق النص هنا...',
                          filled: true,
                          fillColor: const Color(0xFFFFFDF9),
                          contentPadding: const EdgeInsets.all(12),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: Color(0xFFE2D3B3),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: Color(0xFFB7975A),
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // صف الأزرار: تشفير (يمين، مميز) | فك التشفير (يسار)
                Row(
                  children: [
                    Expanded(
                      child: _ActionGlassButton(
                        label: 'تشفير',
                        icon: Icons.lock_rounded,
                        highlighted: true,
                        onTap: _handleEncrypt,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ActionGlassButton(
                        label: 'فك التشفير',
                        icon: Icons.vpn_key_rounded,
                        highlighted: false,
                        onTap: _handleDecrypt,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // الزر السفلي بعرض كامل
                IvoryGlassCard(
                  padding: EdgeInsets.zero,
                  child: InkWell(
                    onTap: _lockNow,
                    onLongPress: _openPinDialog,
                    borderRadius: BorderRadius.circular(22),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 14,
                        horizontal: 16,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.fingerprint_rounded,
                            size: 20,
                            color: Color(0xFF7A5E2E),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              _isLockEnabled
                                  ? 'التطبيق محمي بكلمة مرور (اضغط للقفل)'
                                  : 'التطبيق محمي بكلمة مرور (إعداد الرمز)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF3E3525),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // سطر الحقوق السفلي
                Center(
                  child: InkWell(
                    onTap: _showDeveloperDialog,
                    borderRadius: BorderRadius.circular(8),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      child: Text(
                        'تطوير basilahmed • © 2026',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF5A4826),
                        ),
                      ),
                    ),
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

class LockScreen extends StatefulWidget {
  final String expectedPin;
  const LockScreen({super.key, required this.expectedPin});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final TextEditingController _pinController = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  void _verify() {
    if (_pinController.text.trim() == widget.expectedPin) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _errorText = 'رمز المرور غير صحيح.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.lock_rounded,
                size: 48,
                color: Color(0xFF7A5E2E),
              ),
              const SizedBox(height: 12),
              const Text(
                'أدخل رمز المرور لفتح التطبيق',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF3E3525),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _pinController,
                keyboardType: TextInputType.number,
                obscureText: true,
                decoration: InputDecoration(
                  errorText: _errorText,
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => _verify(),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _verify,
                  child: const Text('فتح القفل'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class IvoryGlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const IvoryGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: const Color(0xFFFAF6EE).withOpacity(0.92),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFD8C292), width: 1.1),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF5A4826).withOpacity(0.10),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

class ResultHeaderBar extends StatelessWidget {
  final String title;
  final VoidCallback onCopy;
  final VoidCallback onShare;

  const ResultHeaderBar({
    super.key,
    required this.title,
    required this.onCopy,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Color(0xFF3E3525),
            ),
          ),
        ),
        const SizedBox(width: 8),
        _MiniChipButton(
          label: 'نسخ',
          icon: Icons.copy_rounded,
          onTap: onCopy,
        ),
        const SizedBox(width: 6),
        _MiniChipButton(
          label: 'مشاركة',
          icon: Icons.share_rounded,
          onTap: onShare,
        ),
      ],
    );
  }
}

class _MiniChipButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _MiniChipButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFF3ECE0),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFD5BE8A), width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: const Color(0xFF7A5E2E)),
            const SizedBox(width: 4),
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF3E3525),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionGlassButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool highlighted;
  final VoidCallback onTap;

  const _ActionGlassButton({
    super.key,
    required this.label,
    required this.icon,
    required this.highlighted,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
        decoration: BoxDecoration(
          gradient: highlighted
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFF7EEDB), Color(0xFFE3CE9E)],
                )
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withOpacity(0.92),
                    const Color(0xFFF4EFE4),
                  ],
                ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFD5BE8A), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF5A4826).withOpacity(0.08),
              blurRadius: 12,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 26, color: const Color(0xFF7A5E2E)),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: Color(0xFF3E3525),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
