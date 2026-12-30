import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import '../../app_state.dart';
import '../../features/itinerary/presentation/planning_request_review.dart';
import '../../features/management/domain/models.dart';
import '../../features/planning/domain/models.dart';
import '../../theme/app_theme.dart';
import 'ai_chat_history.dart';
import 'app_alerts.dart';

export 'ai_chat_history.dart';

/// Opens the single unified Messenger-style AI assistant chat sheet used across
/// every screen in the app (Floating Bubble, Itinerary, Planning, Groups).
Future<void> showAiAssistantChat(
  BuildContext context, {
  required AppState state,
  bool isGroup = false,
  VoidCallback? onOpenPlanning,
  VoidCallback? onNeedTrip,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black54,
    builder: (sheetContext) => AiAssistantChatSheet(
      state: state,
      isGroup: isGroup,
      onOpenPlanning: onOpenPlanning,
      onNeedTrip: onNeedTrip,
    ),
  );
}

/// Draggable Messenger-style floating chat head anchored neatly to the screen
/// edges above the bottom navigation bar.
class AiAssistantFloatingBubble extends StatefulWidget {
  const AiAssistantFloatingBubble({
    super.key,
    required this.state,
    required this.onTap,
    this.onDismiss,
    this.bottomMargin = 86,
  });

  final AppState state;
  final VoidCallback onTap;
  final VoidCallback? onDismiss;
  final double bottomMargin;

  @override
  State<AiAssistantFloatingBubble> createState() =>
      _AiAssistantFloatingBubbleState();
}

class _AiAssistantFloatingBubbleState extends State<AiAssistantFloatingBubble> {
  static const double _size = 54;
  static const double _edgePadding = 12;

  bool _snappedRight = true;
  double? _topOffset;
  Offset? _dragPosition;

