import 'package:flutter/material.dart';
import 'package:skypatch_core/skypatch_core.dart';

typedef SduiActionHandler = void Function(SduiAction action);
typedef SkyPatchCustomWidgetBuilder = Widget Function(
  BuildContext context,
  SduiNode node,
  Map<String, bool> featureFlags,
  SduiActionHandler? onAction,
);

/// Shared 7-widget SkyPatch SDUI renderer (`column`, `row`, `text`, `image`,
/// `button`, `card`, `banner`) + extensible [customBuilders] registry so apps
/// can render **any** custom Flutter widget remotely by `node.id` or `style['widget']`.
class SkyPatchSduiRenderer extends StatelessWidget {
  const SkyPatchSduiRenderer({
    super.key,
    required this.screen,
    this.featureFlags = const <String, bool>{},
    this.assetUrlResolver,
    this.customBuilders = const <String, SkyPatchCustomWidgetBuilder>{},
    this.onAction,
  });

  final SduiScreen screen;
  final Map<String, bool> featureFlags;
  final String? Function(String logicalKey)? assetUrlResolver;
  final Map<String, SkyPatchCustomWidgetBuilder> customBuilders;
  final SduiActionHandler? onAction;

  @override
  Widget build(BuildContext context) => _buildNode(context, screen.root);

  Widget _buildNode(BuildContext context, SduiNode node) {
    if (node.visibleIfFlag != null && featureFlags[node.visibleIfFlag] == false) {
      return const SizedBox.shrink();
    }

    // Check custom widget registry first (matches `style['widget']` or `node.id`).
    final customKey = (node.style['widget'] as String?) ?? node.id;
    if (customKey != null && customBuilders.containsKey(customKey)) {
      return customBuilders[customKey]!(context, node, featureFlags, onAction);
    }

    final pad = _doubleStyle(node.style, 'padding', 0);
    final spacing = _doubleStyle(node.style, 'spacing', 8);
    final bg = _colorStyle(node.style, 'background_color');
    final radius = _doubleStyle(node.style, 'border_radius', 12);

    switch (node.type) {
      case SduiWidgetType.column:
        return Container(
          padding: EdgeInsets.all(pad),
          decoration: bg != null ? BoxDecoration(color: bg, borderRadius: BorderRadius.circular(radius)) : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: _crossAxis(node.style['cross_axis'] as String?),
            children: _withSpacing(
              node.children.map((c) => _buildNode(context, c)).toList(),
              spacing,
              vertical: true,
            ),
          ),
        );

      case SduiWidgetType.row:
        return Container(
          padding: EdgeInsets.all(pad),
          child: Row(
            mainAxisAlignment: _mainAxis(node.style['main_axis'] as String?),
            children: _withSpacing(
              node.children.map((c) => _buildNode(context, c)).toList(),
              spacing,
              vertical: false,
            ),
          ),
        );

      case SduiWidgetType.text:
        return Text(
          node.text ?? '',
          textAlign: _textAlign(node.style['text_align'] as String?),
          style: TextStyle(
            fontSize: _doubleStyle(node.style, 'font_size', 14),
            fontWeight: _fontWeight(node.style['font_weight'] as String?),
            color: _colorStyle(node.style, 'text_color') ?? const Color(0xFFF8FAFC),
          ),
        );

      case SduiWidgetType.image:
        final resolvedUrl = (node.imageKey != null ? assetUrlResolver?.call(node.imageKey!) : null) ??
            node.imageUrl;
        final height = _doubleStyle(node.style, 'height', 140);
        return ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: resolvedUrl != null
              ? Image.network(
                  resolvedUrl,
                  height: height,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _imageFallback(height),
                )
              : _imageFallback(height),
        );

