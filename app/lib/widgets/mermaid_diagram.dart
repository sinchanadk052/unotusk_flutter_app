import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/app_theme.dart';

class MermaidDiagram extends StatefulWidget {
  final String code;
  final UnoPalette palette;

  const MermaidDiagram({
    super.key,
    required this.code,
    required this.palette,
  });

  /// Sanitizes Mermaid code to prevent common parse errors.
  static String sanitizeMermaid(String raw) => _MermaidDiagramState.sanitizeMermaid(raw);

  @override
  State<MermaidDiagram> createState() => _MermaidDiagramState();
}

enum _DiagramViewMode { diagram, code }

class _MermaidDiagramState extends State<MermaidDiagram> {
  bool _copied = false;
  _DiagramViewMode _viewMode = _DiagramViewMode.diagram;
  bool _imageError = false;
  bool _isDownloading = false;

  final TransformationController _minimizedTransController = TransformationController();
  bool _hasInteracted = false;
  bool _isDragging = false;

  @override
  void dispose() {
    _minimizedTransController.dispose();
    super.dispose();
  }

  void _minimizedZoomIn() {
    final matrix = _minimizedTransController.value.clone();
    matrix.scaleByDouble(1.25, 1.25, 1.0, 1.0);
    _minimizedTransController.value = matrix;
    if (!_hasInteracted) setState(() => _hasInteracted = true);
  }

  void _minimizedZoomOut() {
    final matrix = _minimizedTransController.value.clone();
    matrix.scaleByDouble(0.8, 0.8, 1.0, 1.0);
    _minimizedTransController.value = matrix;
    if (!_hasInteracted) setState(() => _hasInteracted = true);
  }

  void _minimizedReset() {
    _minimizedTransController.value = Matrix4.identity();
    if (_hasInteracted) setState(() => _hasInteracted = false);
  }

