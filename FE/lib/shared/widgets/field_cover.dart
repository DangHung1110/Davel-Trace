import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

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
    final type = Theme.of(context).textTheme;
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 22;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F0C4A6E),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: ColoredBox(
          color: AppColors.primaryDark,
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  'assets/images/da-nang-bridge.jpg',
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, .12),
                  excludeFromSemantics: true,
                  errorBuilder: (context, error, stack) => const SizedBox(),
                ),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      stops: [0.0, 0.56, 1.0],
                      colors: [
                        Color(0xEB08273E),
                        Color(0x880C4A6E),
                        Color(0x1A0C4A6E),
                      ],
                    ),
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: largeText
                      ? 0
                      : compact
                      ? 168
                      : 208,
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, largeText ? 18 : 16, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!largeText)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.25),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.explore_rounded,
                                size: 13.5,
                                color: Colors.white,
                              ),
                              SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  'Đà Nẵng, Việt Nam',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      SizedBox(height: largeText ? 8 : (compact ? 40 : 64)),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            style:
                                (largeText
                                        ? type.headlineMedium
                                        : type.displaySmall)
                                    ?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            description,
                            style: type.bodyMedium?.copyWith(
                              color: Colors.white.withValues(alpha: 0.88),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
