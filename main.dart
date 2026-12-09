import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Supabase > Project Settings > API sayfasından kopyala
const supabaseUrl = 'https://punsmeiaqmoqiaaajksb.supabase.co';
const supabaseKey = 'sb_publishable_EyYDe4xgeOS2gOTUS9izCw_nk4QwNKL';

SupabaseClient get sb => Supabase.instance.client;

final themeMode = ValueNotifier<ThemeMode>(ThemeMode.system);
bool notifOn = true;
final _fln = FlutterLocalNotificationsPlugin();

const _months = [
  'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
  'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'
];

void toast(BuildContext c, String m) {
  final s = ScaffoldMessenger.of(c);
  s.hideCurrentSnackBar();
  s.showSnackBar(SnackBar(content: Text(m), behavior: SnackBarBehavior.floating));
}

String ym(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';
String monthLabel(DateTime d) => '${_months[d.month - 1]} ${d.year}';

String ymLabel(String? s) {
  if (s == null) return '';
  final p = s.split('-');
  if (p.length != 2) return s;
  final m = int.tryParse(p[1]);
  if (m == null || m < 1 || m > 12) return s;
  return '${_months[m - 1]} ${p[0]}';
}

int pointsOf(Map<String, dynamic> t) => (t['points'] as num).toInt();

String initialOf(String s) {
  final t = s.trim();
  if (t.isEmpty) return '?';
  final c = String.fromCharCode(t.runes.first);
  return c == 'i' ? 'İ' : c.toUpperCase();
}

String trErr(Object e) {
  final m = e is AuthException ? e.message : e.toString();
  final l = m.toLowerCase();
  if (l.contains('already registered') || l.contains('already been registered')) {
    return 'Bu e-posta ile zaten bir hesap var. Giriş yapmayı dene.';
  }
  if (l.contains('invalid login')) return 'E-posta veya şifre hatalı.';
  if (l.contains('database error saving new user') || l.contains('aile kodu')) {
    return 'Kayıt yapılamadı. Aile kodu geçersiz olabilir.';
  }
  if (l.contains('email not confirmed')) {
    return 'E-postanı onaylaman gerekiyor. Gelen kutunu kontrol et.';
  }
  if (l.contains('rate limit')) return 'Çok fazla deneme yapıldı, biraz bekle.';
  if (l.contains('socket') || l.contains('failed host lookup') || l.contains('network')) {
    return 'İnternet bağlantısı yok gibi görünüyor.';
  }
  return m;
}

// ---------------- Yerel fotoğraf (cihazda saklanır) ----------------
Future<File> localPhoto(String taskId) async {
  final dir = await getApplicationDocumentsDirectory();
  final d = Directory('${dir.path}/photos');
  if (!await d.exists()) await d.create(recursive: true);
  return File('${d.path}/$taskId.jpg');
}

Future<File?> localIfExists(String taskId) async {
  if (kIsWeb) return null;
  try {
    final f = await localPhoto(taskId);
    return await f.exists() ? f : null;
  } catch (_) {
    return null;
  }
}

Future<void> saveLocalCopy(String srcPath, String taskId) async {
  if (kIsWeb) return;
  try {
    final f = await localPhoto(taskId);
    await File(srcPath).copy(f.path);
  } catch (_) {}
}

Future<void> dropPhoto(String? path) async {
  if (path == null) return;
  try {
    await sb.storage.from('photos').remove([path]);
  } catch (_) {}
}

// ---------------- Bildirimler ----------------
Future<void> initNotifications() async {
  if (kIsWeb) return;
  const init = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'));
  await _fln.initialize(init);
}

Future<void> askNotifPermission() async {
  if (kIsWeb) return;
  try {
    await _fln
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  } catch (_) {}
}

Future<void> notify(int id, String title, String body) async {
  if (!notifOn || kIsWeb) return;
  try {
    await _fln.show(
      id,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'gorevler',
          'Görev bildirimleri',
          channelDescription: 'Yeni görev ve onay bildirimleri',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  } catch (_) {}
}

int nid(Object? id) => id.toString().hashCode & 0x7fffffff;

// ---------------- Başlangıç ----------------
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseKey);
  try {
    final prefs = await SharedPreferences.getInstance();
    final i = (prefs.getInt('theme') ?? 0).clamp(0, 2);
    themeMode.value = ThemeMode.values[i];
    notifOn = prefs.getBool('notif') ?? true;
    await initNotifications();
  } catch (_) {}
  runApp(const App());
}

