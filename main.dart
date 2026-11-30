import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ComboLockScreenApp());
}

class ComboLockScreenApp extends StatelessWidget {
  const ComboLockScreenApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tài Chính & Từ Vựng Khóa',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0B0E14),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF38BDF8),
          secondary: Color(0xFF34D399),
          surface: Color(0xFF151A24),
        ),
      ),
      home: const ComboHomeScreen(),
    );
  }
}

class SpendItem {
  final String id;
  final double amount;
  final String note;
  final DateTime time;

  SpendItem({
    required this.id,
    required this.amount,
    required this.note,
    required this.time,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'amount': amount,
        'note': note,
        'time': time.toIso8601String(),
      };

  factory SpendItem.fromJson(Map<String, dynamic> json) => SpendItem(
        id: json['id'] ?? '',
        amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
        note: json['note'] ?? '',
        time: DateTime.tryParse(json['time'] ?? '') ?? DateTime.now(),
      );
}

class VocabItem {
  final String word;
  final String phonetic;
  final String meaning;
  final String exampleEn;
  final String exampleVi;

  const VocabItem({
    required this.word,
    required this.phonetic,
    required this.meaning,
    required this.exampleEn,
    required this.exampleVi,
  });

  Map<String, dynamic> toJson() => {
        'word': word,
        'phonetic': phonetic,
        'meaning': meaning,
        'exampleEn': exampleEn,
        'exampleVi': exampleVi,
      };

  factory VocabItem.fromJson(Map<String, dynamic> j) => VocabItem(
        word: (j['word'] ?? '').toString(),
        phonetic: (j['phonetic'] ?? '').toString(),
        meaning: (j['meaning'] ?? '').toString(),
        exampleEn: (j['exampleEn'] ?? '').toString(),
        exampleVi: (j['exampleVi'] ?? '').toString(),
      );

  factory VocabItem.fromCompactList(List<dynamic> arr) => VocabItem(
        word: arr.isNotEmpty ? arr[0].toString() : '',
        phonetic: arr.length > 1 ? arr[1].toString() : '',
        meaning: arr.length > 2 ? arr[2].toString() : '',
        exampleEn: arr.length > 3 ? arr[3].toString() : '',
        exampleVi: arr.length > 4 ? arr[4].toString() : '',
      );
}

const List<VocabItem> kFallbackVocab = [
  VocabItem(word: 'hello', phonetic: '/həˈloʊ/', meaning: 'chào, xin chào', exampleEn: 'Hello! How are you doing today?', exampleVi: 'Xin chào! Hôm nay bạn thế nào?'),
  VocabItem(word: 'goodbye', phonetic: '/ˌɡʊdˈbaɪ/', meaning: 'tạm biệt', exampleEn: 'Goodbye and have a safe trip!', exampleVi: 'Tạm biệt và chúc bạn đi đường bình an!'),
  VocabItem(word: 'thank you', phonetic: '/ˈθæŋk juː/', meaning: 'cảm ơn', exampleEn: 'Thank you so much for your help.', exampleVi: 'Cảm ơn bạn rất nhiều vì đã giúp đỡ.'),
  VocabItem(word: 'yes', phonetic: '/jes/', meaning: 'vâng, có', exampleEn: 'Yes, I completely agree with you.', exampleVi: 'Vâng, tôi hoàn toàn đồng ý với bạn.'),
  VocabItem(word: 'no', phonetic: '/noʊ/', meaning: 'không', exampleEn: 'No, I do not need anything else.', exampleVi: 'Không, tôi không cần thêm gì nữa.'),
];

class ComboHomeScreen extends StatefulWidget {
  const ComboHomeScreen({super.key});

  @override
  State<ComboHomeScreen> createState() => _ComboHomeScreenState();
}

class _ComboHomeScreenState extends State<ComboHomeScreen> {
  static const MethodChannel _channel =
      MethodChannel('com.example.xiaomi15_combo_lockscreen/native');

  final GlobalKey _budgetCardKey = GlobalKey();
  final GlobalKey _vocabCardKey = GlobalKey();
  final NumberFormat _fmt = NumberFormat('#,###');

  // Dữ liệu tài chính
  double _availableMoney = 0;
  double _monthlySavingGoal = 0;
  String _totalSavingText = '0 đ';
  double _debtAmount = 0;
  List<SpendItem> _spends = [];

  // Dữ liệu từ vựng
  int _dayIndex = 0;
  List<VocabItem> _bundledWords = [];
  List<VocabItem> _customWords = [];

