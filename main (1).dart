import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const supabaseUrl = 'https://punsmeiaqmoqiaaajksb.supabase.co';
const supabaseKey = 'sb_publishable_EyYDe4xgeOS2gOTUS9izCw_nk4QwNKL';

SupabaseClient get sb => Supabase.instance.client;
final FlutterLocalNotificationsPlugin notifications = FlutterLocalNotificationsPlugin();
final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.system);

void toast(BuildContext c, String m, {bool error = false}) {
  if (!c.mounted) return;
  ScaffoldMessenger.of(c).showSnackBar(
    SnackBar(
      content: Text(m),
      behavior: SnackBarBehavior.floating,
      backgroundColor: error ? Theme.of(c).colorScheme.error : null,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

String ym(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

Future<void> initNotifications() async {
  const android = AndroidInitializationSettings('@mipmap/ic_launcher');
  const settings = InitializationSettings(android: android);
  await notifications.initialize(settings: settings);
  await notifications
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
      ?.requestNotificationsPermission();
}

Future<void> showLocalNotification(String title, String body) async {
  const details = NotificationDetails(
    android: AndroidNotificationDetails(
      'ev_isleri_channel',
      'Ev İşleri Bildirimleri',
      channelDescription: 'Yeni görev ve onay bildirimleri',
      importance: Importance.max,
      priority: Priority.high,
    ),
  );
  await notifications.show(
    id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
    title: title,
    body: body,
    notificationDetails: details,
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final savedTheme = prefs.getString('theme_mode') ?? 'system';
  themeNotifier.value = savedTheme == 'dark'
      ? ThemeMode.dark
      : (savedTheme == 'light' ? ThemeMode.light : ThemeMode.system);

  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseKey);
  await initNotifications();
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (_, mode, _) => MaterialApp(
        title: 'Ev İşleri Yarışı',
        debugShowCheckedModeBanner: false,
        themeMode: mode,
        theme: ThemeData(
          colorSchemeSeed: const Color(0xFF0F8F7E),
          brightness: Brightness.light,
          useMaterial3: true,
          cardTheme: CardThemeData(
            elevation: 1,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
        ),
        darkTheme: ThemeData(
          colorSchemeSeed: const Color(0xFF0F8F7E),
          brightness: Brightness.dark,
          useMaterial3: true,
          cardTheme: CardThemeData(
            elevation: 1,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
        ),
        home: const Gate(),
      ),
    );
  }
}

class Gate extends StatelessWidget {
  const Gate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<AuthState>(
        stream: sb.auth.onAuthStateChange,
        builder: (_, _) =>
            sb.auth.currentSession == null ? const LoginPage() : const ProfileLoader(),
      );
}

// ---------------- Giriş / Kayıt ----------------
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController();
  final pass = TextEditingController();
  final name = TextEditingController();
  final code = TextEditingController();
  bool register = false, newFamily = true, busy = false;

  Future<void> go() async {
    final mail = email.text.trim();
    final pw = pass.text;
    if (mail.isEmpty || pw.length < 6) {
      toast(context, 'Geçerli bir e-posta ve en az 6 karakterli şifre gir.', error: true);
      return;
    }
    if (register && name.text.trim().isEmpty) {
      toast(context, 'Lütfen adını gir.', error: true);
      return;
    }
    if (register && !newFamily && code.text.trim().isEmpty) {
      toast(context, 'Lütfen ebeveynden aldığın aile kodunu gir.', error: true);
      return;
    }

    setState(() => busy = true);
    try {
      if (register) {
        await sb.auth.signUp(
          email: mail,
          password: pw,
          data: {
            'name': name.text.trim(),
            'family_code': newFamily ? '' : code.text.trim().toUpperCase(),
          },
        );
      } else {
        await sb.auth.signInWithPassword(email: mail, password: pw);
      }
    } on AuthException catch (e) {
      String msg = e.message;
      if (msg.toLowerCase().contains('already registered')) {
        msg = 'Bu e-posta adresiyle zaten bir hesap kayıtlı!';
      } else if (msg.toLowerCase().contains('invalid login')) {
        msg = 'E-posta veya şifre hatalı.';
      }
      if (mounted) toast(context, msg, error: true);
    } catch (e) {
      if (mounted) toast(context, 'İşlem başarısız: $e', error: true);
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    CircleAvatar(
                      radius: 36,
                      backgroundColor: cs.primaryContainer,
                      child: const Text('🏠', style: TextStyle(fontSize: 36)),
                    ),
                    const SizedBox(height: 12),
                    Text('Ev İşleri Yarışı',
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.bold)),
                    Text(
                      register ? 'Yeni hesap oluştur' : 'Aile hesabına giriş yap',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: cs.outline),
                    ),
                    const SizedBox(height: 20),
                    if (register) ...[
                      TextField(
                        controller: name,
                        decoration: const InputDecoration(
                          labelText: 'Adın',
                          prefixIcon: Icon(Icons.person_outline),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(
                                value: true,
                                icon: Icon(Icons.supervisor_account),
                                label: Text('Ebeveynim')),
                            ButtonSegment(
                                value: false,
                                icon: Icon(Icons.child_care),
                                label: Text('Çocuğum')),
                          ],
                          selected: {newFamily},
                          onSelectionChanged: (s) => setState(() => newFamily = s.first),
                        ),
                      ),
                      if (!newFamily) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: code,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            labelText: 'Aile kodu (ebeveynden al)',
                            prefixIcon: Icon(Icons.key_outlined),
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'E-posta',
                        prefixIcon: Icon(Icons.email_outlined),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: pass,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Şifre (en az 6 karakter)',
                        prefixIcon: Icon(Icons.lock_outline),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton(
                        onPressed: busy ? null : go,
                        child: busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2))
                            : Text(register ? 'Kayıt Ol' : 'Giriş Yap'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => setState(() => register = !register),
                      child: Text(register ? 'Hesabım var, giriş yap' : 'Hesabım yok, kayıt ol'),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------- Profil yükleme ----------------
class ProfileLoader extends StatefulWidget {
  const ProfileLoader({super.key});
  @override
  State<ProfileLoader> createState() => _ProfileLoaderState();
}

class _ProfileLoaderState extends State<ProfileLoader> {
  late final Future<Map<String, dynamic>> future = load();

  Future<Map<String, dynamic>> load() async {
    final rows = List<Map<String, dynamic>>.from(await sb.from('profiles').select());
    final me = rows.firstWhere((p) => p['id'] == sb.auth.currentUser!.id);

    final nameCounts = <String, int>{};
    for (final p in rows) {
      final n = (p['name'] as String).trim();
      nameCounts[n] = (nameCounts[n] ?? 0) + 1;
    }
    final seen = <String, int>{};
    final names = <String, String>{};
    for (final p in rows) {
      final id = p['id'] as String;
      final rawName = (p['name'] as String).trim();
      if ((nameCounts[rawName] ?? 0) > 1) {
        seen[rawName] = (seen[rawName] ?? 0) + 1;
        names[id] = '$rawName #${seen[rawName]}';
      } else {
        names[id] = rawName;
      }
    }

    return {'me': me, 'names': names, 'members': rows};
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
        future: future,
        builder: (context, s) {
          if (s.hasError) {
            return Scaffold(
              body: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('Profil yüklenemedi: ${s.error}'),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: () => sb.auth.signOut(), child: const Text('Çıkış yap')),
                ]),
              ),
            );
          }
          if (!s.hasData) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return Home(
            me: s.data!['me'] as Map<String, dynamic>,
            names: Map<String, String>.from(s.data!['names'] as Map),
            members: List<Map<String, dynamic>>.from(s.data!['members'] as List),
          );
        },
      );
}