ThemeData buildTheme(Brightness b) => ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F8F7E), brightness: b),
    );

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
        valueListenable: themeMode,
        builder: (_, m, __) => MaterialApp(
          title: 'Ev İşleri Yarışı',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: m,
          home: const Gate(),
        ),
      );
}

class Gate extends StatelessWidget {
  const Gate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<AuthState>(
        stream: sb.auth.onAuthStateChange,
        builder: (_, __) =>
            sb.auth.currentSession == null ? const LoginPage() : const ProfileLoader(),
      );
}

// ---------------- Ortak parçalar ----------------
Widget panel(BuildContext context,
    {required Widget child,
    Color? color,
    EdgeInsetsGeometry padding = const EdgeInsets.all(14)}) {
  final cs = Theme.of(context).colorScheme;
  return Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: padding,
    decoration: BoxDecoration(
      color: color ?? cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
    ),
    child: child,
  );
}

class Avatar extends StatelessWidget {
  final String name;
  final double size;
  const Avatar(this.name, {super.key, this.size = 40});
  static const _palette = [
    Color(0xFF0F8F7E),
    Color(0xFF5B7CFA),
    Color(0xFFE5735B),
    Color(0xFF9B6BD6),
    Color(0xFFD99A1E),
    Color(0xFF3FA0C9),
  ];
  @override
  Widget build(BuildContext context) {
    final sum = name.runes.fold<int>(0, (a, b) => a + b);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: _palette[sum % _palette.length], shape: BoxShape.circle),
      child: Text(initialOf(name),
          style: TextStyle(
              color: Colors.white, fontWeight: FontWeight.bold, fontSize: size * 0.45)),
    );
  }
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
  bool register = false, newFamily = true, busy = false, hide = true;

  @override
  void dispose() {
    email.dispose();
    pass.dispose();
    name.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> go() async {
    final mail = email.text.trim().toLowerCase();
    if (!mail.contains('@') || !mail.contains('.')) {
      toast(context, 'Geçerli bir e-posta gir.');
      return;
    }
    if (pass.text.length < 6) {
      toast(context, 'Şifre en az 6 karakter olmalı.');
      return;
    }
    if (register && name.text.trim().isEmpty) {
      toast(context, 'Adını yaz.');
      return;
    }
    if (register && !newFamily && code.text.trim().isEmpty) {
      toast(context, 'Ebeveyninden aldığın aile kodunu yaz.');
      return;
    }
    setState(() => busy = true);
    try {
      if (register) {
        final res = await sb.auth.signUp(
          email: mail,
          password: pass.text,
          data: {'name': name.text.trim(), 'family_code': newFamily ? '' : code.text.trim()},
        );
        final u = res.user;
        if (u != null && (u.identities?.isEmpty ?? false)) {
          if (mounted) {
            toast(context, 'Bu e-posta ile zaten bir hesap var. Giriş yapmayı dene.');
            setState(() => register = false);
          }
        } else if (res.session == null) {
          if (mounted) {
            toast(context, 'Kayıt tamam! E-postandaki bağlantıyla hesabı onayla, sonra giriş yap.');
            setState(() => register = false);
          }
        }
      } else {
        await sb.auth.signInWithPassword(email: mail, password: pass.text);
      }
    } catch (e) {
      if (mounted) toast(context, trErr(e));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 88,
                  height: 88,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: cs.primaryContainer, shape: BoxShape.circle),
                  child: const Text('🏠', style: TextStyle(fontSize: 44)),
                ),
                const SizedBox(height: 16),
                Text('Ev İşleri Yarışı',
                    style: tt.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(register ? 'Yeni hesap oluştur' : 'Tekrar hoş geldin',
                    style: tt.bodyLarge?.copyWith(color: cs.onSurfaceVariant)),
                const SizedBox(height: 24),
                panel(
                  context,
                  padding: const EdgeInsets.all(18),
                  child: Column(children: [
                    if (register) ...[
                      TextField(
                        controller: name,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                            labelText: 'Adın',
                            prefixIcon: Icon(Icons.person_outline),
                            border: OutlineInputBorder()),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(value: true, label: Text('Ebeveynim')),
                            ButtonSegment(value: false, label: Text('Çocuğum')),
                          ],
                          selected: {newFamily},
                          onSelectionChanged: (s) => setState(() => newFamily = s.first),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (newFamily)
                        Text('Ebeveyn olarak kayıt olunca sana bir aile kodu verilir. Çocuklar bu kodla katılır.',
                            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                      if (!newFamily)
                        TextField(
                          controller: code,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                              labelText: 'Aile kodu (ebeveynden al)',
                              prefixIcon: Icon(Icons.key),
                              border: OutlineInputBorder()),
                        ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      decoration: const InputDecoration(
                          labelText: 'E-posta',
                          prefixIcon: Icon(Icons.mail_outline),
                          border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: pass,
                      obscureText: hide,
                      decoration: InputDecoration(
                        labelText: 'Şifre (en az 6 karakter)',
                        prefixIcon: const Icon(Icons.lock_outline),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(hide ? Icons.visibility_off : Icons.visibility),
                          onPressed: () => setState(() => hide = !hide),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton(
                        onPressed: busy ? null : go,
                        child: busy
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2.5))
                            : Text(register ? 'Kayıt ol' : 'Giriş yap'),
                      ),
                    ),
                  ]),
                ),
                TextButton(
                    onPressed: () => setState(() => register = !register),
                    child: Text(register ? 'Hesabım var, giriş yap' : 'Hesabım yok, kayıt ol')),
              ]),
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
  late Future<Map<String, dynamic>> future = load();

  Future<Map<String, dynamic>> load() async {
    final rows = List<Map<String, dynamic>>.from(await sb.from('profiles').select());
    final uid = sb.auth.currentUser!.id;
    final me = rows.firstWhere((p) => p['id'] == uid,
        orElse: () => throw 'Profilin bulunamadı. Çıkış yapıp tekrar dene.');
    rows.sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
    // Aynı isimli kişileri ayırt etmek için "Ali (1)", "Ali (2)" gibi göster
    final count = <String, int>{};
    for (final p in rows) {
      final n = (p['name'] as String).trim();
      count[n] = (count[n] ?? 0) + 1;
    }
    final seen = <String, int>{};
    final names = <String, String>{};
    for (final p in rows) {
      final n = (p['name'] as String).trim();
      final k = (seen[n] ?? 0) + 1;
      seen[n] = k;
      names[p['id'] as String] = (count[n] ?? 1) > 1 ? '$n ($k)' : n;
    }
    return {
      'me': me,
      'names': names,
      'kids': [
        for (final p in rows)
          if (p['role'] == 'cocuk') p['id'] as String
      ],
    };
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
        future: future,
        builder: (context, s) {
          if (s.hasError) {
            return Scaffold(
                body: Center(
                    child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('Profil yüklenemedi: ${s.error}', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(
                    onPressed: () => setState(() => future = load()),
                    child: const Text('Tekrar dene')),
                TextButton(onPressed: () => sb.auth.signOut(), child: const Text('Çıkış yap')),
              ]),
            )));
          }
          if (!s.hasData) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return Home(
            me: s.data!['me'] as Map<String, dynamic>,
            names: Map<String, String>.from(s.data!['names'] as Map),
            kids: List<String>.from(s.data!['kids'] as List),
            email: sb.auth.currentUser?.email ?? '',
          );
        },
      );
}

