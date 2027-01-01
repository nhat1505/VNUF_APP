import 'dart:io';
import 'package:flutter/material.dart';

class BoXuLyLink {
  static Map<String, String> phanTichLinkDrive(String urlGoc) {
    if (!urlGoc.contains('drive.google.com')) {
      return {'preview': urlGoc, 'download': urlGoc};
    }
    RegExp regExp = RegExp(r'/d/([a-zA-Z0-9-_]+)');
    var match = regExp.firstMatch(urlGoc);
    if (match != null && match.groupCount >= 1) {
      String fileId = match.group(1)!;
      return {
        'preview': 'https://drive.google.com/file/d/$fileId/preview',
        'download': 'https://drive.google.com/uc?export=download&id=$fileId'
      };
    }
    return {'preview': urlGoc, 'download': urlGoc};
  }
}

Widget widgetAnhBieuMau(String duongDan,
    {BoxFit fit = BoxFit.cover, double? width, double? height}) {
  if (duongDan.startsWith('assets/')) {
    return Image.asset(duongDan, fit: fit, width: width, height: height);
  }
  if (duongDan.startsWith('http://') || duongDan.startsWith('https://')) {
    return Image.network(
      duongDan,
      fit: fit,
      width: width,
      height: height,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Container(
            color: Colors.grey.shade200,
            width: width,
            height: height,
            child:
                const Center(child: CircularProgressIndicator(strokeWidth: 2)));
      },
      errorBuilder: (context, error, stack) => Container(
          color: Colors.grey.shade200,
          width: width,
          height: height,
          child: const Icon(Icons.broken_image, color: Colors.grey)),
    );
  }
  return Image.file(File(duongDan),
      fit: fit,
      width: width,
      height: height,
      errorBuilder: (context, error, stack) => Container(
          color: Colors.grey.shade200,
          width: width,
          height: height,
          child: const Icon(Icons.broken_image, color: Colors.grey)));
}

void moAnhBieuMauPhongTo(BuildContext context, String duongDan) {
  showDialog(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.zero,
      child: Stack(
        alignment: Alignment.center,
        children: [
          InteractiveViewer(
              panEnabled: true,
              minScale: 0.5,
              maxScale: 4.0,
              child: widgetAnhBieuMau(duongDan, fit: BoxFit.contain)),
          Positioned(
              top: 40,
              right: 20,
              child: IconButton(
                  icon: const Icon(Icons.cancel, color: Colors.white, size: 35),
                  onPressed: () => Navigator.pop(ctx))),
        ],
      ),
    ),
  );
}

// ==========================================
// HÀM MỞ KHUNG CHATBOX AI ĐA LƯỢT
// ==========================================
