import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class YeuCauXoaTaiKhoanQuanTri extends StatefulWidget {
  const YeuCauXoaTaiKhoanQuanTri({super.key});

  @override
  State<YeuCauXoaTaiKhoanQuanTri> createState() =>
      _YeuCauXoaTaiKhoanQuanTriState();
}

class _YeuCauXoaTaiKhoanQuanTriState extends State<YeuCauXoaTaiKhoanQuanTri> {
  List<Map<String, dynamic>> requests = [];
  bool busy = false;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      errorMessage = null;
    });
    try {
      final result = await Supabase.instance.client.functions.invoke(
        'xu-ly-xoa-tai-khoan',
        body: {'action': 'list'},
      );
      final data = result.data;
      if (data is! Map || data['requests'] is! List) {
        throw const FormatException('Invalid request list');
      }
      if (mounted) {
        setState(
          () => requests = (data['requests'] as List)
              .whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row))
              .toList(),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => errorMessage =
              'Chưa tải được yêu cầu. Kiểm tra mạng và quyền quản trị.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> process(Map<String, dynamic> row) async {
    final account = row['account_id']?.toString() ?? row['user_id'].toString();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa tài khoản và dữ liệu?'),
        content: Text(
          'Tài khoản $account đã hết 30 ngày chờ. Thao tác sẽ xóa tài khoản Auth, thông tin đăng nhập MSV và nhật ký gắn với tài khoản. Không thể hoàn tác.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa vĩnh viễn'),
          ),
        ],
      ),
    );
    if (accepted != true) return;
    setState(() => busy = true);
    try {
      final result = await Supabase.instance.client.functions.invoke(
        'xu-ly-xoa-tai-khoan',
        body: {'action': 'process', 'user_id': row['user_id']},
      );
      if (result.data is! Map || result.data['deleted'] != true) {
        throw StateError('Deletion failed');
      }
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Đã xóa tài khoản $account.')));
      }
      await load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Chưa xóa được. Yêu cầu được giữ để thử lại.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Yêu cầu xóa tài khoản')),
    body: RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Tài khoản và dữ liệu được giữ 30 ngày để người dùng có thể kích hoạt lại. Sau hạn chờ, hệ thống xử lý xóa định kỳ; quản trị viên cũng có thể xử lý yêu cầu đã đến hạn.',
          ),
          const SizedBox(height: 16),
          if (busy) const Center(child: CircularProgressIndicator()),
          if (errorMessage != null) Text(errorMessage!),
          if (!busy && requests.isEmpty)
            const Text('Không có yêu cầu đang chờ.'),
          for (final row in requests)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      row['account_id']?.toString() ??
                          row['user_id'].toString(),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text('Vai trò: ${row['role']} · ${row['status']}'),
                    Text('Hạn chờ: ${row['delete_after']}'),
                    if (DateTime.tryParse(
                          row['delete_after']?.toString() ?? '',
                        )?.isBefore(DateTime.now()) ==
                        true)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: busy ? null : () => process(row),
                          icon: const Icon(Icons.delete_forever_outlined),
                          label: const Text('Xử lý xóa'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
