import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../shared/widgets/app_alerts.dart';
import '../../../shared/widgets/mvp3_components.dart';
import '../data/group_repository.dart';
import 'cover_picker.dart' if (dart.library.js_interop) 'cover_picker_web.dart';

class GroupBanner extends StatefulWidget {
  const GroupBanner({
    super.key,
    required this.trip,
    required this.repository,
    required this.subtitle,
    this.memberInitials = const [],
    this.onTap,
    this.onFacesTap,
    this.onChanged,
  });
  final Json trip;
  final GroupRepository repository;
  final String subtitle;
  final List<String> memberInitials;
  final VoidCallback? onTap, onFacesTap;
  final Future<void> Function()? onChanged;
  @override
  State<GroupBanner> createState() => _GroupBannerState();
}

class _GroupBannerState extends State<GroupBanner> {
  static const colors = [
    Color(0xff63608B),
    Color(0xff86513F),
    Color(0xff117465),
    Color(0xff33678A),
    Color(0xff9A5141),
  ];
  static const presets = {
    'my-khe': 'Mỹ Khê',
    'son-tra': 'Sơn Trà',
    'dragon-bridge': 'Cầu Rồng',
  };
  String get id => textField(widget.trip, 'trip_id');
  bool get hasPhoto => widget.trip['cover_id'] != null;
  bool saving = false;
  Future<Uint8List?>? photo;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(GroupBanner old) {
    super.didUpdateWidget(old);
    if (old.trip['cover_id'] != widget.trip['cover_id'] ||
        old.trip['trip_id'] != id) {
      load();
    }
  }

  void load() {
    final preset = widget.trip['cover_id'];
    if (presets.containsKey(preset)) {
      photo = rootBundle
          .load('assets/images/danang-$preset.jpg')
          .then((data) => Uint8List.sublistView(data));
      return;
    }
    photo = hasPhoto
        ? widget.repository
              .cover(id)
              .then((value) => value == null ? null : base64Decode(value))
        : null;
  }

  Future<void> edit() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Text(
              'Ảnh bìa chuyến đi',
              style: Theme.of(sheetContext).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final entry in presets.entries)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: InkWell(
                        onTap: () => Navigator.pop(sheetContext, entry.key),
                        child: Column(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.asset(
                                'assets/images/danang-${entry.key}.jpg',
                                width: double.infinity,
                                height: 74,
                                fit: BoxFit.cover,
                                excludeFromSemantics: true,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(entry.value),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (canPickCover)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.add_photo_alternate_outlined),
                title: const Text('Chọn ảnh từ thiết bị'),
                subtitle: Text(
                  widget.trip['sample'] == true
                      ? 'Chỉ lưu trên thiết bị trong phiên này'
                      : 'Mọi thành viên trong nhóm sẽ thấy ảnh này',
                ),
                onTap: () => Navigator.pop(context, 'upload'),
              ),
            if (hasPhoto)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.palette_outlined),
                title: const Text('Dùng lại màu nền'),
                onTap: () => Navigator.pop(context, 'reset'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    setState(() => saving = true);
    try {
      String? data;
      if (choice == 'upload') {
        data = await pickCover();
        if (data == null) return;
      }
      if (!mounted) return;
      await widget.repository.setCover(
        id,
        data,
        preset: presets.containsKey(choice) ? choice : null,
      );
      if (mounted) {
        await widget.onChanged?.call();
        if (mounted) {
          showAppSuccess(
            context,
            choice == 'reset'
                ? 'Đã đặt lại màu nền cho chuyến đi.'
                : 'Đã cập nhật ảnh bìa chuyến đi.',
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      showAppError(
        context,
        e is FormatException
            ? e.message
            : 'Không thể cập nhật ảnh bìa. Hãy thử lại.',
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color:
          colors[id.codeUnits.fold<int>(
            0,
            (n, c) => (31 * n + c) % colors.length,
          )],
    );
    return Mvp3TripCoverCard(
      shadeCover: hasPhoto,
      cover: !hasPhoto
          ? fallback
          : FutureBuilder<Uint8List?>(
              future: photo,
              builder: (context, snapshot) {
                final bytes = snapshot.data;
                return bytes == null
                    ? fallback
                    : Image.memory(
                        bytes,
                        fit: BoxFit.cover,
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) => fallback,
                      );
              },
            ),
      onTap: widget.onTap,
      title: textField(widget.trip, 'title'),
      subtitle: widget.subtitle,
      memberInitials: widget.memberInitials,
      onFacesTap: widget.onFacesTap,
      topAction: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (widget.onChanged != null)
            IconButton.filledTonal(
              tooltip: 'Đổi ảnh bìa',
              onPressed: saving ? null : edit,
              style: IconButton.styleFrom(
                backgroundColor: Colors.black38,
                foregroundColor: Colors.white,
              ),
              icon: Icon(
                saving ? Icons.hourglass_top : Icons.photo_camera_outlined,
                size: 20,
              ),
            )
          else
            const Icon(Icons.groups_rounded, color: Colors.white, size: 26),
          if (widget.memberInitials.isNotEmpty)
            Mvp3AvatarStack(
              initials: widget.memberInitials,
              onTap: widget.onFacesTap,
            )
          else
            const Icon(Icons.arrow_forward_rounded, color: Colors.white),
        ],
      ),
    );
  }
}