// ---------------- Ana ekran ----------------
class Home extends StatefulWidget {
  final Map<String, dynamic> me;
  final Map<String, String> names;
  final List<String> kids;
  final String email;
  const Home(
      {super.key,
      required this.me,
      required this.names,
      required this.kids,
      required this.email});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<Map<String, dynamic>> all = [];
  bool loading = true, busy = false, caught = false;
  String? error;
  int tab = 0;
  DateTime month = DateTime.now();
  RealtimeChannel? ch;

  bool get isMom => widget.me['role'] == 'anne';
  String get myId => sb.auth.currentUser!.id;
  String get myName => widget.me['name'] as String;
  String display(String? id) => id == null ? '' : (widget.names[id] ?? 'Çocuk');
  String nameOf(String? id) => id == myId ? 'Ben' : display(id);

  List<Map<String, dynamic>> get open => all.where((t) => t['status'] == 'open').toList();
  List<Map<String, dynamic>> get pending => all
      .where((t) => t['status'] == 'pending' && (isMom || t['done_by'] == myId))
      .toList();
  List<Map<String, dynamic>> get history => all
      .where((t) => t['status'] == 'approved' && (isMom || t['done_by'] == myId))
      .take(20)
      .toList();

  @override
  void initState() {
    super.initState();
    load();
    ch = sb
        .channel('tasks-${widget.me['family_code']}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'tasks',
          callback: onChange,
        )
        .subscribe();
    askNotifPermission();
  }

  @override
  void dispose() {
    if (ch != null) sb.removeChannel(ch!);
    super.dispose();
  }

