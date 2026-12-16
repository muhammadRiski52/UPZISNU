import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:image_picker/image_picker.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'scan_page.dart';
import 'services/export_service.dart';
import 'services/receipt_service.dart';
import 'services/supabase_service.dart';

bool isDayTheme = false;
const green = Color(0xFF16734E),
    darkNight = Color(0xFFE0E8E3),
    mutedNight = Color(0xFFAAB9B0),
    red = Color(0xFFCF4545),
    mintNight = Color(0xFF78D6A9);
Color get dark => isDayTheme ? const Color(0xFF18211C) : darkNight;
Color get muted => isDayTheme ? const Color(0xFF65736B) : mutedNight;
Color get mint => isDayTheme ? const Color(0xFF16734E) : mintNight;
// Warna aksen (dibuat terang agar terbaca jelas di atas kartu gelap)
const blue = Color(0xFF5BA0FF),
    amber = Color(0xFFFFC247),
    purple = Color(0xFFB799FF),
    teal = Color(0xFF3CCBC4),
    orange = Color(0xFFFF9B5E),
    rose = Color(0xFFFF7FA9);
const pal = [green, blue, amber, purple, teal, orange, rose];
Color get bgPage => isDayTheme ? bgPageLight : const Color(0xFF0D1110);
Color get cardBg => isDayTheme ? cardBgLight : const Color(0xFF171C19);
Color get cardLine => isDayTheme ? cardLineLight : const Color(0xFF343D37);
const bgPageLight = Color(0xFFE6EAE7),
    cardBgLight = Color(0xFFF8FAF8),
    cardLineLight = Color(0xFFC5CEC8);
const gradBg = LinearGradient(
    colors: [Color(0xFF111613), Color(0xFF0D1110)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter);
const gradBgLight = LinearGradient(
    colors: [Color(0xFFE6EAE7), Color(0xFFE6EAE7)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter);
const gradHeader = LinearGradient(
    colors: [Color(0xFF123D2D), Color(0xFF123D2D)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight);
const gradNav = LinearGradient(
    colors: [Color(0xFF171C19), Color(0xFF171C19)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight);
const gradHeaderLight = LinearGradient(
    colors: [Color(0xFF176844), Color(0xFF176844)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight);
const gradNavLight = LinearGradient(
    colors: [Color(0xFFF8FAF8), Color(0xFFF8FAF8)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight);
LinearGradient get activeGradBg => isDayTheme ? gradBgLight : gradBg;
LinearGradient get activeGradHeader =>
    isDayTheme ? gradHeaderLight : gradHeader;
LinearGradient get activeGradNav => isDayTheme ? gradNavLight : gradNav;
Color get navFg =>
    isDayTheme ? const Color(0xFF334239) : const Color(0xFFAAB9B0);
Color get navFgSelected =>
    isDayTheme ? const Color(0xFF145C3D) : const Color(0xFF78D6A9);
// Nomor WhatsApp admin UPZISNU Kecamatan Pontianak Utara (format internasional tanpa +)
const adminWa = '6285954685215';
const HAK_AMIL = 12.5; // aturan lembaga: hak amil tetap 12,5% dari zakat
const PER = ['Bulan berjalan', 'Hari ini', 'Semua periode'];
const JZ = ['Zakat Fitrah', 'Zakat Mal', 'Zakat Penghasilan'];
// 8 golongan penerima zakat (asnaf)
const GOLK = [
  'fakir',
  'miskin',
  'amil',
  'muallaf',
  'riqab',
  'gharim',
  'fisabilillah',
  'ibnu_sabil'
];
const GOLL = [
  'Fakir',
  'Miskin',
  'Amil',
  'Muallaf',
  'Riqab',
  'Gharim',
  'Fisabilillah',
  'Ibnu Sabil'
];
const GOLOPT = [
  'Pilih golongan…',
  'Fakir',
  'Miskin',
  'Amil',
  'Muallaf',
  'Riqab',
  'Gharim',
  'Fisabilillah',
  'Ibnu Sabil'
];
String gl(String? k) {
  final i = k == null ? -1 : GOLK.indexOf(k);
  return i < 0 ? 'Belum dikategorikan' : GOLL[i];
}

String? gkey(String l) {
  final i = GOLL.indexOf(l);
  return i < 0 ? null : GOLK[i];
}

Color golColor(String? k) {
  final i = k == null ? -1 : GOLK.indexOf(k);
  return i < 0 ? muted : pal[(i + 1) % pal.length];
}

// ---------- Model & state (data dari Supabase) ----------
const jk = ['fitrah', 'mal', 'penghasilan'];
String jl(dynamic k) {
  final i = jk.indexOf('$k');
  return JZ[i < 0 ? 1 : i];
}

String jkey(String l) {
  final i = JZ.indexOf(l);
  return jk[i < 0 ? 1 : i];
}

num nv(dynamic v) => num.tryParse('$v') ?? 0;
String fdate(dynamic v) {
  final d = v == null ? null : DateTime.tryParse('$v')?.toLocal();
  return d == null ? '' : '${pad(d.day)}/${pad(d.month)}/${d.year}';
}

class Muz {
  String id, kode, nama, jenis, tgl;
  num uang, beras, infaq, sedekah;
  DateTime? at;
  Muz(this.kode, this.nama, this.jenis, this.tgl,
      {this.uang = 0,
      this.beras = 0,
      this.infaq = 0,
      this.sedekah = 0,
      this.id = '',
      this.at});
  factory Muz.fromMap(Map<String, dynamic> m) => Muz('${m['kode_transaksi']}',
      '${m['nama']}', jl(m['jenis']), fdate(m['created_at']),
      uang: nv(m['zakat_uang']),
      beras: nv(m['zakat_beras']),
      infaq: nv(m['infaq']),
      sedekah: nv(m['sedekah']),
      id: '${m['id']}',
      at: DateTime.tryParse('${m['created_at']}')?.toLocal());
  String get label => [
        if (uang > 0) rp(uang),
        if (beras > 0) '${kgs(beras)} kg',
        if (infaq > 0) 'Infaq ${rp(infaq)}',
        if (sedekah > 0) 'Sedekah ${rp(sedekah)}'
      ].join(' • ');
}

class Mus {
  String id, nama, alamat, tgl;
  bool done;
  String? foto, gol;
  DateTime? tglD;
  num nUang, nBeras;
  Mus(this.nama, this.alamat,
      {this.id = '',
      this.done = false,
      this.tgl = '',
      this.foto,
      this.gol,
      this.tglD,
      this.nUang = 0,
      this.nBeras = 0});
  factory Mus.fromMap(Map<String, dynamic> m) =>
      Mus('${m['nama']}', '${m['alamat']}',
          id: '${m['id']}',
          done: m['status_penyaluran'] == true,
          tgl: fdate(m['tanggal_penyaluran']),
          foto: Db.fotoUrl(m['foto_path'] as String?),
          gol: m['golongan'] as String?,
          tglD: m['tanggal_penyaluran'] == null
              ? null
              : DateTime.tryParse('${m['tanggal_penyaluran']}'),
          nUang: nv(m['nominal_uang']),
          nBeras: nv(m['nominal_beras']));
}

class Posko {
  int id, nomor;
  String wilayah;
  double uang, beras, uangS, berasS, amil, kas, persen, berasAmil;
  List<Muz> muz;
  List<Mus> mus;
  Posko(this.id, this.nomor, this.wilayah, this.uang, this.beras, this.uangS,
      this.berasS, this.amil, this.kas, this.muz, this.mus,
      {this.persen = 0, this.berasAmil = 0});
}

class Akun {
  String id, nama, user;
  int posko;
  bool aktif;
  Akun(this.id, this.nama, this.user, this.posko, this.aktif);
}

class AppState extends ChangeNotifier {
  List<Posko> p = [];
  List<Akun> akun = [];
  int ver = 0; // naik setiap data dimuat ulang -> grafik ikut diambil ulang
  int amilIdx = 0;
  Map<String, dynamic>? me;
  StreamSubscription<List<Map<String, dynamic>>>? _sub;
  RealtimeChannel? _dataChannel;
  Timer? _reloadDebounce;
  bool _loading = false;
  bool _reloadQueued = false;
  bool _primed = false;
  int _last = -1;
  void upd() => notifyListeners();
  void note(String m) => notify(m, title: 'Notifikasi baru');

  Future<void> load() async {
    if (_loading) {
      _reloadQueued = true;
      return;
    }
    _loading = true;
    try {
      await _loadData();
    } finally {
      _loading = false;
      if (_reloadQueued) {
        _reloadQueued = false;
        scheduleMicrotask(() => load());
      }
    }
  }

  Future<void> _loadData() async {
    final pk = await Db.c.from('poskos').select().order('nomor');
    final rs = {for (final r in await Db.ringkasanPosko()) r['posko_id']: r};
    final authed = Db.c.auth.currentUser != null;
    final mz = authed
        ? await Db.c
            .from('muzakki')
            .select()
            .order('created_at', ascending: false)
        : <Map<String, dynamic>>[];
    final ms = authed
        ? await Db.c.from('mustahiq').select().order('nama')
        : await Db.c.from('v_mustahiq_publik').select().order('nama');
    final list = <Posko>[];
    for (final r in pk) {
      final s = rs[r['id']] ?? <String, dynamic>{};
      list.add(Posko(
          r['id'] as int,
          nv(r['nomor']).toInt(),
          '${r['wilayah']}',
          nv(s['uang_masuk']).toDouble(),
          nv(s['beras_masuk']).toDouble(),
          nv(s['uang_tersalur']).toDouble(),
          nv(s['beras_tersalur']).toDouble(),
          nv(s['pendapatan_amil']).toDouble(),
          nv(s['kas_infaq_sedekah']).toDouble(),
          [
            for (final m in mz)
              if (m['posko_id'] == r['id']) Muz.fromMap(m)
          ],
          [
            for (final m in ms)
              if (m['posko_id'] == r['id']) Mus.fromMap(m)
          ],
          persen: HAK_AMIL,
          berasAmil: nv(s['beras_amil']).toDouble()));
    }
    p = list;
    if (me?['role'] == 'amil') {
      final i = p.indexWhere((x) => x.id == me!['posko_id']);
      amilIdx = i < 0 ? 0 : i;
    }
    if (me?['role'] == 'super_admin') {
      final pr =
          await Db.c.from('profiles').select().eq('role', 'amil').order('nama');
      akun = [
        for (final r in pr)
          Akun('${r['id']}', '${r['nama']}', '${r['username']}',
              p.indexWhere((x) => x.id == r['posko_id']), r['aktif'] == true)
      ];
    } else {
      akun = [];
    }
    ver++;
    upd();
  }

  void listen() {
    _sub?.cancel();
    _dataChannel?.unsubscribe();
    _primed = false;
    _sub = Db.notifikasi().listen((rows) {
      final ids = [for (final r in rows) nv(r['id']).toInt()];
      final mx = ids.isEmpty ? -1 : ids.reduce((a, b) => a > b ? a : b);
      if (_primed && mx > _last) {
        for (final r in rows) {
          if (nv(r['id']) > _last) note('${r['pesan']}');
        }
      }
      _primed = true;
      if (mx > _last) _last = mx;
      _scheduleDashboardReload();
    }, onError: (Object e) => debugPrint('Realtime notifikasi error: $e'));

    // This subscription observes public notifikasi rows; database triggers
    // insert one for relevant financial changes, so Warga need not read private tables.
    _dataChannel = Db.c
        .channel('dashboard-data-${DateTime.now().microsecondsSinceEpoch}')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'notifikasi',
        callback: (_) => _scheduleDashboardReload(),
      )
      ..subscribe((status, error) {
        debugPrint('Dashboard Realtime status: $status${error == null ? '' : ' - $error'}');
      });
  }

  void _scheduleDashboardReload() {
    _reloadDebounce?.cancel();
    _reloadDebounce = Timer(const Duration(milliseconds: 350), () {
      load().catchError((Object e) => debugPrint('Realtime dashboard refresh failed: $e'));
    });
  }

  Future<void> logout() async {
    _reloadDebounce?.cancel();
    await _sub?.cancel();
    await _dataChannel?.unsubscribe();
    _dataChannel = null;
    try {
      await _unregisterWargaFcmToken();
    } catch (_) {
      // Logout tetap berjalan meski jaringan tidak tersedia.
    }
    await Db.logout();
    me = null;
    amilIdx = 0;
    await load();
  }
}

final st = AppState();
final navKey = GlobalKey<NavigatorState>();
int get ai => st.amilIdx;

/// Jalankan operasi database, muat ulang data, tampilkan status di banner atas.
/// Mengembalikan teks error (untuk ditampilkan di dalam dialog) atau null jika sukses.
Future<String?> tryDb(Future<dynamic> Function() f,
    {String? ok, String busy = 'Sedang memproses…'}) async {
  notify(busy, t: NType.loading);
  try {
    await f();
    await st.load();
    if (ok != null) {
      notify(ok, t: NType.success);
    } else {
      hideNote();
    }
    return null;
  } catch (e) {
    hideNote();
    return 'Gagal: ${Db.err(e)}';
  }
}

Future<void> act(Future<dynamic> Function() f,
    {String ok = 'Berhasil disimpan'}) async {
  final r = await tryDb(f, ok: ok);
  if (r != null) notify(r.replaceFirst('Gagal: ', ''), t: NType.error);
}

// ---------- Notifikasi banner (muncul di atas, hilang otomatis, bisa digeser) ----------
enum NType { info, success, error, loading }

int _nid = 0;
OverlayEntry? _ne;
void hideNote() {
  try {
    _ne?.remove();
  } catch (_) {}
  _ne = null;
}

void notify(String msg, {NType t = NType.info, String? title}) {
  final ov = navKey.currentState?.overlay;
  if (ov == null) return;
  hideNote();
  final id = ++_nid;
  final String t0 = title ??
      (switch (t) {
        NType.success => 'Berhasil',
        NType.error => 'Terjadi kesalahan',
        NType.loading => 'Sedang berjalan',
        NType.info => 'Informasi'
      });
  final e = OverlayEntry(
      builder: (_) => NoteBanner(
          key: ValueKey(id),
          msg: msg,
          title: t0,
          t: t,
          onClose: () {
            if (_nid == id) hideNote();
          }));
  _ne = e;
  ov.insert(e);
}

class NoteBanner extends StatefulWidget {
  final String msg, title;
  final NType t;
  final VoidCallback onClose;
  const NoteBanner(
      {super.key,
      required this.msg,
      required this.title,
      required this.t,
      required this.onClose});
  @override
  State<NoteBanner> createState() => _NoteBannerState();
}

class _NoteBannerState extends State<NoteBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 280));
  Timer? _timer;
  double dx = 0, dy = 0;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _a.forward();
    if (widget.t != NType.loading) {
      final sec = widget.t == NType.error
          ? 6
          : widget.t == NType.success
              ? 3
              : 4;
      _timer = Timer(Duration(seconds: sec), _close);
    }
  }

  Future<void> _close() async {
    if (_closing || !mounted) return;
    _closing = true;
    _timer?.cancel();
    await _a.reverse();
    widget.onClose();
  }

  void _swipeEnd(DragEndDetails d) {
    final v = d.velocity.pixelsPerSecond;
    if (dx.abs() > 90 || dy < -30 || v.dx.abs() > 700 || v.dy < -500) {
      _closing = true;
      _timer?.cancel();
      widget.onClose();
    } else {
      setState(() {
        dx = 0;
        dy = 0;
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color col = switch (widget.t) {
      NType.success => const Color(0xFF1E9E5A),
      NType.error => red,
      NType.loading => teal,
      NType.info => blue
    };
    final IconData? ic = switch (widget.t) {
      NType.success => Icons.check_circle,
      NType.error => Icons.error,
      NType.loading => null,
      NType.info => Icons.info
    };
    return Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: SafeArea(
            child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: SlideTransition(
                            position: Tween<Offset>(
                                    begin: const Offset(0, -1.4),
                                    end: Offset.zero)
                                .animate(CurvedAnimation(
                                    parent: _a, curve: Curves.easeOutCubic)),
                            child: FadeTransition(
                                opacity: _a,
                                child: GestureDetector(
                                    onPanUpdate: (d) => setState(() {
                                          dx += d.delta.dx;
                                          dy = (dy + d.delta.dy)
                                              .clamp(-200.0, 0.0)
                                              .toDouble();
                                        }),
                                    onPanEnd: _swipeEnd,
                                    child: Transform.translate(
                                        offset: Offset(dx, dy),
                                        child: Material(
                                            elevation: 8,
                                            color: cardBg,
                                            shadowColor: Colors.black45,
                                            borderRadius:
                                                BorderRadius.circular(14),
                                            clipBehavior: Clip.antiAlias,
                                            child: IntrinsicHeight(
                                                child: Row(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .stretch,
                                                    children: [
                                                  Container(
                                                      width: 6, color: col),
                                                  Expanded(
                                                      child: Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .fromLTRB(12,
                                                                  10, 4, 10),
                                                          child: Row(children: [
                                                            widget.t ==
                                                                    NType
                                                                        .loading
                                                                ? SizedBox(
                                                                    width: 22,
                                                                    height: 22,
                                                                    child: CircularProgressIndicator(
                                                                        strokeWidth:
                                                                            2.6,
                                                                        color:
                                                                            col))
                                                                : Icon(ic,
                                                                    color: col,
                                                                    size: 24),
                                                            const SizedBox(
                                                                width: 12),
                                                            Expanded(
                                                                child: Column(
                                                                    crossAxisAlignment:
                                                                        CrossAxisAlignment
                                                                            .start,
                                                                    mainAxisSize:
                                                                        MainAxisSize
                                                                            .min,
                                                                    children: [
                                                                  Text(
                                                                      widget
                                                                          .title,
                                                                      style: TextStyle(
                                                                          fontWeight: FontWeight
                                                                              .w800,
                                                                          color:
                                                                              col)),
                                                                  Text(
                                                                      widget
                                                                          .msg,
                                                                      maxLines:
                                                                          4,
                                                                      overflow:
                                                                          TextOverflow
                                                                              .ellipsis,
                                                                      style: TextStyle(
                                                                          color:
                                                                              dark))
                                                                ])),
                                                            IconButton(
                                                                visualDensity:
                                                                    VisualDensity
                                                                        .compact,
                                                                icon: Icon(
                                                                    Icons.close,
                                                                    size: 18,
                                                                    color:
                                                                        muted),
                                                                onPressed:
                                                                    _close)
                                                          ])))
                                                ]))))))))))));
  }
}

