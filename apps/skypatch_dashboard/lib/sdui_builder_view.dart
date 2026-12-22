import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:skypatch_core/skypatch_core.dart';
import 'package:skypatch_flutter/skypatch_flutter.dart';

const Color _kNavy = Color(0xFF0F172A);
const Color _kSurface = Color(0xFF1E293B);
const Color _kBorder = Color(0xFF334155);
const Color _kCyan = Color(0xFF06B6D4);
const Color _kIndigo = Color(0xFF6366F1);
const Color _kRed = Color(0xFFEF4444);
const Color _kMuted = Color(0xFF94A3B8);

class _EditableBlock {
  _EditableBlock({
    required this.type,
    required this.text,
    this.subtitle,
    this.target,
    this.tone = 'info',
  });

  final SduiWidgetType type;
  String text;
  String? subtitle;
  String? target;
  String tone;

  SduiNode toNode(int index) => SduiNode(
        id: '${type.name}_$index',
        type: type,
        text: text,
        subtitle: subtitle,
        tone: type == SduiWidgetType.banner ? tone : null,
        imageUrl: type == SduiWidgetType.image
            ? 'https://picsum.photos/seed/skypatch$index/600/300'
            : null,
        style: switch (type) {
          SduiWidgetType.text => const {'font_size': 18, 'font_weight': 'bold'},
          SduiWidgetType.card => const {'background_color': '#1E293B', 'padding': 16},
          SduiWidgetType.image => const {'height': 140, 'border_radius': 12},
          _ => const {},
        },
        action: type == SduiWidgetType.button
            ? SduiAction(type: SduiActionType.navigate, target: target ?? '/catalog')
            : null,
      );
}

/// Interactive Visual SDUI Builder: add, reorder, edit, preview live in a
/// phone frame, and copy the exact SkyPatch SDUI JSON with zero hand-coding.
class SduiBuilderView extends StatefulWidget {
  const SduiBuilderView({
    super.key,
    required this.featureFlags,
    required this.onNotify,
  });

  final Map<String, bool> featureFlags;
  final void Function(String message) onNotify;

  @override
  State<SduiBuilderView> createState() => _SduiBuilderViewState();
}

class _SduiBuilderViewState extends State<SduiBuilderView> {
  final _screenIdCtrl = TextEditingController(text: 'home_promo');
  final List<_EditableBlock> _blocks = [
    _EditableBlock(
      type: SduiWidgetType.banner,
      text: 'Diwali 50% Off — Live!',
      subtitle: 'Updated in 1 second with zero app store review.',
      tone: 'info',
    ),
    _EditableBlock(
      type: SduiWidgetType.text,
      text: 'Featured Picks',
    ),
    _EditableBlock(
      type: SduiWidgetType.button,
      text: 'Shop Now',
      target: '/catalog',
    ),
  ];

  @override
  void dispose() {
    _screenIdCtrl.dispose();
    super.dispose();
  }

  SduiScreen get _screen => SduiScreen(
        screenId: _screenIdCtrl.text.trim().isEmpty ? 'home_promo' : _screenIdCtrl.text.trim(),
        version: 1,
        root: SduiNode(
          id: 'root_col',
          type: SduiWidgetType.column,
          style: const {'padding': 16, 'spacing': 12, 'cross_axis': 'stretch'},
          children: [
            for (var i = 0; i < _blocks.length; i++) _blocks[i].toNode(i),
          ],
        ),
      );

  void _addBlock(SduiWidgetType type) {
    setState(() {
      _blocks.add(
        switch (type) {
          SduiWidgetType.banner => _EditableBlock(
              type: type,
              text: 'New Announcement',
              subtitle: 'Edit this subtitle live',
            ),
          SduiWidgetType.image => _EditableBlock(type: type, text: 'Promo Image'),
          SduiWidgetType.button => _EditableBlock(type: type, text: 'Tap Me', target: '/promo'),
          SduiWidgetType.card => _EditableBlock(type: type, text: 'Info Card'),
          _ => _EditableBlock(type: SduiWidgetType.text, text: 'New Heading'),
        },
      );
    });
  }

  void _moveBlock(int index, int delta) {
    final next = index + delta;
    if (next < 0 || next >= _blocks.length) return;
    setState(() {
      final item = _blocks.removeAt(index);
      _blocks.insert(next, item);
    });
  }

