/// Assign spare đồng in stable member-ID order, keeping the total exact.
Map<String, int> splitShares(int amount, Iterable<String> members) {
  final ids = members.toSet().toList()..sort();
  return {
    for (final (i, id) in ids.indexed)
      id: amount ~/ ids.length + (i < amount % ids.length ? 1 : 0),
  };
}
