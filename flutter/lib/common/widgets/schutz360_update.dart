import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../../common.dart';
import '../../models/platform_model.dart';

// Version discovery only. No installation or execution of downloaded code.
const _api = 'https://api.github.com/repos/MerodicemDE/Schutz360-Support/releases/latest';
const _prefix = 'https://github.com/MerodicemDE/Schutz360-Support/releases/tag/';
const _disable = 'schutz360-disable-update-check';
const _downloadPrefix = 'https://github.com/MerodicemDE/Schutz360-Support/releases/download/';
const _platformAssets = <TargetPlatform, Map<String, String>>{
  TargetPlatform.windows: {'x64': 'Schutz360-Support.exe', 'ARM64': 'Schutz360-Support-arm64.exe'},
  TargetPlatform.macOS: {'Apple Silicon (ARM64)': 'Schutz360-Support-macos-arm64.dmg', 'Intel (x64)': 'Schutz360-Support-macos-x64.dmg'},
  TargetPlatform.linux: {'x64': 'Schutz360-Support-linux-x64.deb', 'ARM64': 'Schutz360-Support-linux-arm64.deb'},
  TargetPlatform.android: {'ARM64': 'Schutz360-Support-android-arm64.apk', 'ARMv7': 'Schutz360-Support-android-armv7.apk', 'x64': 'Schutz360-Support-android-x86_64.apk'},
};
Set<String> schutz360ReleaseAssets(Map<String, dynamic> data, String tag) {
  final assets = data['assets'];
  if (assets is! List) return {};
  final allowed = _platformAssets.values.expand((m) => m.values).toSet();
  return {
    for (final a in assets)
      if (a is Map<String, dynamic> && a['name'] is String &&
          allowed.contains(a['name']) && a['state'] == 'uploaded' &&
          a['size'] is int && (a['size'] as int) > 0 &&
          a['browser_download_url'] == _downloadPrefix + tag + '/' + (a['name'] as String))
        a['name'] as String
  };
}
List<int>? schutz360VersionParts(String tag) {
  final m = RegExp(r'^v(0|[1-9]\d{0,7})\.(0|[1-9]\d{0,7})\.(0|[1-9]\d{0,7})$').firstMatch(tag);
  return m == null ? null : [for (var i = 1; i <= 3; i++) int.parse(m.group(i)!)];
}
bool schutz360IsNewer(String installed, String candidate) {
  final a = schutz360VersionParts(installed), b = schutz360VersionParts(candidate);
  if (a == null || b == null) return false;
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return b[i] > a[i];
  }
  return false;
}
String? schutz360ReadLatestTag(Object? data, String installed) {
  if (data is! Map<String, dynamic> || data['draft'] != false || data['prerelease'] != false) return null;
  final tag = data['tag_name'];
  if (tag is! String || !schutz360IsNewer(installed, tag) || data['html_url'] != '$_prefix$tag') return null;
  return tag;
}
class _UpdateState {
  const _UpdateState({this.tag, this.busy = false, this.checked = false, this.failed = false, this.assets = const <String>{}});
  final String? tag;
  final Set<String> assets;
  final bool busy, checked, failed;
}
final _state = ValueNotifier<_UpdateState>(const _UpdateState());
bool _checking = false;
DateTime? _lastAttempt;
bool get _enabled => bind.mainGetLocalOption(key: _disable) != 'Y';

