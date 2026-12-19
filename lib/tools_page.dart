import 'package:flutter/material.dart';

import 'home_page.dart' show ToolCard;
import 'main.dart' show AppScope, AppState;
import 'tool_actions.dart';
import 'strings.dart';
import 'theme.dart';
import 'tools_data.dart';

class ToolsPage extends StatelessWidget {
  const ToolsPage({super.key, required this.onOpenTool});

  final void Function(ToolInfo) onOpenTool;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S(state.ar);
    final c = AppColors(state.dark);

    return Container(
      color: c.page,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: kHeaderGradient,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
            ),
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
            child: SafeArea(
              bottom: false,
              child: Text(
                s.allTools,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              itemCount: kCards.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final tool = kCards[i];
                final soon = !tool.ready && tool.sub.isEmpty;
                return Material(
                  color: c.card,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => onOpenTool(tool),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: c.separator),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.asset(
                              tool.photo,
                              width: 56,
                              height: 56,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tool.name(s.ar),
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: c.text,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  tool.subtitle(s.ar),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: c.secondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (soon)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: c.secondary.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                s.soon,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: c.secondary,
                                ),
                              ),
                            )
                          else
                            Icon(Icons.chevron_right_rounded,
                                size: 18, color: c.secondary),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S(state.ar);
    final c = AppColors(state.dark);
    final starred = [
      for (final t in kCards)
        if (state.isFavorite(t.id)) t,
    ];
    // Tools inside a section can be starred too, and they are listed under the
    // sections so the two kinds stay apart at a glance.
    final starredTools = [
      for (final t in kCards)
        for (final sub in t.sub)
          if (sub.id != null && state.isFavorite(sub.id!)) (t, sub),
    ];

    return Container(
      color: c.page,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: kHeaderGradient,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
            ),
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
            child: SafeArea(
              bottom: false,
              child: Text(
                s.navFavorites,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          Expanded(
            child: (starred.isEmpty && starredTools.isEmpty)
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 76,
                          height: 76,
                          decoration: BoxDecoration(
                            color: kBlue.withValues(alpha: 0.10),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.star_rounded,
                              size: 34, color: kBlue),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          s.favoritesEmpty,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: c.text,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 40),
                          child: Text(
                            state.ar
                                ? 'دوس على النجمة على أي أداة وهيظهر هنا'
                                : 'Tap the star on any tool and it lands here',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.7,
                              color: c.secondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
                    children: [
                      if (starred.isNotEmpty) ...[
                        _FavLabel(
                          text: state.ar ? 'أقسام' : 'Sections',
                          c: c,
                        ),
                        GridView.builder(
                          padding: EdgeInsets.zero,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            mainAxisExtent: 128,
                          ),
                          itemCount: starred.length,
                          itemBuilder: (context, i) => ToolCard(
                            tool: starred[i],
                            s: s,
                            dark: state.dark,
                            favorite: true,
                            onStar: () => state.toggleFavorite(starred[i].id),
                            onTap: () => openTool(context, starred[i]),
                          ),
                        ),
                      ],
                      if (starredTools.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _FavLabel(
                          text: state.ar ? 'أدوات' : 'Tools',
                          c: c,
                        ),
                        for (final pair in starredTools)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Material(
                              color: c.card,
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => openTool(context, pair.$1),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                                  child: Row(
                                    children: [
                                      if (pair.$2.icon.isNotEmpty)
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(8),
                                          child: Image.asset(pair.$2.icon,
                                              width: 30, height: 30),
                                        ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              pair.$2.name(s.ar),
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                                color: c.text,
                                              ),
                                            ),
                                            Text(
                                              pair.$1.name(s.ar),
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                color: c.secondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        onPressed: () => state
                                            .toggleFavorite(pair.$2.id!),
                                        icon: const Icon(Icons.star_rounded,
                                            size: 20, color: kAmber),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// A small heading inside the favourites screen, so sections and tools read as
/// two groups rather than one long list.
class _FavLabel extends StatelessWidget {
  const _FavLabel({required this.text, required this.c});

  final String text;
  final AppColors c;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: c.secondary,
        ),
      ),
    );
  }
}
