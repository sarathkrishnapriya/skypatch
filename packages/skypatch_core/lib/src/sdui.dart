/// Shared 7-widget cross-platform SDUI model matching `spec/sdui.schema.json`.
enum SduiWidgetType { column, row, text, image, button, card, banner }

enum SduiActionType { navigate, openUrl, flagCheck, dismiss, evalScript }

class SduiAction {
  const SduiAction({
    required this.type,
    this.target,
    this.params = const <String, Object?>{},
  });

  final SduiActionType type;
  final String? target;
  final Map<String, Object?> params;

  factory SduiAction.fromJson(Map<String, Object?> json) {
    final rawType = (json['type'] as String? ?? 'dismiss');
    final type = switch (rawType) {
      'navigate' => SduiActionType.navigate,
      'open_url' => SduiActionType.openUrl,
      'flag_check' => SduiActionType.flagCheck,
      'eval_script' => SduiActionType.evalScript,
      _ => SduiActionType.dismiss,
    };
    return SduiAction(
      type: type,
      target: json['target'] as String?,
      params: (json['params'] as Map?)?.cast<String, Object?>() ?? const {},
    );
  }

  Map<String, Object?> toJson() => {
        'type': switch (type) {
          SduiActionType.navigate => 'navigate',
          SduiActionType.openUrl => 'open_url',
          SduiActionType.flagCheck => 'flag_check',
          SduiActionType.evalScript => 'eval_script',
          SduiActionType.dismiss => 'dismiss',
        },
        if (target != null) 'target': target,
        if (params.isNotEmpty) 'params': params,
      };
}

class SduiNode {
  const SduiNode({
    required this.type,
    this.id,
    this.text,
    this.subtitle,
    this.imageKey,
    this.imageUrl,
    this.tone,
    this.visibleIfFlag,
    this.style = const <String, Object?>{},
    this.action,
    this.children = const <SduiNode>[],
  });

  final String? id;
  final SduiWidgetType type;
  final String? text;
  final String? subtitle;
  final String? imageKey;
  final String? imageUrl;
  final String? tone;
  final String? visibleIfFlag;
  final Map<String, Object?> style;
  final SduiAction? action;
  final List<SduiNode> children;

  factory SduiNode.fromJson(Map<String, Object?> json) {
    final rawType = json['type'] as String?;
    final type = SduiWidgetType.values.firstWhere(
      (e) => e.name == rawType,
      orElse: () => throw FormatException('Unsupported SDUI widget type: $rawType'),
    );
    final rawChildren = json['children'] as List? ?? const [];
    return SduiNode(
      id: json['id'] as String?,
      type: type,
      text: json['text'] as String?,
      subtitle: json['subtitle'] as String?,
      imageKey: json['image_key'] as String?,
      imageUrl: json['image_url'] as String?,
      tone: json['tone'] as String?,
      visibleIfFlag: json['visible_if_flag'] as String?,
      style: (json['style'] as Map?)?.cast<String, Object?>() ?? const {},
      action: json['action'] is Map
          ? SduiAction.fromJson((json['action'] as Map).cast<String, Object?>())
          : null,
      children: rawChildren
          .map((c) => SduiNode.fromJson((c as Map).cast<String, Object?>()))
          .toList(),
    );
  }

  Map<String, Object?> toJson() => {
        if (id != null) 'id': id,
        'type': type.name,
        if (text != null) 'text': text,
        if (subtitle != null) 'subtitle': subtitle,
        if (imageKey != null) 'image_key': imageKey,
        if (imageUrl != null) 'image_url': imageUrl,
        if (tone != null) 'tone': tone,
        if (visibleIfFlag != null) 'visible_if_flag': visibleIfFlag,
        if (style.isNotEmpty) 'style': style,
        if (action != null) 'action': action!.toJson(),
        if (children.isNotEmpty) 'children': children.map((c) => c.toJson()).toList(),
      };
}

class SduiScreen {
  const SduiScreen({
    required this.screenId,
    required this.version,
    required this.root,
    this.title,
  });

  final String screenId;
  final int version;
  final String? title;
  final SduiNode root;

  factory SduiScreen.fromJson(Map<String, Object?> json) {
    final screenId = json['screen_id'] as String?;
    final version = json['version'] as int?;
    final root = json['root'];
    if (screenId == null || version == null || root is! Map) {
      throw const FormatException('Invalid SDUI screen: requires screen_id, version, root');
    }
    return SduiScreen(
      screenId: screenId,
      version: version,
      title: json['title'] as String?,
      root: SduiNode.fromJson(root.cast<String, Object?>()),
    );
  }

  Map<String, Object?> toJson() => {
        'screen_id': screenId,
        'version': version,
        if (title != null) 'title': title,
        'root': root.toJson(),
      };
}

