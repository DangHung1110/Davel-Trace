import '../../features/planning/domain/models.dart';

enum AiBubbleKind { user, assistant, proposal, plansReady, explanation, error }

class AiChatEntry {
  const AiChatEntry({
    required this.kind,
    required this.text,
    this.proposal,
    this.explanation,
    this.planCount = 0,
    this.tripId,
    this.planningRequestId,
  });

  final AiBubbleKind kind;
  final String text;
  final AiInterpretationProposal? proposal;
  final PlanExplanation? explanation;
  final int planCount;
  final String? tripId;
  final String? planningRequestId;
}

/// In-memory session chat threads strictly isolated per trip ID so each trip
/// has its own AI conversation and deleting a trip purges its session cleanly.
class AiChatHistory {
  AiChatHistory._();
  static final AiChatHistory instance = AiChatHistory._();

  final Map<String, List<AiChatEntry>> _threads = {};

  List<AiChatEntry> entriesFor(String tripKey) =>
      _threads.putIfAbsent(tripKey, () => <AiChatEntry>[]);

  bool hasEntries(String tripKey) => (_threads[tripKey]?.isNotEmpty) ?? false;

  void clear(String tripKey) => _threads.remove(tripKey);

  void clearAll() => _threads.clear();
}
