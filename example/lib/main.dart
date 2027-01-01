// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:teleflutter/teleflutter.dart';

void main() => runApp(const TeleflutterApp());

class TeleflutterApp extends StatelessWidget {
  const TeleflutterApp({super.key});

  @override
  Widget build(BuildContext context) {
    const blue = Color(0xFF2AABEE);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Teleflutter',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF101820),
        colorScheme: ColorScheme.fromSeed(
          seedColor: blue,
          brightness: Brightness.dark,
          surface: const Color(0xFF17232E),
        ),
        useMaterial3: true,
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF1B2A36),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      home: const SessionPage(),
    );
  }
}

class SessionPage extends StatefulWidget {
  const SessionPage({super.key});

  @override
  State<SessionPage> createState() => _SessionPageState();
}

class _SessionPageState extends State<SessionPage> {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const _sessionKey = 'telegram_string_session';
  static const _apiIdKey = 'telegram_api_id';
  static const _apiHashKey = 'telegram_api_hash';

  final _apiId = TextEditingController();
  final _apiHash = TextEditingController();
  final _session = TextEditingController();
  TelegramClient? _client;

  bool _busy = false;
  bool _hideSession = true;
  bool _hideHash = true;
  bool _hasSavedSession = false;
  String _status = 'أدخل بيانات Telegram للبدء.';
  bool _connected = false;

  @override
  void initState() {
    super.initState();
    _loadSavedSettings();
  }

  Future<void> _loadSavedSettings() async {
    try {
      final values = await Future.wait([
        _storage.read(key: _apiIdKey),
        _storage.read(key: _apiHashKey),
        _storage.read(key: _sessionKey),
      ]);
      if (!mounted) return;
      setState(() {
        _apiId.text = values[0] ?? '';
        _apiHash.text = values[1] ?? '';
        _hasSavedSession = (values[2] ?? '').isNotEmpty;
      });
    } catch (_) {
      if (mounted) setState(() => _status = 'تعذّر قراءة التخزين الآمن على هذا الجهاز.');
    }
  }