// ---------------- Ana ekran ----------------
class Home extends StatefulWidget {
  final Map<String, dynamic> me;
  final Map<String, String> names;
  final List<Map<String, dynamic>> members;
  const Home({super.key, required this.me, required this.names, required this.members});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  late Stream<List<Map<String, dynamic>>> tasksStream;
  DateTime month = DateTime.now();
  bool busy = false;
  Set<String>? knownTaskIds;
  Set<String>? knownPendingIds;

  bool get isParent => widget.me['role'] == 'anne';
  String get myId => sb.auth.currentUser!.id;
  String nameOf(String? id) =>
      id == null ? '' : (id == myId ? 'Ben' : (widget.names[id] ?? 'Üye'));

  @override
  void initState() {
    super.initState();
    _initStream();
    _cleanupExpiredPhotos();
  }

  void _initStream() {
    tasksStream = sb
        .from('tasks')
        .stream(primaryKey: ['id'])
        .eq('family_code', widget.me['family_code'])
        .order('created_at', ascending: false);
  }

  Future<void> _cleanupExpiredPhotos() async {
    try {
      final res = await sb.rpc('cleanup_expired_photos');
      if (res is List && res.isNotEmpty) {
        final paths = res
            .map((e) => (e as Map)['deleted_path']?.toString())
            .whereType<String>()
            .where((p) => p.isNotEmpty)
            .toList();
        if (paths.isNotEmpty) {
          await sb.storage.from('photos').remove(paths);
        }
      }
    } catch (_) {}
  }

