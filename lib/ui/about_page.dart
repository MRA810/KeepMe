import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Must match `version` in pubspec.yaml; a test checks it.
const appVersion = '1.0.0';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    void open(Widget page) =>
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 16),
          Image.asset(
            'assets/icon.png',
            height: 112,
            excludeFromSemantics: true,
          ),
          const SizedBox(height: 16),
          Text(
            'KeepMe',
            textAlign: TextAlign.center,
            style: text.headlineSmall,
          ),
          Text(
            'Version $appVersion',
            textAlign: TextAlign.center,
            style: text.bodyMedium,
          ),
          const SizedBox(height: 24),
          ListTile(
            leading: const Icon(Icons.lock_rounded),
            title: const Text('Privacy policy'),
            subtitle: const Text('Your notes stay on your phone'),
            onTap: () => open(
              const _DocumentPage('Privacy policy', 'assets/privacy.txt'),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.description_rounded),
            title: const Text('License'),
            onTap: () => open(const _DocumentPage('License', 'LICENSE')),
          ),
          ListTile(
            leading: const Icon(Icons.code_rounded),
            title: const Text('Open-source licenses'),
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'KeepMe',
              applicationVersion: appVersion,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            '© 2026 KeepMe. All rights reserved.',
            textAlign: TextAlign.center,
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _DocumentPage extends StatefulWidget {
  const _DocumentPage(this.title, this.asset);

  final String title;
  final String asset;

  @override
  State<_DocumentPage> createState() => _DocumentPageState();
}

class _DocumentPageState extends State<_DocumentPage> {
  late final _text = rootBundle.loadString(widget.asset);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: FutureBuilder(
      future: _text,
      builder: (context, snapshot) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        child: SelectableText(_unwrap(snapshot.data ?? '')),
      ),
    ),
  );

  /// Joins lines that are only wrapped to fit the source file.
  static String _unwrap(String text) =>
      text.replaceAll(RegExp(r'\n {2,}(?=\S)'), ' ');
}
