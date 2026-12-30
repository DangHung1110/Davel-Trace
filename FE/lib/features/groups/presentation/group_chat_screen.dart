import 'dart:async';

import 'package:flutter/material.dart';

import '../../../shared/widgets/app_alerts.dart';
import '../../../shared/widgets/mvp3_components.dart';

import '../../../core/errors/api_exception.dart';
import '../../../shared/widgets/surface_card.dart';
import '../../../theme/app_theme.dart';
import '../../management/domain/models.dart';
import '../../map/map.dart';
import '../data/group_chat_socket.dart';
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
  bool _loadingOlder = false;
  bool _sending = false;
  bool _pinning = false;
  bool _openingPlace = false;
  bool _initial = true;
  bool _more = false;
  String? _olderCursor;
  String? _failure;
  PoiItem? _place;
  Json? _replyingTo;
  GroupChatSocket? _socket;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    _connectRealtime();
  }

  void _connectRealtime() {
    if (group.detail?['sample'] == true) return;
    final token = group.repository.accessToken;
    if (token == null || token.isEmpty) return;
    final socket = GroupChatSocket(
      tripId: group.tripId,
      tokenProvider: () => group.repository.accessToken,
      baseUrl: group.repository.baseUrl,
      onEvent: _onRealtimeEvent,
    );
    _socket = socket;
    socket.start();
  }

  void _onRealtimeEvent(Map<String, dynamic> event) {
    if (!mounted) return;
    final type = event['type']?.toString();
    if (type == 'message') {
      final row = jsonObject(event['item']);
      final id = textField(row, 'id');
      if (id.isNotEmpty) {
        setState(() {
          _messages[id] = row;
          _failure = null;
        });
      }
    } else if (type == 'pinned_meeting') {
      if (group.detail != null) {
        group.update({
          ...?group.detail,
          'pinned_meeting': event['pinned_meeting'],
        });
      }
    }
  }

  Future<void> _refresh({String? before}) async {
    if (before == null) {
      if (_loading) return;
      _loading = true;
    } else {
      if (_loadingOlder) return;
      _loadingOlder = true;
    }
    try {
      final response = await group.repository.chat(
        group.tripId,
        before: before,
      );
      if (before == null) await group.refresh();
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
            _olderCursor = null;
          }
          _failure = groupError(error);
        });
        if (before == null) unawaited(group.refresh());
      }
    } finally {
      if (before == null) {
        _loading = false;
      } else {
        _loadingOlder = false;
      }
      if (mounted && _initial) setState(() => _initial = false);
    }
  }

  List<Json> _ordered(Iterable<Json> rows) {
    final ordered = rows.toList();
    ordered.sort((a, b) {
      final rawA = textField(a, 'created_at');
      final rawB = textField(b, 'created_at');
      final dtA = DateTime.tryParse(rawA);
      final dtB = DateTime.tryParse(rawB);
      final time = dtA != null && dtB != null
          ? dtB.compareTo(dtA)
          : rawB.compareTo(rawA);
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
            showAll: group.detail?['sample'] == true,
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
      showAppSuccess(
        context,
        message == null ? 'Đã bỏ ghim điểm hẹn.' : 'Đã ghim điểm hẹn cho nhóm.',
      );
    } catch (error) {
      if (mounted) {
        final msg = groupError(error);
        setState(() => _failure = msg);
        showAppError(context, msg);
      }
    } finally {
      if (mounted) setState(() => _pinning = false);
    }
  }

  Future<void> _openPoiOnMap(PoiItem place) async {
    if (!mounted) return;
    if (!place.latitude.isFinite ||
        !place.longitude.isFinite ||
        (place.latitude == 0 && place.longitude == 0)) {
      showAppError(
        context,
        'Địa điểm "${place.name}" chưa có tọa độ trên bản đồ.',
      );
      return;
    }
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
                  subtitle: 'Điểm hẹn · ${poiTypeLabel(place.type)}',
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
              showBackButton: true,
              hasFloatingDock: false,
              focusStopIndex: 0,
              focusStopTrigger: 1,
              onOpenItinerary: () => Navigator.pop(context),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openPlace(Json message) async {
    if (_openingPlace || group.detail == null) return;
    final poiId = textField(message, 'poi_id');
    if (poiId.isEmpty) {
      showAppError(context, 'Điểm hẹn này chưa gắn vị trí trên bản đồ.');
      return;
    }
    setState(() => _openingPlace = true);
    try {
      final place = await group.repository.place(poiId);
      if (!mounted || group.detail == null) return;
      await _openPoiOnMap(place);
    } catch (error) {
      if (mounted) {
        final msg = groupError(error);
        setState(() => _failure = msg);
        showAppError(context, msg);
      }
    } finally {
      if (mounted) setState(() => _openingPlace = false);
    }
  }

  @override
  void dispose() {
    _socket?.dispose();
    _draft.dispose();
    _draftFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final socket = _socket;
    if (socket == null) {
      return GroupPolling(
        onRefresh: _refresh,
        hasFailure: () => _failure != null || group.failure != null,
        child: ListenableBuilder(
          listenable: group,
          builder: (context, _) => _content(),
        ),
      );
    }
    return ValueListenableBuilder<bool>(
      valueListenable: socket.connected,
      builder: (context, live, _) => GroupPolling(
        onRefresh: _refresh,
        interval: live
            ? const Duration(seconds: 30)
            : const Duration(seconds: 5),
        hasFailure: () => _failure != null || group.failure != null,
        child: ListenableBuilder(
          listenable: group,
          builder: (context, _) => _content(),
        ),
      ),
    );
  }

  Widget _content() {
    final rows = group.detail == null
        ? const <Json>[]
        : _ordered(_messages.values);
    final readOnly = !group.canEdit;
    final pinned = jsonObject(group.detail?['pinned_meeting']);
    return Scaffold(
      backgroundColor: context.mvp3.paper,
      appBar: AppBar(
        title: const Text('Trò chuyện'),
        actions: [
          if (groupInitials(group).isNotEmpty &&
              MediaQuery.sizeOf(context).width >= 370)
            Mvp3AvatarStack(initials: groupInitials(group)),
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
                decoration: BoxDecoration(
                  color: context.mvp3.paper,
                  border: Border(bottom: BorderSide(color: context.mvp3.line)),
                  boxShadow: const [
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
                          IconBadge(
                            icon: Icons.push_pin_rounded,
                            background: context.mvp3.soft,
                            foreground: context.mvp3.accent,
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
                              icon: Icon(
                                Icons.close_rounded,
                                size: 20,
                                color: context.mvp3.muted,
                              ),
                            )
                          else
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Icon(
                                Icons.chevron_right_rounded,
                                size: 20,
                                color: context.mvp3.muted,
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
                        final pinnedId = pinned['id'] ?? pinned['message_id'];
                        final isPinnedMessage =
                            pinned.isNotEmpty &&
                            (pinnedId != null
                                ? pinnedId == item['id']
                                : (pinned['poi_id'] != null &&
                                      pinned['poi_id'] == item['poi_id']));
                        return _ChatMessage(
                          key: ValueKey('group-chat-${item['id']}'),
                          item: item,
                          isMine: item['member_id'] == group.memberId,
                          isPinned: isPinnedMessage,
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
                              ? () => _pin(isPinnedMessage ? null : item)
                              : null,
                        );
                      },
                    ),
            ),
            if (!readOnly)
              Container(
                decoration: BoxDecoration(
                  color: context.mvp3.paper,
                  border: Border(top: BorderSide(color: context.mvp3.line)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_replyingTo case final reply?)
                      Container(
                        color: context.mvp3.ground,
                        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                        child: Row(
                          children: [
                            Icon(
                              Icons.reply_rounded,
                              size: 18,
                              color: context.mvp3.accent,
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
                      Material(
                        color: AppColors.sand,
                        child: Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                key: const Key('draft-meeting-place-map'),
                                onTap: _openingPlace
                                    ? null
                                    : () => _openPoiOnMap(place),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    10,
                                    8,
                                    10,
                                  ),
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
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelMedium
                                              ?.copyWith(
                                                color: AppColors.primaryDark,
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Xem bản đồ',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: AppColors.primary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                      const SizedBox(width: 2),
                                      const Icon(
                                        Icons.chevron_right_rounded,
                                        size: 16,
                                        color: AppColors.primary,
                                      ),
                                    ],
                                  ),
                                ),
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
                                fillColor: context.mvp3.ground,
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
    this.isPinned = false,
    this.onReply,
    this.onOpenPlace,
    this.onPin,
    this.onOpenPlans,
  });

  final Json item;
  final bool isMine;
  final bool isPinned;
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
          color: context.mvp3.ground,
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
        color: isMine ? context.mvp3.soft : context.mvp3.ground,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(isMine ? 18 : 5),
          bottomRight: Radius.circular(isMine ? 5 : 18),
        ),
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
                  color: context.mvp3.paper,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Trả lời · ${textField(reply, 'text')}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: context.mvp3.muted),
                ),
              ),
            if (message.isNotEmpty)
              Text(
                message,
                style: Theme.of(context).textTheme.bodyLarge
                    ?.copyWith(fontSize: 14.5, color: context.mvp3.ink),
              ),
            if (place.isNotEmpty) ...[
              const SizedBox(height: 6),
              TextButton.icon(
                key: ValueKey('chat-place-${item['id']}'),
                style: TextButton.styleFrom(
                  backgroundColor: context.mvp3.paper,
                  foregroundColor: context.mvp3.accent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  minimumSize: const Size(44, 36),
                  shape: const StadiumBorder(),
                ),
                onPressed: onOpenPlace,
                icon: const Icon(Icons.map_rounded, size: 16),
                label: Text('$place · Xem bản đồ'),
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
                              color: context.mvp3.muted,
                            ),
                          ),
                        ),
                      ),
                      if (onReply != null || onPin != null)
                        PopupMenuButton<String>(
                          tooltip: 'Tùy chọn tin nhắn',
                          padding: EdgeInsets.zero,
                          iconSize: 18,
                          iconColor: context.mvp3.muted,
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
                              PopupMenuItem(
                                value: 'pin',
                                child: Text(
                                  isPinned
                                      ? 'Bỏ ghim điểm hẹn'
                                      : 'Ghim điểm hẹn',
                                ),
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