  void _checkNotifications(List<Map<String, dynamic>> all) {
    final currentOpenIds = all.where((t) => t['status'] == 'open').map((t) => t['id'] as String).toSet();
    final currentPendingIds = all.where((t) => t['status'] == 'pending').map((t) => t['id'] as String).toSet();

    if (knownTaskIds != null && !isParent) {
      final newTasks = all.where((t) =>
          t['status'] == 'open' &&
          !knownTaskIds!.contains(t['id']) &&
          t['rejected'] != true);
      for (final t in newTasks) {
        showLocalNotification(
          'Yeni Görev Eklendi! 🧹',
          '${t['title']} (${t['points']} puan)',
        );
      }
    }

    if (knownPendingIds != null && isParent) {
      final newPending = all.where((t) =>
          t['status'] == 'pending' && !knownPendingIds!.contains(t['id']));
      for (final t in newPending) {
        showLocalNotification(
          'Onay Bekleyen Görev 📸',
          '${nameOf(t['done_by'])}: ${t['title']}',
        );
      }
    }

    knownTaskIds = currentOpenIds;
    knownPendingIds = currentPendingIds;
  }

  Future<void> _changeTheme(ThemeMode mode) async {
    themeNotifier.value = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'theme_mode',
      mode == ThemeMode.dark ? 'dark' : (mode == ThemeMode.light ? 'light' : 'system'),
    );
  }

  Future<void> addDialog() async {
    final t = TextEditingController();
    final p = TextEditingController(text: '5');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Yeni Görev Ekle'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: t,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Görev adı',
              hintText: 'Örn: Odanı topla',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: p,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Puan',
              border: OutlineInputBorder(),
            ),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Ekle')),
        ],
      ),
    );
    if (ok != true || t.text.trim().isEmpty) return;
    try {
      await sb.from('tasks').insert({
        'family_code': widget.me['family_code'],
        'title': t.text.trim(),
        'points': int.tryParse(p.text) ?? 5,
      });
      if (mounted) toast(context, 'Görev eklendi!');
    } catch (e) {
      if (mounted) toast(context, 'Görev eklenemedi: $e', error: true);
    }
  }

  Future<void> submit(Map<String, dynamic> t) async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 800,
      imageQuality: 65,
    );
    if (x == null) return;
    setState(() => busy = true);
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final localDir = Directory('${appDir.path}/gorev_fotograflari');
      if (!await localDir.exists()) {
        await localDir.create(recursive: true);
      }
      final fileName = '${t['id']}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final localFile = await File(x.path).copy('${localDir.path}/$fileName');

      final storagePath = '${widget.me['family_code']}/$fileName';
      await sb.storage.from('photos').upload(storagePath, localFile);

      final expiresAt = DateTime.now().toUtc().add(const Duration(hours: 24)).toIso8601String();

      await sb.from('tasks').update({
        'status': 'pending',
        'done_by': myId,
        'photo_path': storagePath,
        'photo_expires_at': expiresAt,
        'keep_photo': false,
        'rejected': false,
        'reject_reason': null,
      }).eq('id', t['id']);

      if (mounted) toast(context, 'Cihazına kaydedildi ve ebeveyn onayına gönderildi!');
    } catch (e) {
      if (mounted) toast(context, 'Gönderilemedi: $e', error: true);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> approve(Map<String, dynamic> t) async {
    setState(() => busy = true);
    try {
      await sb.from('tasks').update({
        'status': 'approved',
        'approved_month': ym(DateTime.now()),
        'rejected': false,
        'reject_reason': null,
      }).eq('id', t['id']);
      if (mounted) toast(context, 'Görev onaylandı, puan eklendi!');
    } catch (e) {
      if (mounted) toast(context, 'Onaylama hatası: $e', error: true);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> reject(Map<String, dynamic> t) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Görevi Reddet'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Neden reddedildiğini yazarsan çocuk düzeltebilir:'),
          const SizedBox(height: 12),
          TextField(
            controller: reasonCtrl,
            autofocus: true,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Reddetme nedeni',
              hintText: 'Örn: Masa üzeri tam toplanmamış',
              border: OutlineInputBorder(),
            ),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('İptal')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Reddet'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => busy = true);
    try {
      final reason = reasonCtrl.text.trim().isEmpty
          ? 'Ebeveyn tarafından reddedildi'
          : reasonCtrl.text.trim();

      if (t['photo_path'] != null && t['keep_photo'] != true) {
        try {
          await sb.storage.from('photos').remove([t['photo_path']]);
        } catch (_) {}
      }

      await sb.from('tasks').update({
        'status': 'open',
        'done_by': null,
        'photo_path': t['keep_photo'] == true ? t['photo_path'] : null,
        'photo_expires_at': null,
        'rejected': true,
        'reject_reason': reason,
      }).eq('id', t['id']);

      if (mounted) toast(context, 'Görev reddedildi ve tekrar açıldı.');
    } catch (e) {
      if (mounted) toast(context, 'Reddetme hatası: $e', error: true);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> toggleKeepPhoto(Map<String, dynamic> t) async {
    final nextVal = !(t['keep_photo'] == true);
    try {
      await sb.from('tasks').update({
        'keep_photo': nextVal,
        'photo_expires_at': nextVal
            ? null
            : DateTime.now().toUtc().add(const Duration(hours: 24)).toIso8601String(),
      }).eq('id', t['id']);
      if (mounted) {
        toast(
          context,
          nextVal
              ? 'Fotoğraf kalıcı olarak saklandı (24 saatte silinmeyecek).'
              : 'Kalıcı saklama kaldırıldı (24 saat sonra silinecek).',
        );
      }
    } catch (e) {
      if (mounted) toast(context, 'İşlem başarısız: $e', error: true);
    }
  }

  Future<void> remove(Map<String, dynamic> t) async {
    try {
      if (t['photo_path'] != null) {
        try {
          await sb.storage.from('photos').remove([t['photo_path']]);
        } catch (_) {}
      }
      await sb.from('tasks').delete().eq('id', t['id']);
      if (mounted) toast(context, 'Görev silindi.');
    } catch (e) {
      if (mounted) toast(context, 'Silinemedi: $e', error: true);
    }
  }

  Widget heading(String s, IconData icon) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Row(children: [
          Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Text(s,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold)),
        ]),
      );

  Widget empty(String s) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Icon(Icons.info_outline, color: Theme.of(context).colorScheme.outline),
            const SizedBox(width: 12),
            Expanded(child: Text(s)),
          ]),
        ),
      );

  Widget pts(int p) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          '+$p puan',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 12,
            color: Theme.of(context).colorScheme.onPrimaryContainer,
          ),
        ),
      );

  Widget openCard(Map<String, dynamic> t) {
    final isRejected = t['rejected'] == true;
    final reason = t['reject_reason']?.toString();
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(
                t['title'],
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            pts(t['points']),
          ]),
          if (isRejected) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(children: [
                Icon(Icons.warning_amber_rounded,
                    size: 18, color: Theme.of(context).colorScheme.onErrorContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Reddedildi: ${reason ?? "Tekrar dene"}',
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ]),
            ),
          ],
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            if (isParent)
              TextButton.icon(
                onPressed: () => remove(t),
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Sil'),
              )
            else
              FilledButton.icon(
                onPressed: busy ? null : () => submit(t),
                icon: const Icon(Icons.photo_camera, size: 18),
                label: Text(isRejected ? 'Tekrar Çek & Gönder' : 'Yaptım'),
              ),
          ]),
        ]),
      ),
    );
  }

  Widget pendingCard(Map<String, dynamic> t) {
    final kept = t['keep_photo'] == true;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(
              radius: 16,
              child: Text(nameOf(t['done_by']).substring(0, 1).toUpperCase()),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t['title'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                Text(nameOf(t['done_by']),
                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline)),
              ]),
            ),
            pts(t['points']),
          ]),
          const SizedBox(height: 12),
          if (t['photo_path'] != null) ...[
            PhotoView(t['photo_path']),
            const SizedBox(height: 6),
            Row(children: [
              Icon(
                kept ? Icons.bookmark : Icons.timer_outlined,
                size: 16,
                color: kept ? Colors.amber.shade700 : Theme.of(context).colorScheme.outline,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  kept ? 'Kalıcı anı olarak saklandı' : 'Sunucudan 24 saat sonra silinecek',
                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
                ),
              ),
              TextButton.icon(
                onPressed: () => toggleKeepPhoto(t),
                icon: Icon(kept ? Icons.bookmark : Icons.bookmark_border, size: 18),
                label: Text(kept ? 'Saklandı' : 'Fotoğrafı Sakla'),
              ),
            ]),
          ],
          const Divider(),
          if (isParent)
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              OutlinedButton.icon(
                onPressed: busy ? null : () => reject(t),
                icon: const Icon(Icons.close, size: 18),
                label: const Text('Reddet'),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: busy ? null : () => approve(t),
                icon: const Icon(Icons.check, size: 18),
                label: const Text('Onayla'),
              ),
            ])
          else
            Row(children: [
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 8),
              Text('Ebeveyn onayı bekleniyor…',
                  style: TextStyle(color: Theme.of(context).colorScheme.outline)),
            ]),
        ]),
      ),
    );
  }

  Widget board(List<Map<String, dynamic>> all) {
    final m = ym(month);
    final sums = <String, int>{};
    for (final t in all) {
      if (t['status'] == 'approved' && t['approved_month'] == m && t['done_by'] != null) {
        final id = t['done_by'] as String;
        sums[id] = (sums[id] ?? 0) + (t['points'] as int);
      }
    }
    final list = sums.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final top = list.isEmpty ? 1 : list.first.value;
    final savedPhotos = all.where((t) => t['keep_photo'] == true && t['photo_path'] != null).toList();

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: heading('Puan Tablosu', Icons.emoji_events_outlined)),
        IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: () => setState(() => month = DateTime(month.year, month.month - 1))),
        Text(m, style: const TextStyle(fontWeight: FontWeight.w600)),
        IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: () => setState(() => month = DateTime(month.year, month.month + 1))),
      ]),
      if (list.isEmpty) empty('Bu ay henüz onaylanmış görev yok.'),
      if (list.isNotEmpty)
        Card(
          color: Colors.amber.shade200,
          child: ListTile(
            leading: const Text('🏆', style: TextStyle(fontSize: 28)),
            title: Text('Ayın Lideri: ${nameOf(list.first.key)}',
                style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black87)),
            subtitle:
                Text('${list.first.value} puan topladı', style: const TextStyle(color: Colors.black87)),
          ),
        ),
      for (var i = 0; i < list.length; i++)
        Card(
          margin: const EdgeInsets.only(top: 8),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(children: [
              Row(children: [
                CircleAvatar(
                  radius: 13,
                  child: Text('${i + 1}', style: const TextStyle(fontSize: 12)),
                ),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(nameOf(list[i].key),
                        style: const TextStyle(fontWeight: FontWeight.w600))),
                Text('${list[i].value} puan', style: const TextStyle(fontWeight: FontWeight.bold)),
              ]),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(value: list[i].value / top, minHeight: 8),
              ),
            ]),
          ),
        ),
      if (savedPhotos.isNotEmpty) ...[
        heading('Saklanan Anı Fotoğrafları (${savedPhotos.length})', Icons.photo_library_outlined),
        ...savedPhotos.map((t) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Text('${t['title']} • ${nameOf(t['done_by'])}',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    IconButton(
                      tooltip: 'Kalıcı saklamayı kaldır',
                      icon: const Icon(Icons.bookmark, color: Colors.amber),
                      onPressed: () => toggleKeepPhoto(t),
                    ),
                  ]),
                  PhotoView(t['photo_path']),
                ]),
              ),
            )),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(isParent ? '🏠 Ebeveyn Paneli' : '🏠 ${widget.me['name']}'),
        actions: [
          PopupMenuButton<ThemeMode>(
            tooltip: 'Tema Seç',
            icon: const Icon(Icons.brightness_6_outlined),
            onSelected: _changeTheme,
            itemBuilder: (_) => const [
              PopupMenuItem(value: ThemeMode.system, child: Text('Sistem Teması')),
              PopupMenuItem(value: ThemeMode.light, child: Text('Açık Tema')),
              PopupMenuItem(value: ThemeMode.dark, child: Text('Koyu Tema')),
            ],
          ),
          IconButton(
            tooltip: 'Çıkış Yap',
            icon: const Icon(Icons.logout),
            onPressed: () => sb.auth.signOut(),
          ),
        ],
      ),
      floatingActionButton: isParent
          ? FloatingActionButton.extended(
              onPressed: addDialog,
              icon: const Icon(Icons.add),
              label: const Text('Görev Ekle'),
            )
          : null,
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: tasksStream,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Hata: ${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final all = snap.data!;
          WidgetsBinding.instance.addPostFrameCallback((_) => _checkNotifications(all));

          final open = all.where((t) => t['status'] == 'open').toList();
          final pending = all
              .where((t) => t['status'] == 'pending' && (isParent || t['done_by'] == myId))
              .toList();

          return RefreshIndicator(
            onRefresh: () async {
              await _cleanupExpiredPhotos();
              setState(() => _initStream());
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 96),
              children: [
                if (isParent)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.family_restroom),
                      title: Text('Aile Kodu: ${widget.me['family_code']}',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('Aile üyeleri: ${widget.names.values.join(', ')}'),
                      trailing: IconButton(
                        tooltip: 'Kodu Kopyala',
                        icon: const Icon(Icons.copy),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: widget.me['family_code']));
                          toast(context, 'Aile kodu kopyalandı!');
                        },
                      ),
                    ),
                  ),
                if (isParent) ...[
                  heading('Onay Bekleyenler (${pending.length})', Icons.pending_actions),
                  if (pending.isEmpty) empty('Şu an onay bekleyen görev yok.'),
                  ...pending.map(pendingCard),
                ],
                heading(
                  '${isParent ? 'Açık Görevler' : 'Yapılacak Görevler'} (${open.length})',
                  Icons.checklist_rounded,
                ),
                if (open.isEmpty) empty('Şu an açık görev yok.'),
                ...open.map(openCard),
                if (!isParent && pending.isNotEmpty) ...[
                  heading('Onay Bekleyenlerim (${pending.length})', Icons.hourglass_top),
                  ...pending.map(pendingCard),
                ],
                board(all),
              ],
            ),
          );
        },
      ),
    );
  }
}

class PhotoView extends StatelessWidget {
  final String path;
  const PhotoView(this.path, {super.key});
  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
        future: sb.storage.from('photos').createSignedUrl(path, 3600),
        builder: (_, s) {
          if (s.hasError) {
            return Container(
              height: 100,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text('Fotoğraf süresi dolmuş veya kaldırılmış'),
            );
          }
          if (!s.hasData) {
            return const SizedBox(height: 180, child: Center(child: CircularProgressIndicator()));
          }
          return ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(s.data!, height: 220, width: double.infinity, fit: BoxFit.cover),
          );
        },
      );
}