// ---------- Helper ----------
String pad(int n) => n.toString().padLeft(2, '0');
String nm(int i) =>
    i >= 0 && i < st.p.length ? 'Posko ${pad(st.p[i].nomor)}' : 'Posko';
String today() {
  final d = DateTime.now();
  return '${pad(d.day)}/${pad(d.month)}/${d.year}';
}

String rp(num n) {
  final s = n.round().toString(), b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return 'Rp $b';
}

String nmw(int i) => i >= 0 && i < st.p.length
    ? 'Posko ${pad(st.p[i].nomor)} • ${st.p[i].wilayah}'
    : 'Posko';
String kgs(num n) =>
    n == n.roundToDouble() ? n.round().toString() : n.toString();
double tot(double Function(Posko) f, int i) =>
    i < 0 ? st.p.fold<double>(0, (a, p) => a + f(p)) : f(st.p[i]);
void toast(String m, [NType t = NType.info]) => notify(m, t: t);
TextStyle get bold => TextStyle(fontWeight: FontWeight.w800, color: dark);

Widget h(String t, [String? s]) => Padding(
    padding: const EdgeInsets.only(top: 26, bottom: 12),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
          width: 3,
          height: s == null ? 23 : 40,
          margin: const EdgeInsets.only(right: 11, top: 2),
          decoration: BoxDecoration(
              color: mint, borderRadius: BorderRadius.circular(2))),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t,
            style: TextStyle(
                fontSize: 19,
                height: 1.2,
                fontWeight: FontWeight.w700,
                color: dark,
                letterSpacing: -0.25)),
        if (s != null)
          Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(s,
                  style: TextStyle(color: muted, fontSize: 13, height: 1.35)))
      ]))
    ]));
Widget card(Widget c) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    color: cardBg,
    elevation: 0,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
        side: BorderSide(color: cardLine)),
    child: Padding(
        padding: const EdgeInsets.all(16),
        child: SizedBox(width: double.infinity, child: c)));
Widget btn(String t, VoidCallback f, {bool sec = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: SizedBox(
        width: double.infinity,
        child: sec
            ? OutlinedButton(onPressed: f, child: Text(t))
            : FilledButton(onPressed: f, child: Text(t))));
Widget bar(double v, [Color c = green]) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: LinearProgressIndicator(
            value: v.clamp(0, 1).toDouble(),
            minHeight: 10,
            color: c,
            backgroundColor: c.withAlpha(40))));
Widget chip(String t, bool sel, VoidCallback f, [Color c = green]) =>
    ChoiceChip(
        label: Text(t,
            style: TextStyle(
                color: sel
                    ? (isDayTheme ? Colors.white : const Color(0xFF092419))
                    : c,
                fontWeight: FontWeight.w600,
                fontSize: 13)),
        selected: sel,
        showCheckmark: false,
        selectedColor: isDayTheme ? const Color(0xFF145C3D) : mintNight,
        backgroundColor: c.withAlpha(isDayTheme ? 16 : 25),
        side: BorderSide(color: sel ? c : c.withAlpha(80)),
        onSelected: (_) => f());
Widget tag(String t, Color c, {IconData? icon}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
        color: c.withAlpha(30), borderRadius: BorderRadius.circular(20)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      if (icon != null) ...[
        Icon(icon, size: 13, color: c),
        const SizedBox(width: 3)
      ],
      Text(t,
          style:
              TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c))
    ]));
Widget hero(String t, String s) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
        color: isDayTheme ? const Color(0xFF145C3D) : const Color(0xFF171C19),
        borderRadius: BorderRadius.circular(9),
        border:
            Border.all(color: isDayTheme ? const Color(0xFF145C3D) : cardLine)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(t,
          style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              height: 1.35,
              fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      Text(s,
          style: TextStyle(
              color: isDayTheme ? const Color(0xFFDCECE3) : mutedNight,
              fontWeight: FontWeight.w500,
              fontSize: 13))
    ]));
Widget grid(List<Widget> c, {int maxCols = 4}) =>
    LayoutBuilder(builder: (ctx, bc) {
      // jumlah kolom mengikuti lebar tersedia DAN jumlah kartu (2 kartu = 2 kolom
      // penuh, tidak menyisakan ruang kosong di layar laptop/tablet)
      final base = bc.maxWidth < 280 ? 1 : (bc.maxWidth < 560 ? 2 : 4);
      final cols = math.max(1, math.min(math.min(base, maxCols), c.length));
      return Column(children: [
        for (var i = 0; i < c.length; i += cols)
          Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: IntrinsicHeight(
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                    for (var k = 0; k < cols; k++) ...[
                      if (k > 0) const SizedBox(width: 12),
                      Expanded(
                          child: i + k < c.length
                              ? c[i + k]
                              : const SizedBox.shrink())
                    ]
                  ])))
      ]);
    });

/// Dua kartu berdampingan di layar lebar (laptop/tablet), bertumpuk di ponsel.
Widget twin(List<Widget> c) => LayoutBuilder(builder: (ctx, bc) {
      if (bc.maxWidth < 700) {
        return Column(children: [
          for (final w in c)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: w)
        ]);
      }
      return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < c.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(child: c[i])
            ]
          ]));
    });
// Ikon "Kas Lembaga" (dompet) — SVG, warnanya mengikuti warna kartu
const _kasSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#000000" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">
  <path d="M19 7H5a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-3" />
  <path d="M21 11V9a2 2 0 0 0-2-2" />
  <path d="M10 7v2.5a1.5 1.5 0 0 0 3 0V7" />
  <rect x="16" y="11" width="5" height="4" rx="2" />
  <circle cx="18" cy="13" r="0.5" fill="#000000" stroke="none" />
  <path d="M7.5 7l8.2-2.2a1 1 0 0 1 1.2.7L17.4 7" />
  <path d="M6.8 7a3.2 3.2 0 0 1 5.6-1.8" />