  bool _isInDismissZone(Offset pos, double maxW, double maxH) {
    if (widget.onDismiss == null) return false;
    final bubbleCenter = Offset(pos.dx + _size / 2, pos.dy + _size / 2);
    final dismissCenter = Offset(maxW / 2, maxH - widget.bottomMargin - 28);
    return (bubbleCenter - dismissCenter).distance < 62;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final maxH = constraints.maxHeight;
        final minTop = 76.0;
        final maxTop = (maxH - widget.bottomMargin - _size).clamp(minTop, maxH);
        final defaultTop = (maxTop - 10).clamp(minTop, maxTop);
        final top = (_topOffset ?? defaultTop).clamp(minTop, maxTop);
        final left = _dragPosition != null
            ? _dragPosition!.dx.clamp(_edgePadding, maxW - _size - _edgePadding)
            : (_snappedRight ? maxW - _size - _edgePadding : _edgePadding);
        final currentTop = _dragPosition != null
            ? _dragPosition!.dy.clamp(minTop, maxTop + 20)
            : top;
        final hoveringDismiss =
            _dragPosition != null &&
            _isInDismissZone(_dragPosition!, maxW, maxH);

        final t = context.mvp3;
        final busy = widget.state.isInterpreting || widget.state.isExplaining;
        final hasProposal = widget.state.aiProposal != null;

        final bubble = PointerInterceptor(
          child: GestureDetector(
            onPanStart: (_) {
              setState(() => _dragPosition = Offset(left, currentTop));
            },
            onPanUpdate: (details) {
              setState(() {
                final prev = _dragPosition ?? Offset(left, currentTop);
                _dragPosition = Offset(
                  (prev.dx + details.delta.dx).clamp(
                    _edgePadding,
                    maxW - _size - _edgePadding,
                  ),
                  (prev.dy + details.delta.dy).clamp(minTop, maxTop + 20),
                );
              });
            },
            onPanEnd: (_) {
              final pos = _dragPosition;
              if (pos == null) return;
              if (_isInDismissZone(pos, maxW, maxH)) {
                setState(() => _dragPosition = null);
                widget.onDismiss?.call();
                return;
              }
              setState(() {
                _snappedRight = (pos.dx + _size / 2) >= maxW / 2;
                _topOffset = pos.dy.clamp(minTop, maxTop);
                _dragPosition = null;
              });
            },
            child: Tooltip(
              message: 'Hỏi trợ lý du lịch (kéo xuống dưới để ẩn)',
              child: Semantics(
                button: true,
                label: 'Mở trợ lý AI Davel',
                child: AnimatedScale(
                  scale: hoveringDismiss ? 0.85 : 1.0,
                  duration: const Duration(milliseconds: 140),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: hoveringDismiss ? t.error : t.paper,
                        width: 2.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.22),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Material(
                      key: const Key('ai-floating-bubble'),
                      color: hoveringDismiss ? t.error : t.accent,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: widget.onTap,
                        child: SizedBox(
                          width: _size,
                          height: _size,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              if (busy)
                                SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.4,
                                    color: t.onAccent,
                                  ),
                                )
                              else
                                Icon(
                                  Icons.forum_rounded,
                                  color: t.onAccent,
                                  size: 23,
                                ),
                              Positioned(
                                right: 10,
                                top: 10,
                                child: Container(
                                  width: 9.5,
                                  height: 9.5,
                                  decoration: BoxDecoration(
                                    color: hasProposal
                                        ? const Color(0xFFFFC145)
                                        : const Color(0xFF4CE0A8),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: t.accent,
                                      width: 1.8,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        return Stack(
          children: [
            if (widget.onDismiss != null && _dragPosition != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: widget.bottomMargin + 2,
                child: IgnorePointer(
                  child: Center(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: hoveringDismiss
                            ? t.error
                            : Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x33000000),
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.close_rounded,
                            color: Colors.white,
                            size: hoveringDismiss ? 20 : 18,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            hoveringDismiss
                                ? 'Thả để ẩn trợ lý'
                                : 'Kéo vào đây để ẩn',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (_dragPosition != null)
              Positioned(left: left, top: currentTop, child: bubble)
            else
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                left: left,
                top: currentTop,
                child: bubble,
              ),
          ],
        );
      },
    );
  }
}

class AiAssistantChatSheet extends StatefulWidget {
  const AiAssistantChatSheet({
    super.key,
    required this.state,
    this.isGroup = false,
    this.onOpenPlanning,
    this.onNeedTrip,
  });

  final AppState state;
  final bool isGroup;
  final VoidCallback? onOpenPlanning;
  final VoidCallback? onNeedTrip;

  @override
  State<AiAssistantChatSheet> createState() => _AiAssistantChatSheetState();
}

class _AiAssistantChatSheetState extends State<AiAssistantChatSheet> {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();
  bool _submitting = false;

  String get _tripKey => widget.state.activeTrip?.id ?? '_no_trip_';

  List<AiChatEntry> get _entries => AiChatHistory.instance.entriesFor(_tripKey);

  static const _quickSuggestions = [
    'Bãi biển Mỹ Khê, mì Quảng & cà phê chiều',
    'Bảo tàng Điêu khắc Chăm Đà Nẵng, lịch nhẹ ít đông',
    'Chùa Linh Ứng Sơn Trà & Cầu Rồng buổi tối',
  ];

  @override
  void initState() {
    super.initState();
    _inputController.addListener(_onDraftChanged);
    // If there is already a pending AI proposal not yet shown in this thread, surface it.
    final proposal = widget.state.aiProposal;
    if (proposal != null &&
        !_entries.any((e) => identical(e.proposal, proposal))) {
      _entries.add(
        AiChatEntry(
          kind: AiBubbleKind.proposal,
          text: 'Mình đã tổng hợp yêu cầu của bạn cho chuyến đi:',
          proposal: proposal,
          tripId: widget.state.activeTrip?.id,
        ),
      );
    }
    if (_entries.isNotEmpty) {
      _scrollToBottom();
    }
  }

  void _onDraftChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _inputController.removeListener(_onDraftChanged);
    _inputController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent + 120,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _sendPrompt([String? preset]) async {
    final text = (preset ?? _inputController.text).trim();
    if (text.length < 3 || _submitting) return;
    final state = widget.state;
    if (state.isDemoManagement) {
      showAppInfo(
        context,
        'Hãy đăng nhập để dùng Trợ lý AI lập lịch riêng cho chuyến đi của bạn.',
      );
      return;
    }
    if (state.activeTrip == null) {
      setState(() {
        _entries.add(AiChatEntry(kind: AiBubbleKind.user, text: text));
        _entries.add(
          const AiChatEntry(
            kind: AiBubbleKind.assistant,
            text: 'Bạn chưa chọn chuyến đi nào. Hãy tạo hoặc chọn một chuyến đi trước rồi nhắn lại cho mình nhé!',
          ),
        );
      });
      if (preset == null) _inputController.clear();
      _scrollToBottom();
      return;
    }

    final tripId = state.activeTrip!.id;
    FocusScope.of(context).unfocus();
    if (preset == null) _inputController.clear();
    setState(() {
      _submitting = true;
      _entries.add(
        AiChatEntry(kind: AiBubbleKind.user, text: text, tripId: tripId),
      );
    });
    _scrollToBottom();

    await state.interpretPlanningRequest(text);
    if (!mounted || state.activeTrip?.id != tripId) return;

    setState(() {
      _submitting = false;
      if (state.aiProposal case final proposal?) {
        _entries.add(
          AiChatEntry(
            kind: AiBubbleKind.proposal,
            text: proposal.placeResolutions.isNotEmpty
                ? 'Mình đã hiểu mong muốn của bạn, nhưng có ${proposal.placeResolutions.length} địa điểm cần bạn chọn đúng nơi muốn ghé.'
                : 'Mình đã hiểu yêu cầu của bạn! Kiểm tra nhanh bên dưới rồi bấm xác nhận để lập 3 phương án nhé:',
            proposal: proposal,
            tripId: tripId,
          ),
        );
      } else if (state.aiMessage case final msg? when msg.trim().isNotEmpty) {
        _entries.add(
          AiChatEntry(kind: AiBubbleKind.assistant, text: msg, tripId: tripId),
        );
      } else if (state.errorMessage case final err?
          when err.trim().isNotEmpty) {
        _entries.add(
          AiChatEntry(kind: AiBubbleKind.error, text: err, tripId: tripId),
        );
      } else {
        _entries.add(
          AiChatEntry(
            kind: AiBubbleKind.error,
            text: 'Trợ lý AI tạm thời chưa phản hồi. Bạn hãy thử gửi lại nhé.',
            tripId: tripId,
          ),
        );
      }
    });
    _scrollToBottom();
  }

  Future<void> _explainCurrentPlan() async {
    final state = widget.state;
    final tripId = state.activeTrip?.id;
    final plan = state.activeAlternative ?? state.savedPlanForSelectedDay?.plan;
    if (plan == null || _submitting) return;
    setState(() {
      _submitting = true;
      _entries.add(
        AiChatEntry(
          kind: AiBubbleKind.user,
          text: 'Giải thích lý do sắp xếp lịch trình hiện tại giúp mình.',
          tripId: tripId,
        ),
      );
    });
    _scrollToBottom();

    await state.explainPlan(plan);
    if (!mounted || state.activeTrip?.id != tripId) return;
    setState(() {
      _submitting = false;
      if (state.planExplanation case final explanation?) {
        _entries.add(
          AiChatEntry(
            kind: AiBubbleKind.explanation,
            text: explanation.summary.replaceAll('**', ''),
            explanation: explanation,
            tripId: tripId,
          ),
        );
      } else {
        _entries.add(
          AiChatEntry(
            kind: AiBubbleKind.error,
            text:
                state.errorMessage ??
                'Chưa thể tải giải thích lịch trình lúc này.',
            tripId: tripId,
          ),
        );
      }
    });
    _scrollToBottom();
  }

  Future<void> _confirmProposalDirectly(
    AiInterpretationProposal proposal,
  ) async {
    final state = widget.state;
    final tripId = state.activeTrip?.id;
    if (_submitting || state.isPlanning || tripId == null) return;
    if (proposal.placeResolutions.isNotEmpty) {
      await _openDetailedReview(proposal);
      return;
    }
    setState(() => _submitting = true);
    _scrollToBottom();
    await state.confirmAiProposalAndPlan(
      corrections: proposal.confirmedOverrides,
      group: widget.isGroup,
    );
    if (!mounted || state.activeTrip?.id != tripId) return;
    setState(() {
      _submitting = false;
      if (state.errorMessage != null) {
        _entries.add(
          AiChatEntry(
            kind: AiBubbleKind.error,
            text: state.errorMessage!,
            tripId: tripId,
          ),
        );
      } else if (state.planAlternatives.isNotEmpty) {
        _entries.add(
          AiChatEntry(
            kind: AiBubbleKind.plansReady,
            text:
                'Đã lập xong ${state.planAlternatives.length} phương án lịch trình phù hợp cho chuyến đi của bạn!',
            planCount: state.planAlternatives.length,
            tripId: tripId,
            planningRequestId: state.currentPlanningRequestId,
          ),
        );
      } else if (state.aiMessage != null) {
        _entries.add(
          AiChatEntry(
            kind: AiBubbleKind.assistant,
            text: state.aiMessage!,
            tripId: tripId,
          ),
        );
      }
    });
    _scrollToBottom();
    if (mounted && state.planAlternatives.isNotEmpty) {
      showAppSuccess(context, state.plannerMessage);
    } else if (mounted && state.errorMessage != null) {
      showAppError(context, state.errorMessage!);
    }
  }

  Future<void> _openDetailedReview(AiInterpretationProposal proposal) async {
    final state = widget.state;
    final tripId = state.activeTrip?.id;
    if (tripId == null) return;
    final corrections = await Navigator.of(context, rootNavigator: true)
        .push<Map<String, dynamic>>(
          MaterialPageRoute(
            builder: (_) => PlanningRequestReview(
              values: proposal.confirmedOverrides,
              repository: state.repository,
              placeResolutions: proposal.placeResolutions,
              unresolved: proposal.unresolved,
              assumptions: proposal.assumptions,
              trip: state.activeTrip,
              useGroupDetails: widget.isGroup,
            ),
          ),
        );
    if (corrections == null || !mounted || state.activeTrip?.id != tripId)
      return;
    setState(() => _submitting = true);
    _scrollToBottom();
    await state.confirmAiProposalAndPlan(
      corrections: corrections,
      group: widget.isGroup,
    );
    if (!mounted || state.activeTrip?.id != tripId) return;
    setState(() {
      _submitting = false;
      if (state.errorMessage != null) {
        _entries.add(
          AiChatEntry(
            kind: AiBubbleKind.error,
            text: state.errorMessage!,
            tripId: tripId,
          ),
        );
      } else if (state.planAlternatives.isNotEmpty) {
        _entries.add(
          AiChatEntry(
            kind: AiBubbleKind.plansReady,
            text:
                'Đã lập xong ${state.planAlternatives.length} phương án lịch trình theo yêu cầu bạn vừa rà soát!',
            planCount: state.planAlternatives.length,
            tripId: tripId,
            planningRequestId: state.currentPlanningRequestId,
          ),
        );
      }
    });
    _scrollToBottom();
    if (mounted && state.planAlternatives.isNotEmpty) {
      showAppSuccess(context, state.plannerMessage);
    } else if (mounted && state.errorMessage != null) {
      showAppError(context, state.errorMessage!);
    }
  }

  List<String> _summarizeOverrides(AiInterpretationProposal proposal) {
    final values = proposal.confirmedOverrides;
    final lines = <String>[];
    if (values['indicative_budget'] is num) {
      lines.add(
        'Ngân sách: ${moneyVnd((values['indicative_budget'] as num).round())}',
      );
    }
    if (values['traveler_count'] is num) {
      lines.add('Số người: ${values['traveler_count']} người');
    }
    final start = values['day_start']?.toString();
    final end = values['day_end']?.toString();
    if ((start != null && start.isNotEmpty) ||
        (end != null && end.isNotEmpty)) {
      lines.add('Khung giờ: ${start ?? '--:--'} – ${end ?? '--:--'}');
    }
    if (values['areas'] is List && (values['areas'] as List).isNotEmpty) {
      final labels = (values['areas'] as List)
          .map((a) => planningAreaLabels[a.toString()] ?? a.toString())
          .join(', ');
      lines.add('Khu vực: $labels');
    }
    if (values['activities'] is List &&
        (values['activities'] as List).isNotEmpty) {
      lines.add('Hoạt động: ${(values['activities'] as List).join(', ')}');
    }
    if (values['food_preferences'] is List &&
        (values['food_preferences'] as List).isNotEmpty) {
      lines.add('Ẩm thực: ${(values['food_preferences'] as List).join(', ')}');
    }
    if (values['must_visit'] is List &&
        (values['must_visit'] as List).isNotEmpty) {
      lines.add(
        'Địa điểm muốn ghé: ${(values['must_visit'] as List).length} điểm',
      );
    }
    if (values['avoid'] is List && (values['avoid'] as List).isNotEmpty) {
      lines.add('Địa điểm tránh: ${(values['avoid'] as List).length} điểm');
    }
    return lines;
  }

  Widget _buildQuickSuggestionsWrap(
    Mvp3Tokens t, {
    required bool hasExplainablePlan,
    String? caption,
  }) => Padding(
    padding: const EdgeInsets.only(left: 36),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (caption != null) ...[
          Text(
            caption,
            style: TextStyle(
              color: t.muted,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
        ],
        Wrap(
          key: caption == null
              ? const Key('ai-initial-suggestions')
              : const Key('ai-followup-suggestions'),
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final s in _quickSuggestions)
              ActionChip(
                backgroundColor: t.paper,
                side: BorderSide(color: t.line),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                label: Text(
                  s,
                  style: TextStyle(
                    color: t.ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                onPressed: _submitting ? null : () => _sendPrompt(s),
              ),
            if (hasExplainablePlan)
              ActionChip(
                backgroundColor: t.soft,
                side: BorderSide(color: t.accent.withValues(alpha: 0.35)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                avatar: Icon(
                  Icons.lightbulb_outline_rounded,
                  size: 15,
                  color: t.accent,
                ),
                label: Text(
                  'Giải thích lịch hiện tại',
                  style: TextStyle(
                    color: t.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onPressed: _submitting ? null : _explainCurrentPlan,
              ),
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.state,
    builder: (context, _) => _buildSheet(context),
  );

  Widget _buildSheet(BuildContext context) {
    final t = context.mvp3;
    final state = widget.state;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final canSend =
        _inputController.text.trim().length >= 3 &&
        !_submitting &&
        !state.isInterpreting &&
        !state.isPlanning;
    final hasExplainablePlan =
        !state.isDemoManagement &&
        (state.activeAlternative != null ||
            state.savedPlanForSelectedDay != null);
    final activeTripTitle = state.activeTrip?.title;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 520,
            maxHeight: (screenHeight * 0.84).clamp(380.0, 740.0),
          ),
          child: Material(
            key: const Key('ai-assistant-chat-sheet'),
            color: t.paper,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            clipBehavior: Clip.antiAlias,
            elevation: 16,
            child: Column(
              children: [
                // Drag handle
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 4),
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: t.line,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                // Messenger-style chat header
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 8, 10),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: t.accent,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.explore_rounded,
                          color: t.onAccent,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Trợ lý AI Davel',
                              style: TextStyle(
                                color: t.ink,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Row(
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF1DB954),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    activeTripTitle != null
                                        ? (widget.isGroup
                                              ? 'Nhóm · $activeTripTitle'
                                              : activeTripTitle)
                                        : 'Chưa chọn chuyến đi',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: t.muted,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (_entries.isNotEmpty)
                        IconButton(
                          tooltip: 'Làm mới hội thoại',
                          onPressed: _submitting
                              ? null
                              : () {
                                  AiChatHistory.instance.clear(_tripKey);
                                  setState(() {});
                                },
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            color: t.muted,
                            size: 20,
                          ),
                        ),
                      IconButton(
                        tooltip: 'Đóng trợ lý AI',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(Icons.close_rounded, color: t.ink, size: 22),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, thickness: 1, color: t.line),
                // Messages thread
                Expanded(
                  child: ListView(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                    children: [
                      _assistantBubble(
                        t,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Chào bạn! Nhắn yêu cầu chuyến đi Đà Nẵng bằng tiếng Việt tự nhiên (địa điểm muốn ghé, món ăn, khu vực, khung giờ hoặc ngân sách), mình sẽ phân tích và gợi ý lịch trình ngay.',
                              style: TextStyle(
                                color: t.ink,
                                fontSize: 13.5,
                                height: 1.45,
                              ),
                            ),
                            if (activeTripTitle == null &&
                                widget.onNeedTrip != null) ...[
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.of(context).pop();
                                  widget.onNeedTrip?.call();
                                },
                                icon: const Icon(Icons.add_rounded, size: 17),
                                label: const Text('Tạo chuyến đi trước'),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (_entries.isEmpty) ...[
                        const SizedBox(height: 10),
                        _buildQuickSuggestionsWrap(
                          t,
                          hasExplainablePlan: hasExplainablePlan,
                        ),
                      ],
                      for (final entry in _entries) ...[
                        const SizedBox(height: 10),
                        _buildEntry(t, entry),
                      ],
                      if (_entries.isNotEmpty &&
                          !_submitting &&
                          !state.isInterpreting &&
                          !state.isPlanning &&
                          (_entries.last.kind == AiBubbleKind.assistant ||
                              _entries.last.kind == AiBubbleKind.error)) ...[
                        const SizedBox(height: 10),
                        _buildQuickSuggestionsWrap(
                          t,
                          hasExplainablePlan: hasExplainablePlan,
                          caption: 'Gợi ý mẫu — bấm để thử ngay:',
                        ),
                      ],
                      if (_submitting ||
                          state.isInterpreting ||
                          state.isPlanning) ...[
                        const SizedBox(height: 10),
                        _assistantBubble(
                          t,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: t.accent,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  state.isPlanning
                                      ? 'Đang tối ưu 3 phương án lịch trình…'
                                      : 'Trợ lý AI đang phân tích yêu cầu…',
                                  style: TextStyle(
                                    color: t.muted,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                // Bottom Messenger-style composer
                Container(
                  decoration: BoxDecoration(
                    color: t.paper,
                    border: Border(top: BorderSide(color: t.line)),
                  ),
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: SafeArea(
                    top: false,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (hasExplainablePlan)
                          Padding(
                            padding: const EdgeInsets.only(right: 6, bottom: 2),
                            child: IconButton(
                              tooltip: 'Giải thích lịch hiện tại',
                              style: IconButton.styleFrom(
                                backgroundColor: t.soft,
                                foregroundColor: t.accent,
                                minimumSize: const Size(40, 40),
                              ),
                              onPressed: _submitting
                                  ? null
                                  : _explainCurrentPlan,
                              icon: const Icon(
                                Icons.lightbulb_outline_rounded,
                                size: 20,
                              ),
                            ),
                          ),
                        Expanded(
                          child: TextField(
                            key: const Key('planning-ai-prompt'),
                            controller: _inputController,
                            focusNode: _focusNode,
                            minLines: 1,
                            maxLines: 4,
                            maxLength: 4000,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) {
                              if (canSend) _sendPrompt();
                            },
                            style: TextStyle(color: t.ink, fontSize: 14),
                            decoration: InputDecoration(
                              hintText: 'Nhắn yêu cầu chuyến đi của bạn…',
                              hintStyle: TextStyle(
                                color: t.muted,
                                fontSize: 14,
                              ),
                              counterText: '',
                              filled: true,
                              fillColor: t.ground,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 11,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(22),
                                borderSide: BorderSide(color: t.line),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(22),
                                borderSide: BorderSide(color: t.line),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(22),
                                borderSide: BorderSide(
                                  color: t.accent,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          key: const Key('submit-planning-ai-prompt'),
                          style: FilledButton.styleFrom(
                            backgroundColor: t.accent,
                            foregroundColor: t.onAccent,
                            disabledBackgroundColor: t.line,
                            disabledForegroundColor: t.muted,
                            shape: const CircleBorder(),
                            minimumSize: const Size(44, 44),
                            padding: EdgeInsets.zero,
                          ),
                          onPressed: canSend ? () => _sendPrompt() : null,
                          child: const Icon(Icons.send_rounded, size: 19),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEntry(Mvp3Tokens t, AiChatEntry entry) {
    switch (entry.kind) {
      case AiBubbleKind.user:
        return Align(
          alignment: Alignment.centerRight,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 310),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: t.accent,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(18),
                  topRight: Radius.circular(18),
                  bottomLeft: Radius.circular(18),
                  bottomRight: Radius.circular(4),
                ),
              ),
              child: Text(
                entry.text,
                style: TextStyle(
                  color: t.onAccent,
                  fontSize: 13.5,
                  height: 1.42,
                ),
              ),
            ),
          ),
        );

      case AiBubbleKind.assistant:
        return _assistantBubble(
          t,
          child: Text(
            entry.text,
            style: TextStyle(color: t.ink, fontSize: 13.5, height: 1.45),
          ),
        );

      case AiBubbleKind.error:
        return _assistantBubble(
          t,
          background: t.errorSoft,
          borderColor: t.error.withValues(alpha: 0.3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.error_outline_rounded, color: t.error, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  entry.text,
                  style: TextStyle(
                    color: t.error,
                    fontSize: 13.5,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        );

      case AiBubbleKind.proposal:
        final proposal = entry.proposal;
        final lines = proposal == null
            ? const <String>[]
            : _summarizeOverrides(proposal);
        final isActiveProposal =
            proposal != null && identical(widget.state.aiProposal, proposal);
        return _assistantBubble(
          t,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                entry.text,
                style: TextStyle(
                  color: t.ink,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
              if (lines.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: t.paper,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: t.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final line in lines)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.check_circle_outline_rounded,
                                size: 15,
                                color: t.accent,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  line,
                                  style: TextStyle(
                                    color: t.ink,
                                    fontSize: 12.5,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              if (proposal != null && proposal.unresolved.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Chưa xác minh được: ${proposal.unresolved.join(', ')}',
                  style: const TextStyle(
                    color: AppColors.warning,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              if (proposal != null && proposal.assumptions.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  proposal.assumptions.join(' · '),
                  style: TextStyle(color: t.muted, fontSize: 12, height: 1.35),
                ),
              ],
              if (proposal != null && isActiveProposal) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    FilledButton.icon(
                      key: const Key('confirm-ai-proposal-chat'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: _submitting || widget.state.isPlanning
                          ? null
                          : () => _confirmProposalDirectly(proposal),
                      icon: const Icon(Icons.route_rounded, size: 17),
                      label: Text(
                        proposal.placeResolutions.isNotEmpty
                            ? 'Chọn địa điểm & Lập lịch'
                            : 'Xác nhận & Lập lịch',
                      ),
                    ),
                    OutlinedButton(
                      key: const Key('edit-ai-proposal-chat'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: _submitting || widget.state.isPlanning
                          ? null
                          : () => _openDetailedReview(proposal),
                      child: const Text('Chỉnh sửa'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );

      case AiBubbleKind.plansReady:
        final isStillCurrent =
            widget.state.activeTrip != null &&
            widget.state.activeTrip!.id == entry.tripId &&
            widget.state.planAlternatives.isNotEmpty &&
            (entry.planningRequestId == null ||
                widget.state.currentPlanningRequestId ==
                    entry.planningRequestId);
        return _assistantBubble(
          t,
          background: t.soft,
          borderColor: t.accent.withValues(alpha: 0.35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: t.accent, size: 18),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      entry.text,
                      style: TextStyle(
                        color: t.ink,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (isStillCurrent)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onOpenPlanning?.call();
                  },
                  icon: const Icon(Icons.view_agenda_outlined, size: 16),
                  label: const Text('Xem các phương án lịch trình'),
                )
              else
                Text(
                  'Phương án này đã cũ hoặc đã được thay thế. Nhắn yêu cầu mới để lập lại nhé.',
                  style: TextStyle(
                    color: t.muted,
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                  ),
                ),
            ],
          ),
        );

      case AiBubbleKind.explanation:
        final explanation = entry.explanation;
        return _assistantBubble(
          t,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                entry.text,
                style: TextStyle(
                  color: t.ink,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  height: 1.45,
                ),
              ),
              if (explanation != null)
                for (final reason in explanation.reasons) ...[
                  const SizedBox(height: 6),
                  Text(
                    '• ${(reason['text']?.toString() ?? '').replaceAll('**', '')}',
                    style: TextStyle(color: t.ink, fontSize: 13, height: 1.4),
                  ),
                ],
            ],
          ),
        );
    }
  }

  Widget _assistantBubble(
    Mvp3Tokens t, {
    required Widget child,
    Color? background,
    Color? borderColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(color: t.soft, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: Icon(Icons.explore_rounded, color: t.accent, size: 16),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            decoration: BoxDecoration(
              color: background ?? t.ground,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomRight: Radius.circular(18),
                bottomLeft: Radius.circular(4),
              ),
              border: Border.all(color: borderColor ?? t.line),
            ),
            child: child,
          ),
        ),
      ],
    );
  }
}
