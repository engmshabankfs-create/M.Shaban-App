import 'package:flutter/material.dart';

import 'converter_page.dart';
import 'interview_page.dart';
import 'section_page.dart';
import 'tool_webview.dart';
import 'main.dart' show AppScope;
import 'strings.dart';
import 'theme.dart';
import 'tools_data.dart';

/// Opens what a card actually leads to: the converter, or the section's own
/// screen, which lists the tools of that section as cards.
Future<void> openTool(BuildContext context, ToolInfo tool) async {
  final state = AppScope.of(context);

  if (tool.id == 'units') {
    state.markUsed(tool.id);
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ConverterPage()),
    );
    return;
  }

  if (tool.id == 'interview') {
    state.markUsed(tool.id);
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const InterviewPage()),
    );
    return;
  }

  state.markUsed(tool.id);
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => SectionPage(
        tool: tool,
        onOpenSub: (sub) => _openSub(context, tool, sub),
      ),
    ),
  );
}

/// Opens one tool from a section card. A tool that is not built yet says so
/// instead of opening.
void _openSub(BuildContext context, ToolInfo tool, SubTool sub) {
  final state = AppScope.of(context);
  final s = S(state.ar);
  final id = sub.id;
  if (!sub.ready || id == null) {
    _comingSoon(context, tool, s);
    return;
  }
  state.markUsed(id);
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => id == 'units'
          ? const ConverterPage()
          : ToolWebViewPage(title: sub.name(state.ar), toolId: id),
    ),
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