  Future<void> load() async {
    try {
      final rows = await sb.from('tasks').select().order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        all = List<Map<String, dynamic>>.from(rows);
        loading = false;
        error = null;
      });
      if (!caught) {
        caught = true;
        catchUp();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          error = trErr(e);
        });
      }
    }
  }

  void onChange(PostgresChangePayload p) {
    load();
    final n = p.newRecord;
    if (n.isEmpty) return;
    if (p.eventType == PostgresChangeEvent.insert) {
      if (!isMom) notify(nid(n['id']), 'Yeni görev 📝', '${n['title']} • ${n['points']} puan');
    } else if (p.eventType == PostgresChangeEvent.update) {
      final st = n['status'];
      if (isMom && st == 'pending') {
        notify(nid(n['id']), 'Onay bekliyor 📸',
            '${display(n['done_by'] as String?)} "${n['title']}" işini gönderdi.');
      } else if (!isMom && n['done_by'] == myId) {
        if (st == 'approved') {
          notify(nid(n['id']), 'Onaylandı 🎉', '"${n['title']}" için +${n['points']} puan kazandın!');
        } else if (st == 'open' && n['rejected'] == true) {
          notify(nid(n['id']), 'Reddedildi',
              '"${n['title']}": ${n['reject_reason'] ?? 'Sebep belirtilmedi'}');
        }
      }
    }
  }

  // Uygulama kapalıyken olanları açılışta bildir
  Future<void> catchUp() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'seen_$myId';
      final last = DateTime.tryParse(prefs.getString(key) ?? '');
      if (isMom) {
        final n = all.where((t) => t['status'] == 'pending').length;
        if (n > 0) await notify(1, 'Onay bekleyen işler 📸', '$n iş onayını bekliyor.');
      } else if (last != null) {
        final n = all.where((t) {
          final c = DateTime.tryParse('${t['created_at']}');
          return t['status'] == 'open' && c != null && c.isAfter(last);
        }).length;
        if (n > 0) await notify(2, 'Yeni görevler 📝', '$n yeni görev var.');
      }
      await prefs.setString(key, DateTime.now().toUtc().toIso8601String());
    } catch (_) {}
  }

  Future<bool> confirm(String title, String body, String yes) async =>
      (await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
          ],
        ),
      )) ??
      false;

  Future<void> addDialog() async {
    final t = TextEditingController();
    final p = TextEditingController(text: '5');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: const Text('Yeni görev'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: t,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration:
                    const InputDecoration(labelText: 'Görev', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: p,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Puan (1-1000)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final v in [5, 10, 20, 50])
                  ActionChip(label: Text('$v'), onPressed: () => setS(() => p.text = '$v')),
              ]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('İptal')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Ekle')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final title = t.text.trim();
    final pts = int.tryParse(p.text.trim());
    if (title.isEmpty || pts == null || pts < 1 || pts > 1000) {
      if (mounted) toast(context, 'Görev adını yaz ve puanı 1-1000 arası gir.');
      return;
    }
    try {
      await sb.from('tasks').insert({
        'family_code': widget.me['family_code'],
        'title': title,
        'points': pts,
      });
      await load();
      if (mounted) toast(context, 'Görev eklendi.');
    } catch (e) {
      if (mounted) toast(context, 'Görev eklenemedi: ${trErr(e)}');
    }
  }

  Future<void> submit(Map<String, dynamic> t) async {
    final x = await ImagePicker()
        .pickImage(source: ImageSource.camera, maxWidth: 720, imageQuality: 55);
    if (x == null) return;
    setState(() => busy = true);
    try {
      final bytes = await x.readAsBytes();
      final path =
          '${widget.me['family_code']}/${t['id']}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      await sb.storage.from('photos').uploadBinary(path, bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'));
      final res = await sb
          .from('tasks')
          .update({
            'status': 'pending',
            'done_by': myId,
            'photo_path': path,
            'rejected': false,
            'reject_reason': null,
          })
          .eq('id', t['id'])
          .eq('status', 'open')
          .select();
      if (res.isEmpty) {
        await dropPhoto(path);
        if (mounted) toast(context, 'Bu görevi başka biri almış olabilir. Liste yenilendi.');
      } else {
        await saveLocalCopy(x.path, '${t['id']}');
        if (mounted) toast(context, 'Gönderildi! Ebeveyn onayı bekleniyor.');
      }
    } catch (e) {
      if (mounted) toast(context, 'Gönderilemedi: ${trErr(e)}');
    }
    await load();
    if (mounted) setState(() => busy = false);
  }

  Future<void> approve(Map<String, dynamic> t) async {
    try {
      final res = await sb
          .from('tasks')
          .update({
            'status': 'approved',
            'approved_month': ym(DateTime.now()),
            'photo_path': null,
          })
          .eq('id', t['id'])
          .eq('status', 'pending')
          .select();
      if (res.isEmpty) throw 'Güncelleme yapılamadı (yetki ya da durum değişmiş).';
      await dropPhoto(t['photo_path'] as String?);
      if (mounted) {
        toast(context, 'Onaylandı! ${display(t['done_by'] as String?)} +${pointsOf(t)} puan kazandı.');
      }
    } catch (e) {
      if (mounted) toast(context, 'Onaylanamadı: ${trErr(e)}');
    }
    await load();
  }

  Future<String?> askReason() {
    final c = TextEditingController();
    String? err;
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Neden reddediyorsun?'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: c,
                autofocus: true,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                    hintText: 'Örn: Fotoğrafta iş bitmemiş görünüyor',
                    errorText: err,
                    border: const OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final r in ['Yarım kalmış', 'Fotoğraf net değil', 'Yanlış iş'])
                  ActionChip(label: Text(r), onPressed: () => setS(() => c.text = r)),
              ]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
            FilledButton(
              onPressed: () {
                final v = c.text.trim();
                if (v.isEmpty) {
                  setS(() => err = 'Lütfen bir sebep yaz');
                  return;
                }
                Navigator.pop(ctx, v);
              },
              child: const Text('Reddet'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> reject(Map<String, dynamic> t) async {
    final reason = await askReason();
    if (reason == null) return;
    try {
      final res = await sb
          .from('tasks')
          .update({
            'status': 'open',
            'rejected': true,
            'reject_reason': reason,
            'photo_path': null,
          })
          .eq('id', t['id'])
          .eq('status', 'pending')
          .select();
      if (res.isEmpty) throw 'Güncelleme yapılamadı (yetki ya da durum değişmiş).';
      await dropPhoto(t['photo_path'] as String?);
      if (mounted) toast(context, 'Reddedildi. Çocuk sebebi görecek.');
    } catch (e) {
      if (mounted) toast(context, 'Reddedilemedi: ${trErr(e)}');
    }
    await load();
  }

  Future<void> remove(Map<String, dynamic> t) async {
    final ok = await confirm('Görev silinsin mi?', '"${t['title']}" silinecek.', 'Sil');
    if (!ok) return;
    try {
      final r = await sb.from('tasks').delete().eq('id', t['id']).select();
      if (r.isEmpty) throw 'Silme izni yok.';
      await dropPhoto(t['photo_path'] as String?);
    } catch (e) {
      if (mounted) toast(context, 'Silinemedi: ${trErr(e)}');
    }
    await load();
  }

  // ---------- küçük parçalar ----------
  Widget section(String s, [int? n]) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
        child: Text(n == null ? s : '$s ($n)',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.bold)),
      );

  Widget emptyBox(String s) => panel(context,
      padding: const EdgeInsets.all(20),
      child: Center(
          child: Text(s,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))));

  Widget pts(int p) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration:
          BoxDecoration(color: cs.tertiaryContainer, borderRadius: BorderRadius.circular(20)),
      child: Text('⭐ $p',
          style: TextStyle(fontWeight: FontWeight.bold, color: cs.onTertiaryContainer)),
    );
  }

  Widget hero(String title, String sub) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
            colors: [cs.primaryContainer, cs.secondaryContainer],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold, color: cs.onPrimaryContainer)),
            const SizedBox(height: 6),
            Text(sub, style: TextStyle(color: cs.onPrimaryContainer.withValues(alpha: 0.85))),
          ]),
        ),
        Avatar(myName, size: 52),
      ]),
    );
  }

  Widget openCard(Map<String, dynamic> t) {
    final cs = Theme.of(context).colorScheme;
    final showReason = t['rejected'] == true && (isMom || t['done_by'] == myId);
    return panel(
      context,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
                color: cs.primaryContainer, borderRadius: BorderRadius.circular(14)),
            child: Icon(Icons.cleaning_services_outlined, color: cs.onPrimaryContainer),
          ),
          const SizedBox(width: 12),
          Expanded(
              child: Text('${t['title']}',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600))),
          const SizedBox(width: 8),
          pts(pointsOf(t)),
        ]),
        if (showReason)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: cs.errorContainer, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Icon(Icons.info_outline, size: 18, color: cs.onErrorContainer),
              const SizedBox(width: 8),
              Expanded(
                  child: Text('Reddedildi: ${t['reject_reason'] ?? 'Sebep belirtilmedi'}',
                      style: TextStyle(color: cs.onErrorContainer))),
            ]),
          ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: isMom
              ? TextButton.icon(
                  onPressed: () => remove(t),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Sil'))
              : FilledButton.icon(
                  onPressed: busy ? null : () => submit(t),
                  icon: const Icon(Icons.photo_camera),
                  label: const Text('Yaptım, fotoğraf çek')),
        ),
      ]),
    );
  }

  Widget pendingCard(Map<String, dynamic> t) {
    final cs = Theme.of(context).colorScheme;
    return panel(
      context,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Avatar(display(t['done_by'] as String?), size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${t['title']}',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600)),
              Text(nameOf(t['done_by'] as String?),
                  style: TextStyle(color: cs.onSurfaceVariant)),
            ]),
          ),
          pts(pointsOf(t)),
        ]),
        const SizedBox(height: 10),
        if (t['photo_path'] != null)
          PhotoView(
              key: ValueKey(t['photo_path']),
              taskId: '${t['id']}',
              path: t['photo_path'] as String),
        const SizedBox(height: 10),
        if (isMom)
          Row(children: [
            Expanded(
                child: OutlinedButton.icon(
                    onPressed: () => reject(t),
                    icon: const Icon(Icons.close),
                    label: const Text('Reddet'))),
            const SizedBox(width: 10),
            Expanded(
                child: FilledButton.icon(
                    onPressed: () => approve(t),
                    icon: const Icon(Icons.check),
                    label: const Text('Onayla'))),
          ])
        else
          Row(children: [
            Icon(Icons.hourglass_top, size: 18, color: cs.onSurfaceVariant),
            const SizedBox(width: 6),
            Text('Ebeveyn onayı bekleniyor…', style: TextStyle(color: cs.onSurfaceVariant)),
          ]),
      ]),
    );
  }

  Widget historyTile(Map<String, dynamic> t) {
    final cs = Theme.of(context).colorScheme;
    return panel(
      context,
      padding: const EdgeInsets.all(10),
      child: Row(children: [
        isMom
            ? Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                    color: cs.primaryContainer, borderRadius: BorderRadius.circular(12)),
                child: Icon(Icons.check_circle_outline, color: cs.onPrimaryContainer))
            : LocalThumb('${t['id']}'),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${t['title']}', style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(
                isMom
                    ? '${display(t['done_by'] as String?)} • ${ymLabel(t['approved_month'] as String?)}'
                    : ymLabel(t['approved_month'] as String?),
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          ]),
        ),
        pts(pointsOf(t)),
      ]),
    );
  }

  // ---------- Sekmeler ----------
  Widget tasksTab() {
    final cs = Theme.of(context).colorScheme;
    final o = open, pnd = pending;
    final m = ym(DateTime.now());
    final mine = all
        .where((t) =>
            t['status'] == 'approved' && t['done_by'] == myId && t['approved_month'] == m)
        .fold<int>(0, (a, t) => a + pointsOf(t));
    final sub = isMom
        ? '${o.length} açık görev • ${all.where((t) => t['status'] == 'pending').length} onay bekliyor'
        : 'Bu ay $mine puanın var • ${o.length} açık görev';
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        children: [
          if (busy) const Padding(padding: EdgeInsets.only(bottom: 8), child: LinearProgressIndicator()),
          hero('Merhaba, $myName 👋', sub),
          const SizedBox(height: 14),
          if (isMom && pnd.isNotEmpty)
            GestureDetector(
              onTap: () => setState(() => tab = 1),
              child: panel(
                context,
                color: cs.tertiaryContainer,
                child: Row(children: [
                  Icon(Icons.fact_check, color: cs.onTertiaryContainer),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Text('${pnd.length} iş onayını bekliyor',
                          style: TextStyle(
                              fontWeight: FontWeight.w600, color: cs.onTertiaryContainer))),
                  Icon(Icons.chevron_right, color: cs.onTertiaryContainer),
                ]),
              ),
            ),
          section(isMom ? 'Açık görevler' : 'Yapılacak işler', o.length),
          if (o.isEmpty)
            emptyBox(isMom
                ? 'Henüz görev yok. "Görev ekle" ile başla!'
                : 'Şu an yapılacak iş yok 🎉'),
          ...o.map(openCard),
        ],
      ),
    );
  }

  Widget approvalTab() {
    final pnd = pending, hist = history;
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          section(isMom ? 'Onay bekleyenler' : 'Gönderdiklerim', pnd.length),
          if (pnd.isEmpty) emptyBox(isMom ? 'Onay bekleyen iş yok.' : 'Onay bekleyen işin yok.'),
          ...pnd.map(pendingCard),
          section(isMom ? 'Son onaylananlar' : 'Geçmişim', hist.length),
          if (hist.isEmpty) emptyBox('Henüz onaylanmış iş yok.'),
          ...hist.map(historyTile),
        ],
      ),
    );
  }

  Widget boardTab() {
    final cs = Theme.of(context).colorScheme;
    final m = ym(month);
    final sums = <String, int>{}, totals = <String, int>{};
    for (final id in widget.kids) {
      sums[id] = 0;
      totals[id] = 0;
    }
    for (final t in all) {
      if (t['status'] == 'approved' && t['done_by'] != null) {
        final id = t['done_by'] as String;
        final p = pointsOf(t);
        totals[id] = (totals[id] ?? 0) + p;
        if (t['approved_month'] == m) sums[id] = (sums[id] ?? 0) + p;
      }
    }
    final list = sums.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final top = (list.isEmpty || list.first.value == 0) ? 1 : list.first.value;
    final now = DateTime.now();
    final canNext = month.year < now.year || (month.year == now.year && month.month < now.month);
    const medals = ['🥇', '🥈', '🥉'];
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Row(children: [
            IconButton.filledTonal(
                icon: const Icon(Icons.chevron_left),
                onPressed: () => setState(() => month = DateTime(month.year, month.month - 1))),
            Expanded(
                child: Text(monthLabel(month),
                    textAlign: TextAlign.center,
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold))),
            IconButton.filledTonal(
                icon: const Icon(Icons.chevron_right),
                onPressed:
                    canNext ? () => setState(() => month = DateTime(month.year, month.month + 1)) : null),
          ]),
          const SizedBox(height: 12),
          if (list.isEmpty) emptyBox('Henüz çocuk katılmamış.'),
          if (list.isNotEmpty && list.first.value > 0)
            panel(
              context,
              color: const Color(0xFFFFD666),
              child: Row(children: [
                const Text('🏆', style: TextStyle(fontSize: 34)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Ayın lideri: ${display(list.first.key)}',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black87)),
                    Text('${list.first.value} puan',
                        style: const TextStyle(color: Colors.black87)),
                  ]),
                ),
              ]),
            ),
          if (list.isNotEmpty && list.first.value == 0)
            emptyBox('Bu ay henüz onaylanmış iş yok.'),
          for (var i = 0; i < list.length; i++)
            panel(
              context,
              child: Column(children: [
                Row(children: [
                  SizedBox(
                      width: 34,
                      child: Text(i < 3 && list[i].value > 0 ? medals[i] : '${i + 1}.',
                          style: const TextStyle(fontSize: 20))),
                  Avatar(display(list[i].key), size: 36),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Text(
                          display(list[i].key) + (list[i].key == myId ? ' (sen)' : ''),
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16))),
                  Text('${list[i].value} puan',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ]),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(value: list[i].value / top, minHeight: 8),
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Toplam: ${totals[list[i].key] ?? 0} puan',
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                ),
              ]),
            ),
        ],
      ),
    );
  }

  Widget settingsTab() {
    final cs = Theme.of(context).colorScheme;
    final code = '${widget.me['family_code']}';
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        panel(
          context,
          child: Row(children: [
            Avatar(myName, size: 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(myName,
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold)),
                Text(isMom ? 'Ebeveyn' : 'Çocuk', style: TextStyle(color: cs.primary)),
                Text(widget.email, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              ]),
            ),
          ]),
        ),
        if (isMom)
          panel(
            context,
            child: Row(children: [
              Icon(Icons.key, color: cs.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Aile kodu'),
                  Text(code,
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.bold, letterSpacing: 3)),
                  Text('Çocuklar kayıt olurken bu kodu girecek',
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                ]),
              ),
              IconButton(
                icon: const Icon(Icons.copy),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: code));
                  toast(context, 'Aile kodu kopyalandı');
                },
              ),
            ]),
          ),
        panel(
          context,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Tema', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('Sistem'),
                      icon: Icon(Icons.brightness_auto)),
                  ButtonSegment(
                      value: ThemeMode.light, label: Text('Açık'), icon: Icon(Icons.light_mode)),
                  ButtonSegment(
                      value: ThemeMode.dark, label: Text('Koyu'), icon: Icon(Icons.dark_mode)),
                ],
                selected: {themeMode.value},
                onSelectionChanged: (s) async {
                  themeMode.value = s.first;
                  setState(() {});
                  try {
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setInt('theme', s.first.index);
                  } catch (_) {}
                },
              ),
            ),
          ]),
        ),
        panel(
          context,
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Bildirimler', style: TextStyle(fontWeight: FontWeight.w600)),
                Text(
                    isMom
                        ? 'Çocuk bir işi gönderince haber ver'
                        : 'Yeni görev ve onay sonuçlarını bildir',
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              ]),
            ),
            Switch(
              value: notifOn,
              onChanged: (v) async {
                setState(() => notifOn = v);
                if (v) askNotifPermission();
                try {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setBool('notif', v);
                } catch (_) {}
              },
            ),
          ]),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () async {
            if (await confirm('Çıkış yapılsın mı?', 'Hesabından çıkış yapacaksın.', 'Çıkış yap')) {
              await sb.auth.signOut();
            }
          },
          icon: const Icon(Icons.logout),
          label: const Text('Çıkış yap'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (error != null && all.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Yüklenemedi: $error', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: load, child: const Text('Tekrar dene')),
          ]),
        ),
      );
    } else {
      body = [tasksTab, approvalTab, boardTab, settingsTab][tab]();
    }
    final waiting = all.where((t) => t['status'] == 'pending').length;
    return Scaffold(
      body: SafeArea(child: body),
      floatingActionButton: isMom && tab == 0
          ? FloatingActionButton.extended(
              onPressed: addDialog, icon: const Icon(Icons.add), label: const Text('Görev ekle'))
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          const NavigationDestination(
              icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Görevler'),
          NavigationDestination(
              icon: Badge(
                  isLabelVisible: isMom && waiting > 0,
                  label: Text('$waiting'),
                  child: const Icon(Icons.fact_check_outlined)),
              selectedIcon: const Icon(Icons.fact_check),
              label: isMom ? 'Onay' : 'Gönderilenler'),
          const NavigationDestination(
              icon: Icon(Icons.emoji_events_outlined),
              selectedIcon: Icon(Icons.emoji_events),
              label: 'Puanlar'),
          const NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Ayarlar'),
        ],
      ),
    );
  }
}