  Future<void> _connect() async {
    if (_busy || _connected) return;
    final id = int.tryParse(_apiId.text.trim());
    final hash = _apiHash.text.trim();
    if (id == null || id <= 0 || hash.isEmpty) {
      _message('أدخل API ID رقمي وAPI Hash صحيحين.');
      return;
    }

    setState(() {
      _busy = true;
      _status = 'جارٍ تجهيز الجلسة والاتصال...';
    });

    TelegramClient? candidate;
    try {
      final pasted = _session.text.trim();
      final sessionText = pasted.isNotEmpty
          ? pasted
          : await _storage.read(key: _sessionKey);
      if (sessionText == null || sessionText.isEmpty) {
        throw StateError('ألصق StringSession أولاً.');
      }

      final parsed = StringSession(sessionText);
      candidate = TelegramClient(parsed, id, hash);
      await candidate.connect();

      // Store only in Android's encrypted secure storage, never in source control.
      await _storage.write(key: _sessionKey, value: parsed.encode());
      await _storage.write(key: _apiIdKey, value: id.toString());
      await _storage.write(key: _apiHashKey, value: hash);

      if (!mounted) {
        await candidate.disconnect();
        return;
      }
      setState(() {
        _client = candidate;
        _connected = true;
        _hasSavedSession = true;
        _status = 'اتصال MTProto قائم. لم يتم بعد التحقق من هوية الحساب أو تحميل المحادثات.';
        _session.clear();
      });
    } catch (error) {
      await candidate?.disconnect();
      if (mounted) {
        setState(() => _status = 'فشل الاتصال: ${_friendlyError(error)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendlyError(Object error) {
    final text = error.toString();
    return text.replaceFirst('Bad state: ', '').replaceFirst('Invalid argument(s): ', '');
  }

  Future<void> _disconnect() async {
    final current = _client;
    setState(() => _busy = true);
    try {
      await current?.disconnect();
      if (mounted) {
        setState(() {
          _client = null;
          _connected = false;
          _status = 'تم فصل الاتصال. الجلسة المحفوظة ما زالت على الجهاز.';
        });
      }
    } catch (error) {
      if (mounted) setState(() => _status = 'تعذّر فصل الاتصال بشكل سليم: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteSavedSession() async {
    await _storage.delete(key: _sessionKey);
    if (mounted) {
      setState(() {
        _hasSavedSession = false;
        _status = 'حُذفت الجلسة المحفوظة من التخزين الآمن.';
      });
    }
  }

  void _message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  void dispose() {
    _apiId.dispose();
    _apiHash.dispose();
    _session.dispose();
    _client?.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const blue = Color(0xFF2AABEE);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Teleflutter'),
          centerTitle: true,
          actions: [
            IconButton(
              tooltip: 'حول التطبيق',
              onPressed: () => showAboutDialog(
                context: context,
                applicationName: 'Teleflutter',
                applicationVersion: '0.1.0',
                children: const [
                  Text('واجهة تجريبية للاتصال عبر مكتبة Teleflutter. لا توفر حالياً قائمة محادثات أو إرسال رسائل.'),
                ],
              ),
              icon: const Icon(Icons.info_outline),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: const BoxDecoration(
                    color: blue,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.send_rounded, size: 38, color: Colors.white),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'تسجيل جلسة تيليجرام',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                'استورد جلسة Telethon v1 للاتصال بحسابك عبر MTProto.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white.withValues(alpha: .68)),
              ),
              const SizedBox(height: 28),
              _sectionTitle('بيانات API'),
              const SizedBox(height: 10),
              TextField(
                controller: _apiId,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'API ID',
                  hintText: 'مثال: 123456',
                  prefixIcon: Icon(Icons.numbers),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _apiHash,
                obscureText: _hideHash,
                decoration: InputDecoration(
                  labelText: 'API Hash',
                  prefixIcon: const Icon(Icons.key_outlined),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _hideHash = !_hideHash),
                    icon: Icon(_hideHash ? Icons.visibility : Icons.visibility_off),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              _sectionTitle('StringSession'),
              const SizedBox(height: 10),
              TextField(
                controller: _session,
                minLines: _hideSession ? 1 : 3,
                maxLines: _hideSession ? 1 : 5,
                obscureText: _hideSession,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  hintText: 'ألصق نص الجلسة هنا...',
                  prefixIcon: const Padding(
                    padding: EdgeInsets.only(bottom: 48),
                    child: Icon(Icons.lock_outline),
                  ),
                  suffixIcon: IconButton(
                    tooltip: _hideSession ? 'إظهار النص' : 'إخفاء النص',
                    onPressed: () => setState(() => _hideSession = !_hideSession),
                    icon: Icon(_hideSession ? Icons.visibility : Icons.visibility_off),
                  ),
                ),
              ),
              if (_hasSavedSession) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.verified_user_outlined, size: 17, color: Colors.greenAccent),
                    const SizedBox(width: 7),
                    const Expanded(child: Text('توجد جلسة محفوظة بشكل مشفّر على الجهاز', style: TextStyle(fontSize: 12))),
                    TextButton(
                      onPressed: _busy || _connected ? null : _deleteSavedSession,
                      child: const Text('حذف الجلسة'),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 22),
              SizedBox(
                height: 52,
                child: FilledButton.icon(
                  onPressed: _busy ? null : (_connected ? _disconnect : _connect),
                  icon: _busy
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(_connected ? Icons.link_off : Icons.link),
                  label: Text(_busy ? 'يرجى الانتظار...' : (_connected ? 'قطع الاتصال' : 'اتصال')),
                ),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B2A36),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _connected ? Colors.green : Colors.white12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(_connected ? Icons.check_circle_outline : Icons.info_outline,
                        color: _connected ? Colors.greenAccent : blue),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_status, style: const TextStyle(height: 1.5))),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'تنبيه أمني: جلسة Telethon تمنح حائزها إمكانية الوصول إلى حسابك. لا تشاركها مع أي شخص ولا تضعها في GitHub. تُحفظ البيانات محلياً عبر Android Keystore.',
                style: TextStyle(fontSize: 12, color: Colors.orangeAccent, height: 1.5),
              ),
              const SizedBox(height: 18),
              Text(
                'هذه نسخة أولية: نجاح اتصال MTProto لا يعني أن تسجيل الدخول والتحقق من الحساب اكتمل. واجهات المصادقة والمحادثات والرسائل غير مكتملة في المكتبة حالياً.',
                style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: .55), height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) => Text(
        title,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      );
}