  // Tọa độ hai bảng trên màn hình khóa Xiaomi 15
  double _budgetYRatio = 0.085;
  double _vocabYRatio = 0.72;
  String? _customBgPath;
  String _statusMsg = 'Sẵn sàng đẩy cả 2 bảng lên màn hình khóa';
  bool _isSyncing = false;

  double get _totalSpent =>
      _spends.fold(0.0, (sum, item) => sum + item.amount);

  double get _remainingMoney => _availableMoney - _totalSpent;

  List<VocabItem> get _allWords {
    final base = _bundledWords.isNotEmpty ? _bundledWords : kFallbackVocab;
    return [..._customWords, ...base];
  }

  int get _totalSets => (_allWords.length / 5).ceil();

  List<VocabItem> get _todayFiveWords {
    final words = _allWords;
    if (words.isEmpty) return [];
    final safeSet = _dayIndex % _totalSets;
    final start = safeSet * 5;
    final end = (start + 5).clamp(0, words.length);
    return words.sublist(start, end);
  }

  @override
  void initState() {
    super.initState();
    final dayOfYear = int.tryParse(DateFormat('D').format(DateTime.now())) ?? 1;
    _dayIndex = dayOfYear;
    _initAll();
  }

  Future<void> _initAll() async {
    await _loadBundledAsset();
    await _loadSavedData();
  }

  Future<void> _loadBundledAsset() async {
    try {
      final ByteData data = await rootBundle.load('assets/vocab_25k.json.gz');
      final List<int> compressed = data.buffer.asUint8List();
      final List<int> decompressed = GZipCodec().decode(compressed);
      final String jsonStr = utf8.decode(decompressed);
      final List<dynamic> decoded = jsonDecode(jsonStr) as List<dynamic>;
      final parsed = decoded
          .whereType<List<dynamic>>()
          .map((e) => VocabItem.fromCompactList(e))
          .toList();
      if (mounted) {
        setState(() {
          _bundledWords = parsed;
        });
      }
    } catch (_) {}
  }

  Future<File> _getStorageFile() async {
    try {
      final res = await _channel.invokeMethod<String>('getDataDir');
      if (res != null && res.isNotEmpty) {
        return File('$res/combo_lockscreen_data.json');
      }
    } catch (_) {}
    return File('${Directory.systemTemp.path}/combo_lockscreen_data.json');
  }

  Future<void> _loadSavedData() async {
    try {
      final file = await _getStorageFile();
      if (await file.exists()) {
        final raw = jsonDecode(await file.readAsString());
        if (!mounted) return;
        setState(() {
          _availableMoney = (raw['availableMoney'] as num?)?.toDouble() ?? 0.0;
          _monthlySavingGoal =
              (raw['monthlySavingGoal'] as num?)?.toDouble() ?? 0.0;
          _totalSavingText = (raw['totalSavingText'] ?? '0 đ').toString();
          _debtAmount = (raw['debtAmount'] as num?)?.toDouble() ?? 0.0;
          if (raw['savedDayIndex'] != null) {
            _dayIndex = (raw['savedDayIndex'] as num).toInt();
          }
          _budgetYRatio = (raw['budgetYRatio'] as num?)?.toDouble() ?? 0.085;
          _vocabYRatio = (raw['vocabYRatio'] as num?)?.toDouble() ?? 0.72;
          _customBgPath = raw['customBgPath']?.toString();
          final spendList = raw['spends'] as List? ?? [];
          _spends = spendList.map((e) => SpendItem.fromJson(e)).toList();
          final wordList = raw['customWords'] as List? ?? [];
          _customWords = wordList.map((e) => VocabItem.fromJson(e)).toList();
        });
      }
    } catch (_) {}
  }

  Future<void> _saveDataOnly() async {
    try {
      final file = await _getStorageFile();
      final payload = {
        'availableMoney': _availableMoney,
        'monthlySavingGoal': _monthlySavingGoal,
        'totalSavingText': _totalSavingText,
        'debtAmount': _debtAmount,
        'savedDayIndex': _dayIndex,
        'budgetYRatio': _budgetYRatio,
        'vocabYRatio': _vocabYRatio,
        'customBgPath': _customBgPath,
        'spends': _spends.map((e) => e.toJson()).toList(),
        'customWords': _customWords.map((e) => e.toJson()).toList(),
      };
      await file.writeAsString(jsonEncode(payload), flush: true);
    } catch (_) {}
  }

  Future<String?> _captureWidgetPng(GlobalKey key, String fileName) async {
    final boundary =
        key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
    final ByteData? byteData =
        await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return null;
    final file = File('${Directory.systemTemp.path}/$fileName');
    await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
    return file.path;
  }

