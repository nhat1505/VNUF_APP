import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ChecklistThucTapScreen extends StatefulWidget {
  const ChecklistThucTapScreen({super.key});
  @override
  State<ChecklistThucTapScreen> createState() => _ChecklistThucTapScreenState();
}

class _ChecklistThucTapScreenState extends State<ChecklistThucTapScreen> {
  List<Map<String, dynamic>> _congViec = [];
  String _maSV = '';
  final _taskController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _taiChecklistOffline();
  }

  @override
  void dispose() {
    _taskController.dispose();
    super.dispose();
  }

  Future<void> _taiChecklistOffline() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    _maSV = prefs.getString('ma_sv_dang_nhap') ?? 'khach';
    final String keyLuuTru = 'checklist_luu_tru_$_maSV';
    final String? duLieuLuu = prefs.getString(keyLuuTru);

    if (duLieuLuu != null && duLieuLuu.isNotEmpty) {
      try {
        setState(() {
          final List<dynamic> decoded = json.decode(duLieuLuu);
          _congViec = decoded.map((e) => Map<String, dynamic>.from(e)).toList();
        });
      } catch (e) {
        prefs.remove(keyLuuTru);
      }
    }

    if (_congViec.isEmpty) {
      setState(() {
        _congViec = [
          {
            'ten': 'Nộp giấy giới thiệu thực tập cho đơn vị',
            'hoanThanh': false
          },
          {
            'ten': 'Xin số liệu Báo cáo tài chính năm gần nhất',
            'hoanThanh': false
          },
          {'ten': 'Ghi chép sổ nhật ký thực tập tuần 1 & 2', 'hoanThanh': false}
        ];
      });
    }
  }

  Future<void> _luuChecklistOffline() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('checklist_luu_tru_$_maSV', json.encode(_congViec));
  }

  void _hienFormThemTask() {
    showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) => Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom),
            child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(20))),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Thêm việc cần làm',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.blueAccent)),
                      const SizedBox(height: 15),
                      TextField(
                          controller: _taskController,
                          autofocus: true,
                          decoration: const InputDecoration(
                              labelText: 'Tên công việc (VD: Xin photo sổ quỹ)',
                              border: OutlineInputBorder())),
                      const SizedBox(height: 20),
                      ElevatedButton(
                          onPressed: () {
                            if (_taskController.text.isNotEmpty) {
                              setState(() => _congViec.add({
                                    'ten': _taskController.text.trim(),
                                    'hoanThanh': false
                                  }));
                              _luuChecklistOffline();
                              _taskController.clear();
                              Navigator.pop(context);
                            }
                          },
                          style: ElevatedButton.styleFrom(
                              backgroundColor:
                                  Theme.of(context).colorScheme.primary,
                              padding:
                                  const EdgeInsets.symmetric(vertical: 15)),
                          child: const Text('Thêm vào Checklist',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold)))
                    ]))));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(
            title: const Text('Checklist cá nhân',
                style: TextStyle(color: Colors.white, fontSize: 16))),
        body: _congViec.isEmpty
            ? const Center(
                child: Text('Checklist trống. Hãy thêm việc cần làm!',
                    style: TextStyle(color: Colors.grey)))
            : ListView.builder(
                padding: const EdgeInsets.all(15),
                itemCount: _congViec.length,
                itemBuilder: (context, index) {
                  return Dismissible(
                      key: Key(_congViec[index]['ten'] + index.toString()),
                      direction: DismissDirection.endToStart,
                      background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                              color: Colors.red.shade400,
                              borderRadius: BorderRadius.circular(10)),
                          child: const Icon(Icons.delete_outline,
                              color: Colors.white)),
                      onDismissed: (direction) {
                        setState(() => _congViec.removeAt(index));
                        _luuChecklistOffline();
                      },
                      child: Card(
                          color: Theme.of(context).cardColor,
                          margin: const EdgeInsets.only(bottom: 10),
                          elevation: 3,
                          shadowColor: Theme.of(context).brightness ==
                                  Brightness.dark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                              : Colors.black26,
                          child: CheckboxListTile(
                              activeColor: Colors.green,
                              title: Text(_congViec[index]['ten'],
                                  style: TextStyle(
                                      decoration: _congViec[index]['hoanThanh']
                                          ? TextDecoration.lineThrough
                                          : TextDecoration.none,
                                      color: _congViec[index]['hoanThanh']
                                          ? Colors.grey
                                          : Theme.of(context)
                                              .textTheme
                                              .bodyLarge
                                              ?.color)),
                              value: _congViec[index]['hoanThanh'],
                              onChanged: (bool? value) {
                                setState(() =>
                                    _congViec[index]['hoanThanh'] = value!);
                                _luuChecklistOffline();
                              })));
                }),
        floatingActionButton: FloatingActionButton(
            onPressed: _hienFormThemTask,
            backgroundColor: Theme.of(context).colorScheme.primary,
            child: const Icon(Icons.add, color: Colors.white)));
  }
}

// ==========================================
// 14. MÀN HÌNH CẨM NANG THỰC TẬP (SINH VIÊN)
// ==========================================
