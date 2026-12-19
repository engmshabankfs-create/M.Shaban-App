import 'package:flutter/material.dart';

import 'main.dart' show AppScope;
import 'strings.dart';
import 'theme.dart';
import 'tools_data.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.onOpenTool,
    required this.onOpenSettings,
    required this.onSeeAll,
    required this.onOpenConverter,
  });

  final void Function(ToolInfo) onOpenTool;
  final VoidCallback onOpenSettings;
  final VoidCallback onSeeAll;
  final VoidCallback onOpenConverter;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S(state.ar);
    final c = AppColors(state.dark);

    return Container(
      color: c.page,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 104),
        children: [
          _Header(s: s, onSettings: onOpenSettings),
          Transform.translate(
            offset: const Offset(0, -18),
            child: Column(
              children: [
                _Hero(s: s, onExplore: onSeeAll),
                const SizedBox(height: 16),
                _SectionTitle(s: s, onSeeAll: onSeeAll),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: GridView.builder(
                    padding: EdgeInsets.zero,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 1.06,
                    ),
                    itemCount: kCards.length,
                    itemBuilder: (context, i) => _ToolCard(
                      tool: kCards[i],
                      s: s,
                      onTap: () => onOpenTool(kCards[i]),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                _RecentStrip(
                  s: s,
                  onOpen: onOpenTool,
                  onOpenConverter: onOpenConverter,
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.s, required this.onSettings});

  final S s;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: kHeaderGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 34),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            _RoundIcon(
              icon: Icons.settings_rounded,
              onTap: onSettings,
            ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    s.appName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                  Text(
                    s.appSub,
                    style: const TextStyle(
                      color: Color(0xFFBFD9FF),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const _RoundIcon(icon: Icons.person_rounded),
          ],
        ),
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({required this.icon, this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.14),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.s, required this.onExplore});

  final S s;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          height: 168,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset('assets/photos/hero.jpg', fit: BoxFit.cover),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      kNavy.withValues(alpha: 0.05),
                      kNavy.withValues(alpha: 0.55),
                      kNavy.withValues(alpha: 0.88),
                    ],
                    stops: const [0.0, 0.55, 1.0],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      s.heroTitle,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.heroSub,
                      style: const TextStyle(
                        color: Color(0xFFCFE2FF),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Material(
                      color: kBlue,
                      borderRadius: BorderRadius.circular(30),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(30),
                        onTap: onExplore,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 7),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                s.explore,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.chevron_right_rounded,
                                  color: Colors.white, size: 16),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Row(
                      children: List.generate(3, (i) {
                        return Container(
                          margin: const EdgeInsetsDirectional.only(end: 5),
                          width: i == 0 ? 14 : 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: i == 0
                                ? Colors.white
                                : Colors.white.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.s, required this.onSeeAll});

  final S s;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final c = AppColors(AppScope.of(context).dark);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 18,
            decoration: BoxDecoration(
              color: kBlue,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            s.engineeringTools,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: c.text,
            ),
          ),
          const Spacer(),
          InkWell(
            onTap: onSeeAll,
            child: Row(
              children: [
                Text(
                  s.viewAll,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: kBlue,
                  ),
                ),
                const Icon(Icons.chevron_right_rounded,
                    size: 16, color: kBlue),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.tool, required this.s, required this.onTap});

  final ToolInfo tool;
  final S s;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors(AppScope.of(context).dark);
    final isSoon = !tool.ready && tool.sub.isEmpty;
    return Material(
      color: c.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: c.separator),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Image.asset(tool.photo, fit: BoxFit.cover),
                  ),
                  PositionedDirectional(
                    start: 10,
                    bottom: -14,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: tool.color,
                        shape: BoxShape.circle,
                        border: Border.all(color: c.card, width: 2.5),
                      ),
                      child: Icon(tool.icon, color: Colors.white, size: 17),
                    ),
                  ),
                  if (isSoon)
                    PositionedDirectional(
                      end: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: kNavy.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          s.soon,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 20, 10, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              tool.name(s.ar),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: c.text,
                              ),
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded,
                              size: 15, color: c.secondary),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tool.subtitle(s.ar),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          height: 1.25,
                          color: c.secondary,
                        ),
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

class _RecentStrip extends StatelessWidget {
  const _RecentStrip({
    required this.s,
    required this.onOpen,
    required this.onOpenConverter,
  });

  final S s;
  final void Function(ToolInfo) onOpen;
  final VoidCallback onOpenConverter;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = AppColors(state.dark);
    final recent = state.recent
        .map((id) => kCards.where((t) => t.id == id))
        .expand((e) => e)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Icon(Icons.history_rounded, size: 16, color: c.secondary),
              const SizedBox(width: 6),
              Text(
                s.recentlyUsed,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 56,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: recent.isEmpty
                ? [
                    InkWell(
                      onTap: onOpenConverter,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: c.card,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: c.separator),
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(9),
                              child: Image.asset(
                                'assets/photos/units.jpg',
                                width: 38,
                                height: 38,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              s.recentEmpty,
                              style: TextStyle(
                                fontSize: 11,
                                color: c.secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ]
                : recent.map((tool) {
                    return Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: InkWell(
                        onTap: () => onOpen(tool),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                              8, 7, 12, 7),
                          decoration: BoxDecoration(
                            color: c.card,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: c.separator),
                          ),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(9),
                                child: Image.asset(
                                  tool.photo,
                                  width: 38,
                                  height: 38,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                tool.name(s.ar),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: c.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
          ),
        ),
      ],
    );
  }
}