      case SduiWidgetType.button:
        final btnBg = bg ?? const Color(0xFF06B6D4);
        final btnFg = _colorStyle(node.style, 'text_color') ?? const Color(0xFF0F172A);
        return ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: btnBg,
            foregroundColor: btnFg,
            padding: EdgeInsets.symmetric(
              horizontal: pad > 0 ? pad + 6 : 18,
              vertical: pad > 0 ? pad : 12,
            ),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
          ),
          onPressed: node.action != null ? () => onAction?.call(node.action!) : null,
          child: Text(
            node.text ?? 'Action',
            style: TextStyle(fontWeight: _fontWeight(node.style['font_weight'] as String?)),
          ),
        );

      case SduiWidgetType.card:
        return Card(
          color: bg ?? const Color(0xFF1E293B),
          elevation: _doubleStyle(node.style, 'elevation', 2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
          child: Padding(
            padding: EdgeInsets.all(pad > 0 ? pad : 16),
            child: node.children.isNotEmpty
                ? _buildNode(context, node.children.first)
                : Text(node.text ?? '', style: const TextStyle(color: Colors.white)),
          ),
        );

      case SduiWidgetType.banner:
        final toneColor = switch (node.tone) {
          'success' => const Color(0xFF10B981),
          'warning' => const Color(0xFFF59E0B),
          'danger' => const Color(0xFFEF4444),
          _ => const Color(0xFF06B6D4),
        };
        return Container(
          padding: EdgeInsets.all(pad > 0 ? pad : 14),
          decoration: BoxDecoration(
            color: bg ?? const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(radius),
            border: Border(left: BorderSide(color: toneColor, width: 4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                node.text ?? '',
                style: TextStyle(
                  color: _colorStyle(node.style, 'text_color') ?? const Color(0xFFF8FAFC),
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
              if (node.subtitle != null) ...[
                const SizedBox(height: 4),
                Text(
                  node.subtitle!,
                  style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 13),
                ),
              ],
            ],
          ),
        );
    }
  }

  Widget _imageFallback(double height) => Container(
        height: height,
        width: double.infinity,
        color: const Color(0xFF334155),
        alignment: Alignment.center,
        child: const Icon(Icons.image_outlined, color: Color(0xFF94A3B8), size: 32),
      );

  List<Widget> _withSpacing(List<Widget> items, double spacing, {required bool vertical}) {
    if (items.length <= 1 || spacing <= 0) return items;
    final out = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      out.add(items[i]);
      if (i < items.length - 1) {
        out.add(vertical ? SizedBox(height: spacing) : SizedBox(width: spacing));
      }
    }
    return out;
  }

  double _doubleStyle(Map<String, Object?> style, String key, double fallback) {
    final v = style[key];
    return v is num ? v.toDouble() : fallback;
  }

  Color? _colorStyle(Map<String, Object?> style, String key) {
    final raw = style[key];
    if (raw is! String || !raw.startsWith('#')) return null;
    final hex = raw.substring(1);
    final value = int.tryParse(hex.length == 6 ? 'FF$hex' : hex, radix: 16);
    return value != null ? Color(value) : null;
  }

  FontWeight _fontWeight(String? w) => switch (w) {
        'bold' => FontWeight.w700,
        'semibold' => FontWeight.w600,
        'medium' => FontWeight.w500,
        _ => FontWeight.w400,
      };

  TextAlign _textAlign(String? a) => switch (a) {
        'center' => TextAlign.center,
        'right' => TextAlign.right,
        _ => TextAlign.left,
      };

  CrossAxisAlignment _crossAxis(String? c) => switch (c) {
        'start' => CrossAxisAlignment.start,
        'end' => CrossAxisAlignment.end,
        'stretch' => CrossAxisAlignment.stretch,
        _ => CrossAxisAlignment.center,
      };

  MainAxisAlignment _mainAxis(String? m) => switch (m) {
        'center' => MainAxisAlignment.center,
        'end' => MainAxisAlignment.end,
        'space_between' => MainAxisAlignment.spaceBetween,
        _ => MainAxisAlignment.start,
      };
}

