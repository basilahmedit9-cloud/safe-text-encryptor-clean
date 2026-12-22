import 'dart:convert';
import 'dart:ui';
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
      title: 'آمن | تشفير الرسائل',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      home: const LockScreen(),
    );
  }
}

/// محرك تشفير من 3 طبقات متسلسلة وقابلة للعكس لمشاركتها بين A و B و C
class TripleLayerCipher {
  // مفتاح موحد للتجربة المشتركة بين المستخدمين عبر التطبيق نفسه
  static final _key = enc.Key.fromUtf8('SafeText3LayerKey_2026_GroupABC');
  static final _iv = enc.IV.fromUtf8('IvoryGlassIV2026');

  static String encryptText(String plainText) {
    // الطبقة 1: عكس ترتيب النص الأصلي بعد ترميزه UTF-8
    final layer1 = utf8.encode(plainText).reversed.toList();
    final layer1Str = base64Encode(layer1);

    // الطبقة 2: تشفير AES متماثل
    final encrypter = enc.Encrypter(enc.AES(_key, mode: enc.AESMode.cbc));
    final encrypted = encrypter.encrypt(layer1Str, iv: _iv);

    // الطبقة 3: تغليف إضافي بصيغة Base64 للنص النهائي
    final payload = jsonEncode({'v': 3, 'd': encrypted.base64});
    return base64Encode(utf8.encode(payload));
  }

  static String decryptText(String cipherText) {
    // عكس الطبقة 3
    final decodedPayload = utf8.decode(base64Decode(cipherText.trim()));
    final map = jsonDecode(decodedPayload) as Map<String, dynamic>;
    final base64Cipher = map['d'] as String;

    // عكس الطبقة 2
    final encrypter = enc.Encrypter(enc.AES(_key, mode: enc.AESMode.cbc));
    final layer1Str = encrypter.decrypt64(base64Cipher, iv: _iv);

    // عكس الطبقة 1
    final layer1Bytes = base64Decode(layer1Str).reversed.toList();
    return utf8.decode(layer1Bytes);
  }
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _storage = const FlutterSecureStorage();
  final _pinController = TextEditingController();
  String? _error;
  bool _loading = true;

  static const _pinKey = 'app_unlock_pin';
  static const _defaultPin = '1234';

  @override
  void initState() {
    super.initState();
    _initPin();
  }