  Future<void> _pushBothCardsToLockScreen() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);

    try {
      await _saveDataOnly();
      await Future.delayed(const Duration(milliseconds: 150));

      final budgetPath =
          await _captureWidgetPng(_budgetCardKey, 'combo_budget_card.png');
      final vocabPath =
          await _captureWidgetPng(_vocabCardKey, 'combo_vocab_card.png');

      if (budgetPath == null || vocabPath == null) {
        if (mounted) {
          setState(() => _statusMsg = 'Lỗi tạo ảnh xem trước của 2 bảng');
        }
        return;
      }

      final result = await _channel.invokeMapMethod<String, dynamic>(
        'applyBothCardsToLockScreen',
        {
          'budgetCardPath': budgetPath,
          'vocabCardPath': vocabPath,
          'bgPath': _customBgPath ?? '',
          'budgetYRatio': _budgetYRatio,
          'vocabYRatio': _vocabYRatio,
        },
      );

      final ok = result?['ok'] == true;
      final msg = result?['msg']?.toString() ?? 'Đã cập nhật';
      final timeStr = DateFormat('HH:mm dd/MM').format(DateTime.now());

      if (mounted) {
        setState(() {
          _statusMsg = ok ? '$msg ($timeStr)' : msg;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_statusMsg),
            backgroundColor:
                ok ? const Color(0xFF059669) : const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMsg = 'Lỗi đồng bộ: $e');
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  String _money(double v) => '${_fmt.format(v.round())} đ';

  void _openEditBudgetSheet() {
    final availCtrl = TextEditingController(
        text: _availableMoney > 0 ? _availableMoney.round().toString() : '');
    final goalCtrl = TextEditingController(
        text: _monthlySavingGoal > 0
            ? _monthlySavingGoal.round().toString()
            : '');
    final totalSaveCtrl = TextEditingController(
        text: _totalSavingText == '0 đ' ? '' : _totalSavingText);
    final debtCtrl = TextEditingController(
        text: _debtAmount > 0 ? _debtAmount.round().toString() : '');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF151A24),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Cập nhật bảng Tài chính cá nhân',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 14),
              TextField(
                controller: availCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: '1. Tổng tiền có (số)',
                  filled: true,
                  fillColor: const Color(0xFF0B0E14),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: goalCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: '2. Mục tiêu tiết kiệm tháng (số)',
                  filled: true,
                  fillColor: const Color(0xFF0B0E14),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: totalSaveCtrl,
                decoration: InputDecoration(
                  labelText: '3. Tổng tiết kiệm (chữ tự do, vd: 1,5 chỉ)',
                  filled: true,
                  fillColor: const Color(0xFF0B0E14),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: debtCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: '4. Đang nợ (số)',
                  filled: true,
                  fillColor: const Color(0xFF0B0E14),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF38BDF8),
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () {
                    setState(() {
                      _availableMoney = double.tryParse(availCtrl.text
                              .replaceAll(RegExp(r'[^0-9]'), '')) ??
                          0.0;
                      _monthlySavingGoal = double.tryParse(goalCtrl.text
                              .replaceAll(RegExp(r'[^0-9]'), '')) ??
                          0.0;
                      _totalSavingText = totalSaveCtrl.text.trim().isEmpty
                          ? '0 đ'
                          : totalSaveCtrl.text.trim();
                      _debtAmount = double.tryParse(debtCtrl.text
                              .replaceAll(RegExp(r'[^0-9]'), '')) ??
                          0.0;
                    });
                    Navigator.pop(ctx);
                    _pushBothCardsToLockScreen();
                  },
                  child: const Text('Lưu & Đẩy cả 2 bảng lên màn khóa',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openAddSpendSheet() {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF151A24),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Thêm khoản đã dùng',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),
            TextField(
              controller: amountCtrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Số tiền chi lần này (VNĐ)',
                filled: true,
                fillColor: const Color(0xFF0B0E14),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              decoration: InputDecoration(
                labelText: 'Nội dung chi (tùy chọn)',
                filled: true,
                fillColor: const Color(0xFF0B0E14),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF34D399),
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () {
                  final amt = double.tryParse(
                          amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ??
                      0.0;
                  if (amt <= 0) return;
                  setState(() {
                    _spends.insert(
                      0,
                      SpendItem(
                        id: DateTime.now().millisecondsSinceEpoch.toString(),
                        amount: amt,
                        note: noteCtrl.text.trim().isEmpty
                            ? 'Khoản chi'
                            : noteCtrl.text.trim(),
                        time: DateTime.now(),
                      ),
                    );
                  });
                  Navigator.pop(ctx);
                  _pushBothCardsToLockScreen();
                },
                child: const Text('Cộng chi & Đẩy cả 2 bảng lên màn khóa',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openAddWordSheet() {
    final wordCtrl = TextEditingController();
    final phoneticCtrl = TextEditingController();
    final meanCtrl = TextEditingController();
    final exEnCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF151A24),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Thêm từ vựng & mẫu câu mới',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 14),
              TextField(
                controller: wordCtrl,
                decoration: InputDecoration(
                  labelText: 'Từ tiếng Anh (vd: achieve)',
                  filled: true,
                  fillColor: const Color(0xFF0B0E14),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneticCtrl,
                decoration: InputDecoration(
                  labelText: 'Phiên âm (vd: /əˈtʃiːv/)',
                  filled: true,
                  fillColor: const Color(0xFF0B0E14),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: meanCtrl,
                decoration: InputDecoration(
                  labelText: 'Nghĩa tiếng Việt (vd: đạt được)',
                  filled: true,
                  fillColor: const Color(0xFF0B0E14),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: exEnCtrl,
                decoration: InputDecoration(
                  labelText: 'Mẫu câu tiếng Anh',
                  filled: true,
                  fillColor: const Color(0xFF0B0E14),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF34D399),
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () {
                    if (wordCtrl.text.trim().isEmpty ||
                        meanCtrl.text.trim().isEmpty) {
                      return;
                    }
                    setState(() {
                      _customWords.insert(
                        0,
                        VocabItem(
                          word: wordCtrl.text.trim(),
                          phonetic: phoneticCtrl.text.trim(),
                          meaning: meanCtrl.text.trim(),
                          exampleEn: exEnCtrl.text.trim().isEmpty
                              ? 'Practice using "${wordCtrl.text.trim()}" today.'
                              : exEnCtrl.text.trim(),
                          exampleVi: '',
                        ),
                      );
                      _dayIndex = 0;
                    });
                    Navigator.pop(ctx);
                    _pushBothCardsToLockScreen();
                  },
                  child: const Text('Lưu & Đẩy cả 2 bảng lên màn khóa',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openPositionAndBgSheet() {
    final bgPathCtrl = TextEditingController(text: _customBgPath ?? '');
    double tempBudgetY = _budgetYRatio.clamp(0.05, 0.25);
    double tempVocabY = _vocabYRatio.clamp(0.55, 0.90);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF151A24),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Vị trí 2 bảng & Hình nền khóa',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Text(
                    'Bảng Tài chính (trên đồng hồ): ${(tempBudgetY * 100).toStringAsFixed(1)}%'),
                Slider(
                  value: tempBudgetY,
                  min: 0.05,
                  max: 0.25,
                  onChanged: (v) => setModalState(() => tempBudgetY = v),
                ),
                Text(
                    'Bảng Từ vựng (khung dưới): ${(tempVocabY * 100).round()}%'),
                Slider(
                  value: tempVocabY,
                  min: 0.55,
                  max: 0.90,
                  onChanged: (v) => setModalState(() => tempVocabY = v),
                ),
                TextField(
                  controller: bgPathCtrl,
                  decoration: InputDecoration(
                    labelText: 'Đường dẫn ảnh nền khóa gốc (tùy chọn)',
                    filled: true,
                    fillColor: const Color(0xFF0B0E14),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF38BDF8),
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () {
                      setState(() {
                        _budgetYRatio = tempBudgetY;
                        _vocabYRatio = tempVocabY;
                        _customBgPath = bgPathCtrl.text.trim().isEmpty
                            ? null
                            : bgPathCtrl.text.trim();
                      });
                      Navigator.pop(ctx);
                      _pushBothCardsToLockScreen();
                    },
                    child: const Text('Áp dụng & Đẩy cả 2 bảng lên màn khóa',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final words = _todayFiveWords;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0E14),
        elevation: 0,
        title: const Text('Tài Chính & Từ Vựng Khóa',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        actions: [
          IconButton(
            tooltip: 'Vị trí 2 bảng & Hình nền',
            onPressed: _openPositionAndBgSheet,
            icon: const Icon(Icons.wallpaper_rounded, color: Colors.white70),
          ),
          IconButton(
            tooltip: 'Sửa thông tin tài chính',
            onPressed: _openEditBudgetSheet,
            icon: const Icon(Icons.edit_note_rounded,
                color: Color(0xFF38BDF8), size: 28),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          Center(
            child: Column(
              children: [
                const Text(
                  'BẢNG 1 (PHÍA TRÊN ĐỒNG HỒ)',
                  style: TextStyle(color: Colors.white54, fontSize: 10),
                ),
                const SizedBox(height: 6),
                RepaintBoundary(
                  key: _budgetCardKey,
                  child: _buildBudgetLockCard(),
                ),
                const SizedBox(height: 14),
                const Text(
                  'BẢNG 2 (KHUNG DƯỚI ĐỒNG HỒ + MẪU CÂU)',
                  style: TextStyle(color: Colors.white54, fontSize: 10),
                ),
                const SizedBox(height: 6),
                RepaintBoundary(
                  key: _vocabCardKey,
                  child: _buildVocabLockCard(words),
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF38BDF8),
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed:
                          _isSyncing ? null : _pushBothCardsToLockScreen,
                      icon: Icon(
                          _isSyncing
                              ? Icons.sync
                              : Icons.lock_outline_rounded,
                          size: 18),
                      label: Text(
                        _isSyncing
                            ? 'Đang đẩy cả 2 bảng...'
                            : 'Đẩy CẢ 2 BẢNG lên Màn hình khóa',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _dayIndex = (_dayIndex + 1) % _totalSets;
                        });
                        _pushBothCardsToLockScreen();
                      },
                      icon: const Icon(Icons.refresh_rounded,
                          size: 16, color: Color(0xFF34D399)),
                      label: const Text('Đổi từ khác',
                          style: TextStyle(
                              color: Color(0xFF34D399),
                              fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _statusMsg,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _statusMsg.startsWith('Lỗi')
                        ? Colors.redAccent
                        : const Color(0xFF34D399),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _openAddSpendSheet,
                  icon: const Icon(Icons.payments_outlined,
                      color: Color(0xFFF59E0B)),
                  label: const Text('Nhập đã dùng'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _openAddWordSheet,
                  icon: const Icon(Icons.translate_rounded,
                      color: Color(0xFF34D399)),
                  label: const Text('Thêm từ mới'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Bảng 1: Tài chính cá nhân (253 x 173 logical px -> render x3.0 = 759 x 519 px)
  Widget _buildBudgetLockCard() {
    return Container(
      width: 253,
      height: 173,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xD90E131D),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x6638BDF8), width: 1.0),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'TÀI CHÍNH CÁ NHÂN',
                style: TextStyle(
                  color: Color(0xFF38BDF8),
                  fontSize: 7.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.6,
                ),
              ),
              Text(
                DateFormat('dd/MM').format(DateTime.now()),
                style: const TextStyle(color: Colors.white54, fontSize: 7.5),
              ),
            ],
          ),
          _buildBudgetLine('Tổng tiền có:', _money(_availableMoney), Colors.white),
          _buildBudgetLine(
              'Đã dùng:', _money(_totalSpent), const Color(0xFFFBBF24)),
          _buildBudgetLine(
              'Số tiền còn lại:',
              _money(_remainingMoney),
              _remainingMoney < 0
                  ? Colors.redAccent
                  : const Color(0xFF38BDF8)),
          _buildBudgetLine('Mục tiêu TK tháng:', _money(_monthlySavingGoal),
              const Color(0xFFC4B5FD)),
          _buildBudgetLine(
              'Tổng tiết kiệm:', _totalSavingText, const Color(0xFF34D399)),
          _buildBudgetLine(
              'Đang nợ:', _money(_debtAmount), const Color(0xFFF87171)),
        ],
      ),
    );
  }

  Widget _buildBudgetLine(String label, String val, Color valColor) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 8.2,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            val,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: TextStyle(
              color: valColor,
              fontSize: 8.6,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  /// Bảng 2: Từ vựng + mẫu câu (373 x 283 logical px -> render x3.0 = 1119 x 849 px, không chữ "25k")
  Widget _buildVocabLockCard(List<VocabItem> words) {
    return Container(
      width: 373,
      height: 283,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xD90E131D),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white24, width: 1.1),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: words.asMap().entries.map((entry) {
          final idx = entry.key + 1;
          final w = entry.value;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '$idx. ${w.word}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.2,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (w.phonetic.isNotEmpty) ...[
                    const SizedBox(width: 4),
                    Text(
                      w.phonetic,
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 8.6,
                      ),
                    ),
                  ],
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '- ${w.meaning}.',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.6,
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(left: 11, top: 1),
                child: Text(
                  w.exampleEn,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 8.5,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }
}
