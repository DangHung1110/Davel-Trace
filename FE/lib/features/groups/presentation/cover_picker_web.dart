import 'dart:async';
import 'dart:js_interop';
import 'dart:math';

import 'package:web/web.dart' as web;

const canPickCover = true;

Future<String?> pickCover() async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/jpeg,image/png,image/webp';
  final picked = Completer<web.File?>();
  void finish(web.File? file) {
    if (!picked.isCompleted) picked.complete(file);
  }

  input.onChange.first.then((_) => finish(input.files?.item(0)));
  input.addEventListener(
    'cancel',
    ((web.Event _) => finish(null)).toJS,
  );
  // Fallback for browsers that do not dispatch `cancel` on file inputs.
  late final JSFunction onFocus;
  onFocus = ((web.Event _) {
    web.window.removeEventListener('focus', onFocus);
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      if (!picked.isCompleted) finish(input.files?.item(0));
    });
  }).toJS;
  web.window.addEventListener('focus', onFocus);
  input.click();
  final file = await picked.future;
  web.window.removeEventListener('focus', onFocus);
  if (file == null) return null;
  if (file.size > 12 * 1024 * 1024 ||
      !['image/jpeg', 'image/png', 'image/webp'].contains(file.type)) {
    throw const FormatException('Chọn ảnh JPG, PNG hoặc WebP tối đa 12 MB.');
  }
  final url = web.URL.createObjectURL(file);
  try {
    final image = web.HTMLImageElement()..src = url;
    await image.decode().toDart;
    final w = image.naturalWidth, h = image.naturalHeight;
    if (w <= 0 || h <= 0) {
      throw const FormatException('Không thể đọc kích thước ảnh đã chọn.');
    }
    final canvas = web.HTMLCanvasElement()
      ..width = 960
      ..height = 480;
    final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D;
    final scale = max(960 / w, 480 / h);
    ctx.drawImage(
      image,
      (960 - w * scale) / 2,
      (480 - h * scale) / 2,
      w * scale,
      h * scale,
    );
    for (final quality in [.84, .68, .5]) {
      final jpg = canvas.toDataURL('image/jpeg', quality.toJS).split(',').last;
      if (jpg.length <= 349520) return jpg;
    }
    throw const FormatException('Ảnh quá lớn. Hãy chọn ảnh khác.');
  } finally {
    web.URL.revokeObjectURL(url);
  }
}
