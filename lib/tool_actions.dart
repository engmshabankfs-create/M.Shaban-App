import 'package:flutter/material.dart';

import 'converter_page.dart';
import 'section_page.dart';
import 'tool_webview.dart';
import 'main.dart' show AppScope;
import 'strings.dart';
import 'theme.dart';
import 'tools_data.dart';

/// Opens what a card actually leads to: the converter, a list of the tools in
/// that category, or a "coming soon" note for the ones that are shape only.
Future<void> openTool(BuildContext context, ToolInfo tool) async {
  final state = AppScope.of(context);
  final s = S(state.ar);

  if (tool.id == 'units') {
    state.markUsed(tool.id);
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ConverterPage()),
    );
    return;
  }

  // A section with nothing inside yet still opens its own screen, which says
  // "قريباً" inside (Medical Gas today).
  if (tool.sub.isEmpty) {
    state.markUsed(tool.id);
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => SectionPage(tool: tool)),
    );
    return;
  }

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) {
      final c = AppColors(state.dark);
      return Container(
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
                child: SizedBox(
                  height: 108,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(tool.photo, fit: BoxFit.cover),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              kNavy.withValues(alpha: 0.15),
                              kNavy.withValues(alpha: 0.75),
                            ],
                          ),
                        ),
                      ),
                      PositionedDirectional(
                        start: 16,
                        bottom: 12,
                        child: Row(
                          children: [
                            Icon(tool.icon, color: Colors.white, size: 20),
                            const SizedBox(width: 8),
                            Text(
                              tool.name(state.ar),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              ...tool.sub.map(
                (sub) => ListTile(
                  title: Text(
                    sub.name(state.ar),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: sub.ready
                              ? kBlue.withValues(alpha: 0.12)
                              : c.secondary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          sub.ready ? s.open : s.soon,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: sub.ready ? kBlue : c.secondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.chevron_right_rounded,
                          size: 18, color: c.secondary),
                    ],
                  ),
                  onTap: () {
                    if (sub.ready) {
                      Navigator.of(sheetContext).pop();
                      if (sub.id == 'units' || sub.id == null) {
                        state.markUsed('units');
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const ConverterPage(),
                          ),
                        );
                      } else {
                        state.markUsed(sub.id!);
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ToolWebViewPage(
                              title: sub.name(state.ar),
                              toolId: sub.id!,
                            ),
                          ),
                        );
                      }
                    } else {
                      Navigator.of(sheetContext).pop();
                      _comingSoon(context, tool, s);
                    }
                  },
                ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> _comingSoon(BuildContext context, ToolInfo tool, S s) {
  final state = AppScope.of(context);
  final c = AppColors(state.dark);
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: c.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: tool.color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(tool.icon, color: tool.color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              tool.name(state.ar),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      content: Text(
        s.comingSoonBody,
        style: TextStyle(fontSize: 12.5, height: 1.6, color: c.secondary),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(s.soon),
        ),
      ],
    ),
  );
}