</svg>''';

Widget kasIcon(Color c, double size) => SvgPicture.string(_kasSvg,
    width: size + 2,
    height: size + 2,
    colorFilter: ColorFilter.mode(c, BlendMode.srcIn));

/// [i] boleh berupa IconData biasa, atau fungsi pembuat ikon kustom (mis. kasIcon).
Widget metric(Object i, String v, String l, [Color c = green]) => Card(
    margin: EdgeInsets.zero,
    elevation: 0,
    color: cardBg,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
        side: BorderSide(color: cardLine)),
    child: Padding(
        padding: const EdgeInsets.all(14),
        child: Builder(builder: (ctx) {
          final wide = MediaQuery.of(ctx).size.width >= 700;
          final avatar = i is IconData
              ? Icon(i, color: c, size: wide ? 21 : 19)
              : (i as Widget Function(Color, double))(c, wide ? 21.0 : 19.0);
          final texts = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(v,
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: wide ? 21 : 16,
                            color: dark))),
                const SizedBox(height: 5),
                Text(l,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: muted))
              ]);
          return wide
              ? Row(children: [
                  avatar,
                  const SizedBox(width: 11),
                  Expanded(child: texts)
                ])
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [avatar, const SizedBox(height: 9), texts]);
        })));
Widget kv(String a, String b) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(a),
      Flexible(child: Text(b, style: bold, textAlign: TextAlign.right))
    ]));

void confirm(BuildContext c, String m, VoidCallback yes) => showDialog(
    context: c,
    builder: (d) => AlertDialog(
            title: const Text('Konfirmasi'),
            content: Text(m),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(d),
                  child: const Text('Batal')),
              FilledButton(
                  onPressed: () {
                    Navigator.pop(d);
                    yes();
                  },
                  child: const Text('Ya, lanjutkan'))
            ]));

class F {
  final String l, v;
  final bool n, pw, c;
  final List<String>? o;
  const F(this.l,
      {this.v = '', this.n = false, this.pw = false, this.c = false, this.o});
}

Future<void> formDlg(BuildContext ctx, String title, List<F> fs,
    FutureOr<String?> Function(List<String>) save) {
  final vals = [
    for (final f in fs)
      f.o != null ? (f.o!.contains(f.v) ? f.v : f.o!.first) : f.v
  ];
  final ctl = [for (final f in fs) TextEditingController(text: f.v)];
  String? err;
  return showDialog(
      context: ctx,
      builder: (d) => StatefulBuilder(
          builder: (d, set) => AlertDialog(
                  title: Text(title),
                  contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
                  actionsPadding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (var i = 0; i < fs.length; i++)
                      Padding(
                        padding: EdgeInsets.only(
                            bottom: i == fs.length - 1 ? 0 : 12),
                        child: fs[i].c
                            ? CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(fs[i].l),
                                value: vals[i] == 'true',
                                onChanged: (x) => set(() =>
                                    vals[i] = x == true ? 'true' : ''))
                            : fs[i].o != null
                                ? DropdownButtonFormField<String>(
                                    value: vals[i],
                                    decoration: InputDecoration(
                                        labelText: fs[i].l,
                                        isDense: true,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                                horizontal: 16, vertical: 18)),
                                    items: [
                                      for (final o in fs[i].o!)
                                        DropdownMenuItem(
                                            value: o, child: Text(o))
                                    ],
                                    onChanged: (x) =>
                                        set(() => vals[i] = x!))
                                : TextField(
                                    controller: ctl[i],
                                    obscureText: fs[i].pw,
                                    keyboardType: fs[i].n
                                        ? const TextInputType.numberWithOptions(
                                            decimal: true)
                                        : TextInputType.text,
                                    decoration: InputDecoration(
                                        labelText: fs[i].l,
                                        isDense: true,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                                horizontal: 16, vertical: 18))),
                      ),
                    if (err != null)
                      Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(err!,
                              style: TextStyle(
                                  color: red, fontWeight: FontWeight.bold)))
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(d),
                        child: const Text('Batal')),
                    FilledButton(
                        onPressed: () async {
                          final out = [
                            for (var i = 0; i < fs.length; i++)
                              (fs[i].c || fs[i].o != null)
                                  ? vals[i]
                                  : ctl[i].text
                          ];
                          final r = await save(out);
                          if (r == null) {
                            Navigator.pop(d);
                          } else {
                            set(() => err = r);
                          }
                        },
                        child: const Text('Simpan'))
                  ])));
}

Future<Uint8List?> pick(ImageSource s) async {
  try {
    final x = await ImagePicker().pickImage(
        source: s, maxWidth: 1024, maxHeight: 1024, imageQuality: 70);
    return x == null ? null : await x.readAsBytes();
  } catch (e) {
    toast(
        'Tidak dapat membuka ${s == ImageSource.camera ? 'kamera' : 'galeri'} di perangkat ini',
        NType.error);
    return null;
  }
}

Future<void> pdfOut(String title, Map<String, List<List<String>>> s,
        {String? qr}) =>
    eksporPdf(title, s, qr: qr);

List<List<String>> notaRows(int i, Muz m) => [
      ['No. Transaksi', m.kode],
      ['Tanggal', m.tgl],
      ['Nama Muzakki', m.nama],
      ['Jenis Zakat', m.jenis],
      ['Zakat uang', rp(m.uang)],
      ['Zakat beras', '${kgs(m.beras)} kg'],
      ['Infaq', rp(m.infaq)],
      ['Sedekah', rp(m.sedekah)],
      ['Diterima oleh', 'Amil ${nm(i)}']
    ];
void cetakOpsiNota(BuildContext c, int i, Muz m) {
  final rows = notaRows(i, m);
  final isBluetoothSupported =
      !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isWindows);

  showModalBottomSheet(
    context: c,
    backgroundColor: cardBg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.print, color: green),
                const SizedBox(width: 8),
                Text('Pilih Metode Cetak Nota',
                    style: bold.copyWith(fontSize: 16)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Kompatibel dengan printer mini thermal Bluetooth (VSC/Panda/iWare) & printer kabel USB.',
              style: TextStyle(fontSize: 12, color: muted),
            ),
            Divider(height: 24, color: cardLine),
            if (isBluetoothSupported)
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: green.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.bluetooth, color: green),
                ),
                title: const Text('Printer Bluetooth Thermal (58mm)',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                    'Rekomendasi: VSC-MP58, Panda, iWare, Eppos (HP & Laptop)',
                    style: TextStyle(fontSize: 11, color: muted)),
                trailing: Icon(Icons.chevron_right, color: muted),
                onTap: () async {
                  Navigator.pop(ctx);
                  try {
                    final bytes =
                        await ThermalReceiptService.generateThermalReceipt(
                      namaPosko: nm(i),
                      alamatLembaga: 'UPZIS KEC. PONTIANAK UTARA',
                      rows: rows,
                      kodeTransaksi: m.kode,
                    );
                    if (c.mounted) {
                      showDialog(
                        context: c,
                        builder: (_) => BluetoothPrinterDialog(
                          bytesToPrint: bytes,
                          onFallbackSystemPrint: () =>
                              ThermalReceiptService.printSystemThermalRoll(
                            namaPosko: nm(i),
                            rows: rows,
                            kodeTransaksi: m.kode,
                          ),
                        ),
                      );
                    }
                  } catch (e) {
                    if (c.mounted) {
                      ScaffoldMessenger.of(c).showSnackBar(
                        SnackBar(
                          content: Text('Gagal membuat data nota: $e'),
                          backgroundColor: Colors.red.shade800,
                        ),
                      );
                    }
                  }
                },
              ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: blue.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.receipt_long, color: blue),
              ),
              title: const Text(
                  'Printer Kabel / Sistem (Kertas Struk Roll 58mm)',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(
                  'Cetak langsung ke printer kasir USB / Thermal Roll driver',
                  style: TextStyle(fontSize: 11, color: muted)),
              trailing: Icon(Icons.chevron_right, color: muted),
              onTap: () {
                Navigator.pop(ctx);
                ThermalReceiptService.printSystemThermalRoll(
                  namaPosko: nm(i),
                  rows: rows,
                  kodeTransaksi: m.kode,
                );
              },
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: amber.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.picture_as_pdf, color: amber),
              ),
              title: const Text('Cetak Dokumen PDF Lengkap (A4 / Standar)',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(
                  'Format surat resmi, printer printer kantor / rumahan',
                  style: TextStyle(fontSize: 11, color: muted)),
              trailing: Icon(Icons.chevron_right, color: muted),
              onTap: () {
                Navigator.pop(ctx);
                pdfOut('Nota Transaksi Zakat - ${nm(i)}', {'Rincian': rows},
                    qr: m.kode);
              },
            ),
          ],
        ),
      ),
    ),
  );
}

void nota(BuildContext c, int i, Muz m) => showDialog(
    context: c,
    builder: (d) => AlertDialog(
            title: const Text('Nota Transaksi'),
            content: SingleChildScrollView(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Center(child: Text('E-ZAKATNU • ${nm(i)}', style: bold)),
                  const Divider(),
                  for (final r in notaRows(i, m)) kv(r[0], r[1]),
                  const Divider(),
                  Center(
                      child: Column(children: [
                    // CustomPaint + QrPainter (bukan QrImageView) karena AlertDialog
                    // menghitung ukuran intrinsik, yang tidak didukung LayoutBuilder.
                    Container(
                        color: Colors.white,
                        padding: const EdgeInsets.all(8),
                        child: CustomPaint(
                            size: const Size(150, 150),
                            painter: QrPainter(
                                data: m.kode,
                                version: QrVersions.auto,
                                eyeStyle: const QrEyeStyle(
                                    eyeShape: QrEyeShape.square,
                                    color: Colors.black),
                                dataModuleStyle: const QrDataModuleStyle(
                                    dataModuleShape: QrDataModuleShape.square,
                                    color: Colors.black)))),
                    Text('Scan QR ini di Dashboard untuk cek data',
                        style: TextStyle(fontSize: 11, color: muted))
                  ])),
                  const SizedBox(height: 8),
                  const Text(
                      'Semoga Allah menerima amal ibadah Bapak/Ibu dan memberkahi harta yang tersisa.',
                      style: TextStyle(fontSize: 12))
                ])),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(d),
                  child: const Text('Tutup')),
              FilledButton.icon(
                  onPressed: () => cetakOpsiNota(c, i, m),
                  icon: const Icon(Icons.print),
                  label: const Text('Cetak nota'))
            ]));

class ChartPainter extends CustomPainter {
  static const left = 88.0, right = 12.0, top = 14.0, bottom = 26.0;
  final List<double> v;
  final List<String> lb;
  final int sel;
  final Color color;
  final String Function(double) fmt;
  ChartPainter(this.v, this.lb, this.sel, this.color, this.fmt);

  static double niceMax(double m) {
    if (m <= 0) return 1;
    final p = math.pow(10, (math.log(m) / math.ln10).floor()).toDouble();
    for (final k in const [1.0, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0]) {
      if (m <= k * p) return k * p;
    }
    return 10 * p;
  }

  TextPainter _tp(String t, Color col, {bool b = false}) => TextPainter(
      text: TextSpan(
          text: t,
          style: TextStyle(
              fontSize: 10,
              color: col,
              fontWeight: b ? FontWeight.w800 : FontWeight.normal)),
      textDirection: TextDirection.ltr)
    ..layout();

  @override
  void paint(Canvas c, Size s) {
    if (v.length < 2) return;
    final mx = niceMax(v.reduce(math.max));
    final w = s.width - left - right, hh = s.height - top - bottom;
    double xx(int i) => left + w * i / (v.length - 1);
    double yy(double x) => top + hh * (1 - x / mx);
    final gp = Paint()
      ..color = cardLine
      ..strokeWidth = 1;
    for (var g = 0; g <= 2; g++) {
      final val = mx * g / 2, y = yy(val);
      c.drawLine(Offset(left, y), Offset(s.width - right, y), gp);
      final t = _tp(fmt(val), muted);
      t.paint(c, Offset(left - 6 - t.width, y - t.height / 2));
    }
    final pts = [for (var i = 0; i < v.length; i++) Offset(xx(i), yy(v[i]))];
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final o in pts.skip(1)) path.lineTo(o.dx, o.dy);
    final area = Path.from(path)
      ..lineTo(pts.last.dx, top + hh)
      ..lineTo(pts.first.dx, top + hh)
      ..close();
    c.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [color.withAlpha(110), color.withAlpha(8)])
              .createShader(Rect.fromLTWH(left, top, w, hh)));
    c.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round);
    if (sel >= 0 && sel < pts.length) {
      c.drawLine(
          Offset(pts[sel].dx, top),
          Offset(pts[sel].dx, top + hh),
          Paint()
            ..color = color.withAlpha(110)
            ..strokeWidth = 1.5);
    }
    for (var i = 0; i < pts.length; i++) {
      if (i == sel) {
        c.drawCircle(pts[i], 8, Paint()..color = color.withAlpha(60));
        c.drawCircle(pts[i], 5.5, Paint()..color = color);
        c.drawCircle(
            pts[i],
            5.5,
            Paint()
              ..color = Colors.white
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2);
      } else {
        c.drawCircle(pts[i], 4, Paint()..color = cardBg);
        c.drawCircle(
            pts[i],
            4,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2);
      }
    }
    for (var i = 0; i < lb.length; i++) {
      final t = _tp(lb[i], i == sel ? color : muted, b: i == sel);
      final x = (xx(i) - t.width / 2).clamp(0.0, s.width - t.width).toDouble();
      t.paint(c, Offset(x, s.height - bottom + 8));
    }
  }

  @override
  bool shouldRepaint(covariant ChartPainter o) => true;
}

// ---------- App ----------
Future<void> _firebaseBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

/// Registrasi push untuk perangkat Warga (tanpa akun). Hanya token perangkat
/// dan platform yang dikirim; jangan pernah menaruh rahasia Firebase di aplikasi.
Future<void> _registerWargaFcmToken() async {
  final token = await FirebaseMessaging.instance.getToken();
  if (token == null || token.isEmpty) {
    throw StateError('Firebase mengembalikan token FCM kosong.');
  }
  await Db.c.rpc('register_warga_fcm_token', params: {
    'p_token': token,
    'p_platform': 'android',
  });
  debugPrint('FCM warga token registered successfully.');
}

Future<void> _unregisterWargaFcmToken() async {
  final token = await FirebaseMessaging.instance.getToken();
  if (token == null || token.isEmpty) return;
  await Db.c.rpc('unregister_warga_fcm_token', params: {'p_token': token});
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    await Firebase.initializeApp();
    FirebaseMessaging.onBackgroundMessage(_firebaseBackgroundHandler);
    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission(alert: true, badge: true, sound: true);
    messaging.onTokenRefresh.listen((_) async {
      try {
        await _registerWargaFcmToken();
      } catch (e) {
        debugPrint('FCM warga token refresh registration failed: $e');
      }
    });
    FirebaseMessaging.onMessage.listen((message) {
      final n = message.notification;
      if (n != null) notify(n.body ?? n.title ?? 'Notifikasi baru', title: n.title);
    });
  }
  await Db.init();
  runApp(const EZakatNU());
}

class ConfigPage extends StatelessWidget {
  const ConfigPage({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(
      body: SafeArea(
          child: Center(
              child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                      'Supabase belum dikonfigurasi.\n\nBangun ulang aplikasi dengan:\nflutter build apk --release --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...',
                      textAlign: TextAlign.center)))));
}

class EZakatNU extends StatefulWidget {
  const EZakatNU({super.key});
  @override
  State<EZakatNU> createState() => _EZakatNUState();
}

class _EZakatNUState extends State<EZakatNU> {
  void toggleTheme() => setState(() => isDayTheme = !isDayTheme);

  ThemeData _makeTheme(Brightness brightness) {
    final day = brightness == Brightness.light;
    final surface = day ? cardBgLight : const Color(0xFF171C19);
    final foreground = day ? const Color(0xFF18211C) : darkNight;
    final outline = day ? cardLineLight : const Color(0xFF343D37);
    final primary = day ? const Color(0xFF176844) : const Color(0xFF78D6A9);
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: day ? bgPageLight : const Color(0xFF0D1110),
      colorScheme:
          ColorScheme.fromSeed(seedColor: primary, brightness: brightness)
              .copyWith(
                  primary: primary,
                  onPrimary: day ? Colors.white : const Color(0xFF092016),
                  surface: surface,
                  onSurface: foreground,
                  surfaceContainerLow: surface,
                  surfaceContainer: surface,
                  surfaceContainerHigh: surface,
                  outline: outline),
      appBarTheme: AppBarTheme(
        backgroundColor:
            day ? const Color(0xFF176844) : const Color(0xFF123D2D),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: outline),
        ),
      ),
      dividerTheme: DividerThemeData(color: outline, thickness: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: day ? const Color(0xFFEEF2EF) : const Color(0xFF202722),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: outline),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'E-ZAKATNU',
      navigatorKey: navKey,
      builder: (ctx, child) {
        final mq = MediaQuery.of(ctx);
        final w = mq.size.width;
        final k = w < 340
            ? 0.88
            : w < 400
                ? 0.95
                : w < 700
                    ? 1.0
                    : w < 1100
                        ? 1.06
                        : 1.12;
        final sys = mq.textScaler.scale(10) / 10;
        return MediaQuery(
            data: mq.copyWith(
                textScaler:
                    TextScaler.linear((sys * k).clamp(0.8, 1.5).toDouble())),
            child: child!);
      },
      theme: _makeTheme(Brightness.light),
      darkTheme: _makeTheme(Brightness.dark),
      themeMode: isDayTheme ? ThemeMode.light : ThemeMode.dark,
      home: Db.ok ? const LoginPage() : const ConfigPage());
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final user = TextEditingController(), pass = TextEditingController();
  bool busy = false;
  @override
  void dispose() {
    user.dispose();
    pass.dispose();
    super.dispose();
  }

  Future<void> enterApp(String role) async {
    setState(() => busy = true);
    try {
      await st.load();
      // Only anonymous Warga devices subscribe to general public pushes.
      if (role == 'Warga') {
        try {
          await _registerWargaFcmToken();
        } catch (e) {
          debugPrint('FCM warga registration failed: $e');
          notify('Mode Warga aktif, tetapi pendaftaran notifikasi gagal: $e',
              t: NType.error);
        }
      }
      st.listen();
      if (mounted)
        Navigator.pushReplacement(
            context, MaterialPageRoute(builder: (_) => Shell(role: role)));
    } catch (e) {
      toast('Gagal memuat data: $e', NType.error);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> enter() async {
    if (user.text.trim().isEmpty || pass.text.isEmpty) {
      toast('Isi username dan sandi', NType.error);
      return;
    }
    setState(() => busy = true);
    try {
      st.me = await Db.login(user.text, pass.text);
    } catch (e) {
      toast('Username atau sandi salah, atau akun nonaktif', NType.error);
      if (mounted) setState(() => busy = false);
      return;
    }
    await enterApp(st.me!['role'] == 'super_admin' ? 'Super Admin' : 'Amil');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
        body: SafeArea(
            child: Center(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 32),
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                  child: ClipRRect(
                                      borderRadius: BorderRadius.circular(16),
                                      child: Image.asset(
                                          'assets/icon/app_icon.png',
                                          width: 64,
                                          height: 64,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              Container(
                                                  width: 64,
                                                  height: 64,
                                                  color: colors.primary,
                                                  child: Icon(
                                                      Icons.volunteer_activism,
                                                      color: colors.onPrimary,
                                                      size: 32))))),
                              const SizedBox(height: 16),
                              Text('E-ZAKATNU',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(
                                          color: colors.onSurface,
                                          fontWeight: FontWeight.w700)),
                              const SizedBox(height: 4),
                              Text('Sistem Informasi Pengelolaan Zakat',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colors.onSurfaceVariant)),
                              const SizedBox(height: 28),
                              Card(
                                  child: Padding(
                                      padding: const EdgeInsets.all(24),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Text('Login Pengelola',
                                                style: theme
                                                    .textTheme.titleLarge
                                                    ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w700)),
                                            const SizedBox(height: 6),
                                            Text(
                                                'Masuk dengan akun pengelola Anda.',
                                                style: theme
                                                    .textTheme.bodyMedium
                                                    ?.copyWith(
                                                        color: colors
                                                            .onSurfaceVariant)),
                                            const SizedBox(height: 24),
                                            TextField(
                                                controller: user,
                                                textInputAction:
                                                    TextInputAction.next,
                                                autofillHints: const [
                                                  AutofillHints.username
                                                ],
                                                decoration: const InputDecoration(
                                                    labelText:
                                                        'Username (nama Anda)',
                                                    hintText:
                                                        'Contoh: Ahmad Fauzi')),
                                            const SizedBox(height: 16),
                                            TextField(
                                                controller: pass,
                                                obscureText: true,
                                                textInputAction:
                                                    TextInputAction.done,
                                                autofillHints: const [
                                                  AutofillHints.password
                                                ],
                                                onSubmitted: (_) {
                                                  if (!busy) enter();
                                                },
                                                decoration:
                                                    const InputDecoration(
                                                        labelText: 'Sandi')),
                                            const SizedBox(height: 24),
                                            SizedBox(
                                                width: double.infinity,
                                                child: FilledButton(
                                                    onPressed:
                                                        busy ? null : enter,
                                                    style: FilledButton
                                                        .styleFrom(
                                                            minimumSize:
                                                                const Size(
                                                                    0, 52)),
                                                    child: busy
                                                        ? Semantics(
                                                            label:
                                                                'Sedang masuk',
                                                            child: SizedBox(
                                                                width: 22,
                                                                height: 22,
                                                                child: CircularProgressIndicator(
                                                                    strokeWidth:
                                                                        2.5,
                                                                    color: colors
                                                                        .primary)))
                                                        : const Text('Masuk'))),
                                            const SizedBox(height: 16),
                                            Text(
                                                'Akun amil dan admin dibuat oleh Super Admin.',
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                        color: colors
                                                            .onSurfaceVariant)),
                                          ]))),
                              const SizedBox(height: 16),
                              SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                          minimumSize: const Size(0, 52)),
                                      onPressed: () async {
                                        await st.logout();
                                        if (!context.mounted) return;
                                        st.me = null;
                                        try {
                                          await _registerWargaFcmToken();
                                        } catch (e) {
                                          debugPrint('FCM warga registration failed: $e');
                                          notify('Mode Warga aktif, tetapi pendaftaran notifikasi gagal: $e',
                                              t: NType.error);
                                        }
                                        enterApp('Warga');
                                      },
                                      child:
                                          const Text('Lanjut sebagai Warga'))),
                              const SizedBox(height: 10),
                              Text('Created by Riski SAHASS',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant))
                            ]))))));
  }
}

/// Halaman informasi "Tentang UPZISNU Kecamatan Pontianak Utara".
/// Ditutup dengan tombol X di pojok kanan atas.
/// Isi teks bisa diubah di bagian _aboutBlok di bawah ini.
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const _aboutBlok = <(String, String)>[
    (
      'Apa itu UPZISNU?',
      'UPZISNU adalah Unit Pengumpul Zakat, Infaq, dan Sedekah Nahdlatul Ulama. '
          'UPZISNU Kecamatan Pontianak Utara bertugas menerima, mengelola, dan '
          'menyalurkan zakat, infaq, serta sedekah masyarakat Kecamatan Pontianak Utara '
          'secara amanah dan transparan.'
    ),
    (
      'Yang Kami Kelola',
      '• Zakat Fitrah\n• Zakat Mal\n• Zakat Penghasilan\n• Infaq dan Sedekah'
    ),
    (
      'Bagian Amil',
      'Dari setiap zakat yang masuk, hak amil sebesar 12,5%. Sisanya disalurkan '
          'kepada penerima zakat. Infaq dan sedekah tidak dipotong dan masuk ke kas '
          'lembaga.'
    ),
    (
      'Penerima Zakat',
      'Zakat disalurkan kepada 8 golongan (asnaf): fakir, miskin, amil, muallaf, '
          'riqab, gharim, fisabilillah, dan ibnu sabil.'
    ),
    (
      'Transparansi',
      'Aplikasi E-ZAKATNU memungkinkan warga memantau pemasukan dan penyaluran '
          'zakat setiap posko secara terbuka. Setiap pembayaran punya kode transaksi '
          'yang bisa dicek lewat menu Dashboard.'
    ),
    (
      'Cara Membayar Zakat',
      'Datang langsung ke posko UPZISNU terdekat, atau hubungi admin UPZISNU '
          'melalui WhatsApp untuk membayar secara online.'
    ),
  ];

  Future<void> _chat(BuildContext c) async {
    final uri = Uri.https('wa.me', '/$adminWa', {
      'text': 'Assalamu\'alaikum, saya ingin bertanya tentang UPZISNU '
          'Kecamatan Pontianak Utara.'
    });
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (c.mounted) {
        ScaffoldMessenger.of(c).showSnackBar(const SnackBar(
            content: Text('Tidak dapat membuka WhatsApp di perangkat ini')));
      }
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
      body: Container(
          decoration: BoxDecoration(gradient: activeGradBg),
          child: SafeArea(
              child: Column(children: [
            // Bilah atas: judul di kiri, tombol X di pojok kanan atas
            Container(
                padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
                decoration: BoxDecoration(gradient: activeGradHeader),
                child: Row(children: [
                  const Expanded(
                      child: Text('Tentang UPZISNU',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w900))),
                  IconButton(
                      tooltip: 'Tutup',
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.pop(c))
                ])),
            Expanded(
                child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 700),
                        child: ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              Center(
                                  child: ClipRRect(
                                      borderRadius: BorderRadius.circular(22),
                                      child: Image.asset(
                                          'assets/icon/app_icon.png',
                                          width: 84,
                                          height: 84,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              const SizedBox(
                                                  width: 84, height: 84)))),
                              const SizedBox(height: 12),
                              Center(
                                  child: Text(
                                      'UPZISNU Kecamatan Pontianak Utara',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                          color: dark,
                                          fontSize: 20,
                                          fontWeight: FontWeight.w900))),
                              const SizedBox(height: 4),
                              Center(
                                  child: Text(
                                      'Transparan • Amanah • Terpercaya',
                                      style: TextStyle(color: mint))),
                              const SizedBox(height: 16),
                              for (final b in _aboutBlok)
                                Container(
                                    margin: const EdgeInsets.only(bottom: 12),
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                        color: cardBg,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(color: cardLine)),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(b.$1,
                                              style: TextStyle(
                                                  color: mint,
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w800)),
                                          const SizedBox(height: 6),
                                          Text(b.$2,
                                              style: TextStyle(
                                                  color: dark, height: 1.5))
                                        ])),
                              const SizedBox(height: 4),
                              SizedBox(
                                  child: FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                          backgroundColor:
                                              const Color(0xFF25D366),
                                          foregroundColor:
                                              const Color(0xFF04251A),
                                          shape: const StadiumBorder()),
                                      icon: const Icon(Icons.chat_rounded),
                                      label: const Text(
                                          'Hubungi Admin via WhatsApp',
                                          style: TextStyle(
                                              fontWeight: FontWeight.w800)),
                                      onPressed: () => _chat(c))),
                              const SizedBox(height: 16)
                            ]))))
          ]))));
}

class Shell extends StatefulWidget {
  final String role;
  const Shell({super.key, required this.role});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int idx = 0,
      sv = -1,
      cp = 0,
      cm = 0,
      ck = 0,
      csel = -1,
      rsel = -1,
      pidx = 0,
      hitP = -1;
  String q = '';
  bool searched = false;
  Muz? hit;
  final open = <int>{};
  final kodeC = TextEditingController();
  Future<List<Map<String, dynamic>>>? _hzF; // cache tabel harga zakat
  int? hzTahun;
  String get role => widget.role;
  bool get isW => role == 'Warga';
  bool get isA => role == 'Amil';
  List<int> get ixs => isA ? [ai] : List.generate(st.p.length, (i) => i);
  bool get isS => role == 'Super Admin';
  List<String> get tabs => isW
      ? ['Dashboard', 'Mustahiq', 'Tabel Zakat']
      : isA
          ? ['Dashboard', 'Muzakki', 'Mustahiq', 'Tabel Zakat', 'Laporan']
          : [
              'Dashboard',
              'Muzakki',
              'Mustahiq',
              'Akun Amil',
              'Posko',
              'Tabel Zakat',
              'Laporan'
            ];
  IconData ico(String t) => switch (t) {
        'Dashboard' => Icons.dashboard_outlined,
        'Muzakki' => Icons.receipt_long_outlined,
        'Mustahiq' => Icons.people_outline,
        'Akun Amil' => Icons.manage_accounts_outlined,
        'Posko' => Icons.location_city_outlined,
        'Tabel Zakat' => Icons.table_chart_outlined,
        _ => Icons.description_outlined
      };
  Future<void> _keLogin(BuildContext c) async {
    await st.logout();
    if (c.mounted) {
      Navigator.pushReplacement(
          c, MaterialPageRoute(builder: (_) => const LoginPage()));
    }
  }

  @override
  void dispose() {
    kodeC.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: st,
      builder: (c, _) {
        final t = tabs;
        if (idx >= t.length) idx = 0;
        if (sv >= st.p.length) sv = -1;
        if (rsel >= st.p.length) rsel = -1;
        final wide = MediaQuery.sizeOf(c).width >= 720;
        final compact = MediaQuery.sizeOf(c).width < 500;
        return Scaffold(
            appBar: AppBar(
                backgroundColor: Colors.transparent,
                foregroundColor: Colors.white,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                systemOverlayStyle: SystemUiOverlayStyle.light,
                toolbarHeight: 62,
                flexibleSpace: Container(
                    decoration: BoxDecoration(
                        color: isDayTheme
                            ? const Color(0xFF176844)
                            : const Color(0xFF123D2D))),
                title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('E-ZAKATNU',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              height: 1.1)),
                      Text(isW ? 'Portal Warga' : role,
                          style: TextStyle(
                              fontSize: 11,
                              color: Colors.white70,
                              fontWeight: FontWeight.w600))
                    ]),
                actions: [
                  // Tombol "i": informasi tentang UPZISNU (khusus Warga)
                  if (isW)
                    IconButton(
                        tooltip: 'Tentang UPZISNU',
                        icon: const Icon(Icons.info_outline,
                            color: Colors.white70),
                        onPressed: () => Navigator.push(
                            c,
                            MaterialPageRoute(
                                fullscreenDialog: true,
                                builder: (_) => const AboutPage()))),
                  IconButton(
                      tooltip: isDayTheme
                          ? 'Gunakan tema malam'
                          : 'Gunakan tema siang',
                      icon: Icon(
                          isDayTheme
                              ? Icons.dark_mode_outlined
                              : Icons.light_mode_outlined,
                          color: Colors.white70),
                      onPressed: () =>
                          (context.findAncestorStateOfType<_EZakatNUState>())
                              ?.toggleTheme()),
                  if (compact)
                    IconButton(
                        tooltip: isW ? 'Masuk' : 'Keluar',
                        icon: Icon(isW ? Icons.login : Icons.logout),
                        onPressed: () => _keLogin(c))
                  else
                    Padding(
                        padding: const EdgeInsets.only(left: 4, right: 12),
                        child: (isW
                            ? FilledButton.icon(
                                style: FilledButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: const Color(0xFF044B33),
                                    iconColor: green,
                                    elevation: 0,
                                    side: BorderSide.none,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 10),
                                    shape: const StadiumBorder()),
                                icon: const Icon(Icons.login, size: 18),
                                label: const Text('Masuk',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w800)),
                                onPressed: () => _keLogin(c))
                            : FilledButton.icon(
                                style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFFE0545A),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    side: BorderSide.none,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 10),
                                    shape: const StadiumBorder()),
                                icon: const Icon(Icons.logout, size: 18),
                                label: const Text('Keluar',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w800)),
                                onPressed: () => _keLogin(c))))
                ]),
            body: Container(
                decoration: BoxDecoration(gradient: activeGradBg),
                child: Row(children: [
                  if (wide) sideNav(t),
                  Expanded(
                      child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1100),
                              child: ListView(
                                  padding: EdgeInsets.symmetric(
                                      horizontal: compact ? 16 : 28,
                                      vertical: compact ? 18 : 28),
                                  children: body(c, t[idx])))))
                ])),
            bottomNavigationBar: wide ? null : navBar(c, t));
      });

  final _navKeys = <String, GlobalKey>{};

  void selectTab(String label, int i) {
    setState(() {
      idx = i;
      if (label == 'Tabel Zakat') _hzF = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final cx = _navKeys[label]?.currentContext;
      if (cx != null) {
        Scrollable.ensureVisible(cx,
            alignment: 0.5, duration: const Duration(milliseconds: 250));
      }
    });
  }

  Widget sideNav(List<String> t) => Container(
      width: 220,
      decoration: BoxDecoration(
          color: cardBg, border: Border(right: BorderSide(color: cardLine))),
      child: SafeArea(
          top: false,
          child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 24, 12, 16),
              children: [
                Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
                    child: Text('MENU UTAMA',
                        style: TextStyle(
                            color: muted,
                            fontSize: 11,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w700))),
                for (var i = 0; i < t.length; i++)
                  Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Material(
                          color: i == idx
                              ? (isDayTheme
                                  ? const Color(0xFFE1ECE5)
                                  : const Color(0xFF26332B))
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          child: ListTile(
                              key:
                                  _navKeys.putIfAbsent(t[i], () => GlobalKey()),
                              dense: true,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                              leading: Icon(ico(t[i]),
                                  size: 21,
                                  color: i == idx ? navFgSelected : navFg),
                              title: Text(t[i],
                                  style: TextStyle(
                                      color: i == idx ? navFgSelected : navFg,
                                      fontSize: 14,
                                      fontWeight: i == idx
                                          ? FontWeight.w700
                                          : FontWeight.w500)),
                              selected: i == idx,
                              onTap: () => selectTab(t[i], i))))
              ])));

  /// Navigasi bawah dengan latar hijau gradient.
  /// Tiap menu punya lebar minimal agar teks TIDAK turun baris di layar sempit;
  /// bila total menu melebihi lebar layar (mis. Super Admin dengan 7 menu),
  /// bar bisa digeser ke samping dan menu terpilih otomatis ikut terlihat.
  Widget navBar(BuildContext c, List<String> t) {
    return DecoratedBox(
        decoration: BoxDecoration(
            color: isDayTheme ? cardBgLight : const Color(0xFF171C19),
            border: Border(top: BorderSide(color: cardLine))),
        child: Material(
            color: Colors.transparent,
            child: SafeArea(
                top: false,
                child: SizedBox(
                    height: 68,
                    child: LayoutBuilder(builder: (ctx, bc) {
                      final w = bc.maxWidth < 560
                          ? math.max(76.0, bc.maxWidth / math.min(t.length, 4))
                          : bc.maxWidth / t.length;
                      return SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(children: [
                            for (var i = 0; i < t.length; i++)
                              navItem(t[i], i, w, t)
                          ]));
                    })))));
  }

  Widget navItem(String label, int i, double w, List<String> t) {
    final on = i == idx;
    return SizedBox(
        key: _navKeys.putIfAbsent(label, () => GlobalKey()),
        width: w,
        child: InkWell(
            onTap: () => selectTab(label, i),
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                  decoration: BoxDecoration(
                      color: on
                          ? (isDayTheme
                              ? const Color(0xFFE1ECE5)
                              : const Color(0xFF26332B))
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8)),
                  child: Icon(ico(label), color: on ? navFgSelected : navFg)),
              const SizedBox(height: 3),
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label,
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight:
                                  on ? FontWeight.w800 : FontWeight.w600,
                              color: on ? navFgSelected : navFg))))
            ])));
  }

  List<Widget> body(BuildContext c, String t) => switch (t) {
        'Dashboard' => isW ? wDash(c) : sDash(c),
        'Mustahiq' => isW ? wMus(c) : sMus(c),
        'Muzakki' => muzPage(c),
        'Akun Amil' => akunPage(c),
        'Posko' => poskoPage(c),
        'Tabel Zakat' => zakatPage(c),
        _ => lapPage(c)
      };

  // ----- Dashboard -----
  final _gf = <String, Future<List<Map<String, dynamic>>>>{};
  Future<List<Map<String, dynamic>>> _grafik(int? pid, String mode) {
    if (_gf.length > 30) _gf.clear();
    return _gf.putIfAbsent('${st.ver}|$pid|$mode', () => Db.grafik(pid, mode));
  }

  Widget chartCard(int i) {
    const modes = ['jam', 'hari', 'bulan'];
    const modeL = ['Per Jam', 'Harian', 'Bulanan'];
    const modeT = ['8 jam terakhir', '7 hari terakhir', '8 bulan terakhir'];
    const mets = [
      'Zakat uang',
      'Zakat beras',
      'Infaq & sedekah',
      'Pendapatan amil'
    ];
    const mc = [green, green, green, green]; // satu warna untuk semua filter
    final pid = i >= 0 && i < st.p.length ? st.p[i].id : null;
    String fmt(double v) => cm == 1 ? '${kgs(v)} kg' : rp(v);
    return card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (var k = 0; k < 3; k++)
          chip(
              modeL[k],
              cp == k,
              () => setState(() {
                    cp = k;
                    csel = -1;
                  }),
              green)
      ]),
      const SizedBox(height: 4),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (var k = 0; k < mets.length; k++)
          chip(
              mets[k],
              cm == k,
              () => setState(() {
                    cm = k;
                    csel = -1;
                  }),
              mc[k])
      ]),
      const SizedBox(height: 4),
      Wrap(spacing: 8, runSpacing: 4, children: [
        chip('Per periode', ck == 0, () => setState(() => ck = 0), green),
        chip('Kumulatif', ck == 1, () => setState(() => ck = 1), green)
      ]),
      const SizedBox(height: 12),
      FutureBuilder<List<Map<String, dynamic>>>(
          future: _grafik(pid, modes[cp]),
          builder: (c, snap) {
            if (snap.hasError) {
              return Text('Gagal memuat grafik: ${Db.err(snap.error!)}',
                  style: TextStyle(color: red));
            }
            if (!snap.hasData) {
              return const SizedBox(
                  height: 190,
                  child: Center(child: CircularProgressIndicator()));
            }
            final rows = snap.data!;
            if (rows.length < 2) return const Text('Belum ada data.');
            final sfx = ck == 1 ? '_kum' : '';
            final vals = [
              for (final r in rows)
                switch (cm) {
                  0 => nv(r['uang$sfx']).toDouble(),
                  1 => nv(r['beras$sfx']).toDouble(),
                  2 => nv(r['infaq_sedekah$sfx']).toDouble(),
                  // Pendapatan amil = hak amil tetap 12,5% dari zakat uang
                  _ => nv(r['uang$sfx']).toDouble() * HAK_AMIL / 100
                }
            ];
            final labels = [for (final r in rows) '${r['label']}'];
            final si = csel >= 0 && csel < vals.length ? csel : vals.length - 1;
            final total = vals.fold<double>(0, (a, b) => a + b);
            final k = mc[cm];
            return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LayoutBuilder(builder: (c, bc) {
                    void pickAt(double dx) {
                      final w =
                          bc.maxWidth - ChartPainter.left - ChartPainter.right;
                      final n =
                          ((dx - ChartPainter.left) / w * (vals.length - 1))
                              .round()
                              .clamp(0, vals.length - 1)
                              .toInt();
                      if (n != csel) setState(() => csel = n);
                    }

                    return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) => pickAt(d.localPosition.dx),
                        onHorizontalDragUpdate: (d) =>
                            pickAt(d.localPosition.dx),
                        child: SizedBox(
                            height: bc.maxWidth >= 700 ? 280 : 190,
                            width: double.infinity,
                            child: CustomPaint(
                                painter:
                                    ChartPainter(vals, labels, si, k, fmt))));
                  }),
                  const SizedBox(height: 8),
                  Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                          color: k.withAlpha(25),
                          borderRadius: BorderRadius.circular(12)),
                      child: Text(
                          '${labels[si]}  •  ${fmt(vals[si])}'
                          '${ck == 0 ? '\nTotal ${modeT[cp]}: ${fmt(total)}' : ''}',
                          style: TextStyle(
                              color: isDayTheme ? dark : Colors.white,
                              fontWeight: FontWeight.w800))),
                  const SizedBox(height: 6),
                  Text(
                      '${ck == 1 ? 'Kumulatif' : 'Per periode'} ${mets[cm].toLowerCase()}${cm == 3 ? ' (12,5% dari zakat uang)' : ''} • ${modeT[cp]} • ${i < 0 || i >= st.p.length ? 'Seluruh posko' : nm(i)}. Ketuk grafik untuk melihat angka tiap titik.',
                      style: TextStyle(color: muted, fontSize: 12))
                ]);
          })
    ]));
  }

  Widget poskoSum(int i) {
    final d = st.p[i].mus.where((m) => m.done).length, n = st.p[i].mus.length;
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(nmw(i), style: bold)),
            const SizedBox(width: 8),
            Flexible(
                child: Text('$d/$n tersalurkan', textAlign: TextAlign.right))
          ]),
          bar(n == 0 ? 0 : d / n, teal)
        ]));
  }

  Widget filterChips() => Wrap(spacing: 8, runSpacing: 4, children: [
        for (var i = 0; i <= st.p.length; i++)
          chip(
              i == 0 ? 'Keseluruhan' : nm(i - 1),
              sv == i - 1,
              () => setState(() {
                    sv = i - 1;
                    csel = -1;
                  }),
              green)
      ]);

  String amilLabel(int x) {
    final ls = x < 0 || x >= st.p.length ? st.p : [st.p[x]];
    final b = ls.fold<double>(0, (a, p) => a + p.berasAmil);
    var t = 'Pemasukan amil (12,5% zakat)';
    if (b > 0) t += ' + ${kgs(b)} kg beras';
    return t;
  }

  Widget col(String a, String b, Color k) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(a,
            style:
                TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: k)),
        FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(b,
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w900, color: dark)))
      ]);

  Widget pair(String t, double a, double b, String Function(double) f, Color k,
          IconData ic) =>
      Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          color: cardBg,
          surfaceTintColor: Colors.transparent,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: cardLine)),
          child: Container(
              decoration: BoxDecoration(
                  border: Border(left: BorderSide(color: k, width: 4))),
              padding: const EdgeInsets.all(14),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      CircleAvatar(
                          radius: 14,
                          backgroundColor: k.withAlpha(45),
                          child: Icon(ic, color: k, size: 16)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(t, style: bold))
                    ]),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(child: col('MASUK', f(a), k)),
                      Expanded(child: col('TERSALURKAN', f(b), k))
                    ]),
                    bar(a > 0 ? b / a : 0, k),
                    Text(
                        '${a > 0 ? (b / a * 100).round() : 0}% telah tersalurkan',
                        style: TextStyle(color: muted))
                  ])));

  /// Cari transaksi berdasarkan kode (dari ketikan maupun hasil scan QR).
  Future<void> cariKode(String kode) async {
    final k = kode.trim();
    if (k.isEmpty) {
      toast('Masukkan kode transaksi atau scan QR', NType.error);
      return;
    }
    try {
      final r = await Db.cariTransaksi(k);
      hit = r == null
          ? null
          : Muz('${r['kode_transaksi']}', '${r['nama']}', jl(r['jenis']),
              fdate(r['tanggal']),
              uang: nv(r['zakat_uang']),
              beras: nv(r['zakat_beras']),
              infaq: nv(r['infaq']),
              sedekah: nv(r['sedekah']));
      hitP = r == null
          ? 0
          : st.p.indexWhere(
              (p) => '${r['posko']}'.startsWith('Posko ${pad(p.nomor)}'));
      if (mounted) setState(() => searched = true);
    } catch (e) {
      toast('Gagal mencari: ${Db.err(e)}', NType.error);
    }
  }

  /// Buka kamera, baca QR pada nota, lalu langsung tampilkan datanya.
  Future<void> scanQr(BuildContext c) async {
    final kode = await Navigator.push<String>(
        c, MaterialPageRoute(builder: (_) => const ScanPage()));
    if (kode == null || kode.isEmpty) return;
    kodeC.text = kode;
    await cariKode(kode);
  }

  /// Buka WhatsApp admin dengan pesan awal yang sudah terisi.
  Future<void> chatAdmin() async {
    final uri = Uri.https('wa.me', '/$adminWa', {
      'text': 'Assalamu\'alaikum, saya ingin membayar zakat via online. '
          'Mohon informasinya.'
    });
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) toast('Tidak dapat membuka WhatsApp', NType.error);
    } catch (_) {
      toast('Tidak dapat membuka WhatsApp di perangkat ini', NType.error);
    }
  }

  List<Widget> wDash(BuildContext c) {
    return [
      hero(
          'Aplikasi pemantau pengelolaan zakat, infak, dan sedekah, milik UPZISNU Kecamatan Pontianak Utara secara digital.',
          'Transparan • Amanah • Terpercaya'),
      h('Ringkasan Pengelolaan', sv < 0 ? 'Seluruh posko' : nmw(sv)),
      filterChips(),
      const SizedBox(height: 10),
      twin([
        pair('Zakat Uang', tot((p) => p.uang, sv), tot((p) => p.uangS, sv), rp,
            green, Icons.payments_outlined),
        pair('Zakat Beras', tot((p) => p.beras, sv), tot((p) => p.berasS, sv),
            (x) => '${kgs(x)} kg', green, Icons.grain)
      ]),
      grid([
        metric(Icons.groups_outlined, rp(tot((p) => p.amil, sv)), amilLabel(sv),
            green),
        metric(kasIcon, rp(tot((p) => p.kas, sv)), 'Kas infaq & sedekah', green)
      ]),
      h('Perkembangan Zakat', 'Pemasukan'),
      chartCard(sv),
      h('Cari Data Muzakki', 'Ketik kode transaksi atau scan QR di nota'),
      card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: TextField(
                  controller: kodeC,
                  onSubmitted: (_) => cariKode(kodeC.text),
                  decoration: const InputDecoration(
                      hintText: '01/12/20.30/12/26',
                      border: OutlineInputBorder()))),
          const SizedBox(width: 8),
          // Fitur scan QR di sisi kolom pencarian
          SizedBox(
              height: 56,
              child: FilledButton.icon(
                  onPressed: () => scanQr(c),
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan QR')))
        ]),
        const SizedBox(height: 8),
        btn('Cari transaksi', () => cariKode(kodeC.text)),
        if (searched && hit == null)
          const Text('Kode transaksi tidak ditemukan.',
              style: TextStyle(color: red, fontWeight: FontWeight.bold)),
        if (searched && hit != null)
          Card(
              color: cardBg,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                  side: const BorderSide(color: green, width: 1.5),
                  borderRadius: BorderRadius.circular(12)),
              child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Dashboard Transaksi', style: bold),
                        Text(
                            '${hit!.nama} • ${hit!.jenis}\nKode: ${hit!.kode}\n${nm(hitP)}',
                            style: TextStyle(color: muted)),
                        const SizedBox(height: 8),
                        grid([
                          metric(Icons.payments_outlined, rp(hit!.uang),
                              'Zakat uang'),
                          metric(Icons.grain, '${kgs(hit!.beras)} kg',
                              'Zakat beras'),
                          metric(
                              Icons.favorite_border, rp(hit!.infaq), 'Infaq'),
                          metric(Icons.volunteer_activism, rp(hit!.sedekah),
                              'Sedekah')
                        ], maxCols: 2),
                        const SizedBox(height: 8),
                        btn(
                            '✕ Tutup dashboard',
                            () => setState(() {
                                  searched = false;
                                  hit = null;
                                }),
                            sec: true)
                      ])))
      ])),
      h('Bayar Zakat Online', 'Hubungi admin UPZISNU'),
      card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
            'Ingin membayar zakat via online? klik tombol dibawah ini untuk menghubungi admin UPZISNU Kecamatan Pontianak Utara.',
            style: TextStyle(color: dark, height: 1.4)),
        const SizedBox(height: 12),
        SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF25D366),
                    foregroundColor: const Color(0xFF04251A),
                    shape: const StadiumBorder()),
                icon: const Icon(Icons.chat_rounded),
                label: const Text('Chat Admin via WhatsApp',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                onPressed: chatAdmin))
      ]))
    ];
  }

  /// Dasbor Amil dan Super Admin: desain yang sama dengan dasbor Warga.
  List<Widget> sDash(BuildContext c) {
    final x = isA ? ai : sv;
    final ix =
        isA ? [ai] : (sv < 0 ? List.generate(st.p.length, (i) => i) : [sv]);
    return [
      hero(
          isA ? 'Dashboard Amil' : 'Dashboard Super Admin',
          isA
              ? 'Akses terbatas • ${nmw(ai)}'
              : 'Transparan • Amanah • Terpercaya'),
      h('Ringkasan Pengelolaan',
          isA ? nmw(ai) : (sv < 0 ? 'Seluruh posko' : nmw(sv))),
      if (!isA) ...[filterChips(), const SizedBox(height: 10)],
      twin([
        pair('Zakat Uang', tot((p) => p.uang, x), tot((p) => p.uangS, x), rp,
            green, Icons.payments_outlined),
        pair('Zakat Beras', tot((p) => p.beras, x), tot((p) => p.berasS, x),
            (v) => '${kgs(v)} kg', green, Icons.grain)
      ]),
      grid([
        metric(Icons.groups_outlined, rp(tot((p) => p.amil, x)), amilLabel(x),
            green),
        metric(kasIcon, rp(tot((p) => p.kas, x)), 'Kas infaq & sedekah', green)
      ]),
      h('Perkembangan Zakat',
          isA ? nm(ai) : (sv < 0 ? 'Seluruh posko' : nm(sv))),
      chartCard(x),
      h('Penyaluran ke Mustahiq', 'Jumlah penerima yang sudah disalurkan'),
      card(Column(children: [for (final i in ix) poskoSum(i)]))
    ];
  }

  // ----- Mustahiq -----
  Widget thumb(Mus m) => m.foto != null
      ? ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.network(m.foto!,
              width: 40,
              height: 40,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) =>
                  const Icon(Icons.broken_image_outlined)))
      : Icon(
          m.done ? Icons.image_not_supported_outlined : Icons.hourglass_empty,
          color: muted);
  void viewPhoto(BuildContext c, Mus m) => showDialog(
      context: c,
      builder: (d) => Dialog(
          insetPadding: const EdgeInsets.all(16),
          child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxWidth: 520,
                  maxHeight: MediaQuery.of(d).size.height * 0.85),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                    child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Bukti penyaluran',
                            style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: dark)))),
                Flexible(
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(m.foto!,
                                fit: BoxFit.contain,
                                loadingBuilder: (_, w, p) => p == null
                                    ? w
                                    : const SizedBox(
                                        height: 160,
                                        child: Center(
                                            child:
                                                CircularProgressIndicator())),
                                errorBuilder: (_, __, ___) => const Padding(
                                    padding: EdgeInsets.all(24),
                                    child: Text('Foto tidak dapat dimuat')))))),
                Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                    child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('${m.nama} • ${m.tgl}'))),
                Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: TextButton(
                            onPressed: () => Navigator.pop(d),
                            child: const Text('Tutup'))))
              ]))));

  Widget musTile(BuildContext c, Mus m) => InkWell(
      onTap: m.foto != null ? () => viewPhoto(c, m) : null,
      child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 44, height: 44, child: Center(child: thumb(m))),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(m.nama, style: bold),
                  Text(m.alamat, style: TextStyle(color: muted)),
                  const SizedBox(height: 4),
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    tag(gl(m.gol), mint, icon: Icons.category_outlined),
                    tag(m.done ? 'Disalurkan ${m.tgl}' : 'Belum disalurkan',
                        mint),
                    if (m.done)
                      tag('Uang: ${rp(m.nUang)}', mint,
                          icon: Icons.payments_outlined),
                    if (m.done)
                      tag('Beras: ${kgs(m.nBeras)} kg', mint,
                          icon: Icons.grain),
                    if (m.foto != null)
                      tag('Lihat foto', mint, icon: Icons.photo_outlined)
                  ])
                ]))
          ])));

  List<Widget> wMus(BuildContext c) => [
        h('Data Mustahiq',
            'Pantau progres penyaluran zakat pada setiap posko.'),
        for (var i = 0; i < st.p.length; i++)
          card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            poskoSum(i),
            Text(
                '${st.p[i].mus.where((m) => !m.done).length} mustahiq belum menerima penyaluran',
                style: TextStyle(color: muted)),
            const SizedBox(height: 8),
            btn(
                open.contains(i)
                    ? 'Tutup rincian penyaluran'
                    : 'Rincian penyaluran',
                () => setState(
                    () => open.contains(i) ? open.remove(i) : open.add(i)),
                sec: true),
            if (open.contains(i))
              st.p[i].mus.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(children: [
                        Icon(Icons.inbox_outlined, color: muted, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(
                                'Belum ada rincian mustahiq di posko ini.',
                                style: TextStyle(color: muted)))
                      ]))
                  : ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 320),
                      child: ListView(shrinkWrap: true, children: [
                        for (final m in st.p[i].mus) musTile(c, m)
                      ]))
          ]))
      ];

  void salur(BuildContext c, int i, Mus m) {
    Uint8List? img;
    String? er;
    final u = TextEditingController(), b = TextEditingController();
    showDialog(
        context: c,
        builder: (d) => StatefulBuilder(
            builder: (d, set) => AlertDialog(
                    title: Text('Konfirmasi penyaluran: ${m.nama}'),
                    content: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('Pilih metode foto bukti penyaluran:'),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        OutlinedButton.icon(
                            icon: const Icon(Icons.upload_file),
                            label: const Text('Upload'),
                            onPressed: () async {
                              final x = await pick(ImageSource.gallery);
                              if (x != null) set(() => img = x);
                            }),
                        OutlinedButton.icon(
                            icon: const Icon(Icons.photo_camera),
                            label: const Text('Kamera'),
                            onPressed: () async {
                              final x = await pick(ImageSource.camera);
                              if (x != null) set(() => img = x);
                            })
                      ]),
                      const SizedBox(height: 10),
                      img == null
                          ? const Text('Belum ada foto.')
                          : Image.memory(img!, height: 200),
                      TextField(
                          controller: u,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'Nominal uang disalurkan (Rp)')),
                      TextField(
                          controller: b,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'Beras disalurkan (kg)')),
                      if (er != null)
                        Text(er!,
                            style: TextStyle(
                                color: red, fontWeight: FontWeight.bold))
                    ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(d),
                          child: const Text('Batal')),
                      FilledButton(
                          onPressed: () async {
                            if (img == null) {
                              set(() =>
                                  er = 'Tambahkan foto bukti terlebih dahulu');
                              return;
                            }
                            final r = await tryDb(
                                () => Db.konfirmasiPenyaluran(
                                    mustahiqId: m.id,
                                    poskoId: st.p[i].id,
                                    foto: img!,
                                    nominalUang: num.tryParse(u.text) ?? 0,
                                    nominalBeras: num.tryParse(b.text) ?? 0),
                                ok: 'Penyaluran ke ${m.nama} berhasil dikonfirmasi');
                            if (r == null) {
                              Navigator.pop(d);
                            } else {
                              set(() => er = r);
                            }
                          },
                          child: const Text('Konfirmasi'))
                    ])));
  }

  List<Widget> sMus(BuildContext c) => [
        h('Data Mustahiq', 'Data penerima zakat dan status penyaluran'),
        for (final i in ixs) ...[
          h(nmw(i), '${st.p[i].mus.length} mustahiq'),
          btn(
              '＋ Tambah Mustahiq',
              () => formDlg(c, 'Tambah Mustahiq • ${nm(i)}', [
                    const F('Nama lengkap'),
                    const F('Alamat'),
                    const F('Golongan penerima zakat', o: GOLOPT)
                  ], (v) async {
                    if (v[0].trim().isEmpty || v[1].trim().isEmpty)
                      return 'Nama dan alamat wajib diisi';
                    final g = gkey(v[2]);
                    if (g == null) return 'Pilih golongan penerima zakat';
                    return tryDb(
                        () => Db.tambahMustahiq(
                            st.p[i].id, v[0].trim(), v[1].trim(), g),
                        ok: 'Data mustahiq ditambahkan');
                  })),
          for (final m in st.p[i].mus)
            card(
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              musTile(c, m),
              Wrap(children: [
                if (!m.done)
                  TextButton(
                      onPressed: () => salur(c, i, m),
                      child: const Text('Salurkan + foto')),
                if (!isA)
                  TextButton(
                      onPressed: () => formDlg(
                          c,
                          'Edit Mustahiq',
                          [
                            F('Nama', v: m.nama),
                            F('Alamat', v: m.alamat),
                            F('Golongan penerima zakat',
                                v: m.gol == null ? GOLOPT.first : gl(m.gol),
                                o: GOLOPT)
                          ],
                          (v) => tryDb(() async {
                            final rows = await Db.c.from('mustahiq').update({
                              'nama': v[0].trim().isEmpty ? m.nama : v[0].trim(),
                              'alamat': v[1].trim().isEmpty ? m.alamat : v[1].trim(),
                              'golongan': gkey(v[2])
                            }).eq('id', m.id).select('id');
                            if (rows.isEmpty) {
                              throw Exception('Data tidak ditemukan atau akun tidak memiliki izin mengubahnya');
                            }
                          }, ok: 'Data mustahiq diperbarui')),
                      child: const Text('Edit')),
                if (isS || (isA && !m.done))
                  TextButton(
                      onPressed: () => confirm(
                          c,
                          'Hapus data ${m.nama}?',
                          () => act(() => Db.hapusMustahiq(m.id),
                              ok: 'Data mustahiq dihapus')),
                      child: const Text('Hapus'))
              ])
            ]))
        ]
      ];

  // ----- Muzakki -----
  Future<void> imz(BuildContext c) async {
    if (st.p.isEmpty) {
      notify('Buat posko terlebih dahulu sebelum menginput muzakki.',
          t: NType.error);
      return;
    }
    final opts = poskoOpts;
    final o = isA ? 0 : 1; // super admin memilih posko di kolom pertama
    Map<String, dynamic>? made;
    var madeIdx = ai;
    await formDlg(c, 'Input Data Muzakki', [
      if (!isA)
        F('Posko',
            v: sv >= 0 && sv < opts.length ? opts[sv] : opts.first, o: opts),
      const F('Nama muzakki'),
      const F('Jenis zakat', o: JZ),
      const F('Jumlah zakat uang (Rp)', n: true),
      const F('Jumlah zakat beras (kg)', n: true),
      const F('Jumlah infaq (Rp)', n: true),
      const F('Jumlah sedekah (Rp)', n: true),
      const F('Saya telah memeriksa ulang data di atas', c: true)
    ], (v) async {
      final pi = isA ? ai : opts.indexOf(v[0]);
      final u = num.tryParse(v[o + 2]) ?? 0,
          b = num.tryParse(v[o + 3]) ?? 0,
          inf = num.tryParse(v[o + 4]) ?? 0,
          sd = num.tryParse(v[o + 5]) ?? 0;
      if (pi < 0) return 'Pilih posko';
      if (v[o].trim().isEmpty) return 'Nama muzakki wajib diisi';
      if (u < 0 || b < 0 || inf < 0 || sd < 0)
        return 'Jumlah tidak boleh negatif';
      if (u + b + inf + sd <= 0) return 'Isi minimal satu jumlah';
      if (v[o + 6] != 'true') return 'Centang konfirmasi pemeriksaan ulang';
      return tryDb(() async {
        made = await Db.tambahMuzakki(
            poskoId: st.p[pi].id,
            nama: v[o].trim(),
            jenis: jkey(v[o + 1]),
            uang: u,
            beras: b,
            infaq: inf,
            sedekah: sd);
        madeIdx = pi;
      }, ok: 'Data muzakki tersimpan');
    });
    if (made != null && mounted) nota(c, madeIdx, Muz.fromMap(made!));
  }

  void emz(BuildContext c, Muz m) => formDlg(
      c,
      'Edit Data Muzakki',
      [
        F('Nama', v: m.nama),
        F('Jenis zakat', v: m.jenis, o: JZ),
        F('Zakat uang (Rp)', v: '${m.uang}', n: true),
        F('Zakat beras (kg)', v: '${m.beras}', n: true),
        F('Infaq (Rp)', v: '${m.infaq}', n: true),
        F('Sedekah (Rp)', v: '${m.sedekah}', n: true)
      ],
      (v) => tryDb(() async {
            final rows = await Db.c.from('muzakki').update({
              'nama': v[0].trim().isEmpty ? m.nama : v[0].trim(),
              'jenis': jkey(v[1]),
              'zakat_uang': num.tryParse(v[2]) ?? 0,
              'zakat_beras': num.tryParse(v[3]) ?? 0,
              'infaq': num.tryParse(v[4]) ?? 0,
              'sedekah': num.tryParse(v[5]) ?? 0
            }).eq('id', m.id).select('id');
            if (rows.isEmpty) {
              throw Exception('Transaksi tidak ditemukan atau akun tidak memiliki izin mengubahnya');
            }
          }, ok: 'Data muzakki diperbarui'));

  List<Widget> muzPage(BuildContext c) => [
        h('Data Muzakki',
            isA ? 'Seluruh transaksi ${nm(ai)}' : 'Data muzakki seluruh posko'),
        btn('＋ Input Data Muzakki', () => imz(c)),
        TextField(
            decoration: const InputDecoration(
                hintText: 'Cari nama / kode transaksi',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder()),
            onChanged: (v) => setState(() => q = v.toLowerCase())),
        for (final i in ixs) ...[
          h(nm(i), '${st.p[i].muz.length} transaksi'),
          for (final m in st.p[i].muz.where(
              (m) => q.isEmpty || (m.nama + m.kode).toLowerCase().contains(q)))
            card(
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.nama, style: bold),
              Text('${m.jenis} • ${m.label}'),
              Text('Kode: ${m.kode} • ${m.tgl}',
                  style: TextStyle(color: muted)),
              Wrap(children: [
                TextButton.icon(
                    onPressed: () => nota(c, i, m),
                    icon: const Icon(Icons.print, size: 18),
                    label: const Text('Cetak nota')),
                if (isS)
                  TextButton(
                      onPressed: () => emz(c, m), child: const Text('Edit')),
                if (isS)
                  TextButton(
                      onPressed: () => confirm(
                          c,
                          'Hapus data ${m.nama}?',
                          () => act(
                              () async {
                                final rows = await Db.c
                                    .from('muzakki')
                                    .delete()
                                    .eq('id', m.id)
                                    .select('id');
                                if (rows.isEmpty) {
                                  throw Exception('Transaksi tidak ditemukan atau akun tidak memiliki izin menghapusnya');
                                }
                              },
                              ok: 'Data muzakki dihapus')),
                      child: const Text('Hapus'))
              ])
            ]))
        ]
      ];

  // ----- Akun & Posko (Super Admin) -----
  List<String> get poskoOpts => List.generate(st.p.length, nmw);

  void kredensial(BuildContext c, String user, String pass) => showDialog(
      context: c,
      builder: (d) => AlertDialog(
              title: const Text('Akun amil berhasil dibuat'),
              content: SingleChildScrollView(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    const Text('Berikan data login berikut kepada amil:'),
                    const SizedBox(height: 10),
                    SelectableText('Username: $user\nSandi: $pass',
                        style: bold),
                    const SizedBox(height: 10),
                    Text(
                        'Sandi tidak dapat dilihat lagi setelah dialog ini ditutup.',
                        style: TextStyle(fontSize: 12, color: muted))
                  ])),
              actions: [
                TextButton(
                    onPressed: () {
                      Clipboard.setData(
                          ClipboardData(text: 'Username: $user\nSandi: $pass'));
                      notify('Data login disalin', t: NType.success);
                    },
                    child: const Text('Salin')),
                FilledButton(
                    onPressed: () => Navigator.pop(d),
                    child: const Text('Selesai'))
              ]));

  void buatAkun(BuildContext c) {
    if (st.p.isEmpty) {
      notify('Buat posko terlebih dahulu sebelum membuat akun amil.',
          t: NType.error);
      return;
    }
    final opts = poskoOpts;
    String? user, pass;
    formDlg(c, 'Buat Akun Amil', [
      const F('Nama amil (dipakai sebagai username login)'),
      F('Posko', v: opts.first, o: opts),
      const F('Sandi amil (minimal 6 karakter)')
    ], (v) async {
      final pi = opts.indexOf(v[1]);
      if (v[0].trim().isEmpty) return 'Nama amil wajib diisi';
      if (pi < 0) return 'Pilih posko';
      if (v[2].length < 6) return 'Sandi minimal 6 karakter';
      return tryDb(() async {
        user = await Db.buatAkun(v[0].trim(), st.p[pi].id, v[2]);
        pass = v[2];
      }, ok: 'Akun amil berhasil dibuat');
    }).then((_) {
      if (user != null && c.mounted) kredensial(c, user!, pass ?? '');
    });
  }

  void eak(BuildContext c, Akun a) {
    final opts = poskoOpts;
    formDlg(c, 'Edit Akun Amil', [
      F('Nama amil (dipakai sebagai username login)', v: a.nama),
      F('Posko', v: nmw(a.posko), o: opts),
      const F('Sandi baru (kosongkan jika tidak diganti)')
    ], (v) {
      final pi = opts.indexOf(v[1]);
      if (v[0].trim().isEmpty || pi < 0) return 'Lengkapi nama dan posko';
      if (v[2].isNotEmpty && v[2].length < 6) return 'Sandi minimal 6 karakter';
      return tryDb(
          () => Db.editAkun(
              a.id, v[0].trim(), st.p[pi].id, v[2].isEmpty ? null : v[2]),
          ok: v[2].isEmpty
              ? 'Akun amil diperbarui'
              : 'Akun dan sandi amil diperbarui');
    });
  }

  List<Widget> akunPage(BuildContext c) => [
        h('Akun Amil',
            'Buat, edit, dan kelola akun amil langsung dari aplikasi.'),
        btn('＋ Buat Akun Amil', () => buatAkun(c)),
        for (final a in st.akun)
          card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(a.nama, style: bold)),
              tag(a.aktif ? 'Aktif' : 'Nonaktif', a.aktif ? green : red)
            ]),
            const SizedBox(height: 4),
            Text('${a.user} • ${nmw(a.posko)}', style: TextStyle(color: muted)),
            Wrap(children: [
              TextButton(onPressed: () => eak(c, a), child: const Text('Edit')),
              TextButton(
                  onPressed: () => act(
                      () => Db.c
                          .from('profiles')
                          .update({'aktif': !a.aktif}).eq('id', a.id),
                      ok: a.aktif ? 'Akun dinonaktifkan' : 'Akun diaktifkan'),
                  child: Text(a.aktif ? 'Nonaktifkan' : 'Aktifkan')),
              TextButton(
                  onPressed: () => confirm(
                      c,
                      'Hapus akun ${a.nama} (${a.user}) secara permanen? Akun login juga ikut terhapus dan tidak bisa dikembalikan.',
                      () => act(() => Db.hapusAkun(a.id),
                          ok: 'Akun amil dihapus')),
                  child: const Text('Hapus'))
            ])
          ]))
      ];

  void epk(BuildContext c, int i) => formDlg(
          c,
          i < 0 ? 'Tambah Posko' : 'Edit Posko',
          [F('Nama wilayah', v: i < 0 ? '' : st.p[i].wilayah)], (v) {
        final w = v[0].trim();
        if (w.isEmpty) return 'Isi nama wilayah';
        if (i < 0) {
          final no = st.p.fold<int>(0, (a, p) => p.nomor > a ? p.nomor : a) + 1;
          return tryDb(
              () => Db.c.from('poskos').insert(
                  {'nomor': no, 'nama': 'Posko ${pad(no)}', 'wilayah': w}),
              ok: 'Posko ditambahkan');
        }
        return tryDb(
            () =>
                Db.c.from('poskos').update({'wilayah': w}).eq('id', st.p[i].id),
            ok: 'Posko diperbarui');
      });
  void dpk(BuildContext c, int i) => confirm(c,
          'Hapus ${nm(i)} secara permanen beserta seluruh data muzakki, mustahiq, foto bukti, dan akun amilnya? Tindakan ini tidak bisa dibatalkan.',
          () {
        final id = st.p[i].id;
        setState(() {
          sv = -1;
          rsel = -1;
          open.clear();
        });
        act(() => Db.hapusPosko(id), ok: 'Posko dan seluruh datanya dihapus');
      });
  List<Widget> poskoPage(BuildContext c) => [
        h('Manajemen Posko',
            'Tambahkan posko baru. Hak amil ditetapkan 12,5% dari zakat.'),
        btn('＋ Tambah Posko', () => epk(c, -1)),
        for (var i = 0; i < st.p.length; i++)
          card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(nmw(i), style: bold),
            Text(
                '${st.p[i].mus.length} mustahiq • ${st.p[i].muz.length} transaksi • hak amil 12,5%',
                style: TextStyle(color: muted)),
            Wrap(children: [
              TextButton(onPressed: () => epk(c, i), child: const Text('Edit')),
              TextButton(onPressed: () => dpk(c, i), child: const Text('Hapus'))
            ])
          ]))
      ];

  // ----- Tabel Zakat (harga per kelas; hanya super admin yang bisa mengubah) -----
  Widget hzRow(String a, String b,
          {bool head = false, bool alt = false, bool kosong = false}) =>
      Container(
          padding:
              EdgeInsets.symmetric(horizontal: 16, vertical: head ? 12 : 15),
          decoration: BoxDecoration(
              color: head
                  ? green.withAlpha(70)
                  : (alt ? Colors.white.withAlpha(8) : null),
              border: Border(bottom: BorderSide(color: cardLine))),
          child: Row(children: [
            Expanded(
                child: Text(a,
                    style: TextStyle(
                        fontWeight: head ? FontWeight.w800 : FontWeight.w600,
                        color: head ? mint : dark))),
            const SizedBox(width: 12),
            Flexible(
                child: Text(b,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                        fontWeight: head ? FontWeight.w800 : FontWeight.w900,
                        fontSize: head ? 14 : 16,
                        color: head ? mint : (kosong ? muted : dark))))
          ]));

  void editHarga(BuildContext c, int th, Map<int, num> harga) =>
      formDlg(c, 'Edit Harga Zakat $th M', [
        for (var k = 1; k <= 6; k++)
          F('Kelas $k (Rp)', v: '${(harga[k] ?? 0).round()}', n: true)
      ], (v) async {
        // titik dianggap pemisah ribuan, koma sebagai desimal
        final h = [
          for (final x in v)
            num.tryParse(x.trim().replaceAll('.', '').replaceAll(',', '.'))
        ];
        if (h.any((x) => x == null || x < 0)) {
          return 'Isi semua harga dengan angka yang benar (tidak boleh negatif)';
        }
        final r = await tryDb(() => Db.simpanHarga(th, [for (final x in h) x!]),
            ok: 'Harga zakat $th M diperbarui');
        if (r == null && mounted) setState(() => _hzF = null);
        return r;
      });

  void tambahTahunHarga(BuildContext c, List<int> ada) {
    final next = ada.isEmpty ? DateTime.now().year + 1 : ada.first + 1;
    formDlg(c, 'Tambah Tahun Harga Zakat',
        [F('Tahun Masehi (contoh: $next)', v: '$next', n: true)], (v) async {
      final t = int.tryParse(v[0].trim());
      if (t == null || t < 2000 || t > 2200) {
        return 'Isi tahun yang benar, contoh $next';
      }
      if (ada.contains(t)) return 'Tahun $t sudah ada';
      final r = await tryDb(() => Db.tambahTahunHarga(t),
          ok: 'Tahun $t ditambahkan. Silakan isi harganya');
      if (r == null && mounted) {
        setState(() {
          hzTahun = t;
          _hzF = null;
        });
      }
      return r;
    });
  }

  List<Widget> zakatPage(BuildContext c) {
    _hzF ??= Db.hargaZakat();
    return [
      h('Tabel Zakat',
          'Harga zakat per kelas sesuai ketetapan Kementerian Agama'),
      FutureBuilder<List<Map<String, dynamic>>>(
          future: _hzF,
          builder: (ctx, snap) {
            if (snap.hasError) {
              return card(Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Gagal memuat tabel zakat: ${Db.err(snap.error!)}',
                        style: TextStyle(color: red)),
                    const SizedBox(height: 8),
                    btn('Coba lagi', () => setState(() => _hzF = null),
                        sec: true)
                  ]));
            }
            if (!snap.hasData) {
              return const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()));
            }
            final rows = snap.data!;
            final tahun = <int>{for (final r in rows) nv(r['tahun']).toInt()}
                .toList()
              ..sort((a, b) => b.compareTo(a));
            if (tahun.isEmpty) {
              return card(Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Belum ada data harga zakat.',
                        style: TextStyle(color: muted)),
                    if (isS) ...[
                      const SizedBox(height: 8),
                      btn('＋ Tambah tahun', () => tambahTahunHarga(c, tahun))
                    ]
                  ]));
            }
            final th = hzTahun != null && tahun.contains(hzTahun)
                ? hzTahun!
                : tahun.first;
            final harga = <int, num>{
              for (final r in rows)
                if (nv(r['tahun']).toInt() == th)
                  nv(r['kelas']).toInt(): nv(r['harga'])
            };
            final upd = [
              for (final r in rows)
                if (nv(r['tahun']).toInt() == th && r['updated_at'] != null)
                  '${r['updated_at']}'
            ]..sort();
            return Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(spacing: 8, runSpacing: 4, children: [
                            for (final t in tahun)
                              chip('$t M', th == t,
                                  () => setState(() => hzTahun = t), green)
                          ]),
                          const SizedBox(height: 12),
                          Card(
                              margin: EdgeInsets.zero,
                              color: cardBg,
                              elevation: 0,
                              surfaceTintColor: Colors.transparent,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(color: cardLine)),
                              child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Icon(Icons.info_outline,
                                            size: 19, color: mint),
                                        const SizedBox(width: 10),
                                        Expanded(
                                            child: Text(
                                                'Harga zakat per orang. Nilai untuk 2–6 orang dihitung dari harga kelas dikalikan jumlah orang.',
                                                style: TextStyle(
                                                    color: muted,
                                                    fontSize: 13,
                                                    height: 1.4)))
                                      ]))),
                          const SizedBox(height: 12),
                          Card(
                              margin: EdgeInsets.zero,
                              color: cardBg,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(color: cardLine)),
                              clipBehavior: Clip.antiAlias,
                              child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: SizedBox(
                                      width: 736,
                                      child: Column(children: [
                                        Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 16, vertical: 12),
                                            decoration: BoxDecoration(
                                                color: green.withAlpha(70),
                                                border: Border(
                                                    bottom: BorderSide(
                                                        color: cardLine))),
                                            child: Row(children: [
                                              SizedBox(
                                                  width: 128,
                                                  child: Text('Kelas',
                                                      style: TextStyle(
                                                          color: mint,
                                                          fontWeight: FontWeight
                                                              .w800))),
                                              Expanded(
                                                  child: Text('Harga zakat',
                                                      textAlign:
                                                          TextAlign.center,
                                                      style: TextStyle(
                                                          color: mint,
                                                          fontWeight:
                                                              FontWeight.w800)))
                                            ])),
                                        Container(
                                            padding: const EdgeInsets.fromLTRB(
                                                16, 10, 16, 10),
                                            decoration: BoxDecoration(
                                                color: green.withAlpha(20),
                                                border: Border(
                                                    bottom: BorderSide(
                                                        color: cardLine))),
                                            child: Row(children: [
                                              const SizedBox(width: 128),
                                              for (var orang = 1;
                                                  orang <= 6;
                                                  orang++) ...[
                                                if (orang > 1)
                                                  Container(
                                                      width: 1,
                                                      height: 20,
                                                      color: cardLine),
                                                Expanded(
                                                    child: Text('$orang orang',
                                                        textAlign:
                                                            TextAlign.center,
                                                        style: TextStyle(
                                                            color: mint,
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight
                                                                    .w700)))
                                              ]
                                            ])),
                                        for (var k = 1; k <= 6; k++)
                                          Container(
                                              color: k.isEven
                                                  ? green.withAlpha(12)
                                                  : null,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 16,
                                                      vertical: 13),
                                              child: Row(children: [
                                                SizedBox(
                                                    width: 128,
                                                    child: Text('Kelas $k',
                                                        style: bold)),
                                                for (var orang = 1;
                                                    orang <= 6;
                                                    orang++) ...[
                                                  if (orang > 1)
                                                    Container(
                                                        width: 1,
                                                        height: 28,
                                                        color: cardLine),
                                                  Expanded(
                                                      child: Padding(
                                                          padding:
                                                              const EdgeInsets.symmetric(
                                                                  horizontal:
                                                                      3),
                                                          child: Text(
                                                              (harga[k] ?? 0) > 0
                                                                  ? rp((harga[k]! *
                                                                          orang)
                                                                      .round())
                                                                  : '—',
                                                              textAlign: TextAlign
                                                                  .center,
                                                              maxLines: 1,
                                                              softWrap: false,
                                                              style: TextStyle(
                                                                  color: (harga[k] ?? 0) > 0
                                                                      ? dark
                                                                      : muted,
                                                                  fontSize: 13,
                                                                  fontWeight: orang == 1
                                                                      ? FontWeight
                                                                          .w800
                                                                      : FontWeight
                                                                          .w600))))
                                                ]
                                              ]))
                                      ])))),
                          const SizedBox(height: 10),
                          Text(
                              'Harga mengikuti keputusan Kementerian Agama dan dapat berubah setiap tahun.'
                              '${upd.isEmpty ? '' : '\nTerakhir diperbarui: ${fdate(upd.last)}'}',
                              style: TextStyle(color: muted, fontSize: 12.5)),
                          if (isS) ...[
                            const SizedBox(height: 14),
                            btn('Edit harga tahun $th M',
                                () => editHarga(c, th, harga)),
                            btn('＋ Tambah tahun',
                                () => tambahTahunHarga(c, tahun),
                                sec: true)
                          ]
                        ])));
          })
    ];
  }

  // ----- Laporan -----
  /// Batas awal periode laporan (null = semua periode).
  DateTime? get _from {
    final n = DateTime.now();
    return pidx == 0
        ? DateTime(n.year, n.month, 1)
        : pidx == 1
            ? DateTime(n.year, n.month, n.day)
            : null;
  }

  bool inP(DateTime? d) {
    final f = _from;
    return f == null || (d != null && !d.isBefore(f));
  }

  String get rangeText {
    final f = _from;
    if (f == null) return 'seluruh data';
    return pidx == 1
        ? today()
        : '${pad(f.day)}/${pad(f.month)}/${f.year} - ${today()}';
  }

  Map<String, List<List<String>>> sections(List<int> ix) {
    final a = <List<String>>[];
    double tu = 0, tus = 0, tb = 0, tbs = 0, ti = 0, ta = 0;
    for (final i in ix) {
      final p = st.p[i];
      final mz = p.muz.where((m) => inP(m.at)).toList();
      final sl = p.mus.where((m) => m.done && inP(m.tglD)).toList();
      final u = mz.fold<double>(0, (x, m) => x + m.uang),
          b = mz.fold<double>(0, (x, m) => x + m.beras),
          inf = mz.fold<double>(0, (x, m) => x + m.infaq + m.sedekah),
          us = sl.fold<double>(0, (x, m) => x + m.nUang),
          bs = sl.fold<double>(0, (x, m) => x + m.nBeras),
          am = u * p.persen / 100;
      tu += u;
      tus += us;
      tb += b;
      tbs += bs;
      ti += inf;
      ta += am;
      a.add([
        nm(i),
        rp(u),
        rp(us),
        '${kgs(b)} kg',
        '${kgs(bs)} kg',
        rp(inf),
        rp(am)
      ]);
    }
    return {
      'A. Rekapitulasi Penerimaan dan Penyaluran': [
        [
          'Posko',
          'Uang masuk',
          'Uang salur',
          'Beras masuk',
          'Beras salur',
          'Infaq & sedekah',
          'Hak amil'
        ],
        ...a,
        [
          'Total',
          rp(tu),
          rp(tus),
          '${kgs(tb)} kg',
          '${kgs(tbs)} kg',
          rp(ti),
          rp(ta)
        ]
      ],
      'B. Data Muzakki': [
        ['Tanggal', 'Kode', 'Nama', 'Jenis', 'Jumlah'],
        for (final i in ix)
          for (final m in st.p[i].muz.where((m) => inP(m.at)))
            [m.tgl, m.kode, m.nama, m.jenis, m.label]
      ],
      'C. Status Penyaluran Mustahiq': [
        [
          'Posko',
          'Total mustahiq',
          'Disalurkan (periode ini)',
          'Belum disalurkan'
        ],
        for (final i in ix)
          [
            nm(i),
            '${st.p[i].mus.length}',
            '${st.p[i].mus.where((m) => m.done && inP(m.tglD)).length}',
            '${st.p[i].mus.where((m) => !m.done).length}'
          ]
      ]
    };
  }

  List<Widget> lapPage(BuildContext c) {
    final ix = isA
            ? [ai]
            : (rsel < 0 ? List.generate(st.p.length, (i) => i) : [rsel]),
        secs = sections(ix);
    final judul =
        'Laporan ${ix.length > 1 ? 'Seluruh Posko' : nm(ix.first)} - ${PER[pidx]} ($rangeText)';
    return [
      h('Laporan',
          isA ? 'Laporan khusus ${nm(ai)}' : 'Laporan gabungan seluruh posko'),
      card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Ekspor laporan', style: bold),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
            value: pidx,
            decoration: const InputDecoration(labelText: 'Periode'),
            items: [
              for (var k = 0; k < 3; k++)
                DropdownMenuItem(value: k, child: Text(PER[k]))
            ],
            onChanged: (v) => setState(() => pidx = v!)),
        if (!isA) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
              value: rsel,
              decoration: const InputDecoration(labelText: 'Posko'),
              items: [
                const DropdownMenuItem(value: -1, child: Text('Semua posko')),
                for (var i = 0; i < st.p.length; i++)
                  DropdownMenuItem(value: i, child: Text(nm(i)))
              ],
              onChanged: (v) => setState(() => rsel = v!))
        ],
        const SizedBox(height: 10),
        btn('Unduh PDF', () => eksporPdf(judul, secs)),
        btn('Ekspor Excel (.xlsx)', () async {
          setOnFileSaved((path) {
            toast('File Excel disimpan:\n$path', NType.success);
          });
          await eksporExcel(judul, secs);
        }, sec: true)
      ])),
      h('Pratinjau Dokumen', 'Siap cetak'),
      Card(
          color: Colors.white,
          child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Center(
                        child: Text('E-ZAKATNU',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: Colors.black))),
                    const Center(
                        child: Text('Sistem Informasi Pengelolaan Zakat',
                            style: TextStyle(color: Colors.black))),
                    const Divider(thickness: 2, color: Colors.black),
                    Center(
                        child: Text('LAPORAN PENGELOLAAN ZAKAT',
                            style: bold.copyWith(color: Colors.black))),
                    Center(
                        child: Text(judul.replaceFirst('Laporan ', ''),
                            style: TextStyle(color: Colors.black))),
                    for (final e in secs.entries) ...[
                      Padding(
                          padding: const EdgeInsets.only(top: 14, bottom: 4),
                          child: Text(e.key,
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black))),
                      SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Table(
                              defaultColumnWidth: const IntrinsicColumnWidth(),
                              border: TableBorder.all(color: Colors.black54),
                              children: [
                                for (var r = 0; r < e.value.length; r++)
                                  TableRow(
                                      decoration: BoxDecoration(
                                          color:
                                              r == 0 || e.value[r][0] == 'Total'
                                                  ? const Color(0xFFD3EDDF)
                                                  : null),
                                      children: [
                                        for (final cell in e.value[r])
                                          Padding(
                                              padding: const EdgeInsets.all(6),
                                              child: Text(cell,
                                                  style: TextStyle(
                                                      fontSize: 12,
                                                      color: Colors.black,
                                                      fontWeight: r == 0
                                                          ? FontWeight.bold
                                                          : FontWeight.normal)))
                                      ])
                              ]))
                    ]
                  ])))
    ];
  }
}
