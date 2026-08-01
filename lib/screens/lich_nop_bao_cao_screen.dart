import 'package:flutter/material.dart';
import '../core/app_state.dart';
import '../core/database_gia_lap.dart';
import '../widgets/bong_bong_chat.dart';

class LichNopBaoCaoScreen extends StatelessWidget {
  const LichNopBaoCaoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: TrangThaiUngDung.tienDoPhienBanNotifier,
      builder: (context, _, __) {
        final mieuTaTienDo = DataBaseGiaLap.tienDoThucTap;

        return Scaffold(
            appBar: AppBar(
                title: const Text('Lịch nộp & Lộ trình',
                    style: TextStyle(color: Colors.white, fontSize: 16))),
            body: mieuTaTienDo.isEmpty
                ? const Center(child: Text('Chưa có lịch trình thực tập nào.'))
                : ListView.builder(
                    padding: const EdgeInsets.all(15),
                    itemCount: mieuTaTienDo.length,
                    itemBuilder: (context, index) {
                      final l = mieuTaTienDo[index];
                      return Card(
                          color: Theme.of(context).cardColor,
                          margin: const EdgeInsets.only(bottom: 15),
                          elevation: 3,
                          shadowColor: Theme.of(context).brightness ==
                                  Brightness.dark
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.2)
                              : Colors.black26,
                          borderOnForeground: true,
                          child: Padding(
                              padding: const EdgeInsets.all(15),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        sttBadge(index + 1),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(l['tuan'] ?? '',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 16,
                                                  color: Colors.blue)),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(l['viec'] ?? '',
                                        style: const TextStyle(fontSize: 14)),
                                    const SizedBox(height: 8),
                                    Text(l['hanNop'] ?? '',
                                        style: const TextStyle(
                                            fontSize: 13,
                                            color: Colors.red,
                                            fontStyle: FontStyle.italic,
                                            fontWeight: FontWeight.bold))
                                  ])));
                    }));
      },
    );
  }
}

