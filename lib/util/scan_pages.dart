import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

const _store = FlutterSecureStorage();

bool get _hasScanner =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

/// Photos of worksheet pages. On an iPad / Android tablet: the system document scanner (Apple
/// VisionKit, Google ML Kit), which finds the page edges, straightens and evens out the light,
/// with the photo library as a choice. Elsewhere (Chrome while developing): pick image files.
/// Returns an empty list when cancelled.
Future<List<Uint8List>> pickWorksheetPages({int maxPages = 10}) async {
  if (_hasScanner) {
    final result = await CunningDocumentScanner.scanDocuments(
      noOfPages: maxPages,
      scannerSource: ScannerSource.cameraAndGallery,
      iosScannerOptions: IosScannerOptions(imageFormat: IosImageFormat.jpg, jpgCompressionQuality: 0.75),
    );
    if (result == null) return [];
    final pages = [for (final path in result.images) await XFile(path).readAsBytes()];
    await CunningDocumentScanner.cleanCache();
    return pages;
  }
  final files = await ImagePicker().pickMultiImage(maxWidth: 2400, imageQuality: 85, limit: maxPages);
  return [for (final f in files) await f.readAsBytes()];
}

/// Worksheet photos go to the Học cùng server and its AI provider to be read, then are deleted;
/// only the text read is kept. A parent agrees to this once per account on this device.
Future<bool> ensureScanConsent(BuildContext context, String userId) async {
  final key = 'hoccung.scanConsent.$userId';
  if (await _store.read(key: key) == 'yes') return true;
  if (!context.mounted) return false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Nhờ bố mẹ đọc trước nhé'),
      content: const SizedBox(
        width: 480,
        child: Text(
          'Để chấm bài làm trên giấy, ảnh chụp trang bài được gửi đến máy chủ Học cùng và dịch vụ AI '
          '(OpenAI) để đọc chữ viết tay. Ảnh chỉ dùng để đọc và không được lưu lại: Học cùng chỉ giữ '
          'phần chữ đọc được, giống như khi con gõ đáp án.\n\n'
          'Chỉ chụp trang bài tập, không chụp mặt người hay giấy tờ khác.',
          style: TextStyle(height: 1.5),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Để sau')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: C.violet),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Bố mẹ đồng ý'),
        ),
      ],
    ),
  );
  if (ok == true) await _store.write(key: key, value: 'yes');
  return ok == true;
}