Future<void> _check({bool manual = false}) async {
  if (kIsWeb || defaultTargetPlatform == TargetPlatform.iOS || _checking ||
      schutz360VersionParts(schutz360ReleaseVersion) == null) return;
  if (!manual && (!_enabled || (_lastAttempt != null &&
      DateTime.now().difference(_lastAttempt!) < const Duration(hours: 24)))) return;
  _checking = true;
  _lastAttempt = DateTime.now();
  _state.value = const _UpdateState(busy: true);
  final client = http.Client();
  try {
    final request = http.Request('GET', Uri.parse(_api))
      ..followRedirects = false
      ..headers['Accept'] = 'application/vnd.github+json';
    final response = await client.send(request).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) throw StateError('Release check failed');
    final bytes = <int>[];
    await for (final chunk in response.stream.timeout(const Duration(seconds: 15))) {
      if (bytes.length + chunk.length > 1024 * 1024) throw StateError('Response too large');
      bytes.addAll(chunk);
    }
    final data = jsonDecode(utf8.decode(bytes));
    if (data is! Map<String, dynamic> || data['draft'] != false ||
        data['prerelease'] != false || data['tag_name'] is! String ||
        schutz360VersionParts(data['tag_name'] as String) == null ||
        data['html_url'] != _prefix + (data['tag_name'] as String)) {
      throw StateError('Unexpected release response');
    }
    final tag = schutz360ReadLatestTag(data, schutz360ReleaseVersion);
    _state.value = _UpdateState(tag: tag, checked: true,
      assets: tag == null ? const <String>{} : schutz360ReleaseAssets(data, tag));
  } catch (_) {
    _state.value = const _UpdateState(failed: true);
  } finally {
    client.close();
    _checking = false;
  }
}
class Schutz360UpdatePanel extends StatefulWidget {
  const Schutz360UpdatePanel({super.key, this.compact = false});
  final bool compact;
  @override
  State<Schutz360UpdatePanel> createState() => _Schutz360UpdatePanelState();
}
class _Schutz360UpdatePanelState extends State<Schutz360UpdatePanel> {
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    if (!kIsWeb && widget.compact) {
      _timer = Timer.periodic(const Duration(minutes: 15), (_) => _check());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_check());
      });
    }
  }
  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.iOS) return const SizedBox.shrink();
    final de = Localizations.localeOf(context).languageCode == 'de';
    String tr(String german, String english) => de ? german : english;
    return ValueListenableBuilder<_UpdateState>(
      valueListenable: _state,
      builder: (context, state, _) {
        if (widget.compact && (state.tag == null || !_enabled)) return const SizedBox.shrink();
        final tag = state.tag;
        return Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!widget.compact)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('Automatisch nach Updates suchen', 'Automatically check for updates')),
                  subtitle: Text(tr('Beim Start und alle 24 Stunden, solange die App geöffnet ist.',
                    'On startup and every 24 hours while the app is open.')),
                  value: _enabled,
                  onChanged: (value) async {
                    await bind.mainSetLocalOption(key: _disable, value: value ? 'N' : 'Y');
                    if (!mounted) return;
                    setState(() {});
                    _state.value = const _UpdateState();
                    if (value) unawaited(_check(manual: true));
                  },
                ),
              if (tag != null) ...[
                Text(tr('Schutz360 $tag verfügbar', 'Schutz360 $tag available'),
                  style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(tr('Bitte laufende Fernwartung beenden und das Update anschließend installieren.', 'Finish any remote session before installing the update.')),
                TextButton.icon(
                  icon: const Icon(Icons.download),
                  label: Text(tr('Update herunterladen', 'Download update')),
                  onPressed: () async {
                    final choices = (_platformAssets[defaultTargetPlatform] ?? const <String, String>{})
                      .entries.where((e) => state.assets.contains(e.value)).toList();
                    if (choices.isEmpty) {
                      await launchUrl(Uri.parse('$_prefix$tag'), mode: LaunchMode.externalApplication);
                      return;
                    }
                    final file = await showDialog<String>(
                      context: context,
                      builder: (context) => SimpleDialog(
                        title: Text(tr('Passende Architektur auswählen', 'Select your architecture')),
                        children: [
                          for (final e in choices)
                            SimpleDialogOption(
                              onPressed: () => Navigator.pop(context, e.value),
                              child: Text(e.key),
                            ),
                        ],
                      ),
                    );
                    if (file == null || !context.mounted) return;
                    final ok = await launchUrl(Uri.parse('$_downloadPrefix$tag/$file'), mode: LaunchMode.externalApplication);
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
                        content: Text(tr('Download konnte nicht geöffnet werden.', 'Could not open the download.'))));
                    }
                  },
                ),
              ] else if (!widget.compact && state.checked)
                Text(tr('Keine neuere Version verfügbar.', 'No newer version available.')),
              if (!widget.compact && state.failed)
                Text(tr('Update-Prüfung fehlgeschlagen.', 'Update check failed.')),
              if (!widget.compact)
                OutlinedButton.icon(
                  onPressed: state.busy ? null : () => _check(manual: true),
                  icon: const Icon(Icons.refresh),
                  label: Text(state.busy ? tr('Wird geprüft …', 'Checking …') : tr('Nach Updates suchen', 'Check for updates')),
                ),
            ],
          ),
        );
      },
    );
  }
}
