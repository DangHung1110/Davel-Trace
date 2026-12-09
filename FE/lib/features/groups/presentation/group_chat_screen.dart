import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/errors/api_exception.dart';
import '../../../shared/widgets/surface_card.dart';
import '../../../theme/app_theme.dart';
import '../../management/domain/models.dart';
import '../../map/map.dart';
import '../data/group_repository.dart';
import 'group_shared.dart';

class GroupChatScreen extends StatefulWidget {
  const GroupChatScreen({super.key, required this.group, this.onOpenPlans});
  final GroupState group;
  final VoidCallback? onOpenPlans;

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  GroupState get group => widget.group;
  final _draft = TextEditingController();
  final _draftFocus = FocusNode();
  final _scroll = ScrollController();
  final _messages = <String, Json>{};
  bool _loading = false;
  bool _sending = false;
  bool _pinning = false;
  bool _openingPlace = false;
  bool _initial = true;
  bool _more = false;
  String? _olderCursor;
  String? _failure;
  PoiItem? _place;
  Json? _replyingTo;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh({String? before}) async {
    if (_loading) return;
    _loading = true;
    try {
      final response = await group.repository.chat(
        group.tripId,
        before: before,
      );
      await group.refresh();
      if (!mounted) return;
      final rows = jsonObjects(response['items']);
      setState(() {
        for (final row in rows) {
          _messages[textField(row, 'id')] = row;
        }
        if (before != null || _olderCursor == null) {
          _more = response['has_more'] == true;
          if (rows.isNotEmpty) {
            _olderCursor = textField(_ordered(rows).last, 'id');
          }
        }
        _failure = null;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          if (error is ApiException &&
              {401, 403, 404}.contains(error.statusCode)) {
            _messages.clear();
            _more = false;
          }
          _failure = groupError(error);
        });
        unawaited(group.refresh());
      }
    } finally {
      _loading = false;
      if (mounted && _initial) setState(() => _initial = false);
    }
  }

  List<Json> _ordered(Iterable<Json> rows) {
    final ordered = rows.toList();
    ordered.sort((a, b) {
      final time = textField(
        b,
        'created_at',
      ).compareTo(textField(a, 'created_at'));
      return time == 0
          ? textField(b, 'id').compareTo(textField(a, 'id'))
          : time;
    });
    return ordered;
  }

  Future<void> _attach() async {
    if (_openingPlace || !group.canEdit) return;
    setState(() => _openingPlace = true);
    try {
      final place = await Navigator.of(context).push<PoiItem>(
        MaterialPageRoute(
          builder: (_) => GroupPlacePicker(
            repository: group.repository,
            title: 'Chọn điểm hẹn',
          ),
        ),
      );
      if (mounted && group.canEdit && place != null) {
        setState(() => _place = place);
      }
    } finally {
      if (mounted) setState(() => _openingPlace = false);
    }
  }

  Future<void> _send() async {
    final draft = _draft.text.trim();
    final place = _place;
    if (_sending || !group.canEdit || (draft.isEmpty && place == null)) return;
    setState(() => _sending = true);
    try {
      final row = await group.repository.post(group.tripId, '/chat', {
        'text': draft.isEmpty ? 'Điểm hẹn' : draft,
        if (place != null) 'poi_id': place.id,
        if (_replyingTo case final reply?) 'reply_to_id': reply['id'],
      });
      if (!mounted) return;
      setState(() {
        _messages[textField(row, 'id')] = row;
        _place = null;
        _replyingTo = null;
        _failure = null;
      });
      _draft.clear();
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } catch (error) {
      if (mounted) setState(() => _failure = groupError(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pin(Json? message) async {
    if (_pinning || !group.canEdit || !group.isLeader) return;
    setState(() => _pinning = true);
    try {
      final result = await group.repository.put(
        group.tripId,
        '/chat/pinned-meeting',
        {'message_id': message?['id']},
      );
      if (!mounted || !group.canEdit || !group.isLeader) return;
      group.update({
        ...?group.detail,
        'pinned_meeting': result['pinned_meeting'],
      });
      setState(() => _failure = null);
    } catch (error) {
      if (mounted) setState(() => _failure = groupError(error));
    } finally {
      if (mounted) setState(() => _pinning = false);
    }
  }

  Future<void> _openPlace(Json message) async {
    if (_openingPlace || group.detail == null) return;
    setState(() => _openingPlace = true);
    try {
      final place = await group.repository.place(textField(message, 'poi_id'));
      if (!mounted || group.detail == null) return;
      final color = Theme.of(context).colorScheme.primary;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (context) => Scaffold(
            body: SafeArea(
              child: MapScreen(
                stops: [
                  MapStop(
                    id: place.id,
                    title: place.name,
                    subtitle: 'Điểm hẹn',
                    time: '',
                    durationMinutes: 0,
                    latitude: place.latitude,
                    longitude: place.longitude,
                    icon: Icons.flag_outlined,
                    color: color,
                  ),
                ],
                tripTitle: 'Điểm hẹn · ${place.name}',
                planRevision: 0,
                onOpenItinerary: () => Navigator.pop(context),
              ),
            ),
          ),
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _failure = groupError(error));
    } finally {
      if (mounted) setState(() => _openingPlace = false);
    }
  }

  @override
  void dispose() {
    _draft.dispose();
    _draftFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GroupPolling(
    onRefresh: _refresh,
    hasFailure: () => _failure != null || group.failure != null,
    child: ListenableBuilder(
      listenable: group,
      builder: (context, _) => _content(),
    ),
  );

  Widget _content() {
    final rows = group.detail == null
        ? const <Json>[]
        : _ordered(_messages.values);
    final readOnly = !group.canEdit;
    final pinned = jsonObject(group.detail?['pinned_meeting']);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Trò chuyện'),
        actions: [
          IconButton(
            tooltip: 'Tải lại tin nhắn',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (pinned.isNotEmpty)
              Container(
                decoration: const BoxDecoration(
                  color: AppColors.surface,
                  border: Border(bottom: BorderSide(color: AppColors.outline)),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x0A0F172A),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _openingPlace ? null : () => _openPlace(pinned),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                      child: Row(
                        children: [
                          const IconBadge(
                            icon: Icons.push_pin_rounded,
                            background: AppColors.sand,
                            foreground: AppColors.primary,
                            size: 36,
                            iconSize: 18,
                            radius: 11,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  textField(pinned, 'place_name'),
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontSize: 14.5),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  'Điểm hẹn của nhóm',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          if (!readOnly && group.isLeader)
                            IconButton(
                              tooltip: 'Bỏ ghim điểm hẹn',
                              onPressed: _pinning ? null : () => _pin(null),
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 20,
                                color: AppColors.subtle,
                              ),
                            )
                          else
                            const Padding(
                              padding: EdgeInsets.only(right: 6),
                              child: Icon(
                                Icons.chevron_right_rounded,
                                size: 20,
                                color: AppColors.subtle,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (_failure case String failure)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: GroupProblem(message: failure, onRetry: _refresh),
              ),
            Expanded(
              child: _initial
                  ? const Center(child: CircularProgressIndicator())
                  : rows.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Chưa có tin nhắn. Dùng cuộc trò chuyện để thống nhất lịch hoặc gửi điểm hẹn.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      reverse: true,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      itemCount: rows.length + (_more ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == rows.length) {
                          return Center(
                            child: TextButton(
                              onPressed: () => _refresh(before: _olderCursor),
                              child: const Text('Xem tin nhắn cũ hơn'),
                            ),
                          );
                        }
                        final item = rows[index];
                        return _ChatMessage(
                          key: ValueKey('group-chat-${item['id']}'),
                          item: item,
                          isMine: item['member_id'] == group.memberId,
                          onOpenPlans: widget.onOpenPlans,
                          onReply: readOnly || item['kind'] == 'system'
                              ? null
                              : () {
                                  setState(() => _replyingTo = item);
                                  _draftFocus.requestFocus();
                                },
                          onOpenPlace: _openingPlace || item['poi_id'] == null
                              ? null
                              : () => _openPlace(item),
                          onPin:
                              !_pinning &&
                                  !readOnly &&
                                  group.isLeader &&
                                  item['kind'] == 'meeting'
                              ? () => _pin(item)
                              : null,
                        );
                      },
                    ),
            ),
            if (!readOnly)
              Container(
                decoration: const BoxDecoration(
                  color: AppColors.surface,
                  border: Border(top: BorderSide(color: AppColors.outline)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_replyingTo case final reply?)
                      Container(
                        color: AppColors.surfaceLow,
                        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.reply_rounded,
                              size: 18,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                textField(reply, 'text').isEmpty
                                    ? textField(reply, 'place_name')
                                    : textField(reply, 'text'),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Bỏ trả lời',
                              onPressed: _sending
                                  ? null
                                  : () => setState(() => _replyingTo = null),
                              icon: const Icon(Icons.close_rounded, size: 18),
                            ),
                          ],
                        ),
                      ),
                    if (_place case final place?)
                      Container(
                        color: AppColors.sand,
                        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.location_on_rounded,
                              size: 18,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                place.name,
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(color: AppColors.primaryDark),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Bỏ điểm hẹn',
                              onPressed: _sending
                                  ? null
                                  : () => setState(() => _place = null),
                              icon: const Icon(Icons.close_rounded, size: 18),
                            ),
                          ],
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          IconButton(
                            key: const Key('attach-group-rendezvous'),
                            tooltip: 'Gửi điểm hẹn',
                            onPressed: _sending || _openingPlace
                                ? null
                                : _attach,
                            icon: const Icon(
                              Icons.add_location_alt_outlined,
                              color: AppColors.primary,
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              key: const Key('group-chat-draft'),
                              controller: _draft,
                              focusNode: _draftFocus,
                              enabled: !_sending,
                              minLines: 1,
                              maxLines: 4,
                              maxLength: 800,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: InputDecoration(
                                hintText: 'Nhắn với cả nhóm',
                                counterText: '',
                                fillColor: AppColors.canvas,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(22),
                                  borderSide: const BorderSide(
                                    color: AppColors.outline,
                                  ),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(22),
                                  borderSide: const BorderSide(
                                    color: AppColors.outline,
                                  ),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(22),
                                  borderSide: const BorderSide(
                                    color: AppColors.primary,
                                    width: 1.6,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton.filled(
                            key: const Key('send-group-message'),
                            tooltip: 'Gửi tin nhắn',
                            onPressed: _sending ? null : _send,
                            icon: const Icon(Icons.send_rounded, size: 19),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ChatMessage extends StatelessWidget {
  const _ChatMessage({
    super.key,
    required this.item,
    required this.isMine,
    this.onReply,
    this.onOpenPlace,
    this.onPin,
    this.onOpenPlans,
  });

  final Json item;
  final bool isMine;
  final VoidCallback? onReply;
  final VoidCallback? onOpenPlace;
  final VoidCallback? onPin;
  final VoidCallback? onOpenPlans;

  @override
  Widget build(BuildContext context) {
    final kind = textField(item, 'kind');
    final message = textField(item, 'text');
    if (kind == 'system' || kind == 'plans-ready' || kind == 'plan-published') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: SurfaceCard(
          color: AppColors.surfaceLow,
          radius: 14,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            children: [
              GroupStatus(icon: Icons.event_available_rounded, text: message),
              if (onOpenPlans != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: onOpenPlans,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(44, 34),
                    ),
                    child: const Text('Xem lịch của nhóm'),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    final place = textField(item, 'place_name');
    final reply = jsonObject(item['reply']);
    final instant = DateTime.tryParse(textField(item, 'created_at'));
    final stamp = instant == null
        ? ''
        : groupClock(instant.toLocal().toIso8601String());
    final senderName = isMine ? 'Bạn' : textField(item, 'display_name').trim();
    final bubble = DecoratedBox(
      decoration: BoxDecoration(
        color: isMine ? AppColors.primary : AppColors.surface,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(isMine ? 18 : 5),
          bottomRight: Radius.circular(isMine ? 5 : 18),
        ),
        border: isMine ? null : Border.all(color: AppColors.outline),
        boxShadow: isMine
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0A0F172A),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (reply.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(bottom: 7),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: isMine
                      ? Colors.white.withValues(alpha: 0.14)
                      : AppColors.surfaceLow,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Trả lời · ${textField(reply, 'text')}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: isMine
                        ? Colors.white.withValues(alpha: 0.88)
                        : AppColors.muted,
                  ),
                ),
              ),
            if (message.isNotEmpty)
              Text(
                message,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  fontSize: 14.5,
                  color: isMine ? Colors.white : AppColors.ink,
                ),
              ),
            if (place.isNotEmpty) ...[
              if (message.isNotEmpty) const SizedBox(height: 8),
              TextButton.icon(
                style: TextButton.styleFrom(
                  backgroundColor: isMine
                      ? Colors.white.withValues(alpha: 0.18)
                      : AppColors.sand,
                  foregroundColor: isMine ? Colors.white : AppColors.primary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  minimumSize: const Size(44, 36),
                  shape: const StadiumBorder(),
                ),
                onPressed: onOpenPlace,
                icon: const Icon(Icons.place_rounded, size: 16),
                label: Text(place),
              ),
            ],
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: isMine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMine) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 2, right: 8),
              child: AvatarInitials(
                label: senderName.isEmpty ? '?' : senderName,
                size: 30,
              ),
            ),
          ],
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.78,
              ),
              child: Column(
                crossAxisAlignment: isMine
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          [
                            senderName,
                            stamp,
                          ].where((part) => part.isNotEmpty).join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.numeric(
                            Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontSize: 11.5,
                              color: AppColors.subtle,
                            ),
                          ),
                        ),
                      ),
                      if (onReply != null || onPin != null)
                        PopupMenuButton<String>(
                          tooltip: 'Tùy chọn tin nhắn',
                          padding: EdgeInsets.zero,
                          iconSize: 18,
                          iconColor: AppColors.subtle,
                          onSelected: (value) => value == 'reply'
                              ? onReply?.call()
                              : onPin?.call(),
                          itemBuilder: (_) => [
                            if (onReply != null)
                              const PopupMenuItem(
                                value: 'reply',
                                child: Text('Trả lời'),
                              ),
                            if (onPin != null)
                              const PopupMenuItem(
                                value: 'pin',
                                child: Text('Ghim điểm hẹn'),
                              ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  bubble,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