// ---------------- Fotoğraf gösterimi ----------------
Widget photoFrame(BuildContext context, ImageProvider img) => ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: GestureDetector(
        onTap: () => showDialog(
          context: context,
          builder: (_) => Dialog(
            backgroundColor: Colors.black,
            insetPadding: const EdgeInsets.all(8),
            child: InteractiveViewer(child: Image(image: img, fit: BoxFit.contain)),
          ),
        ),
        child: Image(image: img, height: 220, width: double.infinity, fit: BoxFit.cover),
      ),
    );

class PhotoView extends StatefulWidget {
  final String taskId;
  final String path;
  const PhotoView({super.key, required this.taskId, required this.path});
  @override
  State<PhotoView> createState() => _PhotoViewState();
}

class _PhotoViewState extends State<PhotoView> {
  late final Future<File?> local = localIfExists(widget.taskId);
  late final Future<String> url = sb.storage.from('photos').createSignedUrl(widget.path, 3600);

  Widget loader() =>
      const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()));

  @override
  Widget build(BuildContext context) => FutureBuilder<File?>(
        future: local,
        builder: (context, ls) {
          if (ls.connectionState != ConnectionState.done) return loader();
          final f = ls.data;
          if (f != null) return photoFrame(context, FileImage(f));
          return FutureBuilder<String>(
            future: url,
            builder: (context, s) {
              if (s.hasError) return const Text('Fotoğraf yüklenemedi');
              if (!s.hasData) return loader();
              return photoFrame(context, NetworkImage(s.data!));
            },
          );
        },
      );
}

class LocalThumb extends StatefulWidget {
  final String taskId;
  const LocalThumb(this.taskId, {super.key});
  @override
  State<LocalThumb> createState() => _LocalThumbState();
}

class _LocalThumbState extends State<LocalThumb> {
  late final Future<File?> f = localIfExists(widget.taskId);
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return FutureBuilder<File?>(
      future: f,
      builder: (context, s) {
        final file = s.data;
        if (file == null) {
          return Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                  color: cs.primaryContainer, borderRadius: BorderRadius.circular(12)),
              child: Icon(Icons.check_circle_outline, color: cs.onPrimaryContainer));
        }
        return GestureDetector(
          onTap: () => showDialog(
            context: context,
            builder: (_) => Dialog(
              backgroundColor: Colors.black,
              insetPadding: const EdgeInsets.all(8),
              child: InteractiveViewer(child: Image.file(file, fit: BoxFit.contain)),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(file, width: 44, height: 44, fit: BoxFit.cover),
          ),
        );
      },
    );
  }
}