  Future<void> _initPin() async {
    final existing = await _storage.read(key: _pinKey);
    if (existing == null) {
      await _storage.write(key: _pinKey, value: _defaultPin);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _unlock() async {
    final savedPin = (await _storage.read(key: _pinKey)) ?? _defaultPin;
    if (_pinController.text.trim() == savedPin) {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const EncryptorHomeScreen()),
      );
    } else {
      setState(() => _error = 'كلمة المرور غير صحيحة (الافتراضية: 1234)');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFF6F1E7), Color(0xFFE7DEC8), Color(0xFF8B7A56)],
            ),
          ),
          child: Center(
            child: _loading
                ? const CircularProgressIndicator(color: Color(0xFF8B6F3E))
                : Padding(
                    padding: const EdgeInsets.all(24),
                    child: _IvoryGlassCard(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.lock_outline, size: 42, color: Color(0xFF8B6F3E)),
                          const SizedBox(height: 12),
                          const Text(
                            'قفل التطبيق',
                            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF3E3525)),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'أدخل كلمة المرور للدخول (الافتراضية: 1234)',
                            style: TextStyle(color: Color(0xFF6B5D45)),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 18),
                          TextField(
                            controller: _pinController,
                            obscureText: true,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              hintText: 'كلمة المرور',
                              filled: true,
                              fillColor: Colors.white.withOpacity(0.65),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: const BorderSide(color: Color(0xFFD5BE8A)),
                              ),
                            ),
                            onSubmitted: (_) => _unlock(),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 8),
                            Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
                          ],
                          const SizedBox(height: 18),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _unlock,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF8B6F3E),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              ),
                              child: const Text('دخول', style: TextStyle(fontSize: 16)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class EncryptorHomeScreen extends StatefulWidget {
  const EncryptorHomeScreen({super.key});

  @override
  State<EncryptorHomeScreen> createState() => _EncryptorHomeScreenState();
}

class _EncryptorHomeScreenState extends State<EncryptorHomeScreen> {
  final _inputController = TextEditingController();
  String _outputText = '';
  String _statusLabel = 'محمي بـ 3 طبقات تشفير';

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _onEncrypt() {
    final text = _inputController.text.trim();
    if (text.isEmpty) {
      _showSnack('اكتب نصاً أولاً لتشفيره.');
      return;
    }
    try {
      final result = TripleLayerCipher.encryptText(text);
      setState(() {
        _outputText = result;
        _statusLabel = 'تم التشفير عبر 3 طبقات';
      });
    } catch (_) {
      _showSnack('تعذر تشفير النص.');
    }
  }

  void _onDecrypt() {
    final text = _inputController.text.trim();
    if (text.isEmpty) {
      _showSnack('الصق النص المشفر في حقل الإدخال أولاً.');
      return;
    }
    try {
      final original = TripleLayerCipher.decryptText(text);
      setState(() {
        _outputText = original;
        _statusLabel = 'تم فك التشفير وإعادة النص الأصلي';
      });
    } catch (_) {
      _showSnack('النص غير صالح أو لم يُشفّر بهذا التطبيق.');
    }
  }

  Future<void> _copyOutput() async {
    if (_outputText.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _outputText));
    _showSnack('تم نسخ النص.');
  }

  Future<void> _shareOutput() async {
    if (_outputText.isEmpty) return;
    // مشاركة سريعة عبر الحافظة مع تنبيه للمستخدم باللصق في واتساب/تيليجرام
    await Clipboard.setData(ClipboardData(text: _outputText));
    _showSnack('تم نسخ النص للمشاركة — الصقه في واتساب أو تيليجرام.');
  }

  void _clearInput() {
    _inputController.clear();
    setState(() {});
  }

  Future<void> _changePinDialog() async {
    final storage = const FlutterSecureStorage();
    final controller = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تغيير كلمة مرور التطبيق'),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            obscureText: true,
            decoration: const InputDecoration(hintText: 'كلمة مرور جديدة'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () async {
                final val = controller.text.trim();
                if (val.length >= 4) {
                  await storage.write(key: 'app_unlock_pin', value: val);
                  if (ctx.mounted) Navigator.pop(ctx);
                  _showSnack('تم تحديث كلمة المرور.');
                }
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFF6F1E7), Color(0xFFEAE1CC), Color(0xFF7D6C4A)],
            ),
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.lock, color: Color(0xFF8B6F3E)),
                          SizedBox(width: 8),
                          Text(
                            'آمن | تشفير الرسائل',
                            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF3E3525)),
                          ),
                        ],
                      ),
                      IconButton(
                        onPressed: _changePinDialog,
                        icon: const Icon(Icons.password, color: Color(0xFF6B5D45)),
                        tooltip: 'تغيير كلمة المرور',
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.55),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFD5BE8A)),
                    ),
                    child: Text(
                      _statusLabel,
                      style: const TextStyle(fontSize: 13, color: Color(0xFF5D4E34)),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // صندوق عرض النتيجة (يتسع ديناميكياً)
                  _IvoryGlassCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'النص المشفر / النتيجة',
                              style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF3E3525)),
                            ),
                            Row(
                              children: [
                                TextButton.icon(
                                  onPressed: _outputText.isEmpty ? null : _copyOutput,
                                  icon: const Icon(Icons.copy, size: 18),
                                  label: const Text('نسخ التشفير'),
                                ),
                                TextButton.icon(
                                  onPressed: _outputText.isEmpty ? null : _shareOutput,
                                  icon: const Icon(Icons.share, size: 18),
                                  label: const Text('مشاركة'),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const Divider(color: Color(0xFFD5BE8A)),
                        Container(
                          constraints: const BoxConstraints(minHeight: 110),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.55),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: SelectableText(
                            _outputText.isEmpty ? 'سيظهر النص المشفر أو المفكوك هنا...' : _outputText,
                            style: TextStyle(
                              fontSize: 15,
                              color: _outputText.isEmpty ? const Color(0xFF8C7D65) : const Color(0xFF2B2418),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // حقل إدخال النص + زر حذف
                  _IvoryGlassCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'نص الرسالة',
                              style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF3E3525)),
                            ),
                            TextButton.icon(
                              onPressed: _clearInput,
                              icon: const Icon(Icons.delete_outline, size: 18, color: Color(0xFF8B6F3E)),
                              label: const Text('حذف النص', style: TextStyle(color: Color(0xFF8B6F3E))),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _inputController,
                          maxLines: null,
                          minLines: 4,
                          decoration: InputDecoration(
                            hintText: 'اكتب الرسالة لتشفيرها، أو الصق نصاً مشفراً لفك تشفيره...',
                            filled: true,
                            fillColor: Colors.white.withOpacity(0.6),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(18),
                              borderSide: const BorderSide(color: Color(0xFFD5BE8A)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // أزرار التشفير وفك التشفير
                  Row(
                    children: [
                      Expanded(
                        child: _ActionGlassButton(
                          label: 'تشفير',
                          icon: Icons.lock_outline,
                          highlighted: true,
                          onTap: _onEncrypt,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _ActionGlassButton(
                          label: 'فك التشفير',
                          icon: Icons.vpn_key_outlined,
                          highlighted: false,
                          onTap: _onDecrypt,
                        ),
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
}

class _IvoryGlassCard extends StatelessWidget {
  final Widget child;
  const _IvoryGlassCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFCF5).withOpacity(0.72),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFD8C18E), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.08),
                blurRadius: 16,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: child,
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
        padding: const EdgeInsets.symmetric(vertical: 18),
        decoration: BoxDecoration(
          gradient: highlighted
              ? const LinearGradient(colors: [Color(0xFFF7EEDB), Color(0xFFE3CE9E)])
              : LinearGradient(colors: [Colors.white.withOpacity(0.85), const Color(0xFFF4EFE4)]),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFD5BE8A), width: 1.3),
        ),
        child: Column(
          children: [
            Icon(icon, size: 28, color: const Color(0xFF7A5E2E)),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF3E3525)),
            ),
          ],
        ),
      ),
    );
  }
}