  Widget _buildMiniActionButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    required UnoPalette p,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(icon, size: 12, color: p.textSec),
        ),
      ),
    );
  }

  /// Cleans the raw Mermaid code to fix common syntax issues:
  ///  - Strips leading/trailing whitespace and fences
  ///  - Auto-injects flowchart TD if header is missing
  ///  - Escapes unquoted node labels containing special characters
  late String _sanitizedCode;

  /// Sanitizes Mermaid code to prevent common parse errors.
  static String sanitizeMermaid(String raw) {
    var c = raw.trim();
    if (c.startsWith('```mermaid')) {
      c = c.substring(10).trim();
    } else if (c.startsWith('```')) {
      c = c.substring(3).trim();
    }
    if (c.endsWith('```')) {
      c = c.substring(0, c.length - 3).trim();
    }
    c = c.trim();

    final lines = c.split('\n');
    final firstLine = lines.isNotEmpty ? lines.first.trim() : '';
    final hasHeader = firstLine.startsWith('flowchart') ||
        firstLine.startsWith('graph') ||
        firstLine.startsWith('sequenceDiagram') ||
        firstLine.startsWith('classDiagram') ||
        firstLine.startsWith('stateDiagram') ||
        firstLine.startsWith('erDiagram') ||
        firstLine.startsWith('gantt') ||
        firstLine.startsWith('pie');

    if (!hasHeader) {
      c = 'flowchart TD\n$c';
    }

    // Auto-quote unquoted labels containing parentheses, slashes, or hyphens e.g. A[Label (info)] -> A["Label (info)"]
    c = c.replaceAllMapped(
      RegExp(r'(\b[a-zA-Z0-9_]+)\[([^"\]\n]*[\(\)\/\s\-][^"\]\n]*)\]'),
      (match) => '${match.group(1)}["${match.group(2)}"]',
    );

    // Fix unquoted node labels with special chars on each line
    final splitLines = c.split('\n');
    final fixedLines = <String>[];
    final nodePattern = RegExp(r'^(\s*)(\w+)\[([^\]"]+)\](.*)$');

    for (final line in splitLines) {
      var fixedLine = line;
      final m = nodePattern.firstMatch(fixedLine);
      if (m != null) {
        final label = m.group(3)!;
        if (label.contains('&') ||
            label.contains('<') ||
            label.contains('>') ||
            label.contains('"') ||
            label.contains('#') ||
            label.contains(';')) {
          final clean = label
              .replaceAll('"', "'")
              .replaceAll('&', 'and')
              .replaceAll('<', '')
              .replaceAll('>', '')
              .replaceAll('#', '')
              .replaceAll(';', '');
          fixedLine = '${m.group(1)}${m.group(2)}["$clean"]${m.group(4)}';
        }
      }
      fixedLines.add(fixedLine);
    }

    return fixedLines.join('\n');
  }

  @override
  void initState() {
    super.initState();
    _sanitizedCode = sanitizeMermaid(widget.code);
  }

  @override
  void didUpdateWidget(MermaidDiagram oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.code != widget.code) {
      _sanitizedCode = sanitizeMermaid(widget.code);
    }
  }

  void _copy() {
    Clipboard.setData(ClipboardData(text: widget.code));
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  String _getMermaidImageUrl({String format = 'png', bool? isDark}) {
    final dark = isDark ?? widget.palette.isDark;
    final cleanCode = _sanitizedCode;

    final themeConfig = dark
        ? {
            'theme': 'dark',
            'themeVariables': {
              'darkMode': true,
              'background': '#131311',
              'primaryColor': '#2B2822',
              'primaryTextColor': '#F4F1EC',
              'primaryBorderColor': '#5C5446',
              'lineColor': '#D4AF37',
              'secondaryColor': '#38342D',
              'tertiaryColor': '#181816',
              'mainBkg': '#1C1A17',
              'nodeBorder': '#E9DFD0',
              'clusterBkg': '#181614',
              'clusterBorder': '#4E4638',
              'titleColor': '#F4F1EC',
              'edgeLabelBackground': '#22201C',
              'actorTextColor': '#F4F1EC',
              'actorLineColor': '#E9DFD0',
              'signalColor': '#F4F1EC',
              'signalTextColor': '#F4F1EC',
              'labelTextColor': '#F4F1EC',
              'fontFamily': 'ui-monospace, SFMono-Regular, Menlo, monospace',
            }
          }
        : {
            'theme': 'default',
            'themeVariables': {
              'darkMode': false,
              'background': '#FFFFFF',
              'primaryColor': '#F2ECE1',
              'primaryTextColor': '#0B1020',
              'primaryBorderColor': '#948A79',
              'lineColor': '#1E293B',
              'secondaryColor': '#E3DDD0',
              'tertiaryColor': '#FAF8F4',
              'mainBkg': '#FFFFFF',
              'nodeBorder': '#0B1020',
              'clusterBkg': '#F7F4ED',
              'clusterBorder': '#B3A898',
              'titleColor': '#0B1020',
              'edgeLabelBackground': '#FFFFFF',
              'actorTextColor': '#0B1020',
              'actorLineColor': '#0B1020',
              'signalColor': '#0B1020',
              'signalTextColor': '#0B1020',
              'labelTextColor': '#0B1020',
              'fontFamily': 'ui-monospace, SFMono-Regular, Menlo, monospace',
            }
          };

    final payload = jsonEncode({
      'code': cleanCode,
      'mermaid': themeConfig,
    });
    final b64 = base64Url.encode(utf8.encode(payload)).replaceAll('=', '');
    return 'https://mermaid.ink/img/$b64?type=$format';
  }

  Future<void> _downloadImage(String format) async {
    if (_isDownloading) return;
    setState(() => _isDownloading = true);

    try {
      final url = _getMermaidImageUrl(format: format, isDark: widget.palette.isDark);
      final response = await http.get(Uri.parse(url));

      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final fileName = 'mermaid_diagram_$timestamp.$format';
        final mimeType = format == 'png' ? 'image/png' : 'image/jpeg';

        final result = await FilePicker.saveFile(
          fileName: fileName,
          bytes: response.bodyBytes,
          mimeType: mimeType,
          dialogTitle: 'Save Diagram as ${format.toUpperCase()}',
        );

        if (result != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: widget.palette.isDark ? const Color(0xFF282824) : const Color(0xFFE8E4DA),
              content: Text(
                'Diagram saved as $fileName',
                style: TextStyle(color: widget.palette.text),
              ),
              duration: const Duration(seconds: 3),
            ),
          );
        }
      } else {
        throw Exception('HTTP error ${response.statusCode}');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: widget.palette.isDark ? const Color(0xFF421D1D) : const Color(0xFFFDE8E8),
            content: Text(
              'Could not download image: $e',
              style: TextStyle(color: widget.palette.isDark ? const Color(0xFFEDEDEB) : const Color(0xFF991B1B)),
            ),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isDownloading = false);
      }
    }
  }

  void _openFullscreen() {
    showDialog(
      context: context,
      useSafeArea: false,
      builder: (ctx) => _MermaidFullscreenDialog(
        code: _sanitizedCode,
        palette: widget.palette,
        imageUrl: _getMermaidImageUrl(format: 'png', isDark: widget.palette.isDark),
        onDownload: _downloadImage,
      ),
    );
  }

  Widget _buildCodeView(UnoPalette p) {
    final isDark = p.isDark;
    final codeBg = isDark ? const Color(0xFF141412) : const Color(0xFFF9F7F2);
    final codeTextColor = isDark ? const Color(0xFFFAF8F5) : const Color(0xFF1E1E1C);
    final gutterDivider = isDark ? const Color(0xFF252420) : const Color(0xFFE5DFD2);
    final gutterText = isDark ? const Color(0xFF6B6961) : const Color(0xFFA09B8F);

    final rawCode = widget.code.trim().replaceAll('\r\n', '\n').replaceAll('\t', '    ');
    final lines = rawCode.split('\n');
    final lineCount = lines.length;
    final showLineNumbers = lineCount > 1;

    return Container(
      width: double.infinity,
      color: codeBg,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showLineNumbers)
            Container(
              width: (lineCount.toString().length * 8.0 + 20.0).clamp(36.0, 56.0),
              padding: const EdgeInsets.fromLTRB(6, 14, 10, 14),
              decoration: BoxDecoration(
                border: Border(right: BorderSide(color: gutterDivider, width: 0.8)),
              ),
              child: Text(
                List.generate(lineCount, (i) => '${i + 1}').join('\n'),
                textAlign: TextAlign.right,
                style: UnoTypography.mono(
                  fontSize: 12.0,
                  height: 1.55,
                  color: gutterText,
                ),
              ),
            ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: SelectableText(
                rawCode,
                style: UnoTypography.mono(
                  color: codeTextColor,
                  fontSize: 12.0,
                  height: 1.55,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNativeVisualFlowchart(UnoPalette p) {
    final clean = sanitizeMermaid(widget.code);
    final lines = clean.split('\n');

    // Sequence diagram check
    if (clean.toLowerCase().contains('sequencediagram')) {
      final steps = <String>[];
      for (final line in lines) {
        final trimmed = line.trim();
        if (trimmed.contains('->>') || trimmed.contains('-->>')) {
          steps.add(trimmed);
        }
      }
      return Container(
        padding: const EdgeInsets.all(16),
        color: p.isDark ? const Color(0xFF131311) : const Color(0xFFFAF8F5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(LucideIcons.arrowRightLeft, size: 14, color: p.accent),
                const SizedBox(width: 8),
                Text(
                  'Sequence Interaction Flow',
                  style: UnoTypography.body(color: p.text, fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text('NATIVE VIEWER', style: UnoTypography.mono(color: p.accent, fontSize: 9)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...steps.asMap().entries.map((entry) {
              final idx = entry.key + 1;
              final step = entry.value;
              final isReturn = step.contains('-->>');
              final arrow = isReturn ? '⇠' : '⇢';
              final parts = step.split(isReturn ? '-->>' : '->>');
              final from = parts.isNotEmpty ? parts[0].trim() : '';
              final rest = parts.length > 1 ? parts[1].trim() : '';
              final toAndMsg = rest.split(':');
              final to = toAndMsg.isNotEmpty ? toAndMsg[0].trim() : '';
              final msg = toAndMsg.length > 1 ? toAndMsg[1].replaceAll('"', '').trim() : '';

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: p.isDark ? p.bgSurface : Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: p.div, width: 0.8),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 10,
                      backgroundColor: p.accent.withValues(alpha: 0.2),
                      child: Text(
                        '$idx',
                        style: UnoTypography.mono(color: p.accent, fontSize: 9, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      from,
                      style: UnoTypography.mono(color: const Color(0xFF38BDF8), fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      arrow,
                      style: TextStyle(color: p.textSec, fontSize: 14),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      to,
                      style: UnoTypography.mono(color: const Color(0xFFC678DD), fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        msg,
                        style: UnoTypography.body(color: p.text, fontSize: 11.5),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      );
    }

    // Flowchart / Graph parser with deep node-edge resolution
    final subgraphs = <String, List<MapEntry<String, String>>>{};
    String? currentSubgraph;
    final rootNodes = <MapEntry<String, String>>[];
    final nodeLabels = <String, String>{};
    final parsedEdges = <Map<String, String>>[];

    final nodePattern = RegExp(
      r'([a-zA-Z0-9_]+)(?:\[\(?"?([^"\]\)]+)"?\)?\]|\(\["?([^"\]]+)"?\]\))',
    );
    final edgePattern = RegExp(
      r'([a-zA-Z0-9_]+)\s*(?:-->|-\.->|==>)\s*(?:\|([^|]+)\|)?\s*([a-zA-Z0-9_]+)',
    );

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.startsWith('subgraph')) {
        final match = RegExp(r'subgraph\s+([a-zA-Z0-9_]+)\s*(?:\["?([^"\]]+)"?\])?').firstMatch(trimmed);
        currentSubgraph = match?.group(2) ?? match?.group(1) ?? 'Components';
        subgraphs[currentSubgraph] ??= [];
      } else if (trimmed == 'end') {
        currentSubgraph = null;
      } else {
        // Extract all node definitions on this line
        final nodeMatches = nodePattern.allMatches(trimmed);
        for (final nm in nodeMatches) {
          final id = nm.group(1)!;
          final lbl = nm.group(2) ?? nm.group(3) ?? id;
          nodeLabels[id] = lbl;
          final entry = MapEntry(id, lbl);
          if (currentSubgraph != null) {
            if (!subgraphs[currentSubgraph]!.any((e) => e.key == id)) {
              subgraphs[currentSubgraph]!.add(entry);
            }
          } else {
            if (!rootNodes.any((e) => e.key == id)) {
              rootNodes.add(entry);
            }
          }
        }

        // Match directed edge on this line
        final em = edgePattern.firstMatch(trimmed);
        if (em != null) {
          final fromId = em.group(1)!;
          final action = em.group(2)?.trim() ?? 'connects to';
          final toId = em.group(3)!;
          parsedEdges.add({
            'from': fromId,
            'action': action,
            'to': toId,
          });

          // Ensure edge endpoint nodes are registered even if declared without brackets
          if (!nodeLabels.containsKey(fromId)) {
            nodeLabels[fromId] = fromId;
            final inSubgraph = subgraphs.values.any((l) => l.any((e) => e.key == fromId));
            if (!inSubgraph && !rootNodes.any((e) => e.key == fromId)) {
              rootNodes.add(MapEntry(fromId, fromId));
            }
          }
          if (!nodeLabels.containsKey(toId)) {
            nodeLabels[toId] = toId;
            final inSubgraph = subgraphs.values.any((l) => l.any((e) => e.key == toId));
            if (!inSubgraph && !rootNodes.any((e) => e.key == toId)) {
              rootNodes.add(MapEntry(toId, toId));
            }
          }
        }
      }
    }

    return Container(
      padding: const EdgeInsets.all(16),
      color: p.isDark ? const Color(0xFF131311) : const Color(0xFFFAF8F5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.boxes, size: 14, color: p.accent),
              const SizedBox(width: 8),
              Text(
                'Architecture Spec & System Topology',
                style: UnoTypography.body(color: p.text, fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text('NATIVE TOPOLOGY', style: UnoTypography.mono(color: p.accent, fontSize: 9.5, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Subgraphs list (Architectural Tiers)
          ...subgraphs.entries.map((entry) {
            final title = entry.key;
            final nodes = entry.value;
            final isPres = title.toLowerCase().contains('presentation') || title.toLowerCase().contains('ui') || title.toLowerCase().contains('client');
            final isApi = title.toLowerCase().contains('api') || title.toLowerCase().contains('gateway') || title.toLowerCase().contains('route') || title.toLowerCase().contains('control');
            final isDomain = title.toLowerCase().contains('domain') || title.toLowerCase().contains('service') || title.toLowerCase().contains('logic') || title.toLowerCase().contains('function');
            final isData = title.toLowerCase().contains('data') || title.toLowerCase().contains('storage') || title.toLowerCase().contains('persistence') || title.toLowerCase().contains('database');
            final isAsset = title.toLowerCase().contains('asset') || title.toLowerCase().contains('media') || title.toLowerCase().contains('static');

            final color = isPres
                ? const Color(0xFF38BDF8)
                : (isApi
                    ? const Color(0xFFA855F7)
                    : (isDomain
                        ? const Color(0xFF10B981)
                        : (isData ? const Color(0xFFF59E0B) : (isAsset ? const Color(0xFFEC4899) : p.accent))));

            final tierIcon = isPres
                ? LucideIcons.layout
                : (isApi
                    ? LucideIcons.network
                    : (isDomain
                        ? LucideIcons.cpu
                        : (isData ? LucideIcons.database : (isAsset ? LucideIcons.image : LucideIcons.box))));

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.isDark ? p.bgSurface : Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: color.withValues(alpha: 0.35), width: 1.0),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(tierIcon, size: 13, color: color),
                      const SizedBox(width: 7),
                      Text(
                        title,
                        style: UnoTypography.mono(color: color, fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                      const Spacer(),
                      Text(
                        '${nodes.length} component${nodes.length == 1 ? '' : 's'}',
                        style: UnoTypography.mono(color: p.textSec.withValues(alpha: 0.6), fontSize: 9.5),
                      ),
                    ],
                  ),
                  if (nodes.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: nodes.map((n) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: p.isDark ? const Color(0xFF181816) : const Color(0xFFF4F0E8),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: p.div, width: 0.8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                                child: Text(
                                  n.key,
                                  style: UnoTypography.mono(color: color, fontSize: 9.5, fontWeight: FontWeight.bold),
                                ),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                n.value,
                                style: UnoTypography.body(color: p.text, fontSize: 12, fontWeight: FontWeight.w500),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            );
          }),

          // Root components if any
          if (rootNodes.isNotEmpty) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.isDark ? p.bgSurface : Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: p.accent.withValues(alpha: 0.35), width: 1.0),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: rootNodes.map((n) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: p.isDark ? const Color(0xFF181816) : const Color(0xFFF4F0E8),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: p.div),
                    ),
                    child: Text(
                      n.value,
                      style: UnoTypography.body(color: p.text, fontSize: 12),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],

          // Visual Execution & Data Flow
          if (parsedEdges.isNotEmpty) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.isDark ? const Color(0xFF181816) : const Color(0xFFF2ECE1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: p.div, width: 0.8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(LucideIcons.gitFork, size: 13, color: p.accent),
                      const SizedBox(width: 7),
                      Text(
                        'Direct Execution & Control Flows',
                        style: UnoTypography.mono(color: p.textSec, fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ...parsedEdges.take(12).map((edge) {
                    final fromId = edge['from']!;
                    final action = edge['action']!;
                    final toId = edge['to']!;
                    final fromName = nodeLabels[fromId] ?? fromId;
                    final toName = nodeLabels[toId] ?? toId;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: p.isDark ? p.bgSurface.withValues(alpha: 0.6) : Colors.white,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: p.div.withValues(alpha: 0.5), width: 0.7),
                      ),
                      child: Row(
                        children: [
                          Flexible(
                            flex: 3,
                            child: Text(
                              fromName,
                              style: UnoTypography.mono(color: const Color(0xFF38BDF8), fontSize: 11, fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: p.accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  action,
                                  style: UnoTypography.mono(color: p.textSec, fontSize: 9.5),
                                ),
                                const SizedBox(width: 4),
                                Icon(LucideIcons.arrowRight, size: 10, color: p.accent),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            flex: 3,
                            child: Text(
                              toName,
                              style: UnoTypography.mono(color: const Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDiagramView(UnoPalette p) {
    if (_imageError) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            color: p.isDark ? const Color(0xFF261E14) : const Color(0xFFFFF7ED),
            child: Row(
              children: [
                Icon(LucideIcons.info, size: 13, color: p.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Remote render unavailable. Displaying native structured layout.',
                    style: UnoTypography.mono(color: p.accent, fontSize: 10.5),
                  ),
                ),
              ],
            ),
          ),
          _buildNativeVisualFlowchart(p),
        ],
      );
    }

    final canvasBg = p.isDark ? const Color(0xFF131311) : const Color(0xFFFFFFFF);

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : double.infinity;
        const boxHeight = 280.0;

        return Container(
          width: double.infinity,
          height: boxHeight,
          decoration: BoxDecoration(
            color: canvasBg,
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            clipBehavior: Clip.antiAlias,
            children: [
              // Bounded Diagram Viewport:
              // Normal mouse wheel / trackpad scrolling passes directly to the chat page!
              // Diagram panning occurs ONLY when dragging with mouse key (mouse button pressed)!
              // Zooming occurs via Ctrl/Cmd + scroll or the floating zoom toolbar.
              Positioned.fill(
                child: Listener(
                  onPointerSignal: (pointerSignal) {
                    if (pointerSignal is PointerScrollEvent) {
                      // Only intercept scroll if holding Ctrl or Cmd key
                      if (HardwareKeyboard.instance.isControlPressed ||
                          HardwareKeyboard.instance.isMetaPressed) {
                        final double zoomFactor = pointerSignal.scrollDelta.dy < 0 ? 1.15 : 0.85;
                        final matrix = _minimizedTransController.value.clone();
                        matrix.scaleByDouble(zoomFactor, zoomFactor, 1.0, 1.0);
                        _minimizedTransController.value = matrix;
                        if (!_hasInteracted) setState(() => _hasInteracted = true);
                      }
                      // When Ctrl/Cmd is not held, event bubbles to the parent Scrollable
                      // so the chat page scrolls without any scroll trapping or displacement!
                    }
                  },
                  child: MouseRegion(
                    cursor: _isDragging ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
                    child: GestureDetector(
                      onDoubleTap: _openFullscreen,
                      onPanStart: (_) => setState(() => _isDragging = true),
                      onPanEnd: (_) => setState(() => _isDragging = false),
                      onPanCancel: () => setState(() => _isDragging = false),
                      onPanUpdate: (details) {
                        // Dragging with mouse button (mouse key) pressed pans the diagram
                        final matrix = _minimizedTransController.value.clone();
                        matrix.translateByDouble(details.delta.dx, details.delta.dy, 0.0, 1.0);
                        _minimizedTransController.value = matrix;
                        if (!_hasInteracted) setState(() => _hasInteracted = true);
                      },
                      child: SizedBox(
                        width: availableWidth,
                        height: boxHeight,
                        child: AnimatedBuilder(
                          animation: _minimizedTransController,
                          builder: (context, child) {
                            return Transform(
                              transform: _minimizedTransController.value,
                              alignment: Alignment.center,
                              child: child,
                            );
                          },
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              child: Image.network(
                                _getMermaidImageUrl(format: 'png', isDark: p.isDark),
                                fit: BoxFit.contain,
                                alignment: Alignment.center,
                                loadingBuilder: (context, child, loadingProgress) {
                                  if (loadingProgress == null) return child;
                                  return Container(
                                    height: boxHeight,
                                    alignment: Alignment.center,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: p.accent,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        Text(
                                          'Rendering Mermaid diagram...',
                                          style: UnoTypography.mono(color: p.textSec, fontSize: 11),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                                errorBuilder: (context, error, stackTrace) {
                                  WidgetsBinding.instance.addPostFrameCallback((_) {
                                    if (mounted && !_imageError) {
                                      setState(() => _imageError = true);
                                    }
                                  });
                                  return const SizedBox.shrink();
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Bottom floating toolbar with Zoom controls, Reset button, and Fullscreen button
              Positioned(
                bottom: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                  decoration: BoxDecoration(
                    color: (p.isDark ? const Color(0xFF1D1B18) : Colors.white).withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: p.div, width: 0.7),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.10),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Zoom In
                      _buildMiniActionButton(
                        icon: LucideIcons.zoomIn,
                        tooltip: 'Zoom in (or Ctrl + scroll)',
                        onTap: _minimizedZoomIn,
                        p: p,
                      ),
                      const SizedBox(width: 2),
                      // Zoom Out
                      _buildMiniActionButton(
                        icon: LucideIcons.zoomOut,
                        tooltip: 'Zoom out (or Ctrl + scroll)',
                        onTap: _minimizedZoomOut,
                        p: p,
                      ),
                      // Reset to Default Fit
                      if (_hasInteracted) ...[
                        const SizedBox(width: 2),
                        _buildMiniActionButton(
                          icon: LucideIcons.rotateCcw,
                          tooltip: 'Reset view',
                          onTap: _minimizedReset,
                          p: p,
                        ),
                      ],
                      Container(
                        height: 12,
                        width: 1,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        color: p.div,
                      ),
                      // Fullscreen
                      Tooltip(
                        message: 'Expand to Fullscreen (double-click diagram)',
                        child: InkWell(
                          onTap: _openFullscreen,
                          borderRadius: BorderRadius.circular(4),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(LucideIcons.maximize2, size: 11, color: p.textSec),
                                const SizedBox(width: 4),
                                Text(
                                  'Fullscreen',
                                  style: UnoTypography.mono(color: p.textSec, fontSize: 10),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Bottom-left subtle interaction hint
              Positioned(
                bottom: 8,
                left: 10,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: (p.isDark ? const Color(0xFF131311) : Colors.white).withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: p.div.withValues(alpha: 0.5), width: 0.5),
                    ),
                    child: Text(
                      'Hold mouse button to pan • Double-click for full view',
                      style: UnoTypography.mono(
                        color: p.textSec.withValues(alpha: 0.75),
                        fontSize: 9.0,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildToggleButton({
    required String label,
    required IconData icon,
    required bool active,
    required VoidCallback onTap,
    required UnoPalette p,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(3),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: active ? p.accent.withValues(alpha: 0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(3),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 11,
              color: active ? p.accent : p.textSec,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: UnoTypography.mono(
                color: active ? p.accent : p.textSec,
                fontSize: 11,
                fontWeight: active ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDownloadButton(UnoPalette p) {
    return PopupMenuButton<String>(
      tooltip: 'Download diagram',
      color: const Color(0xFF20201D),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(color: p.div, width: 0.8),
      ),
      offset: const Offset(0, 26),
      onSelected: (format) => _downloadImage(format),
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          value: 'png',
          height: 32,
          child: Row(
            children: [
              Icon(LucideIcons.image, size: 13, color: p.accent),
              const SizedBox(width: 8),
              Text(
                'PNG Image (.png)',
                style: UnoTypography.mono(color: p.text, fontSize: 11),
              ),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'jpeg',
          height: 32,
          child: Row(
            children: [
              Icon(LucideIcons.fileImage, size: 13, color: p.accent),
              const SizedBox(width: 8),
              Text(
                'JPEG Image (.jpeg)',
                style: UnoTypography.mono(color: p.text, fontSize: 11),
              ),
            ],
          ),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: p.bgSurface,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: p.div, width: 0.6),
        ),
        child: _isDownloading
            ? SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  color: p.accent,
                ),
              )
            : Icon(
                LucideIcons.download,
                size: 13,
                color: p.textSec,
              ),
      ),
    );
  }

  Widget _buildFullscreenButton(UnoPalette p) {
    return Tooltip(
      message: 'Fullscreen',
      waitDuration: const Duration(milliseconds: 300),
      child: InkWell(
        onTap: _openFullscreen,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: p.bgSurface,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: p.div, width: 0.6),
          ),
          child: Icon(
            LucideIcons.maximize2,
            size: 13,
            color: p.textSec,
          ),
        ),
      ),
    );
  }

  Widget _buildCopyButton(UnoPalette p) {
    return Tooltip(
      message: _copied ? 'Copied!' : 'Copy code',
      waitDuration: const Duration(milliseconds: 300),
      child: InkWell(
        onTap: _copy,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: p.bgSurface,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: p.div, width: 0.6),
          ),
          child: Icon(
            _copied ? LucideIcons.check : LucideIcons.copy,
            size: 13,
            color: _copied ? p.confirmed : p.textSec,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cardBg = p.isDark ? const Color(0xFF131311) : const Color(0xFFFFFFFF);
    final headerBg = p.isDark ? const Color(0xFF1D1B18) : const Color(0xFFF4F0E8);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.div, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: headerBg,
              border: Border(bottom: BorderSide(color: p.div, width: 0.8)),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.gitMerge, size: 14, color: p.accent),
                const SizedBox(width: 8),
                Text(
                  'Mermaid Diagram',
                  style: UnoTypography.mono(
                    color: p.text,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                // Segmented Toggle: Diagram | Code
                Container(
                  decoration: BoxDecoration(
                    color: p.isDark ? const Color(0xFF262420) : const Color(0xFFE8E2D5),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: p.div, width: 0.6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildToggleButton(
                        label: 'Diagram',
                        icon: LucideIcons.eye,
                        active: _viewMode == _DiagramViewMode.diagram,
                        onTap: () => setState(() => _viewMode = _DiagramViewMode.diagram),
                        p: p,
                      ),
                      _buildToggleButton(
                        label: 'Code',
                        icon: LucideIcons.code,
                        active: _viewMode == _DiagramViewMode.code,
                        onTap: () => setState(() => _viewMode = _DiagramViewMode.code),
                        p: p,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                // Icon-only Download Button
                _buildDownloadButton(p),
                const SizedBox(width: 6),
                // Icon-only Fullscreen Button
                _buildFullscreenButton(p),
                const SizedBox(width: 6),
                // Icon-only Copy Code Button
                _buildCopyButton(p),
              ],
            ),
          ),

          // Content body
          if (_viewMode == _DiagramViewMode.code)
            _buildCodeView(p)
          else
            _buildDiagramView(p),
        ],
      ),
    );
  }
}

class _MermaidFullscreenDialog extends StatefulWidget {
  final String code;
  final UnoPalette palette;
  final String imageUrl;
  final Future<void> Function(String format) onDownload;

  const _MermaidFullscreenDialog({
    required this.code,
    required this.palette,
    required this.imageUrl,
    required this.onDownload,
  });

  @override
  State<_MermaidFullscreenDialog> createState() => _MermaidFullscreenDialogState();
}

class _MermaidFullscreenDialogState extends State<_MermaidFullscreenDialog> {
  final TransformationController _transController = TransformationController();
  bool _showCode = false;
  bool _copied = false;
  bool _isDownloading = false;

  @override
  void dispose() {
    _transController.dispose();
    super.dispose();
  }

  void _zoomIn() {
    final matrix = _transController.value.clone();
    matrix.scaleByDouble(1.3, 1.3, 1.0, 1.0);
    _transController.value = matrix;
  }

  void _zoomOut() {
    final matrix = _transController.value.clone();
    matrix.scaleByDouble(0.77, 0.77, 1.0, 1.0);
    _transController.value = matrix;
  }

  void _resetZoom() {
    _transController.value = Matrix4.identity();
  }

  void _copy() {
    Clipboard.setData(ClipboardData(text: widget.code));
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Future<void> _handleDownload(String format) async {
    if (_isDownloading) return;
    setState(() => _isDownloading = true);
    try {
      await widget.onDownload(format);
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final dialogBg = p.isDark ? const Color(0xFF131311) : const Color(0xFFFAF8F5);
    final topBarBg = p.isDark ? const Color(0xFF1D1B18) : const Color(0xFFF2EFE9);
    final codeBg = p.isDark ? const Color(0xFF100F0D) : const Color(0xFFF7F4ED);
    final codeTextColor = p.isDark ? const Color(0xFFE2E0D9) : const Color(0xFF141824);
    final pillBg = p.isDark ? const Color(0xEE1D1C19) : const Color(0xEEFFFFFF);

    return Dialog.fullscreen(
      backgroundColor: dialogBg,
      child: Scaffold(
        backgroundColor: dialogBg,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Bar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: topBarBg,
                  border: Border(bottom: BorderSide(color: p.div, width: 0.8)),
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.gitMerge, size: 16, color: p.accent),
                    const SizedBox(width: 8),
                    Text(
                      'Mermaid Diagram — Fullscreen',
                      style: UnoTypography.mono(
                        color: p.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    // Segmented Toggle: Diagram | Code
                    Container(
                      decoration: BoxDecoration(
                        color: p.isDark ? const Color(0xFF262420) : const Color(0xFFE8E2D5),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: p.div, width: 0.6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildTabButton(
                            label: 'Diagram',
                            icon: LucideIcons.eye,
                            active: !_showCode,
                            onTap: () => setState(() => _showCode = false),
                            p: p,
                          ),
                          _buildTabButton(
                            label: 'Code',
                            icon: LucideIcons.code,
                            active: _showCode,
                            onTap: () => setState(() => _showCode = true),
                            p: p,
                          ),
                        ],
                      ),
                    ),
                    if (!_showCode) ...[
                      const SizedBox(width: 10),
                      // Zoom Controls
                      Container(
                        decoration: BoxDecoration(
                          color: p.bgSurface,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: p.div, width: 0.6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Zoom In',
                              icon: Icon(LucideIcons.zoomIn, size: 13, color: p.textSec),
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.all(6),
                              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                              onPressed: _zoomIn,
                            ),
                            Container(width: 0.6, height: 16, color: p.div),
                            InkWell(
                              onTap: _resetZoom,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                                child: Text(
                                  '100%',
                                  style: UnoTypography.mono(color: p.textSec, fontSize: 10),
                                ),
                              ),
                            ),
                            Container(width: 0.6, height: 16, color: p.div),
                            IconButton(
                              tooltip: 'Zoom Out',
                              icon: Icon(LucideIcons.zoomOut, size: 13, color: p.textSec),
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.all(6),
                              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                              onPressed: _zoomOut,
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(width: 8),
                    // Icon-only Download Menu
                    PopupMenuButton<String>(
                      tooltip: 'Download diagram',
                      color: p.isDark ? const Color(0xFF20201D) : const Color(0xFFFFFFFF),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                        side: BorderSide(color: p.div, width: 0.8),
                      ),
                      offset: const Offset(0, 32),
                      onSelected: _handleDownload,
                      itemBuilder: (context) => [
                        PopupMenuItem<String>(
                          value: 'png',
                          height: 34,
                          child: Row(
                            children: [
                              Icon(LucideIcons.image, size: 14, color: p.accent),
                              const SizedBox(width: 8),
                              Text(
                                'PNG Image (.png)',
                                style: UnoTypography.mono(color: p.text, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'jpeg',
                          height: 34,
                          child: Row(
                            children: [
                              Icon(LucideIcons.fileImage, size: 14, color: p.accent),
                              const SizedBox(width: 8),
                              Text(
                                'JPEG Image (.jpeg)',
                                style: UnoTypography.mono(color: p.text, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: p.bgSurface,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: p.div, width: 0.6),
                        ),
                        child: _isDownloading
                            ? SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 1.5, color: p.accent),
                              )
                            : Icon(LucideIcons.download, size: 14, color: p.textSec),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Icon-only Copy Code Button
                    Tooltip(
                      message: _copied ? 'Copied!' : 'Copy code',
                      waitDuration: const Duration(milliseconds: 300),
                      child: InkWell(
                        onTap: _copy,
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: p.bgSurface,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: p.div, width: 0.6),
                          ),
                          child: Icon(
                            _copied ? LucideIcons.check : LucideIcons.copy,
                            size: 14,
                            color: _copied ? p.confirmed : p.textSec,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Close Fullscreen Button
                    IconButton(
                      tooltip: 'Exit Fullscreen (ESC)',
                      icon: Icon(LucideIcons.x, size: 18, color: p.text),
                      padding: const EdgeInsets.all(6),
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),

              // View Area
              Expanded(
                child: _showCode
                    ? Container(
                        color: codeBg,
                        padding: const EdgeInsets.all(24),
                        child: SingleChildScrollView(
                          child: SelectableText(
                            widget.code.trim(),
                            style: UnoTypography.mono(
                              color: codeTextColor,
                              fontSize: 13,
                              height: 1.6,
                            ),
                          ),
                        ),
                      )
                    : Stack(
                        children: [
                          Positioned.fill(
                            child: InteractiveViewer(
                              transformationController: _transController,
                              minScale: 0.1,
                              maxScale: 8.0,
                              boundaryMargin: const EdgeInsets.all(1200),
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(32),
                                  child: Image.network(
                                    widget.imageUrl,
                                    fit: BoxFit.contain,
                                    loadingBuilder: (context, child, loadingProgress) {
                                      if (loadingProgress == null) return child;
                                      return Center(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: p.accent,
                                            ),
                                            const SizedBox(height: 12),
                                            Text(
                                              'Loading full resolution diagram...',
                                              style: UnoTypography.mono(color: p.textSec, fontSize: 12),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                    errorBuilder: (context, error, stackTrace) => Center(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(LucideIcons.alertCircle, size: 28, color: p.warn),
                                          const SizedBox(height: 10),
                                          Text(
                                            'Failed to load diagram in fullscreen.',
                                            style: UnoTypography.mono(color: p.warn, fontSize: 13),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          // Bottom helper pill
                          Positioned(
                            bottom: 16,
                            left: 0,
                            right: 0,
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                decoration: BoxDecoration(
                                  color: pillBg,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: p.div, width: 0.6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(LucideIcons.zoomIn, size: 12, color: p.textSec),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Scroll / Pinch to zoom • Drag to pan • ESC to exit',
                                      style: UnoTypography.mono(color: p.textSec, fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                            ),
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

  Widget _buildTabButton({
    required String label,
    required IconData icon,
    required bool active,
    required VoidCallback onTap,
    required UnoPalette p,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(3),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? p.accent.withValues(alpha: 0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(3),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 12,
              color: active ? p.accent : p.textSec,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: UnoTypography.mono(
                color: active ? p.accent : p.textSec,
                fontSize: 11,
                fontWeight: active ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
