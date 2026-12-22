import 'package:flutter/material.dart';
import 'package:skypatch_flutter/skypatch_flutter.dart';

/// Minimal SkyPatch Flutter example:
/// Shows how to render a live 7-widget SDUI screen controlled by a feature flag.
void main() {
  runApp(const SkyPatchSimpleExample());
}

class SkyPatchSimpleExample extends StatelessWidget {
  const SkyPatchSimpleExample({super.key});

  // This exact JSON comes from your SkyPatch server manifest at runtime.
  static final SduiScreen _demoScreen = SduiScreen.fromJson({
    'screen_id': 'home_promo',
    'version': 1,
    'root': {
      'type': 'column',
      'style': {'padding': 20, 'spacing': 12, 'cross_axis': 'stretch'},
      'children': [
        {
          'type': 'banner',
          'text': 'SkyPatch Live Update!',
          'subtitle': 'Change this text anytime with zero app store wait.',
          'tone': 'info',
          'visible_if_flag': 'show_ota_banner',
        },
        {
          'type': 'card',
          'style': {'background_color': '#1E293B', 'padding': 16},
          'children': [
            {
              'type': 'column',
              'style': {'spacing': 10, 'cross_axis': 'start'},
              'children': [
                {
                  'type': 'text',
                  'text': 'Hello from SDUI',
                  'style': {'font_size': 22, 'font_weight': 'bold'},
                },
                {
                  'type': 'text',
                  'text': 'Safe, Ed25519-signed UI powered by SkyPatch.',
                  'style': {'font_size': 14, 'text_color': '#CBD5E1'},
                },
                {
                  'type': 'button',
                  'text': 'Try Action',
                  'action': {'type': 'navigate', 'target': '/promo'},
                },
              ],
            },
          ],
        },
      ],
    },
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0F172A),
      ),
      home: Scaffold(
        appBar: AppBar(title: const Text('SkyPatch Simple Example')),
        body: Builder(
          builder: (context) => SkyPatchSduiRenderer(
            screen: _demoScreen,
            featureFlags: const {'show_ota_banner': true},
            onAction: (action) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Tapped: ${action.type.name} -> ${action.target}')),
              );
            },
          ),
        ),
      ),
    );
  }
}