  @override
  Widget build(BuildContext context) {
    final prettyJson = const JsonEncoder.withIndent('  ').convert(_screen.toJson());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Visual SDUI Builder', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        const Text(
          'Build or update a full screen visually — copy the JSON straight into Supabase or `skypatch patch`.',
          style: TextStyle(color: _kMuted),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _AddChip(label: '+ Banner', onTap: () => _addBlock(SduiWidgetType.banner)),
            _AddChip(label: '+ Text', onTap: () => _addBlock(SduiWidgetType.text)),
            _AddChip(label: '+ Image', onTap: () => _addBlock(SduiWidgetType.image)),
            _AddChip(label: '+ Button', onTap: () => _addBlock(SduiWidgetType.button)),
            _AddChip(label: '+ Card', onTap: () => _addBlock(SduiWidgetType.card)),
            const SizedBox(width: 12),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: _kCyan, foregroundColor: _kNavy),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: prettyJson));
                widget.onNotify('Copied SDUI JSON to clipboard!');
              },
              icon: const Icon(Icons.copy_rounded, size: 16),
              label: const Text('Copy JSON'),
            ),
          ],
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 820;

            final editor = _Box(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _screenIdCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(labelText: 'Screen ID (matches SkyPatch.screen("<id>"))'),
                  ),
                  const SizedBox(height: 14),
                  for (var i = 0; i < _blocks.length; i++)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _kNavy,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _kBorder),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Chip(
                                label: Text(_blocks[i].type.name, style: const TextStyle(fontSize: 11)),
                                backgroundColor: _kIndigo.withValues(alpha: 0.2),
                                visualDensity: VisualDensity.compact,
                              ),
                              const Spacer(),
                              IconButton(
                                icon: const Icon(Icons.arrow_upward, size: 16),
                                onPressed: () => _moveBlock(i, -1),
                              ),
                              IconButton(
                                icon: const Icon(Icons.arrow_downward, size: 16),
                                onPressed: () => _moveBlock(i, 1),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 16, color: _kRed),
                                onPressed: () => setState(() => _blocks.removeAt(i)),
                              ),
                            ],
                          ),
                          TextFormField(
                            key: ValueKey('txt-$i-${_blocks[i].type.name}'),
                            initialValue: _blocks[i].text,
                            decoration: const InputDecoration(labelText: 'Text', isDense: true),
                            onChanged: (v) => setState(() => _blocks[i].text = v),
                          ),
                          if (_blocks[i].type == SduiWidgetType.banner)
                            TextFormField(
                              key: ValueKey('sub-$i'),
                              initialValue: _blocks[i].subtitle ?? '',
                              decoration: const InputDecoration(labelText: 'Subtitle', isDense: true),
                              onChanged: (v) => setState(() => _blocks[i].subtitle = v),
                            ),
                          if (_blocks[i].type == SduiWidgetType.button)
                            TextFormField(
                              key: ValueKey('tgt-$i'),
                              initialValue: _blocks[i].target ?? '/catalog',
                              decoration: const InputDecoration(labelText: 'Navigate Route', isDense: true),
                              onChanged: (v) => setState(() => _blocks[i].target = v),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            );

            final preview = _Box(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Live Phone Preview (Zero Restart)', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  Center(
                    child: Container(
                      width: 320,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _kNavy,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: _kBorder, width: 3),
                      ),
                      child: SkyPatchSduiRenderer(
                        screen: _screen,
                        featureFlags: widget.featureFlags,
                        onAction: (a) => widget.onNotify('Preview tap: ${a.type.name} -> ${a.target ?? ""}'),
                      ),
                    ),
                  ),
                ],
              ),
            );

            if (isWide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 6, child: editor),
                  const SizedBox(width: 20),
                  Expanded(flex: 5, child: preview),
                ],
              );
            }
            return Column(children: [editor, const SizedBox(height: 16), preview]);
          },
        ),
      ],
    );
  }
}

class _AddChip extends StatelessWidget {
  const _AddChip({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      label: Text(label),
      onPressed: onTap,
      backgroundColor: _kSurface,
      side: const BorderSide(color: _kBorder),
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _kSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      child: child,
    );
  }
}

