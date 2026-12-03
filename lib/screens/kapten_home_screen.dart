import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../utils/wib_helper.dart';
import 'implant_selection_screen.dart';
import 'kapten_confirm_screen.dart';
import 'login_screen.dart';

class KaptenHomeScreen extends StatefulWidget {
  const KaptenHomeScreen({super.key});

  @override
  State<KaptenHomeScreen> createState() => _KaptenHomeScreenState();
}

class _KaptenHomeScreenState extends State<KaptenHomeScreen>
    with WidgetsBindingObserver {
  String _driverName = 'Kapten';
  String _implantName = '';
  String _titikName = '';
  int _currentImplantId = 0;
  List<Map<String, dynamic>> _implants = [];
  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _isSwitching = false;
  String? _error;
  String? _successMsg;

  /// Cegah percobaan refresh token (select-implant) berulang tanpa henti.
  bool _tokenRefreshAttempted = false;

  // Data sebelumnya (untuk info card): AWB + Koli + Ecer per-wilayah,
  // lalu HV per-wilayah JKT/SEG/BTN, 3 seksi berurutan:
  // AWB HV (baru) → Koli HV → Ecer HV. Total tampilan = jkt + seg + btn
  // agar data lama Opsi A (nilai di jkt, seg/btn = 0) tetap benar.
  int _prevAwb = 0;
  int _prevKoliJkt = 0, _prevKoliSeg = 0, _prevKoliBtn = 0;
  int _prevEcerJkt = 0, _prevEcerSeg = 0, _prevEcerBtn = 0;
  int _prevAwbHvJkt = 0, _prevAwbHvSeg = 0, _prevAwbHvBtn = 0;
  int _prevKoliHvJkt = 0, _prevKoliHvSeg = 0, _prevKoliHvBtn = 0;
  int _prevEcerHvJkt = 0, _prevEcerHvSeg = 0, _prevEcerHvBtn = 0;
  bool _isOldData = false;

  // Controllers — input angka (mulai kosong, hint '0' sebagai placeholder).
  // Parser (_ctrl) membaca string kosong sebagai 0, jadi submit tetap aman.
  // Urutan HV di layar: AWB HV → Koli HV → Ecer HV, masing-masing JKT/SEG/BTN.
  final _awbController = TextEditingController();
  final _koliJktController = TextEditingController();
  final _koliSegController = TextEditingController();
  final _koliBtnController = TextEditingController();
  final _ecerJktController = TextEditingController();
  final _ecerSegController = TextEditingController();
  final _ecerBtnController = TextEditingController();
  final _awbHvJktController = TextEditingController();
  final _awbHvSegController = TextEditingController();
  final _awbHvBtnController = TextEditingController();
  final _koliHvJktController = TextEditingController();
  final _koliHvSegController = TextEditingController();
  final _koliHvBtnController = TextEditingController();
  final _ecerHvJktController = TextEditingController();
  final _ecerHvSegController = TextEditingController();
  final _ecerHvBtnController = TextEditingController();
  String? _fotoPath;
  final _catatanController = TextEditingController();

  // Mode edit: id baris input_kapten yang sedang dikoreksi + foto lama.
  int? _editingInputId;
  String? _editingFotoUrl;
  String? _editingCreatedAt;
  final _formKey = GlobalKey();

  // Ritase selection — jam hanya menentukan tab yang tersedia; kapten yang
  // menentukan tab mana dipilih. Pilihan tidak diubah otomatis setelah itu.
  int _ritaseKe = 1;
  int _selectedRitaseId = 0;
  Set<int> _ritaseTersedia = {};
  Map<int, Map<String, dynamic>> _ritaseByKe = {};
  String? _noRitaseMessage;
  int _ritFetchSeq = 0;
  bool _isConfirming = false;
  Timer? _ritAvailabilityTimer;

  /// Jumlah grup input yang menunggu konfirmasi driver (badge AppBar)
  int _pendingCount = 0;

  /// Sisa per grup hari ini (dari konfirmasi-penjemputan) — kartu "Data saat
  /// ini" menampilkan SISA, bukan total input.
  List<Map<String, dynamic>> _sisaGrup = [];

  int _toInt(dynamic v) => (v as num?)?.toInt() ?? 0;

  /// Entri sisa untuk Rit aktif (jenis selalu outgoing di layar ini).
  Map<String, dynamic>? _sisaRit() {
    for (final s in _sisaGrup) {
      if ((s['jenis_ritase'] ?? '') == 'outgoing' &&
          _toInt(s['ritase_ke']) == _ritaseKe) {
        return s;
      }
    }
    return null;
  }

  void _zeroPrev() {
    _prevAwb = 0;
    _prevKoliJkt = 0;
    _prevKoliSeg = 0;
    _prevKoliBtn = 0;
    _prevEcerJkt = 0;
    _prevEcerSeg = 0;
    _prevEcerBtn = 0;
    _prevAwbHvJkt = 0;
    _prevAwbHvSeg = 0;
    _prevAwbHvBtn = 0;
    _prevKoliHvJkt = 0;
    _prevKoliHvSeg = 0;
    _prevKoliHvBtn = 0;
    _prevEcerHvJkt = 0;
    _prevEcerHvSeg = 0;
    _prevEcerHvBtn = 0;
    _isOldData = false;
    _sisaGrup = [];
  }

  List<TextEditingController> get _allControllers => [
    _awbController,
    _koliJktController,
    _koliSegController,
    _koliBtnController,
    _ecerJktController,
    _ecerSegController,
    _ecerBtnController,
    _awbHvJktController,
    _awbHvSegController,
    _awbHvBtnController,
    _koliHvJktController,
    _koliHvSegController,
    _koliHvBtnController,
    _ecerHvJktController,
    _ecerHvSegController,
    _ecerHvBtnController,
    _catatanController,
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _hitungRitaseTersedia();
    _muatDaftarRitase();
    _loadInitialData();
    _ritAvailabilityTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) _hitungRitaseTersedia();
    });
  }

  /// Jam WIB hanya menentukan Rit mana yang boleh dipilih.
  /// Rit 1: 00.00–19.59, Rit 2: 16.00–23.59, Rit 3: 20.00–03.00.
  void _hitungRitaseTersedia() {
    final now = nowWIB();
    final menit = now.hour * 60 + now.minute;
    final tersedia = <int>{};
    if (menit >= 5 && menit <= 1199) tersedia.add(1);
    if (menit >= 960) tersedia.add(2);
    if (menit >= 1200 || menit <= 180) tersedia.add(3);
    if (!mounted) return;
    setState(() => _ritaseTersedia = tersedia);
  }

  /// Muat ritase yang benar-benar tersedia untuk lokasi kapten dari backend.
  /// Daftar ini hanya dipakai sebagai penanda & sumber id_ritase; pilihan
  /// tab kapten tetap berlaku apa pun jamnya.
  Future<void> _muatDaftarRitase() async {
    final idSebelumnya = _selectedRitaseId;
    try {
      final rows = await ApiClient.fetchKaptenRitase();
      if (!mounted) return;
      final byKe = <int, Map<String, dynamic>>{};
      for (final r in rows) {
        final ke = _toInt(r['ritase_ke']);
        if (ke < 1 || ke > 3) continue;
        final id = _toInt(r['id_ritase']);
        if (id <= 0) continue;
        final ada = byKe[ke];
        final statusBaru = (r['status'] ?? '').toString();
        final statusLama = (ada?['status'] ?? '').toString();
        final prioritasBaru = statusBaru == 'berjalan' ? 2 : 1;
        final prioritasLama = statusLama == 'berjalan' ? 2 : 1;
        if (ada == null ||
            prioritasBaru > prioritasLama ||
            (prioritasBaru == prioritasLama && id > _toInt(ada['id_ritase']))) {
          byKe[ke] = r;
        }
      }
      setState(() {
        _ritaseByKe = byKe;
        _noRitaseMessage = null;

        // Pilihan kapten tidak diganti oleh daftar backend. id_ritase hanya
        // dipakai saat konfirmasi, bukan syarat input.
        _selectedRitaseId = _toInt(byKe[_ritaseKe]?['id_ritase']);
        if (!_ritaseTersedia.contains(_ritaseKe)) {
          // Default awal murni berdasarkan jam yang tersedia.
          for (final ke in [1, 2, 3]) {
            if (_ritaseTersedia.contains(ke)) {
              _ritaseKe = ke;
              _selectedRitaseId = _toInt(byKe[ke]?['id_ritase']);
              break;
            }
          }
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _ritaseByKe = {};
        _selectedRitaseId = 0;
      });
    }
    if (mounted && _selectedRitaseId != idSebelumnya) {
      _fetchRitData();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    // Segarkan data tanpa mengganti pilihan Rit kapten.
    _hitungRitaseTersedia();
    _muatDaftarRitase();
    _refreshPendingCount();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ritAvailabilityTimer?.cancel();
    for (final c in _allControllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final cfg = await ApiClient.loadDriverConfig();
      _driverName = cfg['driver_name'] ?? 'Kapten';
      _currentImplantId = await ApiClient.getImplantId();
    } catch (_) {}

    // Panggil satu per satu: kegagalan satu endpoint (mis. token lama tanpa
    // klaim implant) tidak boleh mengosongkan nama & daftar implant sekaligus.
    Map<String, dynamic>? implantInfo;
    List<Map<String, dynamic>> implants = [];
    List<Map<String, dynamic>> pending = [];
    try {
      implantInfo = await ApiClient.fetchKaptenImplantInfo();
    } catch (_) {}
    try {
      implants = await ApiClient.getMyImplants();
    } catch (_) {}
    try {
      pending = await ApiClient.fetchPendingConfirmations();
    } catch (_) {}

    _implants = implants;
    _pendingCount = pending.length;

    var name = (implantInfo?['nama_implant'] ?? '').toString();
    if (name.isEmpty) {
      for (final m in implants) {
        if (_toInt(m['id_implant']) == _currentImplantId) {
          name = (m['nama_implant'] ?? '').toString();
          break;
        }
      }
    }
    if (name.isEmpty && implants.isNotEmpty) {
      Map<String, dynamic>? utama;
      for (final m in implants) {
        if ((m['peran'] ?? 'utama') == 'utama') {
          utama ??= m;
        }
      }
      final pick = utama ?? implants.first;
      name = (pick['nama_implant'] ?? '').toString();
      if (_currentImplantId == 0) {
        _currentImplantId = _toInt(pick['id_implant']);
      }
    }
    _implantName = name;
    _titikName = '';
    for (final m in implants) {
      if (_toInt(m['id_implant']) == _currentImplantId) {
        _titikName = (m['nama_titik_implant'] ?? '').toString();
        break;
      }
    }

    // Token sesi lama mungkin belum memuat id_implant → implant-info 400.
    // Mint token baru sekali dari implant yang tersimpan.
    if (implantInfo == null &&
        _currentImplantId > 0 &&
        !_tokenRefreshAttempted) {
      _tokenRefreshAttempted = true;
      try {
        final result = await ApiClient.selectImplant(_currentImplantId);
        final token = result?['token'] as String?;
        if (token != null && token.isNotEmpty) {
          await ApiClient.saveToken(token);
          await _loadInitialData();
          return;
        }
      } catch (_) {}
    }

    await _fetchRitData();

    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  /// Buka layar pemilihan implant (dipakai bila daftar belum termuat).
  Future<void> _openImplantSelection() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ImplantSelectionScreen()),
    );
    if (mounted) _loadInitialData();
  }

  /// Ambil data milik Rit aktif: total input (today-cargo) + sisa grup.
  /// Dipanggil saat buka layar, ganti tab Rit, setelah submit, dan setelah
  /// kembali dari Konfirmasi Pengambilan.
  Future<void> _fetchRitData() async {
    Map<String, dynamic>? todayData;
    List<Map<String, dynamic>> sisaGrup = [];
    final seq = ++_ritFetchSeq;
    final ritKe = _ritaseKe;
    final idRitase = _selectedRitaseId;
    final tanggal = todayISO_WIB();
    try {
      final results = await Future.wait([
        ApiClient.fetchTodayCargo(
          idRitase: idRitase > 0 ? idRitase : null,
          jenisRitase: 'outgoing',
          ritaseKe: ritKe,
          tanggal: tanggal,
        ),
        ApiClient.fetchKonfirmasiPenjemputan(tanggal: tanggal),
      ]);
      todayData = results[0];
      final kd = results[1];
      final sg = kd?['sisa_grup'];
      if (sg is List) sisaGrup = List<Map<String, dynamic>>.from(sg);
    } catch (_) {
      // Abaikan — kartu memakai fallback data lama
      if (!mounted) return;
      return;
    }
    if (!mounted ||
        seq != _ritFetchSeq ||
        ritKe != _ritaseKe ||
        idRitase != _selectedRitaseId) {
      return;
    }
    setState(() {
      if (todayData != null) {
        _prevAwb = (todayData['jumlah_awb'] as num?)?.toInt() ?? 0;
        _prevKoliJkt = (todayData['koli_jkt'] as num?)?.toInt() ?? 0;
        _prevKoliSeg = (todayData['koli_seg'] as num?)?.toInt() ?? 0;
        _prevKoliBtn = (todayData['koli_btn'] as num?)?.toInt() ?? 0;
        _prevEcerJkt = (todayData['ecer_jkt'] as num?)?.toInt() ?? 0;
        _prevEcerSeg = (todayData['ecer_seg'] as num?)?.toInt() ?? 0;
        _prevEcerBtn = (todayData['ecer_btn'] as num?)?.toInt() ?? 0;
        // HV per-wilayah (data lama Opsi A: nilai di jkt, seg/btn = 0).
        _prevAwbHvJkt = (todayData['awb_hv_jkt'] as num?)?.toInt() ?? 0;
        _prevAwbHvSeg = (todayData['awb_hv_seg'] as num?)?.toInt() ?? 0;
        _prevAwbHvBtn = (todayData['awb_hv_btn'] as num?)?.toInt() ?? 0;
        _prevKoliHvJkt = (todayData['koli_hv_jkt'] as num?)?.toInt() ?? 0;
        _prevKoliHvSeg = (todayData['koli_hv_seg'] as num?)?.toInt() ?? 0;
        _prevKoliHvBtn = (todayData['koli_hv_btn'] as num?)?.toInt() ?? 0;
        _prevEcerHvJkt = (todayData['ecer_hv_jkt'] as num?)?.toInt() ?? 0;
        _prevEcerHvSeg = (todayData['ecer_hv_seg'] as num?)?.toInt() ?? 0;
        _prevEcerHvBtn = (todayData['ecer_hv_btn'] as num?)?.toInt() ?? 0;
        _isOldData = todayData['is_ada_data'] == true;
      }
      _sisaGrup = sisaGrup;
    });
  }

  /// Refresh badge pending tanpa reload seluruh layar.
  Future<void> _refreshPendingCount() async {
    try {
      final pending = await ApiClient.fetchPendingConfirmations();
      if (mounted) setState(() => _pendingCount = pending.length);
    } catch (_) {
      // Abaikan — badge hanya info tambahan
    }
  }

  bool _hasUnsavedData() {
    for (final c in _allControllers) {
      if ((int.tryParse(c.text) ?? 0) > 0) return true;
    }
    return _fotoPath != null || _catatanController.text.trim().isNotEmpty;
  }

  void _resetForm({bool clearMessages = true}) {
    for (final c in _allControllers) {
      c.text = '';
    }
    _fotoPath = null;
    _editingInputId = null;
    _editingFotoUrl = null;
    _editingCreatedAt = null;
    if (clearMessages) {
      _successMsg = null;
      _error = null;
    }
  }

  String _formatEditingTime() {
    final jam = parseAndFormatTimeWIB(_editingCreatedAt);
    return jam ?? '-';
  }

  void _showImplantPicker() {
    if (_implants.length <= 1) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.8,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Ganti Implant',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    children: [
                      ..._implants.map((s) {
                        final id = s['id_implant'] as int? ?? 0;
                        final name = s['nama_implant'] ?? '-';
                        final kode = s['kode_implant'] ?? '';
                        final isActive = id == _currentImplantId;
                        return ListTile(
                          leading: Icon(
                            Icons.store_rounded,
                            color: isActive
                                ? const Color(0xFFFEA103)
                                : const Color(0xFF94A3B8),
                          ),
                          title: Text(
                            name,
                            style: TextStyle(
                              fontWeight: isActive
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                            ),
                          ),
                          subtitle: Text(
                            [
                              if (kode.isNotEmpty) kode,
                              if ((s['nama_titik_implant'] ?? '')
                                      .toString()
                                      .isNotEmpty &&
                                  s['nama_titik_implant'] != name)
                                'Titik: ${s['nama_titik_implant']}',
                            ].join(' • '),
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: isActive
                              ? const Icon(
                                  Icons.check_circle,
                                  color: Color(0xFFFEA103),
                                )
                              : null,
                          onTap: () {
                            Navigator.pop(ctx);
                            if (!isActive) _switchImplant(id);
                          },
                        );
                      }),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _switchImplant(int newImplantId) async {
    if (_hasUnsavedData()) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Data Belum Tersimpan'),
          content: const Text(
            'Ada data muatan yang belum dikirim. Ganti implant?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFEA103),
              ),
              child: const Text('Ganti'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    setState(() => _isSwitching = true);

    try {
      final result = await ApiClient.selectImplant(newImplantId);
      if (result != null && mounted) {
        final token = result['token'] as String?;
        if (token != null && token.isNotEmpty) {
          await ApiClient.saveToken(token);
          await ApiClient.saveImplantId(newImplantId);
          _tokenRefreshAttempted = false;

          _resetForm(clearMessages: false);

          await _loadInitialData();

          if (mounted) {
            setState(() {
              _currentImplantId = newImplantId;
              _isSwitching = false;
              // Pesan sukses/error milik implant lama ikut dibersihkan.
              _successMsg = null;
              _error = null;
            });
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSwitching = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal ganti implant: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _pickFoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.camera,
      maxWidth: 1280,
      maxHeight: 1280,
      imageQuality: 70,
    );
    if (picked != null) {
      setState(() => _fotoPath = picked.path);
    }
  }

  int _ctrl(TextEditingController c) => int.tryParse(c.text) ?? 0;

  Future<void> _submit() async {
    if (_isSubmitting || _isConfirming) return;

    // Tutup keyboard + snackbar lama di awal (bukan setelah await).
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    if (_ritaseKe == 0 || !_ritaseTersedia.contains(_ritaseKe)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ritase belum tersedia untuk Rit ini'),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }

    final selectedRitKe = _ritaseKe;
    final tanggal = todayISO_WIB();

    setState(() => _isConfirming = true);
    if (!mounted) {
      _isConfirming = false;
      return;
    }

    final awb = _ctrl(_awbController);
    final koliJkt = _ctrl(_koliJktController);
    final koliSeg = _ctrl(_koliSegController);
    final koliBtn = _ctrl(_koliBtnController);
    final ecerJkt = _ctrl(_ecerJktController);
    final ecerSeg = _ctrl(_ecerSegController);
    final ecerBtn = _ctrl(_ecerBtnController);
    final awbHvJkt = _ctrl(_awbHvJktController);
    final awbHvSeg = _ctrl(_awbHvSegController);
    final awbHvBtn = _ctrl(_awbHvBtnController);
    final koliHvJkt = _ctrl(_koliHvJktController);
    final koliHvSeg = _ctrl(_koliHvSegController);
    final koliHvBtn = _ctrl(_koliHvBtnController);
    final ecerHvJkt = _ctrl(_ecerHvJktController);
    final ecerHvSeg = _ctrl(_ecerHvSegController);
    final ecerHvBtn = _ctrl(_ecerHvBtnController);

    final totalInput =
        awb +
        koliJkt +
        koliSeg +
        koliBtn +
        ecerJkt +
        ecerSeg +
        ecerBtn +
        awbHvJkt +
        awbHvSeg +
        awbHvBtn +
        koliHvJkt +
        koliHvSeg +
        koliHvBtn +
        ecerHvJkt +
        ecerHvSeg +
        ecerHvBtn;

    if (totalInput == 0) {
      _isConfirming = false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Minimal isi salah satu jumlah muatan'),
          backgroundColor: Color(0xFFF59E0B),
        ),
      );
      return;
    }

    final editingId = _editingInputId;

    // Konfirmasi sebelum simpan (input baru / koreksi input lama).
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          editingId != null ? 'Konfirmasi Perubahan' : 'Konfirmasi Ritase',
        ),
        content: Text(
          editingId != null
              ? 'Anda akan menyimpan perubahan input pukul '
                    '${_formatEditingTime()} WIB untuk Ritase $selectedRitKe.\n\n'
                    'Lanjutkan?'
              : 'Anda akan mengirim data muatan untuk Ritase $selectedRitKe.\n\n'
                    'Apakah ritase sudah sesuai?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFEA103),
            ),
            child: Text(editingId != null ? 'Ya, Simpan' : 'Ya, Kirim'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      _isConfirming = false;
      return;
    }

    setState(() {
      _isSubmitting = true;
      _isConfirming = false;
      _successMsg = null;
      _error = null;
    });

    try {
      String? fotoUrl;
      if (_fotoPath != null) {
        fotoUrl = await ApiClient.uploadManifestPhoto(
          idRitase: 0,
          filePath: _fotoPath!,
          namaLokasi: _implantName,
        );
        if (fotoUrl == null) {
          throw Exception('Gagal mengunggah foto bukti muatan');
        }
      }

      Map<String, dynamic>? result;
      if (editingId != null) {
        result = await ApiClient.updateKaptenCargoInput(
          id: editingId,
          data: {
            'jumlah_awb': awb,
            'koli_jkt': koliJkt,
            'koli_seg': koliSeg,
            'koli_btn': koliBtn,
            'ecer_jkt': ecerJkt,
            'ecer_seg': ecerSeg,
            'ecer_btn': ecerBtn,
            'koli_hv_jkt': koliHvJkt,
            'koli_hv_seg': koliHvSeg,
            'koli_hv_btn': koliHvBtn,
            'ecer_hv_jkt': ecerHvJkt,
            'ecer_hv_seg': ecerHvSeg,
            'ecer_hv_btn': ecerHvBtn,
            'awb_hv_jkt': awbHvJkt,
            'awb_hv_seg': awbHvSeg,
            'awb_hv_btn': awbHvBtn,
            'foto_manifest_url': fotoUrl ?? _editingFotoUrl ?? '',
            'catatan': _catatanController.text.trim(),
          },
        );
      } else {
        result = await ApiClient.submitKaptenCargo(
          idRitase: 0,
          idStop: 0,
          jenisRitase: 'outgoing',
          ritaseKe: selectedRitKe,
          tanggal: tanggal,
          jumlahAwb: awb,
          koliJkt: koliJkt,
          koliSeg: koliSeg,
          koliBtn: koliBtn,
          ecerJkt: ecerJkt,
          ecerSeg: ecerSeg,
          ecerBtn: ecerBtn,
          awbHvJkt: awbHvJkt,
          awbHvSeg: awbHvSeg,
          awbHvBtn: awbHvBtn,
          koliHvJkt: koliHvJkt,
          koliHvSeg: koliHvSeg,
          koliHvBtn: koliHvBtn,
          ecerHvJkt: ecerHvJkt,
          ecerHvSeg: ecerHvSeg,
          ecerHvBtn: ecerHvBtn,
          namaLokasi: _implantName,
          fotoManifestUrl: fotoUrl,
          catatan: _catatanController.text.trim(),
        );
      }

      if (result != null && mounted) {
        final isUpdated = editingId != null || result['is_updated'] == true;

        // Refresh data Rit aktif (input + sisa) dari API
        await _fetchRitData();

        setState(() {
          _isOldData = true;
          _resetForm(clearMessages: false);
          _successMsg = isUpdated
              ? 'Data berhasil diperbarui!'
              : 'Data muatan berhasil disimpan!';
          _isSubmitting = false;
        });

        // Input baru = pending baru → refresh badge konfirmasi
        _refreshPendingCount();
        // Pop-up sukses (ganti SnackBar agar tidak tertutup keyboard).
        if (mounted) _showSuccessDialog(isUpdated);
      } else if (mounted) {
        setState(() {
          _error = 'Gagal menyimpan data muatan';
          _isSubmitting = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isSubmitting = false;
        });
      }
    }
  }

  void _showSnack(String message, {Color color = const Color(0xFFF59E0B)}) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), backgroundColor: color));
  }

  String _numText(dynamic value) {
    final n = value is num
        ? value.toInt()
        : int.tryParse(value?.toString() ?? '') ?? 0;
    return n == 0 ? '' : n.toString();
  }

  String _rowTimeLabel(Map<String, dynamic> row) {
    return parseAndFormatTimeWIB((row['created_at'] ?? '').toString()) ?? '-';
  }

  Future<void> _beginEdit(Map<String, dynamic> row) async {
    final id = _toInt(row['id']);
    if (id <= 0 || row['editable'] != true) return;

    final switching = _editingInputId != null && _editingInputId != id;
    if ((_editingInputId == null && _hasUnsavedData()) || switching) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Ganti Data?'),
          content: Text(
            'Data yang sedang diisi akan diganti dengan input pukul '
            '${_rowTimeLabel(row)} WIB.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFEA103),
              ),
              child: const Text('Lanjut'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    if (!mounted) return;

    setState(() {
      _editingInputId = id;
      _editingFotoUrl = (row['foto_manifest_url'] ?? '').toString();
      _editingCreatedAt = (row['created_at'] ?? '').toString();
      _fotoPath = null;
      _successMsg = null;
      _error = null;
      _awbController.text = _numText(row['jumlah_awb']);
      _koliJktController.text = _numText(row['koli_jkt']);
      _koliSegController.text = _numText(row['koli_seg']);
      _koliBtnController.text = _numText(row['koli_btn']);
      _ecerJktController.text = _numText(row['ecer_jkt']);
      _ecerSegController.text = _numText(row['ecer_seg']);
      _ecerBtnController.text = _numText(row['ecer_btn']);
      _awbHvJktController.text = _numText(row['awb_hv_jkt']);
      _awbHvSegController.text = _numText(row['awb_hv_seg']);
      _awbHvBtnController.text = _numText(row['awb_hv_btn']);
      _koliHvJktController.text = _numText(row['koli_hv_jkt']);
      _koliHvSegController.text = _numText(row['koli_hv_seg']);
      _koliHvBtnController.text = _numText(row['koli_hv_btn']);
      _ecerHvJktController.text = _numText(row['ecer_hv_jkt']);
      _ecerHvSegController.text = _numText(row['ecer_hv_seg']);
      _ecerHvBtnController.text = _numText(row['ecer_hv_btn']);
      _catatanController.text = (row['catatan'] ?? '').toString();
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final formCtx = _formKey.currentContext;
      if (formCtx != null) {
        Scrollable.ensureVisible(
          formCtx,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOut,
          alignment: 0.02,
        );
      }
    });
  }

  void _cancelEdit() {
    setState(() => _resetForm(clearMessages: true));
  }

  Future<void> _openInputHistory() async {
    if (_ritaseKe == 0) return;
    try {
      final rows = await ApiClient.fetchKaptenCargoInputs(
        jenisRitase: 'outgoing',
        ritaseKe: _ritaseKe,
      );
      if (!mounted) return;
      if (rows.isEmpty) {
        _showSnack('Belum ada input muatan hari ini untuk Rit $_ritaseKe');
        return;
      }

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetCtx) => Container(
          decoration: const BoxDecoration(
            color: Color(0xFFF8FAFC),
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(sheetCtx).size.height * 0.85,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Pilih Input untuk Diedit',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(sheetCtx),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: rows.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, i) =>
                          _buildInputHistoryItem(sheetCtx, rows[i]),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } catch (e) {
      _showSnack('Gagal memuat daftar input: $e', color: Colors.red);
    }
  }

  Widget _buildInputHistoryItem(
    BuildContext sheetCtx,
    Map<String, dynamic> row,
  ) {
    final editable = row['editable'] == true;
    final awb = _toInt(row['jumlah_awb']);
    final totalKoli =
        _toInt(row['koli_jkt']) +
        _toInt(row['koli_seg']) +
        _toInt(row['koli_btn']);
    final totalEcer =
        _toInt(row['ecer_jkt']) +
        _toInt(row['ecer_seg']) +
        _toInt(row['ecer_btn']);
    final totalAwbHv =
        _toInt(row['awb_hv_jkt']) +
        _toInt(row['awb_hv_seg']) +
        _toInt(row['awb_hv_btn']);
    final totalKoliHv =
        _toInt(row['koli_hv_jkt']) +
        _toInt(row['koli_hv_seg']) +
        _toInt(row['koli_hv_btn']);
    final totalEcerHv =
        _toInt(row['ecer_hv_jkt']) +
        _toInt(row['ecer_hv_seg']) +
        _toInt(row['ecer_hv_btn']);
    final catatan = (row['catatan'] ?? '').toString().trim();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.schedule_rounded,
                size: 16,
                color: Color(0xFF64748B),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Input pukul ${_rowTimeLabel(row)} WIB',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: editable
                      ? const Color(0xFFFEF3C7)
                      : const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  editable ? 'Bisa dikoreksi' : 'Terkunci',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: editable
                        ? const Color(0xFFB45309)
                        : const Color(0xFF475569),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (awb > 0)
                _buildInfoChip(
                  '$awb AWB',
                  const Color(0xFFEDE9FE),
                  const Color(0xFF6D28D9),
                ),
              if (totalKoli > 0)
                _buildInfoChip(
                  '$totalKoli Koli',
                  const Color(0xFFDBEAFE),
                  const Color(0xFF1E40AF),
                ),
              if (totalEcer > 0)
                _buildInfoChip(
                  '$totalEcer Ecer',
                  const Color(0xFFFEF9C3),
                  const Color(0xFF854D0E),
                ),
              if (totalAwbHv > 0)
                _buildInfoChip(
                  '$totalAwbHv AWB HV',
                  const Color(0xFFFDE7E7),
                  const Color(0xFFB91C1C),
                ),
              if (totalKoliHv > 0)
                _buildInfoChip(
                  '$totalKoliHv Koli HV',
                  const Color(0xFFFEF3C7),
                  const Color(0xFFB45309),
                ),
              if (totalEcerHv > 0)
                _buildInfoChip(
                  '$totalEcerHv Ecer HV',
                  const Color(0xFFFFE7E7),
                  const Color(0xFFC2410C),
                ),
            ],
          ),
          if (catatan.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Catatan: $catatan',
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF475569),
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (editable)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetCtx);
                    _confirmDeleteInput(row);
                  },
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Hapus'),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFDC2626),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetCtx);
                    _beginEdit(row);
                  },
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Ubah'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0D47A1),
                  ),
                ),
              ],
            )
          else
            const Text(
              'Sudah dikonfirmasi pengambilan; input terkunci.',
              style: TextStyle(
                fontSize: 11,
                color: Color(0xFF64748B),
                fontStyle: FontStyle.italic,
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteInput(Map<String, dynamic> row) async {
    final id = _toInt(row['id']);
    if (id <= 0) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Input?'),
        content: Text(
          'Input pukul ${_rowTimeLabel(row)} WIB akan dihapus permanen.\n\n'
          'Lanjutkan?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      final success = await ApiClient.deleteKaptenCargoInput(id);
      if (!mounted) return;
      if (!success) {
        _showSnack('Gagal menghapus input', color: Colors.red);
        return;
      }
      if (_editingInputId == id) {
        setState(() => _resetForm(clearMessages: true));
      }
      await _fetchRitData();
      _refreshPendingCount();
      _showSnack('Input berhasil dihapus', color: const Color(0xFF16A34A));
    } catch (e) {
      _showSnack('Gagal menghapus input: $e', color: Colors.red);
    }
  }

  /// Pop-up sukses setelah input tersimpan: ringkasan total akumulasi
  /// seller + Rit aktif. Satu tombol Selesai untuk menutup.
  Future<void> _showSuccessDialog(bool isUpdated) async {
    final totalKoli = _prevKoliJkt + _prevKoliSeg + _prevKoliBtn;
    final totalEcer = _prevEcerJkt + _prevEcerSeg + _prevEcerBtn;
    final totalAwbHv = _prevAwbHvJkt + _prevAwbHvSeg + _prevAwbHvBtn;
    final totalKoliHv = _prevKoliHvJkt + _prevKoliHvSeg + _prevKoliHvBtn;
    final totalEcerHv = _prevEcerHvJkt + _prevEcerHvSeg + _prevEcerHvBtn;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                color: Color(0xFFDCFCE7),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: Color(0xFF16A34A),
                size: 24,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                isUpdated
                    ? 'Data Berhasil Diperbarui!'
                    : 'Data Berhasil Disimpan!',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_implantName.isNotEmpty)
              Text(
                '$_implantName • Rit $_ritaseKe',
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF475569),
                  fontWeight: FontWeight.w600,
                ),
              ),
            const SizedBox(height: 8),
            const Text(
              'Total saat ini:',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _buildInfoChip(
                  '$_prevAwb AWB',
                  const Color(0xFFEDE9FE),
                  const Color(0xFF6D28D9),
                ),
                _buildInfoChip(
                  '$totalKoli Koli',
                  const Color(0xFFDBEAFE),
                  const Color(0xFF1E40AF),
                ),
                _buildInfoChip(
                  '$totalEcer Ecer',
                  const Color(0xFFFEF9C3),
                  const Color(0xFF854D0E),
                ),
                _buildInfoChip(
                  '$totalAwbHv AWB HV',
                  const Color(0xFFFDE7E7),
                  const Color(0xFFB91C1C),
                ),
                _buildInfoChip(
                  '$totalKoliHv Koli HV',
                  const Color(0xFFFEF3C7),
                  const Color(0xFFB45309),
                ),
                _buildInfoChip(
                  '$totalEcerHv Ecer HV',
                  const Color(0xFFFFE7E7),
                  const Color(0xFFC2410C),
                ),
              ],
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0D47A1),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'Selesai',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.logout_rounded, color: Color(0xFFDC2626)),
            SizedBox(width: 10),
            Text('Logout', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text('Yakin ingin keluar dari aplikasi?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Logout', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await AuthService.logout();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldExit = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Row(
              children: [
                Icon(Icons.exit_to_app_rounded, color: Color(0xFFDC2626)),
                SizedBox(width: 10),
                Text(
                  'Keluar Aplikasi',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ],
            ),
            content: const Text(
              'Apakah Anda yakin ingin keluar dari MustGo?',
              style: TextStyle(
                fontSize: 14,
                color: Color(0xFF475569),
                height: 1.4,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text(
                  'Batal',
                  style: TextStyle(
                    color: Colors.grey,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text(
                  'Keluar',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
        if (shouldExit == true) SystemNavigator.pop();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF1F5F9),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0D47A1),
          elevation: 0,
          automaticallyImplyLeading: false,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Kapten: $_driverName',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (_implantName.isNotEmpty)
                Text(
                  _implantName,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: Colors.white70,
                  ),
                ),
            ],
          ),
          actions: [
            Stack(
              alignment: Alignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.assignment_turned_in_rounded),
                  tooltip: 'Konfirmasi Pengambilan',
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            KaptenConfirmScreen(implantName: _implantName),
                      ),
                    ).then((_) {
                      // Konfirmasi mengubah sisa → refresh badge + data Rit.
                      _refreshPendingCount();
                      _fetchRitData();
                    });
                  },
                ),
                if (_pendingCount > 0)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Color(0xFFDC2626),
                        shape: BoxShape.circle,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 18,
                        minHeight: 18,
                      ),
                      child: Text(
                        '$_pendingCount',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            IconButton(
              icon: const Icon(Icons.logout_rounded),
              onPressed: _handleLogout,
            ),
          ],
        ),
        body: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xFF0D47A1)),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Implant info card — tappable dropdown (selalu tampil).
                    if (_implants.isNotEmpty || _implantName.isNotEmpty)
                      GestureDetector(
                        onTap: _implants.length > 1
                            ? _showImplantPicker
                            : (_implants.isEmpty
                                  ? _openImplantSelection
                                  : null),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: _isSwitching
                              ? const Center(
                                  child: Padding(
                                    padding: EdgeInsets.all(8),
                                    child: SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Color(0xFF0D47A1),
                                      ),
                                    ),
                                  ),
                                )
                              : Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: const BoxDecoration(
                                        color: Color(0xFFDBEAFE),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.store_rounded,
                                        color: Color(0xFF0D47A1),
                                        size: 24,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _implantName.isEmpty
                                                ? 'Pilih Implant'
                                                : _implantName,
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            _implantName.isEmpty
                                                ? 'Ketuk untuk memilih implant'
                                                : (_titikName.isNotEmpty &&
                                                          _titikName !=
                                                              _implantName
                                                      ? 'Titik: $_titikName'
                                                      : (_implants.length > 1
                                                            ? 'Ketuk untuk ganti implant'
                                                            : 'Seller Implant')),
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: Color(0xFF0D47A1),
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (_implants.length > 1)
                                      const Icon(
                                        Icons.unfold_more,
                                        color: Color(0xFF94A3B8),
                                        size: 20,
                                      )
                                    else if (_implants.length == 1)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFDCFCE7),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: const Text(
                                          'AKTIF',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF16A34A),
                                          ),
                                        ),
                                      )
                                    else
                                      const Icon(
                                        Icons.chevron_right,
                                        color: Color(0xFF94A3B8),
                                        size: 22,
                                      ),
                                  ],
                                ),
                        ),
                      ),

                    const SizedBox(height: 20),

                    // Ritase selector
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Pilih Ritase',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (_noRitaseMessage != null)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: const Color(0xFFFDE68A),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.schedule,
                                    size: 18,
                                    color: Color(0xFF92400E),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _noRitaseMessage!,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: Color(0xFF92400E),
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            // Ritase tabs: hanya tab yang tersedia menurut jam yang bisa diklik.
                            Row(
                              children: [1, 2, 3].map((ke) {
                                final tersedia = _ritaseTersedia.contains(ke);
                                final isSelected = _ritaseKe == ke;
                                return Expanded(
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      right: ke != 3 ? 8 : 0,
                                    ),
                                    child: GestureDetector(
                                      onTap: tersedia
                                          ? () async {
                                              if (ke == _ritaseKe) return;
                                              if (_hasUnsavedData()) {
                                                final ok = await showDialog<bool>(
                                                  context: context,
                                                  builder: (ctx) => AlertDialog(
                                                    title: const Text(
                                                      'Ganti Ritase?',
                                                    ),
                                                    content: Text(
                                                      'Data muatan yang '
                                                      'sedang diisi akan '
                                                      'dibersihkan untuk '
                                                      'pindah ke Rit $ke.',
                                                    ),
                                                    actions: [
                                                      TextButton(
                                                        onPressed: () =>
                                                            Navigator.pop(
                                                              ctx,
                                                              false,
                                                            ),
                                                        child: const Text(
                                                          'Batal',
                                                        ),
                                                      ),
                                                      FilledButton(
                                                        onPressed: () =>
                                                            Navigator.pop(
                                                              ctx,
                                                              true,
                                                            ),
                                                        style:
                                                            FilledButton.styleFrom(
                                                              backgroundColor:
                                                                  const Color(
                                                                    0xFFFEA103,
                                                                  ),
                                                            ),
                                                        child: const Text(
                                                          'Ganti',
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                );
                                                if (ok != true || !mounted) {
                                                  return;
                                                }
                                              }
                                              // Bersihkan data + pesan Rit lama agar tidak bocor ke tab baru.
                                              setState(() {
                                                _resetForm(clearMessages: true);
                                                _ritaseKe = ke;
                                                _selectedRitaseId = _toInt(
                                                  _ritaseByKe[ke]?['id_ritase'],
                                                );
                                                _zeroPrev();
                                              });
                                              _fetchRitData();
                                            }
                                          : null,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: !tersedia
                                              ? Colors.grey.shade200
                                              : isSelected
                                              ? const Color(0xFFFEA103)
                                              : const Color(0xFFF1F5F9),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          border: Border.all(
                                            color: !tersedia
                                                ? Colors.grey.shade300
                                                : isSelected
                                                ? const Color(0xFFFEA103)
                                                : const Color(0xFFE2E8F0),
                                          ),
                                        ),
                                        child: Center(
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                'Rit $ke',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.bold,
                                                  color: !tersedia
                                                      ? Colors.grey.shade500
                                                      : isSelected
                                                      ? Colors.white
                                                      : const Color(0xFF64748B),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Form section — kartu putih pembungkus judul s.d. data saat ini
                    Container(
                      key: _formKey,
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Input Data Muatan',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Isi data barang yang masuk ke implant ini',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey[600],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Mode edit input lama
                          if (_editingInputId != null)
                            _buildBanner(
                              icon: Icons.edit_note_rounded,
                              color: const Color(0xFFB45309),
                              bgColor: const Color(0xFFFFFBEB),
                              borderColor: const Color(0xFFFDE68A),
                              text:
                                  'Mode edit input pukul '
                                  '${_formatEditingTime()} WIB. '
                                  'Simpan perubahan atau batalkan.',
                            ),

                          // Error message
                          if (_error != null)
                            _buildBanner(
                              icon: Icons.error_outline,
                              color: const Color(0xFFDC2626),
                              bgColor: const Color(0xFFFEF2F2),
                              borderColor: const Color(0xFFFECACA),
                              text: _error!,
                            ),

                          // Success message
                          if (_successMsg != null)
                            _buildBanner(
                              icon: Icons.check_circle_outline,
                              color: const Color(0xFF16A34A),
                              bgColor: const Color(0xFFF0FDF4),
                              borderColor: const Color(0xFF86EFAC),
                              text: _successMsg!,
                            ),

                          // Info data sebelumnya
                          if (_isOldData) _buildPreviousDataCard(),
                        ],
                      ),
                    ),

                    // Input AWB
                    _buildInputField(
                      controller: _awbController,
                      label: 'Jumlah AWB',
                      icon: Icons.receipt_long_outlined,
                      color: const Color(0xFF6366F1),
                    ),
                    const SizedBox(height: 16),

                    // === Section KOLI ===
                    _buildSectionHeader(
                      'Koli',
                      Icons.inventory_2_outlined,
                      const Color(0xFF0D47A1),
                    ),
                    _buildRowInputs([
                      _FieldDef(
                        _koliJktController,
                        'JKT',
                        const Color(0xFF0D47A1),
                      ),
                      _FieldDef(
                        _koliSegController,
                        'SEG',
                        const Color(0xFF0284C7),
                      ),
                      _FieldDef(
                        _koliBtnController,
                        'BTN',
                        const Color(0xFF0369A1),
                      ),
                    ]),
                    const SizedBox(height: 16),

                    // === Section ECER ===
                    _buildSectionHeader(
                      'Ecer',
                      Icons.shopping_bag_outlined,
                      const Color(0xFF16A34A),
                    ),
                    _buildRowInputs([
                      _FieldDef(
                        _ecerJktController,
                        'JKT',
                        const Color(0xFF16A34A),
                      ),
                      _FieldDef(
                        _ecerSegController,
                        'SEG',
                        const Color(0xFF15803D),
                      ),
                      _FieldDef(
                        _ecerBtnController,
                        'BTN',
                        const Color(0xFF166534),
                      ),
                    ]),
                    const SizedBox(height: 16),

                    // === Section AWB HV (baru, 3 wilayah) ===
                    _buildSectionHeader(
                      'AWB HV',
                      Icons.local_offer_outlined,
                      const Color(0xFFB91C1C),
                    ),
                    _buildRowInputs([
                      _FieldDef(
                        _awbHvJktController,
                        'JKT',
                        const Color(0xFFB91C1C),
                      ),
                      _FieldDef(
                        _awbHvSegController,
                        'SEG',
                        const Color(0xFFDC2626),
                      ),
                      _FieldDef(
                        _awbHvBtnController,
                        'BTN',
                        const Color(0xFF991B1B),
                      ),
                    ]),
                    const SizedBox(height: 16),

                    // === Section KOLI HV (3 wilayah) ===
                    _buildSectionHeader(
                      'Koli HV',
                      Icons.star_outline,
                      const Color(0xFFF59E0B),
                    ),
                    _buildRowInputs([
                      _FieldDef(
                        _koliHvJktController,
                        'JKT',
                        const Color(0xFFF59E0B),
                      ),
                      _FieldDef(
                        _koliHvSegController,
                        'SEG',
                        const Color(0xFFD97706),
                      ),
                      _FieldDef(
                        _koliHvBtnController,
                        'BTN',
                        const Color(0xFFB45309),
                      ),
                    ]),
                    const SizedBox(height: 16),

                    // === Section ECER HV (3 wilayah) ===
                    _buildSectionHeader(
                      'Ecer HV',
                      Icons.star_half_outlined,
                      const Color(0xFFEA580C),
                    ),
                    _buildRowInputs([
                      _FieldDef(
                        _ecerHvJktController,
                        'JKT',
                        const Color(0xFFEA580C),
                      ),
                      _FieldDef(
                        _ecerHvSegController,
                        'SEG',
                        const Color(0xFFC2410C),
                      ),
                      _FieldDef(
                        _ecerHvBtnController,
                        'BTN',
                        const Color(0xFF9A3412),
                      ),
                    ]),
                    const SizedBox(height: 16),

                    // Foto section
                    _buildFotoSection(),
                    const SizedBox(height: 16),

                    // Catatan (opsional)
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.note_alt_outlined,
                                size: 18,
                                color: Colors.grey.shade600,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Catatan (opsional)',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _catatanController,
                            maxLines: 3,
                            minLines: 2,
                            textInputAction: TextInputAction.newline,
                            decoration: InputDecoration(
                              hintText: 'Tambahkan catatan jika diperlukan...',
                              hintStyle: TextStyle(
                                color: Colors.grey.shade400,
                                fontSize: 13,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(
                                  color: Colors.grey.shade300,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(
                                  color: Colors.grey.shade300,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(
                                  color: Color(0xFF0D47A1),
                                  width: 1.5,
                                ),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              isDense: true,
                            ),
                            style: const TextStyle(fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Submit button
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed:
                            (_isSubmitting ||
                                _isConfirming ||
                                _ritaseKe == 0 ||
                                !_ritaseTersedia.contains(_ritaseKe))
                            ? null
                            : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0D47A1),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                height: 22,
                                width: 22,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2.5,
                                ),
                              )
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    _editingInputId != null
                                        ? Icons.save_as_rounded
                                        : Icons.save_rounded,
                                    size: 22,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _editingInputId != null
                                        ? 'Simpan Perubahan'
                                        : 'Simpan Data Muatan',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    if (_editingInputId != null) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: OutlinedButton.icon(
                          onPressed: _isSubmitting ? null : _cancelEdit,
                          icon: const Icon(Icons.close_rounded, size: 20),
                          label: const Text('Batal Edit'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF64748B),
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                  ],
                ),
              ),
      ),
    );
  }

  // ─── Helper Widgets ───

  Widget _buildBanner({
    required IconData icon,
    required Color color,
    required Color bgColor,
    required Color borderColor,
    required String text,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(color: color, fontSize: 13)),
          ),
        ],
      ),
    );
  }

  /// Nilai tampil kartu "Data saat ini": SISA bila ada datanya,
  /// fallback ke total input bila data sisa gagal dimuat.
  Map<String, int> _dispValues() {
    final s = _sisaRit();
    int v(String? sisaKey, int fallback) =>
        s != null ? _toInt(s[sisaKey]) : fallback;
    return {
      'jumlah_awb': v('sisa_jumlah_awb', _prevAwb),
      'koli_jkt': v('sisa_koli_jkt', _prevKoliJkt),
      'koli_seg': v('sisa_koli_seg', _prevKoliSeg),
      'koli_btn': v('sisa_koli_btn', _prevKoliBtn),
      'ecer_jkt': v('sisa_ecer_jkt', _prevEcerJkt),
      'ecer_seg': v('sisa_ecer_seg', _prevEcerSeg),
      'ecer_btn': v('sisa_ecer_btn', _prevEcerBtn),
      'awb_hv_jkt': v('sisa_awb_hv_jkt', _prevAwbHvJkt),
      'awb_hv_seg': v('sisa_awb_hv_seg', _prevAwbHvSeg),
      'awb_hv_btn': v('sisa_awb_hv_btn', _prevAwbHvBtn),
      'koli_hv_jkt': v('sisa_koli_hv_jkt', _prevKoliHvJkt),
      'koli_hv_seg': v('sisa_koli_hv_seg', _prevKoliHvSeg),
      'koli_hv_btn': v('sisa_koli_hv_btn', _prevKoliHvBtn),
      'ecer_hv_jkt': v('sisa_ecer_hv_jkt', _prevEcerHvJkt),
      'ecer_hv_seg': v('sisa_ecer_hv_seg', _prevEcerHvSeg),
      'ecer_hv_btn': v('sisa_ecer_hv_btn', _prevEcerHvBtn),
    };
  }

  Widget _buildPreviousDataCard() {
    final d = _dispValues();
    final awb = d['jumlah_awb']!;
    final totalKoli = d['koli_jkt']! + d['koli_seg']! + d['koli_btn']!;
    final totalEcer = d['ecer_jkt']! + d['ecer_seg']! + d['ecer_btn']!;
    final totalAwbHv = d['awb_hv_jkt']! + d['awb_hv_seg']! + d['awb_hv_btn']!;
    final totalKoliHv =
        d['koli_hv_jkt']! + d['koli_hv_seg']! + d['koli_hv_btn']!;
    final totalEcerHv =
        d['ecer_hv_jkt']! + d['ecer_hv_seg']! + d['ecer_hv_btn']!;
    final allZero =
        awb == 0 &&
        totalKoli == 0 &&
        totalEcer == 0 &&
        totalAwbHv == 0 &&
        totalKoliHv == 0 &&
        totalEcerHv == 0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.info_outline,
                color: Color(0xFF2563EB),
                size: 18,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Sisa muatan saat ini',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E40AF),
                  ),
                ),
              ),
              GestureDetector(
                onTap: _showInputDetailDialog,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Detail & Edit',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF2563EB),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: Color(0xFF2563EB),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (awb > 0)
                _buildInfoChip(
                  '$awb AWB',
                  Color(0xFFEDE9FE),
                  Color(0xFF6D28D9),
                ),
              if (totalKoli > 0)
                _buildInfoChip(
                  '$totalKoli Koli',
                  Color(0xFFDBEAFE),
                  Color(0xFF1E40AF),
                ),
              if (totalEcer > 0)
                _buildInfoChip(
                  '$totalEcer Ecer',
                  Color(0xFFFEF9C3),
                  Color(0xFF854D0E),
                ),
              if (totalAwbHv > 0)
                _buildInfoChip(
                  '$totalAwbHv AWB HV',
                  Color(0xFFFDE7E7),
                  Color(0xFFB91C1C),
                ),
              if (totalKoliHv > 0)
                _buildInfoChip(
                  '$totalKoliHv Koli HV',
                  Color(0xFFFEF3C7),
                  Color(0xFFB45309),
                ),
              if (totalEcerHv > 0)
                _buildInfoChip(
                  '$totalEcerHv Ecer HV',
                  Color(0xFFFFE7E7),
                  Color(0xFFC2410C),
                ),
            ],
          ),
          const SizedBox(height: 6),
          allZero
              ? const Text(
                  'Semua muatan sudah diangkut di rit ini',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF16A34A),
                    fontWeight: FontWeight.w700,
                  ),
                )
              : Text(
                  'Ketuk Detail & Edit untuk melihat rincian dan mengoreksi input hari ini',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.blue[600],
                    fontStyle: FontStyle.italic,
                  ),
                ),
        ],
      ),
    );
  }

  /// Pop-up rincian data saat ini: pecahan sisa per wilayah (JKT/SEG/BTN)
  /// tiap kategori. Akses koreksi input lewat tombol Edit Input.
  Future<void> _showInputDetailDialog() async {
    final d = _dispValues();
    final rows = <Map<String, dynamic>>[
      {'title': 'AWB', 'total': d['jumlah_awb']!, 'regions': null, 'hv': false},
      {
        'title': 'Koli',
        'total': d['koli_jkt']! + d['koli_seg']! + d['koli_btn']!,
        'regions': [d['koli_jkt']!, d['koli_seg']!, d['koli_btn']!],
        'hv': false,
      },
      {
        'title': 'Ecer',
        'total': d['ecer_jkt']! + d['ecer_seg']! + d['ecer_btn']!,
        'regions': [d['ecer_jkt']!, d['ecer_seg']!, d['ecer_btn']!],
        'hv': false,
      },
      {
        'title': 'AWB HV',
        'total': d['awb_hv_jkt']! + d['awb_hv_seg']! + d['awb_hv_btn']!,
        'regions': [d['awb_hv_jkt']!, d['awb_hv_seg']!, d['awb_hv_btn']!],
        'hv': true,
      },
      {
        'title': 'Koli HV',
        'total': d['koli_hv_jkt']! + d['koli_hv_seg']! + d['koli_hv_btn']!,
        'regions': [d['koli_hv_jkt']!, d['koli_hv_seg']!, d['koli_hv_btn']!],
        'hv': true,
      },
      {
        'title': 'Ecer HV',
        'total': d['ecer_hv_jkt']! + d['ecer_hv_seg']! + d['ecer_hv_btn']!,
        'regions': [d['ecer_hv_jkt']!, d['ecer_hv_seg']!, d['ecer_hv_btn']!],
        'hv': true,
      },
    ];
    final visibleRows = rows.where((row) => (row['total'] as int) > 0).toList();
    final regulerRows = visibleRows.where((row) => row['hv'] != true).toList();
    final hvRows = visibleRows.where((row) => row['hv'] == true).toList();
    final showGroupLabels = regulerRows.isNotEmpty && hvRows.isNotEmpty;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Rincian Sisa Muatan',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
            if (_implantName.isNotEmpty)
              Text(
                '$_implantName • Rit $_ritaseKe',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF64748B),
                  fontWeight: FontWeight.w500,
                ),
              ),
          ],
        ),
        content: SingleChildScrollView(
          child: visibleRows.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Semua muatan sudah diangkut di rit ini',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: Color(0xFF16A34A),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildDetailTableHeader(),
                    if (regulerRows.isNotEmpty) ...[
                      if (showGroupLabels) _buildDetailSectionLabel('REGULER'),
                      _buildDetailTable(regulerRows),
                    ],
                    if (hvRows.isNotEmpty) ...[
                      if (showGroupLabels) _buildDetailSectionLabel('HV'),
                      _buildDetailTable(hvRows),
                    ],
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Tutup',
              style: TextStyle(color: Colors.grey, fontWeight: FontWeight.w600),
            ),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _openInputHistory();
            },
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
            ),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Edit Input'),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailTableHeader() {
    const columnWidths = <int, TableColumnWidth>{
      0: FlexColumnWidth(),
      1: FixedColumnWidth(42),
      2: FixedColumnWidth(42),
      3: FixedColumnWidth(42),
      4: FixedColumnWidth(52),
    };
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Table(
        columnWidths: columnWidths,
        children: [
          TableRow(
            children: [
              _buildDetailCell('KATEGORI', header: true, align: TextAlign.left),
              _buildDetailCell('JKT', header: true),
              _buildDetailCell('SEG', header: true),
              _buildDetailCell('BTN', header: true),
              _buildDetailCell('TOTAL', header: true),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDetailTable(List<Map<String, dynamic>> rows) {
    const columnWidths = <int, TableColumnWidth>{
      0: FlexColumnWidth(),
      1: FixedColumnWidth(42),
      2: FixedColumnWidth(42),
      3: FixedColumnWidth(42),
      4: FixedColumnWidth(52),
    };
    return Table(
      columnWidths: columnWidths,
      border: const TableBorder(
        horizontalInside: BorderSide(color: Color(0xFFE2E8F0)),
      ),
      children: [
        for (var i = 0; i < rows.length; i++)
          TableRow(
            decoration: BoxDecoration(
              color: i.isOdd ? const Color(0xFFF8FAFC) : Colors.transparent,
            ),
            children: [
              _buildDetailCell(
                rows[i]['title'] as String,
                align: TextAlign.left,
              ),
              ..._buildDetailRegionCells(rows[i]['regions'] as List<int>?),
              _buildDetailCell('${rows[i]['total']}', total: true),
            ],
          ),
      ],
    );
  }

  List<Widget> _buildDetailRegionCells(List<int>? regions) {
    return [
      for (var i = 0; i < 3; i++)
        _buildDetailCell(
          regions == null ? '—' : '${regions[i]}',
          muted: regions == null || regions[i] == 0,
        ),
    ];
  }

  Widget _buildDetailSectionLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 6, left: 2),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: Color(0xFF64748B),
        ),
      ),
    );
  }

  Widget _buildDetailCell(
    String text, {
    bool header = false,
    bool total = false,
    bool muted = false,
    TextAlign align = TextAlign.right,
  }) {
    late final Color color;
    if (header) {
      color = const Color(0xFF64748B);
    } else if (total) {
      color = const Color(0xFF0D47A1);
    } else if (muted) {
      color = const Color(0xFFCBD5E1);
    } else {
      color = const Color(0xFF0F172A);
    }

    late final FontWeight weight;
    if (header) {
      weight = FontWeight.w700;
    } else if (total) {
      weight = FontWeight.bold;
    } else {
      weight = FontWeight.w600;
    }

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: header ? 4 : 6,
        vertical: header ? 8 : 9,
      ),
      child: Text(
        text,
        textAlign: align,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: header ? 10 : 13,
          fontWeight: weight,
          letterSpacing: header ? 0.3 : null,
          color: color,
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String label, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRowInputs(List<_FieldDef> fields) {
    return Row(
      children: [
        for (int i = 0; i < fields.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _buildCompactInput(
              controller: fields[i].controller,
              label: fields[i].label,
              color: fields[i].color,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCompactInput({
    required TextEditingController controller,
    required String label,
    required Color color,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 4),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    hintText: '0',
                    hintStyle: TextStyle(
                      color: Color(0xFFCBD5E1),
                      fontSize: 16,
                      fontWeight: FontWeight.normal,
                    ),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              _buildQuickAddButton(controller, 10, color),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required Color color,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(12),
                    bottomLeft: Radius.circular(12),
                  ),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              Expanded(
                child: TextField(
                  controller: controller,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    hintText: '0',
                    hintStyle: TextStyle(
                      color: Color(0xFFCBD5E1),
                      fontSize: 20,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildQuickAddButton(controller, 10, color),
                  _buildQuickAddButton(controller, 100, color),
                  _buildQuickAddButton(controller, 1000, color),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFotoSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.camera_alt_outlined,
                size: 20,
                color: Color(0xFF64748B),
              ),
              SizedBox(width: 8),
              Text(
                'Foto Barang',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF334155),
                ),
              ),
            ],
          ),
          if (_editingInputId != null &&
              (_editingFotoUrl ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text(
              'Foto lama tersimpan. Ambil foto baru untuk menggantinya.',
              style: TextStyle(
                fontSize: 11,
                color: Color(0xFF64748B),
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (_fotoPath != null)
            Container(
              height: 120,
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.check_circle,
                      color: Color(0xFF16A34A),
                      size: 32,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Foto sudah diambil',
                      style: TextStyle(
                        color: Color(0xFF16A34A),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _fotoPath = null),
                      child: const Text('Hapus'),
                    ),
                  ],
                ),
              ),
            )
          else
            GestureDetector(
              onTap: _pickFoto,
              child: Container(
                height: 120,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: const Color(0xFFCBD5E1),
                    width: 1.5,
                    strokeAlign: BorderSide.strokeAlignInside,
                  ),
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.camera_alt_outlined,
                      color: Color(0xFF94A3B8),
                      size: 36,
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Tap untuk ambil foto',
                      style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildQuickAddButton(
    TextEditingController controller,
    int amount,
    Color color,
  ) {
    return InkWell(
      onTap: () {
        final current = int.tryParse(controller.text) ?? 0;
        controller.text = (current + amount).toString();
      },
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 3),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          '+$amount',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ),
    );
  }

  Widget _buildInfoChip(String label, Color bgColor, Color textColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: textColor,
        ),
      ),
    );
  }
}

class _FieldDef {
  final TextEditingController controller;
  final String label;
  final Color color;
  _FieldDef(this.controller, this.label, this.color);
}
