import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'mvp3_components.dart';

class FieldCover extends StatelessWidget {
  const FieldCover({
    super.key,
    required this.title,
    required this.description,
    this.compact = false,
  });

  final String title;
  final String description;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Mvp3TripCoverCard(
      title: title,
      subtitle: description,
      height: compact ? Mvp3Spacing.tripCoverGroupHeight : Mvp3Spacing.tripCoverHeight,
    );
  }
}
